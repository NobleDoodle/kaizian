const test = require("node:test")
const assert = require("node:assert/strict")
const Rpc = require("../core/Rpc.js")

function registryWithSystem() {
  const reg = Rpc.createRegistry()
  Rpc.register(reg, "system", {
    healthPing: () => null,
    echo: (data) => data,
    fail: () => { throw new Error("boom") },
    later: (data) => Promise.resolve({ got: data }),
    notAFunction: 42
  })
  return reg
}

test("registers dotted method names, rejecting duplicates and bad namespaces", () => {
  assert.deepEqual(Object.keys(registryWithSystem().handlers).sort(), ["system.echo", "system.fail", "system.healthPing", "system.later"])
  const reg = registryWithSystem()
  assert.throws(() => Rpc.register(reg, "system", { echo: () => 1 }), /already registered system.echo/)
  assert.throws(() => Rpc.register(reg, "bad ns", { x: () => 1 }), /Invalid namespace/)
})

test("callSync returns data, nulls undefined, and reports errors", () => {
  const reg = registryWithSystem()
  assert.deepEqual(Rpc.callSync(reg, "system.healthPing", {}), { ok: true, data: null })
  assert.deepEqual(Rpc.callSync(reg, "system.echo", { a: 1 }), { ok: true, data: { a: 1 } })
  assert.deepEqual(Rpc.callSync(reg, "system.fail", null), { ok: false, error: "boom" })
  assert.deepEqual(Rpc.callSync(reg, "foo.bar", null), { ok: false, error: "Unknown method foo.bar" })
})

test("callSync marks promise-returning handlers as pending", () => {
  const reg = registryWithSystem()
  assert.deepEqual(Rpc.callSync(reg, "system.later", 1), { ok: true, pending: true })
})
