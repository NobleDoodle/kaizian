import QtQuick
import qs.Commons
import "../ui" as Ui
import "../ui/stamps.js" as Stamps

// Icons: one icon set for every theme, with folders in the theme's color.
// Each set is shown by the same eight icons drawn from its own files
// (lib/icon_previews.py), every one as Theme Sync would draw it for the
// current theme: folders in its colors (kaizian-theme-sync icons preview), each a new
// file per palette, so a theme change redraws the cards at the next poll.
// Theme Sync's service draws the icons; this page chooses.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var info: app.iconsInfo || ({})
  readonly property var status: info.status || ({})
  readonly property var previews: info.previews || ({})
  readonly property bool enabled: info.enabled !== false
  readonly property string chosen: String(status.icon_set || "reversal")

  Timer {
    interval: 4000
    running: page.app.shown
    repeat: true
    triggeredOnStart: true
    onTriggered: page.app.pollIcons()
  }

  function when(stamp) {
    if (!stamp) return "never"
    var date = new Date(Number(stamp) * 1000)
    return isNaN(date.getTime()) ? String(stamp) : date.toLocaleString(Qt.locale(), Stamps.pattern(Qt.locale().dateFormat(Locale.ShortFormat), Qt.locale().timeFormat(Locale.ShortFormat)))
  }

  readonly property var sets: [
    { id: "reversal", name: "Reversal", note: "Colorful and rounded, in the color nearest your accent. Covers apps it lacks." },
    { id: "whitesur", name: "WhiteSur", note: "macOS-style. Apps it lacks keep their own icon." },
    { id: "yaru", name: "Yaru", note: "Ubuntu's icons. Apps it lacks keep their own icon." },
    { id: "adwaita", name: "Adwaita", note: "GNOME's own. Every app keeps its own icon." }
  ]

  Ui.SettingGroup {
    title: "Icon set"
    note: page.enabled ? "Used by every theme. Folders take the theme's color."
      : "Icons are off in Theme Sync, so apps show their own icons. Choosing a set turns them back on."

    Grid {
      id: setGrid
      width: parent.width
      columns: width > Style.space(720) ? 2 : 1
      spacing: Style.space(12)

      Repeater {
        model: page.sets

        delegate: Rectangle {
          id: card
          required property var modelData
          readonly property var preview: page.previews[modelData.id] || ({ installed: false, icons: [] })
          readonly property bool installed: preview.installed === true
          readonly property bool current: page.chosen === modelData.id && page.enabled

          width: (setGrid.width - setGrid.spacing * (setGrid.columns - 1)) / setGrid.columns
          height: Style.space(176)
          radius: Style.cornerRadius
          color: Ui.Palette.surface
          border.width: current ? 2 : 1
          border.color: current ? Ui.Palette.accent
            : Qt.rgba(Ui.Palette.foreground.r, Ui.Palette.foreground.g, Ui.Palette.foreground.b, cardMouse.containsMouse ? 0.35 : 0.12)
          opacity: installed ? 1 : 0.5

          Grid {
            id: iconRow
            anchors.top: parent.top
            anchors.topMargin: Style.space(16)
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 4
            rowSpacing: Style.space(10)
            columnSpacing: Style.space(18)

            // Only the icons the set has: a gap reads as a broken icon.
            Repeater {
              model: (card.preview.icons || []).filter(function(path) { return String(path || "") !== "" })
              delegate: Item {
                required property var modelData
                width: Style.space(40)
                height: Style.space(40)
                Image {
                  anchors.fill: parent
                  source: "file://" + String(parent.modelData)
                  sourceSize.width: Math.round(width * Screen.devicePixelRatio)
                  sourceSize.height: Math.round(height * Screen.devicePixelRatio)
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  asynchronous: true
                }
              }
            }
          }

          Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Style.space(14)
            spacing: Style.space(2)

            Text {
              text: card.modelData.name + (card.installed ? "" : "  (not installed)") + (card.current ? "  ✓" : "")
              color: card.current ? Ui.Palette.accent : Ui.Palette.foreground
              font.family: Ui.Palette.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              width: parent.width
              text: card.modelData.note
              wrapMode: Text.WordWrap
              color: Ui.Palette.muted
              font.family: Ui.Palette.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: card.installed
            cursorShape: card.installed ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
              if (!page.enabled) page.app.run(["themesync", "framework", "icons", "on"])
              if (!card.current) page.app.run(["icons", "set", card.modelData.id])
            }
          }
        }
      }
    }
  }

  Ui.SettingGroup {
    title: "Folders and apps"

    Ui.ChoiceRow {
      label: "Folder color"
      description: "Where folders take their color from in each theme: now " + String(page.status.face || "unknown") + "."
      value: String(page.status.mode || "accent")
      // Each mode's dot is the color it gives folders in this theme (Theme Sync's status).
      options: [
        { value: "background", label: "Sidebar highlight" },
        { value: "accent", label: "Accent" },
        { value: "border", label: "Window border" },
        { value: "yaru", label: "Theme's Yaru color" }
      ].filter(function(option) {
        var modes = page.status.modes || {}
        return option.value !== "yaru" || (modes.yaru && modes.yaru.available === true)
      }).map(function(option) {
        var mode = (page.status.modes || {})[option.value] || {}
        return mode.face ? Object.assign({ swatch: String(mode.face) }, option) : option
      })
      onPicked: function(next) { page.app.run(["icons", "folders", next]) }
    }

    Ui.SwitchRow {
      visible: page.chosen === "reversal"
      label: "Covers for other apps"
      description: "Puts apps Reversal has no icon for on its rounded plate, so the dock and the app menu match."
      checked: page.status.covers === true
      onRequested: function(next) { page.app.run(["icons", "covers", next ? "on" : "off"]) }
    }

    Ui.FactGrid {
      columns: 4
      layout: [
        { key: "base", label: "Inherits" },
        { key: "apps", label: "App icons" },
        { key: "applied", label: "Last drawn", span: 2 }
      ]
      values: {
        var last = page.status.last_apply || {}
        var drawn = (last.clip || 0) + (last.plate || 0) + (last.plain || 0)
        return {
          base: page.enabled ? String(page.status.base || "") : "off",
          apps: last.alias !== undefined ? drawn + " drawn, " + last.alias + " from the set" : "",
          applied: page.status.applying ? "drawing now..." : page.when(last.applied_at)
        }
      }
    }

    Ui.NoticeRow {
      visible: String(page.status.error || "") !== ""
      urgent: true
      label: "The icons could not be drawn"
      description: String(page.status.error || "")
    }

    Ui.ActionRow {
      label: "Draw the icons again"
      description: "After installing apps, or if an icon looks out of date."
      buttonText: "Draw again"
      actionEnabled: page.enabled && !page.status.applying
      onTriggered: page.app.run(["icons", "apply"])
    }
  }

  Ui.SettingGroup {
    title: "Credits"
    note: "Reversal (yeyushengfan258, GPL-3.0), WhiteSur (vinceliuice, GPL-3.0), "
      + "Yaru (Ubuntu community, CC BY-SA 4.0), Adwaita (GNOME Project, CC BY-SA 3.0 or LGPL-3.0)."
  }
}
