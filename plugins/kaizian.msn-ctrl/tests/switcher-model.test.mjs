import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../SwitcherModel.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const model = {}
vm.createContext(model)
vm.runInContext(source, model, { filename: "SwitcherModel.js" })

const addresses = list => Array.from(list, client => client.address)
const win = (address, workspace, focusHistoryID, extra = {}) => ({
  address, monitor: 0, mapped: true, acceptsInput: true, focusHistoryID,
  workspace: typeof workspace === "object" ? workspace : { id: workspace, name: String(workspace) },
  ...extra
})
const minimized = { id: -98, name: "special:minimized" }

test("cycles every window on every workspace and monitor, most recently used first", () => {
  const clients = [
    win("0x3", 1, 3),
    win("0x1", 2, 0, { monitor: 1 }),
    win("0x2", 7, 1, { monitor: 2 }),
    win("0x4", 1, 2, { mapped: false }),
    win("0x5", 1, 1, { acceptsInput: false }),
    win("0x6", 1, -1),
    win("0x7", minimized, 4),
    win("0x8", { id: -99, name: "special:scratchpad" }, 5)
  ]

  // The current window (focus history 0) leads; unranked windows go last.
  assert.deepEqual(addresses(model.switchableClients(clients)),
    ["0x1", "0x2", "0x3", "0x7", "0x8", "0x6"])
  assert.deepEqual(addresses(model.switchableClients(clients, { onlyWorkspace: false, workspace: 1 })),
    ["0x1", "0x2", "0x3", "0x7", "0x8", "0x6"])
})

test("excludes hidden clients", () => {
  const clients = [
    win("0x1", 2, 0, { hidden: true }),
    win("0x2", 2, 1, { hidden: false })
  ]
  assert.deepEqual(addresses(model.switchableClients(clients)), ["0x2"])
})

test("only this workspace: the active workspace's windows plus the minimized ones", () => {
  const clients = [
    win("0x1", 3, 1),
    win("0x2", 5, 0),
    win("0x3", 3, 2, { monitor: 2 }),
    win("0x4", { id: -99, name: "special:scratchpad" }, 3),
    win("0x5", minimized, 4),
    win("0x6", minimized, 0.5)
  ]

  assert.deepEqual(addresses(model.switchableClients(clients, { onlyWorkspace: true, workspace: 3 })),
    ["0x6", "0x1", "0x3", "0x5"])
  assert.deepEqual(addresses(model.switchableClients(clients, { onlyWorkspace: true, workspace: -99 })),
    ["0x6", "0x4", "0x5"])
  // No known workspace: the minimized ones are all that is certain.
  assert.deepEqual(addresses(model.switchableClients(clients, { onlyWorkspace: true })),
    ["0x6", "0x5"])
})

test("equal focus ranks fall back to a stable order", () => {
  const clients = [
    win("0xb", 1, 2, { stableId: "b" }),
    win("0xa", 1, 2, { stableId: "a" }),
    win("0xc", 1, 2)
  ]
  assert.deepEqual(addresses(model.switchableClients(clients)), ["0xc", "0xa", "0xb"])
})

test("normalizes native toplevels and caps candidates", () => {
  const clients = Array.from({ length: 300 }, (_, index) => ({
    address: "0x" + (index + 1).toString(16),
    workspace: { id: 4, name: "4" },
    monitor: { id: 7 },
    lastIpcObject: {
      address: "0x" + (index + 1).toString(16),
      stableId: String(index + 100),
      mapped: true,
      hidden: false,
      acceptsInput: true,
      focusHistoryID: index
    }
  }))
  const result = model.switchableClients({ values: clients })
  assert.equal(result.length, 256)
  assert.equal(model.stableId(result[0]), "100")
  assert.equal(model.stableId(result[255]), "355")
  assert.equal(model.switchableClients({ values: clients }, null, 12).length, 12)
  const qmlList = { 0: clients[0], length: 1 }
  assert.equal(model.switchableClients(qmlList, { onlyWorkspace: true, workspace: 4 }).length, 1)
})

test("revalidates stable identity and current scope", () => {
  const client = {
    address: "0x1",
    workspace: { id: 3, name: "3" },
    monitor: { id: 2 },
    lastIpcObject: {
      stableId: "42", mapped: true, hidden: false, acceptsInput: true
    }
  }
  assert.equal(model.findSwitchableByStableId([client], "42"), client)
  assert.equal(model.findSwitchableByStableId([client], "42", { onlyWorkspace: true, workspace: 3 }), client)
  assert.equal(model.findSwitchableByStableId([client], "42", { onlyWorkspace: true, workspace: 4 }), null)
  assert.equal(model.findSwitchableByStableId([client], "0x2a"), null)
  assert.equal(model.findSwitchableByStableId([client], "43"), null)
})

