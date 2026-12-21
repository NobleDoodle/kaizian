import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import Module from "node:module"
import { dirname } from "node:path"
import { fileURLToPath } from "node:url"
import { test } from "node:test"

// Compile the real WindowModel.js through Node's CommonJS compiler so V8
// attributes coverage to the plugin file itself. `.pragma library` is a QML
// directive; blank it out (keeping the line) so line numbers stay aligned.
const modelUrl = new URL("../WindowModel.js", import.meta.url)
const modelPath = fileURLToPath(modelUrl)
const exported = [
  "MAX_SELECTED_GRID_CAPTURES", "MAX_WORKSPACE_THUMBNAIL_CAPTURES",
  "numberOr", "valuesOf", "metadata", "workspaceId", "monitorId",
  "historyRank", "stableAddress", "isVisibleToplevel", "visibleToplevels",
  "desktopToplevels", "boundedFront", "boundedBackStack",
  "selectedGridCaptureModel", "workspaceThumbnailCaptureModel",
  "workspaceThumbnailRect", "workspaceIds", "gridColumns",
  "nextGridIndex", "nextFreeWorkspaceId", "moveArrayValue", "reassignPlan",
  "removalNeighbor", "remapWorkspaceIds", "normalizedSpaceName",
  "remapSpaceNames", "spaceCardIndexAt", "shortenedTitle",
  "spatialNeighborIndex", "BAR_STYLES", "BAR_SPACES_MODES", "DEFAULT_BAR_STYLE", "DEFAULT_BAR_SPACES_MODE", "normalizedSettings", "nextBarStyle", "nextBarSpacesMode", "barWorkspaceIds", "MIN_SPACES", "isSpaceId", "spaceBlock", "spaceSlot", "normalizedSpaceIds", "keptSpaces", "keptSpacesLua", "hyprBorderGradient", "hyprGradientLine", "hyprOuterRadius", "superellipseRectPath", "hyprBorderPath", "hyprAnimation", "workspaceSlideLeft", "workspaceSwitchMotion",
  "FLOATING_WORKSPACE_TAG", "hasTag", "isFloatingSpace", "copyRect", "overlapAmount",
  "rectsOverlap", "spreadRects", "rectsBounds", "clamp", "fitRects", "rowRects", "fanOutRects"
]

const source = readFileSync(modelUrl, "utf8")
  .replace(/^\.pragma library\r?$/m, "")
  + `\nmodule.exports = { ${exported.join(", ")} }\n`

const compiled = new Module(modelPath, null)
compiled.filename = modelPath
compiled.paths = Module._nodeModulePaths(dirname(modelPath))
compiled._compile(source, modelPath)

const model = compiled.exports

function toplevel(address, workspace, monitor, focusHistoryID, overrides = {}) {
  return {
    address,
    wayland: {},
    workspace: { id: workspace },
    monitor: { id: monitor },
    lastIpcObject: {
      mapped: true,
      hidden: false,
      acceptsInput: true,
      focusHistoryID,
      ...overrides
    }
  }
}

test("normalizes raw IPC fallback metadata", () => {
  assert.equal(model.numberOr("7", -1), 7)
  assert.equal(model.numberOr("not-a-number", -1), -1)
  assert.deepEqual(model.valuesOf({ values: [1, 2] }), [1, 2])
  assert.equal(Object.keys(model.metadata(null)).length, 0)

  assert.equal(model.workspaceId({ lastIpcObject: { workspace: { id: "4" } } }), 4)
  assert.equal(model.workspaceId(null), -1)
  assert.equal(model.monitorId({ lastIpcObject: { monitor: "7" } }), 7)
  assert.equal(model.historyRank({ focusHistoryID: 2 }), 2)
  assert.equal(model.historyRank({ focusHistoryID: -1 }), 2147483647)
  assert.equal(model.stableAddress({ lastIpcObject: { address: "0xa" } }), "0xa")
  assert.equal(model.stableAddress({ lastIpcObject: { stableId: 42 } }), "42")
  assert.equal(model.stableAddress(null), "")
})

test("uses stable addresses when focus history ties", () => {
  const windows = [
    toplevel("0xb", 1, 7, 1),
    toplevel("0xa", 1, 7, 1)
  ]
  assert.deepEqual(
    Array.from(model.visibleToplevels(windows, 1, 7), window => window.address),
    ["0xa", "0xb"]
  )
  assert.deepEqual(
    Array.from(model.desktopToplevels(windows, 1, 7), window => window.address),
    ["0xa", "0xb"]
  )
})

test("filters live toplevels by workspace and monitor and orders them by MRU", () => {
  const windows = [
    toplevel("0x3", 1, 7, 3),
    toplevel("0x1", 1, 7, 0),
    toplevel("0x2", 2, 7, 1),
    toplevel("0x4", 1, 8, 2),
    toplevel("0x5", 1, 7, 1, { hidden: true }),
    { ...toplevel("0x6", 1, 7, 2), wayland: null },
    toplevel("0x7", 1, 7, -1)
  ]

  const result = model.visibleToplevels(windows, 1, 7)
  assert.deepEqual(Array.from(result, window => window.address), ["0x1", "0x3", "0x7"])
})

test("accepts Quickshell's array-like object models", () => {
  const first = toplevel("0x1", 1, 7, 0)
  const second = toplevel("0x2", 1, 7, 1)
  const qmlList = { 0: first, 1: second, length: 2 }

  assert.deepEqual(
    Array.from(model.visibleToplevels(qmlList, 1, 7), window => window.address),
    ["0x1", "0x2"]
  )
})

test("builds back-to-front desktop stacks and includes pinned windows", () => {
  const windows = [
    toplevel("0x1", 1, 7, 0),
    toplevel("0x2", 1, 7, 3),
    toplevel("0x3", 2, 7, 1, { pinned: true }),
    toplevel("0x4", 2, 7, 2),
    toplevel("0x5", 1, 8, 4)
  ]

  assert.deepEqual(
    Array.from(model.desktopToplevels(windows, 1, 7), window => window.address),
    ["0x2", "0x3", "0x1"]
  )
})

