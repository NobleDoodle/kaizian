import QtQuick
import "../ui" as Ui

// Lockscreen > Look & Unlock: inline design preview plus clock, wallpaper blur/dim,
// scale, motion, avatar, unlock animation, and password field toggles.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var st: page.app && page.app.lockscreenState ? page.app.lockscreenState : ({})
  readonly property bool loaded: !!(page.app && page.app.lockscreenLoaded)
  readonly property bool available: st.available !== false
  readonly property var status: st.status || ({})
  readonly property var fields: status.fieldItems || ({})

  Ui.SettingGroup {
    title: "Lock screen"
    note: "Lockscreen Settings is not running, so the lock screen cannot be set from here. Run kaizian restart shell, then open this page again."
    visible: page.loaded && !page.available
  }

  Ui.SettingGroup {
    title: "Look"
    visible: page.available

    Ui.LockscreenPreview {
      app: page.app
      st: page.st
    }

    Ui.ChoiceRow {
      label: "Clock"
      value: page.st.clock === "12" ? "12" : "24"
      options: [{ value: "12", label: "12-hour" }, { value: "24", label: "24-hour" }]
      onPicked: function(v) { page.app.lockscreenCall("setClockFormat", [v]) }
    }

    Ui.ChoiceRow {
      label: "Wallpaper blur"
      description: "Designs drawn over a solid color or their own art are not affected."
      value: String(page.status.wallpaperBlur || "design")
      options: [{ value: "design", label: "Design" }, { value: "sharp", label: "Sharp" },
                { value: "soft", label: "Soft" }, { value: "heavy", label: "Heavy" }]
      onPicked: function(v) { page.app.lockscreenCall("setWallpaperBlur", [v]) }
    }

    Ui.ChoiceRow {
      label: "Wallpaper dim"
      value: String(page.status.wallpaperDim || "design")
      options: [{ value: "design", label: "Design" }, { value: "lighter", label: "Lighter" },
                { value: "darker", label: "Darker" }]
      onPicked: function(v) { page.app.lockscreenCall("setWallpaperDim", [v]) }
    }

    Ui.ChoiceRow {
      label: "Size"
      description: "Draws the whole lock screen larger, so text, field and avatar grow together."
      value: String(Math.round(Number(page.status.uiScale || 1) * 100))
      options: [{ value: "100", label: "100%" }, { value: "125", label: "125%" }, { value: "150", label: "150%" }]
      onPicked: function(v) { page.app.lockscreenCall("setSize", [v]) }
    }

    Ui.ChoiceRow {
      label: "Reduce motion"
      description: page.status.reduceMotion === "off" || !page.status.reduceMotion
        ? "Animated designs move as they were made to."
        : "Designs hold still, changing only for what you type, a wrong password or the minute."
      value: String(page.status.reduceMotion || "off")
      options: [{ value: "off", label: "Off" }, { value: "on", label: "On" }, { value: "battery", label: "On battery" }]
      onPicked: function(v) { page.app.lockscreenCall("setReduceMotion", [v]) }
    }

    Ui.ActionRow {
      label: "Profile picture"
      description: page.st.avatar ? String(page.st.avatar) : "None: the designs that show you use your initial."
      buttonText: "Choose"
      onTriggered: page.app.lockscreenCall("pickAvatar", [])
    }

    Ui.ActionRow {
      label: "Remove profile picture"
      description: "Back to your initial."
      visible: !!page.st.avatar
      buttonText: "Remove"
      onTriggered: page.app.lockscreenCall("clearAvatar", [])
    }

    Ui.TextRow {
      label: "Owner message"
      description: "Shown in the bottom left corner of every design, for whoever finds the computer."
      value: String(page.st.ownerMessage || "")
      placeholder: "If found, call ..."
      onCommitted: function(v) { page.app.lockscreenCall("setOwnerMessage", [v]) }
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
      onPicked: function(v) { page.app.lockscreenCall("setUnlockAnimation", [v]) }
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
      onCommitted: function(v) { page.app.lockscreenCall("setUnlockDuration", [v]) }
    }
  }

  Ui.SettingGroup {
    title: "Clips"
    visible: page.available

    Ui.ChoiceRow {
      label: "Clip speed"
      description: "How fast the clip designs and the unlock clip play."
      value: {
        var speeds = ["0.5", "0.75", "1", "1.25", "1.5", "2"]
        for (var i = 0; i < speeds.length; i++)
          if (Math.abs(Number(speeds[i]) - Number(page.st.clipSpeed || 1)) < 0.01) return speeds[i]
        return ""
      }
      options: ["0.5", "0.75", "1", "1.25", "1.5", "2"].map(function(v) { return { value: v, label: v + "x" } })
      onPicked: function(v) { page.app.lockscreenCall("setClipSpeed", [v]) }
    }

    Ui.SwitchRow {
      label: "Video ends as wallpaper"
      description: page.st.clipWallpaper === true
        ? "The desktop opens on the frame the clip stopped on."
        : "The desktop keeps its own wallpaper after a clip."
      checked: page.st.clipWallpaper === true
      onRequested: function(next) { page.app.lockscreenCall("setClipWallpaper", [next ? "on" : "off"]) }
    }

    Ui.ActionRow {
      label: "Unlock clip"
      description: page.st.sting ? String(page.st.sting) : "None: a video of your own, played as you unlock, whatever the design."
      buttonText: "Choose"
      onTriggered: page.app.lockscreenCall("pickSting", [])
    }

    Ui.ActionRow {
      label: "Remove unlock clip"
      visible: !!page.st.sting
      buttonText: "Remove"
      onTriggered: page.app.lockscreenCall("clearSting", [])
    }

    Ui.ActionRow {
      label: "Motion video"
      description: page.st.video ? String(page.st.video) : "None: the Motion design plays a video of your own behind the clock."
      buttonText: "Choose"
      onTriggered: page.app.lockscreenCall("pickVideo", [])
    }

    Ui.ActionRow {
      label: "Remove Motion video"
      visible: !!page.st.video
      buttonText: "Remove"
      onTriggered: page.app.lockscreenCall("clearVideo", [])
    }
  }

  Ui.SettingGroup {
    title: "Password field"
    visible: page.available

    Ui.SwitchRow {
      label: "Keyboard layout"
      description: "The layout code, such as DE, shown when it is not US or when you have more than one. Click it to switch."
      checked: page.fields.layout !== false
      onRequested: function(next) { page.app.lockscreenCall("setFieldItem", ["layout", next ? "show" : "hide"]) }
    }

    Ui.SwitchRow {
      label: "Caps lock warning"
      description: "A CAPS badge while caps lock is on."
      checked: page.fields.caps !== false
      onRequested: function(next) { page.app.lockscreenCall("setFieldItem", ["caps", next ? "show" : "hide"]) }
    }

    Ui.SwitchRow {
      label: "Show password button"
      description: "The eye that shows what you typed. Ctrl+E does the same either way."
      checked: page.fields.reveal !== false
      onRequested: function(next) { page.app.lockscreenCall("setFieldItem", ["reveal", next ? "show" : "hide"]) }
    }

    Ui.SwitchRow {
      label: "Sign-in icons"
      description: "The fingerprint and security key icons in the field."
      checked: page.fields.icons !== false
      onRequested: function(next) { page.app.lockscreenCall("setFieldItem", ["icons", next ? "show" : "hide"]) }
    }
  }
}
