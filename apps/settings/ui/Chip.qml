import QtQuick
import qs.Commons
import "." as Local

// A pill that does something the moment it is clicked — "Undo all",
// a sort order, a filter. Distinct from the kit's Button, which carries the
// weight of a form control; a chip is the lightest thing that can still be
// pressed, and pages use rows of them where a dropdown would hide the choices.
Rectangle {
  id: chip
  property string text: ""
  property bool on: false
  signal clicked()

  implicitWidth: label.implicitWidth + Style.space(22)
  implicitHeight: Style.space(22)
  radius: Local.Palette.pillRadius
  // Drawn as Welcome draws its pills: a card fill and the palette's hairline,
  // rather than a heavier outline of its own.
  color: chip.on ? Local.Palette.accent
                 : (mouse.containsMouse ? Local.Palette.hover : Local.Palette.card)
  border.width: chip.on ? 0 : Style.spacing.hairline
  border.color: Local.Palette.hairline

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.centerIn: parent
    text: chip.text
    color: chip.on ? Local.Palette.textOnAccent : Local.Palette.foreground
    font.family: Local.Palette.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: chip.clicked()
  }
}