test("bounds selected-grid captures and retains a preferred selection", () => {
  const windows = Array.from({ length: 15 }, (_, index) =>
    toplevel("0x" + index.toString(16), 1, 7, index))
  const ordinary = model.selectedGridCaptureModel(windows, 1, 7, "")
  assert.equal(ordinary.items.length, 12)
  assert.equal(ordinary.totalCount, 15)
  assert.equal(ordinary.omittedCount, 3)
  assert.deepEqual(Array.from(ordinary.items, window => window.address),
    windows.slice(0, 12).map(window => window.address))

  const preferred = model.selectedGridCaptureModel(windows, 1, 7, "0xe")
  assert.equal(preferred.items.length, 12)
  assert.equal(preferred.items[11].address, "0xe")
})

test("workspace thumbnail cap keeps the frontmost back-to-front suffix and counts pins", () => {
  const windows = Array.from({ length: 6 }, (_, index) =>
    toplevel("0x" + index.toString(16), 1, 7, index))
  windows.push(toplevel("0xf", 2, 7, 6, { pinned: true }))

  const preview = model.workspaceThumbnailCaptureModel(windows, 1, 7)
  assert.equal(preview.items.length, 4)
  assert.equal(preview.totalCount, 7)
  assert.equal(preview.omittedCount, 3)
  assert.deepEqual(Array.from(preview.items, window => window.address),
    ["0x3", "0x2", "0x1", "0x0"])
  assert.equal(model.MAX_SELECTED_GRID_CAPTURES
    + 10 * model.MAX_WORKSPACE_THUMBNAIL_CAPTURES, 52)
})

test("scales client geometry into a workspace thumbnail", () => {
  const window = toplevel("0x1", 1, 7, 0, {
    at: [200, 100],
    size: [500, 250]
  })
  const rect = JSON.parse(JSON.stringify(model.workspaceThumbnailRect(
    window, { x: 100, y: 50, width: 1000, height: 500 }, 200, 100
  )))

  assert.deepEqual(rect, { x: 20, y: 10, width: 100, height: 50 })
  // A frame wider than the monitor keeps one scale and crops top and bottom.
  const wide = JSON.parse(JSON.stringify(model.workspaceThumbnailRect(
    window, { x: 100, y: 50, width: 1000, height: 500 }, 300, 100
  )))
  assert.deepEqual(wide, { x: 30, y: -10, width: 150, height: 75 })
  // Padding shrinks the scale; a gap trims each side by half of it.
  const padded = JSON.parse(JSON.stringify(model.workspaceThumbnailRect(
    window, { x: 100, y: 50, width: 1000, height: 500 }, 220, 120, 10, 4
  )))
  assert.deepEqual(padded, { x: 32, y: 22, width: 96, height: 46 })
  const tiny = JSON.parse(JSON.stringify(model.workspaceThumbnailRect(
    window, { x: 100, y: 50, width: 1000, height: 500 }, 20, 10, 0, 40
  )))
  assert.deepEqual(tiny, { x: 4.5, y: 2.25, width: 5, height: 2.5 })
  assert.equal(model.workspaceThumbnailRect(window, { width: 0, height: 500 }, 200, 100), null)
  assert.equal(model.workspaceThumbnailRect(
    toplevel("0x2", 1, 7, 0), { width: 1000, height: 500 }, 200, 100
  ), null)
})

test("lists only positive workspaces on the target monitor and retains selection", () => {
  const workspaces = [
    { id: 4, monitor: { id: 7 } },
    { id: 2, monitor: { id: 7 } },
    { id: 3, monitor: { id: 8 } },
    { id: -99, monitor: { id: 7 } },
    { id: 11, monitor: { id: 7 } }
  ]

  assert.deepEqual(Array.from(model.workspaceIds(workspaces, 7, 1)), [1, 2, 4])
  assert.deepEqual(Array.from(model.workspaceIds(workspaces, 7, 4)), [2, 4])
  assert.deepEqual(Array.from(model.workspaceIds(workspaces, 7, 1, [3, 5])), [1, 2, 3, 4, 5])
  assert.deepEqual(Array.from(model.workspaceIds(workspaces, -1, 1, [5])), [1, 2, 3, 4, 5])
})

test("chooses an adaptive grid for normal and ultrawide monitors", () => {
  assert.equal(model.gridColumns(0, 1920, 1080), 0)
  assert.equal(model.gridColumns(1, 1920, 1080), 1)
  assert.equal(model.gridColumns(5, 1920, 1080), 3)
  assert.equal(model.gridColumns(5, 7680, 1600), 5)
  assert.equal(model.gridColumns(4, 800, 1200), 2)
})

test("keyboard navigation wraps and preserves columns across short rows", () => {
  assert.equal(model.nextGridIndex(4, 1, 0, 3, 5), 0)
  assert.equal(model.nextGridIndex(0, -1, 0, 3, 5), 4)
  assert.equal(model.nextGridIndex(1, 0, 1, 3, 5), 4)
  assert.equal(model.nextGridIndex(2, 0, 1, 3, 5), 4)
  assert.equal(model.nextGridIndex(4, 0, 1, 3, 5), 1)
  assert.equal(model.nextGridIndex(-1, 0, 0, 3, 5), 0)
  assert.equal(model.nextGridIndex(0, 1, 0, 0, 0), -1)
})

test("finds the lowest free workspace id within the cap", () => {
  assert.equal(model.nextFreeWorkspaceId([1, 2, 4], 10), 3)
  assert.equal(model.nextFreeWorkspaceId([2, 3], 10), 1)
  assert.equal(model.nextFreeWorkspaceId([1, 2, 3], 3), -1)
  assert.equal(model.nextFreeWorkspaceId([], 10), 1)
  assert.equal(model.nextFreeWorkspaceId([-5, 0, "x"], 10), 1)
})

test("moves a value between positions without mutating the source", () => {
  const ids = [1, 2, 3, 4]
  assert.deepEqual(Array.from(model.moveArrayValue(ids, 0, 2)), [2, 3, 1, 4])
  assert.deepEqual(Array.from(model.moveArrayValue(ids, 3, 0)), [4, 1, 2, 3])
  assert.deepEqual(Array.from(ids), [1, 2, 3, 4])
  assert.equal(model.moveArrayValue(ids, 1, 1), null)
  assert.equal(model.moveArrayValue(ids, 0, 9), null)
  assert.equal(model.moveArrayValue([], 0, 0), null)
})

