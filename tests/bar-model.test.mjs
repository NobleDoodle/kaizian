// base/shell/plugins/bar/BarModel.js
//   node --test tests/bar-model.test.mjs
import assert from "node:assert/strict"
import test from "node:test"
import { loadQmlJs } from "./lib/qml-js.mjs"

const model = loadQmlJs(new URL("../base/shell/plugins/bar/BarModel.js", import.meta.url))
// Copied out: arrays made in the context have its prototypes, which deepStrictEqual compares.
const ids = (entries) => Array.from(entries, (e) => (typeof e === "string" ? e : e.id))

test("the tray goes to the right section's inner edge", () => {
  const right = [{ id: "kaizian.msn-ctrl" }, { id: "kaizian.tailscale" }, { id: "kaizian.tray" }, { id: "kaizian.clock" }]
  assert.deepEqual(ids(model.pinTrayToInner(right, "right")), ["kaizian.tray", "kaizian.msn-ctrl", "kaizian.tailscale", "kaizian.clock"])
  assert.deepEqual(ids(model.pinTrayToInner([{ id: "kaizian.tray" }, { id: "a" }], "left")), ["a", "kaizian.tray"])
})

test("a tray a Pocket holds stays in the Pocket's group (the Cinnamon layout, 2026-12-18)", () => {
  const right = [
    { id: "kaizian.msn-ctrl" }, { id: "kaizian.tailscale" }, { id: "kaizian.tray" },
    { id: "org.kaizian.pocket", members: ["kaizian.tailscale", "kaizian.tray"] }, { id: "kaizian.clock" },
  ]
  assert.deepEqual(ids(model.pinTrayToInner(right, "right")), ids(right))
})

test("Pocket's members as a comma list count too", () => {
  const right = [{ id: "a" }, { id: "kaizian.tray" }, { id: "org.kaizian.pocket", members: "kaizian.tray, kaizian.tailscale" }]
  assert.deepEqual(ids(model.pinTrayToInner(right, "right")), ["a", "kaizian.tray", "org.kaizian.pocket"])
})
