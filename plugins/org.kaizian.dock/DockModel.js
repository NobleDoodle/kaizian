.pragma library

var DEFAULT_PINNED = [
  "org.gnome.Nautilus",
  "kaizian-browser",
  "kaizian-terminal",
  "kaizian-agent",
  "kaizian-calc",
  "kaizian-write"
]

var VALID_POSITIONS = ["bottom", "left", "right", "top"]
var VALID_MODES = ["floating", "panel"]
var VALID_VISIBILITIES = ["always", "intellihide", "autohide"]

function clampInt(value, minVal, maxVal, fallback) {
  var n = Math.floor(Number(value))
  if (!isFinite(n)) return fallback
  return Math.max(minVal, Math.min(maxVal, n))
}

function normalizeAppKey(id) {
  var raw = String(id || "").trim()
  if (raw.slice(-8) === ".desktop") raw = raw.slice(0, -8)
  return raw.toLowerCase()
}

function normalizePinnedList(values) {
  var source = Array.isArray(values) ? values : DEFAULT_PINNED
  var seen = {}
  var out = []
  for (var i = 0; i < source.length; i++) {
    var raw = String(source[i] || "").trim()
    if (raw.slice(-8) === ".desktop") raw = raw.slice(0, -8)
    if (!raw) continue
    var k = raw.toLowerCase()
    if (seen[k]) continue
    seen[k] = true
    out.push(raw)
  }
  return out
}

// The launchers `kaizian-ai off` hides (see base/bin/kaizian-ai, ai_launchers): with No AI
// chosen their pins stay stored, so choosing an agent again brings them back, but the dock
// does not show them.
var AI_LAUNCHERS = ["kaizian-agent", "chatgpt", "deepseek", "grok", "qwen", "claude chat"]

function isAiLauncher(id) {
  var k = normalizeAppKey(id)
  return AI_LAUNCHERS.indexOf(k) !== -1 || k.indexOf("kaizian-agent-") === 0
}

function visiblePins(pinnedIds, aiOff) {
  var pins = normalizePinnedList(pinnedIds)
  if (aiOff !== true) return pins
  return pins.filter(function(id) { return !isAiLauncher(id) })
}

function normalizeLayout(raw) {
  var src = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {}
  var dock = src.dock && typeof src.dock === "object" && !Array.isArray(src.dock) ? src.dock : {}
  var taskbar = src.taskbar && typeof src.taskbar === "object" && !Array.isArray(src.taskbar) ? src.taskbar : {}

  var preset = String(src.preset || "kaizian").trim().toLowerCase() || "kaizian"
  var position = String(dock.position || "bottom").trim().toLowerCase()
  var mode = String(dock.mode || "floating").trim().toLowerCase()
  var visibility = String(dock.visibility || "intellihide").trim().toLowerCase()

  return {
    preset: preset,
    dock: {
      enabled: dock.enabled === true,
      position: VALID_POSITIONS.indexOf(position) >= 0 ? position : "bottom",
      mode: VALID_MODES.indexOf(mode) >= 0 ? mode : "floating",
      visibility: VALID_VISIBILITIES.indexOf(visibility) >= 0 ? visibility : "intellihide",
      iconSize: clampInt(dock.iconSize, 28, 64, 44),
      showLauncher: dock.showLauncher !== false,
      launcherAtEnd: dock.launcherAtEnd === true,
      onFloating: dock.onFloating === true,
      pinned: normalizePinnedList(dock.pinned)
    },
    taskbar: {
      showLabels: taskbar.showLabels === true,
      iconSize: clampInt(taskbar.iconSize, 16, 32, 22)
    }
  }
}

// Whether the bar holds the taskbar widget (shell.json's "bar").
function barHasTaskbar(bar) {
  var layout = bar && typeof bar === "object" && bar.layout && typeof bar.layout === "object" ? bar.layout : {}
  for (var section in layout) {
    var list = layout[section]
    if (!Array.isArray(list)) continue
    for (var i = 0; i < list.length; i++)
      if (list[i] && list[i].id === "org.kaizian.dock") return true
  }
  return false
}

// Somewhere to bring a minimized window back from. kaizian-window can-minimize is the same rule.
function minimizeSupported(dock, hasTaskbar) {
  return dock.enabled === true || dock.onFloating === true || hasTaskbar === true
}

