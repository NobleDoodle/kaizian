// node --test plugins/org.kaizian.zones/tests/ (tests/zones.sh runs it): the zone layouts'
// zones, the settings the plugin reads, and the offer of the other windows.
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"
import { loadQmlJs } from "../../../tests/lib/qml-js.mjs"

const source = readFileSync(new URL("../ZonesModel.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const m = {}
vm.createContext(m)
vm.runInContext(source, m, { filename: "ZonesModel.js" })

// The shell's Hypr helpers, which ZoneOffer.qml passes in.
const hypr = loadQmlJs(new URL("../../../base/shell/Commons/Hypr.js", import.meta.url))
const plain = value => JSON.parse(JSON.stringify(value))
const win = (address, workspace, focusHistoryID, extra = {}) => ({
  address, floating: true, mapped: true, hidden: false, pinned: false, fullscreen: 0,
  focusHistoryID, title: `Window ${address}`, class: "foot", size: [800, 500],
  workspace: typeof workspace === "object" ? workspace : { id: workspace, name: String(workspace) },
  tags: [],
  ...extra
})
const minimized = from => ({ workspace: { id: -98, name: "special:minimized" }, tags: [`kaizian-minimized-from-${from}*`] })

test("every layout's slots are zones, and each layout's zones tile the screen without overlap", () => {
  for (const layout of m.LAYOUTS) {
    let area = 0
    for (const zone of layout.slots) {
      const f = m.ZONES[zone]
      assert.ok(f, `${layout.id}: ${zone} is a zone`)
      area += f[2] * f[3]
    }
    assert.ok(Math.abs(area - 1) < 1e-9, `${layout.id} covers the screen once (${area})`)
    for (let i = 0; i < layout.slots.length; i++)
      for (let j = i + 1; j < layout.slots.length; j++) {
        const [a, b] = [m.ZONES[layout.slots[i]], m.ZONES[layout.slots[j]]]
        const w = Math.min(a[0] + a[2], b[0] + b[2]) - Math.max(a[0], b[0])
        const h = Math.min(a[1] + a[3], b[1] + b[3]) - Math.max(a[1], b[1])
        assert.ok(w <= 1e-9 || h <= 1e-9, `${layout.id}: ${layout.slots[i]} and ${layout.slots[j]} do not overlap`)
      }
  }
})

test("the layouts the roadmap asks for are there, in the picker's order", () => {
  assert.deepEqual(plain(m.LAYOUTS.map(l => l.id)),
    ["halves", "sixty-forty", "thirds", "two-thirds", "quarters", "one-and-two", "maximized"])
  assert.deepEqual(plain(m.LAYOUTS.find(l => l.id === "one-and-two").slots), ["left", "top-right", "bottom-right"])
})

test("settings: defaults, the layouts kept in the picker's order, unknown ones dropped", () => {
  assert.deepEqual(plain(m.parseSettings("")), { layouts: plain(m.LAYOUTS.map(l => l.id)), offer: true })
  assert.deepEqual(plain(m.parseSettings('{"offer": false, "layouts": ["quarters", "nonsense", "halves"]}')),
    { layouts: ["halves", "quarters"], offer: false })
  assert.equal(m.parseSettings('{"layouts": []}').layouts.length, m.LAYOUTS.length, "an empty list shows them all")
  assert.equal(m.parseSettings("{not json").offer, true)
  assert.deepEqual(plain(m.shownLayouts(["thirds"]).map(l => l.id)), ["thirds"])
  assert.equal(m.shownLayouts([]).length, m.LAYOUTS.length)
})

test("the keyboard walks the shown layouts' slots only", () => {
  const slots = m.flatSlots(m.shownLayouts(["halves", "maximized"]))
  assert.deepEqual(plain(slots.map(s => s.zone)), ["left", "right", "max"])
  assert.deepEqual(plain(slots[2]), { layout: 1, slot: 0, zone: "max" })
})

test("the zones left to fill are the layout's other slots, in order", () => {
  const quarters = m.LAYOUTS.find(l => l.id === "quarters")
  assert.deepEqual(plain(m.remainingZones(quarters, 1)), ["top-left", "bottom-left", "bottom-right"])
  assert.deepEqual(plain(m.remainingZones(m.LAYOUTS.find(l => l.id === "maximized"), 0)), [])
})

test("the offer: this workspace's floating windows by recent use, then the ones minimized from it", () => {
  const clients = [
    win("0xa", 1, 0),                                  // the window just placed
    win("0xb", 1, 3),
    win("0xc", 1, 1),
    win("0xd", 2, 2),                                  // another workspace
    win("0xe", 1, 4, minimized(1)),
    win("0xf", 1, 5, minimized(2)),                    // minimized from another workspace
    win("0x10", { id: -99, name: "special:scratch" }, 6),
    win("0x11", 1, 7, { floating: false }),            // tiled
    win("0x12", 1, 8, { fullscreen: 1 }),
    win("0x13", 1, 9, { pinned: true }),
    win("0x14", 1, 10, { mapped: false }),
    win("0x15", 1, 11, { hidden: true }),
    win("0x16", 1, 2, minimized(1)),
  ]
  const offered = m.offerCandidates(hypr, clients, 1, ["0xa"])
  assert.deepEqual(plain(offered.map(c => c.address)), ["0xc", "0xb", "0x16", "0xe"])
  assert.equal(offered[2].minimized, true)
  assert.equal(offered[0].minimized, false)
  assert.deepEqual(plain(offered[0]), { address: "0xc", title: "Window 0xc", appClass: "foot", initialClass: "", minimized: false, width: 800, height: 500 })
})

test("the offer leaves out what was placed, whatever form its address has", () => {
  const clients = [win("0xb", 1, 1), win("0xc", 1, 2)]
  assert.deepEqual(plain(m.offerCandidates(hypr, clients, 1, ["B"]).map(c => c.address)), ["0xc"])
  assert.deepEqual(plain(m.offerCandidates(hypr, clients, 1, ["0xb", "0xc"])), [])
  assert.deepEqual(plain(m.offerCandidates(hypr, null, 1, [])), [])
})

test("the offer's grid: the largest cards that fit the zone", () => {
  const one = m.offerGrid(1, 900, 1000, { aspect: 1.6, labelHeight: 30, spacing: 12, maxWidth: 300 })
  assert.deepEqual(plain(one), { columns: 1, rows: 1, cardWidth: 300, previewHeight: 187 })
  // A tall narrow zone stacks; a wide short one lines up.
  assert.equal(m.offerGrid(4, 400, 1000, { aspect: 1.6, labelHeight: 30, spacing: 12 }).columns, 1)
  assert.equal(m.offerGrid(4, 1800, 300, { aspect: 1.6, labelHeight: 30, spacing: 12 }).columns, 4)
  const many = m.offerGrid(9, 900, 900, { aspect: 1.6, labelHeight: 30, spacing: 12 })
  assert.ok(many.columns * many.rows >= 9)
  assert.ok(many.columns * many.cardWidth + (many.columns - 1) * 12 <= 900)
  assert.ok(many.rows * (many.previewHeight + 30) + (many.rows - 1) * 12 <= 900)
  assert.deepEqual(plain(m.offerGrid(0, 900, 900, {})), { columns: 0, rows: 0, cardWidth: 0, previewHeight: 0 })
})

test("arrows move through the grid and stop at its edges", () => {
  // 5 cards in 3 columns: 0 1 2 / 3 4
  assert.equal(m.gridStep(0, 5, 3, "left"), 0)
  assert.equal(m.gridStep(2, 5, 3, "right"), 3)
  assert.equal(m.gridStep(4, 5, 3, "right"), 4)
  assert.equal(m.gridStep(1, 5, 3, "down"), 4)
  assert.equal(m.gridStep(2, 5, 3, "down"), 4)
  assert.equal(m.gridStep(4, 5, 3, "up"), 1)
  assert.equal(m.gridStep(0, 0, 3, "down"), -1)
})

// Settings > Windows > Zones lists the picker's layouts in its own copy
// (apps/settings/sections/WindowsSection.qml): the same ids, names and order.
test("Settings' layout chips are the picker's layouts", () => {
  const section = readFileSync(new URL("../../../apps/settings/sections/WindowsSection.qml", import.meta.url), "utf8")
  const block = section.match(/readonly property var layouts: \[([\s\S]*?)\n    \]/)?.[1] || ""
  const chips = [...block.matchAll(/\{ id: "([^"]+)", name: "([^"]+)" \}/g)].map(([, id, name]) => ({ id, name }))
  assert.deepEqual(chips, plain(m.LAYOUTS).map(({ id, name }) => ({ id, name })))
})
