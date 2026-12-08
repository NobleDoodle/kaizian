//@ pragma AppId kaizian-welcome
import QtQuick
import Quickshell
import Quickshell.Io

// Kaizian Welcome as an application of its own: `qs -p /usr/share/kaizian/welcome`,
// started by kaizian-welcome. Commons is a link to the Omarchy shell's own module, so
// the window takes the theme and fonts the shell uses without being part of it.
ShellRoot {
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
