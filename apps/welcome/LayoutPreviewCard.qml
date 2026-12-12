import QtQuick
import QtQuick.Layouts
import qs.Commons

// Zorin-Appearance-style schematic layout preview card for Welcome.
Rectangle {
  id: card

  required property string layoutId
  required property string title
  required property string tagline
  required property bool selected
  required property color foregroundColor
  required property color surfaceColor
  required property color accentColor
  required property string fontFamily

  signal picked(string id)

  readonly property color mutedColor: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.6)
  readonly property color frameLine: selected
    ? accentColor
    : Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, hover.containsMouse ? 0.34 : 0.16)

  radius: Math.max(Style.space(8), Style.cornerRadius)
  color: selected
    ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.16)
    : (hover.containsMouse ? Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.07) : surfaceColor)
  border.width: selected ? 2 : 1
  border.color: card.frameLine

  Behavior on color { ColorAnimation { duration: 120 } }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.space(8)
    spacing: Style.space(5)

    Rectangle {
      id: screenBox
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(58)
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

      Row {
        anchors.fill: parent
        anchors.topMargin: card.layoutId === "win11" || card.layoutId === "chromeos" || card.layoutId === "compact" || card.layoutId === "cinnamon" ? 7 : 16
        anchors.bottomMargin: card.layoutId === "kaizian" ? 7 : 16
        anchors.leftMargin: card.layoutId === "ubuntu" ? 18 : 7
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

      // Top bar (kaizian, macos, ubuntu, elementary)
      Rectangle {
        visible: card.layoutId === "kaizian" || card.layoutId === "macos" || card.layoutId === "ubuntu" || card.layoutId === "elementary"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 4
        height: 8
        radius: 3
        color: screenBox.chrome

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
          width: card.layoutId === "elementary" ? 10 : 16
          height: 4
          radius: 2
          color: card.foregroundColor
          opacity: 0.45
        }
      }

      // Floating bottom dock (macos, elementary)
      Rectangle {
        visible: card.layoutId === "macos" || card.layoutId === "elementary"
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: card.layoutId === "macos" ? 52 : 42
        height: 10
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
              width: 4.5
              height: 4.5
              radius: 1.5
              color: index === 1 ? screenBox.chromeStrong : card.foregroundColor
              opacity: index === 1 ? 1 : 0.72
            }
          }
        }
      }

      // Full-height left dock (ubuntu)
      Rectangle {
        visible: card.layoutId === "ubuntu"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.topMargin: 14
        anchors.bottomMargin: 4
        anchors.leftMargin: 4
        width: 10
        radius: 3
        color: screenBox.chrome

        Column {
          anchors.top: parent.top
          anchors.topMargin: 4
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 2.5
          Repeater {
            model: 5
            Rectangle {
              required property int index
              width: 4.5
              height: 4.5
              radius: 1.5
              color: index === 0 ? screenBox.chromeStrong : card.foregroundColor
              opacity: index === 0 ? 1 : 0.75
            }
          }
        }
      }

      // Full-width bottom panel (win11, chromeos, cinnamon)
      Rectangle {
        visible: card.layoutId === "win11" || card.layoutId === "chromeos" || card.layoutId === "cinnamon"
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 4
        height: 10
        radius: 3
        color: screenBox.chrome

        Row {
          anchors.left: parent.left
          anchors.leftMargin: 4
          anchors.verticalCenter: parent.verticalCenter
          spacing: 3

          Rectangle {
            width: card.layoutId === "win11" ? 9 : 5
            height: 4.5
            radius: 1.5
            color: card.layoutId === "win11" ? card.foregroundColor : screenBox.chromeStrong
            opacity: card.layoutId === "win11" ? 0.55 : 1
          }
          Rectangle {
            visible: card.layoutId === "cinnamon"
            width: 16
            height: 4.5
            radius: 1.5
            color: card.foregroundColor
            opacity: 0.7
          }
          Rectangle {
            visible: card.layoutId === "cinnamon"
            width: 16
            height: 4.5
            radius: 1.5
            color: card.foregroundColor
            opacity: 0.45
          }
        }

        Row {
          visible: card.layoutId === "win11" || card.layoutId === "chromeos"
          anchors.centerIn: parent
          spacing: 3
          Repeater {
            model: 5
            Rectangle {
              required property int index
              width: 4.5
              height: 4.5
              radius: 1.5
              color: (card.layoutId === "win11" && index === 0) ? screenBox.chromeStrong : card.foregroundColor
              opacity: (card.layoutId === "win11" && index === 0) ? 1 : 0.75
            }
          }
        }

        Rectangle {
          anchors.right: parent.right
          anchors.rightMargin: 4
          anchors.verticalCenter: parent.verticalCenter
          width: 16
          height: 4
          radius: 2
          color: card.foregroundColor
          opacity: 0.55
        }
      }

      // Compact centered bottom island (compact)
      Rectangle {
        visible: card.layoutId === "compact"
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.round(parent.width * 0.64)
        height: 10
        radius: 5
        color: screenBox.chrome
        border.width: 1
        border.color: screenBox.tileBorder

        Row {
          anchors.centerIn: parent
          spacing: 2.5
          Rectangle { width: 4.5; height: 4.5; radius: 2; color: screenBox.chromeStrong }
          Rectangle { width: 4.5; height: 4.5; radius: 1.5; color: card.foregroundColor; opacity: 0.8 }
          Rectangle { width: 4.5; height: 4.5; radius: 1.5; color: card.foregroundColor; opacity: 0.8 }
          Rectangle { width: 4.5; height: 4.5; radius: 1.5; color: card.foregroundColor; opacity: 0.8 }
          Rectangle { width: 9; height: 4; radius: 2; color: card.foregroundColor; opacity: 0.6 }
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
        font.pixelSize: Style.font.subtitle
        font.weight: card.selected ? Font.DemiBold : Font.Medium
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        text: card.tagline
        color: card.mutedColor
        font.family: card.fontFamily
        font.pixelSize: Style.font.bodySmall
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
