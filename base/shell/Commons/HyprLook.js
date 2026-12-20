.pragma library

// Hyprland's window look, for shell surfaces that want to look like windows:
// the corner rounding, the focused and unfocused opacity, whether blur is on,
// the gaps and the border. Style reads these with one `hyprctl --batch` and
// keeps them current (on start, after every config reload, and when a surface
// asks); this file is the parsing and the arithmetic, free of QML so it can be
// tested on its own (tests/hyprlook.test.mjs).

var OPTIONS = [
  "decoration:rounding",
  "decoration:rounding_power",
  "decoration:active_opacity",
  "decoration:inactive_opacity",
  "decoration:blur:enabled",
  "general:gaps_in",
  "general:gaps_out",
  "general:border_size",
  "general:col.active_border",
  "general:col.inactive_border",
  "animations:enabled"
]

// Hyprland's own defaults, for a value it has not answered yet.
var DEFAULTS = {
  rounding: 0,
  roundingPower: 2,
  activeOpacity: 1,
  inactiveOpacity: 1,
  blur: false,
  gapsIn: 5,
  gapsOut: 20,
  borderSize: 1,
  activeBorder: { colors: ["#ffffffff"], angle: 0 },
  inactiveBorder: { colors: ["#ff444444"], angle: 0 },
  animations: true
}

// The batch command Style runs: every option, one getoption each.
function batchCommand() {
  var parts = []
  for (var i = 0; i < OPTIONS.length; i++) parts.push("getoption " + OPTIONS[i])
  return parts.join(" ; ")
}

function clamp(value, min, max) {
  var n = Number(value)
  if (!isFinite(n)) return min
  return Math.max(min, Math.min(max, n))
}

function copyLook(look) {
  var base = look || DEFAULTS
  var out = {}
  for (var key in DEFAULTS) out[key] = base[key] !== undefined ? base[key] : DEFAULTS[key]
  return out
}

// One answer's value, whichever field Hyprland put it in.
function rawValue(json) {
  if (json.gradient !== undefined) return json.gradient
  if (json.float !== undefined) return json.float
  if (json.int !== undefined) return json.int
  if (json.bool !== undefined) return json.bool
  if (json.css !== undefined) return json.css
  if (json.str !== undefined) return json.str
  return undefined
}

// Gaps answer as a CSS-style box ("6 6 6 6"); the first side stands for all.
function firstNumber(value) {
  var parts = String(value === undefined || value === null ? "" : value).match(/-?\d+(?:\.\d+)?/g) || []
  return parts.length > 0 ? Number(parts[0]) : NaN
}

function truthy(value) {
  return value === true || value === 1 || value === "1" || value === "true"
}

// Hyprland writes a color as AARRGGBB (or RRGGBB, or 0x-prefixed); QML takes
// "#AARRGGBB". Anything else is not a color: null.
function hyprColor(token) {
  var s = String(token === undefined || token === null ? "" : token).trim().replace(/^0x/i, "")
  var m = s.match(/^rgba\(([0-9a-fA-F]{8})\)$/)
  if (m) s = m[1].substr(6, 2) + m[1].substr(0, 6)
  m = s.match(/^rgb\(([0-9a-fA-F]{6})\)$/)
  if (m) s = "ff" + m[1]
  if (/^[0-9a-fA-F]{6}$/.test(s)) s = "ff" + s
  if (!/^[0-9a-fA-F]{8}$/.test(s)) return null
  return "#" + s.toLowerCase()
}

// A border as Hyprland reports it: color stops, then an optional angle
// ("ee33ccff ee00ff99 45deg"). Null when nothing in it is a color.
function gradient(value) {
  var parts = String(value === undefined || value === null ? "" : value).trim().split(/\s+/)
  var colors = []
  var angle = 0
  for (var i = 0; i < parts.length; i++) {
    var deg = parts[i].match(/^(-?\d+(?:\.\d+)?)deg$/)
    if (deg) { angle = Number(deg[1]); continue }
    var color = hyprColor(parts[i])
    if (color) colors.push(color)
  }
  return colors.length > 0 ? { colors: colors, angle: angle } : null
}

