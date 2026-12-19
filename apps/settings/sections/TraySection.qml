pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.Commons
import qs.Ui
import "../ui" as Ui

// The icons in the bar's tray, and which of them it hides. The icons come from
// the session itself, every status icon an application has put up, as the bar
// sees them; what is hidden is the tray widget's own list in shell.json, which
// the bar follows the moment it is written. The bar's drawer and pinning stay
// the bar's business: here an icon is shown or hidden, nothing finer.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var tray: app.trayState
  readonly property bool onBar: tray.onBar === true
  readonly property var hidden: tray.hidden !== undefined ? tray.hidden : []
  readonly property var items: SystemTray.items.values

  function isHidden(id) { return page.hidden.indexOf(String(id)) !== -1 }
  function nameOf(item) { return String(item.tooltipTitle || item.title || item.id || "") }
  function detailOf(item) {
    var id = String(item.id || "")
    var name = page.nameOf(item)
    return id !== "" && id !== name ? id : ""
  }
  function setShown(id, shown) { page.app.run(["tray", shown ? "show" : "hide", String(id)]) }

  // Ids the tray hides with no icon up right now: still listed, so they can be
  // shown again without waiting for the application to start.
  readonly property var away: {
    var out = []
    for (var i = 0; i < page.hidden.length; i++) {
      var id = String(page.hidden[i]), up = false
      for (var j = 0; j < page.items.length; j++)
        if (String(page.items[j].id || "") === id) { up = true; break }
      if (!up) out.push(id)
    }
    return out
  }

  Ui.CalloutCard {
    visible: !page.onBar
    glyph: ""
    label: "The tray is not on the bar"
    detail: "Put the tray widget back on the Bar page and the icons will be listed here."
  }

  // "Tray icons", not "Icons": the Icons page beside this one is the icon theme.
  Ui.SettingGroup {
    title: "Tray icons"
    note: page.onBar ? "Every status icon an application has put in the tray. Off hides it from the tray; the application keeps running."
                     : ""
    visible: page.onBar

    Ui.NoticeRow {
      visible: page.items.length === 0
      glyph: ""
      label: "No application has a tray icon up right now"
      description: "Icons appear here as their applications start."
    }

    Repeater {
      model: page.items
      Ui.SwitchRow {
        id: row
        required property var modelData
        label: page.nameOf(modelData)
        description: page.detailOf(modelData)
        checked: !page.isHidden(modelData.id)
        onRequested: function(next) { page.setShown(row.modelData.id, next) }
        leadingWidth: Style.space(28)
        leading: Image {
          width: Style.space(18)
          height: Style.space(18)
          fillMode: Image.PreserveAspectFit
          // Decoded at physical pixels, as the bar draws them, or a PNG icon arrives blurry.
          sourceSize.width: Math.round(Style.space(18) * Screen.devicePixelRatio)
          sourceSize.height: Math.round(Style.space(18) * Screen.devicePixelRatio)
          source: String(row.modelData.icon || "")
        }
      }
    }
  }

  Ui.SettingGroup {
    title: "Hidden, not running"
    note: "Hidden tray icons whose application is not up now. On shows the icon again when it is."
    visible: page.onBar && page.away.length > 0

    Repeater {
      model: page.away
      Ui.SwitchRow {
        id: awayRow
        required property var modelData
        label: String(modelData)
        checked: false
        onRequested: function(next) { page.setShown(awayRow.modelData, next) }
      }
    }
  }
}
