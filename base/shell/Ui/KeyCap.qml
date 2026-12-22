import QtQuick
import qs.Commons

// A single key, drawn as the key, in the application palette: Settings' and
// Welcome's key legends. Small, low-contrast and all the same size, so a row of
// them reads as one band of chrome rather than as separate objects.
Rectangle {
  id: cap
  property string key: ""

  AppPalette { id: palette }

  implicitWidth: Math.max(Style.space(18), label.implicitWidth + Style.space(10))
  implicitHeight: Style.space(18)
  radius: palette.chipRadius
  color: palette.shade(0.11)

  // Flat, with no edge drawn under it: a line one pixel tall cannot follow the
  // cap's rounded corners, and reads as an underline.

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.centerIn: parent
    text: cap.key
    color: palette.shade(0.8)
    font.family: palette.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
  }
}
