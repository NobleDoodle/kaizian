import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "HyprLook.js" as HyprLook
import "." as Local

// Kaizian. The window is a layer surface, which Hyprland does not
// decorate, so this draws what Hyprland would have: the shadow, the
// col.active_border gradient at border_size, and — through `mask`, used as
// the card's layer.effect mask — corners on the rounding / rounding_power
// curve. Declare it before the card so it sits behind it.
Item {
  id: frame

  property Item target: null
  // { radius, power, border, colors, angle, shadow, shadowRange,
  //   shadowPower, shadowColor } — SettingsWindow.hyprLook.
  property var look: ({})

  readonly property real thickness: Math.max(0, Number(frame.look.border) || 0)
  readonly property real outerRadius: HyprLook.hyprOuterRadius(frame.look.radius,
    frame.thickness, frame.look.power)
  readonly property alias mask: maskShape

  x: frame.target ? frame.target.x - frame.thickness : 0
  y: frame.target ? frame.target.y - frame.thickness : 0
  width: frame.target ? frame.target.width + 2 * frame.thickness : 0
  height: frame.target ? frame.target.height + 2 * frame.thickness : 0
  opacity: frame.target ? frame.target.opacity : 1

  // Hyprland's shadow falls off over `range` pixels around the border box;
  // render_power sharpens it, which a blur this size approximates by
  // tightening as the power rises. RectangularShadow is Qt 6.9; Kaizian's
  // Qt 6.8 draws the same falloff with Qt5Compat's RectangularGlow, which
  // also paints only the shadow. Made at run time so a missing type is a
  // missing shadow, not a window that does not open.
  readonly property bool shadowOn: frame.look.shadow === true && (Number(frame.look.shadowRange) || 0) > 0
  readonly property real shadowBlur: (Number(frame.look.shadowRange) || 0) * 2
    / Math.max(1, Number(frame.look.shadowPower) || 1) * 1.5
  Component.onCompleted: {
    var made = null
    try {
      made = Qt.createQmlObject('import QtQuick; import QtQuick.Effects; RectangularShadow { anchors.fill: parent; '
        + 'visible: frame.shadowOn; radius: frame.outerRadius; blur: frame.shadowBlur; spread: 0; '
        + 'color: frame.look.shadowColor || "transparent" }', frame, "HyprFrameShadow")
    } catch (e) { made = null }
    if (!made) {
      try {
        made = Qt.createQmlObject('import QtQuick; import Qt5Compat.GraphicalEffects; RectangularGlow { anchors.fill: parent; '
          + 'visible: frame.shadowOn; cornerRadius: frame.outerRadius + glowRadius; glowRadius: frame.shadowBlur / 2; '
          + 'spread: 0; color: frame.look.shadowColor || "transparent" }', frame, "HyprFrameGlow")
      } catch (e2) { made = null }
    }
    if (made) made.z = -1
  }

  Local.HyprBorder {
    anchors.fill: parent
    innerRadius: Number(frame.look.radius) || 0
    thickness: frame.thickness
    roundingPower: Number(frame.look.power) || 2
    colors: frame.look.colors || []
    angle: Number(frame.look.angle) || 0
  }

  Shape {
    id: maskShape
    x: frame.thickness
    y: frame.thickness
    width: frame.target ? frame.target.width : 0
    height: frame.target ? frame.target.height : 0
    visible: false
    layer.enabled: true
    layer.smooth: true
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeWidth: -1
      strokeColor: "transparent"
      fillColor: "white"
      PathSvg {
        path: HyprLook.superellipseRectPath(0, 0, maskShape.width, maskShape.height,
          Number(frame.look.radius) || 0, Number(frame.look.power) || 2)
      }
    }
  }
}
