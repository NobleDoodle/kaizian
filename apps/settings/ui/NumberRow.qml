import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "." as Local

// A whole number on a slider, written only when the drag ends.
Local.SettingRow {
  id: numberRow
  property int value: 0
  property int from: 0
  property int to: 100
  property int step: 1
  property string suffix: ""
  signal committed(int next)

  // Keys step from where the last key left off, and so does the slider: a
  // write takes a refresh to come back, so what was asked for is what the row
  // shows until it does. Reading `value` in that window reads the number from
  // before the write, which springs the handle back for a moment.
  property int pending: value
  property bool stepping: false
  // What the state held when the write went out. Writes go out one at a time,
  // so an answer between that and what was asked for is an earlier step still
  // landing; only one outside it is the system disagreeing, and the row then
  // stops guessing rather than showing something that was refused.
  property int basis: value
  readonly property int effective: stepping ? pending : value
  readonly property int shown: numberSlider.adjusting ? Math.round(numberSlider.liveValue) : effective

  onValueChanged: {
    numberRow.trace("value")
    if (!stepping) return
    settle.restart()
    if (value === pending || value < Math.min(basis, pending) || value > Math.max(basis, pending)) stepping = false
  }
  onSteppingChanged: numberRow.trace("stepping")

  // With KAIZIAN_SETTINGS_TRACE set (the Settings walk), every turn of the row goes to the
  // log, so a slider that ends somewhere odd can be read back step by step.
  readonly property bool traced: (Quickshell.env("KAIZIAN_SETTINGS_TRACE") || "") !== ""
  function trace(what) {
    if (traced) console.info("numberrow", JSON.stringify({ t: Date.now() / 1000, label: String(numberRow.label), what: what,
      value: numberRow.value, pending: numberRow.pending, basis: numberRow.basis, stepping: numberRow.stepping }))
  }

  // A safety net under the rule above: once nothing has been written or read
  // back for 10 s, what the state says is the answer, whatever it is. (3 s was
  // shorter than a Hyprland setting's re-read on a slow machine: the handle
  // went back to where it started, then jumped to where it had been put.)
  Timer {
    id: settle
    interval: 10000
    onTriggered: if (numberRow.stepping && numberRow.value !== numberRow.pending) { numberRow.trace("settle"); numberRow.stepping = false }
  }

  // For the Settings walk (tests/walk/settings-walk.py): what to drive and how.
  readonly property string controlKind: "slider"
  function testTarget() { return numberSlider }
  function testValue() { return numberRow.shown }
  function testRange() { return { from: numberRow.from, to: numberRow.to, step: numberRow.step } }
  function testState() { return { stepping: numberRow.stepping, pending: numberRow.pending, adjusting: numberSlider.adjusting } }

  navKeys: [{ key: "\u2190\u2192", label: "Adjust" }]

  function commit(next) {
    // A drag lands between steps (Scrollback at 49943 on a 1000 step); the value
    // written is the step nearest to where it was let go.
    var step = Math.max(1, numberRow.step)
    var snapped = numberRow.from + Math.round((next - numberRow.from) / step) * step
    var wanted = Math.max(numberRow.from, Math.min(numberRow.to, Math.round(snapped)))
    if (wanted === numberRow.effective) return
    numberRow.pending = wanted
    numberRow.basis = numberRow.value
    numberRow.stepping = true
    settle.restart()
    numberRow.trace("commit")
    numberRow.committed(wanted)
  }

  onNavStep: function(delta) {
    numberRow.trace("key " + delta)
    numberRow.commit(numberRow.effective + delta * numberRow.step)
  }

  Row {
    width: parent.width
    spacing: Style.space(10)

    PanelSlider {
      id: numberSlider
      width: parent.width - readout.width - Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      integer: true
      step: numberRow.step
      minimum: numberRow.from
      maximum: numberRow.to
      value: numberRow.effective
      enabled: numberRow.enabled
      wheelCommitDelay: 400
      onReleased: function(v) { numberRow.commit(v) }
    }

    Text {
      id: readout
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(76)
      horizontalAlignment: Text.AlignRight
      text: numberRow.shown + (numberRow.suffix !== "" ? " " + numberRow.suffix : "")
      color: Local.Palette.muted
      font.family: Local.Palette.fontFamily
      font.pixelSize: Style.font.caption
    }
  }
}
