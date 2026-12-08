import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// Standalone multi-screen application dock controlled by org.kaizian.dock Service.
// Supports centered floating pills (macOS, elementary) and full-edge panels (Ubuntu),
// across all four edges with geometric window-dodging, lower-vicinity pointer hold,
// and smooth glide hide/reveal.
PanelWindow {
  id: window

  property var service: null

  readonly property string position: service ? service.dockPosition : "bottom"
  readonly property bool vertical: position === "left" || position === "right"
  readonly property bool panelMode: !!service && service.dockMode === "panel"
  readonly property string visibilityMode: service ? service.dockVisibility : "intellihide"
  readonly property int iconSize: service ? service.dockIconSize : 44
  readonly property bool showLauncher: !!service && service.showLauncher

  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var activeWs: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: activeWs ? activeWs.id : -1

  property int geomRev: 0
  readonly property bool barFloating: !service || service.barFloating !== false
  readonly property int edgeGap: service ? service.floatGap : 7
  readonly property int floatBorderW: service ? service.floatBorderWidth : 2
  readonly property bool blurEnabled: !!service && service.blurEnabled === true
  readonly property bool floatingPanel: panelMode && barFloating
  readonly property bool usesThemeBorder: !panelMode || barFloating
  readonly property int borderPad: usesThemeBorder ? floatBorderW : 0
  readonly property color dockBaseBg: Commons.Color.bar ? Commons.Color.bar.background : Commons.Color.background
  readonly property real dockOpacity: blurEnabled ? 0.72 : 0.94
  readonly property int gap: (panelMode && !barFloating) ? 0 : edgeGap
  readonly property int pad: Style.space(8)
  readonly property int btnSize: iconSize + Style.space(12)
  readonly property int shelfThickness: btnSize + pad * 2 + borderPad * 2
  readonly property int barThickness: shelfThickness + gap
  readonly property int slideHeadroom: visibilityMode === "always" ? 0 : Style.space(12)
  readonly property int maxHorizLen: screen ? Math.max(shelfThickness, screen.width - gap * 2) : 1200
  readonly property int maxVertLen: screen ? Math.max(shelfThickness, screen.height - gap * 2) : 800
  readonly property int shelfW: vertical
    ? shelfThickness
    : (panelMode ? (screen ? Math.max(shelfThickness, screen.width - gap * 2) : 1200) : Math.min(maxHorizLen, Math.max(shelfThickness, contentFlow.implicitWidth + pad * 2 + borderPad * 2)))
  readonly property int shelfH: !vertical
    ? shelfThickness
    : (panelMode ? (screen ? Math.max(shelfThickness, screen.height - gap * 2) : 800) : Math.min(maxVertLen, Math.max(shelfThickness, contentFlow.implicitHeight + pad * 2 + borderPad * 2)))

  readonly property var monitorRect: {
    var ipc = monitor && monitor.lastIpcObject ? monitor.lastIpcObject : null
    var sw = screen ? screen.width : 1920
    var sh = screen ? screen.height : 1080
    return {
      x: ipc && isFinite(Number(ipc.x)) ? Number(ipc.x) : 0,
      y: ipc && isFinite(Number(ipc.y)) ? Number(ipc.y) : 0,
      width: sw,
      height: sh
    }
  }

  readonly property var dockRect: {
    var m = monitorRect
    var w = shelfW
    var h = shelfH
    var inset = floatingPanel ? gap : 0
    if (position === "top")
      return { x: panelMode ? m.x + inset : m.x + Math.round((m.width - w) / 2), y: m.y + gap, width: w, height: h }
    if (position === "left")
      return { x: m.x + gap, y: panelMode ? m.y + inset : m.y + Math.round((m.height - h) / 2), width: w, height: h }
    if (position === "right")
      return { x: m.x + m.width - gap - w, y: panelMode ? m.y + inset : m.y + Math.round((m.height - h) / 2), width: w, height: h }
    return { x: panelMode ? m.x + inset : m.x + Math.round((m.width - w) / 2), y: m.y + m.height - gap - h, width: w, height: h }
  }

  readonly property var activeWindows: {
    var _rev = geomRev
    var out = []
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var tl = list[i]
      if (!tl.workspace || tl.workspace.id !== workspaceId) continue
      var ipc = tl.lastIpcObject
      if (!ipc) {
        out.push({ mapped: true, hidden: false, at: null, size: null })
        continue
      }
      out.push({
        mapped: ipc.mapped !== false,
        hidden: ipc.hidden === true,
        at: ipc.at,
        size: ipc.size
      })
    }
    return out
  }

  readonly property bool dockObstructed: DockModel.dockObstructedByWindows(dockRect, activeWindows, 4)

  readonly property bool fullscreenCovered: {
    var _rev = geomRev
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var tl = list[i]
      if (!tl.workspace || tl.workspace.id !== workspaceId) continue
      var ipc = tl.lastIpcObject
      if (ipc && ipc.fullscreen >= 2) return true
    }
    return false
  }

  property bool edgeHovered: false
  property bool dockHovered: false
  property bool vicinityActive: false
  property var menuItem: null
  property var menuAnchor: null

  readonly property bool hideSuppressed: edgeHovered || dockHovered || vicinityActive || menuItem !== null
  readonly property bool needsAutoManage: !fullscreenCovered && (visibilityMode === "autohide" || (visibilityMode === "intellihide" && dockObstructed))
  readonly property bool tucked: fullscreenCovered || (visibilityMode !== "always" && needsAutoManage && !hideSuppressed)

  function notePointerActive() {
    vicinityActive = true
    hideTimer.stop()
  }

  function onDockHoverLeft() {
    if (!needsAutoManage) return
    if (!cursorProc.running) cursorProc.running = true
    if (!hideTimer.running) hideTimer.restart()
  }

  function handleCursorUnavailable() {
    if (!edgeHovered && !dockHovered && menuItem === null && !hideTimer.running)
      hideTimer.restart()
  }

  function handleCursorPos(raw) {
    try {
      var pt = JSON.parse(String(raw || "{}"))
      var r = dockRect
      var span = vertical
        ? { start: r.y, length: r.height }
        : { start: r.x, length: r.width }
      var inBand = DockModel.pointerInVicinity(
        position,
        pt,
        monitorRect,
        span,
        Math.max(148, barThickness + Style.space(84)),
        Style.space(160))
      if (inBand) {
        vicinityActive = true
        hideTimer.stop()
      } else if (!edgeHovered && !dockHovered && menuItem === null && !hideTimer.running) {
        hideTimer.start()
      }
    } catch (_e) {
      handleCursorUnavailable()
    }
  }

  onDockObstructedChanged: {
    if (dockObstructed && visibilityMode === "intellihide" && !fullscreenCovered && !cursorProc.running)
      cursorProc.running = true
  }

  Timer {
    id: geomDebounce
    interval: 60
    repeat: false
    onTriggered: {
      Hyprland.refreshToplevels()
      window.geomRev++
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      var n = String(event.name || "")
      if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
          || n === "changefloatingmode" || n === "resizeactive" || n === "workspace"
          || n === "workspacev2" || n === "activewindow" || n === "fullscreen" || n === "focusedmon") {
        geomDebounce.restart()
      }
    }
  }

  Timer {
    id: hideTimer
    interval: 280
    repeat: false
    onTriggered: {
      if (!window.edgeHovered && !window.dockHovered && window.menuItem === null)
        window.vicinityActive = false
    }
  }

  Timer {
    id: cursorPoll
    interval: 110
    repeat: true
    triggeredOnStart: true
    running: window.needsAutoManage && window.vicinityActive && !window.tucked && window.menuItem === null
    onTriggered: if (!cursorProc.running) cursorProc.running = true
  }

  Process {
    id: cursorProc
    command: ["hyprctl", "-j", "cursorpos"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: window.handleCursorPos(text)
    }
    onExited: function(code, _status) {
      if (code !== 0) window.handleCursorUnavailable()
    }
  }

  anchors {
    top: position === "top" || vertical
    bottom: position === "bottom" || vertical
    left: position === "left" || !vertical
    right: position === "right" || !vertical
  }

  implicitWidth: vertical ? (barThickness + slideHeadroom) : 0
  implicitHeight: !vertical ? (barThickness + slideHeadroom) : 0

  exclusionMode: visibilityMode === "always" ? ExclusionMode.Normal : ExclusionMode.Ignore
  exclusiveZone: visibilityMode === "always" ? barThickness : 0
  visible: true
  color: "transparent"
  surfaceFormat.opaque: false
  WlrLayershell.namespace: "kaizian-dock"
  WlrLayershell.layer: WlrLayer.Top

  mask: Region {
    item: window.tucked ? revealStrip : shelfHitArea
  }

  Item {
    id: revealStrip
    anchors.top: window.position === "top" ? parent.top : undefined
    anchors.bottom: window.position === "bottom" ? parent.bottom : undefined
    anchors.left: window.position === "left" ? parent.left : (window.panelMode && !window.vertical ? parent.left : undefined)
    anchors.right: window.position === "right" ? parent.right : (window.panelMode && !window.vertical ? parent.right : undefined)
    anchors.horizontalCenter: !window.vertical && !window.panelMode ? parent.horizontalCenter : undefined
    anchors.verticalCenter: window.vertical && !window.panelMode ? parent.verticalCenter : undefined
    width: window.vertical
      ? 10
      : (window.panelMode ? parent.width : Math.min(parent.width, Math.max(window.shelfW + Style.space(220), Math.round(parent.width * 0.6))))
    height: !window.vertical
      ? 10
      : (window.panelMode ? parent.height : Math.min(parent.height, Math.max(window.shelfH + Style.space(220), Math.round(parent.height * 0.6))))

    HoverHandler {
      onHoveredChanged: {
        window.edgeHovered = hovered
        if (hovered) window.notePointerActive()
        else window.onDockHoverLeft()
      }
    }
  }

  Item {
    id: shelfHitArea
    anchors.top: window.position === "top" || (window.vertical && window.panelMode) ? parent.top : undefined
    anchors.bottom: window.position === "bottom" || (window.vertical && window.panelMode) ? parent.bottom : undefined
    anchors.left: window.position === "left" || (!window.vertical && window.panelMode) ? parent.left : undefined
    anchors.right: window.position === "right" || (!window.vertical && window.panelMode) ? parent.right : undefined
    anchors.horizontalCenter: !window.vertical && !window.panelMode ? parent.horizontalCenter : undefined
    anchors.verticalCenter: window.vertical && !window.panelMode ? parent.verticalCenter : undefined
    width: window.vertical ? (window.shelfW + window.gap) : (window.panelMode ? undefined : window.shelfW)
    height: !window.vertical ? (window.shelfH + window.gap) : (window.panelMode ? undefined : window.shelfH)

    HoverHandler {
      onHoveredChanged: {
        window.dockHovered = hovered
        if (hovered) window.notePointerActive()
        else window.onDockHoverLeft()
      }
    }

    BorderSurface {
      id: shelf
      readonly property int radiusPx: window.usesThemeBorder
        ? (Style.cornerRadius + window.floatBorderW)
        : 0
      readonly property int slideDist: (window.vertical ? window.shelfW : window.shelfH) + window.gap + Style.space(12)

      anchors.top: window.position === "top" || (window.vertical && window.panelMode) ? parent.top : undefined
      anchors.bottom: window.position === "bottom" || (window.vertical && window.panelMode) ? parent.bottom : undefined
      anchors.left: window.position === "left" || (!window.vertical && window.panelMode) ? parent.left : undefined
      anchors.right: window.position === "right" || (!window.vertical && window.panelMode) ? parent.right : undefined
      anchors.topMargin: (window.position === "top" || (window.vertical && window.floatingPanel)) ? window.gap : 0
      anchors.bottomMargin: (window.position === "bottom" || (window.vertical && window.floatingPanel)) ? window.gap : 0
      anchors.leftMargin: (window.position === "left" || (!window.vertical && window.floatingPanel)) ? window.gap : 0
      anchors.rightMargin: (window.position === "right" || (!window.vertical && window.floatingPanel)) ? window.gap : 0

      width: window.vertical ? window.shelfW : (window.panelMode ? undefined : window.shelfW)
      height: !window.vertical ? window.shelfH : (window.panelMode ? undefined : window.shelfH)

      radius: radiusPx
      color: Util.alpha(window.dockBaseBg, window.dockOpacity)
      borderSpec: window.usesThemeBorder
        ? Border.withWidth(Border.hyprlandActiveSpec(Commons.Color.accent, window.floatBorderW), window.floatBorderW)
        : Border.surfaceSpec("dock", "border", Util.alpha(Commons.Color.foreground, 0.16), 1)
      opacity: window.tucked ? 0 : 1
      visible: opacity > 0.01

      transform: Translate {
        x: window.tucked ? (window.position === "left" ? -shelf.slideDist : (window.position === "right" ? shelf.slideDist : 0)) : 0
        y: window.tucked ? (window.position === "top" ? -shelf.slideDist : (window.position === "bottom" ? shelf.slideDist : 0)) : 0
        Behavior on x { NumberAnimation { duration: 220; easing.type: window.tucked ? Easing.InOutCubic : Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 220; easing.type: window.tucked ? Easing.InOutCubic : Easing.OutCubic } }
      }

      Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.InOutCubic } }

    Grid {
      id: contentFlow
      anchors.centerIn: window.panelMode ? undefined : parent
      anchors.top: window.panelMode && window.vertical ? parent.top : undefined
      anchors.left: window.panelMode && !window.vertical ? parent.left : undefined
      anchors.verticalCenter: window.panelMode && !window.vertical ? parent.verticalCenter : undefined
      anchors.horizontalCenter: window.panelMode && window.vertical ? parent.horizontalCenter : undefined
      anchors.topMargin: window.panelMode && window.vertical ? (window.pad + (window.floatingPanel ? window.floatBorderW : 0)) : 0
      anchors.leftMargin: window.panelMode && !window.vertical ? (window.pad + (window.floatingPanel ? window.floatBorderW : 0)) : 0
      columns: window.vertical ? 1 : 99
      spacing: Style.space(4)

      // Launcher button (Ubuntu / macOS style).
      Item {
        id: launcherBtn
        visible: window.showLauncher
        width: visible ? window.btnSize : 0
        height: visible ? window.btnSize : 0

        Rectangle {
          anchors.fill: parent
          radius: Math.max(Style.cornerRadius, 10)
          color: launcherMouse.containsMouse ? Util.alpha(Commons.Color.foreground, 0.14) : "transparent"

          Text {
            anchors.centerIn: parent
            text: "\ue900"
            color: Commons.Color.foreground
            font.family: "omarchy"
            font.pixelSize: Math.round(window.iconSize * 0.56)
          }
        }

        MouseArea {
          id: launcherMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: if (window.service) window.service.openLauncher()
        }
      }

      Item {
        visible: window.showLauncher
        width: window.vertical ? window.btnSize : Style.space(9)
        height: window.vertical ? Style.space(9) : window.btnSize

        Rectangle {
          anchors.centerIn: parent
          width: window.vertical ? window.iconSize * 0.65 : 1
          height: window.vertical ? 1 : window.iconSize * 0.65
          color: Util.alpha(Commons.Color.foreground, 0.18)
        }
      }

      Repeater {
        model: window.service ? window.service.items : []

        Item {
          id: slot
          required property var modelData
          readonly property bool sep: modelData.separatorBefore === true

          width: window.vertical ? window.btnSize : (window.btnSize + (sep ? Style.space(9) : 0))
          height: window.vertical ? (window.btnSize + (sep ? Style.space(9) : 0)) : window.btnSize

          Rectangle {
            visible: slot.sep
            x: window.vertical ? Math.round((parent.width - width) / 2) : Style.space(4)
            y: window.vertical ? Style.space(4) : Math.round((parent.height - height) / 2)
            width: window.vertical ? window.iconSize * 0.65 : 1
            height: window.vertical ? 1 : window.iconSize * 0.65
            color: Util.alpha(Commons.Color.foreground, 0.2)
          }

          Item {
            id: itemBox
            x: !window.vertical && slot.sep ? Style.space(9) : 0
            y: window.vertical && slot.sep ? Style.space(9) : 0
            width: window.btnSize
            height: window.btnSize

            Rectangle {
              anchors.fill: parent
              radius: Math.max(Style.cornerRadius, 10)
              color: slot.modelData.active
                ? Util.alpha(Commons.Color.accent, 0.2)
                : (itemMouse.containsMouse ? Util.alpha(Commons.Color.foreground, 0.12) : "transparent")
              border.width: slot.modelData.active ? 1 : 0
              border.color: Util.alpha(Commons.Color.accent, 0.45)
            }

            Image {
              id: iconImg
              anchors.centerIn: parent
              width: window.iconSize
              height: window.iconSize
              source: window.service ? window.service.iconSourceFor(slot.modelData.icon) : ""
              onStatusChanged: if (status === Image.Error && window.service) window.service.iconFailed(source)
              sourceSize.width: Math.round(width * Screen.devicePixelRatio)
              sourceSize.height: Math.round(height * Screen.devicePixelRatio)
              fillMode: Image.PreserveAspectFit
              asynchronous: true
              scale: itemMouse.containsMouse ? 1.08 : 1.0
              Behavior on scale { NumberAnimation { duration: 100 } }
            }

            // Running / active indicator dot on the screen-edge side.
            Rectangle {
              visible: slot.modelData.running
              width: window.vertical ? 4 : (slot.modelData.active ? 14 : 6)
              height: window.vertical ? (slot.modelData.active ? 14 : 6) : 4
              radius: 2
              color: slot.modelData.active ? Commons.Color.accent : Commons.Color.foreground
              opacity: slot.modelData.active ? 1 : 0.72
              anchors.bottom: !window.vertical ? parent.bottom : undefined
              anchors.horizontalCenter: !window.vertical ? parent.horizontalCenter : undefined
              anchors.left: window.position === "left" ? parent.left : undefined
              anchors.right: window.position === "right" ? parent.right : undefined
              anchors.verticalCenter: window.vertical ? parent.verticalCenter : undefined
              anchors.margins: 2
            }

            MouseArea {
              id: itemMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(mouse) {
                if (!window.service) return
                if (mouse.button === Qt.MiddleButton) {
                  window.service.launchNew(slot.modelData)
                } else if (mouse.button === Qt.RightButton) {
                  window.menuItem = slot.modelData
                  window.menuAnchor = itemBox
                } else {
                  window.menuItem = null
                  window.service.activateItem(slot.modelData)
                }
              }
            }
          }
        }
      }
    }
  }
  }

  PopupWindow {
    id: contextMenu
    visible: window.menuItem !== null && window.menuAnchor !== null
    color: "transparent"
    implicitWidth: Math.max(Style.space(180), menuCol.implicitWidth + Style.space(16))
    implicitHeight: menuCol.implicitHeight + Style.space(16)

    anchor {
      window: window
      edges: window.position === "top" ? Edges.Bottom : window.position === "left" ? Edges.Right : window.position === "right" ? Edges.Left : Edges.Top
      gravity: window.position === "top" ? Edges.Bottom : window.position === "left" ? Edges.Right : window.position === "right" ? Edges.Left : Edges.Top
      rect.x: window.menuAnchor ? Math.round(window.contentItem.mapFromItem(window.menuAnchor, 0, 0).x) : 0
      rect.y: window.menuAnchor ? Math.round(window.contentItem.mapFromItem(window.menuAnchor, 0, 0).y) : 0
      rect.width: window.menuAnchor ? Math.round(window.menuAnchor.width) : 1
      rect.height: window.menuAnchor ? Math.round(window.menuAnchor.height) : 1
    }

    BorderSurface {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      borderSpec: Border.surfaceSpec("popup", "border", Commons.Color.popups.border, 1)

      Column {
        id: menuCol
        anchors.centerIn: parent
        width: parent.width - Style.space(12)
        spacing: Style.space(2)

        Text {
          width: parent.width
          padding: Style.space(6)
          text: window.menuItem ? String(window.menuItem.name || "") : ""
          color: Commons.Color.popups.text
          opacity: 0.7
          elide: Text.ElideRight
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.caption
          font.weight: Font.DemiBold
        }

        Repeater {
          model: {
            if (!window.menuItem) return []
            var list = [
              { id: "new", label: "New Window" },
              { id: "pin", label: window.menuItem.pinned ? "Unpin from Dock" : "Pin to Dock" }
            ]
            if (window.menuItem.running) list.push({ id: "quit", label: "Close All Windows" })
            list.push({ id: "layout", label: "Layout Settings..." })
            return list
          }

          Rectangle {
            id: actionRow
            required property var modelData
            width: menuCol.width
            height: Style.space(30)
            radius: Style.cornerRadius
            color: rowHover.containsMouse ? Util.alpha(Commons.Color.accent, 0.22) : "transparent"

            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              text: actionRow.modelData.label
              color: Commons.Color.popups.text
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              id: rowHover
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                var item = window.menuItem
                var act = actionRow.modelData.id
                window.menuItem = null
                if (!window.service) return
                if (act === "new") window.service.launchNew(item)
                else if (act === "pin") window.service.togglePin(item)
                else if (act === "quit") window.service.closeItem(item)
                else if (act === "layout") window.service.openSettings()
              }
            }
          }
        }
      }
    }
  }
}
