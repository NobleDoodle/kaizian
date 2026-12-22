import QtQuick
import Quickshell
import Quickshell.Io
import "plugin" as Dock

// DirWatch under Quickshell: a change is reported, the watch comes back after its
// inotifywait is killed, and a change after that is reported too.
ShellRoot {
  id: root

  readonly property string dir: Quickshell.env("DIRWATCH_TEST_DIR")
  property int changes: 0
  property int step: 0
  property int firstPid: 0

  function finish(ok, message) {
    console.log(ok ? "DIRWATCH_SMOKE_PASS" : "DIRWATCH_SMOKE_FAIL: " + message)
    Qt.quit()
  }

  Dock.DirWatch {
    id: watch
    dir: root.dir + "/watched"
    onChanged: root.changes++
  }

  Process { id: touch }
  Process { id: killer }

  Timer {
    interval: 300
    repeat: true
    running: true
    onTriggered: {
      if (root.step === 0 && watch.running && root.changes >= 1) {
        // The first watch reports once as it starts; now a file.
        root.changes = 0
        touch.command = ["touch", root.dir + "/watched/a"]
        touch.running = true
        root.step = 1
      } else if (root.step === 1 && root.changes >= 1) {
        root.firstPid = watch.processId
        killer.command = ["kill", String(root.firstPid)]
        killer.running = true
        root.step = 2
      } else if (root.step === 2 && !watch.running) {
        root.step = 3
      } else if (root.step === 3 && watch.running && watch.processId !== root.firstPid) {
        root.changes = 0
        touch.command = ["touch", root.dir + "/watched/b"]
        touch.running = true
        root.step = 4
      } else if (root.step === 4 && root.changes >= 1) {
        root.finish(true, "")
      }
    }
  }

  Timer {
    interval: 8000
    running: true
    onTriggered: root.finish(false, "stuck at step " + root.step + " (changes " + root.changes + ", running " + watch.running + ")")
  }
}
