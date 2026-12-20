import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "ZonesModel.js" as Zones

// The zone layouts picker (Super + Z): each layout as a small screen, and a click on one of its
// slots puts the window in that zone (kaizian-zones zone <name> <address>). Left and Right walk
// the slots, Return takes the one under the mark, Escape closes. The picker is a layer, so the
// window stays Hyprland's active window while it is open.
//
// It shows the layouts the settings name (kaizian-zones settings, layouts), and when the offer
// is on there, the zones the pick left empty are offered the workspace's other windows
// (ZoneOffer.qml).
PanelWindow {
  id: picker

  property bool opened: false
  property string address: ""
  property var spec: ({})
  property int current: 0
  property var layoutIds: []
  property bool offerOthers: true
  property var offer: null
  readonly property var layouts: Zones.shownLayouts(layoutIds)
  readonly property var slots: Zones.flatSlots(layouts)
  readonly property int cardWidth: Style.space(128)
  readonly property int cardHeight: Style.space(72)
  readonly property int pad: Style.space(12)

  function toggle(target) {
    if (opened) close()
    else open(target)
  }

  // target: { address, monitor, workspace, zones } as kaizian-zones pick sends it.
  function open(target) {
    spec = target || {}
    address = String(spec.address || "")
    current = 0
    if (offer && offer.active) offer.stop()
    opened = true
  }

  function close() {
    opened = false
  }

  function place(layoutIndex, slotIndex) {
    var layout = layouts[layoutIndex]
    if (!layout) return
    var zone = layout.slots[slotIndex]
    var args = ["kaizian-zones", "zone", String(zone)]
    if (address.length > 0) args.push(address)
    Quickshell.execDetached(args)
    close()
    if (offerOthers && offer && address.length > 0 && spec.zones)
      offer.start({
        monitor: spec.monitor,
        workspace: spec.workspace,
        zones: spec.zones,
        remaining: Zones.remainingZones(layout, slotIndex),
        placed: [address]
      })
  }

  function step(delta) {
    if (slots.length === 0) return
    current = ((current + delta) % slots.length + slots.length) % slots.length
  }

  screen: Hyprland.focusedMonitor ? Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name) || null : null
  visible: opened || card.opacity > 0
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  // The whole screen while it is open, so that a click beside the card closes it: Hyprland hands
  // a click on a window nothing while a layer holds the keyboard.
  mask: Region { item: picker.opened ? catcher : null }
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  WlrLayershell.namespace: "kaizian-zones-picker"

  // Opened by resting on a maximize button, the picker covers that button too, and the bar gets
  // no click while a layer holds the keyboard: a press on the button is still the button's
  // (spec.button, in this monitor's coordinates, from kaizian-zones hover).
  function pressOnButton(x, y) {
    var b = spec.button
    if (!b || !picker.screen || picker.screen.name !== spec.monitor) return false
    return x >= b.x && x < b.x + b.width && y >= b.y && y < b.y + b.height
  }

  MouseArea {
    id: catcher
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      var maximize = mouse.button === Qt.LeftButton && picker.pressOnButton(mouse.x, mouse.y) && picker.address.length > 0
      picker.close()
      if (maximize) Quickshell.execDetached(["kaizian-zones", "toggle-maximize", picker.address])
    }
  }

  // A click anywhere but the card closes it, as a menu would.
  HyprlandFocusGrab {
    active: picker.opened
    windows: [picker]
    onCleared: picker.close()
  }

  Rectangle {
    id: card
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.top
    anchors.topMargin: Style.space(72)
    implicitWidth: column.implicitWidth + picker.pad * 2
    implicitHeight: column.implicitHeight + picker.pad * 2
    width: implicitWidth
    height: implicitHeight
    radius: Style.space(12)
    color: Commons.Color.popups.background
    border.color: Commons.Color.popups.border
    border.width: Math.max(1, Style.space(2))
    opacity: picker.opened ? 1 : 0
    scale: picker.opened ? 1 : 0.96
    focus: picker.opened

    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

    // A click on the card between its slots is the card's, not a click beside it.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) { picker.close(); event.accepted = true }
      else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) { picker.step(-1); event.accepted = true }
      else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { picker.step(1); event.accepted = true }
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
        if (picker.slots.length > 0) picker.place(picker.slots[picker.current].layout, picker.slots[picker.current].slot)
        event.accepted = true
      }
    }

    ColumnLayout {
      id: column
      anchors.centerIn: parent
      spacing: Style.space(8)

      Text {
        Layout.alignment: Qt.AlignHCenter
        text: "Zone layouts"
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        opacity: 0.7
      }

      RowLayout {
        spacing: Style.space(10)

        Repeater {
          model: picker.layouts

          delegate: ColumnLayout {
            id: layoutCard
            required property var modelData
            required property int index
            spacing: Style.space(4)

            Item {
              Layout.preferredWidth: picker.cardWidth
              Layout.preferredHeight: picker.cardHeight

              Rectangle {
                anchors.fill: parent
                radius: Style.space(6)
                color: Util.alpha(Commons.Color.popups.text, 0.06)
                border.color: Util.alpha(Commons.Color.popups.text, 0.18)
                border.width: 1
              }

              Repeater {
                model: layoutCard.modelData.slots

                delegate: Rectangle {
                  id: slot
                  required property var modelData
                  required property int index
                  readonly property var rect: Zones.slotRect(modelData, picker.cardWidth, picker.cardHeight, Style.space(4))
                  readonly property bool marked: picker.slots.length > 0 && picker.slots[picker.current].layout === layoutCard.index && picker.slots[picker.current].slot === index
                  x: rect.x + Style.space(3)
                  y: rect.y + Style.space(3)
                  width: Math.max(2, rect.width - Style.space(6))
                  height: Math.max(2, rect.height - Style.space(6))
                  radius: Style.space(3)
                  color: Util.alpha(Commons.Color.accent, hover.hovered || marked ? 0.55 : 0.22)
                  border.color: Util.alpha(Commons.Color.accent, hover.hovered || marked ? 1 : 0.5)
                  border.width: 1

                  Behavior on color { ColorAnimation { duration: Style.duration(100) } }

                  HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                  TapHandler { onTapped: picker.place(layoutCard.index, slot.index) }
                }
              }
            }

            Text {
              Layout.alignment: Qt.AlignHCenter
              text: layoutCard.modelData.name
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }
  }
}
