// Pure logic for the Pocket bar widget, testable without a running shell; BarWidget.qml
// keeps what needs live objects. Loaded as `import "Model.js" as Model`, and by
// tests/model.test.mjs through require().

// Widget ids as the shell writes them: kaizian.audio, jerome.focus, omaplug,
// kaizian-overview. Anchored on both ends, because a half-matching id would
// resolve to nothing and look like a typo the user cannot see.
var ID_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/

function isWidgetId(value) {
  return typeof value === "string" && ID_PATTERN.test(value)
}

// The `members` setting is written by hand in shell.json or through Kaizian's
// settings form, which can only produce a string, so both shapes work:
// ["kaizian.audio", "omaplug"] and "kaizian.audio, omaplug".
//
// Not Array.isArray(): the bar injects shell.json's arrays as a QVariantList
// sequence, which indexes and reports `length` like an array but fails
// Array.isArray(). The string case is tested first because a string carries
// `length` too.
function toList(value) {
  if (value === null || value === undefined) return []
  if (typeof value === "string") return value.split(/[,\s]+/)
  if (typeof value.length !== "number") return []

  var out = []
  for (var i = 0; i < value.length; i++) {
    var entry = value[i]
    if (typeof entry === "string") out.push(entry)
    else if (entry && typeof entry.id === "string") out.push(entry.id)
  }
  return out
}

// Order is the user's; duplicates and the pocket's own id are dropped (naming
// itself would hide the slot it hovers in).
//
// Duplicates are checked against the output list, not a lookup object: on a
// bare object `"toString" in {}` is true, and so are `constructor`, `valueOf`
// and other names ID_PATTERN accepts, which would be refused as duplicates.
function parseMembers(value, selfId) {
  var raw = toList(value)
  var self = typeof selfId === "string" ? selfId : ""
  var out = []
  for (var i = 0; i < raw.length; i++) {
    var id = String(raw[i]).trim()
    if (id === "" || id === self) continue
    if (!isWidgetId(id)) continue
    if (out.indexOf(id) !== -1) continue
    out.push(id)
  }
  return out
}

// The entries toList() could not read at all -- neither a string nor an object
// carrying a string `id` -- by their 1-based position, the way a person counts
// a JSON array: such an entry has no id to quote back. toList() drops them
// before rejectedMembers() sees anything, so without this a `members` list made
// only of them read as an empty pocket. A value that is not a list at all
// counts as one entry.
function unreadableEntries(value) {
  if (value === null || value === undefined) return []
  if (typeof value === "string") return []
  if (typeof value.length !== "number") return [1]

  var out = []
  for (var i = 0; i < value.length; i++) {
    var entry = value[i]
    if (typeof entry === "string") continue
    if (entry && typeof entry.id === "string") continue
    out.push(i + 1)
  }
  return out
}

// Ids the user wrote that this function refused, so the tooltip can name them
// instead of leaving the user with a pocket that quietly holds less than asked.
function rejectedMembers(value, selfId) {
  var raw = toList(value)
  var self = typeof selfId === "string" ? selfId : ""
  var out = []
  for (var i = 0; i < raw.length; i++) {
    var id = String(raw[i]).trim()
    if (id === "" || id === self) continue
    if (isWidgetId(id)) continue
    out.push(id)
  }
  return out
}

// --------------------------------------------------------------- surface

// Whether a bar slot belongs to the surface this pocket lives on.
//
// `Bar.qml` is one object with a window per screen, and every surface's slots
// land in one shared array, so this keeps one screen's pocket off another
// screen's widgets. The host owns the comparison; this decides what happens
// without its answer. An instance that does not know its own window (a dying
// one, or a surface a monitor move unmapped) matches nothing, as the host's
// sameWindow() does. A host that cannot tell its surfaces apart at all gets the
// single-surface answer, asked second so that a caller which forgot to pass
// what it knows gets the refusal.
function ownsSlot(state) {
  var s = state || {}
  if (s.surfaceKnown !== true) return false
  if (s.hostComparesWindows !== true) return true
  return s.sameWindow === true
}

// ------------------------------------------------------------ membership

// The bar hands entries over as plain objects after a JSON round-trip, but a
// hand-written shell.json may still carry a bare id string. Both shapes have
// to answer "which widget is this".
function entryIdOf(entry) {
  if (typeof entry === "string") return entry.trim()
  if (entry && typeof entry === "object" && typeof entry.id === "string") return entry.id.trim()
  return ""
}

function isPlainObject(value) {
  return !!value && typeof value === "object" && !Array.isArray(value)
}

