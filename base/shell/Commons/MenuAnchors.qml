pragma Singleton
import QtQuick
import Quickshell

// The Kaizian menu's buttons, so the menu can come out of the one it was
// opened from, and a hotkey can open it from the button on the focused screen
// (Settings > Bar > Kaizian menu). A button adds itself with the screen edge it sits
// against and leaves when it goes; rect() says where it is right now.
Singleton {
  id: root

  property var entries: []

  // rank orders the buttons for a hotkey: the bar's (0) before the dock's (1).
  function add(item, edge, rank) {
    if (!item) return
    var next = entries.filter(function(entry) { return entry.item !== item })
    next.push({ item: item, edge: edge, rank: Number(rank) || 0 })
    next.sort(function(a, b) { return a.rank - b.rank })
    entries = next
  }

  function remove(item) {
    entries = entries.filter(function(entry) { return entry.item !== item })
  }

  // The item's rectangle on its screen, in the screen's logical pixels, and
  // the edge it sits against: what the menu's open payload carries as anchor.
  // Null when the item has no window on a screen, or is not showing.
  function rect(item, edge) {
    if (!item || !item.visible || item.width <= 0 || item.height <= 0) return null
    var win = item.QsWindow ? item.QsWindow.window : null
    if (!win || !win.screen || !win.contentItem) return null
    var screen = win.screen
    var point = item.mapToItem(win.contentItem, 0, 0)
    var a = win.anchors || ({})
    var m = win.margins || ({})
    // A layer surface sits against the edges it is anchored to, its margins
    // away; anchored to neither edge of an axis, it is centered on it.
    var wx = a.left ? (m.left || 0)
      : a.right ? screen.width - win.width - (m.right || 0)
      : Math.round((screen.width - win.width) / 2)
    var wy = a.top ? (m.top || 0)
      : a.bottom ? screen.height - win.height - (m.bottom || 0)
      : Math.round((screen.height - win.height) / 2)
    var side = String(typeof edge === "function" ? edge() : (edge || "top"))
    if (["top", "bottom", "left", "right"].indexOf(side) < 0) side = "top"
    return {
      screen: String(screen.name),
      x: Math.round(wx + point.x), y: Math.round(wy + point.y),
      w: Math.round(item.width), h: Math.round(item.height),
      edge: side
    }
  }

  // The first button showing on the named screen, by rank.
  function on(screenName) {
    for (var i = 0; i < entries.length; i++) {
      var r = rect(entries[i].item, entries[i].edge)
      if (r && r.screen === String(screenName)) return r
    }
    return null
  }
}
