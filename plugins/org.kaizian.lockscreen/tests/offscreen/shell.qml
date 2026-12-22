import QtQuick
import Quickshell
import "plugin" as Lockscreen

// Loads the lock screen service offscreen (run.sh sets the scene up) and
// prints what it offers: the lock IPC target's functions, the facade, the
// status document and a few settings round trips. Nothing locks.
ShellRoot {
  id: shell

  // The part of the shell's PluginShellApi the service uses: its own entry,
  // written back whole and current at once, as the shell does, and the bar.
  QtObject {
    id: fakeShell
    property var pluginConfig: ({ id: "org.kaizian.lockscreen", enabled: true })
    property var barConfig: ({ layout: { left: [], center: [], right: [{ id: "clock" }, { id: "lockscreen", type: "qml" }] } })
    property int writes: 0
    function updateEntryInline(id, settings) {
      if (id !== "org.kaizian.lockscreen") return false
      var next = JSON.parse(JSON.stringify(settings))
      next.id = id
      pluginConfig = next
      writes++
      return true
    }
    function serviceFor(id) { return null }
  }

  Lockscreen.Service {
    id: service
    kaizianPath: Quickshell.env("KAIZIAN_PATH")
    shell: fakeShell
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
  // The overlay entry, on the facade as the shell hands it over: it builds
  // its explorer on the first open.
  Lockscreen.ExplorerHost {
    id: overlay
    service: service.overlayApi
  }
  property var explorerSteps: [
    function() { explorer.requestedView = "full"; explorer.open("{}") },
    function() { explorer.mainTab = "animation" },
    function() { explorer.mainTab = "seasonal" },
    function() { explorer.mainTab = "favorites" },
    function() { explorer.mainTab = "boot" },
    function() { explorer.mainTab = "editor" },
    function() { explorer.openSettings(); explorer.requestedView = "full"; explorer.open("{}") },
    function() {
      explorer.mainTab = "styling"
      explorer.openDesigner({ id: "my-mydesign", name: "My Design",
                              path: "file://" + Quickshell.env("HOME") + "/.config/kaizian/lock-designs/MyDesign.qml" })
    },
    function() { shell.report("designer", explorer.designing) },
    function() { shell.report("userDesigns", service.userDesigns.map(function(d) { return d.id }).sort()) },
    function() { explorer.dismiss(); explorer.requestedView = "panel"; explorer.open("{}") },
    function() { shell.report("panel", [explorer.opened, explorer.view]) },
    function() { explorer.dismiss(); overlay.open("{}") },
    function() {
      shell.report("overlay", [overlay.opened, overlay.service === service.explorerApi])
      overlay.close()
      shell.report("explorer", explorer.tr("Locked"))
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

  // The service's IpcHandler for "lock", wherever it sits under the service.
  function lockTarget(node) {
    var list = (node || service).data || []
    for (var i = 0; i < list.length; i++) {
      if (!list[i]) continue
      if (list[i].target === "lock") return list[i]
      var found = list[i].data ? shell.lockTarget(list[i]) : null
      if (found) return found
    }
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
      // Two settings back to back both land on the entry.
      shell.report("entry", ipc ? [ipc.setClockFormat("12"), ipc.setWallpaperDim("darker"), fakeShell.pluginConfig.design,
        fakeShell.pluginConfig.openAs, fakeShell.pluginConfig.clock12, fakeShell.pluginConfig.wallpaperDim, ipc.barIcon(), service.overlayApi === service.explorerApi] : null)
      shell.report("isLocked", ipc ? ipc.isLocked() : null)
      // The boot screen (BootScreen.qml): a bad id is refused; stock is
      // applied through apply.sh, which asks pkexec (a recorder here).
      shell.report("setBoot", ipc ? [ipc.setBoot("../nope"), ipc.useBoot("theme"), fakeShell.pluginConfig.boot] : null)
      shell.report("customize", ipc ? ipc.customize("poster") : null)
      shell.report("doctor", ipc ? ipc.doctor() : null)
      shell.report("setFido2Enabled", ipc ? [ipc.setFido2Enabled("maybe"), ipc.setFido2Enabled("off"), JSON.parse(ipc.status()).fido2Enabled] : null)
      shell.report("strings", [service.language, fixtureStrings.language, fixtureStrings.formatLocale,
        fixtureStrings.tr("Locked"), fixtureStrings.tr("󰌾  LOCKED  ·  Esc clears input"), fixtureStrings.tr("Not translated")])
      explorerTimer.start()
    }
  }
}
