.pragma library

// The keyboard cursor the shell's panels share: Up and Down walk a section's
// rows, then cross into the next section shown, entering it on its first row
// going down and its last going up; the ends hold. A flat section (a row of
// buttons, a slider that takes Left and Right) is left at once.
//
// A section is { id, first, last, flat }: its rows run first..last (a panel
// may give a slider row -1). List only the sections on screen, in order.

function section(id, rows, flat) {
  var count = rows === undefined ? 1 : Math.max(1, Math.floor(Number(rows) || 0))
  return { id: id, first: 0, last: count - 1, flat: flat === true }
}

// The cursor after one step: position { section, index }, delta -1 or 1.
function step(sections, position, delta) {
  if (!sections || sections.length === 0) return position
  var at = -1
  for (var i = 0; i < sections.length; i++)
    if (sections[i].id === position.section) at = i
  if (at < 0) return { section: sections[0].id, index: sections[0].first }

  var here = sections[at]
  var index = Math.max(here.first, Math.min(here.last, Number(position.index)))
  if (!here.flat) {
    var next = index + (delta > 0 ? 1 : -1)
    if (next >= here.first && next <= here.last) return { section: here.id, index: next }
  }
  var to = at + (delta > 0 ? 1 : -1)
  if (to < 0 || to >= sections.length) return { section: here.id, index: index }
  var there = sections[to]
  return { section: there.id, index: delta > 0 ? there.first : there.last }
}
