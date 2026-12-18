import QtQuick
import qs.Commons
import "." as Local

// Settings' row of mutually exclusive choices: the kit's ButtonGroup (same
// options, value, changed(), keys and optionGeometry() for the walk), with its
// chips drawn as Welcome draws its option pills: a card fill, a palette
// hairline, the chosen one on an accent edge. The kit's own group stays as it
// is for the shell's panels.
Row {
  id: root

  property var options: []
  property string value: ""
  property color foreground: Local.Palette.foreground
  property color background: Local.Palette.card
  property color accent: Local.Palette.accent
  property string fontFamily: Local.Palette.fontFamily
  property real fontSize: Style.font.caption
  property bool focusable: true

  // -1 disables the external cursor highlight (the panel-cursor case).
  // Driven by a containing panel; the group's own Tab-focus h/l
  // tracking is internal and lives in _focusedIndex.
  property int cursorIndex: -1

  // Internal: which chip h / l / Left / Right is currently sitting on
  // when the group itself has Tab focus. Reset to the selected option
  // each time focus arrives so the user sees their existing choice.
  property int _focusedIndex: -1

  signal changed(string value)
  signal hovered(int index, bool isHovered)

  spacing: Style.space(6)

  activeFocusOnTab: focusable

  function optionValue(o) {
    return (o && typeof o === "object") ? String(o.value) : String(o)
  }
  function optionLabel(o) {
    return (o && typeof o === "object" && o.label !== undefined) ? String(o.label) : String(o)
  }
  function optionIcon(o) {
    return (o && typeof o === "object" && o.icon) ? String(o.icon) : ""
  }
  function optionSwatch(o) {
    return (o && typeof o === "object" && o.swatch) ? String(o.swatch) : ""
  }
  function optionTooltip(o) {
    return (o && typeof o === "object" && o.tooltip) ? String(o.tooltip) : ""
  }

  function selectedOptionIndex() {
    for (var i = 0; i < options.length; i++)
      if (optionValue(options[i]) === value) return i
    return -1
  }

  function activateFocused() {
    if (_focusedIndex < 0 || _focusedIndex >= options.length) return
    var v = optionValue(options[_focusedIndex])
    root.changed(v)
  }

  onActiveFocusChanged: {
    if (activeFocus) {
      var idx = selectedOptionIndex()
      _focusedIndex = idx < 0 ? 0 : idx
    } else {
      _focusedIndex = -1
    }
  }

  Keys.priority: Keys.BeforeItem
  Keys.onPressed: function(event) {
    if (Util.readingKey(event, true) === Qt.Key_Left) {
      _focusedIndex = Math.max(0, (_focusedIndex < 0 ? 0 : _focusedIndex) - 1)
      event.accepted = true
    } else if (Util.readingKey(event, true) === Qt.Key_Right) {
      var max = options.length - 1
      var next = (_focusedIndex < 0 ? 0 : _focusedIndex) + 1
      _focusedIndex = Math.min(max, next)
      event.accepted = true
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
        || event.key === Qt.Key_Space) {
      activateFocused()
      event.accepted = true
    }
  }

  // Each option's chip in window coordinates, for tests that click them
  // (tests/walk/settings-walk.py). Read-only.
  function optionGeometry() {
    var out = []
    for (var i = 0; i < optionRepeater.count; i++) {
      var chip = optionRepeater.itemAt(i)
      if (!chip) continue
      var p = chip.mapToItem(null, 0, 0)
      out.push({ value: root.optionValue(root.options[i]), x: p.x, y: p.y, width: chip.width, height: chip.height })
    }
    return out
  }

  Repeater {
    id: optionRepeater
    model: root.options

    delegate: Local.PillButton {
      required property var modelData
      required property int index
      text: root.optionLabel(modelData)
      iconText: root.optionIcon(modelData)
      tooltipText: root.optionTooltip(modelData)
      swatch: root.optionSwatch(modelData)
      selected: root.optionValue(modelData) === root.value
      // Chip lights up when either the external panel cursor lands here
      // or the group has Tab focus and h/l has walked to this index.
      hasCursor: root.cursorIndex === index
        || (root.activeFocus && root._focusedIndex === index)
      foreground: root.foreground
      background: root.background
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: root.fontSize
      onClicked: root.changed(root.optionValue(modelData))
      onHovered: function(h) { root.hovered(index, h) }
    }
  }
}
