import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
Ui.SectionBody {
  id: page
  property var app: null

  Ui.SettingGroup {
    title: "Timeouts"

    Ui.MinutesRow {
      label: "Screensaver after"
      seconds: page.app.idleState.screensaver !== undefined ? Number(page.app.idleState.screensaver) : 150
      onCommitted: function(mins) { page.app.set("idle-screensaver", mins * 60) }
      changed: page.app.isChanged("idle-screensaver")
      onResetRequested: page.app.resetSetting("idle-screensaver")
    }

    Ui.MinutesRow {
      label: "Lock after"
      seconds: page.app.idleState.lock !== undefined ? Number(page.app.idleState.lock) : 300
      onCommitted: function(mins) { page.app.set("idle-lock", mins * 60) }
      changed: page.app.isChanged("idle-lock")
      onResetRequested: page.app.resetSetting("idle-lock")
    }
  }
}
