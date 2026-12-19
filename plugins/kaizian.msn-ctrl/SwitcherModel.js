.pragma library

var MAX_CLIENTS = 256
var SAFE_ICON_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/
var STABLE_ID_PATTERN = /^[0-9A-Fa-f]+$/

function valuesOf(value) {
  if (Array.isArray(value)) return value
  if (value && typeof value !== "string" && typeof value.length === "number") return value
  if (value && value.values !== undefined) return valuesOf(value.values)
  return []
}

function metadata(client) {
  return client && client.lastIpcObject ? client.lastIpcObject : (client || ({}))
}

function address(client) {
  var data = metadata(client)
  return String((client && client.address) || data.address || "")
}

function stableId(client) {
  var data = metadata(client)
  return String((client && client.stableId) || data.stableId || "")
}

function monitorId(client) {
  if (client && client.monitor && typeof client.monitor === "object")
    return Number(client.monitor.id)
  return Number(metadata(client).monitor)
}

function workspaceId(client) {
  if (client && client.workspace && typeof client.workspace === "object")
    return Number(client.workspace.id)
  var workspace = metadata(client).workspace
  return Number(workspace && typeof workspace === "object" ? workspace.id : workspace)
}

function historyRank(client) {
  var rank = Number(metadata(client).focusHistoryID)
  return isFinite(rank) && rank >= 0 ? rank : 2147483647
}

// Where Kaizian keeps a minimized window (kaizian-window): Hyprland has no
// minimize, so the window waits on this special workspace.
var MINIMIZED_WORKSPACE = "special:minimized"

function workspaceName(client) {
  if (client && client.workspace && typeof client.workspace === "object"
      && client.workspace.name !== undefined)
    return String(client.workspace.name || "")
  var workspace = metadata(client).workspace
  return String(workspace && typeof workspace === "object" ? (workspace.name || "") : "")
}

function isMinimized(client) {
  return workspaceName(client) === MINIMIZED_WORKSPACE
}

// "0x…" as hyprctl prints it; Quickshell's own address has no prefix.
function hexAddress(client) {
  var raw = address(client).replace(/^0x/i, "").toLowerCase()
  return /^[0-9a-f]{1,16}$/.test(raw) ? "0x" + raw : ""
}

function isScratchpad(client) {
  return workspaceName(client).indexOf("special:") === 0 && !isMinimized(client)
}

// The scope Alt-Tab cycles. By default every window the user has: all
// workspaces on all monitors, special workspaces and the minimized ones.
// With onlyWorkspace, the windows of `workspace` plus the minimized ones.
// With scratchpads off, windows on special workspaces (the minimized ones
// apart) are left out, unless that special workspace is `workspace` itself.
function switcherScope(raw) {
  var options = raw || {}
  var workspace = Number(options.workspace)
  return {
    onlyWorkspace: options.onlyWorkspace === true,
    scratchpads: options.scratchpads !== false,
    workspace: isFinite(workspace) ? workspace : null
  }
}

function isSwitchable(client, scope) {
  var data = metadata(client)
  if (!client || !address(client)) return false
  if (data.mapped === false || data.hidden === true || data.acceptsInput === false) return false
  var wanted = switcherScope(scope)
  if (isMinimized(client)) return true
  var here = wanted.workspace !== null && workspaceId(client) === wanted.workspace
  if (wanted.onlyWorkspace) return here
  return wanted.scratchpads || here || !isScratchpad(client)
}

// Most recently used first, so the current window leads and one Tab reaches
// the one used before it.
function switchableClients(clients, scope, limit) {
  var source = valuesOf(clients)
  var maximum = Math.max(1, Math.min(MAX_CLIENTS, Number(limit) || MAX_CLIENTS))
  var result = []

  for (var i = 0; i < source.length; i++) {
    if (isSwitchable(source[i], scope)) result.push(source[i])
  }

  result.sort(function(left, right) {
    var byHistory = historyRank(left) - historyRank(right)
    if (byHistory !== 0) return byHistory
    var leftStable = stableId(left) || address(left)
    var rightStable = stableId(right) || address(right)
    return leftStable < rightStable ? -1 : (leftStable > rightStable ? 1 : 0)
  })
  return result.slice(0, maximum)
}

function findSwitchableByStableId(clients, id, scope) {
  var wanted = String(id || "")
  if (!STABLE_ID_PATTERN.test(wanted)) return null
  var source = valuesOf(clients)
  for (var i = 0; i < source.length; i++) {
    if (stableId(source[i]) === wanted && isSwitchable(source[i], scope)) return source[i]
  }
  return null
}

