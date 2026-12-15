//@ pragma AppId kaizian-welcome
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Kaizian Welcome as an application of its own: `qs -p /usr/share/kaizian/welcome`,
// started by kaizian-welcome. Commons and Ui are links to the Kaizian shell's own modules, so
// the window takes the theme, the fonts and Settings' palette without being part of the shell.
ShellRoot {
  // A theme switch reaches the shell by IPC, not this window: it re-reads the theme itself.
  Component.onCompleted: Commons.Color.followThemeSwitches = true
  WelcomeWindow {
    id: welcome
    Component.onCompleted: show()
  }
  IpcHandler {
    target: "welcome"
    function show(): void { welcome.show() }
    function close(): void { Qt.quit() }
  }
}
