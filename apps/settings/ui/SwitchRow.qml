import QtQuick
import qs.Ui
import "." as Local

Local.SettingRow {
  id: switchRow
  property bool checked: false
  signal requested(bool next)

  // What a click asked for is what the switch shows until the state answers.
  // A write and its re-read take a moment (over a second on a slow machine),
  // and a switch that sat still for that long read as one that ignored the
  // click, inviting a second click that turned it back. The state reaching
  // what was asked is the answer; until then, or for 10 s at most, the switch
  // keeps showing it (an older read landing in between no longer flips it
  // back).
  property bool asked: false
  property bool askedValue: false
  readonly property bool shownChecked: asked ? askedValue : checked
  onCheckedChanged: if (switchRow.asked && switchRow.checked === switchRow.askedValue) switchRow.asked = false
  function ask(next) {
    switchRow.asked = true
    switchRow.askedValue = next
    askTimer.restart()
    switchRow.requested(next)
  }
  // A row whose command runs longer than that (`kaizian ai on`, about 11 s on a laptop)
  // binds holdWhile to the window's busy: the switch keeps what was asked while the
  // write runs, and the 10 s start once it has finished. Without it, the switch went
  // back to the old state at 10 s and forward again when the command ended.
  property bool holdWhile: false
  onHoldWhileChanged: if (!switchRow.holdWhile && switchRow.asked) askTimer.restart()
  Timer {
    id: askTimer
    interval: 10000
    onTriggered: if (switchRow.holdWhile) askTimer.restart(); else switchRow.asked = false
  }
  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "switch"
  function testTarget() { return toggle }
  function testValue() { return switchRow.checked }
  function testShown() { return switchRow.shownChecked }

  // Space or Enter flips it, the way clicking it would.
  onNavActivate: switchRow.ask(!switchRow.shownChecked)
  navKeys: [{ key: "Space", label: "Toggle" }]

  ToggleSwitch {
    // A pill whatever the theme's corners, as Palette.pillRadius says a
    // value you can change is drawn; square, it read as a box outline.
    rounded: true
    id: toggle
    anchors.right: parent.right
    checked: switchRow.shownChecked
    foreground: Local.Palette.foreground
    accent: Local.Palette.accent
    interactive: switchRow.enabled
    onToggled: switchRow.ask(!switchRow.shownChecked)
  }
}
