import test from "node:test";
import assert from "node:assert/strict";
import hook, { merge } from "../../assets/js/hooks/blog_editor.js";

const initial = { id: "draft", revision: 1, title: "Trip", body: "A train" };

function field(value) {
  return {
    value, selectionStart: 2, selectionEnd: 4, scrollTop: 90,
    setRangeText(insert, start, end) {
      this.value = this.value.slice(0, start) + insert + this.value.slice(end);
    },
    setSelectionRange(start, end) {
      this.selectionStart = start;
      this.selectionEnd = end;
    },
    dispatchEvent() {},
  };
}

function editor() {
  const dataset = { draft: JSON.stringify(initial) };
  return {
    ...hook, base: initial, el: { dataset }, online: true,
    title: field(initial.title), body: field(initial.body),
    warning: { hidden: true }, status: {}, remember() {},
  };
}

test("independent edits merge and competing replacements remain separate", () => {
  assert.equal(merge("🚆 train", "🚗 train", "🚆 train!"), "🚗 train!");
  assert.equal(merge("train", "rail", "boat"), null);
  assert.equal(merge("", "A", "B"), null);
  assert.equal(merge("train", "", "train"), "");
});

test("remote text moves the selection without echoing the edit", () => {
  const e = editor();
  e.receive({ ...initial, body: "🚆 A train", revision: 2 });
  assert.equal(e.body.value, "🚆 A train");
  assert.equal(e.body.selectionStart, 5);
  assert.equal(e.body.selectionEnd, 7);
  assert.equal(e.status.textContent, "Saved");
  assert.ok(!e.timer);
});

test("an incoming edit and typing during an in-flight save both survive", () => {
  const e = editor();
  e.body.value += "!";
  e.pushEvent = (_, sent, reply) => {
    e.body.value += "!";
    e.el.dataset.draft = JSON.stringify({ ...initial, revision: 3, body: "On A train!" });
    e.updated();
    reply({ status: "ok", draft: { ...sent, revision: 2 } });
  };
  e.save();
  assert.equal(e.body.value, "On A train!!");
  assert.equal(e.base.revision, 3);
  assert.ok(e.timer);
  e.disconnected();
});

test("overlap on reconnect retains browser text and pauses autosave", () => {
  const e = editor();
  e.disconnected();
  e.body.value = "Boat";
  e.el.dataset.draft = JSON.stringify({ ...initial, revision: 2, body: "Plane" });
  e.reconnected();
  assert.equal(e.body.value, "Boat");
  assert.equal(e.warning.hidden, false);
  assert.equal(e.status.textContent, "Conflict");
  assert.ok(!e.timer);
});