// Members are kept in the order their widgets sit on the bar, so shell.json
// reads the way the bar looks; the bar decides where a dropped widget lands,
// and the list follows it. The cascade reads the layout itself (cascadeRanks()),
// because a running pocket's list can lag the bar.
//
// Ids the layout does not know (a typo not yet fixed) keep their relative order
// and collect at the end rather than being dropped.
function orderMembers(list, layoutIds) {
  // The layout's own ids, normalized once. A rank is a position in this list,
  // and indexOf() answers with the first one, the rule a repeated layout id
  // needs. Not a lookup object, for the reason parseMembers() gives: an id
  // called `toString` would rank as a function, and the comparator would
  // return NaN, which Qt's V4 sorts without a fixpoint.
  var ids = layoutIds || []
  var known = []
  for (var i = 0; i < ids.length; i++) known.push(String(ids[i]).trim())

  // One rank past the last known position, so every unknown id shares a rank
  // and falls through to its original index.
  var unknown = known.length
  var decorated = []
  var source = list || []
  for (var j = 0; j < source.length; j++) {
    var id = String(source[j]).trim()
    // An empty id is unknown rather than looked up: the layout can hold an
    // empty entry too, and matching those to each other would rank a member on
    // a slot that names nothing.
    var at = id === "" ? -1 : known.indexOf(id)
    decorated.push({ value: source[j], rank: at === -1 ? unknown : at, at: j })
  }

  // The `at` tiebreak is not redundant: Qt's V4 engine, unlike ES2019, does
  // not promise a stable sort.
  decorated.sort(function (a, b) {
    return a.rank === b.rank ? a.at - b.at : a.rank - b.rank
  })

  var out = []
  for (var k = 0; k < decorated.length; k++) out.push(decorated[k].value)
  return out
}

// Whether the member list already sits in the order the widgets do, asked as
// "would orderMembers() change anything" so the check and the repair agree.
// Checked on sight: reordering inside the run moves widgets without this pocket
// writing anything.
function membersInLayoutOrder(rawList, layoutIds) {
  var source = rawList || []
  var ordered = orderMembers(source, layoutIds)
  for (var i = 0; i < source.length; i++) {
    if (String(ordered[i]).trim() !== String(source[i]).trim()) return false
  }
  return true
}

// Operates on the RAW list — what the user actually wrote — and never on the
// parsed one. Round-tripping through parseMembers would quietly delete the
// very ids the tooltip is at that moment asking the user to fix.
function withoutMember(rawList, id) {
  var drop = String(id || "").trim()
  var out = []
  var source = rawList || []
  for (var i = 0; i < source.length; i++) {
    if (drop !== "" && String(source[i]).trim() === drop) continue
    out.push(source[i])
  }
  return out
}

// The member list a finished drag leaves behind. The pocket writes before the
// bar does, so the dragged widget is still recorded at its old position: the
// members that did not move are ordered by the layout, and the newcomer goes to
// the end that faces the pocket, which is where a widget aimed at the pocket
// lands.
function nextMembers(rawList, layoutIds, id, intent, nearestAtEnd) {
  var ordered = orderMembers(withoutMember(rawList, id), layoutIds)
  if (intent !== "add") return ordered

  var want = String(id || "").trim()
  if (want === "") return ordered
  return nearestAtEnd ? ordered.concat([want]) : [want].concat(ordered)
}

// Write back the shape that was found. A user who wrote a comma string gets a
// comma string; one who wrote an array keeps an array. With nothing to
// preserve the string wins, because that is what manifest.json declares the
// setting to be.
function membersValue(list, previousRaw) {
  var items = []
  var source = list || []
  for (var i = 0; i < source.length; i++) {
    var id = String(source[i]).trim()
    if (id !== "") items.push(id)
  }

  if (previousRaw !== null && previousRaw !== undefined && typeof previousRaw !== "string"
      && typeof previousRaw.length === "number") {
    return items
  }
  return items.join(", ")
}

// Whether the gap the bar draws its insertion line in has one of this pocket's
// run members against it, on either side.
//
// Asked of ids out of the layout, not of the slot the bar picked: adjacent
// slots share a gap, so the slot answer flips on a sub-pixel tie, and each
// screen's instance resolves only its own slots. Ids are the same on every
// screen and describe both sides of the gap.
//
// Only members in the run count (onPocketSide()): a member on the wrong side of
// the mark would otherwise make the gaps on both its sides read as inside the
// group, and no drop could take it out.
//
// A layout this pocket cannot find itself in (a stale snapshot, a surface that
// has not resolved its slot) answers true: nothing is ejected on a layout whose
// sides cannot be told apart.
function gapTouchesMember(layoutIds, memberIds, targetId, after, pocketId, nearestAtEnd) {
  var ids = layoutIds || []
  var want = String(targetId || "").trim()
  if (want === "") return false

  var at = -1
  for (var i = 0; i < ids.length; i++) {
    if (String(ids[i]).trim() === want) { at = i; break }
  }
  if (at === -1) return false
  if (after) at += 1

  var self = String(pocketId || "").trim()
  var selfAt = -1
  if (self !== "") {
    for (var s = 0; s < ids.length; s++) {
      if (String(ids[s]).trim() === self) { selfAt = s; break }
    }
  }
  if (selfAt === -1) return true

  // Both edges are answered by position rather than by id: a hand-written
  // layout may carry an id twice. memberOfRunAt() guards its range because the
  // layout from QML is a sequence type, less forgiving than an array.
  return memberOfRunAt(ids, at - 1, selfAt, memberIds, nearestAtEnd)
    || memberOfRunAt(ids, at, selfAt, memberIds, nearestAtEnd)
}