// Workspace modes from grep's "path/<id|default>.lua:mode = "floating"" lines, the files
// kaizian-hyprland-workspace-layout-toggle and -default write.
function parseWorkspaceModes(text) {
  var modes = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = lines[i].match(/([0-9]+|default)\.lua:(?:mode|default) = "([a-z]+)"$/)
    if (m) modes[m[1]] = m[2]
  }
  return modes
}

function workspaceFloats(modes, id) {
  return (modes[String(id)] || modes["default"] || "") === "floating"
}

// Whether the dock shows on a workspace: always when it is on. In a layout with neither dock nor
// taskbar, on floating workspaces if asked for, and while anything is minimized, so that a
// minimized window can always be brought back.
function dockShown(dock, hasTaskbar, floats, minimizedCount) {
  if (dock.enabled === true) return true
  if (hasTaskbar) return false
  return (dock.onFloating === true && floats) || minimizedCount > 0
}

// Resolves a Hyprland appId / class against desktop entries. Entries should be
// objects with { id, name, icon, startupClass, execString, noDisplay }.
function resolveEntryForAppId(appId, entries) {
  var needle = normalizeAppKey(appId)
  if (!needle || !entries || entries.length === 0) return null

  var i, entry
  for (i = 0; i < entries.length; i++) {
    entry = entries[i]
    if (!entry) continue
    if (normalizeAppKey(entry.id) === needle) return entry
  }
  for (i = 0; i < entries.length; i++) {
    entry = entries[i]
    if (!entry || !entry.startupClass) continue
    if (String(entry.startupClass).toLowerCase() === needle) return entry
  }
  var flag = "--app-id=" + String(appId || "").trim()
  for (i = 0; i < entries.length; i++) {
    entry = entries[i]
    if (!entry || !entry.execString) continue
    if (String(entry.execString).indexOf(flag) >= 0) return entry
  }
  if (needle.indexOf("org.kaizian.") === 0) {
    var cmd = needle.slice("org.kaizian.".length)
    for (i = 0; i < entries.length; i++) {
      entry = entries[i]
      if (!entry) continue
      if (normalizeAppKey(entry.id) === cmd) return entry
    }
  }
  return null
}

// Builds ordered dock / taskbar items: installed pinned entries first, followed by
// a separator before any unpinned running applications.
// `entries` elements: { id, name, icon, startupClass, execString, noDisplay }
// `toplevels` elements: { address, appId, title, workspaceId }
function buildItems(pinnedIds, entries, toplevels, focusedAddress) {
  var pins = normalizePinnedList(pinnedIds)
  var entryList = entries || []
  var winList = toplevels || []
  var focused = String(focusedAddress || "").toLowerCase()

  var entryByKey = {}
  for (var e = 0; e < entryList.length; e++) {
    var ent = entryList[e]
    if (!ent || !ent.id) continue
    entryByKey[normalizeAppKey(ent.id)] = ent
  }

  var pinnedSet = {}
  var ordered = []
  var byItemKey = {}

  for (var p = 0; p < pins.length; p++) {
    var rawId = pins[p]
    var key = normalizeAppKey(rawId)
    var found = entryByKey[key] || resolveEntryForAppId(rawId, entryList)
    if (!found) continue
    var resolvedKey = normalizeAppKey(found.id)
    if (pinnedSet[resolvedKey]) continue
    pinnedSet[resolvedKey] = true
    var item = {
      id: found.id,
      key: resolvedKey,
      name: String(found.name || found.id),
      icon: String(found.icon || ""),
      pinned: true,
      running: false,
      active: false,
      windowCount: 0,
      addresses: [],
      separatorBefore: false
    }
    ordered.push(item)
    byItemKey[resolvedKey] = item
  }

  var unpinned = []
  for (var w = 0; w < winList.length; w++) {
    var win = winList[w]
    if (!win || !win.address) continue
    var appId = String(win.appId || "").trim()
    if (!appId) continue
    var matched = resolveEntryForAppId(appId, entryList)
    if (matched && matched.noDisplay === true && !pinnedSet[normalizeAppKey(matched.id)]) continue
    var itemKey = matched ? normalizeAppKey(matched.id) : normalizeAppKey(appId)
    var target = byItemKey[itemKey]
    if (!target) {
      target = {
        id: matched ? matched.id : appId,
        key: itemKey,
        name: String((matched && matched.name) || win.title || appId),
        icon: String((matched && matched.icon) || appId),
        pinned: false,
        running: false,
        active: false,
        windowCount: 0,
        addresses: [],
        separatorBefore: false
      }
      byItemKey[itemKey] = target
      unpinned.push(target)
    }
    target.running = true
    target.windowCount += 1
    target.addresses.push(String(win.address))
    if (focused && String(win.address).toLowerCase() === focused)
      target.active = true
  }

  if (ordered.length > 0 && unpinned.length > 0)
    unpinned[0].separatorBefore = true

  return ordered.concat(unpinned)
}

