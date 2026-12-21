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

  const panel = document.createElement("section");
  panel.className = "dmt-panel";
  const label = document.createElement("label");
  label.textContent = "Moderation template ";
  const select = document.createElement("select");
  select.disabled = !rows.length;
  select.style.cssText =
    "width:100%;max-width:100%;display:block;margin:.4rem 0";
  label.append(select);
  select.add(
    new Option(
      rows.length ? "Choose a template…" : "No active templates for " + kind,
      "",
    ),
  );
  rows.forEach((row, i) => select.add(new Option(row.name, String(i))));
  const preview = document.createElement("div");
  preview.style.cssText =
    "white-space:pre-wrap;overflow-wrap:anywhere;max-height:12rem;overflow:auto;margin-bottom:.5rem";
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
            (row.unit === "forever"
              ? "Forever"
              : row.amount
                ? row.amount +
                  " " +
                  (row.amount === 1 ? row.unit.slice(0, -1) : row.unit)
                : "original selection"),
          row.note && "Staff only: " + row.note,
          !row.editable &&
            "Fixed template. Restore original fields to use Custom.",
        ]
          .filter(Boolean)
          .join("\n")
      : "";
    status.textContent = state.applied
      ? "Applied: " +
        state.applied +
        (state.fixed
          ? ". Fixed template. Restore the original fields to make independent changes."
          : ". Check the user, reason, message and end date before submitting.")
      : "Preview only until applied.";
  }
  select.onchange = refresh;
  use.onclick = () => {
    if (!live() || modal.penalizing || select.value === "") {
      return;
    }
    const row = rows[Number(select.value)];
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
      !window.confirm(
        row.unit === "forever"
          ? "Apply Forever and replace the reason and message, including any quoted post?"
          : "Replace the current reason and message, including any quoted post, and apply the displayed duration?",
      )
    ) {
      return;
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
    refresh();
  };
  undo.onclick = () => {
    if (field.available === false) {
      status.textContent =
        "Select Custom in the reason list, then restore the original fields.";
      return;
    }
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
  if (!rows.length && !state.original) {
    panel.append(label);
  } else {
    panel.append(label, preview, use, undo, status);
  }
  refresh();
  container.before(panel);
  return panel;
}
