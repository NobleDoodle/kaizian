
// The runner's tree of the Kaizian menu. Parsing, translations and guards are the
// shell's (MenuModel.js, passed in so this file stays one self-contained module);
// the tree is the runner's own: items by id, their order and each menu's children.
//
// A user row overrides only the fields it sets, so retitling a row keeps its
// action: a field still at MenuModel.normalizeItem's default is not an override.
function buildTree(MenuModel, defaultItems, userItems) {
  var byId = {}
  var order = []
  var sources = [defaultItems || [], userItems || []]
  for (var s = 0; s < sources.length; s++) {
    for (var i = 0; i < sources[s].length; i++) {
      var entry = sources[s][i]
      if (!entry || !entry.id || entry.id === "root") continue
      var prior = byId[entry.id]
      if (!prior) {
        order.push(entry.id)
        byId[entry.id] = entry
        continue
      }
      var merged = {}
      for (var k in prior) merged[k] = prior[k]
      var blank = MenuModel.normalizeItem(entry.id, {})
      for (var f in entry) {
        if (f === "id") continue
        var value = entry[f]
        var isDefault = Array.isArray(value) ? value.length === 0 : value === blank[f]
        if (!isDefault) merged[f] = value
      }
      merged.kind = merged.action ? "action" : (merged.target ? "link" : "menu")
      byId[entry.id] = merged
    }
  }

  var children = { root: [] }
  for (var j = 0; j < order.length; j++) {
    var item = byId[order[j]]
    item.order = j
    var parent = byId[item.parent] || item.parent === "root" ? item.parent : "root"
    if (!children[parent]) children[parent] = []
    children[parent].push(item.id)
  }
  return { items: byId, order: order, children: children }
}

function breadcrumb(tree, id) {
  var labels = []
  var seen = {}
  var item = tree.items[id]
  var parent = item ? item.parent : "root"
  while (parent && parent !== "root" && tree.items[parent] && !seen[parent]) {
    seen[parent] = true
    labels.unshift(tree.items[parent].label)
    parent = tree.items[parent].parent
  }
  return labels
}

function depth(tree, id) {
  return breadcrumb(tree, id).length
}

function isVisible(tree, guards, id) {
  var seen = {}
  var current = id
  while (current && current !== "root" && tree.items[current] && !seen[current]) {
    seen[current] = true
    if (guards && guards.when && guards.when[current] === false) return false
    current = tree.items[current].parent
  }
  return true
}

function parseGuardOutput(text) {
  var out = { when: {}, checked: {}, disabled: {} }
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^([A-Za-z0-9._-]+):([wcd]):([01])$/.exec(lines[i].trim())
    if (!m) continue
    var bucket = m[2] === "w" ? out.when : (m[2] === "c" ? out.checked : out.disabled)
    bucket[m[1]] = m[3] === "1"
  }
  return out
}

function shellQuote(value) {
  return "'" + String(value === undefined || value === null ? "" : value).replace(/'/g, "'\\''") + "'"
}

var PROVIDERS = {
  "kernels": {
    script: "current=$(kaizian-kernel get 2>/dev/null); kaizian-kernel list 2>/dev/null | while read -r k; do [[ -z $k ]] && continue; printf '%s\\t%s\\t%s\\n' \"$k\" \"$k\" \"$current\"; done",
    icon: "",
    actionFor: function(value) { return "kaizian-kernel set " + shellQuote(value) }
  },
  "fonts": {
    script: "current=$(kaizian-font-current 2>/dev/null); kaizian-font-list 2>/dev/null | while read -r f; do [[ -z $f ]] && continue; printf '%s\\t%s\\t%s\\n' \"$f\" \"$f\" \"$current\"; done",
    icon: "",
    actionFor: function(value) { return "kaizian-font-set " + shellQuote(value) }
  },
  "power-profiles": {
    script: "current=$(powerprofilesctl get 2>/dev/null); kaizian-powerprofiles-list 2>/dev/null | while read -r p; do [[ -z $p ]] && continue; printf '%s\\t%s\\t%s\\n' \"$p\" \"$p\" \"$current\"; done",
    icon: "󰐋",
    actionFor: function(value) { return "kaizian-powerprofiles-set autodetect " + shellQuote(value) }
  }
}

function providerItems(MenuModel, menuId, providerName, output) {
  var spec = PROVIDERS[providerName]
  if (!spec) return []
  var rows = []
  var taken = {}
  var lines = String(output || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].replace(/\r$/, "")
    if (!line.trim()) continue
    var parts = line.split("\t")
    var label = parts[0] || ""
    var value = parts[1] || label
    var current = parts[2] || ""
    if (!label) continue
    var id = menuId + "." + MenuModel.slugify(value)
    while (taken[id]) id += "-"
    taken[id] = true
    var item = MenuModel.normalizeItem(id, { icon: spec.icon, label: label, action: spec.actionFor(value) })
    item.parent = menuId
    item.isCurrent = value === current
    rows.push(item)
  }
  return rows
}

if (typeof module !== "undefined") {
  module.exports = {
    buildTree: buildTree,
    breadcrumb: breadcrumb,
    depth: depth,
    isVisible: isVisible,
    parseGuardOutput: parseGuardOutput,
    shellQuote: shellQuote,
    PROVIDERS: PROVIDERS,
    providerItems: providerItems
  }
}
