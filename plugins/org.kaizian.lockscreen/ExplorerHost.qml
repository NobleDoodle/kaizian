import QtQuick
import Quickshell

// The overlay entry point. The manifest keeps this plugin loaded so the lock
// service survives a plugin reload, and the shell then builds the overlay at
// login as well. The explorer is most of the plugin's QML, so building it
// there would make the shell seconds slower to start on slower machines. This
// stands in for it and builds it the first time it is needed: an open, or a
// request from the service the explorer has to act on. Once built it stays.
Item {
  id: host

  property string kaizianPath: Quickshell.env("KAIZIAN_PATH")
  property var shell: null
  property var manifest: null
  // The service's facade (Service.qml overlayApi), never the service itself:
  // the shell hands it over, and again whenever the service is reloaded.
  property var service: null

  // What the shell reads to decide whether a toggle hides or summons.
  readonly property bool opened: explorer.item ? explorer.item.opened === true : false

  // Calls and service requests that came before the explorer was built,
  // replayed in order once it is.
  property var pending: []

  function deliver(entry) {
    if (explorer.item) { host.run(entry); return }
    host.pending = host.pending.concat([entry])
    explorer.active = true
  }

  function run(entry) {
    var item = explorer.item
    if (entry.call) item[entry.call].apply(item, entry.args)
    else item.replayServiceEvent(entry.event, entry.args)
  }

  function open(payloadJson) { host.deliver({ call: "open", args: [payloadJson] }) }
  function toggle() { host.deliver({ call: "toggle", args: [] }) }
  function close() {
    if (explorer.item) explorer.item.close()
    else host.pending = host.pending.filter(function(e) { return e.call !== "open" && e.call !== "toggle" })
  }

  // Only the requests that do something while the explorer is closed: the
  // rest are about a window that is open, so it already exists. With the Lock
  // Screen application installed the full explorer's own (a tab, a boot
  // layout, a new clip) are the application's, and the side panel has no use
  // for them: no explorer is built here for those.
  readonly property bool fullElsewhere: !!host.service && host.service.appAvailable === true
  Connections {
    target: explorer.item ? null : host.service
    ignoreUnknownSignals: true
    function onExploreTabRequested(tab) { if (!host.fullElsewhere) host.deliver({ event: "onExploreTabRequested", args: [tab] }) }
    function onExploreViewRequested(view) { host.deliver({ event: "onExploreViewRequested", args: [view] }) }
    function onBootDesignLoaded(name, content) { if (!host.fullElsewhere) host.deliver({ event: "onBootDesignLoaded", args: [name, content] }) }
    function onBootResnapshotRequested(designId, persist) { host.deliver({ event: "onBootResnapshotRequested", args: [designId, persist] }) }
    function onClipDesignAdded(id) { if (!host.fullElsewhere) host.deliver({ event: "onClipDesignAdded", args: [id] }) }
  }

  Loader {
    id: explorer
    active: false
    asynchronous: true
    source: "Explorer.qml"
    onLoaded: {
      item.kaizianPath = Qt.binding(function() { return host.kaizianPath })
      item.shell = Qt.binding(function() { return host.shell })
      item.manifest = Qt.binding(function() { return host.manifest })
      item.service = Qt.binding(function() { return host.service })
      var queue = host.pending
      host.pending = []
      for (var i = 0; i < queue.length; i++) {
        try { host.run(queue[i]) } catch (e) { console.warn("lockscreen: " + e) }
      }
    }
  }
}
