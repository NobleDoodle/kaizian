import QtQuick
import Quickshell
import qs.Commons

// The JS libraries qs.Commons declares in its qmldir reach QML that imports it.
ShellRoot {
  Component.onCompleted: {
    var ok = typeof Hypr !== "undefined" && Hypr.hexAddress({ address: "55AB" }) === "0x55ab"
    console.log((ok ? "ok - " : "not ok - ") + "import qs.Commons gives Hypr")
    var line = typeof BorderGeometry !== "undefined" ? BorderGeometry.hyprGradientLine(100, 50, 0) : null
    console.log((line && line.x2 === 100 ? "ok - " : "not ok - ") + "import qs.Commons gives BorderGeometry")
    console.log("done")
  }
}
