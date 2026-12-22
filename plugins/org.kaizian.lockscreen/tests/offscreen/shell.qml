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

  // Danish from a fixture catalog (run.sh sets the language to da).
  Lockscreen.LockStrings {
    id: fixtureStrings
    catalogs: Quickshell.env("LOCKSCREEN_FIXTURE_I18N") + "/"
  }

  // The explorer on the service's facade, as the overlay builds it: opened
  // full, every page shown in turn, then the designer and the side panel.
  Lockscreen.Explorer {
    id: explorer
    service: service.explorerApi
  }
  property var explorerSteps: [
    function() { explorer.requestedView = "full"; explorer.open("{}") },
    function() { explorer.mainTab = "animation" },
    function() { explorer.mainTab = "seasonal" },
    function() { explorer.mainTab = "favorites" },
    function() { explorer.mainTab = "boot" },
    function() { explorer.mainTab = "settings" },
    function() {
      explorer.mainTab = "styling"
      explorer.openDesigner({ id: "my-mydesign", name: "My Design",
                              path: "file://" + Quickshell.env("HOME") + "/.config/kaizian/lock-designs/MyDesign.qml" })
    },
    function() { shell.report("designer", explorer.designing) },
    function() { explorer.dismiss(); explorer.requestedView = "panel"; explorer.open("{}") },
    function() {
      shell.report("explorer", [explorer.opened, explorer.view, explorer.tr("Locked")])
      explorer.dismiss()
      console.log("LOCKSCREEN_OFFSCREEN done")
      Qt.quit()
    }
  ]
  property int explorerStep: 0
  Timer {
    id: explorerTimer
    interval: 600
    repeat: true
    onTriggered: shell.explorerSteps[shell.explorerStep++]()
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
      shell.report("strings", [service.language, fixtureStrings.language, fixtureStrings.formatLocale,
        fixtureStrings.tr("Locked"), fixtureStrings.tr("󰌾  LOCKED  ·  Esc clears input"), fixtureStrings.tr("Not translated")])
      explorerTimer.start()
    }
  }
}
