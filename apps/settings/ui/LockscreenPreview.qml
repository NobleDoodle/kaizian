pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "." as Local

// Inline live preview card for the currently selected Lockscreen design.
// Clicking the preview captures an image snapshot and opens the image-only
// fullscreen viewer inside SettingsWindow.
Item {
  id: root

  property var app: null
  property var st: ({})
  readonly property var status: st && st.status ? st.status : ({})
  readonly property var fields: status.fieldItems || ({})
  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string userLockHost: "file://" + homeDir.replace(/ /g, "%20") + "/.config/kaizian/plugins/org.kaizian.lockscreen/LockHost.qml"
  // Kaizian's packaged copy, for everyone who has no copy of their own.
  readonly property string kaizianPath: Quickshell.env("KAIZIAN_PATH") || "/usr/share/kaizian"
  readonly property string skelLockHost: "file://" + kaizianPath.replace(/ /g, "%20") + "/plugins/org.kaizian.lockscreen/LockHost.qml"
  property bool triedSkel: false
  // The lock screen shows a still frame here, and takes a new one when the
  // version changes, not the path.
  readonly property string backgroundPath: String(st && st.backgroundPath || "")
  property int backgroundVersion: 0
  onBackgroundPathChanged: backgroundVersion += 1

  implicitWidth: parent ? parent.width : Style.space(480)
  implicitHeight: frame.height + Style.space(4)

  function blurNumeric(val) {
    var s = String(val || "design")
    if (s === "sharp") return 0
    if (s === "soft") return 0.5
    if (s === "heavy") return 1
    return -1
  }

  function dimNumeric(val) {
    var s = String(val || "design")
    if (s === "lighter") return -0.15
    if (s === "darker") return 0.15
    return 0
  }

  function openImagePreview() {
    var target = lockLoader.item ? lockLoader.item : previewCanvas
    target.grabToImage(function(res) {
      if (res && res.url && root.app && typeof root.app.showLockscreenPreviewImage === "function")
        root.app.showLockscreenPreviewImage(res.url)
    }, Qt.size(1920, 1080))
  }

  Rectangle {
    id: frame
    anchors.left: parent.left
    width: Math.min(parent ? parent.width : Style.space(480), Style.space(480))
    height: Math.round(width * 9 / 16)
    radius: Style.cornerRadius
    color: Local.Palette.surface
    border.width: 1
    border.color: hover.containsMouse ? Local.Palette.accent : Local.Palette.hairline
    clip: true

    Item {
      id: previewCanvas
      width: 1280
      height: 720
      scale: frame.width / 1280
      transformOrigin: Item.TopLeft

      Rectangle {
        anchors.fill: parent
        color: Commons.Color.background
      }

      Loader {
        id: lockLoader
        anchors.fill: parent
        source: root.triedSkel ? root.skelLockHost : root.userLockHost
        onStatusChanged: {
          if (status === Loader.Error && !root.triedSkel)
            root.triedSkel = true
        }
      }

      Binding {
        target: lockLoader.item
        property: "designId"
        value: String(root.status.design || "poster")
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "backgroundPath"
        value: root.backgroundPath
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "backgroundVersion"
        value: root.backgroundVersion
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "avatarPath"
        value: String(root.st.avatar || "")
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "twelveHour"
        value: root.st.clock === "12"
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "wallpaperBlur"
        value: root.blurNumeric(root.status.wallpaperBlur)
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "wallpaperDim"
        value: root.dimNumeric(root.status.wallpaperDim)
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "uiScale"
        value: Number(root.status.uiScale || 1)
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "ownerMessage"
        value: String(root.st.ownerMessage || "")
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "showLayoutBadge"
        value: root.fields.layout !== false
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "showCapsBadge"
        value: root.fields.caps !== false
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "allowPasswordToggle"
        value: root.fields.reveal !== false
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "showAuthIcons"
        value: root.fields.icons !== false
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "inputEnabled"
        value: false
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "holdStill"
        value: true
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "stillTextureSize"
        value: Qt.size(960, 540)
        when: lockLoader.item !== null
      }
      Binding {
        target: lockLoader.item
        property: "enabled"
        value: false
        when: lockLoader.item !== null
      }
    }

    Rectangle {
      visible: hover.containsMouse && lockLoader.status === Loader.Ready
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.margins: Style.space(8)
      height: Style.space(24)
      width: hintTxt.implicitWidth + Style.space(14)
      radius: Style.space(6)
      color: Qt.rgba(0, 0, 0, 0.72)
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.18)

      Text {
        id: hintTxt
        anchors.centerIn: parent
        text: "Click for image preview"
        color: "#ffffff"
        font.family: Local.Palette.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

    MouseArea {
      id: hover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.openImagePreview()
    }
  }
}
