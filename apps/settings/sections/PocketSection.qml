pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.Commons
import qs.Ui
import "../ui" as Ui

// The pocket: the bar's drawer. The widgets it holds sit behind one mark and
// slide out while the pointer is on it. This page puts widgets in and takes
// them out, which is the pocket's own `members` list in shell.json; the shell
// hands the running pocket the change the moment the file is written. Which
// screens the pocket stays open or shut on is set on the pocket itself, by a
// click, and stays there.
//
// Below the widgets, the icons applications put on the bar: they sit in the
// bar's icon strip, which the pocket usually holds, and an icon can be hidden
// without stopping its application.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var pocket: app.pocketState
  readonly property bool onBar: pocket.onBar === true
  readonly property var members: pocket.members !== undefined ? pocket.members : []
  readonly property var icons: pocket.icons !== undefined ? pocket.icons : ({})
  readonly property bool iconsOnBar: icons.onBar === true
  readonly property var hiddenIcons: icons.hidden !== undefined ? icons.hidden : []

  readonly property string pocketId: "org.kaizian.pocket"
  readonly property string spacerId: "kaizian.spacer"
  // The strip the application icons sit in: the pocket holds it as a matter of
  // course, and its icons are listed below, so it is not offered as a widget.
  readonly property string iconsId: "kaizian.tray"

  // The bar stores ids; the plugin list is where the names are.
  function widgetName(id) {
    var list = app.plugins !== undefined ? app.plugins : []
    for (let i = 0; i < list.length; i++)
      if (list[i].id === id) return String(list[i].name)
    return String(id)
  }

  // Every widget on the bar but the pocket, the icon strip and blank space, in
  // the bar's own order, left to right: what the pocket can hold. A widget that
  // is disabled is not offered; it is not on the bar to be tucked away.
  readonly property var candidates: {
    var layout = app.barState.layout !== undefined ? app.barState.layout : ({})
    var sections = ["left", "center", "right"]
    var out = []
    for (var s = 0; s < sections.length; s++) {
      var list = layout[sections[s]]
      if (list === undefined || list === null) continue
      for (var i = 0; i < list.length; i++) {
        var id = String(list[i])
        if (id === page.pocketId || id === page.spacerId || id === page.iconsId || out.indexOf(id) !== -1) continue
        out.push(id)
      }
    }
    return out
  }

  function isMember(id) { return page.members.indexOf(String(id)) !== -1 }
  function setMember(id, on) { page.app.run(["pocket", on ? "tuck" : "free", String(id)]) }

  readonly property var items: SystemTray.items.values
  function isIconHidden(id) { return page.hiddenIcons.indexOf(String(id)) !== -1 }
  function iconName(item) { return String(item.tooltipTitle || item.title || item.id || "") }
  function iconDetail(item) {
    var id = String(item.id || "")
    var name = page.iconName(item)
    return id !== "" && id !== name ? id : ""
  }
  function setIconShown(id, shown) { page.app.run(["pocket", "icon", shown ? "show" : "hide", String(id)]) }

  // Icons hidden with no application up right now: still listed, so they can
  // be shown again without waiting for the application to start.
  readonly property var awayIcons: {
    var out = []
    for (var i = 0; i < page.hiddenIcons.length; i++) {
      var id = String(page.hiddenIcons[i]), up = false
      for (var j = 0; j < page.items.length; j++)
        if (String(page.items[j].id || "") === id) { up = true; break }
      if (!up) out.push(id)
    }
    return out
  }

  Ui.CalloutCard {
    visible: !page.onBar
    glyph: ""
    label: "The pocket is not on the bar"
    detail: "Enable Pocket on the Bar page and the widgets it can hold will be listed here."
  }

  Ui.SettingGroup {
    title: "In the pocket"
    note: "On tucks a widget away behind the pocket's mark; point at the mark to see it again. The widget keeps its place and its settings."
    visible: page.onBar

    Ui.NoticeRow {
      visible: page.candidates.length === 0
      glyph: ""
      label: "Nothing on the bar to hold"
      description: "Enable some widgets on the Bar page first."
    }

    Repeater {
      model: page.candidates
      Ui.SwitchRow {
        id: widgetRow
        required property var modelData
        label: page.widgetName(modelData)
        description: String(modelData)
        checked: page.isMember(modelData)
        onRequested: function(next) { page.setMember(widgetRow.modelData, next) }
      }
    }
  }

  Ui.SettingGroup {
    title: "Application icons"
    note: "Icons applications put on the bar, in the strip the pocket holds. Off hides an icon; the application keeps running."
    visible: page.iconsOnBar

    Ui.NoticeRow {
      visible: page.items.length === 0
      glyph: ""
      label: "No application has an icon up right now"
      description: "Icons appear here as their applications start."
    }

    Repeater {
      model: page.items
      Ui.SwitchRow {
        id: iconRow
        required property var modelData
        label: page.iconName(modelData)
        description: page.iconDetail(modelData)
        checked: !page.isIconHidden(modelData.id)
        onRequested: function(next) { page.setIconShown(iconRow.modelData.id, next) }
        leadingWidth: Style.space(28)
        leading: Image {
          width: Style.space(18)
          height: Style.space(18)
          fillMode: Image.PreserveAspectFit
          // Decoded at physical pixels, as the bar draws them, or a PNG icon arrives blurry.
          sourceSize.width: Math.round(Style.space(18) * Screen.devicePixelRatio)
          sourceSize.height: Math.round(Style.space(18) * Screen.devicePixelRatio)
          source: String(iconRow.modelData.icon || "")
        }
      }
    }
  }

  Ui.SettingGroup {
    title: "Hidden, not running"
    note: "Hidden icons whose application is not up now. On shows the icon again when it is."
    visible: page.iconsOnBar && page.awayIcons.length > 0

    Repeater {
      model: page.awayIcons
      Ui.SwitchRow {
        id: awayRow
        required property var modelData
        label: String(modelData)
        checked: false
        onRequested: function(next) { page.setIconShown(awayRow.modelData, next) }
      }
    }
  }
}
