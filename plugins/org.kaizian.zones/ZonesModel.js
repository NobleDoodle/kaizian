.pragma library

// The zones, as fractions of the usable area (x, y, width, height), and the layouts the picker
// offers. The same table as ZONES in bin/kaizian-zones, which does the placing; tests/zones.sh
// checks the two agree.
var ZONES = {
  "left": [0, 0, 0.5, 1],
  "right": [0.5, 0, 0.5, 1],
  "top": [0, 0, 1, 0.5],
  "bottom": [0, 0.5, 1, 0.5],
  "top-left": [0, 0, 0.5, 0.5],
  "top-right": [0.5, 0, 0.5, 0.5],
  "bottom-left": [0, 0.5, 0.5, 0.5],
  "bottom-right": [0.5, 0.5, 0.5, 0.5],
  "left-sixty": [0, 0, 0.6, 1],
  "right-forty": [0.6, 0, 0.4, 1],
  "left-third": [0, 0, 1 / 3, 1],
  "center-third": [1 / 3, 0, 1 / 3, 1],
  "right-third": [2 / 3, 0, 1 / 3, 1],
  "left-two-thirds": [0, 0, 2 / 3, 1],
  "right-two-thirds": [1 / 3, 0, 2 / 3, 1],
  "max": [0, 0, 1, 1]
}

// Each layout: a name and the zones that make it up, drawn as one small screen in the picker.
// The ids are LAYOUT_IDS in bin/kaizian-zones, which keeps the setting of the ones shown.
var LAYOUTS = [
  { id: "halves", name: "Halves", slots: ["left", "right"] },
  { id: "sixty-forty", name: "60 / 40", slots: ["left-sixty", "right-forty"] },
  { id: "thirds", name: "Thirds", slots: ["left-third", "center-third", "right-third"] },
  { id: "two-thirds", name: "Two thirds", slots: ["left-two-thirds", "right-third"] },
  { id: "quarters", name: "Quarters", slots: ["top-left", "top-right", "bottom-left", "bottom-right"] },
  { id: "one-and-two", name: "One and two", slots: ["left", "top-right", "bottom-right"] },
  { id: "maximized", name: "Maximized", slots: ["max"] }
]

// The settings (kaizian-zones settings, ~/.config/kaizian/zones.json) the plugin acts on, from
// the file's text: defaults for anything missing or not understood.
function parseSettings(text) {
  var out = { layouts: LAYOUTS.map(function(l) { return l.id }), offer: true }
  var data = null
  try { data = JSON.parse(String(text || "")) } catch (e) { data = null }
  if (!data || typeof data !== "object") return out
  if (data.offer === false) out.offer = false
  if (Array.isArray(data.layouts)) {
    var known = LAYOUTS.map(function(l) { return l.id }).filter(function(id) { return data.layouts.indexOf(id) >= 0 })
    if (known.length > 0) out.layouts = known
  }
  return out
}

// The layouts the picker shows, in their own order; every one when the list names none.
function shownLayouts(ids) {
  var wanted = Array.isArray(ids) ? ids : []
  var out = LAYOUTS.filter(function(l) { return wanted.indexOf(l.id) >= 0 })
  return out.length > 0 ? out : LAYOUTS.slice()
}

function zoneNames() {
  return Object.keys(ZONES)
}

// Every slot of every layout in reading order, for the keyboard.
function flatSlots(layouts) {
  var list = layouts || LAYOUTS
  var out = []
  for (var i = 0; i < list.length; i++)
    for (var j = 0; j < list[i].slots.length; j++)
      out.push({ layout: i, slot: j, zone: list[i].slots[j] })
  return out
}

// ---- the offer of the other windows, after a layout pick (Snap Assist) --------------------

// The zones of a layout still to fill once one of its slots has been taken, in its order.
function remainingZones(layout, takenSlot) {
  var out = []
  if (!layout || !layout.slots) return out
  for (var i = 0; i < layout.slots.length; i++)
    if (i !== takenSlot) out.push(layout.slots[i])
  return out
}

// "0x…" as hyprctl prints it, whatever form an address comes in.
function hexAddress(value) {
  var raw = String(value || "").replace(/^0x/i, "").toLowerCase()
  return /^[0-9a-f]{1,16}$/.test(raw) ? "0x" + raw : ""
}

var MINIMIZED_WORKSPACE = "special:minimized"
var MINIMIZED_FROM = "kaizian-minimized-from-"

function workspaceOf(client) {
  var w = client && client.workspace
  return { id: Number(w && typeof w === "object" ? w.id : w), name: String(w && typeof w === "object" ? (w.name || "") : "") }
}

// The workspace a minimized window left (kaizian-window tags it), or NaN.
function minimizedFrom(client) {
  var tags = (client && client.tags) || []
  for (var i = 0; i < tags.length; i++) {
    var tag = String(tags[i]).replace(/\*$/, "")
    if (tag.indexOf(MINIMIZED_FROM) === 0) return Number(tag.slice(MINIMIZED_FROM.length))
  }
  return NaN
}

