import QtQuick
import Quickshell
import qs.Commons

// The JS libraries qs.Commons declares in its qmldir reach QML that imports it.
ShellRoot {
  Component.onCompleted: {
    var ok = typeof Hypr !== "undefined" && Hypr.hexAddress({ address: "55AB" }) === "0x55ab"
    console.log((ok ? "ok - " : "not ok - ") + "import qs.Commons gives Hypr")
    console.log("done")
  }
}
