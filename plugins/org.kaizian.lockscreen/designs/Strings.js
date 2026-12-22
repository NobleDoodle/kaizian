.pragma library

// The lookup behind lock.tr() and the explorer's tr(): a catalog keyed by the
// English text (LockStrings.qml reads it from Kaizian's i18n catalogs). A
// string missing from it comes back unchanged, in English.
//
// A string made of parts ("󰌾  Locked  ·  Esc clears input") is translated a
// part at a time, the icon in front of a part is kept, and a part written in
// capitals or all lowercase comes back the same way, so one entry serves
// "LOCKED", "locked" and "Locked". %1 is filled in by the caller with .arg().

// A catalog ({ english: translation }) with its keys lowercased, remembering
// how the English was written.
function makeLookup(catalog) {
  var out = {}
  for (var key in catalog) out[key.toLowerCase()] = { key: key, text: String(catalog[key]) }
  return out
}

function piece(table, part) {
  // Whatever stands in front of the words (an icon, spaces) is kept as is.
  var m = /^([^A-Za-zÀ-ÿ0-9%]*)([\s\S]*?)(\s*)$/.exec(part)
  var core = m ? m[2] : ""
  if (core.length === 0) return null
  var hit = table[core.toLowerCase()]
  if (hit === undefined) return null
  var text = hit.text
  // Written the way the English entry is: as translated. Otherwise the
  // design chose capitals or lowercase for the look, and gets them.
  if (core !== hit.key) {
    if (core === core.toUpperCase() && core !== core.toLowerCase()) text = text.toUpperCase()
    else if (core === core.toLowerCase() && core !== core.toUpperCase()) text = text.toLowerCase()
  }
  return m[1] + text + m[3]
}

function tr(table, text) {
  var s = String(text === undefined || text === null ? "" : text)
  if (!table || s.length === 0) return s
  var whole = piece(table, s)
  if (whole !== null) return whole
  var parts = s.split(/(\s+·\s+)/)
  if (parts.length === 1) return s
  for (var i = 0; i < parts.length; i += 2) {
    var t = piece(table, parts[i])
    if (t !== null) parts[i] = t
  }
  return parts.join("")
}
