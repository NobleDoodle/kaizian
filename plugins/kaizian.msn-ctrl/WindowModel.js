.pragma library

var MAX_SELECTED_GRID_CAPTURES = 12
var MAX_WORKSPACE_THUMBNAIL_CAPTURES = 4

function numberOr(value, fallback) {
  var parsed = Number(value)
  return isFinite(parsed) ? parsed : fallback
}

function valuesOf(value) {
  if (Array.isArray(value)) return value
  if (value && typeof value !== "string" && typeof value.length === "number") return value
  if (value && Array.isArray(value.values)) return value.values
  return []
}

function metadata(toplevel) {
  return toplevel && toplevel.lastIpcObject ? toplevel.lastIpcObject : ({})
}

function workspaceId(toplevel) {
  if (toplevel && toplevel.workspace)
    return numberOr(toplevel.workspace.id, -1)

  var data = metadata(toplevel)
  if (data.workspace) return numberOr(data.workspace.id, -1)
  return -1
}

function monitorId(toplevel) {
  if (toplevel && toplevel.monitor)
    return numberOr(toplevel.monitor.id, -1)

  return numberOr(metadata(toplevel).monitor, -1)
}

function historyRank(toplevel) {
  var data = metadata(toplevel)
  var rank = numberOr(data.focusHistoryID,
    numberOr(toplevel && toplevel.focusHistoryID, 2147483647))
  return rank >= 0 ? rank : 2147483647
}

function stableAddress(toplevel) {
  var data = metadata(toplevel)
  return String((toplevel && toplevel.address) || data.address || data.stableId || "")
}

function isVisibleToplevel(toplevel) {
  if (!toplevel || !toplevel.wayland) return false

  var data = metadata(toplevel)
  // As SwitcherModel.isSwitchable: a window Hyprland never reported as mapped is left out.
  if (data.mapped !== true || data.hidden === true || data.acceptsInput === false) return false
  return workspaceId(toplevel) > 0 && monitorId(toplevel) >= 0
}

function visibleToplevels(toplevels, wantedWorkspaceId, wantedMonitorId) {
  var source = valuesOf(toplevels)
  var workspace = numberOr(wantedWorkspaceId, -1)
  var monitor = numberOr(wantedMonitorId, -1)
  var result = []

  for (var i = 0; i < source.length; i++) {
    var toplevel = source[i]
    if (!isVisibleToplevel(toplevel)) continue
    if (workspaceId(toplevel) !== workspace) continue
    if (monitorId(toplevel) !== monitor) continue
    result.push(toplevel)
  }

  result.sort(function(left, right) {
    var byHistory = historyRank(left) - historyRank(right)
    if (byHistory !== 0) return byHistory

    var leftAddress = stableAddress(left)
    var rightAddress = stableAddress(right)
    return leftAddress < rightAddress ? -1 : (leftAddress > rightAddress ? 1 : 0)
  })
  return result
}

function desktopToplevels(toplevels, wantedWorkspaceId, wantedMonitorId) {
  var source = valuesOf(toplevels)
  var workspace = numberOr(wantedWorkspaceId, -1)
  var monitor = numberOr(wantedMonitorId, -1)
  var result = []

  for (var i = 0; i < source.length; i++) {
    var toplevel = source[i]
    if (!isVisibleToplevel(toplevel) || monitorId(toplevel) !== monitor) continue
    if (workspaceId(toplevel) !== workspace && metadata(toplevel).pinned !== true) continue
    result.push(toplevel)
  }

  result.sort(function(left, right) {
    var byHistory = historyRank(right) - historyRank(left)
    if (byHistory !== 0) return byHistory
    var leftAddress = stableAddress(left)
    var rightAddress = stableAddress(right)
    return leftAddress < rightAddress ? -1 : (leftAddress > rightAddress ? 1 : 0)
  })
  return result
}

function boundedFront(values, limit, preferredAddress) {
  var source = valuesOf(values)
  var maximum = Math.max(0, Math.floor(numberOr(limit, 0)))
  if (maximum === 0) return []
  if (source.length <= maximum) return Array.prototype.slice.call(source)
  var result = Array.prototype.slice.call(source, 0, maximum)
  var wanted = String(preferredAddress || "")
  if (!wanted) return result
  for (var i = maximum; i < source.length; i++) {
    if (stableAddress(source[i]) === wanted) {
      result[result.length - 1] = source[i]
      break
    }
  }
  return result
}

function boundedBackStack(values, limit) {
  var source = valuesOf(values)
  var maximum = Math.max(0, Math.floor(numberOr(limit, 0)))
  if (maximum === 0) return []
  return Array.prototype.slice.call(source, Math.max(0, source.length - maximum))
}

function selectedGridCaptureModel(toplevels, workspaceId, monitorId, preferredAddress) {
  var all = visibleToplevels(toplevels, workspaceId, monitorId)
  var items = boundedFront(all, MAX_SELECTED_GRID_CAPTURES, preferredAddress)
  return {
    items: items,
    totalCount: all.length,
    omittedCount: Math.max(0, all.length - items.length)
  }
}

function workspaceThumbnailCaptureModel(toplevels, workspaceId, monitorId) {
  var all = desktopToplevels(toplevels, workspaceId, monitorId)
  var items = boundedBackStack(all, MAX_WORKSPACE_THUMBNAIL_CAPTURES)
  return {
    items: items,
    totalCount: all.length,
    omittedCount: Math.max(0, all.length - items.length)
  }
}

