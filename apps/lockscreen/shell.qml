//@ pragma AppId kaizian-lockscreen
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Lockscreen Settings as an application of its own: `qs -p /usr/share/kaizian/lockscreen`,
// started by kaizian-lockscreen. The lock screen's explorer, designer and settings
// in an ordinary window, with its own window class (kaizian-lockscreen), so Hyprland
// tiles, floats, frames and minimizes it like any application and the dock and
// Alt-Tab list it.
//
// Everything it shows is the lock screen plugin's: ExplorerApp.qml, from the plugin
// folder the shell's lock screen runs from (kaizian-lockscreen passes it), talking
// to the plugin's service in the shell. Commons and Ui are links to the shell's own
// modules, as for Settings, so the window takes the theme, the fonts and the text
// size the shell uses.
ShellRoot {
  id: shellRoot

  readonly property string pluginDir: Quickshell.env("KAIZIAN_LOCKSCREEN_PLUGIN")
    || ((Quickshell.env("KAIZIAN_PATH") || "/usr/share/kaizian") + "/plugins/org.kaizian.lockscreen")

  // A theme switch reaches the shell by IPC, not this window: it re-reads the theme itself.
  Component.onCompleted: Commons.Color.followThemeSwitches = true

  Loader {
    source: "file://" + shellRoot.pluginDir.split("/").map(encodeURIComponent).join("/") + "/ExplorerApp.qml"
    onLoaded: item.quitRequested.connect(function() { Qt.quit() })
    onStatusChanged: if (status === Loader.Error) {
      console.warn("kaizian-lockscreen: no lock screen plugin in " + shellRoot.pluginDir)
      Qt.quit()
    }
  }

  // kaizian-lockscreen asks a running copy first: one window, brought forward.
  IpcHandler {
    // Deregister while the QML context exists (Quickshell 0.3.0: see ShellIpc.qml).
    Component.onDestruction: enabled = false
    target: "lockscreen"
    function ping(): string { return "ok" }
    function close(): void { Qt.quit() }
  }
}