test("plans a collision-free two-phase workspace renumber", () => {
  const plan = JSON.parse(JSON.stringify(model.reassignPlan([1, 2, 3, 4], [3, 1, 2, 4], 100)))
  assert.deepEqual(plan, [
    { workspace: 3, id: 100 },
    { workspace: 1, id: 101 },
    { workspace: 2, id: 102 },
    { workspace: 100, id: 1 },
    { workspace: 101, id: 2 },
    { workspace: 102, id: 3 }
  ])
  const sparsePlan = JSON.parse(JSON.stringify(
    model.reassignPlan([1, 2, 3], [1, 3, 2], 200, [1, 3])
  ))
  assert.deepEqual(sparsePlan, [
    { workspace: 3, id: 200 },
    { workspace: 200, id: 2 }
  ])
  assert.deepEqual(Array.from(model.reassignPlan([1, 2], [1, 2], 100)), [])
  assert.deepEqual(Array.from(model.reassignPlan([1], [1, 2], 100)), [])
  assert.deepEqual(Array.from(model.reassignPlan([1, 2], [2, 1], 0)), [])
})

test("remaps managed space ids after content reordering", () => {
  assert.deepEqual(
    Array.from(model.remapWorkspaceIds([2, 4], [1, 2, 3, 4], [3, 1, 4, 2])),
    [3, 4]
  )
  assert.deepEqual(Array.from(model.remapWorkspaceIds([], [1, 2], [2, 1])), [])
  assert.deepEqual(Array.from(model.remapWorkspaceIds([1], [1], [1, 2])), [])
})

test("normalizes user-defined space names", () => {
  assert.equal(model.normalizedSpaceName("  Deep   Work  "), "Deep Work")
  assert.equal(model.normalizedSpaceName("   "), "")
  assert.equal(model.normalizedSpaceName("abcdefghijkl", 6), "abcdef")
  assert.equal(model.normalizedSpaceName(null), "")
  assert.equal(model.normalizedSpaceName("<img src=https://example.test/x>"), "img src=https://example.test/x")
})

test("remaps names with workspace content while preserving outside spaces", () => {
  const remapped = JSON.parse(JSON.stringify(model.remapSpaceNames(
    { 1: "Work", 2: "Chat", 3: "   ", 9: "Outside", bad: "Ignored" },
    [1, 2, 3],
    [2, 1, 3]
  )))
  assert.deepEqual(remapped, { 1: "Chat", 2: "Work", 9: "Outside" })

  const unchanged = JSON.parse(JSON.stringify(
    model.remapSpaceNames({ 1: "Work" }, [1], [1, 2])
  ))
  assert.deepEqual(unchanged, { 1: "Work" })
})

test("picks an adjacent neighbor for workspace removal", () => {
  assert.equal(model.removalNeighbor([1, 2, 3], 2), 1)
  assert.equal(model.removalNeighbor([1, 2, 3], 1), 2)
  assert.equal(model.removalNeighbor([1, 2, 3], 3), 2)
  assert.equal(model.removalNeighbor([1], 1), -1)
  assert.equal(model.removalNeighbor([1, 2], 2), -1)
  assert.equal(model.removalNeighbor([1, 2, 3], 9), -1)
})

test("maps space row pointer hits to card indexes and rejects gaps and out-of-bounds", () => {
  const width = 144
  const height = 58
  const spacing = 10

  // Cards cover [0,144), [154,298), [308,452).
  assert.equal(model.spaceCardIndexAt(0, 29, 3, width, height, spacing), 0)
  assert.equal(model.spaceCardIndexAt(72, 0, 3, width, height, spacing), 0)
  assert.equal(model.spaceCardIndexAt(226, 57.5, 3, width, height, spacing), 1)
  assert.equal(model.spaceCardIndexAt(308, 29, 3, width, height, spacing), 2)
  assert.equal(model.spaceCardIndexAt(451.9, 29, 3, width, height, spacing), 2)

  // Gaps between cards and both edges of the row reject.
  assert.equal(model.spaceCardIndexAt(150, 29, 3, width, height, spacing), -1)
  assert.equal(model.spaceCardIndexAt(300, 29, 3, width, height, spacing), -1)
  assert.equal(model.spaceCardIndexAt(460, 29, 3, width, height, spacing), -1)
  assert.equal(model.spaceCardIndexAt(-0.5, 29, 3, width, height, spacing), -1)

  // Half-open card edges: right edge of any card rejects.
  assert.equal(model.spaceCardIndexAt(144, 29, 3, width, height, spacing), -1)
  assert.equal(model.spaceCardIndexAt(452, 29, 3, width, height, spacing), -1)
  assert.equal(model.spaceCardIndexAt(462, 29, 3, width, height, spacing), -1)

  // Vertical bounds follow the same half-open rule.
  assert.equal(model.spaceCardIndexAt(72, -1, 3, width, height, spacing), -1)
  assert.equal(model.spaceCardIndexAt(72, 58, 3, width, height, spacing), -1)
})

test("rejects empty space rows, degenerate geometry, and invalid coordinates", () => {
  assert.equal(model.spaceCardIndexAt(72, 29, 0, 144, 58, 10), -1)
  assert.equal(model.spaceCardIndexAt(72, 29, [], 144, 58, 10), -1)
  assert.equal(model.spaceCardIndexAt(72, 29, { length: 0 }, 144, 58, 10), -1)
  assert.equal(model.spaceCardIndexAt(72, 29, -3, 144, 58, 10), -1)

  assert.equal(model.spaceCardIndexAt(72, 29, 3, 0, 58, 10), -1)
  assert.equal(model.spaceCardIndexAt(72, 29, 3, 144, -1, 10), -1)

  assert.equal(model.spaceCardIndexAt(NaN, 29, 3, 144, 58, 10), -1)
  assert.equal(model.spaceCardIndexAt(72, undefined, 3, 144, 58, 10), -1)
})

test("resolves single cards and Quickshell array-like counts", () => {
  assert.equal(model.spaceCardIndexAt(143, 29, 1, 144, 58, 10), 0)
  assert.equal(model.spaceCardIndexAt(144, 29, 1, 144, 58, 10), -1)
  assert.equal(model.spaceCardIndexAt(200, 29, 1, 144, 58, 10), -1)

  const qmlIds = { 0: 1, 1: 2, length: 2 }
  assert.equal(model.spaceCardIndexAt(0, 29, qmlIds, 144, 58, 10), 0)
  assert.equal(model.spaceCardIndexAt(160, 29, qmlIds, 144, 58, 10), 1)
  assert.equal(model.spaceCardIndexAt(150, 29, qmlIds, 144, 58, 10), -1)
})

