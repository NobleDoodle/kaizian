// base/shell/plugins/menu/MenuModel.js: Kaizian's menu, from its shipped
// kaizian-menu.jsonc and the user's own.
//   node --test tests/menu-model.test.mjs
import assert from "node:assert/strict"
import { test } from "node:test"
import { loadQmlJs } from "./lib/qml-js.mjs"

const menu = loadQmlJs(new URL("../base/shell/plugins/menu/MenuModel.js", import.meta.url), { module: undefined })
const merge = (defaults, user) => menu.mergeMenuSources(menu.parseMenuJsonc(defaults), menu.parseMenuJsonc(user)).items

const shipped = `{
  // the shipped menu
  "system": { "label": "System", "icon": "S" },
  "system.lock": { "label": "Lock", "icon": "L", "action": "kaizian-lock-screen", "aliases": ["lock"], "when": "true" },
  "system.more": { "label": "More", "target": "system" }
}`

test("a user row changes only the fields it sets", () => {
  const items = merge(shipped, `{ "system.lock": { "label": "Lock Screen" } }`)
  const lock = items["system.lock"]
  assert.equal(lock.label, "Lock Screen")
  assert.equal(lock.action, "kaizian-lock-screen")
  assert.equal(lock.kind, "action")
  assert.equal(lock.icon, "L")
  assert.equal(lock.when, "true")
  assert.deepEqual([...lock.aliases], ["lock"])
  assert.equal(lock.parent, "system")
})

test("a user row can turn an item into another kind, and adds new items whole", () => {
  const items = merge(shipped, `{
    "system.more": { "action": "kaizian-menu more" },
    "system.mine": { "label": "Mine", "action": "foot" }
  }`)
  assert.equal(items["system.more"].kind, "action")
  assert.equal(items["system.more"].label, "More")
  assert.equal(items["system.mine"].kind, "action")
  assert.equal(items["system.mine"].parent, "system")
})

test("rows keep the shipped order, a new one after them", () => {
  const merged = menu.mergeMenuSources(menu.parseMenuJsonc(shipped), menu.parseMenuJsonc(`{ "system.mine": { "label": "Mine" }, "system": { "label": "Sys" } }`))
  assert.deepEqual([...merged.itemOrder], ["root", "system", "system.lock", "system.more", "system.mine"])
})