function workspaceThumbnailRect(toplevel, monitor, frameWidth, frameHeight, padding, gap) {
  var data = metadata(toplevel)
  var at = valuesOf(data.at)
  var size = valuesOf(data.size)
  var monitorWidth = numberOr(monitor && monitor.width, 0)
  var monitorHeight = numberOr(monitor && monitor.height, 0)
  var width = numberOr(frameWidth, 0)
  var height = numberOr(frameHeight, 0)
  if (at.length < 2 || size.length < 2 || monitorWidth <= 0 || monitorHeight <= 0
      || width <= 0 || height <= 0) return null

  // One scale for both axes, cropped and centered in the frame less its
  // padding. Stretching the axes separately would make each capture, which
  // keeps its own aspect ratio, shrink inside its slot and open wide gaps
  // between neighboring windows. Each window then gives up gap / 2 per side.
  var inset = Math.max(0, numberOr(padding, 0))
  var spacing = Math.max(0, numberOr(gap, 0)) / 2
  var scale = Math.max(Math.max(1, width - 2 * inset) / monitorWidth,
    Math.max(1, height - 2 * inset) / monitorHeight)
  var offsetX = (width - monitorWidth * scale) / 2
  var offsetY = (height - monitorHeight * scale) / 2
  var scaledWidth = numberOr(size[0], 1) * scale
  var scaledHeight = numberOr(size[1], 1) * scale
  return {
    x: offsetX + (numberOr(at[0], 0) - numberOr(monitor && monitor.x, 0)) * scale
      + Math.min(spacing, scaledWidth / 4),
    y: offsetY + (numberOr(at[1], 0) - numberOr(monitor && monitor.y, 0)) * scale
      + Math.min(spacing, scaledHeight / 4),
    width: Math.max(1, scaledWidth - 2 * Math.min(spacing, scaledWidth / 4)),
    height: Math.max(1, scaledHeight - 2 * Math.min(spacing, scaledHeight / 4))
  }
}




// Kaizian gives every monitor ten workspaces of its own: 1-10 on the first,
// 11-20 on the next, and so on. A block is one monitor's ten, a slot the
// number from 1 to 10 a space has inside it.
var SPACE_SLOTS = 10
var MAX_SPACE_ID = 1000
// A monitor never has fewer spaces than this; the spare ones may be empty.
var MIN_SPACES = 2

function isSpaceId(id) {
  return Math.floor(id) === id && id > 0 && id <= MAX_SPACE_ID
}

function spaceBlock(id) {
  var value = numberOr(id, -1)
  return isSpaceId(value) ? Math.floor((value - 1) / SPACE_SLOTS) : 0
}

function spaceSlot(id) {
  return (numberOr(id, 1) - 1) % SPACE_SLOTS + 1
}

// Saved space IDs of every monitor, sorted, without repeats or strangers.
function normalizedSpaceIds(values) {
  var source = valuesOf(values)
  var ids = []
  for (var i = 0; i < source.length; i++) {
    var id = numberOr(source[i], -1)
    if (isSpaceId(id) && ids.indexOf(id) === -1) ids.push(id)
  }
  ids.sort(function(left, right) { return left - right })
  return ids
}

// The spaces each monitor must keep while they are empty: the saved ones in
// its block, plus the lowest free ones it takes to reach MIN_SPACES. A space
// that merely happens to be shown does not count toward the minimum, so
// visiting an empty space never moves the spare one. Takes monitors as
// { id, name, activeId } and live workspaces as { id, monitorId, windows };
// returns { id, name, block, ids } for each monitor.
function keptSpaces(monitors, workspaces, managedIds) {
  var live = valuesOf(workspaces)
  var managed = normalizedSpaceIds(managedIds)
  var screens = valuesOf(monitors).slice().filter(function(monitor) {
    return isSpaceId(numberOr(monitor.activeId, -1))
  })
  screens.sort(function(left, right) { return left.id - right.id })

  // Without Kaizian's blocks two monitors share 1-10: each space has one owner.
  var owner = ({})
  for (var i = 0; i < live.length; i++) owner[live[i].id] = live[i].monitorId

  var plan = []
  for (var j = 0; j < screens.length; j++) {
    var screen = screens[j]
    var block = spaceBlock(screen.activeId)
    var kept = []
    var count = 0
    for (var slot = 1; slot <= SPACE_SLOTS; slot++) {
      var id = block * SPACE_SLOTS + slot
      var saved = managed.indexOf(id) >= 0
      if (owner[id] === undefined && saved) owner[id] = screen.id
      if (owner[id] !== screen.id) continue
      var occupied = live.some(function(workspace) {
        return workspace.id === id && workspace.windows > 0
      })
      if (saved) kept.push(id)
      if (saved || occupied) count++
    }
    for (var spare = 1; spare <= SPACE_SLOTS && count < MIN_SPACES; spare++) {
      var spareId = block * SPACE_SLOTS + spare
      if (owner[spareId] !== undefined && owner[spareId] !== screen.id) continue
      if (kept.indexOf(spareId) >= 0 || live.some(function(workspace) {
        return workspace.id === spareId && workspace.windows > 0
      })) continue
      owner[spareId] = screen.id
      kept.push(spareId)
      count++
    }
    kept.sort(function(left, right) { return left - right })
    plan.push({ id: screen.id, name: screen.name, block: block, ids: kept })
  }
  return plan
}