// Which side of the mark the run lies on: the one rule gapTouchesMember() and
// firstMisplacedMember() both ask. With `nearestAtEnd` the members precede the
// pocket, so the run is at the lower indices; in the `left` section it is the
// other way round.
function onPocketSide(index, selfAt, nearestAtEnd) {
  return nearestAtEnd ? index < selfAt : index > selfAt
}

// Whether the layout entry at `index` is a member of the run: a member id, on
// the pocket's own side of the mark.
function memberOfRunAt(ids, index, selfAt, memberIds, nearestAtEnd) {
  if (index < 0 || index >= ids.length) return false
  if (!onPocketSide(index, selfAt, nearestAtEnd)) return false

  var id = String(ids[index]).trim()
  if (id === "") return false

  var members = memberIds || []
  for (var m = 0; m < members.length; m++) {
    if (String(members[m]).trim() === id) return true
  }
  return false
}

// What a finished drag means for membership, in terms of the bar's own drop
// marker (barDragTarget and barDragAfter, which Bar.qml draws the line from),
// so the answer and the line on screen never disagree: aiming at the pocket
// takes a widget in, from either side, and a member stays in while the line is
// drawn against the group.
//
// Only the `add` branch asks `targetIsSelf`, an object identity: on a bar built
// per monitor, the instance not being aimed at does nothing. The membership
// branch reads ids, the same on every screen.
function dropDecision(state) {
  var s = state || {}
  var source = String(s.sourceId || "").trim()
  if (source === "") return "none"

  // Naming itself would hide the slot it lives in. Naming the center anchor
  // would be refused later anyway — refusing it here keeps a permanent
  // complaint out of the user's config instead of writing one into it.
  if (source === String(s.selfId || "")) return "none"
  if (s.anchorId && source === String(s.anchorId)) return "none"

  var members = s.members || []
  var isMember = false
  for (var i = 0; i < members.length; i++) {
    if (String(members[i]).trim() === source) { isMember = true; break }
  }

  // Onto the pocket means in, from either side: a mark whose two halves meant
  // opposite things felt wrong on a real bar.
  if (!isMember) return s.targetIsSelf === true ? "add" : "none"

  // Leaving needs somewhere to land. A drag released off the bar produces no
  // target at all, the bar moves nothing, and neither does the pocket.
  if (s.hasTarget !== true) return "none"

  // Past the pocket, beyond the outer end of the run, or anywhere else on the
  // bar — in each of those the line is drawn in a gap with no member against
  // it, which is what leaving a group looks like. Everywhere inside the run,
  // including its outermost edge, it is a reorder.
  return s.gapTouchesMember === true ? "none" : "remove"
}

// --------------------------------------------------------- drop steering

// Which side of the pocket the bar should be told to place an arriving widget
// on, as { after: <bool> }, or null to leave the bar's drop marker alone.
//
// Only `after === false` is returned: Bar.qml resolves `after === true` through
// nextVisibleModuleName(), which walks past undrawn modules (a collapsed
// pocket's members), so the widget would land at the far end of the run.
// `after === false` names the target slot itself, the side the members occupy
// in every section but `left`.
//
// Only where `members` may be written: steering without recording would move a
// widget the user did not aim there. And only when the bar names this pocket's
// own slot (`aimedAtOwnSlot`): aimed at the mark's near edge, the target can
// still be the neighbor, and the widget would land beside it while the line
// shows at the mark.
function steerDropAfter(state) {
  var s = state || {}
  if (s.intent !== "add") return null
  if (s.aimedAtOwnSlot !== true) return null
  if (s.mayWrite !== true) return null
  if (s.nearestAtEnd !== true) return null
  return { after: false }
}

// Which gap the bar would draw its insertion line in, given the pointer and the
// drawn slots: the bar's own nearestDropTarget rule, copied so the pocket's
// answer and the line agree without loading the bar's file (a change there
// cannot stop Pocket loading; keep the two in step). Every drawn slot offers two
// edges, the line goes in the edge nearest the pointer, and ties keep the first
// candidate walked, so the caller walks slots in the host's order. `after` puts
// the line on the far edge of the slot it names.
function nearestDropTarget(candidates, point, vertical) {
  var rows = candidates || []
  var axis = vertical ? Number(point && point.y) : Number(point && point.x)
  if (!isFinite(axis)) return null

  var best = null
  var bestDistance = Infinity
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    if (!row || !row.slot) continue

    var start = Number(vertical ? row.y : row.x)
    var size = Number(vertical ? row.height : row.width)
    if (!isFinite(start) || !isFinite(size) || size <= 0) continue

    var beforeDistance = Math.abs(axis - start)
    var afterDistance = Math.abs(axis - (start + size))
    var after = afterDistance < beforeDistance
    var distance = after ? afterDistance : beforeDistance
    if (distance < bestDistance) {
      best = { slot: row.slot, after: after }
      bestDistance = distance
    }
  }
  return best
}

