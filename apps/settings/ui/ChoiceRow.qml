import QtQuick
import qs.Commons
import qs.Ui
import "." as Local

// A short list of choices shown side by side rather than hidden behind a
// dropdown: when there are only a handful and their names are short, seeing
// them all is faster than opening a list to find out what they are.
SettingRow {
  id: choiceRow

  property var options: []
  property string value: ""
  signal picked(string next)

  // What was picked is what the row shows until the state answers: a write and
  // its re-read take a moment, and a choice that stayed put for that long read
  // as a click that missed. The state reaching what was asked is the
  // answer; until then, or for 10 s at most, the row keeps showing it.
  property bool asked: false
  property string askedValue: ""
  readonly property string shownValue: asked ? askedValue : String(choiceRow.value)
  onValueChanged: if (choiceRow.asked && String(choiceRow.value) === choiceRow.askedValue) choiceRow.asked = false
  function ask(next) {
    if (String(next) === choiceRow.shownValue) return
    choiceRow.asked = true
    choiceRow.askedValue = String(next)
    askTimer.restart()
    choiceRow.picked(String(next))
  }
  Timer { id: askTimer; interval: 10000; onTriggered: choiceRow.asked = false }


  // Options arrive either as bare strings or as {value,label} objects.
  readonly property var normalized: {
    var out = []
    var list = choiceRow.options || []
    for (var i = 0; i < list.length; i++) {
      var entry = list[i]
      if (entry && typeof entry === "object") out.push(entry)
      else out.push({ value: String(entry), label: String(entry) })
    }
    return out
  }

  // A segmented row has its options on screen already, so stepping walks
  // them and activating takes the next one.
  function navPick(delta) {
    var list = choiceRow.normalized
    if (list.length === 0) return
    var at = 0
    for (var i = 0; i < list.length; i++)
      if (String(list[i].value) === choiceRow.shownValue) { at = i; break }
    var next = Math.max(0, Math.min(list.length - 1, at + delta))
    if (next !== at) choiceRow.ask(String(list[next].value))
  }

  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "choice"
  function testTarget() { return group }
  function testValue() { return choiceRow.value }
  function testShown() { return choiceRow.shownValue }
  function testOptions() { return choiceRow.normalized.map(function(o) { return String(o.value) }) }

  navKeys: [{ key: "\u2190\u2192", label: "Choose" }]

  onNavStep: function(delta) { choiceRow.navPick(delta) }
  onNavActivate: choiceRow.navPick(1)

  ButtonGroup {
    id: group
    anchors.right: parent.right
    options: choiceRow.normalized
    value: choiceRow.shownValue
    foreground: Local.Palette.foreground
    background: Local.Palette.background
    accent: Local.Palette.accent
    fontFamily: Local.Palette.fontFamily
    fontSize: Style.font.caption
    onChanged: function(next) { choiceRow.ask(next) }
  }
}
