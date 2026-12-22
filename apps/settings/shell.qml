//@ pragma AppId kaizian-settings
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Kaizian Settings as an application of its own: `qs -p /usr/share/kaizian/settings`,
// started by kaizian-settings. Commons and Ui are links to the Kaizian shell's own
// modules, so the window takes the theme, the fonts and the text size the shell
// uses without being part of the shell.
ShellRoot {
  // A theme switch reaches the shell by IPC, not this window: it re-reads the theme itself.
  Component.onCompleted: Commons.Color.followThemeSwitches = true
  SettingsWindow {
    id: settings
    Component.onCompleted: {
      var page = Quickshell.env("KAIZIAN_SETTINGS_PAGE") || ""
      if (page !== "" && pageAvailable(page)) pageId = page
      show()
    }
  }

  // kaizian-settings [page] asks a running copy first: one window, brought to
  // the page asked for.
  IpcHandler {
    target: "settings"
    function show(): void { settings.show() }
    function showPage(page: string): void {
      // A page for an app that is not here (Neovim's, with no nvim installed) is not
      // opened: asked for by name it came up anyway, took writes, and vanished to the
      // Overview at the next state read.
      if (page !== "" && settings.pageAvailable(page)) settings.pageId = page
      settings.show()
    }
    function close(): void { Qt.quit() }
    // For the Settings walk (tests/walk/settings-walk.py).
    function rows(): string { return settings.testRows() }
    function focusRow(index: int): bool { return settings.testFocusRow(index) }
  }
}
