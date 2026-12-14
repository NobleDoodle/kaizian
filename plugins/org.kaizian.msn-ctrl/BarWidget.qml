import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WindowModel.js" as WindowModel

// Bar counterpart of the msn-ctrl overview. The stock Workspaces
// widget always paints slots 1-5; this one shows exactly the spaces that
// exist: the managed spaces recorded by the overview (which persist across
// Hyprland restarts even while empty) plus every live workspace, and never
// fewer than two, so adding or removing a space in msn-ctrl reshapes the bar
// immediately. Each bar shows its own monitor's spaces, numbered from 1.
BarWidget {
  id: root
  moduleName: "org.kaizian.msn-ctrl"

  readonly property var spaceService: root.bar && root.bar.shell
    && typeof root.bar.shell.serviceFor === "function"
    ? root.bar.shell.serviceFor("org.kaizian.msn-ctrl") : null
  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property int activeId: monitor && monitor.activeWorkspace
    ? monitor.activeWorkspace.id : -1
  readonly property int block: WindowModel.spaceBlock(activeId)
  // The saved spaces and the spare ones that make two, from the service.
  readonly property var managedIds: spaceService && spaceService.spacesLoaded
    ? spaceService.managedWorkspaceIds.concat(monitor ? spaceService.keptFor(monitor.id) : [])
    : []

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  // One service owns the saved set. Every bar instance and the overview bind
  // to the exact same array, then merge in any live Hyprland workspace without
  // dropping empty spaces below the highest active slot or configured floor.
  readonly property var spaceIds: WindowModel.barWorkspaceIds(
    Hyprland.workspaces.values, -1, root.activeId,
    root.managedIds, root.barSpacesMode, root.block)

  function spaceName(workspaceId) {
    return root.spaceService && typeof root.spaceService.spaceName === "function"
      ? root.spaceService.spaceName(workspaceId) : ""
  }


  // In-process, no shell: only a workspace number and the connector name of
  // this bar's monitor reach the dispatch. An empty space is created on the
  // focused monitor, so a click on another monitor's bar focuses that first.
  function focusWorkspace(id) {
    var workspace = Math.floor(Number(id))
    if (!WindowModel.isSpaceId(workspace)) return
    var name = root.monitor && !root.monitor.focused ? String(root.monitor.name) : ""
    if (/^[A-Za-z0-9_.:-]{1,64}$/.test(name))
      Hyprland.dispatch('hl.dsp.focus({ monitor = "' + name + '" })')
    Hyprland.dispatch('hl.dsp.focus({ workspace = "' + workspace + '" })')
  }

  function interactionRect(item) {
    if (!item) return null
    var point = item.mapToGlobal(0, 0)
    return {
      x: point.x,
      y: point.y,
      width: item.width,
      height: item.height,
      centerX: point.x + item.width / 2,
      centerY: point.y + item.height / 2
    }
  }

  function interactionGeometry() {
    var spaces = []
    for (var i = 0; i < workspaceButtons.count; i++) {
      var button = workspaceButtons.itemAt(i)
      if (!button) continue
      spaces.push({
        index: i,
        id: Number(button.modelData),
        name: root.spaceName(button.modelData),
        rect: root.interactionRect(button)
      })
    }
    return JSON.stringify({ spaces: spaces })
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  // Style and visibility come from the overview's settings panel, through
  // the service, so every bar instance follows one saved choice. Nothing is
  // drawn until those settings load, so a saved style never flashes numbers.
  readonly property var omissionSettings: root.spaceService
    ? (root.spaceService.settingsLoaded ? root.spaceService.settings : null)
    : WindowModel.normalizedSettings({})
  readonly property string barStyle: omissionSettings ? omissionSettings.barStyle : WindowModel.DEFAULT_BAR_STYLE
  readonly property string barSpacesMode: omissionSettings ? omissionSettings.barSpacesMode : WindowModel.DEFAULT_BAR_SPACES_MODE
  readonly property bool showSpaces: !!omissionSettings && omissionSettings.showBarSpaces
  readonly property var shownIds: showSpaces ? spaceIds : []
  readonly property bool numbered: barStyle === "numbers"
  // Dots and lines carry their gap inside each button, as Workspace Dots does.
  readonly property real cellGap: barStyle === "pills" ? Style.spaceReal(4) : Style.spaceReal(6)

  visible: shownIds.length > 0
  implicitWidth: shownIds.length > 0 ? grid.implicitWidth + trailingGap : 0
  implicitHeight: shownIds.length > 0 ? grid.implicitHeight : 0

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : Math.max(1, root.shownIds.length)
    columnSpacing: root.vertical || !root.numbered ? 0 : Style.space(1)
    rowSpacing: root.vertical && root.numbered ? Style.space(2) : 0

    Repeater {
      id: workspaceButtons
      model: root.shownIds

      WidgetButton {
        id: spaceButton
        required property int modelData

        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        readonly property bool focused: root.activeId === modelData
        readonly property string customName: root.spaceService
          && root.spaceService.namesLoaded
          ? String(root.spaceService.spaceNames[String(modelData)] || "") : ""
        readonly property string numberLabel: String(WindowModel.spaceSlot(modelData) % 10)
        // Grows the focused mark only after creation, so it animates in.
        property bool ready: false
        Component.onCompleted: ready = true

        bar: root.bar
        text: root.numbered
          ? (customName || (focused ? "\uDB85\uDCFB" : numberLabel)) : ""
        labelVisible: root.numbered
        hasVisualContent: true
        tooltipText: root.numbered || root.barStyle === "pills" ? ""
          : (customName || "Space " + numberLabel)
        opacity: !root.numbered || customName || occupied || focused ? 1 : 0.5
        horizontalMargin: 6
        verticalPadding: 6
        fixedWidth: root.vertical ? root.barSize
          : !root.numbered ? mark.implicitWidth + root.cellGap
          : (customName
            ? Math.min(Style.space(96), Math.max(Style.space(20),
              Style.space(12 + customName.length * 7)))
            : Style.space(20))
        fixedHeight: root.vertical && !root.numbered
          ? mark.implicitHeight + root.cellGap : root.barSize
        onPressed: function() { root.focusWorkspace(modelData) }

        SpaceMark {
          id: mark
          anchors.centerIn: parent
          visible: !root.numbered
          style: root.numbered ? "dots" : root.barStyle
          focused: spaceButton.focused && spaceButton.ready
          occupied: spaceButton.occupied
          label: spaceButton.customName || spaceButton.numberLabel
          foreground: root.bar ? root.bar.barForeground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          vertical: root.vertical
        }
      }
    }
  }


  IpcHandler {
    // Deregister while the QML context exists (Quickshell 0.3.0: see ShellIpc.qml).
    Component.onDestruction: enabled = false
    target: "org.kaizian.msn-ctrl-spaces"
    function geometry(): string { return root.interactionGeometry() }
  }
}
