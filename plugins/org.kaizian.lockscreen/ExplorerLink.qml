import QtQuick
import Quickshell
import Quickshell.Io
import "ExplorerProtocol.js" as Protocol

// The Lockscreen Settings application (apps/lockscreen, `kaizian-lockscreen`) is the
// explorer in a window of its own, in a process of its own, so Hyprland, the
// dock and Alt-Tab see an application: its own window class, a title bar when
// floating, tiling, minimizing. Quickshell gives every window of a process
// that process's app id, so a window of the shell's could never be told apart
// from the shell's other windows.
//
// The explorer still works on this service, and this is the line between
// them: a Unix socket in $XDG_RUNTIME_DIR (the user's own, mode 0700). The
// application sees the explorer facade (Service.qml's explorerApi: settings
// and design state, never the PAM side), as the side panel does: every
// property when it connects and each change after, the signals the explorer
// acts on, and calls by name to the facade's functions and nothing else.
//
// One JSON message per line (ExplorerProtocol.js builds and checks them):
//   to the app    hello   {version, pluginDir, props, functions, signals}
//                 state   {props}             the properties that changed
//                 signal  {name, args}
//                 reply   {id, value}         what a call returned
//                 open    {request}           show the window: {tab, designer, select}
//   from the app  call    {id, name, args}
Item {
  id: link

  // The facade (Service.qml publishExplorerApi), and the plugin's folder, which
  // the application loads Explorer.qml from.
  property var api: null
  property string pluginDir: ""
  // Whether kaizian-lockscreen is installed: without it the full explorer
  // stays an overlay of the shell's, as it was.
  property bool appAvailable: false
  readonly property string socketPath: {
    var runtime = Quickshell.env("XDG_RUNTIME_DIR") || ""
    return runtime.length > 0 ? runtime + "/kaizian-lockscreen.sock" : ""
  }
  readonly property bool active: socketPath.length > 0 && appAvailable
  readonly property bool appConnected: peers.length > 0
  property var peers: []

  signal logEvent(string text)
  // The application did not connect in time: what it was asked to open,
  // for the overlay to show instead.
  signal gaveUp(var request)

  // ------------------------------------------------------------- the facade

  property var description: Protocol.describe(null)
  property var connections: []
  property var dirty: ({})

  onApiChanged: {
    for (var i = 0; i < connections.length; i++) {
      try { connections[i].signal.disconnect(connections[i].handler) } catch (_error) { }
    }
    var made = []
    link.description = Protocol.describe(api)
    if (api) {
      var props = link.description.props
      for (var p = 0; p < props.length; p++) {
        var notifier = api[props[p] + "Changed"]
        if (!notifier || typeof notifier.connect !== "function") continue
        var handler = link.dirtyHandler(props[p])
        notifier.connect(handler)
        made.push({ signal: notifier, handler: handler })
      }
      var names = Object.keys(Protocol.FORWARDED_SIGNALS)
      for (var s = 0; s < names.length; s++) {
        var signalObject = api[names[s]]
        if (!signalObject || typeof signalObject.connect !== "function") continue
        var forward = link.signalHandler(names[s])
        signalObject.connect(forward)
        made.push({ signal: signalObject, handler: forward })
      }
    }
    link.connections = made
    // An application already connected starts over on the new facade.
    for (var j = 0; j < link.peers.length; j++) link.sendHello(link.peers[j])
  }

  // Handlers made per name: a plain closure, which a signal connects to.
  function dirtyHandler(name) {
    return function() { link.markDirty(name) }
  }
  function signalHandler(name) {
    return function() { link.forwardSignal(name, Array.prototype.slice.call(arguments)) }
  }

  function markDirty(name) {
    var next = link.dirty
    next[name] = true
    link.dirty = next
    if (link.peers.length > 0 && !pushTimer.running) pushTimer.start()
  }

  // A burst of changes (a rescan, a theme switch) goes out as one message.
  Timer {
    id: pushTimer
    interval: 30
    repeat: false
    onTriggered: link.flushState()
  }

  function flushState() {
    pushTimer.stop()
    var names = Object.keys(link.dirty)
    link.dirty = ({})
    if (!link.api || names.length === 0 || link.peers.length === 0) return
    link.broadcast(Protocol.stateMessage(link.api, names))
  }

  // A signal is about state the service has just changed (a new design is
  // in userDesigns before designerDesignCreated names it): that state goes
  // first, or the application looks for the design before it has it.
  function forwardSignal(name, args) {
    var message = Protocol.signalMessage(name, args)
    if (link.peers.length > 0) {
      link.flushState()
      link.broadcast(message)
    } else if (link.launching()) {
      link.queue(message)
    }
  }

  // --------------------------------------------------------- the application

  // Messages for an application that is starting: sent, in order, after its
  // hello. Dropped if it never connects.
  property var outbox: []
  property double launchedAt: 0
  readonly property int launchPatience: 20000

  function launching() {
    return link.launchedAt > 0 && Date.now() - link.launchedAt < link.launchPatience
  }

  function queue(message) {
    var next = link.outbox.concat([message])
    link.outbox = next.length > 64 ? next.slice(next.length - 64) : next
  }

  // Shows the application, on what `request` asks for ({tab, designer,
  // select}): the window that is open, brought forward, or a new one.
  function openApp(request) {
    if (!link.active) return false
    var message = Protocol.openMessage(request)
    if (link.peers.length > 0) {
      link.send(link.peers[link.peers.length - 1], message)
      Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-lockscreen", "--focus"])
      return true
    }
    link.queue(message)
    if (!link.launching()) {
      link.launchedAt = Date.now()
      link.logEvent("app-launch")
      Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-lockscreen", "--start", link.pluginDir])
    }
    giveUpTimer.restart()
    return true
  }

  Timer {
    id: giveUpTimer
    interval: link.launchPatience
    repeat: false
    onTriggered: {
      if (link.peers.length > 0) return
      var request = null
      for (var i = 0; i < link.outbox.length; i++)
        if (link.outbox[i].type === "open") request = link.outbox[i].request
      link.outbox = []
      link.launchedAt = 0
      if (request) {
        link.logEvent("app-never-connected")
        link.gaveUp(request)
      }
    }
  }

  function send(peer, message) {
    if (!peer || !peer.connected) return
    peer.write(JSON.stringify(message) + "\n")
    peer.flush()
  }

  function broadcast(message) {
    for (var i = 0; i < link.peers.length; i++) link.send(link.peers[i], message)
  }

  function sendHello(peer) {
    link.send(peer, Protocol.helloMessage(link.api, link.description, link.pluginDir))
  }

  function welcome(peer) {
    link.peers = link.peers.filter(function(p) { return p !== peer }).concat([peer])
    link.sendHello(peer)
    var waiting = link.outbox
    link.outbox = []
    link.launchedAt = 0
    giveUpTimer.stop()
    for (var i = 0; i < waiting.length; i++) link.send(peer, waiting[i])
    link.logEvent("app-connected")
  }

  function farewell(peer) {
    link.peers = link.peers.filter(function(p) { return p !== peer })
  }

  function receive(peer, line) {
    var message = Protocol.parseIncoming(line)
    if (!message) return
    if (message.type === "call") {
      var value = Protocol.callFacade(link.api, link.description, message.name, message.args)
      link.send(peer, Protocol.replyMessage(message.id, value))
    }
  }

  SocketServer {
    active: link.active
    path: link.socketPath
    handler: Socket {
      id: peer
      // A peer is made before it is connected; its hello waits for that.
      onConnectedChanged: {
        if (connected) link.welcome(peer)
        else link.farewell(peer)
      }
      Component.onDestruction: link.farewell(peer)
      parser: SplitParser {
        onRead: function(line) { link.receive(peer, line) }
      }
    }
  }

  // Whether the application is installed, asked once at start.
  Process {
    running: true
    command: ["sh", "-c", "command -v kaizian-lockscreen"]
    onExited: function(code) { link.appAvailable = code === 0 }
  }
}