// Hyprland drops an empty workspace nobody looks at unless a rule makes it
// persistent. This hands it the kept spaces and withdraws the rules of those
// no longer kept, which drops them if they are empty. What was asked for last
// lives in Hyprland's own Lua state, so a restarted shell leaves nothing
// behind, and a config reload, which clears both, starts over.
function keptSpacesLua(plan) {
  var wanted = []
  var source = valuesOf(plan)
  for (var i = 0; i < source.length; i++) {
    if (!/^[A-Za-z0-9_.:-]{1,64}$/.test(String(source[i].name))) continue
    for (var j = 0; j < source[i].ids.length; j++)
      if (isSpaceId(source[i].ids[j]))
        wanted.push("[" + source[i].ids[j] + '] = "' + source[i].name + '"')
  }
  return [
    "local wanted = { " + wanted.join(", ") + " }",
    "local kept = _G.omission_kept_spaces or {}",
    "for id, monitor in pairs(wanted) do",
    "  if kept[id] ~= monitor then",
    "    hl.workspace_rule({ workspace = tostring(id), monitor = monitor, persistent = true })",
    "  end",
    "end",
    "for id in pairs(kept) do",
    "  if not wanted[id] then",
    "    hl.workspace_rule({ workspace = tostring(id), persistent = false })",
    "  end",
    "end",
    "_G.omission_kept_spaces = wanted"
  ].join("\n")
}

// The spaces of one block: the selected one, the given saved or kept ones,
// and every live workspace on the wanted monitor (any monitor when negative).
function workspaceIds(workspaces, wantedMonitorId, selectedWorkspaceId, managedIds, block) {
  var first = Math.max(0, Math.floor(numberOr(block, 0))) * SPACE_SLOTS
  var source = valuesOf(workspaces)
  var monitor = numberOr(wantedMonitorId, -1)
  var selected = numberOr(selectedWorkspaceId, -1)
  var ids = []

  function include(id) {
    if (id > first && id <= first + SPACE_SLOTS && ids.indexOf(id) === -1) ids.push(id)
  }

  include(selected)
  var managed = valuesOf(managedIds)
  for (var i = 0; i < managed.length; i++) include(numberOr(managed[i], -1))

  for (var j = 0; j < source.length; j++) {
    var workspace = source[j]
    if (!workspace) continue

    var workspaceMonitor = workspace.monitor
      ? numberOr(workspace.monitor.id, -1)
      : numberOr(workspace.lastIpcObject && workspace.lastIpcObject.monitor, -1)
    if (monitor >= 0 && workspaceMonitor !== monitor) continue
    include(numberOr(workspace.id, -1))
  }

  ids.sort(function(left, right) { return left - right })
  return ids
}

// Workspace IDs for the bar indicator. Keeps empty workspaces between 1 and
// the highest active/managed/focused workspace visible so shifting between
// spaces never hides lower empty ones:
//   "five"             : 1..max(5, highest)
//   "ten"              : 1..10
//   "dynamic" (default): 1..max(MIN_SPACES, highest)
// counted inside the monitor's block.
function barWorkspaceIds(workspaces, wantedMonitorId, selectedWorkspaceId, managedIds, barSpacesMode, block) {
  var mode = String(barSpacesMode || "").trim().toLowerCase()
  if (BAR_SPACES_MODES.indexOf(mode) < 0) mode = DEFAULT_BAR_SPACES_MODE
  var active = workspaceIds(workspaces, wantedMonitorId, selectedWorkspaceId, managedIds, block)
  var first = Math.max(0, Math.floor(numberOr(block, 0))) * SPACE_SLOTS
  var highest = active.length > 0 ? active[active.length - 1] - first : 1
  var floor = mode === "ten" ? 10 : (mode === "five" ? 5 : MIN_SPACES)
  var count = Math.min(SPACE_SLOTS, Math.max(floor, highest))
  var ids = []
  for (var i = 1; i <= count; i++) ids.push(first + i)
  return ids
}

// A Hyprland border color as `hyprctl getoption` reports it ("ffb8603d
// ff33ccff 45deg"), or as written in config (rgba(33ccffee), rgb(33ccff),
// 0xff33ccff): every color stop as "#AARRGGBB" and the angle in degrees.
// Up to ten stops, the most Kaizian's border overlay draws.
function hyprBorderGradient(value) {
  var tokens = String(value || "").trim().split(/\s+/)
  var colors = []
  var angle = 0
  for (var i = 0; i < tokens.length; i++) {
    var token = tokens[i]
    var degrees = /^(-?\d+(?:\.\d+)?)deg$/i.exec(token)
    if (degrees) { angle = Number(degrees[1]); continue }
    var hex = ""
    var wrapped = /^rgba?\(([0-9a-f]{6}|[0-9a-f]{8})\)$/i.exec(token)
    if (wrapped) {
      hex = wrapped[1].length === 6 ? "ff" + wrapped[1]
        : wrapped[1].slice(6) + wrapped[1].slice(0, 6)
    } else {
      var plain = /^(?:0x)?([0-9a-f]{6}|[0-9a-f]{8})$/i.exec(token)
      if (plain) hex = plain[1].length === 6 ? "ff" + plain[1] : plain[1]
    }
    if (hex && colors.length < 10) colors.push("#" + hex.toLowerCase())
  }
  return { colors: colors, angle: angle }
}

// The line a QML LinearGradient needs to reproduce Hyprland's border
// gradient over a w x h border box. Hyprland's shader does not project a
// geometric angle: for an angle in 0-90 degrees it takes
// progress = sin(a) * y/h + (1 - sin(a)) * x/w, mirroring x, y or both for the
// other quadrants. That is linear in x and y, so one gradient line holds it.
function hyprGradientLine(w, h, angle) {
  var width = Math.max(1, numberOr(w, 1))
  var height = Math.max(1, numberOr(h, 1))
  var degrees = ((numberOr(angle, 0) % 360) + 360) % 360
  var flipX = degrees > 90 && degrees <= 270
  var flipY = degrees > 180
  var finalAngle = degrees > 270 ? 360 - degrees
    : degrees > 180 ? degrees - 180
    : degrees > 90 ? 180 - degrees : degrees
  var sine = Math.sin(finalAngle * Math.PI / 180)
  // progress = c0 + cx * x + cy * y
  var cx = (1 - sine) / width * (flipX ? -1 : 1)
  var cy = sine / height * (flipY ? -1 : 1)
  var c0 = (flipX ? 1 - sine : 0) + (flipY ? sine : 0)
  var norm = cx * cx + cy * cy
  var x1 = -c0 * cx / norm
  var y1 = -c0 * cy / norm
  return { x1: x1, y1: y1, x2: x1 + cx / norm, y2: y1 + cy / norm }
}

