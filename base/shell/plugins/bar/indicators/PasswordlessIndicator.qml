import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui

// An indicator, red while a passwordless grant is on, that asks
// statusCommand (exit 0: on) when the bar loads it and whenever
// kaizian.indicators is refreshed. No polling: the commands that turn the
// grant on or off refresh kaizian.indicators themselves.
BarIndicator {
  id: root

  required property var statusCommand
  property bool granted: false
  property bool refreshPending: false

  active: granted
  useActiveColor: true
  activeColor: Commons.Color.urgent
  revealWhenInactive: false

  function refresh() {
    if (!root.bar) return
    if (statusProc.running) {
      root.refreshPending = true
      return
    }
    root.refreshPending = false
    statusProc.running = true
  }

  onBarChanged: refresh()
  Component.onCompleted: refresh()

  Connections {
    target: root.indicatorHost
    ignoreUnknownSignals: true
    function onRefreshRequested() { root.refresh() }
  }

  Process {
    id: statusProc
    command: root.statusCommand
    onExited: function(exitCode, exitStatus) {
      root.granted = exitCode === 0 && exitStatus === 0
      if (root.refreshPending) Qt.callLater(root.refresh)
    }
  }
}