test("normalizes titles without breaking short labels", () => {
  assert.equal(model.shortenedTitle("  A   useful title  ", 20), "A useful title")
  assert.equal(model.shortenedTitle("A very long window title", 10), "A very lo…")
})

test("arrow keys move through the tiled layout by geometry", () => {
  // Dwindle: a wide left window, the right half split top and bottom, and the
  // bottom split again into left and right.
  const left = { x: 0, y: 0, width: 960, height: 1040 }
  const topRight = { x: 968, y: 0, width: 952, height: 516 }
  const bottomLeft = { x: 968, y: 524, width: 472, height: 516 }
  const bottomRight = { x: 1448, y: 524, width: 472, height: 516 }
  const rects = [left, topRight, bottomLeft, bottomRight]
  assert.equal(model.spatialNeighborIndex(rects, 0, 1, 0), 1)
  assert.equal(model.spatialNeighborIndex(rects, 1, 0, 1), 2)
  assert.equal(model.spatialNeighborIndex(rects, 2, 1, 0), 3)
  assert.equal(model.spatialNeighborIndex(rects, 3, 0, -1), 1)
  assert.equal(model.spatialNeighborIndex(rects, 2, -1, 0), 0)
  assert.equal(model.spatialNeighborIndex(rects, 0, -1, 0), 0, "an edge stays put")
  assert.equal(model.spatialNeighborIndex(rects, 3, 1, 0), 3, "no wrapping")
  assert.equal(model.spatialNeighborIndex(rects, -1, 1, 0), 0, "nothing selected picks the first")
  assert.equal(model.spatialNeighborIndex([], 0, 1, 0), -1)
  assert.equal(model.spatialNeighborIndex(rects, 1, 0, 0), 1)
})

test("settings fall back to pills, dynamic spaces, shown", () => {
  const defaults = { barStyle: "pills", showBarSpaces: true, barSpacesMode: "dynamic" }
  assert.equal(model.DEFAULT_BAR_STYLE, "pills")
  assert.equal(model.DEFAULT_BAR_SPACES_MODE, "dynamic")
  assert.deepEqual(Array.from(model.BAR_STYLES), ["numbers", "dots", "pills", "lines"])
  assert.deepEqual(Array.from(model.BAR_SPACES_MODES), ["five", "ten", "dynamic"])
  for (const raw of [undefined, null, "dots", [], {}, { barStyle: "stars", barSpacesMode: "eight" }, { barStyle: 3 }])
    assert.deepEqual({ ...model.normalizedSettings(raw) }, defaults)
  assert.deepEqual({ ...model.normalizedSettings({ barStyle: " Dots ", showBarSpaces: false, barSpacesMode: " Dynamic " }) },
    { barStyle: "dots", showBarSpaces: false, barSpacesMode: "dynamic" })
  assert.deepEqual({ ...model.normalizedSettings({ barSpacesMode: "ten" }) },
    { barStyle: "pills", showBarSpaces: true, barSpacesMode: "ten" })
  assert.deepEqual({ ...model.normalizedSettings({ barStyle: "numbers", barSpacesMode: "five" }) },
    { barStyle: "numbers", showBarSpaces: true, barSpacesMode: "five" })
  assert.equal(model.normalizedSettings({ showBarSpaces: "false" }).showBarSpaces, true)
  assert.equal(model.normalizedSettings({ showBarSpaces: 0 }).showBarSpaces, true)
  assert.equal("extra" in model.normalizedSettings({ barStyle: "lines", extra: 1 }), false)
})

test("bar styles cycle in order and wrap both ways", () => {
  assert.equal(model.nextBarStyle("numbers", 1), "dots")
  assert.equal(model.nextBarStyle("lines", 1), "numbers")
  assert.equal(model.nextBarStyle("numbers", -1), "lines")
  assert.equal(model.nextBarStyle("pills", 6), "numbers")
  assert.equal(model.nextBarStyle("dots", 0), "dots")
  assert.equal(model.nextBarStyle("unknown", 1), "dots")
  assert.equal(model.nextBarStyle("dots", "x"), "dots")
})

test("bar workspace modes cycle in order and wrap both ways", () => {
  assert.equal(model.nextBarSpacesMode("five", 1), "ten")
  assert.equal(model.nextBarSpacesMode("ten", 1), "dynamic")
  assert.equal(model.nextBarSpacesMode("dynamic", 1), "five")
  assert.equal(model.nextBarSpacesMode("five", -1), "dynamic")
  assert.equal(model.nextBarSpacesMode("unknown", 1), "ten")
})

test("barWorkspaceIds keeps empty spaces visible across modes without gaps", () => {
  const onlyTwo = [{ id: 2, monitor: { id: 7 } }]
  const highSeven = [{ id: 2, monitor: { id: 7 } }, { id: 7, monitor: { id: 7 } }]
  const onlyOne = [{ id: 1, monitor: { id: 7 } }]

  // "five": always at least 1..5, expands seamlessly to highest active/managed.
  assert.deepEqual(Array.from(model.barWorkspaceIds([], 7, -1, [], "five")), [1, 2, 3, 4, 5])
  assert.deepEqual(Array.from(model.barWorkspaceIds(onlyTwo, 7, 2, [], "five")), [1, 2, 3, 4, 5])
  assert.deepEqual(Array.from(model.barWorkspaceIds(highSeven, 7, 2, [], "five")), [1, 2, 3, 4, 5, 6, 7])

  // "ten": always 1..10.
  assert.deepEqual(Array.from(model.barWorkspaceIds([], 7, -1, [], "ten")), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
  assert.deepEqual(Array.from(model.barWorkspaceIds(onlyTwo, 7, 2, [], "ten")), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])

  // "dynamic" (default, and what an unknown mode means): 1..highest, at least two,
  // without hiding lower empty spaces.
  assert.deepEqual(Array.from(model.barWorkspaceIds(onlyTwo, 7, 2, [], "invalid")), [1, 2])
  assert.deepEqual(Array.from(model.barWorkspaceIds([], 7, -1, [], "dynamic")), [1, 2])
  assert.deepEqual(Array.from(model.barWorkspaceIds(onlyOne, 7, 1, [], "dynamic")), [1, 2])
  assert.deepEqual(Array.from(model.barWorkspaceIds(onlyTwo, 7, 2, [], "dynamic")), [1, 2])
  assert.deepEqual(Array.from(model.barWorkspaceIds([{ id: 4, monitor: { id: 7 } }], 7, 4, [], "dynamic")), [1, 2, 3, 4])
  assert.deepEqual(Array.from(model.barWorkspaceIds(onlyOne, 7, 1, [6], "dynamic")), [1, 2, 3, 4, 5, 6])

  // A second monitor counts inside its own block.
  const second = [{ id: 1, monitor: { id: 0 } }, { id: 11, monitor: { id: 7 } }]
  assert.deepEqual(Array.from(model.barWorkspaceIds(second, -1, 11, [3], "dynamic", 1)), [11, 12])
  assert.deepEqual(Array.from(model.barWorkspaceIds(second, -1, 11, [13], "dynamic", 1)), [11, 12, 13])
  assert.deepEqual(Array.from(model.barWorkspaceIds(second, -1, 11, [], "five", 1)), [11, 12, 13, 14, 15])
})