function rank(client) {
  var r = Number(client && client.focusHistoryID)
  return isFinite(r) && r >= 0 ? r : 2147483647
}

// The windows offered for the remaining zones, from hyprctl's clients: the workspace's own
// floating windows, most recently used first, then the ones minimized from that workspace, most
// recently used first. Not the windows in `exclude` (the one just placed, and those placed
// since), nor fullscreen, pinned, unmapped or hidden ones; other workspaces' windows and
// scratchpads stay where they are.
function offerCandidates(clients, workspace, exclude) {
  var skip = {}
  var list = Array.isArray(exclude) ? exclude : []
  for (var i = 0; i < list.length; i++) skip[hexAddress(list[i])] = true
  var here = [], minimized = []
  var source = Array.isArray(clients) ? clients : []
  for (var j = 0; j < source.length; j++) {
    var c = source[j]
    var address = hexAddress(c && c.address)
    if (!address || skip[address]) continue
    if (c.mapped === false || c.hidden === true || c.pinned === true) continue
    if ((Number(c.fullscreen) || 0) !== 0) continue
    var w = workspaceOf(c)
    if (w.name === MINIMIZED_WORKSPACE) {
      if (minimizedFrom(c) === Number(workspace)) minimized.push(c)
    } else if (w.id === Number(workspace) && c.floating === true) {
      here.push(c)
    }
  }
  var byRank = function(a, b) { return rank(a) - rank(b) || (hexAddress(a.address) < hexAddress(b.address) ? -1 : 1) }
  here.sort(byRank)
  minimized.sort(byRank)
  return here.concat(minimized).map(function(c) {
    return {
      address: hexAddress(c.address),
      title: String(c.title || ""),
      appClass: String(c.class || c.initialClass || ""),
      initialClass: String(c.initialClass || ""),
      minimized: workspaceOf(c).name === MINIMIZED_WORKSPACE,
      width: Number(c.size && c.size[0]) || 0,
      height: Number(c.size && c.size[1]) || 0
    }
  })
}

// How the offered windows are laid out in a zone's panel: as many columns as give the largest
// cards that fit, each card a preview of the given aspect (width / height) with a label of
// labelHeight under it, spacing between, none wider than maxWidth.
function offerGrid(count, width, height, options) {
  var o = options || {}
  var aspect = o.aspect > 0 ? o.aspect : 16 / 10
  var label = o.labelHeight || 0
  var spacing = o.spacing || 0
  var maxWidth = o.maxWidth > 0 ? o.maxWidth : width
  var n = Math.max(0, Math.floor(count))
  if (n === 0 || width <= 0 || height <= 0) return { columns: 0, rows: 0, cardWidth: 0, previewHeight: 0 }
  var best = null
  for (var columns = 1; columns <= n; columns++) {
    var rows = Math.ceil(n / columns)
    var byWidth = (width - spacing * (columns - 1)) / columns
    var byHeight = ((height - spacing * (rows - 1)) / rows - label) * aspect
    var card = Math.floor(Math.min(byWidth, byHeight, maxWidth))
    if (card <= 0) continue
    if (!best || card > best.cardWidth) best = { columns: columns, rows: rows, cardWidth: card, previewHeight: Math.floor(card / aspect) }
  }
  return best || { columns: n, rows: 1, cardWidth: 1, previewHeight: 1 }
}

// The next card in a grid for an arrow key, staying inside it.
function gridStep(index, count, columns, key) {
  if (count <= 0) return -1
  var i = Math.max(0, Math.min(count - 1, index))
  var c = Math.max(1, columns)
  if (key === "left") return Math.max(0, i - 1)
  if (key === "right") return Math.min(count - 1, i + 1)
  if (key === "up") return i - c >= 0 ? i - c : i
  if (key === "down") return i + c < count ? i + c : (Math.floor(i / c) < Math.floor((count - 1) / c) ? count - 1 : i)
  return i
}

// A zone's rectangle inside a box of the given size, with a gap between zones.
function slotRect(zone, width, height, gap) {
  var f = ZONES[zone] || [0, 0, 1, 1]
  var g = gap || 0
  var x0 = Math.round(width * f[0]), y0 = Math.round(height * f[1])
  var x1 = Math.round(width * (f[0] + f[2])), y1 = Math.round(height * (f[1] + f[3]))
  x0 += f[0] > 0 ? g / 2 : 0
  y0 += f[1] > 0 ? g / 2 : 0
  x1 -= f[0] + f[2] < 1 ? g / 2 : 0
  y1 -= f[1] + f[3] < 1 ? g / 2 : 0
  return { x: x0, y: y0, width: Math.max(1, x1 - x0), height: Math.max(1, y1 - y0) }
}
