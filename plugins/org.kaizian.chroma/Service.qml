import QtQuick
import Quickshell
import Quickshell.Io

// Theme Sync has no bar icon: its options and the list of apps still on the
// old theme are in Settings > Appearance > Theme Sync, and after a theme
// change a notification offers to restart those apps. This service keeps the
// org.kaizian.chroma IPC names, so keys bound to them in bindings.lua still
// work: each one runs hyprchroma, or opens that Settings page.
Item {
  id: root
  visible: false

  // hyprchroma and kaizian-settings are installed with Kaizian; started by
  // absolute path or from the system bin directories only, never from a PATH
  // the shell happened to inherit.
  readonly property string hyprchroma: "/usr/bin/hyprchroma"
  readonly property var trustedEnv: ({ PATH: "/usr/bin:/usr/share/omarchy/bin" })

  function run(args) {
    Quickshell.execDetached({ command: [root.hyprchroma].concat(args), environment: root.trustedEnv })
  }
  function openSettings() {
    Quickshell.execDetached({ command: ["kaizian-settings", "themesync"], environment: root.trustedEnv })
  }
  function toggleTarget(target) { root.run(["--target=" + target, "--set-enabled=toggle", "--quiet"]) }

  IpcHandler {
    target: "org.kaizian.chroma"
    // There is no panel any more: opening Theme Sync opens its Settings page.
    function open(): void { root.openSettings() }
    function show(): void { root.openSettings() }
    function toggle(): void { root.openSettings() }
    function openPanel(): void { root.openSettings() }
    function close(): void {}
    function hide(): void {}

    function toggleGtk(): void { root.toggleTarget("gtk") }
    function toggleQtKde(): void { root.toggleTarget("qt-kde") }
    function toggleDarkReader(): void { root.toggleTarget("dark-reader") }
    function togglePear(): void { root.toggleTarget("pear") }
    function toggleThunderbird(): void { root.toggleTarget("thunderbird") }
    function toggleVesktop(): void { root.toggleTarget("vesktop") }
    function toggleFlatpak(): void { root.toggleTarget("flatpak") }
    function toggleBrowsers(): void { root.toggleTarget("browsers") }
    function toggleIcons(): void { root.toggleTarget("icons") }
    // While Icons is off this only records the choice for when it is on.
    function nextFolderColor(): void { root.run(["icons", "folders", "next"]) }
    function refresh(): void { root.run(["--force", "--quiet"]) }
    // The confirmation is Settings' own "Restart them...": it names what will
    // close before anything does.
    function restartStaleApps(): void { root.openSettings() }
  }
}
