import QtQuick

// A picture of a workspace layout, drawn on a 16 x 13 grid (a screen's shape) in one color, the bar's own:
//   tiling    the screen split into tiles, one big on the left and two stacked on the right;
//   scrolling a strip of columns, the one in view whole and its neighbours cut off and faded
//             at the screen's edges, as the strip runs on past them;
//   floating  two windows overlapping, the one behind drawn as an outline.
// BarIconContent scales it to the bar's icon size, so it has no size of its own to follow.
Item {
  id: root

  property string mode: "dwindle"
  property color color: "white"
  readonly property real gap: 1.5
  readonly property real corner: 1.6

  width: 16
  height: 13

  // Tiling
  Item {
    anchors.fill: parent
    visible: root.mode !== "scrolling" && root.mode !== "floating"
    Rectangle { x: 0; y: 0; width: 7.25; height: 13; radius: root.corner; color: root.color; antialiasing: true }
    Rectangle { x: 7.25 + root.gap; y: 0; width: 16 - 7.25 - root.gap; height: (13 - root.gap) / 2; radius: root.corner; color: root.color; antialiasing: true }
    Rectangle { x: 7.25 + root.gap; y: (13 + root.gap) / 2; width: 16 - 7.25 - root.gap; height: (13 - root.gap) / 2; radius: root.corner; color: root.color; antialiasing: true }
  }

  // Scrolling: the side columns are clipped by the screen edge, so only their inner part shows.
  Item {
    anchors.fill: parent
    visible: root.mode === "scrolling"
    clip: true
    Rectangle { x: -4; y: 1.5; width: 6.5; height: 10; radius: root.corner; color: root.color; opacity: 0.45; antialiasing: true }
    Rectangle { x: 2.5 + root.gap; y: 0; width: 16 - 2 * (2.5 + root.gap); height: 13; radius: root.corner; color: root.color; antialiasing: true }
    Rectangle { x: 16 - 2.5; y: 1.5; width: 6.5; height: 10; radius: root.corner; color: root.color; opacity: 0.45; antialiasing: true }
  }

  // Floating: the window behind is an outline, the one in front covers its corner.
  Item {
    anchors.fill: parent
    visible: root.mode === "floating"
    Rectangle {
      x: 0.75; y: 0.75; width: 10; height: 8
      radius: root.corner; color: "transparent"; border.color: root.color; border.width: 1.5; antialiasing: true
    }
    Rectangle { x: 6; y: 5.5; width: 10; height: 7.5; radius: root.corner; color: root.color; antialiasing: true }
  }
}
