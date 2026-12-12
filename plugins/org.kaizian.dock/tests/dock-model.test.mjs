import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import Module from "node:module"
import { dirname } from "node:path"
import { fileURLToPath } from "node:url"
import { test } from "node:test"

const modelUrl = new URL("../DockModel.js", import.meta.url)
const modelPath = fileURLToPath(modelUrl)
const exported = [
  "DEFAULT_PINNED", "VALID_POSITIONS", "VALID_MODES", "VALID_VISIBILITIES",
  "normalizeAppKey", "normalizePinnedList", "normalizeLayout",
  "barHasTaskbar", "minimizeSupported", "parseWorkspaceModes", "workspaceFloats", "dockShown",
  "resolveEntryForAppId", "buildItems", "visiblePins",
  "dockObstructedByWindows", "pointerInVicinity"
]
const source = readFileSync(modelUrl, "utf8")
  .replace(/^\.pragma library\r?$/m, "")
  + `\nmodule.exports = { ${exported.join(", ")} }\n`

const compiled = new Module(modelPath, null)
compiled.filename = modelPath
compiled.paths = Module._nodeModulePaths(dirname(modelPath))
compiled._compile(source, modelPath)
const model = compiled.exports

test("normalizeLayout fills defaults and rejects invalid enum values", () => {
  const def = model.normalizeLayout({})
  assert.equal(def.preset, "kaizian")
  assert.equal(def.dock.enabled, false)
  assert.equal(def.dock.position, "bottom")
  assert.equal(def.dock.mode, "floating")
  assert.equal(def.dock.visibility, "intellihide")
  assert.equal(def.dock.iconSize, 44)
  assert.equal(def.dock.showLauncher, true)
  assert.equal(def.taskbar.showLabels, false)
  assert.equal(def.taskbar.iconSize, 22)

  const custom = model.normalizeLayout({
    preset: " MacOS ",
    dock: { enabled: true, position: "LEFT", mode: "PANEL", visibility: "always", iconSize: 99, showLauncher: false, pinned: ["brave-origin.desktop", "brave-origin"] },
    taskbar: { showLabels: true, iconSize: 10 }
  })
  assert.equal(custom.preset, "macos")
  assert.equal(custom.dock.enabled, true)
  assert.equal(custom.dock.position, "left")
  assert.equal(custom.dock.mode, "panel")
  assert.equal(custom.dock.visibility, "always")
  assert.equal(custom.dock.iconSize, 64)
  assert.equal(custom.dock.showLauncher, false)
  assert.deepEqual(Array.from(custom.dock.pinned), ["brave-origin"])
  assert.equal(custom.taskbar.showLabels, true)
  assert.equal(custom.taskbar.iconSize, 16)
})

test("buildItems keeps installed pinned entries first, groups windows, and separates running apps", () => {
  const entries = [
    { id: "org.gnome.Nautilus", name: "Files", icon: "system-file-manager", startupClass: "", execString: "", noDisplay: false },
    { id: "kaizian-browser", name: "Brave Origin", icon: "brave-origin", startupClass: "brave-origin", execString: "", noDisplay: false },
    { id: "kaizian-terminal", name: "Ghostty", icon: "com.mitchellh.ghostty", startupClass: "ghostty", execString: "", noDisplay: false },
    { id: "hidden-helper", name: "Helper", icon: "helper", startupClass: "", execString: "", noDisplay: true }
  ]
  const toplevels = [
    { address: "0x101", appId: "brave-origin", title: "Docs", workspaceId: 1 },
    { address: "0x102", appId: "brave-origin", title: "Git", workspaceId: 2 },
    { address: "0x201", appId: "ghostty", title: "fish", workspaceId: 1 },
    { address: "0x301", appId: "hidden-helper", title: "Hidden", workspaceId: 1 }
  ]

  const items = model.buildItems(["org.gnome.Nautilus", "missing-app", "kaizian-browser"], entries, toplevels, "0x201")
  assert.equal(items.length, 3)

  assert.equal(items[0].id, "org.gnome.Nautilus")
  assert.equal(items[0].pinned, true)
  assert.equal(items[0].running, false)
  assert.equal(items[0].separatorBefore, false)

  assert.equal(items[1].id, "kaizian-browser")
  assert.equal(items[1].pinned, true)
  assert.equal(items[1].running, true)
  assert.equal(items[1].active, false)
  assert.equal(items[1].windowCount, 2)
  assert.deepEqual(Array.from(items[1].addresses), ["0x101", "0x102"])

  assert.equal(items[2].id, "kaizian-terminal")
  assert.equal(items[2].pinned, false)
  assert.equal(items[2].running, true)
  assert.equal(items[2].active, true)
  assert.equal(items[2].separatorBefore, true)
})

