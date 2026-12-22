import QtQuick
import Quickshell.Io

// Watches one folder with inotifywait and says when something in it changed. A watch
// that ends (the folder removed, the inotify limit reached) is started again; one that
// keeps ending at once is retried less and less often, down to once a minute. Each new
// watch reports a change too, since nothing was seen while none was set up.
Item {
  id: root

  property string dir: ""
  property string events: "create,delete,moved_to"
  // Off while the folder is not wanted; on again starts a watch at once.
  property bool active: true
  signal changed()

  readonly property alias running: watch.running
  readonly property alias processId: watch.processId
  property real startedAt: 0
  property int quickExits: 0

  Process {
    id: watch
    // setpriv: a shell that is killed cannot stop its children, and a watcher left behind
    // holds one of the user's 128 inotify instances until it hears an event it cannot deliver.
    command: ["setpriv", "--pdeathsig", "TERM", "sh", "-c",
      'mkdir -p "$1" && exec inotifywait -mq -e "$2" "$1"', "dock-watch", root.dir, root.events]
    running: root.active && root.dir !== ""
    onRunningChanged: if (running) {
      root.startedAt = Date.now()
      root.changed()
    }
    stdout: SplitParser { onRead: function(_line) { root.changed() } }
    onExited: {
      if (!root.active) return
      root.quickExits = Date.now() - root.startedAt < 1000 ? root.quickExits + 1 : 0
      restart.interval = Math.min(60000, 1000 * Math.pow(2, Math.max(0, root.quickExits - 4)))
      restart.start()
    }
  }

  Timer {
    id: restart
    repeat: false
    onTriggered: if (root.active && root.dir !== "") watch.running = true
  }
}
