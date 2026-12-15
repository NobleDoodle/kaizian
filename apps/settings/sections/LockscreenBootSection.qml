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

  Ui.SettingGroup {
    title: "Lock screen"
    note: "Lockscreen Settings is not running, so the lock screen cannot be set from here. Run kaizian restart shell, then open this page again."
    visible: page.loaded && !page.available
  }

  Ui.SettingGroup {
    title: "Boot screen"
    note: "The disk unlock screen at startup. Changing it asks for your password, then rebuilds the boot image (about a minute)."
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
        if (v === "other") page.app.lockscreenCall("exploreTab", ["boot"])
        else page.app.lockscreenCall("useBoot", [v])
      }
    }

    Ui.ChoiceRow {
      label: "Restart and shutdown"
      value: String(page.st.bootShutdown || "design")
      options: [{ value: "design", label: "Boot design" }, { value: "plain", label: "Plain" }]
      onPicked: function(v) { page.app.lockscreenCall("setBootShutdown", [v]) }
    }

    Ui.ChoiceRow {
      label: "Clock on the boot screen"
      description: "A snapshot boot screen's clock is frozen at the moment it was taken."
      value: String(page.st.bootClock || "show")
      options: [{ value: "show", label: "Show" }, { value: "hide", label: "Hide" }]
      onPicked: function(v) { page.app.lockscreenCall("setBootClock", [v]) }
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
