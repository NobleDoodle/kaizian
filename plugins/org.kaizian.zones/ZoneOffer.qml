import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import "ZonesModel.js" as Zones

// The offer of the workspace's other windows for the zones a layout pick, a snap by the keys or a
// drag to an edge left empty, as Snap Assist does on Windows 11. The zones are offered one at a time: a panel in the zone's place on
// screen holds a live preview of each window (its icon where Hyprland cannot capture it), and
// the next zones wait as outlines. A click or Return on a window puts it in the zone
// (kaizian-zones place); Tab passes the zone over; Escape, or a click anywhere but the panel,
// stops the offer and leaves what is placed. The window picked last has the focus at the end.
//
// The windows are the workspace's floating ones, most recently used first, then the ones
// minimized from it (ZonesModel.offerCandidates).
PanelWindow {
  id: offer

  property bool active: false
  property string monitorName: ""
  property int workspace: 0
  property var zoneRects: ({})
  property var remaining: []
  property var placed: []
  property string lastPicked: ""
  property var clients: []
  property var candidates: []
  property int current: 0

  readonly property string zone: remaining.length > 0 ? String(remaining[0]) : ""
  readonly property var zoneRect: zone !== "" && zoneRects[zone] ? zoneRects[zone] : null
  readonly property int pad: Style.space(14)
  readonly property int labelHeight: Style.space(30)
  readonly property int spacing: Style.space(12)
  readonly property var grid: zoneRect
    ? Zones.offerGrid(candidates.length, zoneRect.width - pad * 2, zoneRect.height - pad * 2 - header.height - spacing,
      { aspect: 16 / 10, labelHeight: labelHeight, spacing: spacing, maxWidth: Style.space(300) })
    : ({ columns: 0, rows: 0, cardWidth: 0, previewHeight: 0 })

  // spec: { monitor, workspace, zones: { name: rect }, remaining: [zone], placed: [address] }
  function start(spec) {
    var s = spec || {}
    var rest = Array.isArray(s.remaining) ? s.remaining.filter(function(z) { return s.zones && s.zones[z] }) : []
    if (rest.length === 0 || !(Number(s.workspace) > 0)) return false
    monitorName = String(s.monitor || "")
    workspace = Number(s.workspace)
    zoneRects = s.zones
    remaining = rest
    placed = Array.isArray(s.placed) ? s.placed.slice() : []
    lastPicked = ""
    candidates = []
    current = 0
    clientsProc.running = true
    return true
  }

  function stop() {
    var focus = lastPicked
    active = false
    remaining = []
    candidates = []
    lastPicked = ""
    // The layer has given the keyboard back; the window picked last takes it, as on Windows.
    if (focus !== "")
      Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + focus + "\" })"])
  }

  function refreshCandidates() {
    candidates = Zones.offerCandidates(clients, workspace, placed)
    current = Math.min(current, Math.max(0, candidates.length - 1))
    if (candidates.length === 0) stop()
  }

  function pick(index) {
    if (!active || index < 0 || index >= candidates.length || zone === "") return
    var address = candidates[index].address
    Quickshell.execDetached(["kaizian-zones", "place", zone, address])
    placed = placed.concat([address])
    lastPicked = address
    next()
  }

  function next() {
    remaining = remaining.slice(1)
    current = 0
    if (remaining.length === 0) stop()
    else refreshCandidates()
  }

  function step(key) {
    current = Zones.gridStep(current, candidates.length, grid.columns, key)
  }

  function toplevelFor(address) {
    var list = Hyprland.toplevels.values || []
    for (var i = 0; i < list.length; i++)
      if (Zones.hexAddress(list[i].address) === address) return list[i]
    return null
  }

  function iconFor(entry) {
    var found = entry.appClass ? DesktopEntries.heuristicLookup(entry.appClass) : null
    if (!found && entry.initialClass) found = DesktopEntries.heuristicLookup(entry.initialClass)
    var name = found && found.icon ? String(found.icon) : ""
    if (name.charAt(0) === "/") return "file://" + name
    return (name ? String(Quickshell.iconPath(name, true) || "") : "") || Quickshell.iconPath("application-x-executable", true)
  }

  // A fresh list of the clients when the offer starts; the zones are then filled from it.
  Process {
    id: clientsProc
    command: ["hyprctl", "-j", "clients"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var list = []
        try { list = JSON.parse(text) } catch (e) { list = [] }
        offer.clients = Array.isArray(list) ? list : []
        offer.refreshCandidates()
        if (offer.candidates.length > 0) offer.active = true
      }
    }
  }

  screen: Quickshell.screens.find(s => s.name === offer.monitorName) || null
  visible: active || panel.opacity > 0
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  // The whole screen while it is up: a click anywhere but the panel stops it. Hyprland hands
  // a click on a window nothing while a layer holds the keyboard, so the focus grab alone never
  // hears it.
  mask: Region { item: offer.active ? catcher : null }
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  WlrLayershell.namespace: "kaizian-zones-offer"

  MouseArea {
    id: catcher
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: offer.stop()
  }

  // A click anywhere but the panel stops the offer, as on Windows.
  HyprlandFocusGrab {
    active: offer.active
    windows: [offer]
    onCleared: offer.stop()
  }

  // The zones still waiting, after the one on offer.
  Repeater {
    model: offer.active ? offer.remaining.slice(1) : []

    delegate: Rectangle {
      required property var modelData
      readonly property var r: offer.zoneRects[modelData]
      x: r.x - (offer.screen ? offer.screen.x : 0)
      y: r.y - (offer.screen ? offer.screen.y : 0)
      width: r.width
      height: r.height
      radius: Style.space(10)
      color: Util.alpha(Commons.Color.accent, 0.08)
      border.color: Util.alpha(Commons.Color.accent, 0.45)
      border.width: Math.max(1, Style.space(2))
    }
  }

  Rectangle {
    id: panel
    x: offer.zoneRect ? offer.zoneRect.x - (offer.screen ? offer.screen.x : 0) : 0
    y: offer.zoneRect ? offer.zoneRect.y - (offer.screen ? offer.screen.y : 0) : 0
    width: offer.zoneRect ? offer.zoneRect.width : 0
    height: offer.zoneRect ? offer.zoneRect.height : 0
    radius: Style.space(10)
    color: Util.alpha(Commons.Color.popups.background, 0.97)
    border.color: Util.alpha(Commons.Color.accent, 0.9)
    border.width: Math.max(1, Style.space(2))
    opacity: offer.active ? 1 : 0
    focus: offer.active

    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on y { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

    // A click on the panel between its windows is the panel's, not a click beside it.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) offer.stop()
      else if (event.key === Qt.Key_Left) offer.step("left")
      else if (event.key === Qt.Key_Right) offer.step("right")
      else if (event.key === Qt.Key_Up) offer.step("up")
      else if (event.key === Qt.Key_Down) offer.step("down")
      else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) offer.next()
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) offer.pick(offer.current)
      else return
      event.accepted = true
    }

    Column {
      id: header
      x: offer.pad
      y: offer.pad
      width: panel.width - offer.pad * 2
      spacing: Style.space(2)

      Text {
        width: parent.width
        text: "Choose a window for this zone"
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }
      Text {
        width: parent.width
        text: offer.remaining.length > 1 ? "Tab skips to the next zone · Esc stops" : "Tab or Esc leaves it empty"
        color: Commons.Color.popups.text
        opacity: 0.6
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    Grid {
      id: cards
      anchors.horizontalCenter: parent.horizontalCenter
      y: header.y + header.height + offer.spacing
      columns: Math.max(1, offer.grid.columns)
      spacing: offer.spacing

      Repeater {
        model: offer.candidates

        delegate: Rectangle {
          id: card
          required property var modelData
          required property int index
          readonly property bool selected: offer.current === index
          readonly property var toplevel: offer.toplevelFor(modelData.address)
          readonly property real sourceAspect: modelData.width > 0 && modelData.height > 0
            ? Math.max(0.5, Math.min(3, modelData.width / modelData.height)) : 16 / 10
          width: offer.grid.cardWidth
          height: offer.grid.previewHeight + offer.labelHeight
          radius: Style.space(8)
          color: selected ? Util.alpha(Commons.Color.accent, 0.22) : Util.alpha(Commons.Color.popups.text, 0.05)
          border.color: selected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.15)
          border.width: selected ? Math.max(2, Style.space(2)) : 1
          Accessible.role: Accessible.Button
          Accessible.name: modelData.title || modelData.appClass

          Behavior on color { ColorAnimation { duration: Style.duration(100) } }

          Item {
            id: previewBox
            x: Style.space(6)
            y: Style.space(6)
            width: parent.width - Style.space(12)
            height: offer.grid.previewHeight - Style.space(6)

            ClippingRectangle {
              anchors.centerIn: parent
              width: Math.round(Math.min(previewBox.width, previewBox.height * card.sourceAspect))
              height: Math.round(Math.min(previewBox.height, previewBox.width / card.sourceAspect))
              radius: Style.space(4)
              color: preview.hasContent ? "transparent" : Util.alpha(Commons.Color.popups.text, 0.06)

              ScreencopyView {
                id: preview
                anchors.fill: parent
                captureSource: offer.active && card.toplevel ? card.toplevel.wayland : null
                paintCursor: false
                live: offer.active
              }

              // Nothing captured (Hyprland could not export this window): its icon.
              Image {
                anchors.centerIn: parent
                visible: !preview.hasContent
                width: Math.min(Style.space(48), parent.height * 0.6)
                height: width
                source: visible ? offer.iconFor(card.modelData) : ""
                sourceSize.width: Math.round(width * 2)
                sourceSize.height: Math.round(height * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
              }
            }
          }

          Row {
            x: Style.space(8)
            y: offer.grid.previewHeight
            width: parent.width - Style.space(16)
            height: offer.labelHeight
            spacing: Style.space(6)

            Image {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(16)
              height: width
              source: offer.iconFor(card.modelData)
              sourceSize.width: width * 2
              sourceSize.height: height * 2
              fillMode: Image.PreserveAspectFit
              asynchronous: true
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - Style.space(22)
              text: (card.modelData.minimized ? "Minimized · " : "") + (card.modelData.title || card.modelData.appClass || "Window")
              textFormat: Text.PlainText
              color: Commons.Color.popups.text
              elide: Text.ElideRight
              maximumLineCount: 1
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }

          HoverHandler {
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: if (hovered) offer.current = card.index
          }
          TapHandler { onTapped: offer.pick(card.index) }
        }
      }
    }
  }
}
