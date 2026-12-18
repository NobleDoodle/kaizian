import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// The startup cover: the boot splash's last frame, held over the desktop from
// as soon as this maps until the desktop is ready, then faded out.
// kaizian-launch-shell starts this small instance ahead of a session's first
// shell, whose plugins and services take a second or more to load. The picture
// is the one Plymouth left on the screen (its quit frame) and the one Hyprland
// draws as its own background from its first frame (/usr/share/hypr/wall0.png):
// kaizian-art-sync draws it for the display (/var/lib/kaizian/login/startup.png),
// and the lock screen's boot theme puts its own there, so the splash, Hyprland's
// first frames, this cover and then the fade into the desktop are one picture
// (docs/boot-splash.md). The shell (BackgroundIntro.qml) says over the socket
// below when to reveal the desktop; this fades out then, and quits, which tells
// the shell the reveal is over. It fades out after 10 seconds whatever the
// shell does. After first-boot setup it shows setup's last picture instead.
ShellRoot {
  id: root

  // The first login after first-boot setup comes from setup's last frame, not
  // from the splash: the picture setup painted as it finished, which this shows
  // in place of the splash's frame (kaizian-launch-shell).
  readonly property string setupPicture: Quickshell.env("KAIZIAN_STARTUP_COVER_IMAGE") || ""
  // The frame drawn for this display; the packaged 1920x1080 one where none was.
  readonly property string drawnPicture: "/var/lib/kaizian/login/startup.png"
  readonly property string packagedPicture: Quickshell.env("KAIZIAN_PATH") + "/default/plymouth/startup.png"
  property bool usePackaged: false
  readonly property string holdPicture: setupPicture || (usePackaged ? packagedPicture : drawnPicture)
  property real coverOpacity: 1

  NumberAnimation {
    id: reveal
    target: root
    property: "coverOpacity"
    to: 0
    duration: Style.duration(420)
    easing.type: Easing.OutCubic
    onFinished: Qt.quit()
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: cover
      required property var modelData

      screen: modelData
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "kaizian-background"

      // No pointer over the startup cover, as over the splash: the cover takes
      // the pointer, which also keeps clicks off the desktop it hides.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.BlankCursor
      }

      Component.onCompleted: {
        // The MouseArea's cursor applies only once Qt Quick sees the pointer, which
        // at startup comes after Qt has answered the pointer's enter with an arrow.
        // A window cursor set before the window shows is the answer itself. Set
        // where Quickshell has it, so the cover still loads where it doesn't.
        if ("cursorShape" in WlrLayershell) WlrLayershell.cursorShape = Qt.BlankCursor
      }

      Rectangle {
        anchors.fill: parent
        // Behind the picture, where its shape is not the screen's: the splash's
        // own background, which kaizian-art draws it on.
        color: "#150a1a"
        opacity: root.coverOpacity

        // Decoded before the first frame, so the window never shows without it;
        // scaled to cover the screen as Hyprland scales its background.
        Image {
          anchors.fill: parent
          source: Util.fileUrl(root.holdPicture)
          fillMode: Image.PreserveAspectCrop
          asynchronous: false
          smooth: true
          cache: false
          onStatusChanged: {
            if (status === Image.Error && !root.setupPicture && !root.usePackaged) root.usePackaged = true
          }
        }
      }
    }
  }

  SocketServer {
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/startup-cover.sock"
    handler: Socket {
      parser: SplitParser {
        onRead: data => {
          if (data === "reveal") reveal.start()
        }
      }
    }
  }

  Timer {
    running: true
    interval: 10000
    onTriggered: reveal.start()
  }
}
