import QtQuick
import qs.Commons
import qs.Ui as Kit
import "." as Local

// The kit's Button, drawn the way Welcome draws its buttons and pills: a
// hairline edge from the palette rather than the theme's form-control border,
// the palette's chip radius, and the chosen one given an accent edge.
// Everything else — the fills, the keyboard focus ring, the hover-cursor state,
// the press, the tooltip — is the kit's, so a page changes nothing but how it looks.
//
// The theme's control border is drawn for forms in a panel, where a button sits
// alone; down a page of rows it was a box around every value and read as more
// lines than content.
Kit.Button {
  id: pill

  bordered: true
  radius: Local.Palette.chipRadius
  foreground: Local.Palette.foreground
  accent: Local.Palette.accent
  fontFamily: Local.Palette.fontFamily
  borderSpec: _showFocusRing ? _focusBorderSpec
    : hot ? _hoverBorderSpec
    : selected ? Border.flat(Local.Palette.accent, Style.space(2))
    : Border.flat(Local.Palette.hairline, Style.spacing.hairline)

  // A color the choice stands for, as a dot before its label (Icons > Folder color shows
  // the exact color each mode gives folders in this theme). Empty: no dot.
  property string swatch: ""
  readonly property real swatchSize: Math.round(fontSize * 1.05)
  readonly property real swatchRoom: swatch !== "" ? swatchSize + Style.spacing.controlGap : 0
  leftAlign: swatch !== ""
  leftPadding: horizontalPadding + swatchRoom
  implicitWidth: _contentNaturalWidth + horizontalPadding * 2 + swatchRoom + _reservedBorderLeft + _reservedBorderRight

  Rectangle {
    visible: pill.swatch !== ""
    x: pill._reservedBorderLeft + pill.horizontalPadding
    anchors.verticalCenter: parent.verticalCenter
    width: pill.swatchSize
    height: width
    radius: width / 2
    color: pill.swatch !== "" ? pill.swatch : "transparent"
    // A hairline ring, so a swatch the color of the page still shows.
    border.width: Style.spacing.hairline
    border.color: Qt.rgba(Local.Palette.foreground.r, Local.Palette.foreground.g, Local.Palette.foreground.b, 0.35)
  }
}