// The switcher's own settings sit on the plugin's bar layout entry in
// shell.json, where the shell keeps a widget's settings (manifest schema):
// altTabOnlyThisWorkspace (off unless true) and altTabScratchpads (on unless
// false). Off the bar there is no entry, and both read as their defaults.
function switcherSettings(barConfig, pluginId) {
  var settings = { onlyWorkspace: false, scratchpads: true }
  var layout = barConfig && barConfig.layout
  if (!layout || typeof layout !== "object") return settings
  for (var section in layout) {
    var entries = layout[section]
    if (!Array.isArray(entries)) continue
    for (var i = 0; i < entries.length; i++) {
      var entry = entries[i]
      if (entry && typeof entry === "object" && entry.id === pluginId) {
        settings.onlyWorkspace = entry.altTabOnlyThisWorkspace === true
        settings.scratchpads = entry.altTabScratchpads !== false
        return settings
      }
    }
  }
  return settings
}

// ---------------------------------------------------------------- the look

// Hyprland's own decoration values, from one `hyprctl -j --batch` of
// getoption calls (JSON objects separated by blank lines).
var DEFAULT_LOOK = { activeOpacity: 1, inactiveOpacity: 1, blur: false }

function unitValue(raw, fallback) {
  var value = Number(raw)
  if (!isFinite(value)) return fallback
  return Math.max(0, Math.min(1, value))
}

function parseHyprLook(text, previous) {
  var base = previous || DEFAULT_LOOK
  var look = {
    activeOpacity: base.activeOpacity,
    inactiveOpacity: base.inactiveOpacity,
    blur: base.blur
  }
  var chunks = String(text || "").trim().split(/\n\s*\n/)
  for (var i = 0; i < chunks.length; i++) {
    var json = null
    try { json = JSON.parse(chunks[i]) } catch (_error) { continue }
    if (!json || typeof json !== "object") continue
    var value = json.float !== undefined ? json.float
      : json.int !== undefined ? json.int : json.bool
    if (json.option === "decoration:active_opacity")
      look.activeOpacity = unitValue(value, look.activeOpacity)
    else if (json.option === "decoration:inactive_opacity")
      look.inactiveOpacity = unitValue(value, look.inactiveOpacity)
    else if (json.option === "decoration:blur:enabled")
      look.blur = value === true || value === 1
  }
  return look
}

// With blur behind it the panel can be see-through, as the dock is (0.72);
// without, what shows through is unreadable, so it is nearly opaque (0.96).
// Hyprland's active window opacity scales both, as it does a window.
var PANEL_ALPHA_BLURRED = 0.72
var PANEL_ALPHA_PLAIN = 0.96

function panelAlpha(look) {
  var values = look || DEFAULT_LOOK
  var base = values.blur ? PANEL_ALPHA_BLURRED : PANEL_ALPHA_PLAIN
  return Math.max(0.3, Math.min(1, base * Math.max(0.5, unitValue(values.activeOpacity, 1))))
}

// A card is drawn as its window is: the selected one at the active window
// opacity, the others at the inactive one.
function cardOpacity(look, selected) {
  var values = look || DEFAULT_LOOK
  return Math.max(0.4, unitValue(selected ? values.activeOpacity : values.inactiveOpacity, 1))
}

// ---------------------------------------------------------------- the grid

function aspectOf(size, minimum, maximum) {
  var width = Number(size && size.width)
  var height = Number(size && size.height)
  var aspect = width > 0 && height > 0 ? width / height : 16 / 9
  return Math.max(minimum, Math.min(maximum, aspect))
}

function rowsAt(sizes, previewHeight, options) {
  var rows = []
  var row = null
  for (var i = 0; i < sizes.length; i++) {
    var width = Math.round(previewHeight
      * aspectOf(sizes[i], options.minAspect, options.maxAspect)) + options.cardPadding * 2
    if (!row || (row.cells.length > 0 && row.width + options.spacing + width > options.maxWidth)) {
      row = { cells: [], width: 0 }
      rows.push(row)
    }
    var x = row.cells.length > 0 ? row.width + options.spacing : 0
    row.cells.push({ index: i, x: x, width: width })
    row.width = x + width
  }
  return rows
}

// Rows of cards that wrap, every preview at one height and as wide as its
// window is, each row centered. The preview height shrinks from `previewHeight`
// toward `minPreviewHeight` until the rows fit `maxHeight`; past that the grid
// is taller than its viewport and scrolls.
function gridLayout(sizes, raw) {
  var source = valuesOf(sizes)
  var given = raw || {}
  var options = {
    maxWidth: Math.max(1, Number(given.maxWidth) || 1),
    maxHeight: Math.max(1, Number(given.maxHeight) || 1),
    previewHeight: Math.max(1, Number(given.previewHeight) || 160),
    minPreviewHeight: Math.max(1, Number(given.minPreviewHeight) || 80),
    labelHeight: Math.max(0, Number(given.labelHeight) || 0),
    cardPadding: Math.max(0, Number(given.cardPadding) || 0),
    spacing: Math.max(0, Number(given.spacing) || 0),
    minAspect: Number(given.minAspect) || 0.6,
    maxAspect: Number(given.maxAspect) || 2.2
  }
  options.minPreviewHeight = Math.min(options.minPreviewHeight, options.previewHeight)

  var previewHeight = options.previewHeight
  var rows = []
  var cardHeight = 0
  var height = 0
  for (;;) {
    rows = rowsAt(source, previewHeight, options)
    cardHeight = previewHeight + options.labelHeight + options.cardPadding * 2
    height = rows.length * cardHeight + Math.max(0, rows.length - 1) * options.spacing
    if (height <= options.maxHeight || previewHeight <= options.minPreviewHeight) break
    previewHeight = Math.max(options.minPreviewHeight, Math.floor(previewHeight * 0.9))
  }

  var width = 0
  for (var r = 0; r < rows.length; r++) width = Math.max(width, rows[r].width)
  var cells = []
  for (var j = 0; j < rows.length; j++) {
    var offset = Math.round((width - rows[j].width) / 2)
    for (var k = 0; k < rows[j].cells.length; k++) {
      var cell = rows[j].cells[k]
      cells.push({
        index: cell.index,
        row: j,
        x: offset + cell.x,
        y: j * (cardHeight + options.spacing),
        width: cell.width,
        height: cardHeight
      })
    }
  }
  return {
    cells: cells,
    rows: rows.length,
    width: width,
    height: height,
    previewHeight: previewHeight,
    cardHeight: cardHeight,
    scrolls: height > options.maxHeight
  }
}

