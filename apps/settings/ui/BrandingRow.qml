import QtQuick
import qs.Commons
import qs.Ui
import "." as Local

// Three ways to set one piece of branding, the way the menu offers them:
// type it, point at an image, or put the shipped one back.
Local.SettingRow {
  id: brandingRow
  // "text", "image" or "default" — the caller decides what each one runs.
  signal chose(string variant)

  Row {
    anchors.right: parent.right
    spacing: Style.space(8)

    Local.PillButton {
      text: "Text…"
      foreground: Local.Palette.foreground
      accent: Local.Palette.accent
      fontFamily: Local.Palette.fontFamily
      onClicked: brandingRow.chose("text")
    }

    Local.PillButton {
      text: "Image…"
      foreground: Local.Palette.foreground
      accent: Local.Palette.accent
      fontFamily: Local.Palette.fontFamily
      onClicked: brandingRow.chose("image")
    }

    Local.PillButton {
      text: "Reset"
      foreground: Local.Palette.foreground
      accent: Local.Palette.accent
      fontFamily: Local.Palette.fontFamily
      onClicked: brandingRow.chose("default")
    }
  }
}