// The answers of `hyprctl -j --batch "getoption ... ; ..."`: JSON objects one
// after another, and an error line for an option this Hyprland lacks. Only
// the options in OPTIONS, by name, each with its value.
function answeredOptions(text) {
  var answers = {}
  var chunks = String(text || "").trim().split(/\n\s*\n/)
  for (var i = 0; i < chunks.length; i++) {
    var json = null
    try { json = JSON.parse(chunks[i]) } catch (_error) { continue }
    if (!json || typeof json !== "object" || typeof json.option !== "string") continue
    if (OPTIONS.indexOf(json.option) === -1) continue
    var value = rawValue(json)
    if (value !== undefined) answers[json.option] = value
  }
  return answers
}

// How many of OPTIONS the batch answered: none means Hyprland did not answer
// (not running, or no hyprctl), and the caller keeps what it had.
function countAnswers(text) {
  return Object.keys(answeredOptions(text)).length
}

// The batch's answers over the previous look: what was not answered keeps
// its value.
function parseBatch(text, previous) {
  var look = copyLook(previous)
  var answers = answeredOptions(text)
  for (var option in answers) {
    var value = answers[option]
    switch (option) {
    case "decoration:rounding":
      if (isFinite(Number(value))) look.rounding = clamp(value, 0, 100)
      break
    case "decoration:rounding_power":
      if (isFinite(Number(value))) look.roundingPower = clamp(value, 1, 10)
      break
    case "decoration:active_opacity":
      if (isFinite(Number(value))) look.activeOpacity = clamp(value, 0, 1)
      break
    case "decoration:inactive_opacity":
      if (isFinite(Number(value))) look.inactiveOpacity = clamp(value, 0, 1)
      break
    case "decoration:blur:enabled":
      look.blur = truthy(value)
      break
    case "general:gaps_in":
      if (isFinite(firstNumber(value))) look.gapsIn = clamp(Math.round(firstNumber(value)), 0, 500)
      break
    case "general:gaps_out":
      if (isFinite(firstNumber(value))) look.gapsOut = clamp(Math.round(firstNumber(value)), 0, 500)
      break
    case "general:border_size":
      if (isFinite(Number(value))) look.borderSize = clamp(Math.round(Number(value)), 0, 20)
      break
    case "general:col.active_border":
      look.activeBorder = gradient(value) || look.activeBorder
      break
    case "general:col.inactive_border":
      look.inactiveBorder = gradient(value) || look.inactiveBorder
      break
    case "animations:enabled":
      look.animations = truthy(value)
      break
    }
  }
  return look
}

// How opaque a shell panel is drawn: see-through with blur behind it, as the
// dock is (0.72); without blur what shows through is unreadable, so nearly
// opaque (0.96). Hyprland's window opacity, focused or not as the panel is,
// scales both, as it does a window.
var PANEL_ALPHA_BLURRED = 0.72
var PANEL_ALPHA_PLAIN = 0.96

function panelAlpha(look, focused) {
  var values = look || DEFAULTS
  var base = values.blur ? PANEL_ALPHA_BLURRED : PANEL_ALPHA_PLAIN
  var opacity = focused === false ? values.inactiveOpacity : values.activeOpacity
  return clamp(base * Math.max(0.5, clamp(opacity === undefined ? 1 : opacity, 0, 1)), 0.3, 1)
}

// A frame as a window's: Hyprland's border width and its active (or inactive)
// border colors, in the spec Border.qml and BorderSurface take.
function borderSpec(look, focused) {
  var values = look || DEFAULTS
  var border = (focused === false ? values.inactiveBorder : values.activeBorder) || DEFAULTS.activeBorder
  var colors = border.colors && border.colors.length > 0 ? border.colors : DEFAULTS.activeBorder.colors
  var width = Math.max(0, Math.round(Number(values.borderSize) || 0))
  return {
    color: colors[0],
    widths: { top: width, right: width, bottom: width, left: width },
    gradient: { colors: colors.slice(), angle: Number(border.angle) || 0, enabled: colors.length > 1 }
  }
}
