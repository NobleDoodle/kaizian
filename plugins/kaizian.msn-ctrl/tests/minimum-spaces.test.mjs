import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import test from "node:test"

const read = (name) => readFileSync(new URL(`../${name}`, import.meta.url), "utf8")
const service = read("Service.qml")
const overview = read("Overview.qml")
const bar = read("BarWidget.qml")

test("the overview and the bar draw the spaces the service keeps", () => {
  assert.match(service, /WindowModel\.keptSpaces\(monitors, live, root\.managedWorkspaceIds\)/)
  for (const qml of [overview, bar])
    assert.match(qml, /spaceService\.managedWorkspaceIds\.concat\(.*spaceService\.keptFor\(/)
  assert.match(overview, /root\.keptWorkspaceIds, root\.spaceBlock\)/)
})

test("Hyprland is told again after a change and after a config reload", () => {
  assert.match(service, /onKeptSpacesLuaChanged: root\.queueKeep\(\)/)
  assert.match(service, /name === "configreloaded"\) \{[\s\S]*?root\.queueReady\(\)\s*root\.queueKeep\(\)/)
  assert.match(service, /keepProcess\.command = Util\.trustedArgv\(\["hyprctl", "eval",\s*'_G\.kaizian_workspaces_owner = "' \+ root\.ownerToken \+ '"\\n' \+ root\.keptSpacesLua\]\)/)
})

test("the last two spaces have no remove button, and adding one saves the spare", () => {
  assert.match(overview, /root\.workspaceIds\.length > WindowModel\.MIN_SPACES/)
  const add = overview.match(/function addWorkspace\(\) \{[\s\S]*?\n  \}/)?.[0] || ""
  assert.match(add, /var nextManaged = root\.keptWorkspaceIds\.slice\(\)/)
})
