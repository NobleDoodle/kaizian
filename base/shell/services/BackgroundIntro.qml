import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// The shell's start. A new login: startup-cover.qml covers the screen until
// the desktop is ready, then is told to reveal it. A shell restart in the
// same session: the current wallpaper stands in here until the background
// service shows it.
Item {
  id: root

  property var host: null
  property bool cover: true
  // A shell restart shares this compositor session; a new login does not.
  // Decided once, at load, from the session marker this then writes.
  readonly property string sessionId: Quickshell.env("KAIZIAN_SESSION_ID") || Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
  property bool startupPending: false
  readonly property bool desktopReady: !host || (!host.pluginReloading && (!host.pluginRegistry || !host.pluginRegistry.scanning) && (!("bar" in host) || !!host.bar))
  readonly property string startupBackgroundPath: Quickshell.env("KAIZIAN_STARTUP_BACKGROUND")
  // The still standing in for the wallpaper while a restart's cover is up.
  property string coverBackground: ""
  readonly property bool revealing: startupRevealing
  readonly property var backgroundService: host && host.services ? host.firstPartyServiceFor("kaizian.background") : null
  readonly property bool backgroundReady: !!backgroundService && backgroundService.ready !== false

  function finishStartup() {
    if (!cover) return
    var registry = host ? host.pluginRegistry : null
    var backgroundId = registry ? registry.resolveEnabledId("kaizian.background") : ""
    var disabled = registry && registry.installedPlugins[backgroundId] && !registry.isEnabled(backgroundId)
    if (!backgroundReady && !disabled) return
    cover = false
    coverBackground = ""
    startupMediaReady = true
    revealStartup()
  }

  property bool startupMediaReady: false

  function revealStartup() {
    if (!startupPending || startupRevealing || !startupMediaReady || !desktopReady || startupReadyFrames < 2) return
    startupRevealing = true
    // A cover not listening yet gets the reveal once it connects (startupCover).
    if (!startupCover.send("reveal") && (startupCoverSeen || startupCoverTries > startupCoverMaxTries)) endStartup()
  }

  function endStartup() {
    startupRevealing = false
    startupPending = false
  }

  onDesktopReadyChanged: revealStartup()

  // startup-cover.qml covers the screen from before this shell has loaded
  // until the reveal. It fades out when told, quitting once it has, which
  // ends the startup. Without it, the startup ends at the reveal.
  property bool startupRevealing: false
  // Frames drawn since the desktop became ready, so the reveal shows it whole.
  property int startupReadyFrames: 0
  property bool startupCoverSeen: false
  property int startupCoverTries: 0
  readonly property int startupCoverMaxTries: 20

  FrameAnimation {
    running: root.startupPending && root.desktopReady && root.startupReadyFrames < 2
    onTriggered: {
      root.startupReadyFrames += 1
      if (root.startupReadyFrames === 2) root.revealStartup()
    }
  }

  Socket {
    id: startupCover
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/startup-cover.sock"

    function send(line) {
      if (!connected) return false
      write(line + "\n")
      flush()
      return true
    }

    onConnectionStateChanged: {
      if (connected) {
        root.startupCoverSeen = true
        if (root.startupRevealing) send("reveal")
      } else if (root.startupRevealing && root.startupCoverSeen) {
        root.endStartup()
      }
    }
  }

  // The cover starts with this shell, so it may not be listening yet. Each
  // try that finds nothing logs a socket warning. The tick after the last try
  // gives it time to answer; with no cover by then, a reveal has none to tell.
  Timer {
    interval: 100
    repeat: true
    triggeredOnStart: true
    running: root.startupPending && !root.startupCoverSeen && root.startupCoverTries <= root.startupCoverMaxTries
    onTriggered: {
      root.startupCoverTries += 1
      if (root.startupCoverTries <= root.startupCoverMaxTries) startupCover.connected = true
      else if (root.startupRevealing) root.endStartup()
    }
  }

  onBackgroundReadyChanged: finishStartup()
  Connections {
    target: root.host && root.host.pluginRegistry ? root.host.pluginRegistry : null
    function onPluginsChanged() { root.finishStartup() }
  }

  // A missing wallpaper or failed plugin must not leave applications hidden.
  Timer {
    interval: 10000
    running: root.startupPending
    onTriggered: {
      root.cover = false
      root.coverBackground = ""
      root.startupMediaReady = true
      root.endStartup()
    }
  }

  FileView {
    id: sessionMarker
    path: Quickshell.env("HOME") + "/.local/state/kaizian/background-intro.session-id"
    blockLoading: true
    watchChanges: false
    atomicWrites: true
    printErrors: false
  }

  Process {
    id: startupBackground
    command: ["readlink", "-f", Quickshell.env("HOME") + "/.local/state/kaizian/current/background"]
    stdout: StdioCollector { id: startupBackgroundOut }
    onExited: function(exitCode) {
      var path = String(startupBackgroundOut.text || "").trim()
      if (exitCode === 0 && root.cover && !root.startupPending && !Util.isVideoPath(path))
        root.coverBackground = path
    }
  }

  Component.onCompleted: {
    var newLogin = !sessionId || String(sessionMarker.text() || "").trim() !== sessionId
    startupPending = newLogin
    if (newLogin) {
      if (sessionId) sessionMarker.setText(sessionId + "\n")
    } else if (startupBackgroundPath && !Util.isVideoPath(startupBackgroundPath)) {
      coverBackground = startupBackgroundPath
    } else {
      startupBackground.running = true
    }
    finishStartup()
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      required property var modelData
      screen: modelData
      visible: !root.startupPending && root.cover
      color: "transparent"
      mask: Region {}
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "kaizian-background"

      Rectangle {
        anchors.fill: parent
        color: Commons.Color.background
      }

      Image {
        anchors.fill: parent
        source: root.coverBackground ? Util.fileUrl(root.coverBackground) : ""
        sourceSize: Qt.size(Math.ceil(modelData.width * modelData.devicePixelRatio), Math.ceil(modelData.height * modelData.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
      }
    }
  }
}
