
function createRegistry() {
  return { handlers: {} }
}

function register(registry, namespace, handlers) {
  var ns = String(namespace || "")
  if (!/^[A-Za-z][A-Za-z0-9.]*$/.test(ns)) throw new Error("Invalid namespace " + ns)
  for (var name in handlers) {
    if (typeof handlers[name] !== "function") continue
    var method = ns + "." + name
    if (registry.handlers[method]) throw new Error("Method already registered " + method)
    registry.handlers[method] = handlers[name]
  }
}

function errorMessage(error) {
  if (error && typeof error.message === "string") return error.message
  return String(error)
}

function isThenable(value) {
  return !!value && typeof value.then === "function"
}

function callSync(registry, method, data) {
  var handler = registry.handlers[String(method || "")]
  if (!handler) return { ok: false, error: "Unknown method " + method }
  try {
    var result = handler(data === undefined ? null : data)
    if (isThenable(result)) return { ok: true, pending: true }
    return { ok: true, data: result === undefined ? null : result }
  } catch (error) {
    return { ok: false, error: errorMessage(error) }
  }
}

if (typeof module !== "undefined") {
  module.exports = { createRegistry: createRegistry, register: register, callSync: callSync }
}
