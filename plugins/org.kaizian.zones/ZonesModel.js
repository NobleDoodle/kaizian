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
var LAYOUTS = [
  { id: "halves", name: "Halves", slots: ["left", "right"] },
  { id: "sixty-forty", name: "60 / 40", slots: ["left-sixty", "right-forty"] },
  { id: "thirds", name: "Thirds", slots: ["left-third", "center-third", "right-third"] },
  { id: "two-thirds", name: "Two thirds", slots: ["left-two-thirds", "right-third"] },
  { id: "quarters", name: "Quarters", slots: ["top-left", "top-right", "bottom-left", "bottom-right"] },
  { id: "one-and-two", name: "One and two", slots: ["left", "top-right", "bottom-right"] },
  { id: "maximized", name: "Maximized", slots: ["max"] }
]

function zoneNames() {
  return Object.keys(ZONES)
}

// Every slot of every layout in reading order, for the keyboard.
function flatSlots() {
  var out = []
  for (var i = 0; i < LAYOUTS.length; i++)
    for (var j = 0; j < LAYOUTS[i].slots.length; j++)
      out.push({ layout: i, slot: j, zone: LAYOUTS[i].slots[j] })
  return out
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
