import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "ExplorerProtocol.js" as Protocol

// The Lockscreen Settings application's content. apps/lockscreen/shell.qml (`qs -p
// /usr/share/kaizian/lockscreen`, started by kaizian-lockscreen) loads it from
// the plugin folder the shell's lock screen runs from, so the explorer, its
// designs and this end of the protocol are the ones the service speaks.
//
// The explorer works on a stand-in for the service's explorer facade, built
// from what the service sends (ExplorerLink.qml): the same properties, kept
// current, the same functions, which send the call, and the signals it acts
// on. Explorer.qml runs in app mode: its window is an ordinary one, and
// closing it ends the application.
Item {
  id: app

  signal quitRequested()

  readonly property string socketPath: {
    var runtime = Quickshell.env("XDG_RUNTIME_DIR") || ""
    return runtime.length > 0 ? runtime + "/kaizian-lockscreen.sock" : ""
  }
  readonly property double startedAt: Date.now()

  // ---------------------------------------------------------------- the line

  property bool linked: false
  property int attempts: 0

  // A Quickshell Socket that failed to connect does not try again; a new one does.
  Loader {
    id: socketLoader
    active: app.socketPath.length > 0
    sourceComponent: Socket {
      id: socket
      path: app.socketPath
      onConnectedChanged: app.linked = connected
      parser: SplitParser {
        onRead: function(line) { app.receive(line) }
      }
      Component.onCompleted: connected = true
    }
  }

  Timer {
    interval: 400
    repeat: true
    running: !app.linked && app.socketPath.length > 0
    onTriggered: {
      app.attempts += 1
      socketLoader.active = false
      socketLoader.active = true
    }
  }

  function send(message) {
    var socket = socketLoader.item
    if (!socket || !socket.connected) return false
    socket.write(JSON.stringify(message) + "\n")
    socket.flush()
    return true
  }

  property int nextCallId: 1
  property var waitingCalls: ({})

  function call(name, args) {
    var id = app.nextCallId
    app.nextCallId += 1
    app.waitingCalls[id] = String(name)
    if (!app.send(Protocol.callMessage(id, name, args))) {
      delete app.waitingCalls[id]
      if (app.mirror) app.mirror.kzMirrorFailed(String(name), "not connected")
    }
  }

  function receive(line) {
    var message = Protocol.parseServerMessage(line)
    if (!message) return
    switch (message.type) {
    case "hello":
      app.adopt(message)
      break
    case "state":
      if (app.mirror) app.applyProps(app.mirror, message.props)
      break
    case "signal":
      if (app.mirror && typeof app.mirror[message.name] === "function")
        app.mirror[message.name].apply(app.mirror, message.args)
      break
    case "reply":
      var name = app.waitingCalls[message.id]
      delete app.waitingCalls[message.id]
      if (app.mirror && name && (message.error || message.value === false))
        app.mirror.kzMirrorFailed(String(name), String(message.error || ""))
      break
    case "open":
      app.openWith(message.request)
      break
    }
  }

  // --------------------------------------------------------------- the mirror

  property var mirror: null
  property string mirrorShape: ""
  property var mirrorProps: []
  property double helloAt: 0

  function applyProps(target, props) {
    for (var name in props) {
      if (app.mirrorProps.indexOf(name) === -1) continue
      target[name] = props[name]
    }
  }

  // A hello: the facade as it is now. The same shape of facade (a reconnect
  // after the shell restarted) only updates the values.
  function adopt(hello) {
    var shape = JSON.stringify([Object.keys(hello.props).sort(), hello.functions.slice().sort(),
                                Object.keys(hello.signals).sort()])
    app.helloAt = Date.now()
    if (app.mirror && shape === app.mirrorShape) {
      app.applyProps(app.mirror, hello.props)
      return
    }
    var next = null
    try {
      next = Qt.createQmlObject(Protocol.mirrorSource(hello), app, "kaizian-lockscreen-mirror")
    } catch (error) {
      console.warn("lockscreen app: the service's facade could not be mirrored: " + error)
      return
    }
    next.kzMirrorCall = function(name, args) { app.call(name, args) }
    app.mirrorProps = Object.keys(hello.props).filter(Protocol.validName)
    app.applyProps(next, hello.props)
    var previous = app.mirror
    app.mirrorShape = shape
    app.mirror = next
    if (previous) previous.destroy()
  }

  Connections {
    target: app.mirror
    ignoreUnknownSignals: true
    // The one call the explorer reads an answer from (Explorer.qml useDesign):
    // the stand-in said yes at once; a no comes back here.
    function onKzMirrorFailed(name, error) {
      if (error) console.warn("lockscreen app: " + name + " failed: " + error)
      if (name === "setDesign" && explorerLoader.item)
        explorerLoader.item.selectionError = "Could not select this lock design; please try again"
    }
  }

  // ------------------------------------------------------------- the explorer

  property var pendingOpen: null
  property bool everOpened: false

  Loader {
    id: explorerLoader
    active: app.mirror !== null
    source: "Explorer.qml"
    onLoaded: {
      item.appMode = true
      item.service = Qt.binding(function() { return app.mirror })
      if (app.pendingOpen) {
        var request = app.pendingOpen
        app.pendingOpen = null
        app.openWith(request)
      }
    }
  }

  // The window, on what was asked for: a tab, the designer, a design.
  // Asked for nothing while it is open, it only comes forward (the service
  // has kaizian-lockscreen --focus do that).
  function openWith(request) {
    var explorer = explorerLoader.item
    if (!explorer) {
      app.pendingOpen = request || {}
      return
    }
    var r = request || {}
    var asked = !!(r.tab || r.designer || r.select)
    if (explorer.opened && !asked) return
    if (r.designer) {
      explorer.requestedDesigner = true
      explorer.requestedTab = "styling"
    } else if (r.tab) {
      explorer.requestedTab = r.tab
    }
    if (r.select) explorer.requestedSelect = r.select
    explorer.open("{}")
  }

  Connections {
    target: explorerLoader.item
    function onOpenedChanged() {
      if (explorerLoader.item.opened) app.everOpened = true
      else if (app.everOpened) app.quitRequested()
    }
  }

  // Started and connected, but asked to show nothing (a request that went to
  // the overlay meanwhile): nothing to do here.
  Timer {
    interval: 5000
    repeat: true
    running: !app.everOpened
    onTriggered: if (app.helloAt > 0 && Date.now() - app.helloAt > 4000 && !app.pendingOpen) app.quitRequested()
  }

  // -------------------------------------------------- when the service is away

  // The explorer works on the lock screen service, which is the desktop
  // shell's: without it there is nothing to show but that.
  readonly property bool stranded: !app.mirror && (app.socketPath.length === 0 || app.attempts >= 15)

  FloatingWindow {
    visible: app.stranded
    title: "Lockscreen Settings"
    color: Commons.Color.background
    implicitWidth: Style.space(520)
    implicitHeight: Style.space(220)
    onVisibleChanged: if (!visible && app.stranded) app.quitRequested()

    Column {
      anchors.fill: parent
      anchors.margins: Style.space(24)
      spacing: Style.space(14)
      Text {
        width: parent.width
        text: "The lock screen is not answering"
        color: Commons.Color.foreground
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.title
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
      }
      Text {
        width: parent.width
        text: "Its designs and settings come from the lock screen in the desktop shell, which is not running or has the lock screen plugin turned off. Restart the shell (kaizian restart shell) and open Lockscreen Settings again."
        color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.7)
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.body
        wrapMode: Text.WordWrap
      }
    }
  }
}