const kept = (monitors, workspaces, managed = []) =>
  Array.from(model.keptSpaces(
    monitors.map(([id, activeId]) => ({ id, name: `DP-${id}`, activeId })),
    workspaces.map(([id, monitorId, windows]) => ({ id, monitorId, windows })),
    managed
  )).map((entry) => Array.from(entry.ids))

test("every monitor keeps at least two spaces", () => {
  assert.equal(model.MIN_SPACES, 2)
  // A fresh login, on one monitor and on two with their own blocks.
  assert.deepEqual(kept([[0, 1]], [[1, 0, 0]]), [[1, 2]])
  assert.deepEqual(kept([[0, 1], [1, 11]], [[1, 0, 0], [11, 1, 0]]), [[1, 2], [11, 12]])
  // One used space gets one empty companion, the lowest free one.
  assert.deepEqual(kept([[0, 1]], [[1, 0, 3]]), [[2]])
  assert.deepEqual(kept([[0, 2]], [[2, 0, 1]]), [[1]])
  assert.deepEqual(kept([[0, 4]], [[4, 0, 1]]), [[1]])
})

test("spare spaces go once there are two without them, and stay put while visited", () => {
  assert.deepEqual(kept([[0, 2]], [[1, 0, 1], [2, 0, 1]]), [[]])
  assert.deepEqual(kept([[0, 3]], [[1, 0, 1], [2, 0, 0], [3, 0, 1]]), [[]])
  // Looking at an empty space does not count, so leaving it changes nothing.
  assert.deepEqual(kept([[0, 2]], [[1, 0, 1], [2, 0, 0]]), [[2]])
  assert.deepEqual(kept([[0, 3]], [[1, 0, 1], [2, 0, 0], [3, 0, 0]]), [[2]])
})

test("saved spaces are kept, and count toward the two", () => {
  assert.deepEqual(kept([[0, 1]], [[1, 0, 1]], [1, 2]), [[1, 2]])
  assert.deepEqual(kept([[0, 1]], [[1, 0, 1]], [3]), [[3]])
  assert.deepEqual(kept([[0, 1]], [[1, 0, 0]], [3]), [[1, 3]])
  assert.deepEqual(kept([[0, 1], [1, 11]], [[1, 0, 1], [11, 1, 1]], [1, 2, 3]), [[1, 2, 3], [12]])
})

test("monitors sharing one block never claim the same space", () => {
  assert.deepEqual(kept([[0, 1], [1, 2]], [[1, 0, 0], [2, 1, 0]]), [[1, 3], [2, 4]])
  assert.deepEqual(kept([[0, 1], [1, 2]], [[1, 0, 1], [2, 1, 1]], [5]), [[5], [1 + 2]])
  // No monitor, or one without a regular workspace yet: nothing to keep.
  assert.deepEqual(kept([], []), [])
  assert.deepEqual(kept([[0, -99], [1, 5000]], []), [])
})

test("space IDs map to a monitor's block and slot", () => {
  assert.deepEqual([1, 10, 11, 25, -3].map((id) => model.spaceBlock(id)), [0, 0, 1, 2, 0])
  assert.deepEqual([1, 10, 11, 25].map((id) => model.spaceSlot(id)), [1, 10, 1, 5])
  assert.deepEqual(Array.from(model.normalizedSpaceIds([12, 2, "2", 1.5, 0, 1001, null, 1])), [1, 2, 12])
})

test("the Lua keeps validated spaces only and withdraws the rest", () => {
  const lua = model.keptSpacesLua([
    { name: "eDP-1", ids: [1, 2] },
    { name: 'x" }) os.exit() --', ids: [11] },
    { name: "DP-2", ids: [21, "22) evil", 1001] }
  ])
  assert.match(lua, /^local wanted = \{ \[1\] = "eDP-1", \[2\] = "eDP-1", \[21\] = "DP-2" \}$/m)
  assert.doesNotMatch(lua, /evil|os\.exit/)
  assert.match(lua, /monitor = monitor, persistent = true/)
  assert.match(lua, /if not wanted\[id\] then\n\s*hl\.workspace_rule\(\{ workspace = tostring\(id\), persistent = false \}\)/)
  assert.match(lua, /_G\.omission_kept_spaces = wanted$/)
})

test("Hyprland border colors keep every gradient stop and the angle", () => {
  const plain = (value) => ({ ...model.hyprBorderGradient(value), colors: Array.from(model.hyprBorderGradient(value).colors) })
  assert.deepEqual(plain("ffb8603d 0deg"), { colors: ["#ffb8603d"], angle: 0 })
  assert.deepEqual(plain("ee33ccff ee00ff99 45deg"), { colors: ["#ee33ccff", "#ee00ff99"], angle: 45 })
  assert.deepEqual(plain("rgba(33ccffee) rgb(00FF99) -90.5deg"),
    { colors: ["#ee33ccff", "#ff00ff99"], angle: -90.5 })
  assert.deepEqual(plain("0xff123456 abcdef"), { colors: ["#ff123456", "#ffabcdef"], angle: 0 })
  assert.deepEqual(plain(""), { colors: [], angle: 0 })
  assert.deepEqual(plain(null), { colors: [], angle: 0 })
  assert.deepEqual(plain("red 12 rgba(zz) 1234567"), { colors: [], angle: 0 })
  assert.equal(model.hyprBorderGradient(Array(12).fill("ff000000").join(" ")).colors.length, 10)
})

