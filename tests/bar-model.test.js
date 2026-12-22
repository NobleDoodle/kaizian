// base/shell/plugins/bar/BarModel.js
//   node --test tests/bar-model.test.js
// BarModel.js is a QML JavaScript resource, not a module: it is run in a context of its own.
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const model = {}
vm.createContext(model)
vm.runInContext(fs.readFileSync(path.join(__dirname, "..", "base", "shell", "plugins", "bar", "BarModel.js"), "utf8"), model)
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