// Hyprland's outer border radius: rounding + border_size, less the
// correction it applies when rounding_power is under 2. Square stays square.
function hyprOuterRadius(innerRadius, thickness, power) {
  var inner = Math.max(0, numberOr(innerRadius, 0))
  var border = Math.max(0, numberOr(thickness, 0))
  if (inner <= 0) return 0
  var correction = border * (Math.SQRT2 - 1) * Math.max(2 - numberOr(power, 2), 0)
  return Math.max(0, inner + border - correction)
}

// An SVG rounded rectangle whose corners follow Hyprland's rounding_power:
// |x|^p + |y|^p = r^p (2 is a circle, larger is a squircle).
function superellipseRectPath(x, y, w, h, radius, power) {
  var r = Math.max(0, Math.min(numberOr(radius, 0), w / 2, h / 2))
  var exponent = 2 / Math.max(1, Math.min(10, numberOr(power, 2)))
  function n(value) { return Math.round(value * 1000) / 1000 }
  if (r <= 0)
    return "M " + n(x) + " " + n(y) + " H " + n(x + w) + " V " + n(y + h)
      + " H " + n(x) + " Z"
  var corners = [
    [x + w - r, y + r, -90], [x + w - r, y + h - r, 0],
    [x + r, y + h - r, 90], [x + r, y + r, 180]
  ]
  var steps = 16
  var parts = []
  for (var c = 0; c < corners.length; c++) {
    for (var k = 0; k <= steps; k++) {
      var t = (corners[c][2] + 90 * k / steps) * Math.PI / 180
      var cos = Math.cos(t)
      var sin = Math.sin(t)
      var px = corners[c][0] + r * (cos < 0 ? -1 : 1) * Math.pow(Math.abs(cos), exponent)
      var py = corners[c][1] + r * (sin < 0 ? -1 : 1) * Math.pow(Math.abs(sin), exponent)
      parts.push((parts.length === 0 ? "M " : "L ") + n(px) + " " + n(py))
    }
  }
  return parts.join(" ") + " Z"
}

// The ring Hyprland paints around a window, as one even-odd SVG path over the
// border box: the outer edge border_size out from the window, the inner edge
// on the window's own rounded outline.
function hyprBorderPath(w, h, innerRadius, thickness, power) {
  var border = Math.max(0, numberOr(thickness, 0))
  var width = Math.max(0, numberOr(w, 0))
  var height = Math.max(0, numberOr(h, 0))
  if (border <= 0 || width <= 2 * border || height <= 2 * border) return ""
  return superellipseRectPath(0, 0, width, height,
      hyprOuterRadius(innerRadius, border, power), power)
    + " " + superellipseRectPath(border, border, width - 2 * border,
      height - 2 * border, innerRadius, power)
}

// Hyprland's animation tree for the workspace leaves: a node that is not
// overridden takes its parent's whole config, up to global (enabled, speed 8,
// the "default" curve). Speed is in deciseconds.
var HYPR_ANIMATION_PARENTS = {
  workspacesIn: "workspaces", workspacesOut: "workspaces", workspaces: "global"
}
var HYPR_DEFAULT_BEZIER = [0, 0.75, 0.15, 1]

// One animation leaf as Hyprland resolves it, from `hyprctl -j animations`
// ([leaves, beziers]): enabled, duration in ms, cubic bezier control points
// [x1, y1, x2, y2], and style.
function hyprAnimation(animations, name) {
  var data = Array.isArray(animations) ? animations : []
  var leaves = Array.isArray(data[0]) ? data[0] : []
  var curves = Array.isArray(data[1]) ? data[1] : []
  function leaf(leafName) {
    for (var i = 0; i < leaves.length; i++)
      if (leaves[i] && leaves[i].name === leafName) return leaves[i]
    return null
  }
  var node = null
  for (var current = String(name || ""); current; current = HYPR_ANIMATION_PARENTS[current] || "") {
    var entry = leaf(current)
    if (entry && entry.overridden) { node = entry; break }
  }
  var bezierName = node && node.bezier ? String(node.bezier) : "default"
  var bezier = HYPR_DEFAULT_BEZIER
  for (var c = 0; c < curves.length; c++) {
    var curve = curves[c]
    if (!curve || curve.name !== bezierName) continue
    var points = [curve.X0, curve.Y0, curve.X1, curve.Y1].map(function(value) { return numberOr(value, NaN) })
    if (points.every(isFinite)) bezier = points
  }
  return {
    enabled: node ? node.enabled !== false : true,
    duration: Math.max(0, numberOr(node ? node.speed : 8, 8) * 100),
    bezier: bezier,
    style: node ? String(node.style || "") : ""
  }
}

// Whether Hyprland moves the new workspace in from the right ("left" in its
// code): by id order, reversed by animations:workspace_wraparound when the
// switch is between the lowest and highest open workspaces.
function workspaceSlideLeft(newId, oldId, openIds, wraparound) {
  var next = numberOr(newId, 0)
  var previous = numberOr(oldId, 0)
  var wrap = false
  if (wraparound) {
    var ids = valuesOf(openIds).map(function(id) { return numberOr(id, -1) })
      .filter(function(id) { return id > 0 })
    ids.push(next, previous)
    wrap = Math.min(next, previous) === Math.min.apply(null, ids)
      && Math.max(next, previous) === Math.max.apply(null, ids)
  }
  return wrap !== (next > previous)
}

