import QtQuick
import QtQuick.Layouts
import qs.Commons

// Clickable Zorin-Appearance-style schematic desktop layout card: a monitor
// wireframe with the bar, dock or taskbar and windows of one layout preset, in
// the theme's colors. Settings' System Layout page and Welcome's Layout page.
Rectangle {
  id: card

  required property string layoutId
  required property string title
  required property string tagline
  required property bool selected
  AppPalette { id: palette }
  property color foregroundColor: palette.foreground
  property color surfaceColor: palette.surface
  property color accentColor: palette.accent
  property string fontFamily: palette.fontFamily

  signal picked(string id)

  readonly property color mutedColor: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.62)
  readonly property color frameLine: selected
    ? accentColor
    : Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, hover.containsMouse ? 0.34 : 0.16)

  radius: Style.space(10)
  color: selected
    ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.14)
    : (hover.containsMouse ? Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.06) : surfaceColor)
  border.width: selected ? 2 : 1
  border.color: card.frameLine

  Behavior on color { ColorAnimation { duration: 120 } }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.space(8)
    spacing: Style.space(5)

    // Mini monitor wireframe.
    Rectangle {
      id: screenBox
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(62)
      radius: Style.space(6)
      color: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.04)
      border.width: 1
      border.color: card.selected
        ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.55)
        : Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.18)

      readonly property color chrome: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.20)
      readonly property color chromeStrong: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, card.selected ? 0.90 : 0.65)
      readonly property color tileBg: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.07)
      readonly property color tileBorder: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.14)

      // Subtle tiled window panes in background so the layout frame stands out.
      Row {
        anchors.fill: parent
        anchors.topMargin: card.layoutId === "win11" || card.layoutId === "chromeos" || card.layoutId === "compact" || card.layoutId === "cinnamon" ? 7 : 18
        anchors.bottomMargin: card.layoutId === "kaizian" ? 7 : 18
        anchors.leftMargin: card.layoutId === "ubuntu" ? 19 : 7
        anchors.rightMargin: 7
        spacing: 4

        Rectangle {
          width: (parent.width - 4) * 0.54
          height: parent.height
          radius: 3
          color: screenBox.tileBg
          border.width: 1
          border.color: screenBox.tileBorder
        }
        Rectangle {
          width: (parent.width - 4) * 0.46
          height: parent.height
          radius: 3
          color: screenBox.tileBg
          border.width: 1
          border.color: screenBox.tileBorder
        }
      }

      // ---- TOP BAR (kaizian, macos, ubuntu, elementary) ----
      Rectangle {
        visible: card.layoutId === "kaizian" || card.layoutId === "macos" || card.layoutId === "ubuntu" || card.layoutId === "elementary"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 4
        height: 9
        radius: 3
        color: screenBox.chrome

        // Left dot/menu + clock center dot + right tray dots.
        Rectangle {
          visible: card.layoutId !== "ubuntu"
          anchors.left: parent.left
          anchors.leftMargin: 3
          anchors.verticalCenter: parent.verticalCenter
          width: card.layoutId === "kaizian" ? 12 : 8
          height: 4
          radius: 2
          color: screenBox.chromeStrong
        }
        Rectangle {
          anchors.centerIn: parent
          width: card.layoutId === "elementary" ? 16 : 12
          height: 4
          radius: 2
          color: card.foregroundColor
          opacity: 0.65
        }
        Rectangle {
          anchors.right: parent.right
          anchors.rightMargin: 3
          anchors.verticalCenter: parent.verticalCenter
          width: card.layoutId === "elementary" ? 10 : 18
          height: 4
          radius: 2
          color: card.foregroundColor
          opacity: 0.45
        }
      }

      // ---- FLOATING BOTTOM DOCK (macos, elementary) ----
      Rectangle {
        visible: card.layoutId === "macos" || card.layoutId === "elementary"
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: card.layoutId === "macos" ? 56 : 44
        height: 11
        radius: 4
        color: screenBox.chrome
        border.width: 1
        border.color: screenBox.tileBorder

        Row {
          anchors.centerIn: parent
          spacing: 3
          Repeater {
            model: card.layoutId === "macos" ? 5 : 4
            Rectangle {
              required property int index
              width: 5
              height: 5
              radius: 1.5
              color: index === 1 ? screenBox.chromeStrong : card.foregroundColor
              opacity: index === 1 ? 1 : 0.72
            }
          }
        }
      }

      // ---- FULL-HEIGHT LEFT DOCK (ubuntu) ----
      Rectangle {
        visible: card.layoutId === "ubuntu"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.topMargin: 15
        anchors.bottomMargin: 4
        anchors.leftMargin: 4
        width: 11
        radius: 3
        color: screenBox.chrome

        Column {
          anchors.top: parent.top
          anchors.topMargin: 4
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 3
          Repeater {
            model: 5
            Rectangle {
              required property int index
              width: 5
              height: 5
              radius: 1.5
              color: index === 0 ? screenBox.chromeStrong : card.foregroundColor
              opacity: index === 0 ? 1 : 0.75
            }
          }
        }
      }

      // ---- FULL-WIDTH BOTTOM PANEL (win11, chromeos, cinnamon) ----
      Rectangle {
        visible: card.layoutId === "win11" || card.layoutId === "chromeos" || card.layoutId === "cinnamon"
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 4
        height: 11
        radius: 3
        color: screenBox.chrome

        // Left group: launcher dot (chromeos) or menu + labeled tasks (cinnamon) or workspaces (win11).
        Row {
          anchors.left: parent.left
          anchors.leftMargin: 4
          anchors.verticalCenter: parent.verticalCenter
          spacing: 3

          Rectangle {
            width: card.layoutId === "win11" ? 10 : 6
            height: 5
            radius: 1.5
            color: card.layoutId === "win11" ? card.foregroundColor : screenBox.chromeStrong
            opacity: card.layoutId === "win11" ? 0.55 : 1
          }
          Rectangle {
            visible: card.layoutId === "cinnamon"
            width: 18
            height: 5
            radius: 1.5
            color: card.foregroundColor
            opacity: 0.7
          }
          Rectangle {
            visible: card.layoutId === "cinnamon"
            width: 18
            height: 5
            radius: 1.5
            color: card.foregroundColor
            opacity: 0.45
          }
        }

        // Centered app icons (win11, chromeos).
        Row {
          visible: card.layoutId === "win11" || card.layoutId === "chromeos"
          anchors.centerIn: parent
          spacing: 3
          Repeater {
            model: 5
            Rectangle {
              required property int index
              width: 5
              height: 5
              radius: 1.5
              color: (card.layoutId === "win11" && index === 0) ? screenBox.chromeStrong : card.foregroundColor
              opacity: (card.layoutId === "win11" && index === 0) ? 1 : 0.75
            }
          }
        }

        // Right tray & clock.
        Rectangle {
          anchors.right: parent.right
          anchors.rightMargin: 4
          anchors.verticalCenter: parent.verticalCenter
          width: 18
          height: 4
          radius: 2
          color: card.foregroundColor
          opacity: 0.55
        }
      }

      // ---- COMPACT FLOATING BOTTOM ISLAND (compact) ----
      Rectangle {
        visible: card.layoutId === "compact"
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.round(parent.width * 0.64)
        height: 11
        radius: 5
        color: screenBox.chrome
        border.width: 1
        border.color: screenBox.tileBorder

        Row {
          anchors.centerIn: parent
          spacing: 3
          Rectangle { width: 5; height: 5; radius: 2; color: screenBox.chromeStrong }
          Rectangle { width: 5; height: 5; radius: 1.5; color: card.foregroundColor; opacity: 0.8 }
          Rectangle { width: 5; height: 5; radius: 1.5; color: card.foregroundColor; opacity: 0.8 }
          Rectangle { width: 5; height: 5; radius: 1.5; color: card.foregroundColor; opacity: 0.8 }
          Rectangle { width: 10; height: 4; radius: 2; color: card.foregroundColor; opacity: 0.6 }
          Rectangle { width: 8; height: 4; radius: 2; color: card.foregroundColor; opacity: 0.45 }
        }
      }
    }

    Column {
      Layout.fillWidth: true
      spacing: Style.space(2)

      Text {
        width: parent.width
        text: card.title
        color: card.foregroundColor
        font.family: card.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.weight: card.selected ? Font.DemiBold : Font.Medium
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        text: card.tagline
        color: card.mutedColor
        font.family: card.fontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }
  }

  MouseArea {
    id: hover
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: card.picked(card.layoutId)
  }
}
