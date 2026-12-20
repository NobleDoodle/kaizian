pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import "." as Local

// A window with the title bar as Settings > Windows > Title bars has it: the corner, the
// buttons shown, the style and where the title sits, in the current theme's colors. Two
// windows, the focused one in front, as Circles grays an unfocused window's buttons.
//
// The sizes, gaps, order, symbols and colors are the ones ~/.config/hypr/kaizian-titlebars.lua
// gives kaizian-hyprbars; change one and change the other. kaizian-hyprbars draws each button
// as a circle of its size, with the symbol at 0.62 of it.
Item {
  id: root

  property string corner: "right"        // right | left
  property string buttonStyle: "kaizian" // kaizian | circles | gnome
  property string circleColors: "classic" // classic (red, yellow, green) | theme (accent tones)
  property string titleAlign: "center"   // center | left
  property int barHeight: 30
  property bool showClose: true
  property bool showMinimize: true
  property bool showMaximize: true
  property bool showTile: false
  // #rrggbb each: background and foreground (the bar's), red, yellow, green, blue and accent.
  property var colors: ({})

  readonly property bool atLeft: corner === "left"
  readonly property color barColor: hex(colors.background, "#150a1a")
  readonly property color titleColor: hex(colors.foreground, "#d9cee8")

  function hex(value, fallback) { return String(value || "").match(/^#[0-9a-fA-F]{6}$/) ? String(value) : fallback }
  function luminance(c) { return (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) * 255 }
  function withAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
  // A tone of the accent for Circles' theme colors: its hue turned by `turn` degrees,
  // saturation at least 0.45, lightness kept where it shows on the bar (accent_tone in
  // kaizian-titlebars.lua).
  function accentTone(turn) {
    const accent = Qt.color(hex(colors.accent, "#9d7bec"))
    const hue = ((Math.max(accent.hslHue, 0) + turn / 360) % 1 + 1) % 1
    const sat = Math.max(accent.hslSaturation, 0.45)
    const light = luminance(barColor) > 140
      ? Math.max(0.38, Math.min(accent.hslLightness, 0.55))
      : Math.max(0.55, Math.min(accent.hslLightness, 0.72))
    return Qt.hsla(hue, sat, light, 1)
  }

  readonly property var look: {
    var h = barHeight
    if (buttonStyle === "circles") {
      const size = Math.max(12, Math.min(20, Math.floor(h * 0.46 + 0.5)))
      return { size: size, padding: Math.max(8, Math.floor((h - size) / 2 + 0.5)), gap: Math.max(6, Math.floor(size * 0.55 + 0.5)), onHover: true }
    }
    if (buttonStyle === "gnome")
      return { size: Math.max(16, h - 8), padding: 6, gap: 6, onHover: false }
    return { size: h, padding: 4, gap: 0, onHover: false }
  }

  // The first is the one in the corner, as in kaizian-titlebars.lua.
  readonly property var buttons: {
    var order = atLeft ? ["close", "minimize", "maximize", "tile"] : ["close", "maximize", "minimize", "tile"]
    var shown = { close: showClose, minimize: showMinimize, maximize: showMaximize, tile: showTile }
    var circles = circleColors === "theme"
      ? { close: accentTone(30), minimize: accentTone(0), maximize: accentTone(-30), tile: accentTone(-60) }
      : { close: hex(colors.red, "#e5534b"), minimize: hex(colors.yellow, "#e2b04a"), maximize: hex(colors.green, "#57ab5a"), tile: hex(colors.blue, "#539bf5") }
    var glyphs = buttonStyle === "kaizian"
      ? { close: "󰖭", minimize: "󰖰", maximize: "󰖯", tile: "󰕴" }
      : { close: "󰅖", minimize: "󰍴", maximize: buttonStyle === "circles" ? "󰐕" : "󰄱", tile: "󰕴" }
    var out = []
    for (let i = 0; i < order.length; i++) {
      const kind = order[i]
      if (!shown[kind]) continue
      out.push({ kind: kind, glyph: glyphs[kind], circle: circles[kind] })
    }
    return out
  }

  implicitWidth: parent ? parent.width : 480
  implicitHeight: Style.space(20) + root.barHeight + Style.space(58) + Style.space(6)

  component PreviewWindow: Rectangle {
    id: win
    property bool focused: true
    property bool hovered: buttonArea.hovered
    width: Math.min(root.width - Style.space(24), 420)
    height: root.barHeight + Style.space(58)
    radius: Style.space(8)
    clip: true
    color: Qt.darker(root.barColor, 1.18)
    border.width: 1
    border.color: root.withAlpha(root.titleColor, win.focused ? 0.22 : 0.12)

    // The bar, filled as kaizian-titlebars.lua fills it (a little see-through).
    Rectangle {
      id: bar
      width: parent.width
      height: root.barHeight
      color: root.withAlpha(root.barColor, 0.94)

      Text {
        id: title
        textFormat: Text.PlainText
        text: "Files"
        color: root.titleColor
        font.family: Local.Palette.fontFamily
        font.pixelSize: 12
        anchors.verticalCenter: parent.verticalCenter
        x: root.titleAlign === "left"
          ? root.look.padding + (root.atLeft ? buttonRow.width + root.look.gap : 0)
          : (bar.width - width) / 2
      }

      Row {
        id: buttonRow
        layoutDirection: root.atLeft ? Qt.LeftToRight : Qt.RightToLeft
        spacing: root.look.gap
        anchors.verticalCenter: parent.verticalCenter
        x: root.atLeft ? root.look.padding : bar.width - root.look.padding - width

        Repeater {
          model: root.buttons
          delegate: Rectangle {
            id: button
            required property var modelData
            readonly property color fill: root.buttonStyle === "circles"
              ? (win.focused ? modelData.circle : root.withAlpha(root.titleColor, 0.25))
              : root.buttonStyle === "gnome" ? root.withAlpha(root.titleColor, 0.12) : "transparent"
            width: root.look.size
            height: root.look.size
            radius: width / 2
            color: button.fill

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: button.modelData.glyph
              visible: !root.look.onHover || win.hovered
              color: root.buttonStyle !== "circles" ? root.titleColor
                : root.luminance(button.fill) > 110 ? Qt.rgba(0, 0, 0, 0.63) : Qt.rgba(1, 1, 1, 0.82)
              font.family: Local.Palette.fontFamily
              font.pixelSize: Math.round(root.look.size * 0.62)
            }
          }
        }

        HoverHandler { id: buttonArea }
      }
    }

    // The window's content, sketched.
    Column {
      x: Style.space(14)
      y: root.barHeight + Style.space(12)
      spacing: Style.space(8)
      Repeater {
        model: [0.62, 0.44, 0.52]
        delegate: Rectangle {
          required property real modelData
          width: win.width * modelData
          height: Style.space(6)
          radius: height / 2
          color: root.withAlpha(root.titleColor, 0.10)
        }
      }
    }
  }

  // Behind: a window that is not focused.
  PreviewWindow {
    id: back
    focused: false
    opacity: 0.82
    x: root.atLeft ? Style.space(24) : 0
    y: 0
  }
  // In front: the focused one.
  PreviewWindow {
    focused: true
    x: root.atLeft ? 0 : Style.space(24)
    y: Style.space(20)
  }
}
