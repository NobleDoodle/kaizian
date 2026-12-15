import QtQuick
import qs.Commons
import qs.Ui
import "." as Local

// A multiplier such as a display scale or scroll speed, in steps of 0.05.
Local.SettingRow {
  id: factorRow
  property real value: 1
  property real minimum: 0.1
  property real maximum: 3
  signal committed(string next)

  // What was asked for is what the row shows until the state answers. A write
  // takes a refresh to come back, and reading `value` in the meantime is
  // reading the number from before the write — which is why a dragged slider
  // sprang back to where it started and then jumped to where it was put.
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
  readonly property real shown: factorSlider.adjusting ? factorSlider.liveValue : effective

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
    onTriggered: if (factorRow.stepping && Math.abs(factorRow.value - factorRow.pending) > 0.001) factorRow.stepping = false
  }

  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "slider"
  function testTarget() { return factorSlider }
  function testValue() { return factorRow.shown }
  function testRange() { return { from: factorSlider.minimum, to: factorSlider.maximum, step: factorSlider.step } }
  function testState() { return { stepping: factorRow.stepping, pending: factorRow.pending, adjusting: factorSlider.adjusting } }

  navKeys: [{ key: "\u2190\u2192", label: "Adjust" }]

  // One door for the keys and the slider: an optimistic value the drag did not
  // take part in is the bug this exists to fix.
  function commit(next) {
    var wanted = Math.max(factorRow.minimum, Math.min(factorRow.maximum, Math.round(next * 20) / 20))
    if (Math.abs(wanted - factorRow.effective) < 0.001) return
    factorRow.pending = wanted
    factorRow.low = Math.min(factorRow.stepping ? factorRow.low : factorRow.value, factorRow.value, wanted)
    factorRow.high = Math.max(factorRow.stepping ? factorRow.high : factorRow.value, factorRow.value, wanted)
    factorRow.stepping = true
    settle.restart()
    factorRow.committed(wanted.toFixed(2))
  }

  onNavStep: function(delta) {
    factorRow.commit(factorRow.effective + delta * 0.05)
  }

  Row {
    width: parent.width
    spacing: Style.space(10)

    PanelSlider {
      id: factorSlider
      width: parent.width - factorReadout.width - Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      minimum: factorRow.minimum
      maximum: factorRow.maximum
      step: 0.05
      value: Math.max(factorRow.minimum, Math.min(factorRow.maximum, factorRow.effective))
      enabled: factorRow.enabled
      wheelCommitDelay: 400
      onReleased: function(v) { factorRow.commit(v) }
    }

    Text {
      id: factorReadout
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(76)
      horizontalAlignment: Text.AlignRight
      text: "×" + factorRow.shown.toFixed(2)
      color: Local.Palette.muted
      font.family: Local.Palette.fontFamily
      font.pixelSize: Style.font.caption
    }
  }
}
