import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "designs"
import "Designs.js" as Designs
import "designs/Bounded.js" as Bounded
import "Designer.js" as Layout

// Lockscreen Settings' boot screen pages: the boot designs to pick from
// ("boot") and the boot screen editor ("editor"), shown in the explorer's
// settings pane.
Column {
  id: page
  // The explorer this page belongs to (Explorer.qml).
  required property var explorer

  // Sized to the pane, not to the widest child: children bind to
  // parent.width, so an unset width here balloons to the longest
  // unwrapped text and pushes the Apply button under the preview.
  width: parent.width
  visible: page.explorer.mainTab === "boot" || page.explorer.mainTab === "editor"
  spacing: Style.space(14)

  Text {
    visible: page.explorer.mainTab === "boot"
    width: parent.width
    wrapMode: Text.WordWrap
    text: page.explorer.tr("Now: %1").arg(page.explorer.bootNowName) + (page.explorer.bootAppliedTheme.length > 0 ? " \u00b7 " + page.explorer.tr("Baked from %1").arg(page.explorer.bootAppliedTheme) : "")
    textFormat: Text.PlainText
    color: page.explorer.muted
    font.family: page.explorer.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  // Apply banner: nothing is built until you press Apply.
  Rectangle {
    visible: page.explorer.mainTab === "boot" && (page.explorer.bootDirty || page.explorer.bootApplying)
    width: parent.width
    height: applyBannerRow.implicitHeight + Style.space(20)
    color: Qt.rgba(page.explorer.accent.r, page.explorer.accent.g, page.explorer.accent.b, 0.10)
    border.width: 1
    border.color: Qt.rgba(page.explorer.accent.r, page.explorer.accent.g, page.explorer.accent.b, 0.4)

    Row {
      id: applyBannerRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(14)
      anchors.rightMargin: Style.space(14)
      spacing: Style.space(14)

      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(8); height: Style.space(8); radius: width / 2
        color: page.explorer.accent
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - applyBtn.width - Style.space(50)
        wrapMode: Text.WordWrap
        text: page.explorer.bootApplying
          ? page.explorer.tr("Applying the boot theme\u2026")
          : page.explorer.tr("Set to %1. Applying writes the boot theme to the EFI partition and asks for your password.").arg(page.explorer.bootDesiredName)
        textFormat: Text.PlainText
        color: page.explorer.foreground
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }

      Rectangle {
        id: applyBtn
        anchors.verticalCenter: parent.verticalCenter
        width: applyBtnLabel.implicitWidth + Style.space(24)
        height: Style.space(30)
        radius: page.explorer.cornerRadius
        opacity: page.explorer.bootApplying ? 0.5 : 1
        color: page.explorer.accent
        Text {
          id: applyBtnLabel
          anchors.centerIn: parent
          text: page.explorer.bootApplying ? page.explorer.tr("Building\u2026") : page.explorer.tr("Apply")
          color: Commons.Color.background
          font.family: page.explorer.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.DemiBold
        }
        MouseArea {
          anchors.fill: parent
          enabled: !page.explorer.bootApplying
          onClicked: page.explorer.applyPendingBoot()
        }
      }
    }
  }

  Row {
    visible: page.explorer.mainTab === "boot"
    spacing: Style.space(20)

    Rectangle {
      width: followRow.implicitWidth + Style.space(8)
      height: Style.space(30)
      color: "transparent"

      Row {
        id: followRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(18)
          height: Style.space(18)
          radius: page.explorer.cornerRadius
          color: page.explorer.bootSetting === "follow" ? page.explorer.accent : "transparent"
          border.width: Math.max(1, Style.space(2))
          border.color: page.explorer.bootSetting === "follow" ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.4)

          Text {
            anchors.centerIn: parent
            visible: page.explorer.bootSetting === "follow"
            text: "\u2713"
            color: Commons.Color.background
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 0

          Text {
            text: page.explorer.tr("Follow my lock screen")
            color: page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }

          Text {
            text: page.explorer.followHint
            textFormat: Text.PlainText
            color: page.explorer.muted
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        anchors.margins: -Style.space(4)
        onClicked: page.explorer.toggleFollow()
      }
    }

    Rectangle {
      width: resyncRow.implicitWidth + Style.space(8)
      height: Style.space(30)
      color: "transparent"

      Row {
        id: resyncRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(18)
          height: Style.space(18)
          radius: page.explorer.cornerRadius
          color: page.explorer.bootResync ? page.explorer.accent : "transparent"
          border.width: Math.max(1, Style.space(2))
          border.color: page.explorer.bootResync ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.4)

          Text {
            anchors.centerIn: parent
            visible: page.explorer.bootResync
            text: "\u2713"
            color: Commons.Color.background
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
          }
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: page.explorer.tr("Re-apply when the theme or wallpaper changes")
          color: page.explorer.foreground
          font.family: page.explorer.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      MouseArea {
        anchors.fill: parent
        anchors.margins: -Style.space(4)
        onClicked: page.explorer.toggleBootResync()
      }
    }

    Rectangle {
      // Rotation ships hidden: it has not been tested end to
      // end, and each step asks through polkit after login.
      visible: false
      width: rotateRow.implicitWidth + Style.space(8)
      height: Style.space(30)
      color: "transparent"

      Row {
        id: rotateRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(18)
          height: Style.space(18)
          radius: page.explorer.cornerRadius
          color: page.explorer.bootRotating ? page.explorer.accent : "transparent"
          border.width: Math.max(1, Style.space(2))
          border.color: page.explorer.bootRotating ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.4)

          Text {
            anchors.centerIn: parent
            visible: page.explorer.bootRotating
            text: "\u2713"
            color: Commons.Color.background
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 0

          Text {
            text: page.explorer.tr("Rotate boot screens")
            color: page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }

          Text {
            // The toggles row can meet the preview panel; give in
            // gracefully instead of drawing under it.
            width: Math.min(implicitWidth, Style.space(230))
            elide: Text.ElideRight
            text: page.explorer.bootRotating
              ? page.explorer.tr("Tick the cards below") + " \u00b7 " + page.explorer.tr("advances one per boot (%1 picked)").arg(page.explorer.bootRotation.length)
              : page.explorer.tr("A different one each boot, set up once")
            color: page.explorer.muted
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        anchors.margins: -Style.space(4)
        onClicked: page.explorer.toggleRotationMode()
      }
    }
  }

  Row {
    visible: page.explorer.mainTab === "boot"
    spacing: Style.space(6)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: page.explorer.tr("Clip length")
        color: page.explorer.muted
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }

      Repeater {
        model: [0, 2, 4, 6]
        Rectangle {
          id: clipLen
          required property int modelData
          readonly property bool current: modelData === page.explorer.bootClipSeconds
          width: clipLenLabel.implicitWidth + Style.space(16)
          height: Style.space(24)
          radius: page.explorer.cornerRadius
          color: current ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, clipLenArea.containsMouse ? 0.12 : 0.06)
          Behavior on color { ColorAnimation { duration: 100 } }

          Text {
            id: clipLenLabel
            anchors.centerIn: parent
            text: clipLen.modelData === 0 ? page.explorer.tr("Full") : clipLen.modelData + "s"
            color: clipLen.current ? Commons.Color.background : page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
            font.weight: clipLen.current ? Font.DemiBold : Font.Normal
          }

          MouseArea {
            id: clipLenArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: page.explorer.setBootClipSeconds(clipLen.modelData)
          }
        }
      }

      Item { width: Style.space(10); height: 1 }

      // What reboot and shutdown show on a snapshot or custom
      // boot screen, see bootShutdown in Service.qml.
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: page.explorer.tr("Reboot & shutdown")
        color: page.explorer.muted
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }

      Repeater {
        model: ["design", "plain"]
        Rectangle {
          id: downMode
          required property string modelData
          readonly property bool current: modelData === page.explorer.bootShutdown
          width: downModeLabel.implicitWidth + Style.space(16)
          height: Style.space(24)
          radius: page.explorer.cornerRadius
          color: current ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, downModeArea.containsMouse ? 0.12 : 0.06)
          Behavior on color { ColorAnimation { duration: 100 } }

          Text {
            id: downModeLabel
            anchors.centerIn: parent
            text: downMode.modelData === "design" ? page.explorer.tr("Design") : page.explorer.tr("Plain")
            color: downMode.current ? Commons.Color.background : page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
            font.weight: downMode.current ? Font.DemiBold : Font.Normal
          }

          MouseArea {
            id: downModeArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: page.explorer.setBootShutdown(downMode.modelData)
          }
        }
      }

      Item { width: Style.space(10); height: 1 }

      // Whether a snapshot boot screen keeps the design's clock,
      // see bootClock in Service.qml.
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: page.explorer.tr("Clock on boot screen")
        color: page.explorer.muted
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }

      Repeater {
        model: ["show", "hide"]
        Rectangle {
          id: bootClk
          required property string modelData
          readonly property bool current: modelData === page.explorer.bootClock
          width: bootClkLabel.implicitWidth + Style.space(16)
          height: Style.space(24)
          radius: page.explorer.cornerRadius
          color: current ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, bootClkArea.containsMouse ? 0.12 : 0.06)
          Behavior on color { ColorAnimation { duration: 100 } }

          Text {
            id: bootClkLabel
            anchors.centerIn: parent
            text: bootClk.modelData === "show" ? page.explorer.tr("Show") : page.explorer.tr("Hide")
            color: bootClk.current ? Commons.Color.background : page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
            font.weight: bootClk.current ? Font.DemiBold : Font.Normal
          }

          MouseArea {
            id: bootClkArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: page.explorer.setBootClock(bootClk.modelData)
          }
        }
      }
    }

  Flow {
    visible: page.explorer.mainTab === "boot"
    width: page.width - Style.space(20)
    spacing: Style.space(14)

    Repeater {
      model: page.explorer.bootCards
      Column {
        id: bootCard
        required property var modelData
        readonly property bool picked: page.explorer.bootSetting === modelData.id || page.explorer.bootFollowTarget === modelData.id
        readonly property bool onDisk: page.explorer.bootApplied === modelData.id || (modelData.id === "stock" && page.explorer.bootApplied.length === 0)
        readonly property bool editable: modelData.id.indexOf("custom:") === 0
        spacing: Style.space(6)
        opacity: page.explorer.bootApplying ? 0.55 : 1

        ClippingRectangle {
          // Clips what it shows to the inside of its rounded border, so a design's
          // corners never stick out past the frame (Quickshell.Widgets).
          contentInsideBorder: false
          width: Style.space(252)
          height: Style.space(142)
          radius: page.explorer.cornerRadius
          color: page.explorer.shade(0.3)
          border.width: bootCard.picked ? Math.max(2, Style.space(3)) : 1
          border.color: bootCard.picked ? page.explorer.accent
                      : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, bootCardArea.containsMouse ? 0.4 : 0.15)

          Text {
            anchors.centerIn: parent
            text: page.explorer.tr("rendering preview...")
            color: page.explorer.muted
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }

          Image {
            anchors.fill: parent
            anchors.margins: 1
            source: page.explorer.bootCardPreview(bootCard.modelData.id)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
          }

          Rectangle {
            visible: bootCard.onDisk && !page.explorer.bootRotating
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Style.space(8)
            width: onDiskLabel.implicitWidth + Style.space(14)
            height: Style.space(24)
            radius: page.explorer.cornerRadius
            color: page.explorer.accent

            Text {
              id: onDiskLabel
              anchors.centerIn: parent
              text: "\u2713 " + page.explorer.tr("Applied")
              color: Commons.Color.background
              font.family: page.explorer.fontFamily
              font.pixelSize: Style.font.caption
              font.weight: Font.DemiBold
            }
          }

          MouseArea {
            id: bootCardArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: page.explorer.bootRotating
              ? (bootCard.modelData.id !== "stock" ? page.explorer.toggleInRotation(bootCard.modelData.id) : undefined)
              : page.explorer.setBoot(bootCard.modelData.id)
          }

          // Rotation membership tick, shown while rotating.
          Rectangle {
            visible: page.explorer.bootRotating && bootCard.modelData.id !== "stock"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: Style.space(8)
            width: Style.space(26)
            height: Style.space(26)
            radius: page.explorer.cornerRadius
            color: page.explorer.inRotation(bootCard.modelData.id) ? page.explorer.accent : page.explorer.shade(0.55)
            border.width: 1
            border.color: page.explorer.inRotation(bootCard.modelData.id) ? page.explorer.accent : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.4)

            Text {
              anchors.centerIn: parent
              text: page.explorer.inRotation(bootCard.modelData.id) ? "\u2713" : "+"
              color: page.explorer.inRotation(bootCard.modelData.id) ? Commons.Color.background : page.explorer.foreground
              font.family: page.explorer.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.Bold
            }
          }

          Rectangle {
            visible: bootCard.editable
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.margins: Style.space(8)
            width: bootEditLabel.implicitWidth + Style.space(14)
            height: Style.space(24)
            radius: page.explorer.cornerRadius
            color: page.explorer.shade(bootEditArea.containsMouse ? 0.8 : 0.55)
            border.width: 1
            border.color: Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.3)

            Text {
              id: bootEditLabel
              anchors.centerIn: parent
              text: page.explorer.tr("Edit")
              color: page.explorer.foreground
              font.family: page.explorer.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: bootEditArea
              anchors.fill: parent
              hoverEnabled: true
              onClicked: page.explorer.openBootEditor(bootCard.modelData.id.substring(7))
            }
          }

          // Your own videos and layouts can be deleted; press twice.
          Rectangle {
            visible: (bootCard.modelData.id.indexOf("video:") === 0 || bootCard.editable) && !page.explorer.bootRotating
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.margins: Style.space(8)
            width: bootDelLabel.implicitWidth + Style.space(14)
            height: Style.space(24)
            radius: page.explorer.cornerRadius
            color: page.explorer.confirmingDelete === bootCard.modelData.id ? page.explorer.danger : page.explorer.shade(bootDelArea.containsMouse ? 0.8 : 0.55)
            border.width: 1
            border.color: page.explorer.confirmingDelete === bootCard.modelData.id ? Qt.lighter(page.explorer.danger, 1.3) : Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.3)

            Text {
              id: bootDelLabel
              anchors.centerIn: parent
              text: page.explorer.tr(page.explorer.confirmingDelete === bootCard.modelData.id ? "Sure?" : "Delete")
              color: page.explorer.confirmingDelete === bootCard.modelData.id ? Commons.Color.background : page.explorer.foreground
              font.family: page.explorer.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: bootDelArea
              anchors.fill: parent
              hoverEnabled: true
              onClicked: page.explorer.deleteBootCard(bootCard.modelData.id)
            }
          }
        }

        Row {
          spacing: Style.space(8)

          Text {
            text: bootCard.modelData.name
            textFormat: Text.PlainText
            color: page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: bootCard.picked ? Font.DemiBold : Font.Normal
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: bootCard.modelData.kind
            textFormat: Text.PlainText
            color: Qt.rgba(page.explorer.accent.r, page.explorer.accent.g, page.explorer.accent.b, 0.9)
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }
    }

    // Snapshot the current lock screen as a static boot background.
    Column {
      spacing: Style.space(6)

      Rectangle {
        width: Style.space(252)
        height: Style.space(142)
        radius: page.explorer.cornerRadius
        color: Qt.rgba(page.explorer.accent.r, page.explorer.accent.g, page.explorer.accent.b, snapshotCardArea.containsMouse ? 0.16 : 0.08)
        border.width: 1
        border.color: Qt.rgba(page.explorer.accent.r, page.explorer.accent.g, page.explorer.accent.b, 0.5)
        Behavior on color { ColorAnimation { duration: 100 } }

        Column {
          anchors.centerIn: parent
          spacing: Style.space(4)
          width: parent.width - Style.space(24)

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "+"
            color: page.explorer.accent
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.heading
          }
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: page.explorer.tr("Snapshot this lock screen")
            color: page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        MouseArea {
          id: snapshotCardArea
          anchors.fill: parent
          hoverEnabled: true
          onClicked: page.explorer.snapshotActiveDesign()
        }
      }

      Text {
        text: page.explorer.tr("%1 as a still").arg(Designs.byId(page.explorer.activeDesignId, page.explorer.userDesigns) ? Designs.byId(page.explorer.activeDesignId, page.explorer.userDesigns).name : page.explorer.tr("current"))
        textFormat: Text.PlainText
        color: page.explorer.muted
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

  }

  // Editor tab, gallery view: existing custom layouts to edit,
  // plus a card to start a new one.
  Flow {
    visible: page.explorer.mainTab === "editor" && page.explorer.bootEditing.length === 0
    width: page.width - Style.space(20)
    spacing: Style.space(14)

    Repeater {
      model: page.explorer.bootCustomDesigns
      Column {
        id: editorCard
        required property var modelData
        spacing: Style.space(6)

        ClippingRectangle {
          // Clips what it shows to the inside of its rounded border, so a design's
          // corners never stick out past the frame (Quickshell.Widgets).
          contentInsideBorder: false
          width: Style.space(252)
          height: Style.space(142)
          radius: page.explorer.cornerRadius
          color: page.explorer.shade(0.3)
          border.width: 1
          border.color: Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, editorCardArea.containsMouse ? 0.4 : 0.15)

          Image {
            anchors.fill: parent
            anchors.margins: 1
            source: page.explorer.bootCardPreview("custom:" + editorCard.modelData)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
          }

          MouseArea {
            id: editorCardArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: page.explorer.openBootEditor(editorCard.modelData)
          }
        }

        Text {
          text: editorCard.modelData
          textFormat: Text.PlainText
          color: page.explorer.foreground
          font.family: page.explorer.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }

    Column {
      spacing: Style.space(6)

      Rectangle {
        width: Style.space(252)
        height: Style.space(142)
        radius: page.explorer.cornerRadius
        color: Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, newBootArea.containsMouse ? 0.10 : 0.04)
        border.width: 1
        border.color: Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.25)
        Behavior on color { ColorAnimation { duration: 100 } }

        Column {
          anchors.centerIn: parent
          spacing: Style.space(4)

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "+"
            color: page.explorer.muted
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.display
          }

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: page.explorer.tr("New layout")
            color: page.explorer.muted
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        MouseArea {
          id: newBootArea
          anchors.fill: parent
          hoverEnabled: true
          onClicked: page.explorer.newBootDesign()
        }
      }

      Text {
        text: page.explorer.tr("One layout, both screens")
        color: page.explorer.muted
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  // Unified layout editor: fields on the left, the matching lock
  // and boot previews on the right. Changes save and re-render.
  Row {
    visible: page.explorer.mainTab === "editor" && page.explorer.bootEditing.length > 0
    spacing: Style.space(24)

    Column {
      width: Style.space(360)
      spacing: Style.space(12)

      Text {
        text: page.explorer.bootEditing
        textFormat: Text.PlainText
        color: page.explorer.foreground
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.body
        font.weight: Font.DemiBold
      }

      BootField {
        label: page.explorer.tr("Background")
        control: "dropdown"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("background", "theme")
        optionNames: page.explorer.bootOptionNames
        options: ["theme", "wallpaper"]
        onSelected: function(o) { page.explorer.bootFormSet("background", o) }
      }
      BootField {
        label: page.explorer.tr("Logo")
        control: "dropdown"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("logo", "theme")
        optionNames: page.explorer.bootOptionNames
        options: ["theme", "none"]
        onSelected: function(o) { page.explorer.bootFormSet("logo", o) }
      }
      BootField {
        label: page.explorer.tr("Title")
        control: "text"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("title", "")
        onEdited: function(t) { page.explorer.bootFormSet("title", t) }
      }
      BootField {
        label: page.explorer.tr("Subtitle")
        control: "text"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("subtitle", "")
        onEdited: function(t) { page.explorer.bootFormSet("subtitle", t) }
      }
      BootField {
        label: page.explorer.tr("Clock (lock screen)")
        control: "toggle"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        on: page.explorer.bootFormGet("clock", "on") === "on"
        onToggled: page.explorer.bootFormSet("clock", page.explorer.bootFormGet("clock", "on") === "on" ? "off" : "on")
      }
      BootField {
        label: page.explorer.tr("Passphrase field")
        control: "dropdown"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("entry", "pill")
        optionNames: page.explorer.bootOptionNames
        options: ["pill", "line", "none"]
        onSelected: function(o) { page.explorer.bootFormSet("entry", o) }
      }
      BootField {
        label: page.explorer.tr("Scanlines")
        control: "toggle"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        on: page.explorer.bootFormGet("scanlines", "off") === "on"
        onToggled: page.explorer.bootFormSet("scanlines", page.explorer.bootFormGet("scanlines", "off") === "on" ? "off" : "on")
      }
      BootField {
        label: page.explorer.tr("Title position")
        control: "stepper"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("title_y", "18")
        onStep: function(d) { page.explorer.bootFormSet("title_y", Math.max(0, Math.min(100, (parseInt(page.explorer.bootFormGet("title_y", "18")) || 18) + d * 4))) }
      }
      BootField {
        label: page.explorer.tr("Title size")
        control: "stepper"
        suffix: ""
        rev: page.explorer.bootFormRev
        onEscaped: page.explorer.handleEscape()
        value: page.explorer.bootFormGet("title_size", "26")
        onStep: function(d) { page.explorer.bootFormSet("title_size", Math.max(10, Math.min(64, (parseInt(page.explorer.bootFormGet("title_size", "26")) || 26) + d * 2))) }
      }
      BootField {
        label: page.explorer.tr("Subtitle position")
        control: "stepper"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("subtitle_y", "26")
        onStep: function(d) { page.explorer.bootFormSet("subtitle_y", Math.max(0, Math.min(100, (parseInt(page.explorer.bootFormGet("subtitle_y", "26")) || 26) + d * 4))) }
      }
      BootField {
        label: page.explorer.tr("Subtitle size")
        control: "stepper"
        suffix: ""
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("subtitle_size", "15")
        onStep: function(d) { page.explorer.bootFormSet("subtitle_size", Math.max(8, Math.min(40, (parseInt(page.explorer.bootFormGet("subtitle_size", "15")) || 15) + d * 1))) }
      }
      BootField {
        label: page.explorer.tr("Field position")
        control: "stepper"
        rev: page.explorer.bootFormRev
        onEscaped: { page.explorer.focusKeys(); page.explorer.handleEscape() }
        value: page.explorer.bootFormGet("entry_y", "72")
        onStep: function(d) { page.explorer.bootFormSet("entry_y", Math.max(0, Math.min(100, (parseInt(page.explorer.bootFormGet("entry_y", "72")) || 72) + d * 4))) }
      }
    }

    Column {
      spacing: Style.space(14)

      // Both previews on one row so neither hides below the fold.
      Row {
        spacing: Style.space(14)

        Column {
          spacing: Style.space(6)
          Text {
            text: page.explorer.tr("Lock screen")
            color: page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
          }
          ClippingRectangle {
            // Clips what it shows to the inside of its rounded border, so a design's
            // corners never stick out past the frame (Quickshell.Widgets).
            contentInsideBorder: false
            id: edLockRect
            width: Math.floor((page.width - Style.space(360) - Style.space(24) - Style.space(14)) / 2)
            height: Math.round(width * 9 / 16)
            radius: page.explorer.cornerRadius
            color: page.explorer.shade(0.3)
            border.width: 1
            border.color: Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.2)
            Text {
              anchors.centerIn: parent
              visible: editorLockPreview.status !== Image.Ready
              text: page.explorer.tr("rendering preview...")
              color: page.explorer.muted
              font.family: page.explorer.fontFamily
              font.pixelSize: Style.font.caption
            }
            Rectangle {
              visible: page.explorer.bootEditBusy
              z: 2
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.margins: Style.space(8)
              width: busyLabel1.implicitWidth + Style.space(14)
              height: Style.space(22)
              radius: page.explorer.cornerRadius
              color: page.explorer.shade(0.6)
              Text {
                id: busyLabel1
                anchors.centerIn: parent
                text: page.explorer.tr("re-rendering…")
                color: page.explorer.foreground
                font.family: page.explorer.fontFamily
                font.pixelSize: Style.font.caption
                SequentialAnimation on opacity {
                  running: page.explorer.bootEditBusy
                  loops: Animation.Infinite
                  NumberAnimation { from: 1; to: 0.35; duration: 600 }
                  NumberAnimation { from: 0.35; to: 1; duration: 600 }
                }
              }
            }
            Image {
              id: editorLockPreview
              anchors.fill: parent; anchors.margins: 1
              source: "file://" + Quickshell.env("HOME") + "/.local/state/kaizian/lockscreen-boot-previews/custom-" + page.explorer.bootEditing + "-lock-" + page.explorer.bootCurrentTheme + ".png?v=" + page.explorer.bootPreviewsVersion
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
            }
          }
        }

        Column {
          spacing: Style.space(6)
          Text {
            text: page.explorer.tr("Boot screen")
            color: page.explorer.foreground
            font.family: page.explorer.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
          }
          ClippingRectangle {
            // Clips what it shows to the inside of its rounded border, so a design's
            // corners never stick out past the frame (Quickshell.Widgets).
            contentInsideBorder: false
            width: edLockRect.width
            height: edLockRect.height
            radius: page.explorer.cornerRadius
            color: page.explorer.shade(0.3)
            border.width: 1
            border.color: Qt.rgba(page.explorer.foreground.r, page.explorer.foreground.g, page.explorer.foreground.b, 0.2)
            Text {
              anchors.centerIn: parent
              visible: editorBootPreview.status !== Image.Ready
              text: page.explorer.tr("rendering preview...")
              color: page.explorer.muted
              font.family: page.explorer.fontFamily
              font.pixelSize: Style.font.caption
            }
            Rectangle {
              visible: page.explorer.bootEditBusy
              z: 2
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.margins: Style.space(8)
              width: busyLabel2.implicitWidth + Style.space(14)
              height: Style.space(22)
              radius: page.explorer.cornerRadius
              color: page.explorer.shade(0.6)
              Text {
                id: busyLabel2
                anchors.centerIn: parent
                text: page.explorer.tr("re-rendering…")
                color: page.explorer.foreground
                font.family: page.explorer.fontFamily
                font.pixelSize: Style.font.caption
                SequentialAnimation on opacity {
                  running: page.explorer.bootEditBusy
                  loops: Animation.Infinite
                  NumberAnimation { from: 1; to: 0.35; duration: 600 }
                  NumberAnimation { from: 0.35; to: 1; duration: 600 }
                }
              }
            }
            Image {
              id: editorBootPreview
              anchors.fill: parent; anchors.margins: 1
              source: page.explorer.bootCardPreview("custom:" + page.explorer.bootEditing)
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
            }
          }
        }
      }

      Text {
        width: edLockRect.width * 2 + Style.space(14)
        wrapMode: Text.WordWrap
        text: page.explorer.tr("Changes save and re-render automatically") + " \u00b7 " + page.explorer.tr("Esc goes back") + " \u00b7 "
          + page.explorer.tr("apply the boot screen from its card, pick the lock screen under Styling or Animation. $USER and $HOST expand.")
        color: page.explorer.muted
        font.family: page.explorer.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