test("recognizes a minimized window by its special workspace, native or IPC", () => {
  assert.equal(model.isMinimized(win("0x1", minimized, 0)), true)
  assert.equal(model.isMinimized(win("0x1", 1, 0)), false)
  assert.equal(model.isMinimized(win("0x1", { id: -99, name: "special:scratchpad" }, 0)), false)
  // A native toplevel whose workspace object is not resolved yet: the IPC record.
  assert.equal(model.isMinimized({
    address: "1", workspace: null,
    lastIpcObject: { workspace: { id: -98, name: "special:minimized" } }
  }), true)
  assert.equal(model.isMinimized({ address: "1", lastIpcObject: { workspace: 3 } }), false)
})

test("scratchpad windows can be left out; minimized ones never are", () => {
  const scratch = { id: -99, name: "special:scratchpad" }
  const clients = [
    win("0x1", 3, 0),
    win("0x2", scratch, 1),
    win("0x3", minimized, 2),
    win("0x4", { id: -97, name: "special:qconsole" }, 3),
    win("0x5", 5, 4)
  ]
  assert.equal(model.isScratchpad(clients[1]), true)
  assert.equal(model.isScratchpad(clients[2]), false)
  assert.equal(model.isScratchpad(clients[0]), false)
  assert.deepEqual(addresses(model.switchableClients(clients, { scratchpads: true, workspace: 3 })),
    ["0x1", "0x2", "0x3", "0x4", "0x5"])
  assert.deepEqual(addresses(model.switchableClients(clients, { scratchpads: false, workspace: 3 })),
    ["0x1", "0x3", "0x5"])
  // Opened from a scratchpad, its own windows stay.
  assert.deepEqual(addresses(model.switchableClients(clients, { scratchpads: false, workspace: -99 })),
    ["0x1", "0x2", "0x3", "0x5"])
  // Only this workspace already leaves them out, whatever the switch says.
  assert.deepEqual(addresses(model.switchableClients(clients,
    { onlyWorkspace: true, scratchpads: true, workspace: 3 })), ["0x1", "0x3"])
  assert.equal(model.findSwitchableByStableId(
    [win("0x2", scratch, 1, { stableId: "2a" })], "2a", { scratchpads: false, workspace: 3 }), null)
})

test("reads Alt-Tab's switches from the plugin's bar entry", () => {
  const bar = entry => ({ layout: {
    left: [{ id: "kaizian.menu" }, { id: "kaizian.msn-ctrl", ...entry }],
    right: [{ id: "jrmmhm.pocket", members: ["kaizian.msn-ctrl"] }, "kaizian.clock"]
  } })
  const read = config => {
    const settings = model.switcherSettings(config, "kaizian.msn-ctrl")
    return [settings.onlyWorkspace, settings.scratchpads]
  }
  assert.deepEqual(read(bar({})), [false, true])
  assert.deepEqual(read(bar({ altTabOnlyThisWorkspace: true })), [true, true])
  assert.deepEqual(read(bar({ altTabScratchpads: false })), [false, false])
  assert.deepEqual(read(bar({ altTabOnlyThisWorkspace: "true", altTabScratchpads: "false" })), [false, true])
  assert.deepEqual(read({ layout: { left: [] } }), [false, true])
  assert.deepEqual(read(null), [false, true])
  assert.deepEqual(read({ layout: "x" }), [false, true])
})

const batch = (active, inactive, blur) => [
  JSON.stringify({ option: "decoration:active_opacity", float: active, set: true }),
  JSON.stringify({ option: "decoration:inactive_opacity", float: inactive, set: true }),
  JSON.stringify({ option: "decoration:blur:enabled", bool: blur, set: true })
].join("\n\n\n")

test("reads Hyprland's opacity and blur from one batch of options", () => {
  const look = model.parseHyprLook(batch(0.98, 0.95, true))
  assert.equal(look.activeOpacity, 0.98)
  assert.equal(look.inactiveOpacity, 0.95)
  assert.equal(look.blur, true)
  assert.equal(model.parseHyprLook(batch(1, 1, false)).blur, false)
  // The older int form of a bool, and values out of range.
  const odd = model.parseHyprLook('{"option":"decoration:blur:enabled","int":1}\n\n'
    + '{"option":"decoration:active_opacity","float":7}')
  assert.equal(odd.blur, true)
  assert.equal(odd.activeOpacity, 1)
})

