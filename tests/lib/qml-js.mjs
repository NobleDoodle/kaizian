// Loads a QML JavaScript resource in node, as the QML engine would: its
// `.pragma library` line dropped and each `.import "other.js" as Name` (a path
// relative to the file) loaded the same way and bound to Name.
//   import { loadQmlJs } from "./lib/qml-js.mjs"
//   const numbers = loadQmlJs(new URL("../base/shell/Commons/Numbers.js", import.meta.url))
import { readFileSync } from "node:fs"
import vm from "node:vm"

export function loadQmlJs(url, globals = {}) {
  const context = { ...globals }
  const source = readFileSync(url, "utf8").replace(/^\.pragma library\s*$/m, "")
    .replace(/^\.import\s+"([^"]+\.js)"\s+as\s+(\w+)\s*$/gm, (_, path, name) => {
      context[name] = loadQmlJs(new URL(path, url))
      return ""
    })
  vm.createContext(context)
  vm.runInContext(source, context, { filename: String(url) })
  return context
}
