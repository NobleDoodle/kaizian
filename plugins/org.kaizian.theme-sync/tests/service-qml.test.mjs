// Service.qml: every root.<name> it reads is a property or function it declares. A name with a
// hyphen in it is JavaScript subtraction (root.kaizian - theme - sync), an error only at run time,
// which qmllint does not report.
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"

const source = readFileSync(new URL("../Service.qml", import.meta.url), "utf8")
  .replace(/\/\/.*$/gm, "").replace(/"(?:\\.|[^"\\])*"/g, '""')

test("Service.qml reads only what it declares", () => {
  const declared = new Set([
    ...[...source.matchAll(/^\s*(?:readonly\s+)?property\s+\w+\s+([\w-]+)\s*:/gm)].map(m => m[1]),
    ...[...source.matchAll(/^\s*function\s+([\w-]+)\s*\(/gm)].map(m => m[1]),
    "visible",
  ])
  for (const name of declared) assert.match(name, /^[A-Za-z_]\w*$/, `not an identifier: ${name}`)
  const used = [...source.matchAll(/\broot\.([\w-]+)/g)].map(m => m[1])
  assert.ok(used.length > 0)
  for (const name of used) assert.ok(declared.has(name), `root.${name} is not declared`)
})