// The bar's drop marker as Bar.qml computes it: a plain {x, y, width, height}.
// Compared field by field because dropMarkerRect() returns a fresh object on
// every call, so reference equality is always false and the pocket would
// rewrite the marker on every pointer move forever.
function sameMarkerRect(a, b) {
  if (!a || !b) return false
  return a.x === b.x && a.y === b.y && a.width === b.width && a.height === b.height
}

// ------------------------------------------------------------- config write

// The entries of one layout section as the user's file actually holds them, or
// null. Deliberately NOT Bar.qml's rawLayoutSection(), which creates whatever
// is missing: the host may scaffold its own config, a plugin may not. If the
// section this pocket claims to live in is absent, the honest conclusion is
// that there is nothing here to edit — not that the file needs a new section.
function rawSection(config, region) {
  if (!isPlainObject(config)) return null
  if (!isPlainObject(config.bar)) return null
  if (!isPlainObject(config.bar.layout)) return null
  var entries = config.bar.layout[region]
  return Array.isArray(entries) ? entries : null
}

// Set one key on this plugin's own entry inside a raw shell.json. The config
// reaching a mutator is whatever the user's file holds, so entries may be bare
// id strings. Every other key on the entry is left exactly as it was, and
// nothing outside the entry is touched. Reports whether it was written at all.
//
// `id` and the keys that disarm an entry are refused before anything is looked
// at, for the reason mergedEntrySettings() refuses them on the other path.
function setEntrySetting(config, region, id, key, value) {
  var want = String(id || "").trim()
  if (want === "") return false

  var name = String(key || "")
  if (name === "" || name === "id" || isReservedEntryKey(name)) return false

  var entries = rawSection(config, region)
  if (entries === null) return false

  for (var i = 0; i < entries.length; i++) {
    if (entryIdOf(entries[i]) !== want) continue
    if (!isPlainObject(entries[i])) entries[i] = { id: want }
    entries[i][name] = nextValue(value, entries[i][name])
    return true
  }
  return false
}

// A value to write is either the value, or a function of the value the entry
// holds now. The function form exists for the per-screen lists: one screen's
// write must change its own key and nothing else in a list every screen shares,
// so it has to start from the freshest copy of that list the write path has —
// the config inside the mutator, `settings` on the inline path.
function nextValue(value, current) {
  return typeof value === "function" ? value(current) : value
}

function setMembersOnEntry(config, region, id, value) {
  return setEntrySetting(config, region, id, "members", value)
}

// Settings keys that disarm a bar entry. `exec` means a command module,
// `source` means a bare qml file, and `type` is taken literally; any of them on
// an entry makes the bar skip registry resolution, and the slot renders as an
// empty item with no warning anywhere. mergedEntrySettings() refuses to carry
// one into a write.
var RESERVED_ENTRY_KEYS = ["type", "exec", "source"]

function isReservedEntryKey(key) {
  return RESERVED_ENTRY_KEYS.indexOf(String(key || "")) !== -1
}

// The settings an inline write has to carry. The host's inline writer rebuilds
// the entry as `{id}` plus what it is handed, so a key left out here is deleted
// from shell.json.
//
// Built from `live`, the widget's injected `settings`: the host hands over the
// whole entry minus `id`, in the file's key order, and assigns it again on
// every inline change. The facade's `layoutConfig` snapshot misses that delta
// path, and its `barConfig` is one change late (omacom/omarchy#11505; this can
// use it once the facade updates after the binding).
//
// A key that disarms the entry is refused, from `live` and as the written key,
// so this plugin's write never puts one into the user's config. `id` is dropped
// because the host sets it from the entry it matched.
function mergedEntrySettings(live, key, value) {
  var out = {}

  if (isPlainObject(live)) {
    for (var k in live) {
      if (k === "id" || isReservedEntryKey(k)) continue
      out[k] = live[k]
    }
  }

  var name = String(key || "")
  if (name !== "" && name !== "id" && !isReservedEntryKey(name)) out[name] = nextValue(value, out[name])
  return out
}

// This pocket's entry settings as shell.json holds them, in the shape the host
// injects as `settings` (BarModel.js::entrySettings): the entry minus `id`, in
// the file's key order. Null when the text is not a version-1 config or does not
// hold exactly one entry for `selfId`: with two pockets there is no telling
// which entry is this one, and anything unreadable is no evidence at all.
// The host can hand a reloaded pocket settings older than the file
// (omacom/omarchy#7691); this is how the pocket reads its own.
function ownEntrySettings(text, selfId) {
  var want = String(selfId || "").trim()
  if (want === "") return null

  var config
  try {
    config = JSON.parse(String(text || ""))
  } catch (e) {
    return null
  }
  if (!isPlainObject(config) || config.version !== 1) return null

  var found = null
  var total = 0
  var regions = ["left", "center", "right"]
  for (var r = 0; r < regions.length; r++) {
    var entries = rawSection(config, regions[r])
    if (entries === null) continue
    for (var i = 0; i < entries.length; i++) {
      if (entryIdOf(entries[i]) !== want) continue
      total++
      found = entries[i]
    }
  }
  if (total !== 1) return null

  var out = {}
  if (isPlainObject(found)) {
    for (var k in found) if (k !== "id") out[k] = found[k]
  }
  return out
}

