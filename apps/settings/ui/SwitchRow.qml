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
  // click, inviting a second click that turned it back. Any change of
  // `checked` is the answer; with none in 5 s, the state is what it shows.
  property bool asked: false
  property bool askedValue: false
  readonly property bool shownChecked: asked ? askedValue : checked
  onCheckedChanged: asked = false
  function ask(next) {
    switchRow.asked = true
    switchRow.askedValue = next
    askTimer.restart()
    switchRow.requested(next)
  }
  Timer { id: askTimer; interval: 5000; onTriggered: switchRow.asked = false }
  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "switch"
  function testTarget() { return toggle }
  function testValue() { return switchRow.checked }
  function testShown() { return switchRow.shownChecked }

  // Space or Enter flips it, the way clicking it would.
  onNavActivate: switchRow.ask(!switchRow.shownChecked)
  navKeys: [{ key: "Space", label: "Toggle" }]

  ToggleSwitch {
    id: toggle
    anchors.right: parent.right
    checked: switchRow.shownChecked
    foreground: Local.Palette.foreground
    accent: Local.Palette.accent
    interactive: switchRow.enabled
    onToggled: switchRow.ask(!switchRow.shownChecked)
  }
}