// Hyprland's shader: progress = sin(a) * y/h + (1 - sin(a)) * x/w for a in
// 0-90 degrees, mirrored for the other quadrants.
function hyprProgress(x, y, w, h, angle) {
  let a = ((angle % 360) + 360) % 360
  let nx = x / w, ny = y / h
  if (a > 270) { ny = 1 - ny; a = 360 - a }
  else if (a > 180) { nx = 1 - nx; ny = 1 - ny; a = a - 180 }
  else if (a > 90) { nx = 1 - nx; a = 180 - a }
  const s = Math.sin(a * Math.PI / 180)
  return ny * s + nx * (1 - s)
}

test("the border gradient line reproduces Hyprland's progress at every angle", () => {
  const w = 941, h = 508
  for (const angle of [0, 30, 45, 90, 135, 180, 225, 270, 300, 359, -45, 405]) {
    const line = model.hyprGradientLine(w, h, angle)
    const dx = line.x2 - line.x1, dy = line.y2 - line.y1
    for (const [x, y] of [[0, 0], [w, 0], [0, h], [w, h], [300, 120], [w / 2, h / 2]]) {
      const ours = ((x - line.x1) * dx + (y - line.y1) * dy) / (dx * dx + dy * dy)
      assert.ok(Math.abs(ours - hyprProgress(x, y, w, h, angle)) < 1e-9, `angle ${angle} at ${x},${y}`)
    }
  }
  assert.ok(isFinite(model.hyprGradientLine(0, 0, "x").x2))
})

test("the outer border radius follows Hyprland's rounding_power correction", () => {
  assert.equal(model.hyprOuterRadius(9, 4, 2), 13)
  assert.equal(model.hyprOuterRadius(13.5, 4, 3), 17.5)
  assert.ok(Math.abs(model.hyprOuterRadius(6.75, 4, 1.5) - (10.75 - 4 * (Math.SQRT2 - 1) * 0.5)) < 1e-9)
  assert.equal(model.hyprOuterRadius(0, 4, 1.5), 0, "square windows keep a square border")
  assert.equal(model.hyprOuterRadius(-1, "x", undefined), 0)
})

test("superellipse corners sit on |x|^p + |y|^p = r^p", () => {
  assert.equal(model.superellipseRectPath(1, 2, 10, 20, 0, 2), "M 1 2 H 11 V 22 H 1 Z")
  const path = model.superellipseRectPath(0, 0, 100, 60, 10, 1.5)
  const points = [...path.matchAll(/[ML] (-?[\d.]+) (-?[\d.]+)/g)].map(m => [Number(m[1]), Number(m[2])])
  assert.equal(points.length, 68)
  for (const [x, y] of points.filter(([x, y]) => x <= 10 && y <= 10)) {
    const value = Math.pow(Math.abs(10 - x) / 10, 1.5) + Math.pow(Math.abs(10 - y) / 10, 1.5)
    assert.ok(Math.abs(value - 1) < 0.01, `${x},${y}`)
  }
  assert.match(model.superellipseRectPath(0, 0, 10, 10, 50, 2), /^M 5 0 L/, "radius clamps to half the side")
})

test("the border ring is the outer and inner outline as one even-odd path", () => {
  assert.equal(model.hyprBorderPath(100, 60, 9, 0, 2), "")
  assert.equal(model.hyprBorderPath(8, 60, 9, 4, 2), "")
  const ring = model.hyprBorderPath(100, 60, 9, 4, 2)
  assert.equal((ring.match(/Z/g) || []).length, 2)
  assert.ok(ring.startsWith(model.superellipseRectPath(0, 0, 100, 60, 13, 2)))
  assert.ok(ring.endsWith(model.superellipseRectPath(4, 4, 92, 52, 9, 2)))
})

const hyprAnimations = [[
  { name: "global", overridden: true, bezier: "default", enabled: true, speed: 9.52, style: "" },
  { name: "workspaces", overridden: true, bezier: "lqMove", enabled: true, speed: 2.44, style: "slide" },
  { name: "workspacesIn", overridden: false, bezier: "", enabled: true, speed: 0, style: "" },
  { name: "workspacesOut", overridden: true, bezier: "nope", enabled: false, speed: 1.5, style: "slidefade 20%" }
], [
  { name: "lqMove", X0: 0.3, Y0: 0, X1: 0.1, Y1: 1 },
  { name: "broken", X0: "x", Y0: 0, X1: 0, Y1: 1 }
]]

test("workspace animations resolve up Hyprland's tree", () => {
  const plain = (value) => ({ ...value, bezier: Array.from(value.bezier) })
  assert.deepEqual(plain(model.hyprAnimation(hyprAnimations, "workspacesIn")),
    { enabled: true, duration: 244, bezier: [0.3, 0, 0.1, 1], style: "slide" })
  assert.deepEqual(plain(model.hyprAnimation(hyprAnimations, "workspacesOut")),
    { enabled: false, duration: 150, bezier: [0, 0.75, 0.15, 1], style: "slidefade 20%" })
  // Nothing overridden: global's built-in defaults.
  assert.deepEqual(plain(model.hyprAnimation([[{ name: "global", overridden: false }], []], "workspacesIn")),
    { enabled: true, duration: 800, bezier: [0, 0.75, 0.15, 1], style: "" })
  assert.deepEqual(plain(model.hyprAnimation(null, "")), { enabled: true, duration: 800, bezier: [0, 0.75, 0.15, 1], style: "" })
  const broken = [[{ name: "workspaces", overridden: true, bezier: "broken", speed: -1 }], hyprAnimations[1]]
  assert.deepEqual(plain(model.hyprAnimation(broken, "workspacesIn")),
    { enabled: true, duration: 0, bezier: [0, 0.75, 0.15, 1], style: "" })
})

test("the switch direction follows ids, reversed only by wraparound at the ends", () => {
  assert.equal(model.workspaceSlideLeft(2, 1, [1, 2, 3], false), true)
  assert.equal(model.workspaceSlideLeft(1, 2, [1, 2, 3], false), false)
  assert.equal(model.workspaceSlideLeft(3, 1, [1, 2, 3], true), false, "first to last wraps")
  assert.equal(model.workspaceSlideLeft(2, 1, [1, 2, 3], true), true, "inside the range it does not")
  assert.equal(model.workspaceSlideLeft(2, 1, [1, 2, -98], true), false, "special workspaces do not count")
  assert.equal(model.workspaceSlideLeft(4, 3, [1, 2], true), true, "the target counts as open")
})