// The first member sitting on the wrong side of the pocket, or "" if the run
// is intact. Members belong on one side — the side the pocket fans them out
// towards — and a member that is not there fans out alone on the wrong side of
// the icon while the rest of the group is on the other. steerDropAfter() keeps
// a far-side arrival from landing there wherever it applies; this is what
// guarantees the result when it does not.
//
// Ids the region does not hold are skipped rather than reported: a member in
// another section is a different mistake, and the tooltip already names it.
function firstMisplacedMember(layoutIds, selfId, memberIds, nearestAtEnd) {
  var ids = layoutIds || []
  var self = String(selfId || "").trim()
  if (self === "") return ""

  var selfAt = -1
  for (var i = 0; i < ids.length; i++) {
    if (String(ids[i]).trim() === self) { selfAt = i; break }
  }
  if (selfAt === -1) return ""

  var members = memberIds || []
  for (var m = 0; m < members.length; m++) {
    var want = String(members[m]).trim()
    if (want === "" || want === self) continue
    for (var j = 0; j < ids.length; j++) {
      if (String(ids[j]).trim() !== want) continue
      // The same function gapTouchesMember() asks, so "on the wrong side of the
      // mark" and "not part of the run" cannot disagree.
      if (!onPocketSide(j, selfAt, nearestAtEnd)) return want
      break
    }
  }
  return ""
}

// Whether a member sits directly against the pocket, on the side its members
// fan out from: whether there is a run for the mark to be dragged away from.
// Only the neighbor counts, so a mark that already stands apart from its
// members can still be dragged back to them.
function hasRun(layoutIds, selfId, memberIds, nearestAtEnd) {
  var ids = layoutIds || []
  var self = String(selfId || "").trim()
  if (self === "") return false

  for (var i = 0; i < ids.length; i++) {
    if (String(ids[i]).trim() !== self) continue
    return memberOfRunAt(ids, nearestAtEnd ? i - 1 : i + 1, i, memberIds, nearestAtEnd)
  }
  return false
}

// Move one entry so it sits directly against the pocket, on the side the
// members fan out towards. Reports whether it moved: a member already on the
// correct side is left exactly where the user put it, which is what keeps
// this from fighting the ordering inside the run.
function placeMemberBesideSelf(config, region, id, selfId, nearestAtEnd) {
  var want = String(id || "").trim()
  var self = String(selfId || "").trim()
  if (want === "" || self === "" || want === self) return false

  var entries = rawSection(config, region)
  if (entries === null) return false

  var from = -1
  var selfAt = -1
  for (var i = 0; i < entries.length; i++) {
    var eid = entryIdOf(entries[i])
    if (eid === want && from === -1) from = i
    if (eid === self && selfAt === -1) selfAt = i
  }
  if (from === -1 || selfAt === -1) return false
  if (nearestAtEnd ? from < selfAt : from > selfAt) return false

  var moved = entries.splice(from, 1)[0]
  var at = from < selfAt ? selfAt - 1 : selfAt
  entries.splice(nearestAtEnd ? at : at + 1, 0, moved)
  return true
}

// How many entries the layout holds for one widget id. This is the honest
// answer to "is there a second pocket": bar.moduleWidgets() counts live
// instances, and the bar is built once per monitor — plus a second time for
// every center widget when centerAnchor is set — so it reports a duplicate on
// any setup with more than one screen.
function countEntries(layout, id) {
  var want = String(id || "").trim()
  if (want === "") return 0

  var regions = ["left", "center", "right"]
  var total = 0
  for (var r = 0; r < regions.length; r++) {
    var entries = layout ? layout[regions[r]] : null
    if (!entries || typeof entries.length !== "number") continue
    for (var i = 0; i < entries.length; i++) if (entryIdOf(entries[i]) === want) total++
  }
  return total
}

// Whether this pocket may write at all. Two pockets sharing a member would
// fight over it, and the loser's write would land on the winner's entry, so
// neither writes.
function mayWrite(layout, selfId) {
  return countEntries(layout, selfId) <= 1
}

// Each member's own share of the reveal, so they cascade out of the pocket
// instead of all arriving at once. `index` counts from the member nearest the
// pocket, which is the one that should lead.
//
// The stagger shrinks as the pocket fills: four members at 0.15 each still
// leave every one of them 55% of the run to travel, while a dozen at 0.15
// would leave the last one no time at all. Falling progress reverses the
// cascade for free — the nearest member is the last one to fade.
function revealFraction(progress, index, count, maxStagger) {
  var p = Number(progress)
  if (!isFinite(p)) p = 0
  p = Math.max(0, Math.min(1, p))

  var n = Math.max(1, Math.floor(Number(count)) || 1)
  var i = Math.max(0, Math.min(n - 1, Math.floor(Number(index)) || 0))
  var limit = maxStagger === undefined ? 0.15 : Number(maxStagger)
  var stagger = n > 1 ? Math.min(limit, 0.6 / (n - 1)) : 0
  var span = 1 - stagger * (n - 1)
  if (span <= 0) return p

  return Math.max(0, Math.min(1, (p - stagger * i) / span))
}

