import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Fullscreen shutdown/reboot cover: fades straight from the desktop into the
// exact Kaizian logo screen Plymouth renders (/var/lib/kaizian/login/shutdown.png,
// falling back to default/plymouth/shutdown.png), matching Plymouth's
// device-scale and integer-scale geometry so the handoff from Hyprland to
// Plymouth has no black gap or icon jump.
Item {
  id: root

  readonly property size referenceCanvasSize: Qt.size(3840, 2160)
  readonly property string themedImageUrl: Util.fileUrl("/var/lib/kaizian/login/shutdown.png")
  readonly property string fallbackImageUrl: {
    var path = Quickshell.env("KAIZIAN_PATH")
    return path ? Util.fileUrl(path + "/default/plymouth/shutdown.png") : ""
  }

  property bool active: false
  property bool fadeStarted: false
  property bool useFallback: false
  property real coverOpacity: 0

  // Mirror default/plymouth/kaizian.script: native size unless the window is
  // larger than the 4K reference canvas, in which case scale up by the smallest
  // whole factor.
  function imageUnitFor(monitor, screen) {
    var info = monitor ? monitor.lastIpcObject : null
    var dpr = screen && screen.devicePixelRatio > 0 ? screen.devicePixelRatio : 1
    var physW = info && info.width > 0 ? info.width : Math.round((screen ? screen.width : 0) * dpr)
    var physH = info && info.height > 0 ? info.height : Math.round((screen ? screen.height : 0) * dpr)
    var hyprScale = monitor && monitor.scale > 0 ? monitor.scale : dpr
    // Plymouth draws at device scale 1 (Kaizian's plymouthd.conf).
    var scale = Math.max(physW / referenceCanvasSize.width, physH / referenceCanvasSize.height)
    var imgScale = scale <= 1 ? 1 : Math.ceil(scale)
    return imgScale / hyprScale
  }

  function show() {
    Hyprland.refreshMonitors()
    if (!active) {
      fadeIn.stop()
      coverOpacity = 0
      fadeStarted = false
      useFallback = false
      active = true
      safetyTimer.restart()
      Qt.callLater(startFadeIfReady)
    }
    return String(fadeIn.duration)
  }

  // Snap straight back to the desktop when an exit is rejected so the failure
  // notification is immediately visible.
  function hide() {
    safetyTimer.stop()
    fadeIn.stop()
    active = false
    fadeStarted = false
    useFallback = false
    coverOpacity = 0
  }

  function startFadeIfReady() {
    if (!active || fadeStarted) return
    if (Quickshell.screens.length > 0 && covers.instances.length < Quickshell.screens.length) return
    for (var i = 0; i < covers.instances.length; i++) {
      if (!covers.instances[i].imageReady) return
    }
    fadeStarted = true
    if (fadeIn.duration > 0) fadeIn.restart()
    else coverOpacity = 1
  }

  // Full-screen transition rather than a repeated UI control; matches
  // startup-cover.qml's 420 ms fade-out (agents/skills/motion.md).
  NumberAnimation {
    id: fadeIn
    target: root
    property: "coverOpacity"
    from: 0
    to: 1
    duration: Style.duration(400)
    easing.type: Easing.OutCubic
  }

  // Never leave the desktop permanently covered if the exit request is aborted.
  Timer {
    id: safetyTimer
    interval: 15000
    onTriggered: root.hide()
  }

  Variants {
    id: covers
    model: root.active ? Quickshell.screens : []

    PanelWindow {
      id: panel
      required property var modelData
      readonly property real imageUnit: root.imageUnitFor(Hyprland.monitorFor(modelData), modelData)
      readonly property bool imageReady: shutdownImage.status === Image.Ready ||
        (shutdownImage.status === Image.Error && (root.useFallback || !root.fallbackImageUrl))

      screen: modelData
      // Keep the window surface transparent and animate opacity on the inner
      // rectangle so mapping the window cannot flash black before the fade.
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      WlrLayershell.namespace: "kaizian-shutdown"

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.BlankCursor
      }

      Component.onCompleted: {
        if ("cursorShape" in WlrLayershell) WlrLayershell.cursorShape = Qt.BlankCursor
        root.startFadeIfReady()
      }

      onImageReadyChanged: root.startFadeIfReady()

      Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: root.coverOpacity
        clip: true

        Image {
          id: shutdownImage
          anchors.centerIn: parent
          width: implicitWidth * panel.imageUnit
          height: implicitHeight * panel.imageUnit
          source: root.useFallback ? root.fallbackImageUrl : root.themedImageUrl
          cache: false
          smooth: false
          asynchronous: true
          onStatusChanged: {
            if (status === Image.Error && !root.useFallback && root.fallbackImageUrl) {
              root.useFallback = true
            }
          }
        }
      }
    }
  }
}