// One side of Hyprland's workspace switch for a style: the start and end of
// its offset and alpha. Ported from Animation::Workspace::startAnimation:
// slide / slidevert travel the screen plus gaps_workspaces, slidefade(vert)
// travels the screen and fades, fade only fades; "slide top|bottom|left|right"
// fixes the direction and a trailing "N%" scales the distance.
function workspaceSwitchMotion(style, entering, left, width, height, gap) {
  var text = String(style || "").trim()
  var args = text.split(/\s+/)
  var vertical = text.indexOf("slidevert") === 0 || text.indexOf("slidefadevert") === 0
  var fromLeft = !!left
  if (args.length > 1) {
    if (args[1] === "top") { fromLeft = false; vertical = true }
    else if (args[1] === "bottom") { fromLeft = true; vertical = true }
    else if (args[1] === "left") { fromLeft = false; vertical = false }
    else if (args[1] === "right") { fromLeft = true; vertical = false }
  }
  var percent = 100
  var last = args[args.length - 1]
  if (/%$/.test(last) && isFinite(parseInt(last, 10))) percent = parseInt(last, 10)
  var span = vertical ? Math.max(0, numberOr(height, 0)) : Math.max(0, numberOr(width, 0))
  var fade = text.indexOf("slidefade") === 0
  var distance = text === "fade" ? 0
    : (fade ? span : span + Math.max(0, numberOr(gap, 0))) * percent / 100
  var sign = fromLeft ? 1 : -1
  var away = (entering ? sign * distance : -sign * distance) || 0
  var fades = fade || text === "fade"
  var motion = { fromX: 0, fromY: 0, toX: 0, toY: 0, fromAlpha: 1, toAlpha: 1 }
  if (entering) {
    motion[vertical ? "fromY" : "fromX"] = away
    if (fades) motion.fromAlpha = 0
  } else {
    motion[vertical ? "toY" : "toX"] = away
    if (fades) motion.toAlpha = 0
  }
  return motion
}

var BAR_STYLES = ["numbers", "dots", "pills", "lines"]
var BAR_SPACES_MODES = ["five", "ten", "dynamic"]
// What a new install (and a missing or unknown value) gets: pills, dynamic spaces.
// The arrays above keep their order: it is the order the overview lists and cycles them.
var DEFAULT_BAR_STYLE = "pills"
var DEFAULT_BAR_SPACES_MODE = "dynamic"

// The plugin's own settings (omission-settings.json), chosen in the overview:
// the bar indicator's style, workspace range mode, and whether it shows at all.
// Anything missing or unknown falls back to the defaults above, shown.
function normalizedSettings(values) {
  var source = values && typeof values === "object" && !Array.isArray(values)
    ? values : {}
  var style = String(source.barStyle || "").trim().toLowerCase()
  var spacesMode = String(source.barSpacesMode || "").trim().toLowerCase()
  return {
    barStyle: BAR_STYLES.indexOf(style) >= 0 ? style : DEFAULT_BAR_STYLE,
    showBarSpaces: source.showBarSpaces !== false,
    barSpacesMode: BAR_SPACES_MODES.indexOf(spacesMode) >= 0 ? spacesMode : DEFAULT_BAR_SPACES_MODE
  }
}

// The style `step` places after `style` in BAR_STYLES, wrapping both ways.
function nextBarStyle(style, step) {
  var index = BAR_STYLES.indexOf(String(style))
  if (index < 0) index = 0
  var count = BAR_STYLES.length
  return BAR_STYLES[((index + Math.trunc(numberOr(step, 0))) % count + count) % count]
}

// The workspace mode `step` places after `mode` in BAR_SPACES_MODES, wrapping both ways.
function nextBarSpacesMode(mode, step) {
  var index = BAR_SPACES_MODES.indexOf(String(mode))
  if (index < 0) index = 0
  var count = BAR_SPACES_MODES.length
  return BAR_SPACES_MODES[((index + Math.trunc(numberOr(step, 0))) % count + count) % count]
}

function gridColumns(count, width, height) {
  var size = Math.max(0, Math.floor(numberOr(count, 0)))
  if (size <= 1) return size

  var availableWidth = Math.max(1, numberOr(width, 1))
  var availableHeight = Math.max(1, numberOr(height, 1))
  var aspect = Math.max(0.5, Math.min(6, availableWidth / availableHeight))
  var columns = Math.ceil(Math.sqrt(size * aspect * 0.95))
  return Math.max(1, Math.min(size, columns))
}

function nextGridIndex(index, horizontal, vertical, columns, count) {
  var size = Math.max(0, Math.floor(numberOr(count, 0)))
  if (size === 0) return -1

  var current = Math.floor(numberOr(index, 0))
  if (current < 0 || current >= size) current = 0

  var horizontalStep = Math.sign(numberOr(horizontal, 0))
  if (horizontalStep !== 0)
    return ((current + horizontalStep) % size + size) % size

  var verticalStep = Math.sign(numberOr(vertical, 0))
  if (verticalStep === 0) return current

  var columnCount = Math.max(1, Math.min(size, Math.floor(numberOr(columns, 1))))
  var rowCount = Math.ceil(size / columnCount)
  var currentRow = Math.floor(current / columnCount)
  var currentColumn = current % columnCount
  var targetRow = ((currentRow + verticalStep) % rowCount + rowCount) % rowCount
  var rowStart = targetRow * columnCount
  var rowLength = Math.min(columnCount, size - rowStart)
  return rowStart + Math.min(currentColumn, rowLength - 1)
}

