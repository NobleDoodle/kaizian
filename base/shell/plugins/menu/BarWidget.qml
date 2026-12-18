import QtQuick
import qs.Ui

BarWidget {
  id: root
  moduleName: "kaizian.menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\ue900"
    fontFamily: "kaizian"
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")
      else if (root.bar.shell && typeof root.bar.shell.toggle === "function" && root.bar.shell.toggle("org.kaizian.runner", "{}")) return
      else if (!root.bar.shell || typeof root.bar.shell.toggle !== "function" || !root.bar.shell.toggle("kaizian.menu", JSON.stringify({ menu: "root" })))
        root.bar.run("kaizian-shell shell toggle kaizian.menu '{\"menu\":\"root\"}'")
    }
  }
}
