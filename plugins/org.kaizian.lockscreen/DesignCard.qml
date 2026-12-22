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

// One design in the explorer's grid: its live preview, or a picture of it
// taken once it settled, with its name, tags and star.
Item {
  id: cell
  // The explorer the grid belongs to (Explorer.qml), and the grid itself.
  property var explorer: null
  readonly property var view: GridView.view
  required property var modelData
  required property int index
  readonly property bool selected: index === cell.explorer.selectedIndex
  readonly property bool active: modelData.id === cell.explorer.activeDesignId
  // A preview is a whole lock screen, so only the ones on screen are
  // worth drawing. The rest stay built but out of the scene graph.
  readonly property bool inView: (y + height > cell.view.contentY - cell.view.cellHeight / 2)
    && (y < cell.view.contentY + cell.view.height + cell.view.cellHeight / 2)
  width: cell.view.cellWidth
  height: cell.view.cellHeight

  // Its turn to build: see thumbSlots. Once started it stays built.
  readonly property int rank: index - cell.explorer.gridTopRow * cell.explorer.columns
  readonly property bool mayLoad: inView && rank < cell.explorer.thumbSlots
  property bool wanted: false
  onMayLoadChanged: if (mayLoad) wanted = true
  Component.onCompleted: if (mayLoad) wanted = true

  readonly property string cachedThumb: cell.explorer.thumbFor(modelData.id)
  readonly property bool designUp: thumbLoader.status === Loader.Ready && !!thumbLoader.item && !!thumbLoader.item.item
  // Over a picture the live design fades in once it has had a moment
  // to draw; with no picture it shows as soon as it is there.
  property bool liveShown: false
  onDesignUpChanged: {
    if (!designUp) return
    if (cachedThumb.length === 0) liveShown = true
    else thumbnailRevealTimer.restart()
    if (cachedThumb.length === 0) grabTimer.restart()
  }
  onCachedThumbChanged: if (cachedThumb.length === 0 && designUp) grabTimer.restart()
  Timer { id: thumbnailRevealTimer; interval: 700; onTriggered: cell.liveShown = true }
  // A first picture soon, so a quick change of tab already has one,
  // and a second once slow wallpapers and intros have finished.
  Timer { id: grabTimer; interval: 1200; onTriggered: { cell.grabThumb(false); regrabTimer.restart() } }
  Timer { id: regrabTimer; interval: 3500; onTriggered: cell.grabThumb(true) }
  function grabThumb(again) {
    if (!cell.explorer.opened || !cell.inView || !thumbLoader.item || (!again && cell.cachedThumb.length > 0)) return
    var id = cell.modelData.id
    var key = cell.explorer.thumbStateKey
    var dpr = Screen.devicePixelRatio || 1
    thumbLoader.item.grabToImage(function(result) { cell.explorer.keepThumb(id, key, result) },
      Qt.size(Math.round(cell.explorer.thumbWidth * dpr), Math.round(cell.explorer.thumbHeight * dpr)))
  }

  ClippingRectangle {
    // Clips what it shows to the inside of its rounded border, so a design's
    // corners never stick out past the frame (Quickshell.Widgets).
    contentInsideBorder: false
    id: frame
    width: cell.explorer.thumbWidth
    height: cell.explorer.thumbHeight
    radius: cell.explorer.cornerRadius
    color: Commons.Color.background
    border.width: cell.selected ? 3 : 1
    border.color: cell.selected ? cell.explorer.accent : Qt.rgba(cell.explorer.foreground.r, cell.explorer.foreground.g, cell.explorer.foreground.b, 0.18)

    Item {
      anchors.fill: parent
      anchors.margins: frame.border.width
      clip: true
      Image {
        anchors.fill: parent
        visible: cell.inView && String(source).length > 0 && !(cell.liveShown && cell.designUp)
        source: cell.cachedThumb
        cache: false
        smooth: true
      }
      Item {
        width: cell.explorer.screenW
        height: cell.explorer.screenH
        scale: (frame.width - frame.border.width * 2) / cell.explorer.screenW
        transformOrigin: Item.TopLeft
        visible: cell.inView
        opacity: cell.liveShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Loader {
          id: thumbLoader
          anchors.fill: parent
          asynchronous: true
          active: cell.wanted
          sourceComponent: LockHost {
            stillTextureSize: Qt.size(cell.explorer.thumbWidth, cell.explorer.thumbHeight)
            designId: cell.modelData.id
            revision: cell.explorer.service ? cell.explorer.service.designsRevision : 0
            userDesigns: cell.explorer.userDesigns
            twelveHour: cell.explorer.twelveHour
            wallpaperBlur: cell.explorer.wallpaperBlurValue
            wallpaperDim: cell.explorer.wallpaperDimShift
            uiScale: cell.explorer.uiScale
            holdStill: cell.explorer.motionReduced
            strings: cell.explorer.lockStrings
            fullName: cell.explorer.accountName
            showLayoutBadge: cell.explorer.showLayoutBadge
            showCapsBadge: cell.explorer.showCapsBadge
            allowPasswordToggle: cell.explorer.allowPasswordToggle
            showAuthIcons: cell.explorer.showAuthIcons
            backgroundPath: cell.explorer.service ? cell.explorer.service.backgroundPath : ""
            backgroundVersion: cell.explorer.service ? cell.explorer.service.backgroundVersion : 0
            avatarPath: cell.explorer.service ? cell.explorer.service.avatarPath : ""
            avatarVersion: cell.explorer.service ? cell.explorer.service.avatarVersion : 0
            fingerprintConfigured: cell.explorer.service ? cell.explorer.service.fingerprintConfigured : false
            inputEnabled: false
            loadBackground: cell.explorer.opened
            passwordText: "kaizian"
            videoPath: cell.explorer.service ? cell.explorer.service.videoPath : ""
            // Only the cell on screen decodes, the rest hold still.
            videoPlaying: cell.inView
          }
        }
      }
    }

    Rectangle {
      anchors.left: parent.left; anchors.top: parent.top; anchors.margins: Style.space(10)
      width: Style.space(24); height: Style.space(24); radius: 5
      color: cell.explorer.shade(0.55)
      Text {
        anchors.centerIn: parent
        text: (cell.index + 1)
        color: cell.explorer.foreground
        font.family: cell.explorer.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    // Favorite: shown when starred, and on the selected card as the
    // way to star it with the mouse. Above the card's own click area,
    // which is declared after it.
    Rectangle {
      z: 2
      readonly property bool starred: cell.explorer.isFavorite(cell.modelData.id)
      visible: starred || cell.selected
      anchors.left: parent.left; anchors.top: parent.top
      anchors.leftMargin: Style.space(40); anchors.topMargin: Style.space(10)
      width: Style.space(24); height: Style.space(24); radius: 5
      color: cell.explorer.shade(0.55)
      Text {
        anchors.centerIn: parent
        text: parent.starred ? "★" : "☆"
        color: parent.starred ? cell.explorer.accent : cell.explorer.muted
        font.family: cell.explorer.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      MouseArea {
        anchors.fill: parent
        z: 1
        onClicked: {
          cell.explorer.selectedIndex = cell.index
          if (cell.explorer.service && typeof cell.explorer.service.toggleFavorite === "function") cell.explorer.service.toggleFavorite(cell.modelData.id)
        }
      }
    }

    Rectangle {
      visible: cell.active
      anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Style.space(10)
      width: activeText.implicitWidth + Style.space(14); height: Style.space(24); radius: cell.explorer.cornerRadius
      color: cell.explorer.accent
      Text {
        id: activeText
        anchors.centerIn: parent
        text: "󰄬 " + cell.explorer.tr("Active")
        color: Commons.Color.background
        font.family: cell.explorer.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    MouseArea {
      anchors.fill: parent
      onClicked: cell.explorer.selectedIndex = cell.index
      onDoubleClicked: { cell.explorer.selectedIndex = cell.index; cell.explorer.apply() }
    }

    Row {
      visible: cell.selected
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.margins: Style.space(10)
      spacing: Style.space(6)
      Rectangle {
        width: useLabel.implicitWidth + Style.space(16); height: Style.space(26); radius: 6
        color: cell.explorer.accent
        Text {
          id: useLabel
          anchors.centerIn: parent
          text: cell.explorer.tr("Use") + "  ⏎"
          color: Commons.Color.background
          font.family: cell.explorer.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        MouseArea { anchors.fill: parent; onClicked: { cell.explorer.selectedIndex = cell.index; cell.explorer.apply() } }
      }
      // While the design follows the theme, Use picks for the theme that
      // is on; this picks for all of them and forgets the per-theme picks.
      Rectangle {
        visible: cell.explorer.followTheme
        width: allLabel.implicitWidth + Style.space(16); height: Style.space(26); radius: 6
        color: cell.explorer.shade(0.6)
        border.width: 1
        border.color: Qt.rgba(cell.explorer.accent.r, cell.explorer.accent.g, cell.explorer.accent.b, 0.6)
        Text {
          id: allLabel
          anchors.centerIn: parent
          text: cell.explorer.tr("All themes") + "  ⇧⏎"
          color: cell.explorer.foreground
          font.family: cell.explorer.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        MouseArea { anchors.fill: parent; onClicked: { cell.explorer.selectedIndex = cell.index; cell.explorer.apply(true) } }
      }
      Rectangle {
        width: custLabel.implicitWidth + Style.space(16); height: Style.space(26); radius: 6
        color: cell.explorer.shade(0.6)
        border.width: 1
        border.color: Qt.rgba(cell.explorer.foreground.r, cell.explorer.foreground.g, cell.explorer.foreground.b, 0.25)
        Text {
          id: custLabel
          anchors.centerIn: parent
          text: cell.modelData.designer ? cell.explorer.tr("Design") + "  E"
            : (cell.modelData.path ? cell.explorer.tr("Edit") + "  E" : cell.explorer.tr("Customize") + "  C")
          color: cell.explorer.foreground
          font.family: cell.explorer.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        MouseArea { anchors.fill: parent; onClicked: { cell.explorer.selectedIndex = cell.index; cell.explorer.customizeSelected() } }
      }
      // Only your own designs can be deleted; two clicks to confirm.
      Rectangle {
        visible: cell.modelData.path ? true : false
        width: delLabel.implicitWidth + Style.space(16); height: Style.space(26); radius: 6
        color: cell.explorer.confirmingDelete === cell.modelData.id ? cell.explorer.danger : cell.explorer.shade(0.6)
        border.width: 1
        border.color: cell.explorer.confirmingDelete === cell.modelData.id ? Qt.lighter(cell.explorer.danger, 1.3) : Qt.rgba(cell.explorer.foreground.r, cell.explorer.foreground.g, cell.explorer.foreground.b, 0.25)
        Text {
          id: delLabel
          anchors.centerIn: parent
          text: cell.explorer.tr(cell.explorer.confirmingDelete === cell.modelData.id ? "Sure?" : "Delete") + "  X"
          color: cell.explorer.confirmingDelete === cell.modelData.id ? Commons.Color.background : cell.explorer.foreground
          font.family: cell.explorer.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        MouseArea { anchors.fill: parent; onClicked: { cell.explorer.selectedIndex = cell.index; cell.explorer.deleteSelected() } }
      }
    }
  }

  Column {
    anchors.top: frame.bottom
    anchors.topMargin: Style.space(8)
    width: cell.explorer.thumbWidth
    spacing: 2
    Row {
      spacing: Style.space(8)
      Text {
        text: cell.modelData.name
        textFormat: Text.PlainText
        color: cell.selected ? cell.explorer.foreground : cell.explorer.muted
        font.family: cell.explorer.fontFamily
        font.pixelSize: Style.font.title
        font.weight: cell.selected ? Font.DemiBold : Font.Normal
      }
      Row {
        spacing: Style.space(4)
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
          model: cell.modelData.tags || []
          Rectangle {
            required property string modelData
            width: tagLabel.implicitWidth + Style.space(10)
            height: Style.space(18)
            radius: 4
            color: Qt.rgba(cell.explorer.foreground.r, cell.explorer.foreground.g, cell.explorer.foreground.b, 0.08)
            Text {
              id: tagLabel
              anchors.centerIn: parent
              text: {
                var cats = Designs.categories()
                for (var i = 0; i < cats.length; i++) if (cats[i].id === parent.modelData) return cell.explorer.tr(cats[i].name)
                return parent.modelData
              }
              textFormat: Text.PlainText
              color: cell.explorer.muted
              font.family: cell.explorer.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }
    Text {
      width: parent.width
      text: cell.modelData.description + (cell.modelData.credit ? "  ·  " + cell.explorer.tr("Clip by %1").arg(cell.modelData.credit) : "")
      textFormat: Text.PlainText
      color: cell.explorer.muted
      font.family: cell.explorer.fontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
      maximumLineCount: 1
    }
  }
}