// The room a member's slot takes along the bar at its share of the reveal: its
// width, or its height on a vertical bar. The bar lays its slots out in a Row
// (a Column when vertical), so that extent is the only thing that moves the
// neighbors: driving it with the same fraction as the fade slides them along
// with the members instead of jumping them when `visible` flips.
function revealExtent(fullExtent, fraction) {
  var e = Number(fullExtent)
  if (!isFinite(e) || e <= 0) return 0
  var f = Number(fraction)
  if (!isFinite(f)) return 0
  return Math.round(e * Math.max(0, Math.min(1, f)))
}

// Each member's place in the cascade, 0 leading, for the members in the order
// they are handed over; revealFraction() takes it as `index`. Counted along the
// layout, not the list, which can lag the bar after a reorder. Nearest the
// pocket leads: the highest layout position where the members precede it
// (`nearestAtEnd`), the lowest where they follow it. An id the layout does not
// hold goes to the far end, in list order; a repeated layout id ranks at its
// first occurrence, as in orderMembers().
function cascadeRanks(ids, layoutIds, nearestAtEnd) {
  var source = ids || []
  var layout = layoutIds || []
  var known = []
  for (var i = 0; i < layout.length; i++) known.push(String(layout[i]).trim())

  var placed = []
  var unplaced = []
  for (var j = 0; j < source.length; j++) {
    var id = String(source[j]).trim()
    var at = id === "" ? -1 : known.indexOf(id)
    if (at === -1) unplaced.push(j)
    else placed.push({ at: at, j: j })
  }

  var towardEnd = nearestAtEnd === true
  placed.sort(function (a, b) {
    if (a.at !== b.at) return towardEnd ? b.at - a.at : a.at - b.at
    return towardEnd ? b.j - a.j : a.j - b.j
  })
  if (towardEnd) unplaced.reverse()

  var ranks = []
  for (var k = 0; k < source.length; k++) ranks.push(0)
  var rank = 0
  for (var p = 0; p < placed.length; p++) ranks[placed[p].j] = rank++
  for (var u = 0; u < unplaced.length; u++) ranks[unplaced[u]] = rank++
  return ranks
}

// ------------------------------------------------------- per-screen state

// Which screen a pocket is on, as a name that survives a restart and a replug:
// a laptop panel by its connector (there is one, and its EDID description can
// change), any other screen by its model and serial, so it keeps its state on
// another port. Without a serial, two identical monitors share one name; the
// connector cannot tell them apart either, since a dock renumbers it. Commas
// are dropped because the setting is a comma-separated list.
var INTERNAL_OUTPUT = /^(eDP|LVDS|DSI)-/

function screenKey(screen) {
  if (!screen) return ""
  var name = String(screen.name || "").trim()
  if (name === "") return ""
  if (INTERNAL_OUTPUT.test(name)) return name
  var what = (String(screen.model || "") + " " + String(screen.serialNumber || ""))
    .replace(/,/g, " ").replace(/\s+/g, " ").trim()
  return what !== "" ? what : name
}

// The name a pocket keeps when its window reports a new one. A blank answer is
// a surface unmapped for a moment (a monitor move), not a screen without a
// name, so the last name holds until a real one replaces it.
function screenKeyAfter(previous, live) {
  var next = String(live || "")
  return next !== "" ? next : String(previous || "")
}

// The screens a per-screen setting (`pinned`, `locked`) names. A string is
// split on commas only (a model name has spaces), an array is duck-typed for
// the reason toList() gives, and anything else names no screen.
function screenList(value) {
  if (value === null || value === undefined) return []
  var raw = []
  if (typeof value === "string") raw = value.split(",")
  else if (typeof value === "object" && typeof value.length === "number") {
    for (var i = 0; i < value.length; i++) if (typeof value[i] === "string") raw.push(value[i])
  }
  var out = []
  for (var j = 0; j < raw.length; j++) {
    var key = raw[j].trim()
    if (key !== "" && out.indexOf(key) === -1) out.push(key)
  }
  return out
}

function onScreen(value, key) {
  var want = String(key || "")
  return want !== "" && screenList(value).indexOf(want) !== -1
}

// The list with this screen switched on or off and every other screen left
// where it was, in the shape it was found in (membersValue() owns that rule).
function withScreen(value, key, on) {
  var want = String(key || "")
  var list = screenList(value).filter(function (k) { return k !== want })
  if (on) list.push(want)
  return membersValue(list, value)
}

// ---------------------------------------------------------- tooltip text

// The plugin's text boundary. Every value reaches the tooltip through here,
// because the item that renders it is the bar's: a `Text` with no `textFormat`,
// which is AutoText, and Qt's mightBeRichText() can turn that into StyledText,
// which loads `<img src=…>`, over the network included.
//
// `&` is escaped along with `<`: mightBeRichText() also answers true on an
// `&lt;`. Each character gets its own escape, so the user can find the entry in
// shell.json again, and backslash is escaped too, so the output reads one way
// only. The cut is the one lossy step, and says so with its own marker.

