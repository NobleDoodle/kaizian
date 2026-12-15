import QtQuick
import qs.Commons
import qs.Ui
import "." as Local

// A 0–1 value shown as a percentage.
Local.SettingRow {
  id: percentRow
  property real value: 1
  signal committed(real next)

  // One step of the slider per key press, the same step dragging snaps to, and
  // each press builds on the last rather than on the value last read back —
  // which is also what the row shows until the state answers, so a dragged
  // slider stays where it was put instead of springing back for a moment.
  property real pending: value
  property bool stepping: false
  // Every value the row has been between since it started guessing: what the
  // state held then, and each step asked for since. Writes go out one at a
  // time, so an answer in that span is an earlier step still landing; only one
  // outside it is the system disagreeing, and the row then stops guessing
  // rather than showing something that was refused. (One bound taken from the
  // state at each step was not enough: a read could still be on its way for the
  // step before, and its answer then fell outside and put that step back on
  // screen although the newer one had been written.)
  property real low: value
  property real high: value
  readonly property real effective: stepping ? pending : value
  readonly property real shown: percentSlider.adjusting ? percentSlider.liveValue : effective

  onValueChanged: {
    if (!stepping) return
    settle.restart()
    if (Math.abs(value - pending) < 0.001 || value < low - 0.001 || value > high + 0.001) stepping = false
  }

  // A safety net under the rule above: once nothing has been written or read
  // back for 10 s, what the state says is the answer, whatever it is. (3 s was
  // shorter than a Hyprland setting's re-read on a slow machine: the handle
  // went back to where it started, then jumped to where it had been put.)
  Timer {
    id: settle
    interval: 10000
    onTriggered: if (percentRow.stepping && Math.abs(percentRow.value - percentRow.pending) > 0.001) percentRow.stepping = false
  }

  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "slider"
  function testTarget() { return percentSlider }
  function testValue() { return percentRow.shown }
  function testRange() { return { from: 0, to: 1, step: 0.05 } }
  function testState() { return { stepping: percentRow.stepping, pending: percentRow.pending, adjusting: percentSlider.adjusting } }

  navKeys: [{ key: "\u2190\u2192", label: "Adjust" }]

  function commit(next) {
    var wanted = Math.max(0, Math.min(1, Math.round(next * 100) / 100))
    if (Math.abs(wanted - percentRow.effective) < 0.001) return
    percentRow.pending = wanted
    percentRow.low = Math.min(percentRow.stepping ? percentRow.low : percentRow.value, percentRow.value, wanted)
    percentRow.high = Math.max(percentRow.stepping ? percentRow.high : percentRow.value, percentRow.value, wanted)
    percentRow.stepping = true
    settle.restart()
    percentRow.committed(wanted)
  }

  onNavStep: function(delta) {
    percentRow.commit(percentRow.effective + delta * 0.05)
  }

  Row {
    width: parent.width
    spacing: Style.space(10)

    PanelSlider {
      id: percentSlider
      width: parent.width - percentReadout.width - Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      minimum: 0
      maximum: 1
      step: 0.05
      value: Math.max(0, Math.min(1, percentRow.effective))
      enabled: percentRow.enabled
      wheelCommitDelay: 400
      onReleased: function(v) { percentRow.commit(v) }
    }

    Text {
      id: percentReadout
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(76)
      horizontalAlignment: Text.AlignRight
      text: Math.round(percentRow.shown * 100) + "%"
      color: Local.Palette.muted
      font.family: Local.Palette.fontFamily
      font.pixelSize: Style.font.caption
    }
  }
}
