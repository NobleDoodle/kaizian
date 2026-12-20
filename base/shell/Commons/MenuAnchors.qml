pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The Kaizian menu's buttons, so the menu can come out of the one it was
// opened from, and a hotkey can open it from the button on the focused screen
// (Settings > Bar > Kaizian menu). A button adds itself with the screen edge it sits
// against and leaves when it goes; rect() says where it is right now.
Singleton {
  id: root

  property var entries: []

  // rank orders the buttons for a hotkey: the bar's (0) before the dock's (1).
  // surface: the bar or dock the button sits on (default: the button's whole
  // window); the menu keeps its gap from that surface's edge.
  function add(item, edge, rank, surface) {
    if (!item) return
    var next = entries.filter(function(entry) { return entry.item !== item })
    next.push({ item: item, edge: edge, rank: Number(rank) || 0, surface: surface || null })
    next.sort(function(a, b) { return a.rank - b.rank })
    entries = next
  }

  function remove(item) {
    entries = entries.filter(function(entry) { return entry.item !== item })
  }

  // The item's rectangle on its screen, in the screen's logical pixels, and
  // the edge it sits against: what the menu's open payload carries as anchor.
  // Null when the item has no window on a screen, or is not showing.
  function rect(item, edge, surface) {
    root.refreshReserved()
    if (!item || !item.visible || item.width <= 0 || item.height <= 0) return null
    var win = item.QsWindow ? item.QsWindow.window : null
    if (!win || !win.screen || !win.contentItem) return null
    var screen = win.screen
    var point = item.mapToItem(win.contentItem, 0, 0)
    var a = win.anchors || ({})
    var m = win.margins || ({})
    // A layer surface sits against the edges it is anchored to, its margins
    // away; anchored to neither edge of an axis, it is centered on it.
    // Anchored to both ends of an axis, a surface that keeps clear of other
    // surfaces' exclusive zones (a dock under a top bar) is shorter than the
    // screen, and starts after the zone at its start: Hyprland's reserved area.
    var reserved = root.reservedFor(screen)
    function start(low, high, length, whole, marginLow, marginHigh, reservedLow) {
      if (low && high) {
        var shrink = whole - marginLow - marginHigh - length
        return marginLow + (shrink > 0 ? Math.min(reservedLow, shrink) : 0)
      }
      if (low) return marginLow
      if (high) return whole - length - marginHigh
      return Math.round((whole - length) / 2)
    }
    var wx = start(a.left, a.right, win.width, screen.width, m.left || 0, m.right || 0, reserved[0])
    var wy = start(a.top, a.bottom, win.height, screen.height, m.top || 0, m.bottom || 0, reserved[1])
    var side = String(typeof edge === "function" ? edge() : (edge || "top"))
    if (["top", "bottom", "left", "right"].indexOf(side) < 0) side = "top"
    // line: the inner edge of the bar or dock (its surface, or else the whole
    // window), facing away from the screen edge, where the menu's gap starts.
    var sx = wx, sy = wy, sw = win.width, sh = win.height
    if (surface && surface.mapToItem && surface.visible !== false) {
      var sp = surface.mapToItem(win.contentItem, 0, 0)
      sx = wx + sp.x; sy = wy + sp.y; sw = surface.width; sh = surface.height
    }
    var line = side === "top" ? sy + sh : side === "bottom" ? sy : side === "left" ? sx + sw : sx
    return {
      screen: String(screen.name),
      x: Math.round(wx + point.x), y: Math.round(wy + point.y),
      w: Math.round(item.width), h: Math.round(item.height),
      edge: side, line: Math.round(line)
    }
  }

  // [left, top, right, bottom] Hyprland keeps for exclusive zones (bars, docks)
  // on each screen, by name, from `hyprctl monitors`: asked again whenever a
  // button's place is read or a menu opens (Quickshell's own monitor objects
  // come back without it). Bindings on reservedFor() follow the answer.
  property var reserved: ({})

  function reservedFor(screen) {
    var r = screen ? root.reserved[String(screen.name)] : null
    return r || [0, 0, 0, 0]
  }

  function refreshReserved() {
    if (!reservedProc.running) reservedProc.running = true
  }

  Process {
    id: reservedProc
    command: ["hyprctl", "-j", "monitors"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var next = ({})
          var list = JSON.parse(text)
          for (var i = 0; i < list.length; i++) {
            var r = list[i].reserved
            if (list[i].name && r && r.length === 4)
              next[String(list[i].name)] = [Number(r[0]) || 0, Number(r[1]) || 0, Number(r[2]) || 0, Number(r[3]) || 0]
          }
          root.reserved = next
        } catch (e) {
          // hyprctl missing or Hyprland not running: keep the last answer.
        }
      }
    }
  }

  Component.onCompleted: refreshReserved()

  // The first button showing on the named screen, by rank.
  function on(screenName) {
    for (var i = 0; i < entries.length; i++) {
      var r = rect(entries[i].item, entries[i].edge, entries[i].surface)
      if (r && r.screen === String(screenName)) return r
    }
    return null
  }
}
