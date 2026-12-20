import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "kaizian.menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // The screen edge the bar sits against: the menu comes out of the button
  // away from it.
  function edge() {
    return root.bar && root.bar.position ? String(root.bar.position) : "top"
  }

  Component.onCompleted: MenuAnchors.add(button, root.edge, 0)
  Component.onDestruction: MenuAnchors.remove(button)

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    fontFamily: "kaizian"
    onPressed: function(mouseButton) {
      if (!root.bar) return
      if (mouseButton === Qt.RightButton) {
        root.bar.run("xdg-terminal-exec")
        return
      }
      var payload = JSON.stringify({ menu: "root", anchor: MenuAnchors.rect(button, root.edge) })
      if (root.bar.shell && typeof root.bar.shell.toggle === "function" && root.bar.shell.toggle("kaizian.menu", payload)) return
      root.bar.run("kaizian-menu toggle root")
    }
  }
}
