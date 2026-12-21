// The native components own all form state and submission.
export function snapshot(modal, field) {
  return {
    key: field.selectedReason,
    custom: field.customReason,
    reason: modal.reason,
    reasonKey: modal.reasonKey,
    message: modal.message,
    until: modal.penalizeUntil,
  };
}

export function restore(modal, field, original) {
  field.customReason = original.custom;
  field.selectedReason = original.key;
  modal.setReason(original.reason, original.reasonKey);
  modal.message = original.message;
  modal.penalizeUntil = original.until;
}

export function apply(modal, field, row, original, now) {
  const end = row.amount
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
      (fixed.amount && modal.penalizeUntil !== fixed.until)),
  );
}

export function mountPanel(container, modal, field, state, items, live, now) {
  const kind = modal.args.model.penaltyType;
  const rows = items.filter((row) => row.active && row[kind]);
  if (!rows.length) {
    return;
  }
  const panel = document.createElement("section");
  panel.className = "dmt-panel";
  const label = document.createElement("label");
  label.textContent = "Moderation template ";
  const select = document.createElement("select");
  label.append(select);
  select.add(new Option("Choose a template…", ""));
  rows.forEach((row, i) => select.add(new Option(row.name, String(i))));
  const preview = document.createElement("div");
  preview.setAttribute("aria-live", "polite");
  const use = document.createElement("button");
  const undo = document.createElement("button");
  for (const button of [use, undo]) {
    button.type = "button";
    button.className = "btn btn-small";
  }
  use.textContent = "Apply template";
  undo.textContent = "Restore original fields";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  function refresh() {
    const row = select.value === "" ? null : rows[Number(select.value)];
    use.disabled = !row;
    undo.hidden = !state.original;
    preview.textContent = row
      ? [
          "Reason: " + row.reason,
          "Message: " + (row.message || "(empty)"),
          "Duration: " +
            (row.amount ? row.amount + " " + row.unit : "original selection"),
          row.note && "Staff only: " + row.note,
          !row.editable && "Fixed text. Restore original fields to use Custom.",
        ]
          .filter(Boolean)
          .join("\n")
      : "";
    status.textContent = state.applied
      ? "Applied: " +
        state.applied +
        ". Check the user, reason, message and end date before submitting."
      : "Preview only until applied.";
  }
  select.onchange = refresh;
  use.onclick = () => {
    if (!live() || modal.penalizing || select.value === "") {
      return;
    }
    const row = rows[Number(select.value)];
    const before = snapshot(modal, field);
    if (
      (before.reason ||
        before.message ||
        before.custom ||
        state.original ||
        (before.until && row.amount)) &&
      !window.confirm(
        "Replace the current reason and message, including any quoted post, and apply the displayed duration?",
      )
    ) {
      return;
    }
    const original = state.original || before;
    try {
      apply(modal, field, row, original, now);
    } catch {
      restore(modal, field, before);
      status.textContent =
        "Unable to apply this template. Use the standard controls.";
      return;
    }
    state.original = original;
    state.fixed = row.editable ? null : { ...row, until: modal.penalizeUntil };
    state.applied = row.name;
    refresh();
  };
  undo.onclick = () => {
    if (
      !live() ||
      modal.penalizing ||
      !state.original ||
      !window.confirm("Discard template edits and restore the original fields?")
    ) {
      return;
    }
    state.fixed = null;
    restore(modal, field, state.original);
    state.original = state.applied = null;
    select.value = "";
    refresh();
  };
  panel.append(label, preview, use, undo, status);
  refresh();
  container.before(panel);
  return panel;
}
