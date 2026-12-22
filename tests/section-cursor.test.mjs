// base/shell/Commons/SectionCursor.js: Up and Down through a panel's sections,
// the one keyboard cursor every panel uses.
//   node --test tests/section-cursor.test.mjs
import assert from "node:assert/strict"
import { test } from "node:test"
import { loadQmlJs } from "./lib/qml-js.mjs"

const cursor = loadQmlJs(new URL("../base/shell/Commons/SectionCursor.js", import.meta.url))
const step = (sections, section, index, delta) => ({ ...cursor.step(sections, { section, index }, delta) })

// A header row, a list of three, a section entered on a slider row (-1), and
// a flat row of buttons that Up and Down leave at once.
const sections = [
  cursor.section("header"),
  cursor.section("devices", 3),
  { id: "output", first: -1, last: 1 },
  { id: "buttons", first: 0, last: 2, flat: true }
]

test("Down walks a section's rows, then enters the next on its first row", () => {
  assert.deepEqual(step(sections, "header", 0, 1), { section: "devices", index: 0 })
  assert.deepEqual(step(sections, "devices", 0, 1), { section: "devices", index: 1 })
  assert.deepEqual(step(sections, "devices", 2, 1), { section: "output", index: -1 })
  assert.deepEqual(step(sections, "output", 1, 1), { section: "buttons", index: 0 })
})

test("Up walks back, entering the previous section on its last row", () => {
  assert.deepEqual(step(sections, "output", -1, -1), { section: "devices", index: 2 })
  assert.deepEqual(step(sections, "devices", 0, -1), { section: "header", index: 0 })
  assert.deepEqual(step(sections, "buttons", 1, -1), { section: "output", index: 1 })
})

test("a flat section is left at once, whichever of its buttons has the cursor", () => {
  assert.deepEqual(step(sections, "buttons", 2, -1), { section: "output", index: 1 })
})

test("the ends hold: no wrapping", () => {
  assert.deepEqual(step(sections, "header", 0, -1), { section: "header", index: 0 })
  assert.deepEqual(step(sections, "buttons", 1, 1), { section: "buttons", index: 1 })
})

test("a section that went away, or a row past a shrunk list, lands somewhere shown", () => {
  assert.deepEqual(step(sections, "gone", 4, 1), { section: "header", index: 0 })
  assert.deepEqual(step(sections, "devices", 7, -1), { section: "devices", index: 1 })
  assert.deepEqual(step([], "devices", 0, 1), { section: "devices", index: 0 })
})

test("section(id, rows) is rows 0 to rows - 1, one row by default", () => {
  assert.deepEqual({ ...cursor.section("files", 4) }, { id: "files", first: 0, last: 3, flat: false })
  assert.deepEqual({ ...cursor.section("header") }, { id: "header", first: 0, last: 0, flat: false })
})
