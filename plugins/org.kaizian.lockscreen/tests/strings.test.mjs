// The lock screen's text in Kaizian's i18n: designs/Strings.js (the lookup
// behind lock.tr()) and default/i18n/en/lockscreen.json, which is keyed by the
// English and must agree with the code both ways.
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { existsSync, readFileSync, readdirSync } from "node:fs"
import { join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import vm from "node:vm"

const plugin = fileURLToPath(new URL("../", import.meta.url))
const i18n = join(plugin, "../../base/default/i18n")
const strings = {}
vm.createContext(strings)
vm.runInContext(readFileSync(join(plugin, "designs/Strings.js"), "utf8").replace(/^\.pragma library\s*/m, ""), strings)
const english = JSON.parse(readFileSync(join(i18n, "en/lockscreen.json"), "utf8"))

test("a string is translated whole, or a part at a time, keeping icons and capitals", () => {
  const table = strings.makeLookup({ "Locked": "Låst", "Esc clears input": "Esc rydder feltet", "%1 added": "%1 tilføjet" })
  assert.equal(strings.tr(table, "Locked"), "Låst")
  assert.equal(strings.tr(table, "LOCKED"), "LÅST")
  assert.equal(strings.tr(table, "locked"), "låst")
  assert.equal(strings.tr(table, "󰌾  Locked  ·  Esc clears input"), "󰌾  Låst  ·  Esc rydder feltet")
  assert.equal(strings.tr(table, "%1 added"), "%1 tilføjet")
  assert.equal(strings.tr(table, "Not in the catalog"), "Not in the catalog")
  assert.equal(strings.tr({}, "Locked"), "Locked")
  assert.equal(strings.tr(table, undefined), "")
})

const code = execFileSync("git", ["-C", plugin, "ls-files", "-co", "--exclude-standard", "*.qml", "*.js"], { encoding: "utf8" })
  .trim().split("\n").filter(f => !f.startsWith("tests/") && existsSync(join(plugin, f)))
  .map(f => readFileSync(join(plugin, f), "utf8")).join("\n")
  .replace(/\\u([0-9a-fA-F]{4})/g, (_, hex) => String.fromCharCode(parseInt(hex, 16)))
const pieces = text => text.split(/\s+·\s+/).map(p => (/^([^A-Za-zÀ-ÿ0-9%]*)([\s\S]*?)(\s*)$/.exec(p) || [])[2] || "")
  .filter(p => /[A-Za-z]/.test(p))

test("the English catalog is keyed by its own text", () => {
  assert.ok(Object.keys(english).length > 400)
  for (const [key, value] of Object.entries(english)) assert.equal(value, key)
})

test("every literal the code translates is in the English catalog", () => {
  const known = new Set(Object.keys(english).map(k => k.toLowerCase()))
  const missing = []
  for (const m of code.matchAll(/\b(?:tr|t)\(\s*"((?:[^"\\]|\\.)*)"/g))
    for (const p of pieces(JSON.parse(`"${m[1]}"`))) if (!known.has(p.toLowerCase())) missing.push(p)
  assert.deepEqual(missing, [])
})

test("every key of the English catalog is still in the code", () => {
  const lower = code.toLowerCase()
  assert.deepEqual(Object.keys(english).filter(k => !lower.includes(k.toLowerCase())), [])
})

test("a translated catalog has only English keys, each with the same placeholders", () => {
  for (const code of readdirSync(i18n)) {
    const file = join(i18n, code, "lockscreen.json")
    if (code === "en" || !existsSync(file)) continue
    for (const [key, value] of Object.entries(JSON.parse(readFileSync(file, "utf8")))) {
      assert.ok(key in english, `${code}: ${key}`)
      assert.deepEqual(String(value).match(/%\d/g)?.sort() ?? [], key.match(/%\d/g)?.sort() ?? [], `${code}: ${key}`)
    }
  }
})
