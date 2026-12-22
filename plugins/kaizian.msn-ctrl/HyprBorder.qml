import QtQuick
import QtQuick.Shapes
import qs.Commons
import "WindowModel.js" as WindowModel

// Hyprland's window border, drawn the way Hyprland draws it: border_size
// outside the frame, corners on the rounding / rounding_power curve, and
// every col.*_border gradient stop laid out by Hyprland's own angle formula
// (the shell's BorderGeometry, as its border overlay draws them).
// Size it to the border box: the window's frame plus `thickness` per side.
Item {
  id: root

  property real innerRadius: 0
  property real thickness: 0
  property real roundingPower: 2
  // "#aarrggbb" stops, as WindowModel.hyprBorderGradient returns them.
  property var colors: []
  property real angle: 0

  readonly property var line: BorderGeometry.hyprGradientLine(width, height, angle)
  readonly property string path: WindowModel.hyprBorderPath(width, height,
    innerRadius, thickness, roundingPower)

  visible: path !== "" && colors.length > 0

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeWidth: -1
      strokeColor: "transparent"
      fillRule: ShapePath.OddEvenFill
      fillGradient: LinearGradient {
        x1: root.line.x1
        y1: root.line.y1
        x2: root.line.x2
        y2: root.line.y2
        // Hyprland spreads the stops evenly; unused slots repeat the last one at the end.
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 0); color: BorderGeometry.stopColor(root.colors, 0) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 1); color: BorderGeometry.stopColor(root.colors, 1) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 2); color: BorderGeometry.stopColor(root.colors, 2) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 3); color: BorderGeometry.stopColor(root.colors, 3) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 4); color: BorderGeometry.stopColor(root.colors, 4) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 5); color: BorderGeometry.stopColor(root.colors, 5) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 6); color: BorderGeometry.stopColor(root.colors, 6) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 7); color: BorderGeometry.stopColor(root.colors, 7) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 8); color: BorderGeometry.stopColor(root.colors, 8) }
        GradientStop { position: BorderGeometry.stopPosition(root.colors, 9); color: BorderGeometry.stopColor(root.colors, 9) }
      }

      PathSvg { path: root.path }
    }
  }
}
