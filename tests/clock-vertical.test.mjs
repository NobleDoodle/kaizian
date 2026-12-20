// base/shell/plugins/panels/clock/Model.js: the vertical (side bar) clock formats.
//   node --test tests/clock-vertical.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../base/shell/plugins/panels/clock/Model.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const model = {}
vm.createContext(model)
vm.runInContext(source, model, { filename: "Model.js" })

test("the ring is hour over minutes, the same with AM/PM, and the date", () => {
  assert.deepEqual([...model.clockFormats(true)], ["HH\nmm", "h\nmm\nAP", "dd\nMMM\n'W'ww\n''yy"])
})

test("old dashed formats move to the tight ones, keeping 12 or 24 hours", () => {
  assert.equal(model.modernVerticalFormat("HH\n—\nmm"), "HH\nmm")
  assert.equal(model.modernVerticalFormat("h\n—\nmm"), "h\nmm\nAP")
  assert.equal(model.modernVerticalFormat("hh\n—\nmm"), "h\nmm\nAP")
  assert.equal(model.modernVerticalFormat("h\n—\nmm AP"), "h\nmm\nAP")
  assert.equal(model.modernVerticalFormat("h\n—\nmm\nAP"), "h\nmm\nAP")
})

test("current and hand-set formats stay as they are", () => {
  for (const f of ["HH\nmm", "h\nmm\nAP", "dd\nMMM\n'W'ww\n''yy", "HH:mm"])
    assert.equal(model.modernVerticalFormat(f), f)
})

test("a line that is AM/PM alone is drawn small", () => {
  assert.equal(model.isMeridiemLine("AP"), true)
  assert.equal(model.isMeridiemLine(" ap "), true)
  assert.equal(model.isMeridiemLine("mm"), false)
  assert.equal(model.isMeridiemLine("mm AP"), false)
})
