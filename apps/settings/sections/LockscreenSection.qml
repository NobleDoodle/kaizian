import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../ui" as Ui

// Lockscreen Settings: everything Kaizian's lock screen can be set to, on one page.
// The lock screen is its own plugin (org.kaizian.lockscreen) and keeps its settings
// on its own shell.json entry; this page reads them through its IPC target and hands
// every change back the same way (lib/lockscreen.sh), so the page and the lock
// screen's own explorer always show the same thing. Browsing designs with live
// previews, the visual designer, the code editor and the boot screen designs open
// in the explorer, which is where they are drawn.
Ui.SectionBody {
  id: page
  property var app: null

  property var st: ({ available: true, status: {}, designs: [], monitors: [], favorites: [] })
  property bool loaded: false
  readonly property var status: st.status || ({})
  readonly property bool available: st.available !== false

  readonly property string designId: String(status.design || "")
  readonly property var current: {
    var list = st.designs || []
    for (var i = 0; i < list.length; i++) if (list[i].id === designId) return list[i]
    return { id: designId, name: designId, description: "" }
  }
  readonly property bool favorite: (st.favorites || []).indexOf(designId) !== -1
  readonly property var fields: status.fieldItems || ({})

  Component.onCompleted: reload()

  function reload() { if (!readProc.running) readProc.running = true }

  // One call into the lock screen, then a fresh read. A change shows at once on
  // the lock screen; the page catches up when the read comes back.
  function call(fn, args) {
    var argv = ["bash", page.app.helperPath, "lockscreen", "call", fn].concat((args || []).map(String))
    callProc.queue = callProc.queue.concat([argv])
    callProc.next()
  }

  Process {
    id: readProc
    command: ["bash", page.app.helperPath, "lockscreen", "state"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { page.st = JSON.parse(text) } catch (e) { page.st = { available: false } }
        page.loaded = true
      }
    }
  }

  Process {
    id: callProc
    property var queue: []
    function next() {
      if (callProc.running || callProc.queue.length === 0) return
      callProc.command = callProc.queue[0]
      callProc.queue = callProc.queue.slice(1)
      callProc.running = true
    }
    onExited: {
      if (callProc.queue.length > 0) callProc.next()
      else refreshTimer.restart()
    }
  }

  // The lock screen writes its entry, then the shell reloads it; reading a beat
  // later shows the change rather than the value just before it.
  Timer { id: refreshTimer; interval: 350; onTriggered: page.reload() }

  readonly property var onOff: [{ value: "on", label: "On" }, { value: "off", label: "Off" }]

  Ui.SettingGroup {
    title: "Lock screen"
    note: "Lockscreen Settings is not running, so the lock screen cannot be set from here. Run omarchy restart shell, then open this page again."
    visible: page.loaded && !page.available
  }

  Ui.SettingGroup {
    title: "Design"
    visible: page.available

    Ui.PickerRow {
      label: "Design"
      description: page.current.description || ""
      searchable: true
      value: page.designId
      options: (page.st.designs || []).map(function(d) { return { value: d.id, label: d.name } })
      onPicked: function(id) { page.call("setDesign", [id]) }
    }

    Ui.ActionRow {
      label: "Preview"
      description: "The design full screen. Type to try it; Esc closes the preview."
      buttonText: "Preview"
      onTriggered: page.call("previewDesign", [page.designId])
    }

    Ui.SwitchRow {
      label: "Favorite"
      description: "Favorites are listed first in the explorer, and are the designs that take turns."
      checked: page.favorite
      onRequested: page.call("toggleFavorite", [page.designId])
    }

    Ui.SwitchRow {
      label: "Design follows the theme"
      description: page.st.followTheme ? "Each theme remembers its own design and switches with it."
                                       : "The same design shows whichever theme is active."
      checked: page.st.followTheme === true
      onRequested: function(next) { page.call("setFollowTheme", [next ? "on" : "off"]) }
    }

    Ui.ChoiceRow {
      label: "Rotate designs"
      description: page.st.rotateDesigns === "off" || !page.st.rotateDesigns ? "The same design every time."
        : (page.st.favorites || []).length < 2 ? "Star at least two designs as favorites and they take turns."
        : "Your favorites take turns."
      value: page.st.rotateDesigns || "off"
      options: [{ value: "off", label: "Off" }, { value: "lock", label: "Every lock" }, { value: "day", label: "Every day" }]
      onPicked: function(v) { page.call("setRotateDesigns", [v]) }
    }

    Ui.ActionRow {
      label: "Lock now"
      description: "Lock the screen with this design."
      buttonText: "Lock"
      onTriggered: page.call("lock")
    }
  }

  Ui.SettingGroup {
    title: "Browse and create"
    visible: page.available

    Ui.ActionRow {
      label: "Browse designs"
      description: "Every design with a live preview, by style, animation, season and favorites."
      buttonText: "Open"
      onTriggered: page.call("exploreFull")
    }

    Ui.ActionRow {
      label: "Side panel"
      description: "The quick picker: the design in use drawn live, and the list under it."
      buttonText: "Open"
      onTriggered: page.call("explorePanel")
    }

    Ui.ActionRow {
      label: "Visual designer"
      description: "Lay out a lock screen of your own, or edit one you made there."
      buttonText: "Design"
      onTriggered: page.call("openDesigner")
    }

    Ui.ActionRow {
      label: "Code editor"
      description: "Copy the current design into ~/.config/omarchy/lock-designs and edit its QML, with a live preview."
      buttonText: "Edit code"
      onTriggered: page.call("customize", [page.designId])
    }

    Ui.ActionRow {
      label: "Clip design"
      description: "A design made from a video of your own, played as you unlock."
      buttonText: "Choose video"
      onTriggered: page.call("newClipDesign")
    }
  }

  Ui.SettingGroup {
    title: "Unlock"
    visible: page.available

    Ui.ChoiceRow {
      label: "Animation"
      description: "How the lock screen leaves when you unlock."
      value: page.status.unlockAnimated ? String(page.status.unlock || "none") : "none"
      options: [{ value: "none", label: "None" }, { value: "fade", label: "Fade" },
                { value: "zoom", label: "Zoom" }, { value: "rise", label: "Rise" }]
      onPicked: function(v) { page.call("setUnlockAnimation", [v]) }
    }

    Ui.NumberRow {
      label: "Length"
      description: "The lock screen is held for the whole animation, so keep it short."
      visible: page.status.unlockAnimated === true
      value: Number(page.status.unlockMs || 400)
      from: 100
      to: 2000
      step: 100
      suffix: " ms"
      onCommitted: function(v) { page.call("setUnlockDuration", [v]) }
    }
  }

  Ui.SettingGroup {
    title: "Look"
    visible: page.available

    Ui.ChoiceRow {
      label: "Clock"
      value: page.st.clock === "12" ? "12" : "24"
      options: [{ value: "12", label: "12-hour" }, { value: "24", label: "24-hour" }]
      onPicked: function(v) { page.call("setClockFormat", [v]) }
    }

    Ui.ChoiceRow {
      label: "Wallpaper blur"
      description: "Designs drawn over a solid color or their own art are not affected."
      value: String(page.status.wallpaperBlur || "design")
      options: [{ value: "design", label: "Design" }, { value: "sharp", label: "Sharp" },
                { value: "soft", label: "Soft" }, { value: "heavy", label: "Heavy" }]
      onPicked: function(v) { page.call("setWallpaperBlur", [v]) }
    }

    Ui.ChoiceRow {
      label: "Wallpaper dim"
      value: String(page.status.wallpaperDim || "design")
      options: [{ value: "design", label: "Design" }, { value: "lighter", label: "Lighter" },
                { value: "darker", label: "Darker" }]
      onPicked: function(v) { page.call("setWallpaperDim", [v]) }
    }

    Ui.ChoiceRow {
      label: "Size"
      description: "Draws the whole lock screen larger, so text, field and avatar grow together."
      value: String(Math.round(Number(page.status.uiScale || 1) * 100))
      options: [{ value: "100", label: "100%" }, { value: "125", label: "125%" }, { value: "150", label: "150%" }]
      onPicked: function(v) { page.call("setSize", [v]) }
    }

    Ui.ChoiceRow {
      label: "Reduce motion"
      description: page.status.reduceMotion === "off" || !page.status.reduceMotion
        ? "Animated designs move as they were made to."
        : "Designs hold still, changing only for what you type, a wrong password or the minute."
      value: String(page.status.reduceMotion || "off")
      options: [{ value: "off", label: "Off" }, { value: "on", label: "On" }, { value: "battery", label: "On battery" }]
      onPicked: function(v) { page.call("setReduceMotion", [v]) }
    }

    Ui.PickerRow {
      label: "Language"
      description: "The language of the lock screen and of its explorer."
      value: String(page.status.languageSetting || "auto")
      options: [{ value: "auto", label: "Automatic" }, { value: "en", label: "English" }, { value: "da", label: "Dansk" },
                { value: "de", label: "Deutsch" }, { value: "es", label: "Español" }, { value: "fr", label: "Français" },
                { value: "it", label: "Italiano" }, { value: "nl", label: "Nederlands" }, { value: "nb", label: "Norsk" },
                { value: "pl", label: "Polski" }, { value: "pt", label: "Português" }, { value: "sv", label: "Svenska" },
                { value: "ko", label: "한국어" }]
      onPicked: function(v) { page.call("setLanguage", [v]) }
    }

    Ui.ActionRow {
      label: "Profile picture"
      description: page.st.avatar ? String(page.st.avatar) : "None: the designs that show you use your initial."
      buttonText: "Choose"
      onTriggered: page.call("pickAvatar")
    }

    Ui.ActionRow {
      label: "Remove profile picture"
      description: "Back to your initial."
      visible: !!page.st.avatar
      buttonText: "Remove"
      onTriggered: page.call("clearAvatar")
    }

    Ui.TextRow {
      label: "Owner message"
      description: "Shown in the bottom left corner of every design, for whoever finds the computer."
      value: String(page.st.ownerMessage || "")
      placeholder: "If found, call ..."
      onCommitted: function(v) { page.call("setOwnerMessage", [v]) }
    }
  }

  Ui.SettingGroup {
    title: "Password field"
    visible: page.available

    Ui.SwitchRow {
      label: "Keyboard layout"
      description: "The layout code, such as DE, shown when it is not US or when you have more than one. Click it to switch."
      checked: page.fields.layout !== false
      onRequested: function(next) { page.call("setFieldItem", ["layout", next ? "show" : "hide"]) }
    }

    Ui.SwitchRow {
      label: "Caps lock warning"
      description: "A CAPS badge while caps lock is on."
      checked: page.fields.caps !== false
      onRequested: function(next) { page.call("setFieldItem", ["caps", next ? "show" : "hide"]) }
    }

    Ui.SwitchRow {
      label: "Show password button"
      description: "The eye that shows what you typed. Ctrl+E does the same either way."
      checked: page.fields.reveal !== false
      onRequested: function(next) { page.call("setFieldItem", ["reveal", next ? "show" : "hide"]) }
    }

    Ui.SwitchRow {
      label: "Sign-in icons"
      description: "The fingerprint, face and security key icons in the field."
      checked: page.fields.icons !== false
      onRequested: function(next) { page.call("setFieldItem", ["icons", next ? "show" : "hide"]) }
    }
  }

  Ui.SettingGroup {
    title: "Screen and power"
    visible: page.available

    Ui.SwitchRow {
      label: "Keep the display on"
      description: page.status.keepDisplayOn ? "The lock screen stays lit for the whole lock: video designs keep playing."
                                             : "The lock screen stays lit, then the display powers down."
      checked: page.status.keepDisplayOn === true
      onRequested: function(next) { page.call("setKeepDisplayOn", [next ? "on" : "off"]) }
    }

    Ui.NumberRow {
      label: "Blank the display after"
      visible: page.status.keepDisplayOn !== true
      value: Math.round(Number(page.status.blankMs || 5000) / 1000)
      from: 1
      to: 600
      step: 5
      suffix: " s"
      onCommitted: function(v) { page.call("setBlankDelay", [Math.max(1, v) * 1000]) }
    }

    Ui.NumberRow {
      label: "Ignore keys after waking"
      description: "Keys only wake the screen, without typing, until the panel has had this long to light up."
      value: Number(page.status.wakeGraceMs !== undefined ? page.status.wakeGraceMs : 1000)
      from: 0
      to: 5000
      step: 250
      suffix: " ms"
      onCommitted: function(v) { page.call("setWakeGrace", [v]) }
    }

    Ui.SwitchRow {
      label: "Power buttons"
      description: "Sleep, restart and shut down in the corner. Each asks once more before it happens."
      checked: page.status.powerActions === true
      onRequested: function(next) { page.call("setPowerActions", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Media controls"
      description: "While something plays, its title sits at the top with previous, play or pause, and next."
      checked: page.status.mediaControls === true
      onRequested: function(next) { page.call("setMediaControls", [next ? "on" : "off"]) }
    }

    Ui.PickerRow {
      label: "Sign-in screen"
      description: "The monitor that shows the password field; the others show the clock."
      visible: (page.st.monitors || []).length > 1
      value: String(page.st.inputMonitor || "all")
      options: [{ value: "all", label: "Every monitor" }].concat((page.st.monitors || []).map(function(m) {
        return { value: m.name, label: m.name + " (" + m.width + "×" + m.height + ")" }
      }))
      onPicked: function(v) { page.call("setInputMonitor", [v]) }
    }
  }

  Ui.SettingGroup {
    title: "Sign-in and security"
    visible: page.available

    Ui.SwitchRow {
      label: "Report failed attempts"
      description: "After you unlock, a notification says if somebody got it wrong while you were away."
      checked: page.status.awayReport === true
      onRequested: function(next) { page.call("setAwayReport", [next ? "on" : "off"]) }
    }

    Ui.ChoiceRow {
      label: "Face unlock starts"
      description: "When the camera looks. Enter on an empty field or the face button work in every mode."
      visible: page.status.faceConfigured === true
      value: String(page.status.faceStart || "wake")
      options: [{ value: "wake", label: "On wake" }, { value: "always", label: "Always" }, { value: "off", label: "On request" }]
      onPicked: function(v) { page.call("setFaceStart", [v]) }
    }

    Ui.SwitchRow {
      label: "Fingerprint on a dark screen"
      description: "The reader keeps listening while the display is off, so a touch unlocks a dark screen."
      visible: page.status.fingerprintConfigured === true
      checked: page.status.fingerprintInDark === true
      onRequested: function(next) { page.call("setFingerprintInDark", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Lock when the key is removed"
      description: "Removing the security key locks the screen."
      visible: page.status.fido2Configured === true
      checked: page.st.lockOnKeyRemoval === true
      onRequested: function(next) { page.call("setLockOnKeyRemoval", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Wake when the key is inserted"
      description: "Inserting the security key lights a dark lock screen, ready for a touch."
      visible: page.status.fido2Configured === true
      checked: page.st.wakeOnKeyInsert === true
      onRequested: function(next) { page.call("setWakeOnKeyInsert", [next ? "on" : "off"]) }
    }
  }

  Ui.SettingGroup {
    title: "Boot screen"
    note: "The disk unlock screen at startup. Changing it rebuilds the initramfs after a password prompt."
    visible: page.available

    Ui.ChoiceRow {
      label: "Boot screen"
      description: page.status.bootApplying ? "Rebuilding the boot image..."
        : String(page.status.boot || "stock") === "stock" ? "Kaizian's own boot screen."
        : String(page.status.boot) === "follow" ? "Matches the lock screen design, when it has a boot twin."
        : "A design picked in the explorer."
      value: ["stock", "follow"].indexOf(String(page.status.boot || "stock")) !== -1 ? String(page.status.boot || "stock") : "other"
      options: [{ value: "stock", label: "Kaizian" }, { value: "follow", label: "Follow the lock screen" },
                { value: "other", label: "Other..." }]
      onPicked: function(v) {
        if (v === "other") page.call("exploreTab", ["boot"])
        else page.call("setBoot", [v])
      }
    }

    Ui.ChoiceRow {
      label: "Restart and shutdown"
      value: String(page.st.bootShutdown || "design")
      options: [{ value: "design", label: "Boot design" }, { value: "plain", label: "Plain" }]
      onPicked: function(v) { page.call("setBootShutdown", [v]) }
    }

    Ui.ChoiceRow {
      label: "Clock on the boot screen"
      description: "A snapshot boot screen's clock is frozen at the moment it was taken."
      value: String(page.st.bootClock || "show")
      options: [{ value: "show", label: "Show" }, { value: "hide", label: "Hide" }]
      onPicked: function(v) { page.call("setBootClock", [v]) }
    }

    Ui.ActionRow {
      label: "Boot screen designs"
      description: "Snapshots, video boot screens and boot layouts of your own."
      buttonText: "Open"
      onTriggered: page.call("exploreTab", ["boot"])
    }
  }

  Ui.SettingGroup {
    title: "Explorer"
    visible: page.available

    Ui.ChoiceRow {
      label: "Opens as"
      description: "What omarchy-shell lock explore opens first."
      value: page.st.openAs === "full" ? "full" : "panel"
      options: [{ value: "panel", label: "Side panel" }, { value: "full", label: "Full explorer" }]
      onPicked: function(v) { page.call("setOpenAs", [v]) }
    }

    Ui.SwitchRow {
      label: "Bar icon"
      description: "A lock in the bar. A click opens the explorer."
      checked: page.st.barIcon === true
      onRequested: function(next) { page.call("setBarIcon", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Menu and launcher entries"
      description: "Lockscreen Settings in the app launcher and under Style in the Kaizian menu."
      checked: page.st.menuEntry === true
      onRequested: function(next) { page.call("setMenuEntry", [next ? "on" : "off"]) }
    }

    Ui.ActionRow {
      label: "Side panel tour"
      description: "The three hints from the first time the side panel opened."
      buttonText: "Show"
      onTriggered: page.call("tour")
    }

    Ui.ActionRow {
      label: "More settings"
      description: "Clip speed, the unlock clip, video wallpapers and the install check."
      buttonText: "Open"
      onTriggered: page.call("exploreTab", ["settings"])
    }
  }
}