test("keeps the last look when Hyprland does not answer", () => {
  const previous = { activeOpacity: 0.9, inactiveOpacity: 0.8, blur: true }
  for (const text of ["", "not json", "{}", '{"option":"decoration:active_opacity","float":"x"}']) {
    const look = model.parseHyprLook(text, previous)
    assert.equal(look.activeOpacity, 0.9)
    assert.equal(look.inactiveOpacity, 0.8)
    assert.equal(look.blur, true)
  }
  const fresh = model.parseHyprLook("")
  assert.equal(fresh.activeOpacity, 1)
  assert.equal(fresh.blur, false)
})

test("the panel is see-through with blur behind it and nearly opaque without", () => {
  const blurred = model.panelAlpha({ activeOpacity: 1, inactiveOpacity: 1, blur: true })
  const plain = model.panelAlpha({ activeOpacity: 1, inactiveOpacity: 1, blur: false })
  assert.equal(blurred, 0.72)
  assert.equal(plain, 0.96)
  // Hyprland's active window opacity scales it, within readable bounds.
  assert.ok(Math.abs(model.panelAlpha({ activeOpacity: 0.9, blur: false }) - 0.864) < 1e-9)
  assert.ok(model.panelAlpha({ activeOpacity: 0, blur: true }) >= 0.3)
  assert.equal(model.panelAlpha(null), 0.96)
})

test("cards are drawn at the active or the inactive window opacity", () => {
  const look = { activeOpacity: 0.98, inactiveOpacity: 0.8, blur: true }
  assert.equal(model.cardOpacity(look, true), 0.98)
  assert.equal(model.cardOpacity(look, false), 0.8)
  assert.equal(model.cardOpacity({ activeOpacity: 1, inactiveOpacity: 0.1 }, false), 0.4)
  assert.equal(model.cardOpacity(null, false), 1)
})

const gridOptions = {
  maxWidth: 900, maxHeight: 600, previewHeight: 180, minPreviewHeight: 90,
  labelHeight: 40, cardPadding: 8, spacing: 10
}
const hd = { width: 1920, height: 1080 }

test("the grid wraps into centered rows, each preview as wide as its window", () => {
  const layout = model.gridLayout(
    [hd, { width: 800, height: 1000 }, { width: 1200, height: 800 }, hd, { width: 600, height: 400 }],
    gridOptions)
  assert.equal(layout.rows, 2)
  assert.equal(layout.previewHeight, 180)
  assert.equal(layout.cardHeight, 180 + 40 + 16)
  assert.deepEqual(Array.from(layout.cells, cell => cell.row), [0, 0, 0, 1, 1])
  // 16:9 at 180 high is 320 wide, plus the card's padding.
  assert.equal(layout.cells[0].width, 336)
  assert.equal(layout.cells[1].width, 144 + 16)
  assert.equal(layout.cells[1].x, 336 + 10)
  assert.equal(layout.width, 802)
  assert.equal(layout.height, 236 * 2 + 10)
  // The shorter second row sits in the middle.
  const second = layout.cells.filter(cell => cell.row === 1)
  const rowWidth = second[1].x + second[1].width - second[0].x
  assert.equal(second[0].x, Math.round((802 - rowWidth) / 2))
  assert.equal(second[0].y, 246)
  assert.equal(layout.scrolls, false)
  for (const cell of layout.cells) assert.ok(cell.x + cell.width <= gridOptions.maxWidth)
})

test("one window and no window lay out without rows to wrap", () => {
  const one = model.gridLayout([hd], gridOptions)
  assert.equal(one.rows, 1)
  assert.equal(one.width, 336)
  assert.equal(one.cells[0].x, 0)
  const none = model.gridLayout([], gridOptions)
  assert.equal(none.rows, 0)
  assert.equal(none.cells.length, 0)
  assert.equal(none.height, 0)
  // A window that reports no size is drawn 16:9.
  assert.equal(model.gridLayout([{}], gridOptions).cells[0].width, 336)
})

test("extreme window shapes are held to a readable card", () => {
  const layout = model.gridLayout(
    [{ width: 3000, height: 100 }, { width: 100, height: 3000 }], gridOptions)
  assert.equal(layout.cells[0].width, Math.round(180 * 2.2) + 16)
  assert.equal(layout.cells[1].width, Math.round(180 * 0.6) + 16)
})

