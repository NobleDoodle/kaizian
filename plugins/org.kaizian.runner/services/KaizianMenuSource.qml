import QtQuick
import Quickshell
import Quickshell.Io
// The shell's menu model, from the shell's own folder: the runner reads the menu,
// its translations and its guards exactly as the Kaizian menu does.
import "root:/plugins/menu/MenuModel.js" as MenuModel
import "../core/KaizianMenu.js" as KaizianMenu

Item {
  id: source

  property string kaizianPath: Quickshell.env("KAIZIAN_PATH") || "/usr/share/kaizian"
  readonly property string defaultPath: source.kaizianPath + "/default/kaizian/kaizian-menu.jsonc"
  readonly property string userPath: Quickshell.env("HOME") + "/.config/kaizian/extensions/kaizian-menu.jsonc"
  // The display language, as the shell's menu reads it (kaizian-language owns the file).
  readonly property string languagePath: Quickshell.env("KAIZIAN_LANGUAGE_FILE") || ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/kaizian/language")
  property string language: "en"
  property var catalog: ({})

  property var defaultItems: []
  property var userItems: []
  property var tree: KaizianMenu.buildTree(MenuModel, [], [])
  property var guards: ({ when: {}, checked: {}, disabled: {} })
  property var providerItems: ({})
  property bool loading: guardProc.running || providerProc.running
  property int revision: 0

  signal message(string level, string text, var metadata)

  // Rows whose ids can stand in a guard's output line.
  function guardItems(tree) {
    var items = Object.create(null)
    for (var i = 0; i < tree.order.length; i++) {
      var id = tree.order[i]
      if (!Object.prototype.hasOwnProperty.call(tree.items, id)) continue
      var item = tree.items[id]
      if (item && /^[A-Za-z0-9._-]+$/.test(item.id)) items[item.id] = item
    }
    return items
  }

  function guardKeys(items) {
    var keys = []
    for (var id in items) {
      if (items[id].when) keys.push(id + ":w")
      if (items[id].checked) keys.push(id + ":c")
      if (items[id].disabled) keys.push(id + ":d")
    }
    return keys
  }

  // Published only when the batch finished and answered every guard asked of it:
  // a row whose `when` went unanswered would show, so a partial answer keeps the
  // previous one.
  function finishGuards(exitCode, exitStatus) {
    var tree = guardProc.requestTree
    var expected = guardProc.expectedGuards
    guardProc.requestTree = null
    guardProc.expectedGuards = []
    if (!tree) return
    if (tree !== source.tree) { source.refresh(); return }
    if (exitCode !== 0 || exitStatus !== 0) {
      source.message("warning", "Menu guard refresh failed; keeping previous results.", null)
      return
    }
    var received = Object.create(null)
    var lines = guardProc.collected.split("\n")
    for (var i = 0; i < lines.length; i++) {
      // Guard rows look like system.lock:w:1, with one row per requested condition.
      var match = /^([A-Za-z0-9._-]+:[wcd]):[01]$/.exec(lines[i].trim())
      if (match) received[match[1]] = true
    }
    for (var j = 0; j < expected.length; j++) {
      if (!received[expected[j]]) {
        source.message("warning", "Menu guard refresh was incomplete; keeping previous results.", null)
        return
      }
    }
    source.guards = KaizianMenu.parseGuardOutput(guardProc.collected)
    source.revision++
  }

  function rebuild() {
    var translated = MenuModel.applyTranslations(source.defaultItems, source.catalog)
    source.tree = KaizianMenu.buildTree(MenuModel, translated, source.userItems)
    source.revision++
    source.refresh()
  }

  function refresh() {
    if (!guardProc.running) {
      var items = source.guardItems(source.tree)
      var script = MenuModel.guardScript(items)
      if (script) {
        guardProc.collected = ""
        guardProc.requestTree = source.tree
        guardProc.expectedGuards = source.guardKeys(items)
        guardProc.command = ["bash", "-lc", script]
        guardProc.running = true
      }
    }
    if (!providerProc.running) {
      source.providerQueue = source.providerMenus()
      source.startNextProvider()
    }
  }

  function providerMenus() {
    var out = []
    for (var i = 0; i < source.tree.order.length; i++) {
      var item = source.tree.items[source.tree.order[i]]
      if (item.provider && KaizianMenu.PROVIDERS[item.provider]) out.push(item.id)
    }
    return out
  }

  property var providerQueue: []
  property var pendingProviderItems: ({})

  function startNextProvider() {
    if (source.providerQueue.length === 0) {
      source.providerItems = source.pendingProviderItems
      source.pendingProviderItems = ({})
      source.revision++
      return
    }
    var menuId = source.providerQueue[0]
    source.providerQueue = source.providerQueue.slice(1)
    var spec = KaizianMenu.PROVIDERS[source.tree.items[menuId].provider]
    providerProc.menuId = menuId
    providerProc.collected = ""
    providerProc.command = ["bash", "-lc", spec.script]
    providerProc.running = true
  }

  // A file read mid-write (an update, an editor's save) keeps the rows it had;
  // the shipped menu is never empty, so an empty read of it is one too.
  function load(which, text) {
    if (which === "user") source.userItems = MenuModel.keepMenuRows(source.userItems, text, false)
    else source.defaultItems = MenuModel.keepMenuRows(source.defaultItems, text, true)
    source.rebuild()
  }

  function setLanguage(raw) {
    var code = String(raw || "").trim()
    if (!/^[a-z]{2,3}(-[A-Za-z]{2})?$/.test(code)) code = "en"
    if (source.language !== code) source.language = code
  }

  function setCatalog(raw) {
    var parsed = null
    try { parsed = JSON.parse(raw || "{}") } catch (e) {}
    source.catalog = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({})
    source.rebuild()
  }

  Process {
    id: guardProc
    property string collected: ""
    property var requestTree: null
    property var expectedGuards: []
    stdout: SplitParser { onRead: function(line) { guardProc.collected += line + "\n" } }
    onExited: function(exitCode, exitStatus) {
      source.finishGuards(exitCode, exitStatus)
    }
  }

  Process {
    id: providerProc
    property string menuId: ""
    property string collected: ""
    stdout: SplitParser { onRead: function(line) { providerProc.collected += line + "\n" } }
    onExited: {
      var item = source.tree.items[providerProc.menuId]
      if (item) {
        var next = ({})
        for (var k in source.pendingProviderItems) next[k] = source.pendingProviderItems[k]
        next[providerProc.menuId] = KaizianMenu.providerItems(MenuModel, providerProc.menuId, item.provider, providerProc.collected)
        source.pendingProviderItems = next
      }
      source.startNextProvider()
    }
  }

  FileView {
    path: source.defaultPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.load("default", text())
    onLoadFailed: source.message("error", "Kaizian menu not found at " + source.defaultPath, null)
  }

  FileView {
    path: source.userPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.load("user", text())
    onLoadFailed: { source.userItems = []; source.rebuild() }
  }

  FileView {
    path: source.languagePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.setLanguage(text())
    onLoadFailed: source.setLanguage("")
  }

  FileView {
    path: source.kaizianPath + "/default/i18n/" + source.language + "/menu.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.setCatalog(text())
    onLoadFailed: source.setCatalog("")
  }
}
