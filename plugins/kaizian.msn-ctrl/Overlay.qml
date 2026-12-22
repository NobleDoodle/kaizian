import QtQuick
import Quickshell

// The overlay of kaizian.msn-ctrl. The shell loads one overlay per plugin and
// hands it `shell` and `manifest`, so the overview and the Alt-Tab switcher
// are both children of this item. Its IPC: `open`, `toggle`, `close`,
// `status` and `interactionGeometry` for the overview; `advance`, `move`,
// `commit`, `cancel`, `switcherStatus` and `switcherGeometry` for the
// switcher. Only one surface is ever open: every opening path closes the
// other first, and `close` (also the shell's hide) dismisses both.
Item {
  id: root

  property string kaizianPath: Quickshell.env("KAIZIAN_PATH")
  property var shell: null
  property var manifest: null
  readonly property bool opened: overviewSurface.opened || switcherSurface.opened

  // Child references for diagnostics and for the runtime smoke, which drives
  // surface state directly instead of through the host loader.
  readonly property var overview: overviewSurface
  readonly property var switcher: switcherSurface

  Overview {
    id: overviewSurface
    shell: root.shell
    manifest: root.manifest
  }

  WindowSwitcher {
    id: switcherSurface
    kaizianPath: root.kaizianPath
    shell: root.shell
    manifest: root.manifest
  }

  function open(argument) {
    if (switcherSurface.opened) switcherSurface.cancel()
    return overviewSurface.open(argument)
  }

  function toggle(argument) {
    if (switcherSurface.opened) switcherSurface.cancel()
    return overviewSurface.toggle(argument)
  }

  function close() {
    overviewSurface.close()
    switcherSurface.cancel()
  }

  // Three-finger swipe down: go to the space the overview is showing, like
  // Enter with nothing selected. With no overview up it does what hiding does,
  // so a swipe on the bare desktop never switches workspace.
  function activateDisplayed(argument) {
    if (overviewSurface.opened && !overviewSurface.closing) {
      switcherSurface.cancel()
      overviewSurface.activateWorkspace()
      return "activated"
    }
    close()
    return "closed"
  }

  function status(argument) {
    return overviewSurface.status(argument)
  }

  function interactionGeometry(argument) {
    return overviewSurface.interactionGeometry(argument)
  }

  function advance(delta) {
    if (overviewSurface.opened) overviewSurface.close()
    return switcherSurface.advance(delta)
  }

  // Up and Down in the switcher's grid: "-1" for the row above, "1" below.
  function move(direction) {
    return switcherSurface.moveRow(direction)
  }

  function commit(argument) {
    switcherSurface.commit(argument)
  }

  function cancel(argument) {
    switcherSurface.cancel()
  }

  function switcherStatus(argument) {
    return switcherSurface.status(argument)
  }

  function switcherGeometry(argument) {
    return switcherSurface.geometry(argument)
  }
}
