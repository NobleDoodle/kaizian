import QtQuick
import qs.Commons

// The kit's Button as Settings and Welcome draw their buttons and pills, in the
// application palette: a hairline edge rather than the theme's form-control
// border, the palette's chip radius, and the chosen one given an accent edge.
// Everything else — the fills, the keyboard focus ring, the hover-cursor state,
// the press, the tooltip — is the kit's, so a page changes nothing but how it looks.
//
// The theme's control border is drawn for forms in a panel, where a button sits
// alone; down a page of rows it was a box around every value and read as more
// lines than content.
Button {
  id: pill

  AppPalette { id: palette }

  bordered: true
  radius: palette.chipRadius
  foreground: palette.foreground
  accent: palette.accent
  fontFamily: palette.fontFamily
  borderSpec: _showFocusRing ? _focusBorderSpec
    : hot ? _hoverBorderSpec
    : selected ? Border.flat(palette.accent, Style.space(2))
    : Border.flat(palette.hairline, Style.spacing.hairline)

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
    border.color: Qt.rgba(palette.foreground.r, palette.foreground.g, palette.foreground.b, 0.35)
  }
}