function finiteNumber(v) {
  var n = Number(v)
  return isFinite(n)
}

// True if any visible window on the active workspace overlaps dockRect (padded
// by `cushion` px). Windows missing geometry fall back to obstructing so
// non-Hyprland or pre-map states stay conservative.
function dockObstructedByWindows(dockRect, windows, cushion) {
  if (!dockRect || !windows || windows.length === 0) return false
  var pad = finiteNumber(cushion) ? Math.max(0, Number(cushion)) : 4
  var dx1 = Number(dockRect.x) - pad
  var dy1 = Number(dockRect.y) - pad
  var dx2 = Number(dockRect.x) + Number(dockRect.width) + pad
  var dy2 = Number(dockRect.y) + Number(dockRect.height) + pad

  for (var i = 0; i < windows.length; i++) {
    var win = windows[i]
    if (!win) continue
    if (win.mapped === false || win.hidden === true) continue
    var at = win.at
    var size = win.size
    if (!at || at.length < 2 || !size || size.length < 2) return true
    var wx1 = Number(at[0])
    var wy1 = Number(at[1])
    var ww = Number(size[0])
    var wh = Number(size[1])
    if (!isFinite(wx1) || !isFinite(wy1) || !isFinite(ww) || !isFinite(wh) || ww <= 0 || wh <= 0)
      return true
    if (wx1 < dx2 && (wx1 + ww) > dx1 && wy1 < dy2 && (wy1 + wh) > dy1)
      return true
  }
  return false
}

// True while pointer cursor stays in the general edge vicinity around the dock
// on this monitor (e.g. lower ~156px band for a bottom dock) so small vertical
// overshoots or moving toward neighboring dock icons keeps the dock revealed.
function pointerInVicinity(position, cursor, monitorRect, dockSpan, vicinityDepth, lateralPad) {
  if (!cursor || !monitorRect) return false
  var cx = Number(cursor.x)
  var cy = Number(cursor.y)
  var mx = Number(monitorRect.x)
  var my = Number(monitorRect.y)
  var mw = Number(monitorRect.width)
  var mh = Number(monitorRect.height)
  if (!isFinite(cx) || !isFinite(cy) || !isFinite(mx) || !isFinite(my) || !isFinite(mw) || !isFinite(mh) || mw <= 0 || mh <= 0)
    return false
  if (cx < mx - 2 || cx > mx + mw + 2 || cy < my - 2 || cy > my + mh + 2)
    return false

  var pos = String(position || "bottom").trim().toLowerCase()
  var depth = Math.max(80, finiteNumber(vicinityDepth) ? Number(vicinityDepth) : 156)
  var pad = Math.max(0, finiteNumber(lateralPad) ? Number(lateralPad) : 160)
  var hasSpan = dockSpan && finiteNumber(dockSpan.start) && finiteNumber(dockSpan.length) && Number(dockSpan.length) > 0

  if (pos === "left" || pos === "right") {
    var withinDepth = pos === "left" ? cx <= mx + depth : cx >= (mx + mw) - depth
    if (!withinDepth) return false
    var centerStart = my + mh * 0.2
    var centerEnd = my + mh * 0.8
    var yStart = hasSpan ? Math.min(centerStart, Number(dockSpan.start) - pad) : centerStart
    var yEnd = hasSpan ? Math.max(centerEnd, Number(dockSpan.start) + Number(dockSpan.length) + pad) : centerEnd
    return cy >= yStart && cy <= yEnd
  }

  var withinV = pos === "top" ? cy <= my + depth : cy >= (my + mh) - depth
  if (!withinV) return false
  var hStart = mx + mw * 0.2
  var hEnd = mx + mw * 0.8
  var xStart = hasSpan ? Math.min(hStart, Number(dockSpan.start) - pad) : hStart
  var xEnd = hasSpan ? Math.max(hEnd, Number(dockSpan.start) + Number(dockSpan.length) + pad) : hEnd
  return cx >= xStart && cx <= xEnd
}
