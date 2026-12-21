// The native components own all form state and submission.
export function snapshot(modal, field) {
  return {
    key: field.selectedReason,
    custom: field.customReason,
    reason: modal.reason,
    reasonKey: modal.reasonKey,
    message: modal.message,
    until: modal.penalizeUntil,
    targetId: modal.args?.model?.user?.id,
    reviewId: modal.args?.model?.reviewableId,
    postId: modal.args?.model?.postId,
    postAction: modal.postAction,
    removeProfile: modal.removeProfileContent,
    additionalUsers: JSON.stringify(modal.otherUserIds ?? []),
  };
}

export function restore(modal, field, original) {
  field.customReason = original.custom;
  field.selectedReason = original.key;
  modal.setReason(original.reason, original.reasonKey);
  modal.message = original.message;
  modal.penalizeUntil = original.until;
}

export function apply(modal, field, row, original, now, forever) {
  const end =
    row.unit === "forever"
      ? forever()
      : row.amount
        ? now().add(row.amount, row.unit).format("YYYY-MM-DD HH:mm:ss Z")
        : original.until;
  field.selectedReason = "custom";
  field.setCustomReason(row.reason);
  modal.message = row.message;
  modal.penalizeUntil = end;
}

export function mismatched(modal, state) {
  const fixed = state?.fixed;
  return Boolean(
    fixed &&
    (modal.reason !== fixed.reason ||
      modal.reasonKey ||
      (modal.message ?? "") !== fixed.message ||
      ((fixed.unit === "forever" || fixed.amount) &&
        modal.penalizeUntil !== fixed.until)),
  );
}

// All template content is plain text. Keep the essential layout with the
// elements so modal-specific label and button defaults cannot collapse it.
function part(tag, css, text) {
  const node = document.createElement(tag);
  node.style.cssText = css;
  if (text !== undefined) {
    node.textContent = text;
  }
  return node;
}

function durationText(row) {
  if (row.unit === "forever") {
    return "Forever";
  }
  if (!row.amount) {
    return "Keep current selection";
  }
  return (
    row.amount + " " + (row.amount === 1 ? row.unit.slice(0, -1) : row.unit)
  );
}

function previewRow(title, value) {
  const line = part(
    "div",
    "display:flex;flex-wrap:wrap;gap:.22em 1em;align-items:baseline;margin:0",
  );
  const heading = part(
    "dt",
    "flex:0 0 5.3em;font-weight:600;margin:0;color:var(--primary-high,inherit)",
    title,
  );
  const body = part(
    "dd",
    "flex:1 1 17em;min-width:0;margin:0;white-space:pre-wrap;overflow-wrap:anywhere;line-height:1.45",
  );
  if (value.length > 420 || value.split("\n").length > 6) {
    const details = document.createElement("details");
    const more = part(
      "summary",
      "cursor:pointer;color:var(--tertiary);font-weight:500;white-space:normal",
      "View full " + title.toLowerCase(),
    );
    details.append(more, part("span", "display:block;margin-top:.4em", value));
    body.append(details);
  } else {
    body.textContent = value;
  }
  line.append(heading, body);
  return line;
}

function staffNote(note) {
  const box = part(
    "aside",
    "display:grid;gap:.3em;padding:.7em .9em;border-inline-start:3px solid var(--tertiary);background:var(--tertiary-very-low,var(--primary-very-low));border-radius:var(--d-border-radius,5px);color:var(--primary);line-height:1.45",
  );
  box.className = "dmt-staff";
  const title = part(
    "strong",
    "display:flex;gap:.45em;align-items:center;font-size:.95em;color:var(--tertiary-high,var(--primary))",
  );
  const ns = "http://www.w3.org/2000/svg";
  const lock = document.createElementNS(ns, "svg");
  lock.setAttribute("viewBox", "0 0 16 16");
  lock.setAttribute("width", "1em");
  lock.setAttribute("height", "1em");
  lock.setAttribute("aria-hidden", "true");
  const path = document.createElementNS(ns, "path");
  path.setAttribute("d", "M5 7V5a3 3 0 0 1 6 0v2M3 7h10v7H3zM8 10v1");
  path.setAttribute("stroke", "currentColor");
  path.setAttribute("stroke-width", "1.5");
  path.setAttribute("fill", "none");
  lock.append(path);
  title.append(lock, "Staff only");
  box.append(
    title,
    part("span", "white-space:pre-wrap;overflow-wrap:anywhere", note),
  );
  return box;
}

