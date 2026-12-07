.pragma library

var DEFAULT_PINNED = [
  "org.gnome.Nautilus",
  "omarchy-browser",
  "omarchy-terminal",
  "omarchy-agent",
  "omacalc",
  "omawrite"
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
      pinned: normalizePinnedList(dock.pinned)
    },
    taskbar: {
      showLabels: taskbar.showLabels === true,
      iconSize: clampInt(taskbar.iconSize, 16, 32, 22)
    }
  }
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
  if (needle.indexOf("org.omarchy.") === 0) {
    var cmd = needle.slice("org.omarchy.".length)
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
