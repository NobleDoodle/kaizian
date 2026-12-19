import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
Ui.SectionBody {
  id: page
  property var app: null

  Component.onCompleted: app.readWallpapers()

  Ui.SettingGroup {
    // The wallpapers of the theme in force, plus any you dropped into
    // ~/.config/kaizian/backgrounds for it — the two places Kaizian's own
    // "next background" walks, in its order.
    title: ""
    note: page.app.wallpaperList.length === 0
      ? "This theme ships no backgrounds." : ""

    Ui.PictureGrid {
      items: page.wallpaperTiles
      // Never fewer than two, as the themes: a wallpaper is judged on what it
      // looks like. A wide window adds columns instead of stretching two.
      tileWidth: Style.space(380)
      columns: Math.max(2, Math.floor((width + spacing) / (tileWidth + spacing)))
      aspect: 16 / 9
      onChose: function(path) { page.app.run(["theme", "bg", path]) }
    }
  }

  // Add a wallpaper to this theme: one button beside the page name. The image is picked from
  // Pictures or Downloads in Kaizian's file menu, copied into the theme's own folder in
  // ~/.config/kaizian/backgrounds and set at once (owner, 2026-12-18).
  property Component headerControl: Component {
    Ui.PillButton {
      text: pickProcess.running ? "Pick an image…" : "Add wallpaper…"
      enabled: !pickProcess.running
      onClicked: pickProcess.running = true
    }
  }

  Process {
    id: pickProcess
    command: ["bash", page.app.helperPath, "theme", "bg-pick"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var path = String(text || "").trim()
        if (path !== "") page.app.run(["theme", "bg-add", path])
      }
    }
  }

  readonly property var wallpaperTiles: {
    var out = []
    var list = app.wallpaperList
    for (var i = 0; i < list.length; i++)
      out.push({ source: list[i].path, title: list[i].title,
                 value: list[i].path, current: list[i].current === true })
    return out
  }
}