test("each style moves its side of the switch as Hyprland's controller does", () => {
  const m = (...args) => ({ ...model.workspaceSwitchMotion(...args) })
  assert.deepEqual(m("slide", true, true, 1920, 1080, 0), { fromX: 1920, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slide", false, true, 1920, 1080, 10), { fromX: 0, fromY: 0, toX: -1930, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("", true, false, 1920, 1080, 0), { fromX: -1920, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slidevert", true, true, 1920, 1080, 0), { fromX: 0, fromY: 1080, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slidefade 20%", true, true, 1920, 1080, 50), { fromX: 384, fromY: 0, toX: 0, toY: 0, fromAlpha: 0, toAlpha: 1 })
  assert.deepEqual(m("slidefadevert", false, false, 1920, 1080, 0), { fromX: 0, fromY: 0, toX: 0, toY: 1080, fromAlpha: 1, toAlpha: 0 })
  assert.deepEqual(m("fade", true, true, 1920, 1080, 0), { fromX: 0, fromY: 0, toX: 0, toY: 0, fromAlpha: 0, toAlpha: 1 })
  assert.deepEqual(m("fade", false, true, 1920, 1080, 0), { fromX: 0, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 0 })
  assert.deepEqual(m("fade 50%", true, true, 1000, 500, 0), { fromX: 500, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 }, "only bare fade fades")
  assert.deepEqual(m("slide top", true, true, 1920, 1080, 0), { fromX: 0, fromY: -1080, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slide bottom", true, false, 1920, 1080, 0), { fromX: 0, fromY: 1080, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slidevert left", true, true, 1920, 1080, 0), { fromX: -1920, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slide right", false, false, 1920, 1080, 0), { fromX: 0, fromY: 0, toX: -1920, toY: 0, fromAlpha: 1, toAlpha: 1 })
  assert.deepEqual(m("slide x%", true, true, 100, 100, "g"), { fromX: 100, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 })
})


// ------------------------------------------- floating spaces fan out

const stage = { x: 0, y: 0, width: 1500, height: 800 }
const rect = (x, y, width, height) => ({ x, y, width, height })
const cascade = n => Array.from({ length: n }, (_, i) => rect(300 + 30 * i, 100 + 30 * i, 600, 400))
const inside = (r, area) => r.x >= area.x - 1e-6 && r.y >= area.y - 1e-6
  && r.x + r.width <= area.x + area.width + 1e-6 && r.y + r.height <= area.y + area.height + 1e-6

test("a floating space is known by the tag every window on it carries", () => {
  const tagged = tags => ({ lastIpcObject: { tags } })
  assert.equal(model.FLOATING_WORKSPACE_TAG, "kaizian-floating-workspace")
  assert.equal(model.hasTag(tagged(["kaizian-floating-workspace"]), model.FLOATING_WORKSPACE_TAG), true)
  // A dynamic tag comes with a trailing star.
  assert.equal(model.hasTag(tagged(["terminal*", "kaizian-floating-workspace*"]), model.FLOATING_WORKSPACE_TAG), true)
  assert.equal(model.hasTag(tagged(["kaizian-floating-workspace-not"]), model.FLOATING_WORKSPACE_TAG), false)
  assert.equal(model.hasTag(null, model.FLOATING_WORKSPACE_TAG), false)
  // One tagged window is enough: one snapped into a zone loses the tag.
  assert.equal(model.isFloatingSpace([tagged(["terminal*"]), tagged(["kaizian-floating-workspace"])]), true)
  assert.equal(model.isFloatingSpace([tagged([]), tagged(["terminal*"])]), false)
  assert.equal(model.isFloatingSpace(null), false)
})

test("overlap needs more than the tolerance on both axes", () => {
  assert.deepEqual(model.overlapAmount(rect(0, 0, 100, 100), rect(50, 80, 100, 100)), { x: 50, y: 20 })
  assert.equal(model.rectsOverlap([rect(0, 0, 100, 100), rect(50, 50, 100, 100)]), true)
  // Tiled windows touch, or sit a gap apart: not an overlap.
  assert.equal(model.rectsOverlap([rect(0, 0, 100, 100), rect(100, 0, 100, 100)]), false)
  assert.equal(model.rectsOverlap([rect(0, 0, 100, 100), rect(99.5, 0, 100, 100)]), false)
  assert.equal(model.rectsOverlap([rect(0, 0, 100, 100), rect(90, 0, 100, 100)], 20), false)
  assert.equal(model.rectsOverlap([rect(0, 0, 100, 100), null, rect(50, 50, 10, 10)]), true)
  assert.equal(model.rectsOverlap([]), false)
})

test("nothing moves where nothing overlaps, or on a space that is not floating", () => {
  const apart = [rect(0, 0, 600, 400), rect(700, 0, 600, 400)]
  const none = model.fanOutRects(apart, stage, { gap: 16 })
  assert.equal(none.fanned, false)
  assert.equal(none.mode, "none")
  assert.deepEqual(none.rects, apart)
  assert.notEqual(none.rects[0], apart[0], "a copy, never the caller's objects")
  const tiled = model.fanOutRects(cascade(3), stage, { enabled: false, gap: 16 })
  assert.equal(tiled.fanned, false)
  assert.deepEqual(tiled.rects, cascade(3))
  assert.equal(model.fanOutRects(cascade(3), null).fanned, false)
  assert.equal(model.fanOutRects(cascade(3), { x: 0, y: 0, width: 0, height: 10 }).fanned, false)
})

test("two overlapping windows spread apart from where they are", () => {
  const pair = [rect(200, 100, 600, 400), rect(500, 250, 600, 400), rect(1250, 600, 200, 150)]
  const out = model.fanOutRects(pair, stage, { gap: 16 })
  assert.equal(out.fanned, true)
  assert.equal(out.mode, "spread")
  assert.equal(model.rectsOverlap(out.rects, 0), false)
  for (const r of out.rects) assert.ok(inside(r, stage), JSON.stringify(r))
  // They overlapped least top to bottom, so they part that way, the first above.
  assert.ok(out.rects[0].y + out.rects[0].height <= out.rects[1].y)
  // Shrunk only as much as the stage needs, all by one scale.
  assert.ok(out.scale < 1 && out.scale > 0.9, String(out.scale))
  for (let i = 0; i < pair.length; i++)
    assert.ok(Math.abs(out.rects[i].width / pair[i].width - out.scale) < 1e-9)
})

test("a pile goes into centred rows, in the order the windows stand", () => {
  const out = model.fanOutRects(cascade(5), stage, { gap: 16 })
  assert.equal(out.mode, "rows")
  assert.equal(model.rectsOverlap(out.rects, 0), false)
  for (const r of out.rects) assert.ok(inside(r, stage), JSON.stringify(r))
  // Three on top, two below, each row left to right as they were.
  const rowOf = r => (r.y < 300 ? 0 : 1)
  assert.deepEqual(out.rects.map(rowOf), [0, 0, 0, 1, 1])
  assert.ok(out.rects[0].x < out.rects[1].x && out.rects[1].x < out.rects[2].x)
  assert.ok(out.rects[3].x < out.rects[4].x)
  // The shorter row is centred under the longer one.
  const rowMiddle = (a, b) => (a.x + b.x + b.width) / 2
  assert.ok(Math.abs(rowMiddle(out.rects[3], out.rects[4]) - rowMiddle(out.rects[0], out.rects[2])) < 1e-6)
  assert.ok(out.scale > 0.8 && out.scale < 0.85, String(out.scale))
})

test("windows are never enlarged: a small pile keeps its size", () => {
  const small = [rect(600, 300, 200, 150), rect(620, 320, 200, 150)]
  const out = model.fanOutRects(small, stage, { gap: 10 })
  assert.equal(out.fanned, true)
  assert.equal(out.scale, 1)
  assert.equal(out.rects[0].width, 200)
  assert.equal(model.rectsOverlap(out.rects, 0), false)
})

test("the spread gives way to rows when it would shrink windows too far", () => {
  const out = model.fanOutRects(cascade(4), stage, { gap: 16, preferSpread: 0.85 })
  assert.equal(out.mode, "rows")
  // Asked to keep windows in place at any size, the spread is used.
  const kept = model.fanOutRects(cascade(4), stage, { gap: 16, preferSpread: 0 })
  assert.equal(kept.mode, "spread")
  assert.equal(model.rectsOverlap(kept.rects, 0), false)
  // A spread that does not settle in its rounds is never used.
  const hurried = model.fanOutRects(cascade(6), stage, { gap: 16, rounds: 1, preferSpread: 0 })
  assert.equal(hurried.mode, "rows")
})

test("windows with one centre part deterministically, and nulls stay null", () => {
  const same = [rect(100, 100, 300, 200), null, rect(100, 100, 300, 200)]
  const once = model.fanOutRects(same, stage, { gap: 8, preferSpread: 0 })
  const again = model.fanOutRects(same, stage, { gap: 8, preferSpread: 0 })
  assert.deepEqual(once, again)
  assert.equal(once.rects[1], null)
  assert.equal(model.rectsOverlap(once.rects, 0), false)
  // 300 by 200 on one spot: they overlap least top to bottom, so they part that
  // way, the later one below; a square pair parts sideways, the later one right.
  assert.ok(once.rects[0].y + once.rects[0].height <= once.rects[2].y)
  const square = model.spreadRects([rect(100, 100, 200, 200), rect(100, 100, 200, 200)], 0)
  assert.ok(square.rects[0].x < square.rects[1].x)
  assert.equal(square.rects[0].y, square.rects[1].y)
  const rows = model.rowRects(same, stage, 8)
  assert.equal(rows.rects[1], null)
})

test("the pieces: spreading, bounds, clamping, fitting and rows", () => {
  const spread = model.spreadRects([rect(0, 0, 100, 100), rect(10, 50, 100, 100)], 0)
  assert.equal(spread.settled, true)
  assert.equal(model.rectsOverlap(spread.rects, 0), false)
  assert.equal(model.spreadRects([rect(0, 0, 10, 10), rect(20, 0, 10, 10)], 0).settled, true)
  // Asked for more room than a round gives, it reports what it reached.
  const short = model.spreadRects(cascade(6), 16, 1)
  assert.equal(typeof short.settled, "boolean")
  assert.equal(model.rectsBounds([]), null)
  assert.deepEqual(model.rectsBounds([null, rect(10, 20, 30, 40), rect(0, 50, 5, 5)]),
    { x: 0, y: 20, width: 40, height: 40 })
  assert.equal(model.clamp(5, 0, 10), 5)
  assert.equal(model.clamp(-5, 0, 10), 0)
  assert.equal(model.clamp(50, 0, 10), 10)
  assert.equal(model.clamp(3, 10, 0), 5, "an empty range keeps the middle")
  assert.deepEqual(model.fitRects([], stage), { rects: [], scale: 1 })
  // A box that fits is only moved back inside, never scaled.
  const moved = model.fitRects([rect(-100, 0, 200, 100)], stage)
  assert.equal(moved.scale, 1)
  assert.deepEqual(moved.rects[0], rect(0, 0, 200, 100))
  // One too wide is shrunk to the stage and centred where it was.
  const shrunk = model.fitRects([rect(0, 300, 3000, 200), null], stage)
  assert.equal(shrunk.scale, 0.5)
  assert.deepEqual(shrunk.rects[0], rect(0, 350, 1500, 100))
  assert.equal(shrunk.rects[1], null)
  assert.deepEqual(model.rowRects([], stage, 10), { rects: [], scale: 1 })
  assert.equal(model.copyRect(null), null)
})

test("rows laid out again follow where the cards stand, so none swaps sides", () => {
  // Three cascaded windows, then the one between the other two goes.
  const real = [rect(410, 173, 1100, 734), rect(446, 209, 1100, 734)]
  const byReal = model.fanOutRects(real, stage, { gap: 16 })
  assert.equal(byReal.mode, "rows")
  assert.ok(byReal.rects[0].x < byReal.rects[1].x, "by the real places the first is on the left")
  // On screen the second card stood on the left: it stays there.
  const standing = [rect(900, 300, 400, 260), rect(100, 300, 400, 260)]
  const kept = model.fanOutRects(real, stage, { gap: 16, orderRects: standing })
  assert.ok(kept.rects[1].x < kept.rects[0].x)
  // A window with no place yet (a null) is ordered by its own rect.
  const mixed = model.rowRects(real, stage, 16, [null, rect(-500, 0, 10, 10)])
  assert.ok(mixed.rects[1].x < mixed.rects[0].x)
})

test("the overview leaves out a window Hyprland never reported as mapped", () => {
  const real = toplevel("0x1", 1, 0, 0)
  const helper = toplevel("0x2", 1, 0, 1)
  delete helper.lastIpcObject.mapped
  assert.equal(model.isVisibleToplevel(real), true)
  assert.equal(model.isVisibleToplevel(helper), false)
})
