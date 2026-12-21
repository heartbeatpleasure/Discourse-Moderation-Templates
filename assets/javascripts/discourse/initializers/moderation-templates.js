/* global moment */
import { isDestroying, registerDestructor } from "@ember/destroyable";
import { scheduleOnce } from "@ember/runloop";
import { ajax } from "discourse/lib/ajax";
import { withPluginApi } from "discourse/lib/plugin-api";
import { tracked } from "@glimmer/tracking";
import { mountPanel, mismatched } from "../lib/moderation-panel";

class PanelState {
  @tracked fixed = null;
}

const states = new WeakMap();
const parents = new WeakMap();
const installed = new WeakSet();

// The penalty form currently has no plugin outlet. Pair the field with its
// owner via the exact bound callback. Never infer the target from a username.
function install(Modal, Reason, settings) {
  const modal = Modal.prototype;
  const field = Reason.prototype;
  if (installed.has(modal)) {
    return;
  }
  const can = Object.getOwnPropertyDescriptor(modal, "canPenalize");
  const custom = Object.getOwnPropertyDescriptor(field, "isCustomReason");
  const submit = Object.getOwnPropertyDescriptor(modal, "submitDisabled");
  if (![can, custom, submit].every((d) => d?.configurable && d.get)) {
    return;
  }

  function attach() {
    const child = this;
    const owner = parents.get(child.args.onChangeReason);
    const kind = child.args.penaltyType;
    if (
      !owner ||
      !["suspend", "silence"].includes(kind) ||
      owner.args.model.penaltyType !== kind ||
      typeof child.setCustomReason !== "function" ||
      isDestroying(child) ||
      isDestroying(owner)
    ) {
      return;
    }
    const roots = document.querySelectorAll(
      "." + kind + "-user-modal .penalty-duration-controls",
    );
    if (roots.length !== 1) {
      return;
    }
    const root = roots[0];
    const state = states.get(owner);
    if (!state || state.child === child) {
      return;
    }
    // A classification step may unmount and recreate only the reason control.
    if (
      state.original &&
      !owner.reasonKey &&
      owner.reason &&
      child.selectedReason === "custom" &&
      !child.customReason
    ) {
      child.customReason = owner.reason;
    }
    state.child = child;
    const live = () =>
      settings.moderation_templates_enabled &&
      root.isConnected &&
      state.child === child &&
      !isDestroying(child) &&
      !isDestroying(owner) &&
      owner.canPenalize &&
      owner.args.model.penaltyType === kind;
    let panel;
    registerDestructor(child, () => {
      panel?.remove();
      if (state.child === child) {
        state.child = null;
      }
    });
    ajax("/moderation-templates/catalog.json")
      .then(({ items }) => {
        if (!live()) {
          return;
        }
        panel = mountPanel(root, owner, child, state, items, live, () =>
          moment(),
        );
      })
      .catch(() => {
        if (live()) {
          panel = document.createElement("small");
          panel.textContent =
            "Templates unavailable. Standard controls remain available.";
          root.before(panel);
        }
      });
  }

  Object.defineProperty(modal, "canPenalize", {
    ...can,
    get() {
      const allowed = can.get.call(this);
      if (
        allowed &&
        settings.moderation_templates_enabled &&
        typeof this.setReason === "function"
      ) {
        if (!states.has(this)) {
          states.set(this, new PanelState());
        }
        parents.set(this.setReason, this);
      }
      return allowed;
    },
  });
  Object.defineProperty(field, "isCustomReason", {
    ...custom,
    get() {
      const result = custom.get.call(this);
      if (parents.has(this.args.onChangeReason)) {
        scheduleOnce("afterRender", this, attach);
      }
      return result;
    },
  });
  Object.defineProperty(modal, "submitDisabled", {
    ...submit,
    get() {
      return (
        submit.get.call(this) ||
        (settings.moderation_templates_enabled &&
          mismatched(this, states.get(this)))
      );
    },
  });
  installed.add(modal);
}

function initializeTemplates(api) {
  const settings = api.container.lookup("service:site-settings");
  if (!settings.moderation_templates_enabled || !api.getCurrentUser()?.staff) {
    return;
  }
  Promise.all([
    import("discourse/admin/components/modal/penalize-user"),
    import("discourse/admin/components/admin-penalty-reason"),
  ])
    .then(([modal, field]) => install(modal.default, field.default, settings))
    .catch(() => {
      // Preserve the standard forms if the host has changed.
      // eslint-disable-next-line no-console
      console.warn("Moderation Templates could not load the penalty form.");
    });
}

export default {
  name: "discourse-moderation-templates",
  initialize() {
    withPluginApi(initializeTemplates);
  },
};
