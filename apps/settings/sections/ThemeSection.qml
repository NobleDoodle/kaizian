import QtQuick
import qs.Commons
import qs.Ui
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
Ui.SectionBody {
  id: page
  property var app: null

  // The list is read when the page opens and again after a theme is set, not
  // on a timer: a theme changes when someone changes it.
  Component.onCompleted: app.readThemes()

  // Which tile the click claimed is held by the window, not here: applying a
  // theme can rebuild this page, and a mark that dies with the page is a ring
  // that jumps back to the old theme half way through the switch.

  Ui.SettingGroup {
    // First, so it is in view without scrolling past every theme.
    title: "Make your own"

    Ui.ActionRow {
      label: "Theme Maker"
      description: "Design a theme from a picture or by hand, and apply it to the whole desktop."
      buttonText: "Open"
      onTriggered: { page.app.run(["apps", "launch", "aether"]); page.app.hide() }
    }
  }

  Ui.SettingGroup {
    // The page is called Theme and the pictures are the choice, so a heading
    // over them would say the page's name a second time.
    visible: !searchEmpty

    Ui.PictureGrid {
      items: page.themeTiles
      // A preview is a whole desktop, so never smaller than two across; a wide
      // window (Settings tiled on a big screen) adds columns rather than
      // stretching two previews to half the screen each.
      tileWidth: Style.space(380)
      columns: Math.max(2, Math.floor((width + spacing) / (tileWidth + spacing)))
      onChose: function(name) { page.app.setTheme(name) }
    }
  }

  readonly property var themeTiles: {
    var out = []
    var list = app.themeList
    for (var i = 0; i < list.length; i++)
      out.push({ source: list[i].preview, title: list[i].name, value: list[i].name,
                 current: app.themePending !== "" ? list[i].name === app.themePending
                                                  : list[i].current === true })
    return out
  }

}
