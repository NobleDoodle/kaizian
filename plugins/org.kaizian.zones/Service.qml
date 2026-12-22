import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "ZonesModel.js" as Zones

// Window zones on screen (roadmap 4A). kaizian-zones places the windows; this shows two things
// for it, over IPC:
//
//   kaizian-shell org.kaizian.zones preview '{"monitor":"eDP-1","x":6,"y":42,"width":951,"height":1032}'
//   kaizian-shell org.kaizian.zones hide
//       The translucent outline of the zone a window dragged by its title bar will snap into,
//       in Hyprland's layout coordinates as hyprctl reports them (kaizian-zones drag-watch
//       sends it while the cursor is at an edge, and drop or hide takes it away).
//   kaizian-shell org.kaizian.zones pick '{"address":"0x...","monitor":"eDP-1","workspace":1,"zones":{...}}'
//       The zone layouts picker (Super + Z): a click on a slot puts that window there, and the
//       zones left empty are offered the workspace's other windows (kaizian-zones pick sends the
//       monitor, the workspace and the zones' rectangles for that).
//   kaizian-shell org.kaizian.zones assist '{"address":"0x...","monitor":"eDP-1","workspace":1,"zones":{...},"remaining":["right"],"placed":["0x..."]}'
//       The offer of the workspace's other windows for the zones a snap by the keys or a drag to
//       an edge left empty (kaizian-zones sends it after the snap), as after a pick.
//   kaizian-shell org.kaizian.zones status
//       What is on screen, as JSON, for tests.
//
// Its settings are kaizian-zones settings (~/.config/kaizian/zones.json), watched: the
// layouts the picker shows and whether the offer follows a pick.
//
// The preview takes no input and sits above the windows, so the drag goes on underneath it.
Item {
  id: root

  property var shell: null
  property string kaizianPath: ""

  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
  property var settings: Zones.parseSettings("")

  property bool previewShown: false
  property string previewMonitor: ""
  property rect previewRect: Qt.rect(0, 0, 0, 0)

  // A preview left behind by a drag that never ended (the watcher died) goes away on its own.
  Timer {
    id: previewTimeout
    interval: 20000
    onTriggered: root.previewShown = false
  }

  function showPreview(spec) {
    var s
    try { s = JSON.parse(String(spec || "")) } catch (e) { return "bad json" }
    if (!s || !(s.width > 0) || !(s.height > 0)) return "bad rect"
    root.previewMonitor = String(s.monitor || "")
    root.previewRect = Qt.rect(Number(s.x) || 0, Number(s.y) || 0, Number(s.width), Number(s.height))
    root.previewShown = true
    previewTimeout.restart()
    return "shown"
  }

  function hidePreview() {
    root.previewShown = false
    previewTimeout.stop()
    return "hidden"
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: zoneLayer
      required property var modelData
      readonly property bool mine: root.previewShown && (root.previewMonitor === "" || root.previewMonitor === String(modelData.name))

      screen: modelData
      visible: mine || outline.opacity > 0
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "kaizian-zones"

      Rectangle {
        id: outline
        // Layout coordinates to this screen's own: the screen's place in the layout comes off.
        x: root.previewRect.x - zoneLayer.modelData.x
        y: root.previewRect.y - zoneLayer.modelData.y
        width: root.previewRect.width
        height: root.previewRect.height
        radius: Style.space(10)
        color: Util.alpha(Commons.Color.accent, 0.22)
        border.color: Util.alpha(Commons.Color.accent, 0.9)
        border.width: Math.max(1, Style.space(2))
        opacity: zoneLayer.mine ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
        Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      }
    }
  }

  FileView {
    id: settingsFile
    path: root.configHome + "/kaizian/zones.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.settings = Zones.parseSettings(text())
    onLoadFailed: root.settings = Zones.parseSettings("")
    onFileChanged: reload()
  }

  ZonePicker {
    id: picker
    layoutIds: root.settings.layouts
    offerOthers: root.settings.offer
    offer: zoneOffer
  }

  ZoneOffer {
    id: zoneOffer
    shell: root.shell
  }

  IpcHandler {
    // Deregister while the QML context exists (Quickshell 0.3.0: see ShellIpc.qml).
    Component.onDestruction: enabled = false
    target: "org.kaizian.zones"

    function preview(spec: string): string {
      return root.showPreview(spec)
    }

    function hide(): string {
      return root.hidePreview()
    }

    function pick(spec: string): string {
      var target = {}
      try { target = JSON.parse(String(spec || "{}")) || {} } catch (e) { target = {} }
      // The maximize button's hover opens it; Super + Z opens and closes it.
      if (target.toggle === false) picker.open(target)
      else picker.toggle(target)
      return picker.opened ? "shown" : "hidden"
    }

    function assist(spec: string): string {
      var s = {}
      try { s = JSON.parse(String(spec || "{}")) || {} } catch (e) { return "bad json" }
      if (!root.settings.offer) return "off"
      picker.close()
      return zoneOffer.start(s) ? "offered" : "nothing"
    }

    function close(): string {
      picker.close()
      zoneOffer.stop()
      return "hidden"
    }

    function status(): string {
      return JSON.stringify({
        preview: root.previewShown,
        previewMonitor: root.previewMonitor,
        previewRect: [root.previewRect.x, root.previewRect.y, root.previewRect.width, root.previewRect.height],
        picker: picker.opened,
        pickerWindow: picker.address,
        layouts: picker.layouts.map(function(l) { return l.id }),
        offerOn: root.settings.offer,
        offer: zoneOffer.active,
        offerZone: zoneOffer.zone,
        offerRemaining: zoneOffer.remaining,
        offerWindows: zoneOffer.candidates.map(function(c) { return c.address })
      })
    }
  }
}
