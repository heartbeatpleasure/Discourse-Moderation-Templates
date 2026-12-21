import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
const source = readFileSync(
  new URL(
    "../assets/javascripts/discourse/lib/moderation-panel.js",
    import.meta.url,
  ),
);
const { apply, snapshot, restore, mismatched } = await import(
  "data:text/javascript;base64," + source.toString("base64")
);

for (const kind of ["silence", "suspend"]) {
  test(
    kind + " preserves native context and restores the previous draft",
    () => {
      const modal = {
        args: { model: { penaltyType: kind } },
        reason: "preset",
        reasonKey: "combative",
        message: "quoted post",
        penalizeUntil: "original",
        postAction: "none",
        otherUserIds: [42],
        removeProfileContent: false,
        setReason(reason, key) {
          this.reason = reason;
          this.reasonKey = key;
        },
      };
      const field = {
        selectedReason: "combative",
        customReason: "draft",
        setCustomReason(text) {
          this.customReason = text;
          modal.setReason(text, null);
        },
      };
      const original = snapshot(modal, field);
      const row = {
        reason: "Test",
        message: "Notice",
        note: "private",
        amount: 0,
      };
      apply(modal, field, row, original);
      assert.equal(modal.reasonKey, null);
      assert.equal(modal.message, "Notice");
      assert.equal(modal.penalizeUntil, "original");
      assert.equal(field.selectedReason, "custom");
      assert.equal(mismatched(modal, { fixed: row }), false);
      modal.message = "edited";
      assert.ok(mismatched(modal, { fixed: row }));
      assert.ok(!mismatched(modal, {}));
      assert.deepEqual(modal.otherUserIds, [42]);
      assert.equal(modal.postAction, "none");
      assert.equal(modal.removeProfileContent, false);
      restore(modal, field, original);
      assert.deepEqual(snapshot(modal, field), original);
    },
  );
}

test("Forever uses the native shortcut and stays fixed despite a zero amount", () => {
  const modal = {
    setReason(reason, key) {
      this.reason = reason;
      this.reasonKey = key;
    },
  };
  const field = {
    setCustomReason(text) {
      modal.setReason(text, null);
    },
  };
  const row = {
    reason: "Duplicate",
    message: "Notice",
    unit: "forever",
    amount: 0,
  };
  apply(modal, field, row, { until: "previous" }, null, () => "native-forever");
  assert.equal(modal.penalizeUntil, "native-forever");
  const state = { fixed: { ...row, until: modal.penalizeUntil } };
  assert.equal(mismatched(modal, state), false);
  modal.penalizeUntil = "changed";
  assert.equal(mismatched(modal, state), true);
  assert.equal(mismatched(modal, { fixed: { ...row, unit: "days" } }), false);
});

test("Years uses the requested interval", () => {
  const modal = {};
  const field = { setCustomReason() {} };
  const now = () => ({
    add(n, unit) {
      assert.equal(n, 3);
      assert.equal(unit, "years");
      return { format: () => "three years later" };
    },
  });
  apply(modal, field, { amount: 3, unit: "years" }, {}, now);
  assert.equal(modal.penalizeUntil, "three years later");
});

test("confirmation snapshots detect changes to the target, additional accounts and post action", () => {
  const modal = {
    args: { model: { user: { id: 5 }, postId: 7, reviewableId: 42 } },
    otherUserIds: [9],
    postAction: "none",
    removeProfileContent: false,
  };
  const initial = snapshot(modal, {});
  modal.otherUserIds.push(11);
  assert.notEqual(snapshot(modal, {}).additionalUsers, initial.additionalUsers);
  modal.args.model.user.id = 13;
  assert.notEqual(snapshot(modal, {}).targetId, initial.targetId);
  modal.postAction = "delete";
  assert.notEqual(snapshot(modal, {}).postAction, initial.postAction);
});
