// base/shell/Commons/Hypr.js: window addresses and minimized windows, shared by
// the shell and plugins.
//   node --test tests/hypr.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import test from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../base/shell/Commons/Hypr.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const Hypr = vm.createContext({})
vm.runInContext(source, Hypr)

test("hexAddress: hyprctl and Quickshell forms, bare strings, and junk", () => {
  assert.equal(Hypr.hexAddress({ address: "0x55AB12" }), "0x55ab12")
  assert.equal(Hypr.hexAddress({ address: "55ab12" }), "0x55ab12")
  assert.equal(Hypr.hexAddress({ lastIpcObject: { address: "0xabc" } }), "0xabc")
  assert.equal(Hypr.hexAddress(" 0XAbC "), "0xabc")
  assert.equal(Hypr.hexAddress("0x"), "")
  assert.equal(Hypr.hexAddress("0x12345678901234567"), "")
  assert.equal(Hypr.hexAddress("abc'); os.exit()"), "")
  assert.equal(Hypr.hexAddress(null), "")
})

test("isMinimized: the special workspace by name, in either form", () => {
  assert.equal(Hypr.isMinimized({ workspace: { id: -98, name: "special:minimized" } }), true)
  assert.equal(Hypr.isMinimized({ workspace: { id: 3 }, lastIpcObject: { workspace: { name: "special:minimized" } } }), true)
  assert.equal(Hypr.isMinimized({ workspace: { id: -99, name: "special:scratchpad" } }), false)
  assert.equal(Hypr.isMinimized({}), false)
  assert.equal(Hypr.isMinimized(null), false)
})

test("minimizedFrom: the tag's workspace, a dynamic tag's star dropped, else NaN", () => {
  assert.equal(Hypr.minimizedFrom({ tags: ["x", "kaizian-minimized-from-4"] }), 4)
  assert.equal(Hypr.minimizedFrom({ tags: ["kaizian-minimized-from-12*"] }), 12)
  assert.equal(Hypr.minimizedFrom({ lastIpcObject: { tags: ["kaizian-minimized-from-2"] } }), 2)
  assert.ok(Number.isNaN(Hypr.minimizedFrom({ tags: [] })))
  assert.ok(Number.isNaN(Hypr.minimizedFrom(null)))
})
