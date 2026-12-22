import QtQuick

// The facade the overlay is handed in the service's place.
Item {
  property var shell: null
  property var overlayApi: QtObject {
    property string word: "facade"
  }
  readonly property string secret: "service"
  onShellChanged: if (shell) console.log("test-auth service: config " + JSON.stringify(shell.pluginConfig))
}