test("dockObstructedByWindows only triggers when mapped windows overlap dock region", () => {
  const bottomDock = { x: 700, y: 920, width: 520, height: 64 }

  // Floating window cleanly above the dock does not obstruct
  assert.equal(
    model.dockObstructedByWindows(bottomDock, [
      { mapped: true, hidden: false, at: [200, 120], size: [1100, 720] }
    ], 4),
    false
  )

  // Tiled or low window touching dock cushion obstructs
  assert.equal(
    model.dockObstructedByWindows(bottomDock, [
      { mapped: true, hidden: false, at: [10, 50], size: [1900, 930] }
    ], 4),
    true
  )

  // Hidden/unmapped windows do not obstruct
  assert.equal(
    model.dockObstructedByWindows(bottomDock, [
      { mapped: false, hidden: false, at: [10, 50], size: [1900, 930] },
      { mapped: true, hidden: true, at: [10, 50], size: [1900, 930] }
    ], 4),
    false
  )

  // Missing geometry falls back safely to obstructing
  assert.equal(
    model.dockObstructedByWindows(bottomDock, [
      { mapped: true, hidden: false, at: null, size: null }
    ], 4),
    true
  )
})

test("pointerInVicinity holds dock open in lower band and across edges", () => {
  const mon = { x: 0, y: 0, width: 1920, height: 1080 }
  const span = { start: 700, length: 520 }

  // Anywhere in lower 156px around dock stays revealed
  assert.equal(model.pointerInVicinity("bottom", { x: 960, y: 950 }, mon, span, 156, 160), true)
  assert.equal(model.pointerInVicinity("bottom", { x: 600, y: 1070 }, mon, span, 156, 160), true)
  // Higher up on the screen hides
  assert.equal(model.pointerInVicinity("bottom", { x: 960, y: 700 }, mon, span, 156, 160), false)
  // Outside monitor hides
  assert.equal(model.pointerInVicinity("bottom", { x: 2050, y: 1000 }, mon, span, 156, 160), false)

  // Left and top edge checks
  assert.equal(model.pointerInVicinity("left", { x: 90, y: 540 }, mon, { start: 200, length: 500 }, 140, 120), true)
  assert.equal(model.pointerInVicinity("left", { x: 260, y: 540 }, mon, { start: 200, length: 500 }, 140, 120), false)
  assert.equal(model.pointerInVicinity("top", { x: 960, y: 80 }, mon, span, 140, 160), true)
})

test("minimize needs a dock, a taskbar or the dock on floating workspaces", () => {
  const off = model.normalizeLayout({}).dock
  assert.equal(off.onFloating, false)
  assert.equal(model.minimizeSupported(off, false), false)
  assert.equal(model.minimizeSupported(off, true), true)
  assert.equal(model.minimizeSupported(model.normalizeLayout({ dock: { enabled: true } }).dock, false), true)
  assert.equal(model.minimizeSupported(model.normalizeLayout({ dock: { onFloating: true } }).dock, false), true)
})

test("barHasTaskbar looks in the bar's sections only", () => {
  assert.equal(model.barHasTaskbar({ layout: { left: [{ id: "kaizian.menu" }], center: [{ id: "org.kaizian.dock" }] } }), true)
  assert.equal(model.barHasTaskbar({ layout: { left: [{ id: "kaizian.menu" }] }, plugins: [{ id: "org.kaizian.dock" }] }), false)
  assert.equal(model.barHasTaskbar(null), false)
})

test("a workspace floats by its own mode, or else by the default", () => {
  const modes = model.parseWorkspaceModes('/s/1.lua:mode = "floating"\n/s/2.lua:mode = "dwindle"\n/s/default.lua:default = "floating"\njunk\n')
  assert.deepEqual(modes, { 1: "floating", 2: "dwindle", default: "floating" })
  assert.equal(model.workspaceFloats(modes, 1), true)
  assert.equal(model.workspaceFloats(modes, 2), false)
  assert.equal(model.workspaceFloats(modes, 3), true)
  assert.equal(model.workspaceFloats({}, 1), false)
})

test("dockShown follows floating workspaces, and always shows minimized windows somewhere", () => {
  const off = { enabled: false, onFloating: false }
  const dyn = { enabled: false, onFloating: true }
  assert.equal(model.dockShown({ enabled: true }, false, false, 0), true)
  assert.equal(model.dockShown(off, false, true, 0), false)
  assert.equal(model.dockShown(dyn, false, true, 0), true)
  assert.equal(model.dockShown(dyn, false, false, 0), false)
  assert.equal(model.dockShown(dyn, true, true, 3), false)
  assert.equal(model.dockShown(off, false, false, 1), true)
})

test("visiblePins hides the AI launchers with No AI, and keeps them stored", () => {
  const pins = ["org.gnome.Nautilus", "kaizian-agent", "kaizian-agent-claude.desktop", "ChatGPT", "Claude Chat", "kaizian-calc"]
  assert.deepEqual(model.visiblePins(pins, true), ["org.gnome.Nautilus", "kaizian-calc"])
  assert.deepEqual(model.visiblePins(pins, false), ["org.gnome.Nautilus", "kaizian-agent", "kaizian-agent-claude", "ChatGPT", "Claude Chat", "kaizian-calc"])
  assert.equal(model.visiblePins(undefined, true).indexOf("kaizian-agent"), -1)
  assert.notEqual(model.visiblePins(undefined, false).indexOf("kaizian-agent"), -1)
})
