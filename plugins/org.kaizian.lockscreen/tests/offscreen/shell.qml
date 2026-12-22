import QtQuick
import Quickshell
import "plugin" as Lockscreen

// Loads the lock screen service offscreen (run.sh sets the scene up) and
// prints what it offers: the lock IPC target's functions, the facade, the
// status document and a few settings round trips. Nothing locks.
ShellRoot {
  id: shell

  Lockscreen.Service {
    id: service
    kaizianPath: Quickshell.env("KAIZIAN_PATH")
  }

  function lockTarget() {
    var list = service.data
    for (var i = 0; i < list.length; i++)
      if (list[i] && list[i].target === "lock") return list[i]
    return null
  }

  function report(key, value) { console.log("LOCKSCREEN_OFFSCREEN " + key + " " + JSON.stringify(value)) }

  Timer {
    interval: 2500
    running: true
    onTriggered: {
      var ipc = shell.lockTarget()
      var names = []
      if (ipc) for (var k in ipc) if (typeof ipc[k] === "function" && /^[a-z]/.test(k)) names.push(k)
      shell.report("ipc", names)
      var api = service.explorerApi
      var facade = []
      if (api) for (var f in api) if (typeof api[f] === "function") facade.push(f)
      shell.report("facade", facade)
      shell.report("status", ipc ? JSON.parse(ipc.status()) : null)
      shell.report("designs", ipc ? JSON.parse(ipc.designs()).length : -1)
      shell.report("setDesign", ipc ? [ipc.setDesign("split"), ipc.design()] : null)
      shell.report("setOpenAs", ipc ? [ipc.setOpenAs("bogus"), ipc.setOpenAs("panel"), ipc.openAs()] : null)
      shell.report("isLocked", ipc ? ipc.isLocked() : null)
      shell.report("setFido2Enabled", ipc ? [ipc.setFido2Enabled("maybe"), ipc.setFido2Enabled("off"), JSON.parse(ipc.status()).fido2Enabled] : null)
      console.log("LOCKSCREEN_OFFSCREEN done")
      Qt.quit()
    }
  }
}
