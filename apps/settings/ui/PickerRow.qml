pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "." as Local

SettingRow {
  id: pickerRow
  property var options: []
  property string value: ""
  property bool searchable: false
  signal picked(string next)

  // What was picked is what the row shows until the state answers: a write and
  // its re-read take a moment, and a choice that stayed put for that long read
  // as a click that missed. The state reaching what was asked is the
  // answer; until then, or for 10 s at most, the row keeps showing it.
  property bool asked: false
  property string askedValue: ""
  readonly property string shownValue: asked ? askedValue : String(pickerRow.value)
  onValueChanged: if (pickerRow.asked && String(pickerRow.value) === pickerRow.askedValue) pickerRow.asked = false
  function ask(next) {
    if (String(next) === pickerRow.shownValue) return
    pickerRow.asked = true
    pickerRow.askedValue = String(next)
    askTimer.restart()
    pickerRow.picked(String(next))
  }
  Timer { id: askTimer; interval: 10000; onTriggered: pickerRow.asked = false }


  // Options arrive either as bare strings or as {value,label} objects.
  readonly property var normalized: {
    var out = []
    var list = pickerRow.options || []
    for (var i = 0; i < list.length; i++) {
      var entry = list[i]
      if (entry && typeof entry === "object") out.push(entry)
      else out.push({ value: String(entry), label: String(entry) })
    }
    return out
  }

  // Space opens the list, the way clicking the control would; stepping picks
  // a neighbour without opening anything. While the list is open it owns the
  // keyboard — its own Up/Down and Escape are the ones that should run.
  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "picker"
  function testValue() { return pickerRow.value }
  function testShown() { return pickerRow.shownValue }
  function testOptions() { return pickerRow.normalized.map(function(o) { return String(o.value) }) }

  navKeys: [{ key: "Space", label: "Open list" }, { key: "\u2190\u2192", label: "Choose" }]

  onNavActivate: if (dropdownLoader.item) dropdownLoader.item.open()
  navBlocking: dropdownLoader.item ? dropdownLoader.item.popupOpen === true : false

  onNavStep: function(delta) {
    var list = pickerRow.normalized
    if (list.length === 0) return
    var at = 0
    for (var i = 0; i < list.length; i++)
      if (String(list[i].value) === pickerRow.shownValue) { at = i; break }
    var next = Math.max(0, Math.min(list.length - 1, at + delta))
    if (next !== at) pickerRow.ask(String(list[next].value))
  }

  Loader {
    id: dropdownLoader
    width: parent.width
    sourceComponent: pickerRow.searchable ? searchableComponent : plainComponent
  }

  Component {
    id: plainComponent
    Dropdown {
      // The palette's hairline at rest, as Settings' pills and Welcome's
      // cards are edged, rather than the theme's form-control border.
      restBorderSpec: Border.flat(Local.Palette.hairline, Style.spacing.hairline)
      triggerRadius: Local.Palette.chipRadius
      width: parent ? parent.width : 0
      showLabel: false
      fontFamily: Local.Palette.fontFamily
      value: pickerRow.shownValue
      options: pickerRow.normalized
      onChanged: function(next) { pickerRow.ask(next) }
    }
  }

  Component {
    id: searchableComponent
    SearchableDropdown {
      // The palette's hairline at rest, as Settings' pills and Welcome's
      // cards are edged, rather than the theme's form-control border.
      restBorderSpec: Border.flat(Local.Palette.hairline, Style.spacing.hairline)
      triggerRadius: Local.Palette.chipRadius
      width: parent ? parent.width : 0
      showLabel: false
      fontFamily: Local.Palette.fontFamily
      placeholderText: "Search…"
      value: pickerRow.shownValue
      options: pickerRow.normalized
      onChanged: function(next) { pickerRow.ask(next) }
    }
  }
}