test("many windows shrink the previews to fit, then scroll", () => {
  const some = model.gridLayout(Array.from({ length: 12 }, () => hd), gridOptions)
  assert.ok(some.previewHeight < 180 && some.previewHeight >= 90)
  assert.ok(some.height <= gridOptions.maxHeight)
  assert.equal(some.scrolls, false)

  const many = model.gridLayout(Array.from({ length: 60 }, () => hd), gridOptions)
  assert.equal(many.previewHeight, 90)
  assert.equal(many.scrolls, true)
  assert.ok(many.height > gridOptions.maxHeight)
  assert.equal(many.cells.length, 60)
})

test("Up and Down go to the nearest card in the next row, wrapping", () => {
  const layout = model.gridLayout(
    [hd, { width: 800, height: 1000 }, { width: 1200, height: 800 }, hd, { width: 600, height: 400 }],
    gridOptions)
  assert.equal(model.rowNeighbor(layout, 0, 1), 3)
  assert.equal(model.rowNeighbor(layout, 2, 1), 4)
  assert.equal(model.rowNeighbor(layout, 4, -1), 2)
  assert.equal(model.rowNeighbor(layout, 3, -1), 0)
  // From the last row, Down wraps to the first.
  assert.equal(model.rowNeighbor(layout, 3, 1), 0)
  // One row: nowhere to go.
  const single = model.gridLayout([hd, hd], gridOptions)
  assert.equal(model.rowNeighbor(single, 1, 1), 1)
  assert.equal(model.rowNeighbor(single, -1, 1), -1)
  assert.equal(model.rowNeighbor(layout, 99, 1), 99)
})

test("restricts untrusted icon fallbacks to theme identifiers", () => {
  assert.equal(model.safeIconName("com.example.App-1"), "com.example.App-1")
  assert.equal(model.safeIconName("file:///tmp/bomb.svg"), "application-x-executable")
  assert.equal(model.safeIconName("image://provider/payload"), "application-x-executable")
  assert.equal(model.safeIconName("/tmp/bomb.svg"), "application-x-executable")
  assert.equal(model.safeIconName("https://example.test/icon"), "application-x-executable")
})

test("prefers class identity before title fallback", () => {
  const rows = [
    { entry: { id: "discord", name: "Discord", icon: "discord" } },
    { entry: { id: "com.mitchellh.ghostty", name: "Ghostty", icon: "ghostty" } },
    { entry: { id: "Zoom", name: "Zoom", icon: "zoom" } }
  ]
  assert.equal(
    model.desktopEntry(rows, "com.mitchellh.ghostty", "com.mitchellh.ghostty", "Discord").name,
    "Ghostty")
  assert.equal(model.desktopEntry(rows, "", "unknown-app", "Zoom").name, "Zoom")
})

test("starts on the next MRU window and wraps in both directions", () => {
  assert.equal(model.initialIndex(1, 4), 1)
  assert.equal(model.initialIndex(-1, 4), 3)
  assert.equal(model.initialIndex(1, 1), 0)
  assert.equal(model.initialIndex(1, 0), -1)
  assert.equal(model.nextIndex(3, 1, 4), 0)
  assert.equal(model.nextIndex(0, -1, 4), 3)
})

test("turns application classes into readable fallback labels", () => {
  assert.equal(model.classLabel("com.mitchellh.ghostty"), "Ghostty")
  assert.equal(model.classLabel("org.example.my_app"), "My App")
  assert.equal(model.classLabel(""), "Application")
})

test("normalizes titles without breaking short labels", () => {
  assert.equal(model.shortenedTitle("  A   useful title  ", 20), "A useful title")
  assert.equal(model.shortenedTitle("A very long window title", 10), "A very lo…")
})

test("truncates by Unicode code point", () => {
  assert.equal(model.shortenedTitle("😀😀😀", 2), "😀…")
})

test("matches desktop entries by StartupWMClass and executable name", () => {
  const rows = [
    { id: "userapp-Floorp-Z2YEW3", name: "Chat", startupClass: "chrome-chat.example-Default", icon: "chat" },
    { id: "org.example.Tool", name: "Tool", command: ["/usr/bin/tooltip"], icon: "tool" },
  ]
  assert.equal(model.desktopEntry(rows, "chrome-chat.example-Default", "", "").icon, "chat")
  assert.equal(model.desktopEntry(rows, "", "tooltip", "").icon, "tool")
  assert.equal(model.safeIconName("Foot"), "foot")
})
