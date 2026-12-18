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
PanelWindow {
  id: picker

  property bool opened: false
  property string address: ""
  property int current: 0
  readonly property var slots: Zones.flatSlots()
  readonly property int cardWidth: Style.space(128)
  readonly property int cardHeight: Style.space(72)
  readonly property int pad: Style.space(12)

  function toggle(target) {
    if (opened) close()
    else open(target)
  }

  function open(target) {
    address = String(target || "")
    current = 0
    opened = true
  }

  function close() {
    opened = false
  }

  function place(zone) {
    var args = ["kaizian-zones", "zone", String(zone)]
    if (address.length > 0) args.push(address)
    Quickshell.execDetached(args)
    close()
  }

  function step(delta) {
    if (slots.length === 0) return
    current = ((current + delta) % slots.length + slots.length) % slots.length
  }

  screen: Hyprland.focusedMonitor ? Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name) || null : null
  visible: opened || card.opacity > 0
  color: "transparent"
  anchors { top: true; left: true; right: true }
  margins.top: Style.space(72)
  implicitHeight: card.implicitHeight + Style.space(24)
  exclusionMode: ExclusionMode.Ignore
  mask: Region { item: picker.opened ? card : null }
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  WlrLayershell.namespace: "kaizian-zones-picker"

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

    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) { picker.close(); event.accepted = true }
      else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) { picker.step(-1); event.accepted = true }
      else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { picker.step(1); event.accepted = true }
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
        if (picker.slots.length > 0) picker.place(picker.slots[picker.current].zone)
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
          model: Zones.LAYOUTS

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
                  TapHandler { onTapped: picker.place(slot.modelData) }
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
