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
}
