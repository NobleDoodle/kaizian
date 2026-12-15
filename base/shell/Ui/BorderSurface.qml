import QtQuick
import qs.Commons
// Named as well: Qt 6.12 gave QtQuick a `Color` of its own, which a bare `Color` reads.
import qs.Commons as Commons

// Rectangle-compatible surface with Kaizian border specs. Uses native
// Rectangle.border for cheap flat/uniform borders and BorderOverlay for
// gradients or per-side widths.
Rectangle {
  id: root

  property var borderSpec: Border.none()
  // Opt in to Effects > Gradient (Style.surfaceGradient): the bar and the
  // dock do. The fill then fades from the top, a lighter shade of the theme background
  // (or, with Accent tint on, warmed toward the accent and a little lighter),
  // to a little darker at the bottom, and the border fades the same way. Any
  // style: the colors faded are the ones it already has.
  property bool fade: false
  readonly property bool fadeOn: fade && Style.surfaceGradient && color.a > 0
  readonly property var effectiveSpec: fadeOn ? Border.verticalFade(borderSpec) : borderSpec
  readonly property color fadeTop: {
    var base = root.color
    if (!Style.surfaceGradientAccent) {
      var bg = Commons.Color.background, l = 0.1
      return Qt.rgba(bg.r + (1 - bg.r) * l, bg.g + (1 - bg.g) * l, bg.b + (1 - bg.b) * l, base.a)
    }
    var accent = Commons.Color.accent
    var t = 0.16
    return Qt.rgba(Math.min(1, base.r * (1 - t) + accent.r * t + 0.03),
                   Math.min(1, base.g * (1 - t) + accent.g * t + 0.03),
                   Math.min(1, base.b * (1 - t) + accent.b * t + 0.03), base.a)
  }
  readonly property color fadeBottom: Qt.rgba(root.color.r * 0.72, root.color.g * 0.72, root.color.b * 0.72,
                                              Math.min(1, root.color.a + 0.06))
  property Gradient fadeGradient: Gradient {
    GradientStop { position: 0; color: root.fadeTop }
    GradientStop { position: 1; color: root.fadeBottom }
  }
  gradient: fadeOn ? fadeGradient : undefined
  property real padding: 0
  property real topPadding: padding
  property real rightPadding: padding
  property real bottomPadding: padding
  property real leftPadding: padding

  readonly property real borderTop: Border.top(effectiveSpec)
  readonly property real borderRight: Border.right(effectiveSpec)
  readonly property real borderBottom: Border.bottom(effectiveSpec)
  readonly property real borderLeft: Border.left(effectiveSpec)
  readonly property real contentTopInset: borderTop + topPadding
  readonly property real contentRightInset: borderRight + rightPadding
  readonly property real contentBottomInset: borderBottom + bottomPadding
  readonly property real contentLeftInset: borderLeft + leftPadding
  readonly property bool usesOverlayBorder: Border.needsOverlay(effectiveSpec)

  border.color: Border.canUseNative(effectiveSpec) ? Border.color(effectiveSpec) : "transparent"
  border.width: Border.canUseNative(effectiveSpec) ? Border.uniformWidth(effectiveSpec) : 0

  Loader {
    anchors.fill: parent
    active: root.usesOverlayBorder

    sourceComponent: BorderOverlay {
      anchors.fill: parent
      radius: root.radius
      borderSpec: root.effectiveSpec
    }
  }
}
