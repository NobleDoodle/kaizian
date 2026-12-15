import QtQuick
import qs.Commons
import qs.Ui
import "." as Local

// A duration stored in seconds but edited in whole minutes.
Local.SettingRow {
  id: minutesRow
  property int seconds: 0
  signal committed(int mins)

  readonly property int currentMinutes: Math.max(1, Math.round(seconds / 60))
  readonly property int shownMinutes: minutesSlider.adjusting ? Math.round(minutesSlider.liveValue) : effective

  // The slider runs 1..60 whole minutes, so a key press is a minute, and each
  // press builds on the last rather than on the value last read back — as does
  // a drag, which is what keeps the handle where it was put while the write
  // makes its way back through the state.
  property int pending: currentMinutes
  property bool stepping: false
  // Every value the row has been between since it started guessing: what the
  // state held then, and each step asked for since. Writes go out one at a
  // time, so an answer in that span is an earlier step still landing; only one
  // outside it is the system disagreeing, and the row then stops guessing
  // rather than showing something that was refused. (One bound taken from the
  // state at each step was not enough: a read could still be on its way for the
  // step before, and its answer then fell outside and put that step back on
  // screen although the newer one had been written.)
  property int low: currentMinutes
  property int high: currentMinutes
  readonly property int effective: stepping ? pending : currentMinutes

  onCurrentMinutesChanged: {
    if (!stepping) return
    settle.restart()
    if (currentMinutes === pending || currentMinutes < low || currentMinutes > high) stepping = false
  }

  // A safety net under the rule above: once nothing has been written or read
  // back for 10 s, what the state says is the answer, whatever it is. (3 s was
  // shorter than a Hyprland setting's re-read on a slow machine: the handle
  // went back to where it started, then jumped to where it had been put.)
  Timer {
    id: settle
    interval: 10000
    onTriggered: if (minutesRow.stepping && minutesRow.currentMinutes !== minutesRow.pending) minutesRow.stepping = false
  }

  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "slider"
  function testTarget() { return minutesSlider }
  function testValue() { return minutesRow.shownMinutes }
  function testRange() { return { from: 1, to: 60, step: 1 } }
  function testState() { return { stepping: minutesRow.stepping, pending: minutesRow.pending, adjusting: minutesSlider.adjusting } }

  navKeys: [{ key: "\u2190\u2192", label: "Adjust" }]

  function commit(next) {
    var wanted = Math.max(1, Math.min(60, Math.round(next)))
    if (wanted === minutesRow.effective) return
    minutesRow.pending = wanted
    minutesRow.low = Math.min(minutesRow.stepping ? minutesRow.low : minutesRow.currentMinutes, minutesRow.currentMinutes, wanted)
    minutesRow.high = Math.max(minutesRow.stepping ? minutesRow.high : minutesRow.currentMinutes, minutesRow.currentMinutes, wanted)
    minutesRow.stepping = true
    settle.restart()
    minutesRow.committed(wanted)
  }

  onNavStep: function(delta) {
    minutesRow.commit(minutesRow.effective + delta)
  }

  Row {
    width: parent.width
    spacing: Style.space(10)

    PanelSlider {
      id: minutesSlider
      width: parent.width - minutesReadout.width - Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      integer: true
      step: 1
      minimum: 1
      maximum: 60
      value: minutesRow.effective
      wheelCommitDelay: 400
      onReleased: function(v) { minutesRow.commit(v) }
    }

    Text {
      id: minutesReadout
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(76)
      horizontalAlignment: Text.AlignRight
      text: minutesRow.shownMinutes + (minutesRow.shownMinutes === 1 ? " min" : " mins")
      color: Local.Palette.muted
      font.family: Local.Palette.fontFamily
      font.pixelSize: Style.font.caption
    }
  }
}
