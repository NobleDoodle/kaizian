import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"

const service = readFileSync(new URL("../Service.qml", import.meta.url), "utf8")
const apply = service.match(/function applyLua\(\)\s*\{([\s\S]*?)\n  \}\n\n  function cleanupLua/)?.[1] || ""
const cleanup = service.match(/function cleanupLua\(\)\s*\{([\s\S]*?)\n  \}\n\n  function queueApply/)?.[1] || ""

test("Control-Up only opens and Control-Down only closes Workspaces", () => {
  assert.match(apply, /hl\.bind\("CTRL \+ UP"/)
  assert.match(apply, /shell summon kaizian\.msn-ctrl/)
  assert.match(apply, /description = "Open Workspaces"/)
  assert.match(apply, /hl\.bind\("CTRL \+ DOWN"/)
  assert.match(apply, /shell hide kaizian\.msn-ctrl/)
  assert.match(apply, /description = "Close Workspaces"/)
  assert.doesNotMatch(apply, /CTRL \+ UP[\s\S]{0,220}?shell toggle kaizian\.msn-ctrl/)
})

test("three-finger gestures open upward and go to the shown space downward", () => {
  assert.match(apply, /direction = "up"/)
  assert.match(apply, /action = function\(\)[\s\S]*?shell summon kaizian\.msn-ctrl/)
  assert.match(apply, /direction = "down"[\s\S]*?shell call kaizian\.msn-ctrl activateDisplayed/)
})

test("cleanup retires both global shortcuts and gestures", () => {
  assert.match(cleanup, /hl\.unbind\("CTRL \+ UP"\)/)
  assert.match(cleanup, /hl\.unbind\("CTRL \+ DOWN"\)/)
  assert.match(cleanup, /direction = "up"[\s\S]*?action = "unset"/)
  assert.match(cleanup, /direction = "down"[\s\S]*?action = "unset"/)
})
