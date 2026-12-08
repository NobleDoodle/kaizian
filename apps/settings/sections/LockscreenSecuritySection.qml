import QtQuick
import "../ui" as Ui

// Lockscreen > Screen & Security: display power behavior, media controls,
// multi-monitor input target, and biometric / FIDO2 sign-in security options.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var st: page.app && page.app.lockscreenState ? page.app.lockscreenState : ({})
  readonly property bool loaded: !!(page.app && page.app.lockscreenLoaded)
  readonly property bool available: st.available !== false
  readonly property var status: st.status || ({})

  Ui.SettingGroup {
    title: "Lock screen"
    note: "Lockscreen Settings is not running, so the lock screen cannot be set from here. Run kaizian restart shell, then open this page again."
    visible: page.loaded && !page.available
  }

  Ui.SettingGroup {
    title: "Screen and power"
    visible: page.available

    Ui.SwitchRow {
      label: "Keep the display on"
      description: page.status.keepDisplayOn ? "The lock screen stays lit for the whole lock: video designs keep playing."
                                             : "The lock screen stays lit, then the display powers down."
      checked: page.status.keepDisplayOn === true
      onRequested: function(next) { page.app.lockscreenCall("setKeepDisplayOn", [next ? "on" : "off"]) }
    }

    Ui.NumberRow {
      label: "Blank the display after"
      visible: page.status.keepDisplayOn !== true
      value: Math.round(Number(page.status.blankMs || 5000) / 1000)
      from: 1
      to: 600
      step: 5
      suffix: " s"
      onCommitted: function(v) { page.app.lockscreenCall("setBlankDelay", [Math.max(1, v) * 1000]) }
    }

    Ui.NumberRow {
      label: "Ignore keys after waking"
      description: "Keys only wake the screen, without typing, until the panel has had this long to light up."
      value: Number(page.status.wakeGraceMs !== undefined ? page.status.wakeGraceMs : 1000)
      from: 0
      to: 5000
      step: 250
      suffix: " ms"
      onCommitted: function(v) { page.app.lockscreenCall("setWakeGrace", [v]) }
    }

    Ui.SwitchRow {
      label: "Power buttons"
      description: "Sleep, restart and shut down in the corner. Each asks once more before it happens."
      checked: page.status.powerActions === true
      onRequested: function(next) { page.app.lockscreenCall("setPowerActions", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Media controls"
      description: "While something plays, its title sits at the top with previous, play or pause, and next."
      checked: page.status.mediaControls === true
      onRequested: function(next) { page.app.lockscreenCall("setMediaControls", [next ? "on" : "off"]) }
    }

    Ui.PickerRow {
      label: "Sign-in screen"
      description: "The monitor that shows the password field; the others show the clock."
      visible: (page.st.monitors || []).length > 1
      value: String(page.st.inputMonitor || "all")
      options: [{ value: "all", label: "Every monitor" }].concat((page.st.monitors || []).map(function(m) {
        return { value: m.name, label: m.name + " (" + m.width + "×" + m.height + ")" }
      }))
      onPicked: function(v) { page.app.lockscreenCall("setInputMonitor", [v]) }
    }
  }

  Ui.SettingGroup {
    title: "Sign-in and security"
    visible: page.available

    Ui.SwitchRow {
      label: "Report failed attempts"
      description: "After you unlock, a notification says if somebody got it wrong while you were away."
      checked: page.status.awayReport === true
      onRequested: function(next) { page.app.lockscreenCall("setAwayReport", [next ? "on" : "off"]) }
    }

    Ui.ChoiceRow {
      label: "Face unlock starts"
      description: "When the camera looks. Enter on an empty field or the face button work in every mode."
      visible: page.status.faceConfigured === true
      value: String(page.status.faceStart || "wake")
      options: [{ value: "wake", label: "On wake" }, { value: "always", label: "Always" }, { value: "off", label: "On request" }]
      onPicked: function(v) { page.app.lockscreenCall("setFaceStart", [v]) }
    }

    Ui.SwitchRow {
      label: "Fingerprint on a dark screen"
      description: "The reader keeps listening while the display is off, so a touch unlocks a dark screen."
      visible: page.status.fingerprintConfigured === true
      checked: page.status.fingerprintInDark === true
      onRequested: function(next) { page.app.lockscreenCall("setFingerprintInDark", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Lock when the key is removed"
      description: "Removing the security key locks the screen."
      visible: page.status.fido2Configured === true
      checked: page.st.lockOnKeyRemoval === true
      onRequested: function(next) { page.app.lockscreenCall("setLockOnKeyRemoval", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Wake when the key is inserted"
      description: "Inserting the security key lights a dark lock screen, ready for a touch."
      visible: page.status.fido2Configured === true
      checked: page.st.wakeOnKeyInsert === true
      onRequested: function(next) { page.app.lockscreenCall("setWakeOnKeyInsert", [next ? "on" : "off"]) }
    }
  }
}
