import QtQuick
import qs.Ui
import "." as Local

Local.SettingRow {
  id: switchRow
  property bool checked: false
  signal requested(bool next)
  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "switch"
  function testTarget() { return toggle }
  function testValue() { return switchRow.checked }

  // Space or Enter flips it, the way clicking it would.
  onNavActivate: switchRow.requested(!switchRow.checked)
  navKeys: [{ key: "Space", label: "Toggle" }]

  ToggleSwitch {
    id: toggle
    anchors.right: parent.right
    checked: switchRow.checked
    foreground: Local.Palette.foreground
    accent: Local.Palette.accent
    interactive: switchRow.enabled
    onToggled: switchRow.requested(!switchRow.checked)
  }
}