export function mountPanel(
  container,
  modal,
  field,
  state,
  items,
  live,
  now,
  forever,
) {
  const kind = modal.args.model.penaltyType;
  const rows = items.filter((row) => row.active && row[kind]);
  const panel = part(
    "section",
    "display:grid;grid-template-columns:minmax(0,1fr);gap:.8em;width:100%;min-width:0;box-sizing:border-box;padding:0 0 1em;margin:0 0 1em;border-bottom:1px solid var(--primary-low);overflow-wrap:anywhere",
  );
  panel.className = "dmt-panel";
  panel.setAttribute("aria-label", "Moderation template");
  const label = part(
    "label",
    "display:grid;grid-template-columns:minmax(0,1fr);gap:.35em;width:100%;margin:0;font-weight:600;line-height:1.4",
    "Moderation template",
  );
  const select = part(
    "select",
    "display:block;width:100%;max-width:100%;min-width:0;box-sizing:border-box;height:auto;min-height:2.4em;margin:0;padding:.45em .65em;font:inherit;font-weight:400;background-color:var(--secondary);color:var(--primary);border:1px solid var(--primary-low-mid,var(--primary-medium));border-radius:var(--d-input-border-radius,4px);text-overflow:ellipsis",
  );
  select.className = "dmt-choice";
  select.disabled = !rows.length;
  label.append(select);
  select.add(
    new Option(
      rows.length ? "Choose a template…" : "No active templates for " + kind,
      "",
    ),
  );
  rows.forEach((row, i) => select.add(new Option(row.name, String(i))));
  const preview = part(
    "div",
    "display:grid;grid-template-columns:minmax(0,1fr);gap:.85em;font-size:.95em",
  );
  const actions = part(
    "div",
    "display:flex;flex-wrap:wrap;gap:.6em;align-items:center",
  );
  actions.className = "dmt-actions";
  const use = part("button", "margin:0", "Apply template");
  const undo = part("button", "margin:0", "Restore original fields");
  use.type = undo.type = "button";
  use.className = "btn btn-primary btn-small";
  undo.className = "btn btn-default btn-small";
  const status = part(
    "span",
    "font-size:var(--font-down-1,.88em);line-height:1.4;color:var(--primary-high,inherit);flex:1 1 11em;min-width:0",
  );
  status.setAttribute("role", "status");
  actions.append(use, undo, status);
  panel.append(label, preview, actions);

  function refresh() {
    const row = select.value === "" ? null : rows[Number(select.value)];
    const applied = Boolean(row && state.applied === row.name);
    preview.replaceChildren();
    if (row && !applied) {
      const fields = part(
        "dl",
        "display:grid;grid-template-columns:minmax(0,1fr);gap:.7em;margin:0;padding:0",
      );
      fields.append(
        previewRow("Reason", row.reason),
        previewRow("Message", row.message || "No message"),
        previewRow("Duration", durationText(row)),
      );
      preview.append(fields);
    }
    const note = row ? row.note : state.note;
    if (note?.trim()) {
      preview.append(staffNote(note));
    }
    preview.style.display = preview.childElementCount ? "grid" : "none";
    actions.style.display = row || state.original ? "flex" : "none";
    use.disabled = !row;
    use.style.display = row ? "inline-flex" : "none";
    use.textContent = applied ? "Reapply template" : "Apply template";
    undo.hidden = !state.original;
    undo.style.display = state.original ? "inline-flex" : "none";
    const current = state.applied ? "Applied: " + state.applied + ". " : "";
    if (row && !applied) {
      status.textContent =
        current +
        (row.editable ? "Preview only" : "Preview only · Fixed template");
    } else {
      status.textContent =
        current +
        (state.fixed
          ? "Restore the original fields to edit independently."
          : "Check the details below.");
    }
  }
  select.onchange = refresh;
  // Use the same dialog service as PenalizeUser.warnBeforeClosing.
  // Unlike a browser prompt, it yields control while the moderator decides.
  let pending = false;
  async function confirmChange(message, before) {
    if (pending || modal.dialog?.show) {
      return false;
    }
    const selection = select.value;
    const target = modal.args.model.user;
    pending = true;
    try {
      const confirmed = await modal.dialog.confirm({ message });
      if (
        confirmed !== true ||
        !live() ||
        !panel.isConnected ||
        modal.penalizing ||
        modal.args.model.user !== target
      ) {
        return false;
      }
      const current = snapshot(modal, field);
      if (
        field.available === false ||
        select.value !== selection ||
        Object.keys(before).some((key) => before[key] !== current[key])
      ) {
        status.textContent =
          "The form changed. Review the fields and try again.";
        return false;
      }
      return true;
    } catch {
      status.textContent = "Confirmation unavailable. No fields were changed.";
      return false;
    } finally {
      pending = false;
    }
  }

  use.onclick = async () => {
    if (pending || !live() || modal.penalizing || select.value === "") {
      return;
    }
    const row = rows[Number(select.value)];
    if (!row || row.active !== true || row[kind] !== true) {
      return;
    }
    if (field.available === false) {
      status.textContent =
        "Select Custom in the reason list, then apply the template.";
      return;
    }
    const before = snapshot(modal, field);
    if (
      (row.unit === "forever" ||
        before.reason ||
        before.message ||
        before.custom ||
        state.original ||
        (before.until && row.amount)) &&
      !(await confirmChange(
        row.unit === "forever"
          ? "Apply Forever and replace the reason and message, including any quoted post?"
          : "Replace the current reason and message, including any quoted post, and apply the displayed duration?",
        before,
      ))
    ) {
      return;
    }
    // A draft may have been open while an administrator changed the policy.
    // Recheck the revision only. Never send the draft or target to this endpoint.
    pending = true;
    state.verifying = true;
    const selection = select.value;
    try {
      const currentRevision = await state.checkRevision();
      if (!live() || !panel.isConnected || modal.penalizing) {
        return;
      }
      if (!currentRevision) {
        status.textContent =
          "Templates changed. Reopen this dialog to load the latest version.";
        return;
      }
      const current = snapshot(modal, field);
      if (
        field.available === false ||
        select.value !== selection ||
        Object.keys(before).some((key) => before[key] !== current[key])
      ) {
        status.textContent =
          "The form changed. Review the fields and try again.";
        return;
      }
    } catch {
      status.textContent =
        "Could not verify the current template. No fields were changed.";
      return;
    } finally {
      pending = false;
      state.verifying = false;
    }
    const original = state.original || before;
    try {
      apply(modal, field, row, original, now, forever);
    } catch {
      restore(modal, field, before);
      status.textContent =
        "Unable to apply this template. Use the standard controls.";
      return;
    }
    state.original = original;
    state.fixed = row.editable ? null : { ...row, until: modal.penalizeUntil };
    state.applied = row.name;
    state.note = row.note;
    refresh();
  };
  undo.onclick = async () => {
    if (field.available === false) {
      status.textContent =
        "Select Custom in the reason list, then restore the original fields.";
      return;
    }
    if (
      !live() ||
      modal.penalizing ||
      !state.original ||
      !(await confirmChange(
        "Discard template edits and restore the original fields?",
        snapshot(modal, field),
      ))
    ) {
      return;
    }
    state.fixed = null;
    restore(modal, field, state.original);
    state.original = state.applied = state.note = null;
    select.value = "";
    refresh();
  };
  refresh();
  container.before(panel);
  return panel;
}