function nextFreeWorkspaceId(existingIds, cap) {
  var ceiling = Math.floor(numberOr(cap, 10))
  if (ceiling < 1) return -1

  var taken = []
  var source = valuesOf(existingIds)
  for (var i = 0; i < source.length; i++) {
    var id = Math.floor(numberOr(source[i], -1))
    if (id > 0) taken.push(id)
  }

  for (var candidate = 1; candidate <= ceiling; candidate++) {
    if (taken.indexOf(candidate) === -1) return candidate
  }
  return -1
}

function moveArrayValue(values, from, to) {
  var size = valuesOf(values).length
  var source = Math.floor(numberOr(from, -1))
  var target = Math.floor(numberOr(to, -1))
  if (size === 0 || source < 0 || source >= size || target < 0 || target >= size
    || source === target) return null

  var next = []
  for (var i = 0; i < size; i++) next.push(values[i])
  var moved = next.splice(source, 1)[0]
  next.splice(target, 0, moved)
  return next
}

function reassignPlan(currentIds, desiredIds, tempBase, existingIds) {
  var current = valuesOf(currentIds)
  var desired = valuesOf(desiredIds)
  if (current.length === 0 || current.length !== desired.length) return []

  var base = Math.floor(numberOr(tempBase, 0))
  if (base <= 0) return []

  var existing = existingIds === undefined ? desired : valuesOf(existingIds)
  var phase = []
  var seen = []
  for (var i = 0; i < existing.length; i++) {
    var workspace = numberOr(existing[i], -1)
    if (workspace <= 0 || seen.indexOf(workspace) !== -1) continue
    seen.push(workspace)

    var position = desired.indexOf(workspace)
    if (position < 0) continue
    var targetId = numberOr(current[position], -1)
    if (targetId <= 0 || targetId === workspace) continue
    phase.push({ workspace: workspace, temporaryId: base + phase.length, targetId: targetId })
  }

  var moves = []
  for (var j = 0; j < phase.length; j++)
    moves.push({ workspace: phase[j].workspace, id: phase[j].temporaryId })
  for (var k = 0; k < phase.length; k++)
    moves.push({ workspace: phase[k].temporaryId, id: phase[k].targetId })
  return moves
}

function removalNeighbor(ids, removedId) {
  var source = valuesOf(ids)
  if (source.length <= MIN_SPACES) return -1

  var index = source.indexOf(Math.floor(numberOr(removedId, -1)))
  if (index === -1) return -1
  return index > 0 ? numberOr(source[index - 1], -1) : numberOr(source[1], -1)
}

function remapWorkspaceIds(ids, currentIds, desiredIds) {
  var source = valuesOf(ids)
  var current = valuesOf(currentIds)
  var desired = valuesOf(desiredIds)
  if (current.length === 0 || current.length !== desired.length) return []

  var remapped = []
  for (var i = 0; i < source.length; i++) {
    var oldId = numberOr(source[i], -1)
    var position = desired.indexOf(oldId)
    if (position < 0) continue
    var newId = numberOr(current[position], -1)
    if (newId > 0 && remapped.indexOf(newId) === -1) remapped.push(newId)
  }
  remapped.sort(function(left, right) { return left - right })
  return remapped
}

function normalizedSpaceName(value, limit) {
  var text = String(value || "").replace(/[<>&]/g, "").replace(/\s+/g, " ").trim()
  var maximum = Math.max(1, numberOr(limit, 32))
  return text.slice(0, maximum)
}

function remapSpaceNames(names, currentIds, desiredIds) {
  var source = names && typeof names === "object" ? names : ({})
  var current = valuesOf(currentIds)
  var desired = valuesOf(desiredIds)
  var canRemap = current.length > 0 && current.length === desired.length
  var result = ({})

  for (var key in source) {
    var oldId = Math.floor(numberOr(key, -1))
    var name = normalizedSpaceName(source[key], 32)
    if (oldId <= 0 || !name) continue

    var newId = oldId
    if (canRemap) {
      var position = desired.indexOf(oldId)
      if (position >= 0) newId = Math.floor(numberOr(current[position], oldId))
    }
    if (newId > 0) result[String(newId)] = name
  }
  return result
}

function spaceCardIndexAt(x, y, count, cardWidth, cardHeight, cardSpacing) {
  var numericCount = Math.floor(numberOr(count, 0))
  var size = numericCount > 0 ? numericCount : valuesOf(count).length
  var width = numberOr(cardWidth, 0)
  var height = numberOr(cardHeight, 0)
  var spacing = Math.max(0, numberOr(cardSpacing, 0))
  if (size === 0 || width <= 0 || height <= 0) return -1

  var px = Number(x)
  var py = Number(y)
  if (!isFinite(px) || !isFinite(py)) return -1
  if (px < 0 || py < 0 || py >= height) return -1

  var step = width + spacing
  var slot = Math.floor(px / step)
  if (slot >= size) return -1
  return px - slot * step < width ? slot : -1
}


function shortenedTitle(value, limit) {
  var text = String(value || "").replace(/\s+/g, " ").trim()
  var maximum = Math.max(1, numberOr(limit, 80))
  return text.length <= maximum ? text : text.slice(0, maximum - 1) + "…"
}

