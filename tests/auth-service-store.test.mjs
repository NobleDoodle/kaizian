// base/shell/services/AuthServiceStore.js: where shell.qml keeps authentication
// services, out of reach of other plugins.
//   node --test tests/auth-service-store.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../base/shell/services/AuthServiceStore.js", import.meta.url), "utf8")
function store() {
  const context = {}
  vm.createContext(context)
  vm.runInContext(source, context, { filename: "AuthServiceStore.js" })
  return context
}

test("a stored service is trusted and listed, and destroyed when dropped", () => {
  const s = store()
  let destroyed = 0
  s.put("org.kaizian.lockscreen", { destroy() { destroyed++ } })
  assert.equal(s.has("org.kaizian.lockscreen"), true)
  assert.equal(s.isTrusted("org.kaizian.lockscreen"), true)
  assert.deepEqual([...s.ids()], ["org.kaizian.lockscreen"])
  s.destroy("org.kaizian.lockscreen")
  assert.equal(destroyed, 1)
  assert.equal(s.has("org.kaizian.lockscreen"), false)
})

test("overlayApi gives the facade a service offers, never the service", () => {
  const s = store()
  const facade = { designs: [] }
  s.put("with", { overlayApi: facade, password: "secret" })
  s.put("without", { password: "secret" })
  s.put("bad", { overlayApi: "a string" })
  assert.equal(s.overlayApi("with"), facade)
  assert.equal(s.overlayApi("without"), null)
  assert.equal(s.overlayApi("bad"), null)
  assert.equal(s.overlayApi("missing"), null)
})
