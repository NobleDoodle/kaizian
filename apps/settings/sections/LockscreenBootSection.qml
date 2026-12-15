import QtQuick
import "../ui" as Ui

// Lockscreen > Boot & Explorer: initramfs/Plymouth boot screen design and
// explorer bar/menu/tour integration settings.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var st: page.app && page.app.lockscreenState ? page.app.lockscreenState : ({})
  readonly property bool loaded: !!(page.app && page.app.lockscreenLoaded)
  readonly property bool available: st.available !== false
  readonly property var status: st.status || ({})

  // A boot screen change, as the lock screen's shell reports it (Service.qml
  // bootPhase): under way, or how the last one ended. An outcome stays on the
  // page for ten minutes; after that the row's own description says enough.
  readonly property string phase: String(page.status.bootPhase || (page.status.bootApplying ? "applying" : ""))
  readonly property bool busy: page.app ? page.app.lockscreenBootBusy : false
  readonly property bool recent: Date.now() - Number(page.status.bootPhaseAt || 0) < 600000
  readonly property bool showPhase: page.busy || ((page.phase === "done" || page.phase === "failed") && page.recent)

  function designName(id) {
    var list = Array.isArray(page.st.designs) ? page.st.designs : []
    for (var i = 0; i < list.length; i++)
      if (list[i] && String(list[i].id) === id && list[i].name) return String(list[i].name)
    return id
  }
  // What a boot target is, in words: "snapshot:aurora" is a snapshot of Aurora.
  function targetName(t) {
    t = String(t || "")
    if (t === "" || t === "stock") return "Kaizian's own boot screen"
    if (t === "theme") return "The theme's boot screen"
    if (t.indexOf("snapshot:") === 0) return "A snapshot of " + page.designName(t.substring(9))
    if (t.indexOf("video:") === 0) return "The clip " + t.substring(6)
    if (t.indexOf("custom:") === 0) return "The boot layout " + t.substring(7)
    return page.designName(t)
  }
  readonly property string targetText: page.targetName(page.status.bootPhaseTarget)

  Ui.SettingGroup {
    title: "Lock screen"
    note: "Lockscreen Settings is not running, so the lock screen cannot be set from here. Run kaizian restart shell, then open this page again."
    visible: page.loaded && !page.available
  }

  Ui.SettingGroup {
    title: "Boot screen"
    note: "The disk unlock screen at startup. Changing it asks for your password, then rebuilds the boot image (about a minute)."
    visible: page.available

    // Where a change is: Settings asks the lock screen once a second while
    // one runs (SettingsWindow lockscreenBootBusy).
    Ui.NoticeRow {
      visible: page.showPhase
      urgent: page.phase === "failed"
      glyph: page.phase === "failed" ? "\uf071" : page.phase === "done" ? "\uf00c" : "\uf110"
      label: page.phase === "snapshot" ? "Taking a snapshot of the lock screen design..."
        : page.phase === "preparing" ? "Preparing the boot screen..."
        : page.phase === "password" ? "Waiting for your password..."
        : page.phase === "applying" ? "Applying: rebuilding the boot image..."
        : page.phase === "done" ? "Boot screen applied"
        : "The boot screen was not changed"
      description: page.phase === "snapshot" ? "The boot screen is drawn from it. Then your password is asked for."
        : page.phase === "preparing" ? page.targetText + "."
        : page.phase === "password" ? page.targetText + ". Enter your password in the dialog to apply it."
        : page.phase === "applying" ? page.targetText + ". This can take about a minute."
        : page.phase === "done" ? page.targetText + " is the boot screen now. You see it at the next startup."
        : String(page.status.bootPhaseError || "It stopped without saying why.")
      // A choice that failed is still the recorded one, so picking it again
      // in the row does nothing: this applies it once more.
      actionText: page.phase === "failed" && ["rotate", ""].indexOf(String(page.status.boot || "")) === -1 ? "Try again" : ""
      onTriggered: page.app.lockscreenCall("useBoot", [String(page.status.boot)])
    }

    Ui.ChoiceRow {
      label: "Boot screen"
      enabled: !page.busy
      description: page.busy ? "Changing the boot screen..."
        : String(page.status.boot || "stock") === "stock" ? "Kaizian's own boot screen."
        : String(page.status.boot) === "follow" ? "Matches the lock screen design, when it has a boot twin."
        : "A design picked in the explorer."
      value: ["stock", "follow"].indexOf(String(page.status.boot || "stock")) !== -1 ? String(page.status.boot || "stock") : "other"
      options: [{ value: "stock", label: "Kaizian" }, { value: "follow", label: "Follow the lock screen" },
                { value: "other", label: "Other..." }]
      onPicked: function(v) {
        if (v === "other") page.app.lockscreenCall("exploreTab", ["boot"])
        else page.app.lockscreenCall("useBoot", [v])
      }
    }

    Ui.ChoiceRow {
      label: "Restart and shutdown"
      enabled: !page.busy
      value: String(page.st.bootShutdown || "design")
      options: [{ value: "design", label: "Boot design" }, { value: "plain", label: "Plain" }]
      onPicked: function(v) { page.app.lockscreenCall("setBootShutdown", [v]) }
    }

    Ui.ChoiceRow {
      label: "Clock on the boot screen"
      enabled: !page.busy
      description: "A snapshot boot screen's clock is frozen at the moment it was taken."
      value: String(page.st.bootClock || "show")
      options: [{ value: "show", label: "Show" }, { value: "hide", label: "Hide" }]
      onPicked: function(v) { page.app.lockscreenCall("setBootClock", [v]) }
    }

    // The shell keeps the boot screen in step with the desktop on its own,
    // each time behind a password prompt and a rebuild (Service.qml
    // maybeResyncBoot): this is the one switch for both triggers.
    Ui.SwitchRow {
      label: "Rebuild when the theme or wallpaper changes"
      description: "Redraws the boot screen in the new colors, and retakes a snapshot boot screen. Each time asks for your password."
      enabled: !page.busy
      checked: page.status.bootResync !== false
      onRequested: function(next) { page.app.lockscreenCall("setBootResync", [next ? "on" : "off"]) }
    }

    Ui.ActionRow {
      label: "Boot screen designs"
      description: "Snapshots, video boot screens and boot layouts of your own."
      buttonText: "Open"
      onTriggered: page.app.lockscreenCall("exploreTab", ["boot"])
    }
  }

  Ui.SettingGroup {
    title: "Explorer"
    visible: page.available

    Ui.ChoiceRow {
      label: "Opens as"
      description: "What opens first when you browse lock screen designs."
      value: page.st.openAs === "full" ? "full" : "panel"
      options: [{ value: "panel", label: "Side panel" }, { value: "full", label: "Full explorer" }]
      onPicked: function(v) { page.app.lockscreenCall("setOpenAs", [v]) }
    }

    Ui.SwitchRow {
      label: "Bar icon"
      description: "A lock in the bar. A click opens the explorer."
      checked: page.st.barIcon === true
      onRequested: function(next) { page.app.lockscreenCall("setBarIcon", [next ? "on" : "off"]) }
    }

    Ui.SwitchRow {
      label: "Menu and launcher entries"
      description: "Lockscreen Settings in the app launcher and under Style in the Kaizian menu."
      checked: page.st.menuEntry === true
      onRequested: function(next) { page.app.lockscreenCall("setMenuEntry", [next ? "on" : "off"]) }
    }

    Ui.ActionRow {
      label: "Side panel tour"
      description: "The three hints from the first time the side panel opened."
      buttonText: "Show"
      onTriggered: page.app.lockscreenCall("tour", [])
    }

    Ui.ActionRow {
      label: "More settings"
      description: "Clip speed, the unlock clip, video wallpapers and the install check."
      buttonText: "Open"
      onTriggered: page.app.lockscreenCall("exploreTab", ["settings"])
    }
  }
}