// Code point ranges rather than a character class: half of these are
// invisible, and spelled out the set can be checked against what it claims.
var TOOLTIP_UNSAFE_RANGES = [
  [0x26, 0x26],     // & — the entity introducer, and on its own enough to turn
                    // Qt's AutoText heuristic to rich by way of &lt;
  [0x3c, 0x3c],     // <
  [0x3e, 0x3e],     // >
  [0x5c, 0x5c],     // backslash, so the escaping below can never be read two ways
  [0x00, 0x1f],     // the C0 controls, newline and tab among them
  [0x7f, 0x9f],     // delete and the C1 controls
  [0xad, 0xad],     // soft hyphen
  [0x61c, 0x61c],   // arabic letter mark, a bidi control like the ones below
  [0x200b, 0x200f], // zero width space through right-to-left mark
  [0x2028, 0x202e], // line and paragraph separator, bidi embedding and override
  [0x2060, 0x206f], // word joiner and the deprecated format characters
  [0xfeff, 0xfeff], // zero width no-break space
  [0xfff9, 0xfffb]  // the interlinear annotation marks
]

// Only U+000A and U+2028 forge a line in the host's `Text`; the rest is
// deliberate excess: a tab or a bidi control inside an id is worth seeing
// spelled out, and bidi controls can change what a line means. Not every
// invisible character: ordinary spaces pass, and a UTF-16 range test cannot
// reach astral format characters.
function tooltipUnsafe(code) {
  for (var i = 0; i < TOOLTIP_UNSAFE_RANGES.length; i++) {
    if (code >= TOOLTIP_UNSAFE_RANGES[i][0] && code <= TOOLTIP_UNSAFE_RANGES[i][1]) return true
  }
  return false
}

// Two caps, because one oversized value and many small ones are different
// failures. The host's `Text` does not wrap and Bar.qml sizes the popup from it,
// so an unbounded line is an unbounded window. 160 for a value, above
// ID_PATTERN's 128, so every id the allowlist accepts passes unchanged.
var MAX_LABEL = 160
var MAX_LINE = 160

function tooltipEscape(code) {
  var hex = code.toString(16)
  while (hex.length < 4) hex = "0" + hex
  return "\\u" + hex
}

// One value, rendered so that it means the same thing under every textFormat a
// host may resolve, and occupies exactly one line.
function tooltipSafe(value) {
  if (value === null || value === undefined) return ""

  // Escape first, cut afterwards: one escape turns one character into six, so a
  // value cut first could come out six times the cap. The walk stops at
  // MAX_LABEL + 1 input units, the most that can reach the kept output, since
  // every input unit produces at least one output unit: shell.json can hold a
  // megabyte in one entry, and the tooltip re-evaluates on every hover.
  var text = String(value).slice(0, MAX_LABEL + 1)

  var out = ""
  for (var i = 0; i < text.length; i++) {
    var code = text.charCodeAt(i)
    out += tooltipUnsafe(code) ? tooltipEscape(code) : text.charAt(i)
  }

  if (out.length > MAX_LABEL) {
    out = out.slice(0, MAX_LABEL)
    // Astral characters are not escaped — they carry no markup meaning — so the
    // cut can still fall between the halves of a surrogate pair and leave a
    // string that is no longer well formed. Drop the orphan rather than pass it
    // on. A cut through an escape sequence needs no such care: what is left of
    // it is ASCII letters and digits, which mean nothing anywhere.
    var last = out.charCodeAt(out.length - 1)
    if (last >= 0xd800 && last <= 0xdbff) out = out.slice(0, out.length - 1)
    out += "…"
  }

  return out
}

// One tooltip line's worth of values. What does not fit is counted rather than
// left out in silence — the line names a configuration mistake, and a mistake
// the tooltip silently stops mentioning is one the user goes on looking for.
function tooltipList(values) {
  var source = values || []
  var out = []
  var length = 0

  for (var i = 0; i < source.length; i++) {
    var item = tooltipSafe(source[i])
    // The first value is always taken. A single oversized entry is still worth
    // naming, and reporting it only as a count would name nothing at all.
    if (out.length > 0 && length + item.length + 2 > MAX_LINE) break
    length += item.length + (out.length > 0 ? 2 : 0)
    out.push(item)
  }

  var line = out.join(", ")
  var rest = source.length - out.length
  return rest > 0 ? line + ", +" + rest + " more" : line
}

