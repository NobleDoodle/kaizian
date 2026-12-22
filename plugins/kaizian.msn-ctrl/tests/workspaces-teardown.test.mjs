import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"

const service = readFileSync(new URL("../Service.qml", import.meta.url), "utf8")
const teardown = service.match(/Component\.onDestruction:\s*\{([\s\S]*?)\n  \}\n\}/)?.[1] || ""
const ready = service.match(/function readyLua\(\)\s*\{([\s\S]*?)\n  \}\n/)?.[1] || ""
const cleanup = service.match(/function cleanupLua\(\)\s*\{([\s\S]*?)\n  \}\n/)?.[1] || ""

test("start marks the overview ready for the default bindings, and rebinds nothing", () => {
  assert.match(ready, /'_G\.kaizian_workspaces_ready = true'/)
  assert.match(ready, /'_G\.kaizian_workspaces_owner = owner'/)
  assert.doesNotMatch(service, /hl\.(un)?bind\(|hl\.gesture\(/, "keys and swipes are default bindings")
})

test("teardown is one eval of the cleanup, and never reloads Hyprland's config", () => {
  assert.match(teardown, /Util\.trustedArgv\(\["hyprctl", "eval", root\.cleanupLua\(\)\]\)/)
  assert.equal((teardown.match(/execDetached/g) || []).length, 1)
  assert.doesNotMatch(service, /hyprctl reload|"reload"/)
})

test("cleanup is the owner's alone: it clears the flag, resets only its submap, lets kept spaces go", () => {
  assert.match(cleanup, /'if _G\.kaizian_workspaces_owner == owner then'/)
  assert.match(cleanup, /'  _G\.kaizian_workspaces_ready = nil'/)
  assert.match(cleanup, /hl\.get_current_submap\(\) == "kaizian-workspaces-alt-tab"/)
  assert.match(cleanup, /persistent = false/)
  assert.match(cleanup, /'  _G\.kaizian_workspaces_kept_spaces = nil'/)
})

test("a config reload sets the flag again and cancels a switch on screen", () => {
  const handler = service.match(/if \(name === "configreloaded"\) \{([\s\S]*?)\n      \}/)?.[1] || ""
  assert.match(handler, /callIfLoaded\("kaizian\.msn-ctrl", "cancel", "config-reload"\)/)
  assert.match(handler, /root\.queueReady\(\)/)
})
