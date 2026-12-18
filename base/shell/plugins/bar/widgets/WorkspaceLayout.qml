import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui

// The layout of the workspace this bar's monitor shows, as a picture of it from Bar Marks:
// tiles, a strip of columns, or overlapping windows. A click cycles it, as Super + L does; a right click opens the System Menu at the
// default layout, the one every workspace without a layout of its own follows.
BarWidget {
  id: root
  moduleName: "kaizian.workspace-layout"

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""
  readonly property int workspaceId: root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1

  property string mode: "dwindle"
  property bool stale: false

  // Bar Marks' layout pictures (tools/bar-marks/bar_font.py), as the menu and Workspaces use.
  function glyph(name) {
    if (name === "scrolling") return "􀇁"
    if (name === "floating") return "􀇂"
    return "􀇀"
  }
  function label(name) {
    if (name === "scrolling") return I18n.t("bar.workspaceLayoutScrolling")
    if (name === "floating") return I18n.t("bar.workspaceLayoutFloating")
    return I18n.t("bar.workspaceLayoutTiling")
  }

  function refresh() {
    if (modeProc.running) { root.stale = true; return }
    if (root.workspaceId === -1) return
    modeProc.command = ["kaizian-hyprland-workspace-layout-current", String(root.workspaceId)]
    modeProc.running = true
  }

  // The layout commands act on the focused workspace, so a click on another monitor's bar
  // focuses that monitor first.
  function onMonitor(command) {
    if (root.monitor && !root.monitor.focused)
      return "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + root.monitorName + "\" })") + " >/dev/null && " + command
    return command
  }

  Component.onCompleted: refresh()
  onWorkspaceIdChanged: refresh()

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && String(event.name) === "configreloaded") root.refresh()
    }
  }

  // kaizian-hyprland-workspace-layout-toggle and -default call this after a change.
  ShellIpc {
    target: "kaizian.workspace-layout"
    function refresh(): void { root.broadcast("refresh") }
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var next = text.trim()
        if (next === "dwindle" || next === "scrolling" || next === "floating") root.mode = next
      }
    }
    onExited: if (root.stale) { root.stale = false; Qt.callLater(root.refresh) }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph(root.mode)
    slotSize: Style.bar.statusSlot
    tooltipText: I18n.t("bar.workspaceLayoutTooltip").arg(root.label(root.mode))
    onPressed: function(b) {
      if (!root.bar) return
      if (b === Qt.RightButton) root.bar.run("kaizian-menu summon appearance.workspace-layout")
      else root.bar.run(root.onMonitor("kaizian-hyprland-workspace-layout-toggle"))
    }
  }
}