// Arrow-key movement over the tiled layout: the nearest window whose centre
// lies in the pressed direction, preferring ones that share the current
// window's row (or column), the way Hyprland's own focus movement does. Ties
// go to the most recently used window. Stays put at an edge, no wrapping.
function spatialNeighborIndex(rects, index, horizontal, vertical) {
  var list = valuesOf(rects)
  var count = list.length
  if (count === 0) return -1
  var dx = numberOr(horizontal, 0) > 0 ? 1 : (numberOr(horizontal, 0) < 0 ? -1 : 0)
  var dy = dx !== 0 ? 0 : (numberOr(vertical, 0) > 0 ? 1 : (numberOr(vertical, 0) < 0 ? -1 : 0))
  var current = numberOr(index, -1)
  if (current < 0 || current >= count || !list[current]) return 0
  if (dx === 0 && dy === 0) return current

  var from = list[current]
  var fromX = from.x + from.width / 2
  var fromY = from.y + from.height / 2
  var best = current
  var bestScore = Infinity
  for (var i = 0; i < count; i++) {
    var rect = list[i]
    if (i === current || !rect) continue
    var centerX = rect.x + rect.width / 2
    var centerY = rect.y + rect.height / 2
    var along = dx !== 0 ? (centerX - fromX) * dx : (centerY - fromY) * dy
    if (along <= 0) continue
    var overlaps = dx !== 0
      ? rect.y < from.y + from.height && rect.y + rect.height > from.y
      : rect.x < from.x + from.width && rect.x + rect.width > from.x
    // Distance between the facing edges, so windows that both touch the
    // current one count as equally near however wide they are.
    var gap = Math.max(0, dx > 0 ? rect.x - (from.x + from.width)
      : dx < 0 ? from.x - (rect.x + rect.width)
      : dy > 0 ? rect.y - (from.y + from.height)
      : from.y - (rect.y + rect.height))
    var across = dx !== 0 ? Math.abs(centerY - fromY) : Math.abs(centerX - fromX)
    var score = (overlaps ? 0 : 1e6) + gap * 4 + across
    if (score < bestScore) {
      bestScore = score
      best = i
    }
  }
  return best
}

// ------------------------------------------- floating spaces fan out

// Every window on a workspace in Floating mode carries this tag
// (default/hypr/workspace-modes.lua), one snapped into a zone apart.
var FLOATING_WORKSPACE_TAG = "kaizian-floating-workspace"

function hasTag(toplevel, tag) {
  var tags = valuesOf(metadata(toplevel).tags)
  for (var i = 0; i < tags.length; i++) {
    // A dynamic tag is reported with a trailing "*".
    if (String(tags[i]).replace(/\*$/, "") === tag) return true
  }
  return false
}

// Whether the space these windows are on is in Floating mode.
function isFloatingSpace(toplevels) {
  var list = valuesOf(toplevels)
  for (var i = 0; i < list.length; i++) {
    if (hasTag(list[i], FLOATING_WORKSPACE_TAG)) return true
  }
  return false
}

function copyRect(rect) {
  return rect ? { x: rect.x, y: rect.y, width: rect.width, height: rect.height } : null
}

// How far two rectangles cut into each other on each axis (negative: apart).
function overlapAmount(a, b) {
  return {
    x: Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x),
    y: Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y)
  }
}

// Whether any two of the rectangles overlap by more than `tolerance` on both
// axes. Windows that only touch, as tiled ones do, do not.
function rectsOverlap(rects, tolerance) {
  var list = valuesOf(rects)
  var slack = Math.max(0, numberOr(tolerance, 1))
  for (var i = 0; i < list.length; i++) {
    for (var j = i + 1; j < list.length; j++) {
      if (!list[i] || !list[j]) continue
      var cut = overlapAmount(list[i], list[j])
      if (cut.x > slack && cut.y > slack) return true
    }
  }
  return false
}

// Pushes overlapping windows apart, each pair along the axis they overlap
// least on, half each way, until none overlaps (with `gap` between them).
// Windows clear of the rest stay where they are.
function spreadRects(rects, gap, rounds) {
  var out = valuesOf(rects).map(copyRect)
  var space = Math.max(0, numberOr(gap, 0))
  var limit = Math.max(1, Math.round(numberOr(rounds, 60)))
  for (var round = 0; round < limit; round++) {
    var moved = false
    for (var i = 0; i < out.length; i++) {
      for (var j = i + 1; j < out.length; j++) {
        var a = out[i]
        var b = out[j]
        if (!a || !b) continue
        var cut = overlapAmount(a, b)
        var needX = cut.x + space
        var needY = cut.y + space
        if (needX <= 0.01 || needY <= 0.01) continue
        // The later window goes right (or down) of the earlier one when their
        // centres line up, so the result never depends on rounding.
        if (needX <= needY) {
          var towardX = (b.x + b.width / 2) - (a.x + a.width / 2) < 0 ? -1 : 1
          a.x -= towardX * needX / 2
          b.x += towardX * needX / 2
        } else {
          var towardY = (b.y + b.height / 2) - (a.y + a.height / 2) < 0 ? -1 : 1
          a.y -= towardY * needY / 2
          b.y += towardY * needY / 2
        }
        moved = true
      }
    }
    if (!moved) return { rects: out, settled: true }
  }
  return { rects: out, settled: !rectsOverlap(out, 0.5) }
}

function rectsBounds(rects) {
  var box = null
  var list = valuesOf(rects)
  for (var i = 0; i < list.length; i++) {
    var r = list[i]
    if (!r) continue
    if (!box) {
      box = { left: r.x, top: r.y, right: r.x + r.width, bottom: r.y + r.height }
      continue
    }
    box.left = Math.min(box.left, r.x)
    box.top = Math.min(box.top, r.y)
    box.right = Math.max(box.right, r.x + r.width)
    box.bottom = Math.max(box.bottom, r.y + r.height)
  }
  return box ? { x: box.left, y: box.top, width: box.right - box.left, height: box.bottom - box.top } : null
}

