import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Standalone multi-screen application dock controlled by org.kaizian.dock Service.
// Supports centered floating pills (macOS, elementary) and full-edge panels (Ubuntu),
// across all four edges with always / intellihide / autohide visibility modes.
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

  readonly property bool workspaceOccupied: {
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var tl = list[i]
      if (tl.workspace && tl.workspace.id === workspaceId) return true
    }
    return false
  }

  readonly property bool fullscreenCovered: {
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
  property var menuItem: null
  property var menuAnchor: null

  readonly property bool tucked: {
    if (fullscreenCovered) return true
    if (visibilityMode === "always") return false
    var shouldHide = visibilityMode === "autohide" || (visibilityMode === "intellihide" && workspaceOccupied)
    return shouldHide && !(edgeHovered || dockHovered || menuItem !== null)
  }

  readonly property int gap: panelMode ? 0 : Style.space(8)
  readonly property int pad: Style.space(8)
  readonly property int btnSize: iconSize + Style.space(12)
  readonly property int barThickness: btnSize + pad * 2 + gap * 2

  anchors {
    top: position === "top" || (vertical && panelMode)
    bottom: position === "bottom" || (vertical && panelMode)
    left: position === "left" || (!vertical && panelMode)
    right: position === "right" || (!vertical && panelMode)
  }

  // Keep a thin 4px edge strip mapped when tucked so pointer edge-reveal works.
  implicitWidth: vertical
    ? (tucked ? Math.max(4, barThickness) : barThickness)
    : (panelMode ? 0 : Math.min(screen ? screen.width - gap * 2 : 1200, Math.max(btnSize + pad * 2, contentFlow.implicitWidth + pad * 2 + gap * 2)))
  implicitHeight: !vertical
    ? barThickness
    : (panelMode ? 0 : Math.min(screen ? screen.height - gap * 2 : 800, Math.max(btnSize + pad * 2, contentFlow.implicitHeight + pad * 2 + gap * 2)))

  exclusionMode: visibilityMode === "always" ? ExclusionMode.Auto : ExclusionMode.Ignore
  visible: true
  color: "transparent"
  surfaceFormat.opaque: false
  WlrLayershell.namespace: "kaizian-dock"
  WlrLayershell.layer: WlrLayer.Top

  mask: Region {
    item: window.tucked ? revealStrip : shelf
  }

  Item {
    id: revealStrip
    anchors.top: window.position === "top" ? parent.top : (window.vertical ? parent.top : undefined)
    anchors.bottom: window.position === "bottom" ? parent.bottom : (window.vertical ? parent.bottom : undefined)
    anchors.left: window.position === "left" ? parent.left : (!window.vertical ? parent.left : undefined)
    anchors.right: window.position === "right" ? parent.right : (!window.vertical ? parent.right : undefined)
    width: window.vertical ? 5 : undefined
    height: window.vertical ? undefined : 5

    HoverHandler {
      onHoveredChanged: window.edgeHovered = hovered
    }
  }

  BorderSurface {
    id: shelf
    readonly property int radiusPx: window.panelMode ? 0 : Math.max(Style.cornerRadius + 4, 14)

    anchors.top: window.position === "top" || window.panelMode ? parent.top : undefined
    anchors.bottom: window.position === "bottom" || window.panelMode ? parent.bottom : undefined
    anchors.left: window.position === "left" || window.panelMode ? parent.left : undefined
    anchors.right: window.position === "right" || window.panelMode ? parent.right : undefined
    anchors.horizontalCenter: !window.vertical && !window.panelMode ? parent.horizontalCenter : undefined
    anchors.verticalCenter: window.vertical && !window.panelMode ? parent.verticalCenter : undefined
    anchors.topMargin: window.panelMode ? 0 : window.gap
    anchors.bottomMargin: window.panelMode ? 0 : window.gap
    anchors.leftMargin: window.panelMode ? 0 : window.gap
    anchors.rightMargin: window.panelMode ? 0 : window.gap

    width: window.vertical
      ? window.btnSize + window.pad * 2
      : (window.panelMode ? undefined : Math.min(window.implicitWidth - window.gap * 2, contentFlow.implicitWidth + window.pad * 2))
    height: !window.vertical
      ? window.btnSize + window.pad * 2
      : (window.panelMode ? undefined : Math.min(window.implicitHeight - window.gap * 2, contentFlow.implicitHeight + window.pad * 2))

    radius: radiusPx
    color: Util.alpha(Commons.Color.background, 0.92)
    borderSpec: Border.surfaceSpec("dock", "border", Util.alpha(Commons.Color.foreground, 0.16), 1)
    opacity: window.tucked ? 0 : 1
    visible: opacity > 0

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.InOutCubic } }

    HoverHandler {
      onHoveredChanged: window.dockHovered = hovered
    }

    Grid {
      id: contentFlow
      anchors.centerIn: window.panelMode ? undefined : parent
      anchors.top: window.panelMode && window.vertical ? parent.top : undefined
      anchors.left: window.panelMode && !window.vertical ? parent.left : undefined
      anchors.verticalCenter: window.panelMode && !window.vertical ? parent.verticalCenter : undefined
      anchors.horizontalCenter: window.panelMode && window.vertical ? parent.horizontalCenter : undefined
      anchors.topMargin: window.panelMode && window.vertical ? window.pad : 0
      anchors.leftMargin: window.panelMode && !window.vertical ? window.pad : 0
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
