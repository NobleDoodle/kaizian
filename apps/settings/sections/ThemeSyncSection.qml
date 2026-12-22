import QtQuick
import "../ui" as Ui

// Theme Sync: every option its bar panel had, here with the rest of the
// appearance. The service (kaizian-theme-sync) does the work; `themesync` in
// omacontrol reads what it keeps and calls it the way the panel did.
//
// A sync takes a few seconds after the switch that starts it, and rewrites
// the files this reads, so the page reads them again every few seconds while
// it is on screen rather than once after the click.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var sync: app.themeSync || ({})
  readonly property bool installed: sync.installed === true
  readonly property var settings: sync.settings || ({})
  readonly property var frameworks: settings.frameworks || ({})
  readonly property var status: sync.status || ({})
  readonly property var icons: sync.icons || ({})
  readonly property string iconSet: String(icons.icon_set || "reversal")
  readonly property bool iconsOn: frameworkOn("icons")
  readonly property var staleApps: Array.isArray(status.staleApps) ? status.staleApps : []

  Timer {
    interval: 3000
    running: page.app.shown
    repeat: true
    triggeredOnStart: true
    onTriggered: page.app.pollThemeSync()
  }

  // The settings file's name for a framework, and the status file's.
  function settingKey(target) {
    return { "qt-kde": "qtKde", "dark-reader": "darkReader" }[target] || target
  }
  function statusKey(target) {
    return { "qt-kde": "qtKde", "dark-reader": "darkReader", "pear": "pearDesktop" }[target] || target
  }
  function frameworkOn(target) {
    if (target === "qt-kde") return !page.sync.qtLocked && page.frameworks.qtKde === true
    return page.frameworks[settingKey(target)] !== false
  }
  function frameworkState(target) {
    var value = String(page.status[statusKey(target)] || "")
    return {
      "synchronized": "Synchronized",
      "not-installed": "Not installed here",
      "disabled": "Off",
      "deferred": "Waits for open KDE apps to close",
      "failed": "The last sync failed",
      "missing": "Its icon set is missing"
    }[value] || (value === "" ? "" : value)
  }
  function setFramework(target, on) {
    page.app.run(["themesync", "framework", target, on ? "on" : "off"])
  }
  function when(stamp) {
    if (!stamp) return "never"
    var date = typeof stamp === "number" ? new Date(stamp * 1000) : new Date(String(stamp))
    return isNaN(date.getTime()) ? String(stamp) : date.toLocaleString(Qt.locale(), "d MMM, h:mm ap")
  }

  readonly property var frameworkRows: [
    { target: "gtk", label: "GTK and GNOME apps", description: "Colors, the dark or light scheme, and GTK 4 and libadwaita." },
    { target: "qt-kde", label: "Qt and KDE apps",
      description: page.sync.qtLocked ? "Kaizian colors Qt apps itself, so this stays off." : "kdeglobals and a color scheme for KDE apps." },
    { target: "dark-reader", label: "Dark Reader", description: "Web pages in the theme's colors, in browsers that have the extension." },
    { target: "browsers", label: "Additional browsers", description: "Firefox, Zen, LibreWolf, Floorp, Waterfox and Vivaldi themselves." },
    { target: "flatpak", label: "Flatpak apps", description: "The same GTK colors, for apps in their sandbox." },
    { target: "thunderbird", label: "Thunderbird", description: "Its window and message list." },
    { target: "vesktop", label: "Vesktop (Discord)", description: "Follows live, without a restart." },
    { target: "pear", label: "Pear Desktop (YouTube Music)", description: "Its stylesheet." },
    { target: "icons", label: "Icons", description: "One icon set for every theme, with folders in its color. Chosen on the Icons page." }
  ]

  Ui.SettingGroup {
    title: "Theme Sync"
    note: page.installed
      ? "Carries your Kaizian theme into the apps that do not follow it by themselves."
      : "Theme Sync's service is missing."

    Ui.NoticeRow {
      visible: !page.installed
      urgent: true
      label: "Theme Sync's service is missing"
      description: "It is part of Kaizian; reinstalling the system's packages puts it back."
    }

    Ui.FactGrid {
      visible: page.installed
      columns: 4
      layout: [
        { key: "service", label: "Service" },
        { key: "theme", label: "Theme" },
        { key: "synced", label: "Last synchronized", span: 2 }
      ]
      values: ({
        service: (page.sync.version ? "kaizian-theme-sync " + page.sync.version : "kaizian-theme-sync")
          + (page.sync.service ? ", running" : ", stopped"),
        theme: String(page.status.theme || "unknown"),
        synced: page.when(page.status.lastSync)
      })
    }

    Ui.ActionRow {
      visible: page.installed
      label: "Synchronize everything again"
      description: "For an app that missed a theme change."
      buttonText: "Synchronize"
      onTriggered: page.app.run(["themesync", "refresh", "all"])
    }
  }

  Ui.SettingGroup {
    title: "Apps that follow your theme"
    visible: page.installed

    Repeater {
      model: page.frameworkRows
      delegate: Ui.SwitchRow {
        required property var modelData
        label: modelData.label
        description: modelData.description
          + (page.frameworkState(modelData.target) !== "" ? "  " + page.frameworkState(modelData.target) + "." : "")
        enabled: !(modelData.target === "qt-kde" && page.sync.qtLocked)
        checked: page.frameworkOn(modelData.target)
        onRequested: function(next) { page.setFramework(modelData.target, next) }
      }
    }
  }

  Ui.SettingGroup {
    title: "After a theme change"
    visible: page.installed

    Ui.SwitchRow {
      label: "Offer to restart apps"
      description: "Some apps only take a new theme when they start. Lists them after a theme change, to restart in one go."
      checked: page.settings.restartMode === "confirm" || page.settings.restartMode === "force"
      onRequested: function(next) { page.app.run(["themesync", "restart-mode", next ? "confirm" : "off"]) }
    }

    Ui.NoticeRow {
      visible: page.staleApps.length > 0
      label: page.staleApps.length === 1 ? "One app still shows the old theme" : page.staleApps.length + " apps still show the old theme"
      description: page.staleApps.join(", ")
      actionText: "Restart them..."
      dismissable: true
      onTriggered: page.app.askConfirm(
        "Close and reopen " + page.staleApps.join(", ") + "? Anything unsaved in them is lost.",
        "Restart", function() { page.app.run(["themesync", "restart-stale"]) })
      onDismissed: page.app.run(["themesync", "dismiss-stale"])
    }
  }
}
