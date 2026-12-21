/* global moment */
import { isDestroying, registerDestructor } from "@ember/destroyable";
import { scheduleOnce } from "@ember/runloop";
import { tracked } from "@glimmer/tracking";
import { ajax } from "discourse/lib/ajax";
import { timeShortcuts } from "discourse/lib/time-shortcut";
import { mountPanel, mismatched } from "../lib/moderation-panel";

class PanelState {
  @tracked fixed = null;
  @tracked verifying = false;
}

const states = new WeakMap();
const installed = new WeakSet();
const initialized = new WeakSet();

// The input belongs to Discourse. Notify its native listeners as well as the
// parent component so the visible value and submission agree on the same tick.
function customField(root, owner, kind) {
  const input = () =>
    root.querySelector(
      "input." + kind + "-reason, .penalty-reason-controls input[type=text]",
    );
  function write(value) {
    const el = input();
    if (!el) {
      return;
    }
    el.value = value ?? "";
    el.dispatchEvent(new Event("input", { bubbles: true }));
    el.dispatchEvent(new Event("change", { bubbles: true }));
  }
  return {
    get available() {
      return Boolean(input());
    },
    selectedReason: "custom",
    get customReason() {
      return input()?.value ?? "";
    },
    set customReason(value) {
      write(value);
    },
    setCustomReason(value) {
      write(value);
      owner.setReason(value, null);
    },
  };
}

function watch(owner, settings, user) {
  if (isDestroying(owner) || !settings.moderation_templates_enabled) {
    return;
  }
  const state = states.get(owner);
  if (!state || state.observer) {
    return;
  }
  const model = owner.args.model;
  const kind = model.penaltyType;
  const subject = model.user;
  const subjectId = subject.id;
  let anchor, panel, request;
  function refresh() {
    if (
      isDestroying(owner) ||
      owner.args.model !== model ||
      !settings.moderation_templates_enabled
    ) {
      panel?.remove();
      state.observer.disconnect();
      return;
    }
    const roots = document.querySelectorAll("." + kind + "-user-modal");
    if (roots.length !== 1) {
      return;
    }
    const root = roots[0];
    const target =
      root.querySelector(".penalty-duration-controls") ||
      root.querySelector("." + kind + "-until") ||
      root.querySelector(".penalty-reason-controls");
    if (!target || target === anchor) {
      return;
    }
    panel?.remove();
    anchor = target;
    const field = customField(root, owner, kind);
    const live = () =>
      !isDestroying(owner) &&
      anchor === target &&
      target.isConnected &&
      settings.moderation_templates_enabled &&
      owner.args.model === model &&
      model.user === subject &&
      model.user.id === subjectId &&
      model.penaltyType === kind &&
      root.contains(target) &&
      document.querySelectorAll("." + kind + "-user-modal").length === 1 &&
      owner.canPenalize;
    request ??= ajax("/moderation-templates/catalog.json?penalty_type=" + kind);
    request
      .then(({ items, revision }) => {
        if (!live()) {
          return;
        }
        if (
          state.original &&
          field.available &&
          !owner.reasonKey &&
          owner.reason &&
          !field.customReason
        ) {
          field.customReason = owner.reason;
        }
        state.checkRevision = async () => {
          const latest = await ajax(
            "/moderation-templates/catalog.json?revision_only=1",
            { timeout: 10000 },
          );
          return (
            Number.isSafeInteger(revision) && latest?.revision === revision
          );
        };
        panel = mountPanel(
          target,
          owner,
          field,
          state,
          items,
          live,
          () => moment(),
          () =>
            timeShortcuts(user.user_option?.timezone)
              .forever()
              .time.format("YYYY-MM-DD HH:mmZ"),
        );
      })
      .catch(() => {
        if (live()) {
          panel = document.createElement("small");
          panel.textContent =
            "Templates unavailable. Standard controls remain available.";
          target.before(panel);
        }
      });
  }
  state.observer = new MutationObserver(refresh);
  state.observer.observe(document.body, { childList: true, subtree: true });
  registerDestructor(owner, () => {
    state.observer.disconnect();
    panel?.remove();
    states.delete(owner);
  });
  refresh();
}

// Use the actual class passed to the modal service, including lazy-loaded
// admin bundles. No dependency on identity of bound child callbacks.
function install(Modal, settings, user) {
  const proto = Modal?.prototype;
  if (!proto || installed.has(proto)) {
    return;
  }
  const can = Object.getOwnPropertyDescriptor(proto, "canPenalize");
  const submit = Object.getOwnPropertyDescriptor(proto, "submitDisabled");
  if (![can, submit].every((d) => d?.configurable && d.get)) {
    return;
  }
  Object.defineProperty(proto, "canPenalize", {
    ...can,
    get() {
      const allowed = can.get.call(this);
      if (
        allowed &&
        settings.moderation_templates_enabled &&
        ["silence", "suspend"].includes(this.args.model.penaltyType) &&
        typeof this.setReason === "function" &&
        !states.has(this)
      ) {
        states.set(this, new PanelState());
        scheduleOnce(
          "afterRender",
          this,
          watch.bind(null, this, settings, user),
        );
      }
      return allowed;
    },
  });
  Object.defineProperty(proto, "submitDisabled", {
    ...submit,
    get() {
      return (
        submit.get.call(this) ||
        (settings.moderation_templates_enabled &&
          (states.get(this)?.verifying || mismatched(this, states.get(this))))
      );
    },
  });
  installed.add(proto);
}

export default {
  name: "discourse-moderation-templates",
  initialize(container) {
    const user = container.lookup("service:current-user");
    if (!(user?.staff || user?.admin || user?.moderator)) {
      return;
    }
    const settings = container.lookup("service:site-settings");
    const modal = container.lookup("service:modal");
    if (!modal || initialized.has(modal)) {
      return;
    }
    const show = modal.show;
    modal.show = function (component, opts, ...rest) {
      if (
        settings.moderation_templates_enabled &&
        ["silence", "suspend"].includes(opts?.model?.penaltyType)
      ) {
        if (typeof component === "function" && !component.prototype) {
          const load = component;
          component = async () => {
            const module = await load();
            install(module.default, settings, user);
            return module;
          };
        } else {
          install(component, settings, user);
        }
      }
      return show.call(this, component, opts, ...rest);
    };
    initialized.add(modal);
  },
};
