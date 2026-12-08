import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// In-bar taskbar widget backing Windows 11, ChromeOS, Compact Island, and Cinnamon
// presets. Reads live items and config directly from the org.kaizian.dock service.
BarWidget {
  id: root
  moduleName: "org.kaizian.dock"

  readonly property var dockService: root.bar && root.bar.shell
    && typeof root.bar.shell.serviceFor === "function"
    ? root.bar.shell.serviceFor("org.kaizian.dock") : null

  readonly property var items: dockService ? dockService.items : []
  readonly property bool showLabels: !!dockService && dockService.taskbarShowLabels === true
  readonly property int iconSize: Math.max(16, Math.min(34, Math.round(root.barSize - Style.space(8))))
  readonly property color fgColor: root.bar ? root.bar.barForeground : Commons.Color.foreground
  readonly property color accentColor: root.bar ? root.bar.urgent : Commons.Color.accent
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family

  visible: items.length > 0
  implicitWidth: visible ? (root.vertical ? root.barSize : flow.implicitWidth) : 0
  implicitHeight: visible ? (root.vertical ? flow.implicitHeight : root.barSize) : 0

  property var menuItem: null
  property var menuAnchor: null

  GridLayout {
    id: flow
    anchors.centerIn: parent
    columns: root.vertical ? 1 : Math.max(1, root.items.length)
    columnSpacing: Style.space(2)
    rowSpacing: Style.space(2)

    Repeater {
      model: root.items

      Rectangle {
        id: btn
        required property var modelData
        readonly property bool labeled: !root.vertical && root.showLabels && modelData.running
        readonly property int cellH: root.vertical
          ? Math.max(Style.space(28), root.iconSize + Style.space(10))
          : Math.max(Style.space(22), root.barSize - Style.space(4))
        readonly property int cellW: root.vertical
          ? Math.max(Style.space(22), root.barSize - Style.space(4))
          : (labeled
            ? Math.min(Style.space(160), Math.max(Style.space(76), appLabel.implicitWidth + root.iconSize + Style.space(22)))
            : Math.max(Style.space(26), root.iconSize + Style.space(10)))

        Layout.preferredWidth: cellW
        Layout.preferredHeight: cellH
        radius: Math.max(Style.cornerRadius, 6)
        color: modelData.active
          ? Util.alpha(root.accentColor, 0.2)
          : (mouse.containsMouse ? Util.alpha(root.fgColor, 0.12)
            : (labeled ? Util.alpha(root.fgColor, 0.06) : "transparent"))
        border.width: labeled && modelData.active ? 1 : 0
        border.color: Util.alpha(root.accentColor, 0.5)

        Row {
          x: btn.labeled ? Style.space(7) : Math.round((parent.width - width) / 2)
          y: Math.round((parent.height - height) / 2)
          spacing: Style.space(6)

          Image {
            anchors.verticalCenter: parent.verticalCenter
            width: root.iconSize
            height: root.iconSize
            source: root.dockService ? root.dockService.iconSourceFor(btn.modelData.icon) : ""
            onStatusChanged: if (status === Image.Error && root.dockService) root.dockService.iconFailed(source)
            // Theme Sync's icons are 256-pixel pictures inside an SVG. Asked for at their final
            // size they are shrunk in one rough step, with jagged edges: take them four times as
            // large and let mipmaps bring them down.
            sourceSize.width: Math.round(width * Screen.devicePixelRatio) * 4
            sourceSize.height: Math.round(height * Screen.devicePixelRatio) * 4
            smooth: true
            mipmap: true
            fillMode: Image.PreserveAspectFit
            asynchronous: true
          }

          Text {
            id: appLabel
            visible: btn.labeled
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Style.space(98), implicitWidth)
            elide: Text.ElideRight
            text: String(btn.modelData.name || "")
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: btn.modelData.active ? Font.DemiBold : Font.Normal
          }
        }

        // Running / focused indicator dot or underline.
        Rectangle {
          visible: btn.modelData.running && !btn.labeled
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 1
          anchors.horizontalCenter: parent.horizontalCenter
          width: btn.modelData.active ? Style.space(12) : Style.space(5)
          height: 3
          radius: 1.5
          color: btn.modelData.active ? root.accentColor : root.fgColor
          opacity: btn.modelData.active ? 1 : 0.65
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
          cursorShape: Qt.PointingHandCursor
          onEntered: if (root.bar && typeof root.bar.showTooltip === "function" && !btn.labeled)
            root.bar.showTooltip(btn, String(btn.modelData.name || ""))
          onExited: if (root.bar && typeof root.bar.hideTooltip === "function")
            root.bar.hideTooltip(btn)
          onClicked: function(m) {
            if (!root.dockService) return
            if (m.button === Qt.MiddleButton) {
              root.dockService.launchNew(btn.modelData)
            } else if (m.button === Qt.RightButton) {
              root.menuItem = btn.modelData
              root.menuAnchor = btn
            } else {
              root.menuItem = null
              root.dockService.activateItem(btn.modelData)
            }
          }
        }
      }
    }
  }

  PopupWindow {
    id: contextMenu
    visible: root.menuItem !== null && root.menuAnchor !== null
    color: "transparent"
    implicitWidth: Math.max(Style.space(180), menuCol.implicitWidth + Style.space(16))
    implicitHeight: menuCol.implicitHeight + Style.space(16)

    anchor {
      window: root.QsWindow ? root.QsWindow.window : null
      edges: root.bar && root.bar.position === "top" ? Edges.Bottom : Edges.Top
      gravity: root.bar && root.bar.position === "top" ? Edges.Bottom : Edges.Top
      rect.x: root.menuAnchor && anchor.window
        ? Math.round(anchor.window.contentItem.mapFromItem(root.menuAnchor, 0, 0).x) : 0
      rect.y: root.menuAnchor && anchor.window
        ? Math.round(anchor.window.contentItem.mapFromItem(root.menuAnchor, 0, 0).y) : 0
      rect.width: root.menuAnchor ? Math.round(root.menuAnchor.width) : 1
      rect.height: root.menuAnchor ? Math.round(root.menuAnchor.height) : 1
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

        Repeater {
          model: {
            if (!root.menuItem) return []
            var list = [
              { id: "new", label: "New Window" },
              { id: "pin", label: root.menuItem.pinned ? "Unpin" : "Pin to Taskbar" }
            ]
            if (root.menuItem.running) list.push({ id: "quit", label: "Close All" })
            return list
          }

          Rectangle {
            id: actionRow
            required property var modelData
            width: menuCol.width
            height: Style.space(28)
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
                var item = root.menuItem
                var act = actionRow.modelData.id
                root.menuItem = null
                if (!root.dockService) return
                if (act === "new") root.dockService.launchNew(item)
                else if (act === "pin") root.dockService.togglePin(item)
                else if (act === "quit") root.dockService.closeItem(item)
              }
            }
          }
        }
      }
    }
  }
}
