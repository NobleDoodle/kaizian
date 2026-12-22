import QtQuick
import Quickshell
import Quickshell.Io

// kaizian-theme-bg-set's background change: the link moves and the
// background service shows the new still. One asked for while the startup
// reveal runs waits for it, so the reveal never fades into a background that
// changed under it.
Item {
  id: root

  property var intro: null
  readonly property var backgroundService: intro ? intro.backgroundService : null
  readonly property string backgroundLink: Quickshell.env("HOME") + "/.local/state/kaizian/current/background"

  // A selection made while the reveal runs.
  property string queuedPath: ""
  // The link's next target while an earlier ln still runs, so the link always
  // ends on the latest selection.
  property string pendingLink: ""

  // A theme switch waits while this is set (the shell IPC's themeIntroBusy).
  readonly property bool busy: !!intro && intro.revealing

  // The background the latest selection names, ahead of the background
  // service while it waits.
  function selected() {
    if (queuedPath) return queuedPath
    return backgroundService ? backgroundService.currentBackground : ""
  }

  function switchTo(path) {
    path = String(path || "").trim()
    if (!path || !intro || !backgroundService) return "unavailable"
    if (busy) {
      queuedPath = path
    } else if (path !== backgroundService.currentBackground) {
      link(path)
      backgroundService.setBackground(path, false)
    }
    return "ok"
  }

  function link(target) {
    pendingLink = target
    if (!linkProc.running) startLink()
  }

  function startLink() {
    linkProc.target = pendingLink
    pendingLink = ""
    linkProc.command = ["ln", "-nsf", "--", linkProc.target, backgroundLink]
    linkProc.running = true
  }

  Connections {
    target: root.intro
    function onRevealingChanged() {
      if (root.busy || !root.queuedPath) return
      var path = root.queuedPath
      root.queuedPath = ""
      root.switchTo(path)
    }
  }

  Process {
    id: linkProc
    property string target: ""
    onExited: if (root.pendingLink) root.startLink()
  }
}
