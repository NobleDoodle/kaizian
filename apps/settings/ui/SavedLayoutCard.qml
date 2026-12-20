import QtQuick
import QtQuick.Layouts
import qs.Commons
import "." as Local

// A saved layout (or the unsaved one on screen) as a card beside the presets: a schematic
// screen drawn from where its bar and dock are, rather than from a preset's id as
// LayoutPreviewCard draws, its name, and Rename and Delete under it.
Rectangle {
  id: card

  property string layoutId: ""
  property string title: ""
  property string tagline: ""
  property bool selected: false
  // Unreadable on disk: it can only be deleted.
  property bool broken: false
  // The card for what is on screen when it matches nothing: it has no file to act on.
  property bool showActions: true
  property bool renaming: false

  // Where things are, from the layout itself.
  property string barPosition: "top"
  property bool barCompact: false
  property bool taskbar: false
  property bool dockEnabled: false
  property string dockPosition: "bottom"
  property string dockMode: "floating"

  signal picked(string id)
  signal renameRequested(string id)
  signal deleteRequested(string id)

  readonly property color foregroundColor: Local.Palette.foreground
  readonly property color accentColor: Local.Palette.accent
  readonly property color mutedColor: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.62)

  radius: Style.space(10)
  color: selected
    ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.14)
    : (hover.containsMouse && !broken ? Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.06) : Local.Palette.surface)
  border.width: selected ? 2 : 1
  border.color: selected
    ? accentColor
    : Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, hover.containsMouse ? 0.34 : 0.16)

  Behavior on color { ColorAnimation { duration: 120 } }

  // Under the buttons, so Rename and Delete are not also a load.
  MouseArea {
    id: hover
    anchors.fill: parent
    hoverEnabled: true
    enabled: !card.broken
    cursorShape: card.broken ? Qt.ArrowCursor : Qt.PointingHandCursor
    onClicked: card.picked(card.layoutId)
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.space(8)
    spacing: Style.space(5)

    Rectangle {
      id: screenBox
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(62)
      radius: Style.space(6)
      color: Qt.rgba(card.foregroundColor.r, card.foregroundColor.g, card.foregroundColor.b, 0.04)
      border.width: 1
      border.color: card.selected
        ? Qt.rgba(card.accentColor.r, card.accentColor.g, card.accentColor.b, 0.55)
        : Qt.rgba(card.foregroundColor.r, card.foregroundColor.g, card.foregroundColor.b, 0.18)
      opacity: card.broken ? 0.4 : 1

      readonly property color chrome: Qt.rgba(card.foregroundColor.r, card.foregroundColor.g, card.foregroundColor.b, 0.20)
      readonly property color chromeStrong: Qt.rgba(card.accentColor.r, card.accentColor.g, card.accentColor.b, card.selected ? 0.90 : 0.65)
      readonly property color tileBg: Qt.rgba(card.foregroundColor.r, card.foregroundColor.g, card.foregroundColor.b, 0.07)
      readonly property color tileBorder: Qt.rgba(card.foregroundColor.r, card.foregroundColor.g, card.foregroundColor.b, 0.14)

      readonly property int edge: 4
      readonly property int thick: 10
      readonly property bool barVertical: card.barPosition === "left" || card.barPosition === "right"
      readonly property bool dockVertical: card.dockPosition === "left" || card.dockPosition === "right"
      // How far in from each side the bar takes, then the dock after it on the same side.
      function barInset(side) { return card.barPosition === side ? thick + 3 : 0 }
      function dockInset(side) { return card.dockEnabled && card.dockPosition === side ? thick + 3 : 0 }

      // The windows, in what is left.
      Row {
        anchors.fill: parent
        anchors.topMargin: screenBox.edge + screenBox.barInset("top") + screenBox.dockInset("top")
        anchors.bottomMargin: screenBox.edge + screenBox.barInset("bottom") + screenBox.dockInset("bottom")
        anchors.leftMargin: screenBox.edge + screenBox.barInset("left") + screenBox.dockInset("left")
        anchors.rightMargin: screenBox.edge + screenBox.barInset("right") + screenBox.dockInset("right")
        spacing: 4
        Repeater {
          model: [0.54, 0.46]
          Rectangle {
            required property var modelData
            width: Math.max(0, (parent.width - 4) * modelData)
            height: parent.height
            radius: 3
            color: screenBox.tileBg
            border.width: 1
            border.color: screenBox.tileBorder
          }
        }
      }

      // The bar: a strip along its edge, or a short island in the middle of it.
      Rectangle {
        id: bar
        readonly property real along: screenBox.barVertical ? screenBox.height - screenBox.edge * 2 : screenBox.width - screenBox.edge * 2
        width: screenBox.barVertical ? screenBox.thick : (card.barCompact ? Math.round(along * 0.64) : along)
        height: screenBox.barVertical ? (card.barCompact ? Math.round(along * 0.64) : along) : screenBox.thick
        x: card.barPosition === "right" ? screenBox.width - screenBox.edge - width
          : card.barPosition === "left" ? screenBox.edge : Math.round((screenBox.width - width) / 2)
        y: card.barPosition === "bottom" ? screenBox.height - screenBox.edge - height
          : card.barPosition === "top" ? screenBox.edge : Math.round((screenBox.height - height) / 2)
        radius: card.barCompact ? 5 : 3
        color: screenBox.chrome
        border.width: card.barCompact ? 1 : 0
        border.color: screenBox.tileBorder

        // Menu at the start, apps in the middle when the taskbar is on it, tray at the end.
        Grid {
          anchors.fill: parent
          anchors.margins: 3
          flow: screenBox.barVertical ? Grid.TopToBottom : Grid.LeftToRight
          columns: screenBox.barVertical ? 1 : 3
          rows: screenBox.barVertical ? 3 : 1
          Item {
            width: screenBox.barVertical ? parent.width : (parent.width) / 3
            height: screenBox.barVertical ? (parent.height) / 3 : parent.height
            Rectangle { width: 6; height: 4; radius: 2; color: screenBox.chromeStrong; anchors.left: screenBox.barVertical ? undefined : parent.left; anchors.top: screenBox.barVertical ? parent.top : undefined; anchors.horizontalCenter: screenBox.barVertical ? parent.horizontalCenter : undefined; anchors.verticalCenter: screenBox.barVertical ? undefined : parent.verticalCenter }
          }
          Item {
            width: screenBox.barVertical ? parent.width : (parent.width) / 3
            height: screenBox.barVertical ? (parent.height) / 3 : parent.height
            Grid {
              anchors.centerIn: parent
              columns: screenBox.barVertical ? 1 : 4
              spacing: 2
              Repeater {
                model: card.taskbar ? 4 : 1
                Rectangle {
                  width: card.taskbar ? 4 : (screenBox.barVertical ? 4 : 12)
                  height: card.taskbar ? 4 : (screenBox.barVertical ? 10 : 4)
                  radius: 1.5
                  color: card.foregroundColor
                  opacity: 0.65
                }
              }
            }
          }
          Item {
            width: screenBox.barVertical ? parent.width : (parent.width) / 3
            height: screenBox.barVertical ? (parent.height) / 3 : parent.height
            Rectangle { width: screenBox.barVertical ? 4 : 14; height: screenBox.barVertical ? 12 : 4; radius: 2; color: card.foregroundColor; opacity: 0.45; anchors.right: screenBox.barVertical ? undefined : parent.right; anchors.bottom: screenBox.barVertical ? parent.bottom : undefined; anchors.horizontalCenter: screenBox.barVertical ? parent.horizontalCenter : undefined; anchors.verticalCenter: screenBox.barVertical ? undefined : parent.verticalCenter }
          }
        }
      }

      // The dock: a pill in the middle of its edge, or a panel the length of it, inside the bar
      // when they share the edge.
      Rectangle {
        visible: card.dockEnabled
        readonly property real along: screenBox.dockVertical ? screenBox.height - screenBox.edge * 2 : screenBox.width - screenBox.edge * 2
        readonly property real length: card.dockMode === "panel" ? along : Math.min(along, 48)
        readonly property real inset: screenBox.edge + screenBox.barInset(card.dockPosition)
        width: screenBox.dockVertical ? screenBox.thick : length
        height: screenBox.dockVertical ? length : screenBox.thick
        x: card.dockPosition === "right" ? screenBox.width - inset - width
          : card.dockPosition === "left" ? inset : Math.round((screenBox.width - width) / 2)
        y: card.dockPosition === "bottom" ? screenBox.height - inset - height
          : card.dockPosition === "top" ? inset : Math.round((screenBox.height - height) / 2)
        radius: card.dockMode === "panel" ? 3 : 4
        color: screenBox.chrome
        border.width: 1
        border.color: screenBox.tileBorder

        Grid {
          anchors.centerIn: parent
          columns: screenBox.dockVertical ? 1 : 5
          spacing: 3
          Repeater {
            model: 4
            Rectangle {
              required property int index
              width: 5
              height: 5
              radius: 1.5
              color: index === 0 ? screenBox.chromeStrong : card.foregroundColor
              opacity: index === 0 ? 1 : 0.72
            }
          }
        }
      }
    }

    Column {
      Layout.fillWidth: true
      spacing: Style.space(2)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: card.title
        color: card.foregroundColor
        font.family: Local.Palette.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.weight: card.selected ? Font.DemiBold : Font.Medium
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: card.tagline
        color: card.broken ? Local.Palette.bad : card.mutedColor
        font.family: Local.Palette.fontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    Row {
      visible: card.showActions
      spacing: Style.space(6)
      Local.Chip {
        visible: !card.broken
        text: card.renaming ? "Renaming…" : "Rename"
        on: card.renaming
        onClicked: card.renameRequested(card.layoutId)
      }
      Local.Chip {
        text: "Delete"
        onClicked: card.deleteRequested(card.layoutId)
      }
    }
  }
}