function clamp(value, low, high) {
  return high < low ? (low + high) / 2 : Math.max(low, Math.min(high, value))
}

// Fits rectangles into `area`, all by one scale and never enlarged: shrunk only
// when they do not fit, then moved as little as keeps them inside.
function fitRects(rects, area) {
  var list = valuesOf(rects)
  var box = rectsBounds(list)
  if (!box) return { rects: list.map(copyRect), scale: 1 }
  var scale = Math.min(1, area.width / Math.max(1, box.width), area.height / Math.max(1, box.height))
  var width = box.width * scale
  var height = box.height * scale
  var left = clamp(box.x + (box.width - width) / 2, area.x, area.x + area.width - width)
  var top = clamp(box.y + (box.height - height) / 2, area.y, area.y + area.height - height)
  return {
    rects: list.map(function(r) {
      return r ? {
        x: left + (r.x - box.x) * scale,
        y: top + (r.y - box.y) * scale,
        width: r.width * scale,
        height: r.height * scale
      } : null
    }),
    scale: scale
  }
}

// Every window in centred rows, top to bottom and left to right in the order
// they stand on screen, all at one scale (never above 1). The number of rows
// is the one that leaves the windows largest; ties go to fewer rows.
// `orderRects`, when given, is where each window stands now (index for index,
// a null to use its rect): the rows follow it instead, so laying them out
// again keeps a card that was on the left on the left.
function rowRects(rects, area, gap, orderRects) {
  var list = valuesOf(rects)
  var hints = valuesOf(orderRects)
  var space = Math.max(0, numberOr(gap, 0))
  var order = []
  for (var i = 0; i < list.length; i++) if (list[i]) order.push(i)
  var centre = function(index, axis) {
    var r = hints[index] || list[index]
    return axis === "x" ? r.x + r.width / 2 : r.y + r.height / 2
  }
  order.sort(function(a, b) {
    return centre(a, "y") - centre(b, "y") || centre(a, "x") - centre(b, "x") || a - b
  })
  var count = order.length
  var best = null
  for (var rowCount = 1; rowCount <= count; rowCount++) {
    var rows = []
    var start = 0
    for (var k = 0; k < rowCount; k++) {
      var size = Math.floor(count / rowCount) + (k < count % rowCount ? 1 : 0)
      rows.push(order.slice(start, start + size).sort(function(a, b) {
        return centre(a, "x") - centre(b, "x") || a - b
      }))
      start += size
    }
    var widest = 0
    var tall = space * (rowCount - 1)
    var rowWidths = []
    var rowHeights = []
    for (var r = 0; r < rows.length; r++) {
      var rowWidth = space * (rows[r].length - 1)
      var rowHeight = 0
      for (var c = 0; c < rows[r].length; c++) {
        rowWidth += list[rows[r][c]].width
        rowHeight = Math.max(rowHeight, list[rows[r][c]].height)
      }
      rowWidths.push(rowWidth)
      rowHeights.push(rowHeight)
      widest = Math.max(widest, rowWidth)
      tall += rowHeight
    }
    var scale = Math.min(1, area.width / Math.max(1, widest), area.height / Math.max(1, tall))
    if (!best || scale > best.scale + 1e-9)
      best = { scale: scale, rows: rows, widths: rowWidths, heights: rowHeights, tall: tall }
  }
  var out = list.map(function() { return null })
  if (!best) return { rects: out, scale: 1 }
  var y = area.y + (area.height - best.tall * best.scale) / 2
  for (var row = 0; row < best.rows.length; row++) {
    var x = area.x + (area.width - best.widths[row] * best.scale) / 2
    for (var col = 0; col < best.rows[row].length; col++) {
      var index = best.rows[row][col]
      var source = list[index]
      out[index] = {
        x: x,
        y: y + (best.heights[row] - source.height) * best.scale / 2,
        width: source.width * best.scale,
        height: source.height * best.scale
      }
      x += (source.width + space) * best.scale
    }
    y += (best.heights[row] + space) * best.scale
  }
  return { rects: out, scale: best.scale }
}

// The overview's floating spaces: where windows overlap, they fan out so each
// can be seen whole, shrunk only as much as the stage needs. Windows that do
// not overlap are left exactly as they are. Two ways are tried: pushing the
// overlapping ones apart from where they are ("spread"), which keeps the
// layout recognizable, and centred rows ("rows"), which suits a pile; the
// spread wins unless it leaves the windows much smaller (`preferSpread`, a
// share of the rows' scale). `orderRects` (where the cards stand now) orders
// the rows, as in rowRects. Gives the rects in the order given, a null for a
// null, and how they were laid out.
function fanOutRects(rects, area, options) {
  var opts = options || {}
  var list = valuesOf(rects)
  var unchanged = { rects: list.map(copyRect), fanned: false, mode: "none", scale: 1 }
  var stage = area && area.width > 0 && area.height > 0 ? area : null
  if (opts.enabled === false || !stage) return unchanged
  if (!rectsOverlap(list, opts.tolerance)) return unchanged
  var gap = Math.max(0, numberOr(opts.gap, 0))
  var spread = spreadRects(list, gap, opts.rounds)
  var natural = spread.settled ? fitRects(spread.rects, stage) : null
  var rows = rowRects(list, stage, gap, opts.orderRects)
  var share = numberOr(opts.preferSpread, 0.85)
  if (natural && natural.scale >= rows.scale * share)
    return { rects: natural.rects, fanned: true, mode: "spread", scale: natural.scale }
  return { rects: rows.rects, fanned: true, mode: "rows", scale: rows.scale }
}