// One tooltip line per condition: what the pocket is doing, what the two
// clicks would do, then every problem, most actionable first. The pocket is the
// only place these surface. Every value goes through tooltipList(), even ids
// the allowlist accepted, so the tooltip's safety does not rest on where a
// value came from.
function describe(state) {
  var s = state || {}
  var members = s.members || []
  var rejected = s.rejected || []
  var unreadable = s.unreadable || []
  var missing = s.missing || []
  var anchored = s.anchored || []
  var foreign = s.foreign || []
  var selfHidden = s.selfHidden || []

  // An instance that does not know its surface resolved nothing, so "not on
  // this bar" would be a false claim: it gets its own line instead, under the
  // same condition that makes ownsSlot() own nothing.
  var unknown = s.surfaceUnknown === true

  // What the pocket actually holds, not what it was asked to hold. Counting the
  // configuration would let the first line say "holding 3 widgets" directly
  // above three lines explaining that none of them could be used — and this
  // tooltip is the only place any of that surfaces.
  var held = unknown ? 0 : Math.max(0, members.length - missing.length - anchored.length)
  var lines = []

  if (unknown) {
    lines.push("Pocket cannot tell which screen it is on — it is hiding nothing")
  } else if (members.length === 0 && rejected.length === 0 && unreadable.length === 0) {
    lines.push("Pocket is empty — drag a widget onto it, or set `members` on its bar entry")
  } else if (members.length === 0) {
    // Empty, but not for want of being told: the lines below say why what the
    // user wrote did not take.
    lines.push("Pocket holding nothing — nothing in `members` could be used")
  } else if (held === 0) {
    lines.push("Pocket holding nothing — none of the widgets it names can be used")
  } else if (s.pinned) {
    // Ahead of the lock, because the pin wins: a pinned pocket is open whether
    // or not it is locked, and this line describes what is on screen.
    lines.push("Pocket pinned open")
  } else if (s.locked) {
    lines.push("Pocket locked shut — holding " + held + " widget" + (held === 1 ? "" : "s"))
  } else if (s.expanded) {
    lines.push("Pocket open")
  } else {
    lines.push("Pocket holding " + held + " widget" + (held === 1 ? "" : "s"))
  }

  // What the two clicks do, directly under the first line, each naming what
  // this click would do next. Not on an empty pocket, unless a click is what is
  // holding it; the right click is left out where it cannot write
  // (`lockable`). Both say "on this screen", the most either reaches.
  if (!unknown && (held > 0 || s.pinned || s.locked)) {
    lines.push("Left click: " + (s.pinned ? "release the pin" : "pin it open on this screen"))
    if (s.lockable !== false)
      lines.push("Right click: " + (s.locked ? "unlock" : "lock it shut on this screen"))
  }
  // Ahead of the rejected line, because it is the earlier failure: these
  // entries never became an id at all, so nothing downstream had anything to
  // refuse. Positions rather than values, for the reason unreadableEntries()
  // gives.
  if (unreadable.length > 0) lines.push("Not a member entry: " + tooltipList(unreadable))
  if (rejected.length > 0) lines.push("Not a widget id: " + tooltipList(rejected))
  if (!unknown && missing.length > 0) lines.push("Not on this bar: " + tooltipList(missing))
  if (!unknown && anchored.length > 0) lines.push("Refused, it is the center anchor: " + tooltipList(anchored))
  if (!unknown && foreign.length > 0) lines.push("In another section, so hiding it looks arbitrary: " + tooltipList(foreign))
  // A one-way door, and the only line here that tells the user the gesture will
  // not get them back out. The bar starts a drag only on a slot it is drawing,
  // so a member whose own widget has hidden itself cannot be dragged anywhere —
  // and from the outside it is indistinguishable from one the pocket is holding.
  if (!unknown && selfHidden.length > 0)
    lines.push("Hiding itself, so it cannot be dragged out — edit `members` to release it: "
      + tooltipList(selfHidden))
  // Named rather than repaired: moving another widget's entry needs a write
  // this shell does not grant an installed plugin.
  if (!unknown && typeof s.misplaced === "string" && s.misplaced !== "")
    lines.push("On the wrong side of the mark, and this shell will not let Pocket move it: "
      + tooltipSafe(s.misplaced))
  if (s.duplicateInstances) lines.push("A second Pocket entry exists — they will fight over shared members")

  return lines.join("\n")
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = { isWidgetId: isWidgetId, toList: toList, parseMembers: parseMembers,
                     rejectedMembers: rejectedMembers, unreadableEntries: unreadableEntries,
                     revealFraction: revealFraction, revealExtent: revealExtent,
                     cascadeRanks: cascadeRanks,
                     tooltipSafe: tooltipSafe, tooltipList: tooltipList,
                     describe: describe, entryIdOf: entryIdOf, orderMembers: orderMembers,
                     withoutMember: withoutMember, nextMembers: nextMembers,
                     membersValue: membersValue, dropDecision: dropDecision,
                     setMembersOnEntry: setMembersOnEntry, setEntrySetting: setEntrySetting,
                     countEntries: countEntries,
                     mayWrite: mayWrite, firstMisplacedMember: firstMisplacedMember,
                     hasRun: hasRun,
                     placeMemberBesideSelf: placeMemberBesideSelf,
                     steerDropAfter: steerDropAfter, sameMarkerRect: sameMarkerRect,
                     gapTouchesMember: gapTouchesMember, ownsSlot: ownsSlot,
                     membersInLayoutOrder: membersInLayoutOrder,
                     mergedEntrySettings: mergedEntrySettings,
                     ownEntrySettings: ownEntrySettings,
                     screenKey: screenKey, screenKeyAfter: screenKeyAfter,
                     screenList: screenList, onScreen: onScreen,
                     withScreen: withScreen,
                     reservedEntryKeys: RESERVED_ENTRY_KEYS,
                     nearestDropTarget: nearestDropTarget }
}