// Up and Down: the card in the next row whose middle is nearest this one's,
// wrapping from the last row to the first.
function rowNeighbor(layout, index, direction) {
  var cells = layout && layout.cells ? layout.cells : []
  var current = Number(index)
  if (!(current >= 0 && current < cells.length) || layout.rows < 2) return current >= 0 ? current : -1
  var step = Number(direction) < 0 ? -1 : 1
  var row = ((cells[current].row + step) % layout.rows + layout.rows) % layout.rows
  var middle = cells[current].x + cells[current].width / 2
  var best = current
  var bestDistance = Infinity
  for (var i = 0; i < cells.length; i++) {
    if (cells[i].row !== row) continue
    var distance = Math.abs(cells[i].x + cells[i].width / 2 - middle)
    if (distance < bestDistance) {
      best = i
      bestDistance = distance
    }
  }
  return best
}

function safeIconName(value) {
  var name = String(value || "").trim()
  if (name.indexOf(".") < 0) name = name.toLowerCase()
  return SAFE_ICON_PATTERN.test(name) ? name : "application-x-executable"
}

function unwrapEntry(row) {
  return row && row.entry ? row.entry : row
}

function normalizeDesktopKey(value) {
  return String(value || "").replace(/\.desktop$/i, "").toLowerCase()
}

function entryScore(entry, key) {
  var entryId = normalizeDesktopKey(entry && entry.id)
  var entryName = String((entry && (entry.name || entry.id)) || "").toLowerCase()
  if (!key) return 100
  if (entryId === key) return 0
  if (entryId.slice(-(key.length + 1)) === "." + key
      || key.slice(-(entryId.length + 1)) === "." + entryId) return 1
  if (normalizeDesktopKey(entry && entry.startupClass) === key) return 1
  if (entryName === key) return 2
  var command = String((entry && entry.command && entry.command[0]) || "")
  var executable = command.split("/").pop().toLowerCase()
  if (executable && executable === key) return 3
  return 100
}

function bestDesktopEntry(rows, keys) {
  var source = valuesOf(rows)
  var best = null
  var bestScore = 100
  for (var i = 0; i < source.length; i++) {
    var entry = unwrapEntry(source[i])
    for (var j = 0; j < keys.length; j++) {
      var score = entryScore(entry, normalizeDesktopKey(keys[j]))
      if (score < bestScore) {
        best = entry
        bestScore = score
      }
    }
  }
  return best
}

function desktopEntry(rows, initialClass, windowClass, title) {
  var classMatch = bestDesktopEntry(rows, [initialClass, windowClass])
  return classMatch || bestDesktopEntry(rows, [title])
}

function initialIndex(direction, count) {
  var size = Math.max(0, Number(count) || 0)
  if (size <= 1) return size - 1
  return Number(direction) < 0 ? size - 1 : 1
}

function nextIndex(index, delta, count) {
  var size = Math.max(0, Number(count) || 0)
  if (size === 0) return -1
  var current = Number(index)
  if (!isFinite(current) || current < 0) current = 0
  var step = Number(delta)
  if (!isFinite(step)) step = 0
  return ((current + step) % size + size) % size
}

function classLabel(value) {
  var raw = String(value || "").trim()
  if (!raw) return "Application"
  var segments = raw.split(".")
  var leaf = segments[segments.length - 1] || raw
  var words = leaf.replace(/[-_]+/g, " ").split(/\s+/)
  for (var i = 0; i < words.length; i++) {
    if (words[i]) words[i] = words[i].charAt(0).toUpperCase() + words[i].slice(1)
  }
  return words.join(" ")
}

function shortenedTitle(value, limit) {
  var text = String(value || "").replace(/\s+/g, " ").trim()
  var maximum = Math.max(1, Number(limit) || 80)
  var characters = Array.from(text)
  return characters.length <= maximum ? text
    : characters.slice(0, Math.max(0, maximum - 1)).join("") + "…"
}
