pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "ui" as Ui

// Kaizian Settings — one window for the settings that otherwise live scattered
// across ~/.config/kaizian/shell.json, the Hyprland config in ~/.config/hypr,
// and ~/.XCompose.
//
// The window never parses or rewrites those files itself. It reads one JSON
// document from bin/settings-helper and sends every change back as a `set` call;
// that script owns hyprctl, the kaizian commands, the generated Lua, and the
// one-time backup taken before any hand-written file is touched.
SettingsBackend {
  id: root

  // ---------------- window lifecycle ---------------------------------------
  shown: window.visible

  // While the search box is being typed into it owns the keyboard, the same
  // way an open dropdown or a field being edited does.
  readonly property bool searchFocused: searchInput ? searchInput.activeFocus : false
  readonly property TextField searchInput: searchField.item as TextField

  function show() {
    leaving = false
    window.visible = true
    refresh()
    if (String(pageId).indexOf("lockscreen") === 0 && !lockscreenLoaded)
      reloadLockscreen()
  }
  function hide() {
    leaving = true
    window.visible = false
    Qt.callLater(quitWhenIdle)
  }
  function close() { hide() }
  onConfirmAsked: function(message, confirmText, cancelText, destructive, selected) {
    askDialog.message = message
    askDialog.confirmText = confirmText
    askDialog.cancelText = cancelText
    askDialog.confirmDestructive = destructive
    askDialog.selectedIndex = selected
    askDialog.opened = true
  }

  // ---------------- search --------------------------------------------------
  //
  // Only the open page exists, so what the other pages hold cannot be asked of
  // them. The index arrives with the state instead: what each page declares,
  // read from its source, plus the things a page is a list of — this keyboard,
  // that network, your bindings — which no source can know and only the
  // running system can say.
  property string searchQuery: ""
  readonly property var searchIndex: stateDoc.searchIndex !== undefined ? stateDoc.searchIndex : ({})
  readonly property string searchTerm: searchQuery.trim().toLowerCase()
  readonly property bool searching: searchTerm !== ""

  // Everything that names a setting counts, not just the setting: the heading
  // above it, the page it is on, and the heading that page sits under. So
  // "bluetooth" finds every setting on the Bluetooth page, none of which has
  // the word in its own name, and "blur" finds the eleven under Blur.
  function matchesTerm(label, description, group) {
    if (!searching) return true
    var hay = (String(label || "") + " " + String(description || "") + " " + String(group || "")).toLowerCase()
    return hay.indexOf(searchTerm) !== -1
  }

  // The menu names for a page: its own, the cluster it is drawn under, and
  // what it sits under in the header. All three are names a reader could
  // plausibly type — "configs" should find Tmux — and none of them is written
  // anywhere on the page itself.
  function pageNames(pageId) {
    var page = pageFor(pageId)
    // The rail's label counts as a name for every page under it: "system"
    // should find Disk, and "apps" should find Tmux, neither of which says so
    // anywhere on the page.
    return String(page.title || "") + " " + String(page.cluster || "")
  }

  function matchesOnPage(pageId, label, description, group) {
    return matchesTerm(label, description, String(group || "") + " " + pageNames(pageId))
  }

  // Rows ask about themselves, and are always on the open page.
  function rowMatches(label, description, group) {
    return matchesOnPage(pageId, label, description, group)
  }

  // A page whose own name matches is a match, whatever its settings are
  // called — and some pages, the device lists especially, have no names in
  // their source to match at all.
  function pageTitleMatches(pageId) {
    if (!searching) return false
    return matchesTerm("", "", pageNames(pageId))
  }

  // A page for an application you do not have is a page of settings with
  // nowhere to go. The binary is the test, not its config file: an application
  // can be installed and never yet configured, and a config can outlive the
  // thing it configured.
  function pageAvailable(id) {
    switch (id) {
    case "apps.tmux": return stateDoc.tmux === undefined || stateDoc.tmux.installed !== false
    case "apps.nvim": return stateDoc.nvim === undefined
      || (stateDoc.nvim.installed !== false && stateDoc.nvim.editable !== false)
    case "apps.herdr": return stateDoc.herdr === undefined || stateDoc.herdr.installed !== false
    // A name that is no page (a typo, a page that was renamed) opens nothing: the window stays
    // where it is, or on the Overview when it starts.
    default: return pageTitles[id] !== undefined
    }
  }

  function pageMatchCount(pageId) {
    if (!pageAvailable(pageId)) return 0
    if (!searching) return 0
    var entries = searchIndex[pageId]
    if (!entries) return 0
    var n = 0
    for (var i = 0; i < entries.length; i++)
      if (matchesOnPage(pageId, entries[i].label, entries[i].description, entries[i].group)) n++
    return n
  }

  // Everything that has to happen when a fresh state lands. One handler,
  // because a second `onStateDocChanged` on the same object is not a second
  // handler — it is "Property value set multiple times", and the whole file
  // fails to load.
  onStateDocChanged: {
    // An application removed while its page is open leaves the window on a
    // page that is no longer there; step off it.
    if (!pageAvailable(pageId)) pageId = "overview"
    // The claimed font, released once the state agrees it is in force.
    if (fontPending !== "" && String(stateDoc.font) === fontPending) fontPending = ""
  }

  function pageShows(pageId) {
    if (!pageAvailable(pageId)) return false
    return !searching || pageMatchCount(pageId) > 0 || pageTitleMatches(pageId)
  }

  // Searching onto a page with nothing on it would show an empty page; move to
  // the first page that has something instead.
  onSearchTermChanged: {
    if (!searching) return
    if (pageShows(pageId)) return
    // Walked from the nav model rather than from orderedPages: that list is a
    // binding on this very term, and read from inside the change it is still
    // the list for the term before, which lands you on a page that no longer
    // matches.
    for (var i = 0; i < navItems.length; i++) {
      var pages = navItems[i].pages
      for (var p = 0; p < pages.length; p++)
        if (pageShows(pages[p])) { pageId = pages[p]; return }
    }
  }

  // ---------------- keyboard navigation ------------------------------------
  //
  // One cursor runs down the settings of the open page, and a second one — the
  // sidebar — is reached with Alt. The vocabulary is the shell's own, the one
  // PanelKeyCatcher defines for every Kaizian panel: Up/Down or j/k to move,
  // Left/Right or h/l to change a value, Enter or Space to act, Tab to change
  // section, Escape to close.
  property var navRows: []
  property int navIndex: -1
  // Alt puts the cursor on the sidebar; moving in the page takes it back, so
  // Enter always acts on whichever list was last moved.
  property bool navInSidebar: false
  property int sidebarIndex: 0

  function registerNavRow(row) {
    var rows = navRows.slice()
    rows.push(row)
    navRows = rows
  }

  function unregisterNavRow(row) {
    var rows = []
    for (var i = 0; i < navRows.length; i++)
      if (navRows[i] !== row && navRows[i] !== null) rows.push(navRows[i])
    navRows = rows
    if (navIndex >= rows.length) navIndex = rows.length - 1
  }

  // Registration order follows construction, which is not reading order once a
  // page has groups that come and go. Sorting by where a row actually sits
  // keeps the cursor moving the way the page looks.
  function navOrdered() {
    var out = []
    for (var i = 0; i < navRows.length; i++) {
      var row = navRows[i]
      if (!row || !row.visible || !row.enabled) continue
      var point = row.mapToItem(bodyLoader, 0, 0)
      if (!point) continue
      out.push({ row: row, y: point.y })
    }
    out.sort(function(a, b) { return a.y - b.y })
    return out
  }

  // ---------------- for the Settings walk (tests/walk/settings-walk.py) ----
  //
  // Read-only, apart from moving the keyboard cursor the way arrow keys do.
  // The walk drives the rows with a real pointer and keyboard; this tells it
  // where they are and what they show, and how many writes are waiting.
  function testRect(item) {
    if (!item) return null
    var p = item.mapToItem(null, 0, 0)
    return { x: p.x, y: p.y, width: item.width, height: item.height }
  }

  function testRows() {
    var ordered = navOrdered()
    var out = []
    for (var i = 0; i < ordered.length; i++) {
      var row = ordered[i].row
      var entry = { index: i, kind: row.controlKind || "", label: String(row.label || ""),
                    enabled: row.enabled, row: testRect(row) }
      if (typeof row.testValue === "function") entry.value = row.testValue()
      if (typeof row.testShown === "function") entry.shown = row.testShown()
      if (typeof row.testOptions === "function") entry.options = row.testOptions()
      if (typeof row.testRange === "function") entry.range = row.testRange()
      if (typeof row.testState === "function") entry.state = row.testState()
      var target = typeof row.testTarget === "function" ? row.testTarget() : null
      if (target) {
        entry.target = testRect(target)
        if (typeof target.trackGeometry === "function") entry.track = target.trackGeometry()
        if (typeof target.optionGeometry === "function") entry.chips = target.optionGeometry()
      }
      out.push(entry)
    }
    var lock = root.lockscreenCallsPending()
    return JSON.stringify({ page: root.pageId, pageReady: bodyLoader.status === Loader.Ready, loaded: root.loaded, scroll: bodyScroll.contentY, busy: root.busy || lock.running,
                            queued: root.applyQueue.length + lock.queued, rows: out })
  }

  function testFocusRow(index) {
    var ordered = navOrdered()
    if (index < 0 || index >= ordered.length) return false
    navInSidebar = false
    navIndex = index
    navSync()
    navReveal(ordered[index])
    navTakeFocus()
    return true
  }

  function navCurrent() {
    var ordered = navOrdered()
    if (navIndex < 0 || navIndex >= ordered.length) return null
    return ordered[navIndex].row
  }

  function navSync() {
    var ordered = navOrdered()
    for (var i = 0; i < ordered.length; i++)
      ordered[i].row.current = (!navInSidebar && i === navIndex)
  }

  function navMove(delta) {
    var ordered = navOrdered()
    if (ordered.length === 0) return
    navInSidebar = false
    navIndex = navIndex < 0
      ? (delta > 0 ? 0 : ordered.length - 1)
      : Math.max(0, Math.min(ordered.length - 1, navIndex + delta))
    navSync()
    navReveal(ordered[navIndex])
  }

  function navJump(where) {
    var ordered = navOrdered()
    if (ordered.length === 0) return
    navInSidebar = false
    navIndex = where < 0 ? 0 : ordered.length - 1
    navSync()
    navReveal(ordered[navIndex])
  }

  // Keep the cursor on screen, with a margin so it never sits flush against
  // the edge it just arrived from.
  function navReveal(entry) {
    if (!entry) return
    var margin = Style.space(24)
    var top = entry.y - margin
    var bottom = entry.y + entry.row.height + margin
    if (top < bodyScroll.contentY) bodyScroll.contentY = Math.round(Math.max(0, top))
    else if (bottom > bodyScroll.contentY + bodyScroll.height)
      bodyScroll.contentY = Math.round(Math.min(Math.max(0, bodyScroll.contentHeight - bodyScroll.height),
                                                bottom - bodyScroll.height))
  }

  function navActivate() {
    if (navInSidebar) {
      var entry = listPages()[sidebarIndex]
      if (entry) pageId = entry
      // Enter on the sidebar takes the keyboard into the page it just opened,
      // which is the only thing left for it to mean once walking already
      // opened the page.
      navInSidebar = false
      navSync()
      return
    }
    var row = navCurrent()
    if (row) row.navActivate()
  }

  // Backspace on a changed setting is the (reset) beside its name. A setting
  // this window has not written has nothing to hand back, so the key does
  // nothing rather than something surprising.
  function navReset() {
    if (navInSidebar) return
    var row = navCurrent()
    if (row && row.changed) row.resetRequested()
  }

  // A field that has finished editing hands the keyboard back here; clearing
  // the field's own focus is not enough, since the focus has to land
  // somewhere and this is where the navigation keys live.
  function navTakeFocus() { keySink.forceActiveFocus() }

  // The legend at the foot of the window. Everything the keyboard can do here
  // would be fourteen keys and unreadable, so it says what the keys do *here*:
  // the ones that always apply, plus whatever the cursor is resting on.
  // Rows name their keys the way they read them — "\u2190\u2192" for the pair of
  // arrows — and the foot of the window draws one cap per key. A pair of
  // arrows in a single cap is a cap with two keys printed on it, so a string
  // of nothing but arrows is taken apart into the keys it names. Anything
  // with a name of its own ("Space") is one key however long it is.
  function navCaps(entry) {
    if (entry.keys !== undefined) return entry
    var key = String(entry.key || "")
    if (!/^[\u2190-\u2193]+$/.test(key) || key.length < 2)
      return { keys: [key], label: entry.label }
    return { keys: key.split(""), label: entry.label }
  }

  readonly property var navLegend: {
    var keys = []

    if (searchFocused) {
      keys.push({ keys: ["\u21b5"], label: "To settings" })
      keys.push({ keys: ["esc"], label: "Clear" })
      return keys
    }

    var row = navBlocker !== null ? navBlocker : navCurrent()
    var own = row && row.navKeys ? row.navKeys : []
    for (var i = 0; i < own.length; i++) keys.push(navCaps(own[i]))

    // Only offered when there is something to hand back.
    // A list row's ⌫ is not always a reset — a saved network's is Forget — so
    // the row names it, and "Reset" is only the default.
    if (row && row.changed === true)
      keys.push({ keys: ["\u232b"],
                  label: row.navResetLabel !== undefined && String(row.navResetLabel) !== ""
                    ? String(row.navResetLabel) : "Reset" })

    if (navBlocked) return keys

    keys.push({ keys: ["\u2191", "\u2193"], label: "Move" })
    if (orderedPages.length > 1) keys.push({ keys: ["alt", "\u2191", "\u2193"], label: "Change page" })
    keys.push({ keys: ["/"], label: "Search" })
    keys.push({ keys: ["esc"], label: "Close" })
    return keys
  }

  function navStep(delta) {
    if (navInSidebar) return
    var row = navCurrent()
    if (row) row.navStep(delta)
  }

  // What Alt walks: every page in sidebar order, an item's own pages included
  // on the way through. The number keys reach only the first ten items, and
  // walking just the open item's pages left everything from Power down —
  // twelve pages — unreachable from the keyboard except by searching for it.
  function listPages() { return orderedPages }

  function navSidebar(delta) {
    var pages = listPages()
    if (pages.length === 0) return
    // From the page on screen, every time, and not from where the last walk
    // ended: a click, a number key or the IPC can change the page in between,
    // and the walk then jumped from wherever it had stopped before.
    navInSidebar = true
    for (var i = 0; i < pages.length; i++)
      if (pages[i] === pageId) { sidebarIndex = i; break }
    sidebarIndex = Math.max(0, Math.min(pages.length - 1, sidebarIndex + delta))
    navSync()
    pageId = pages[sidebarIndex]
  }

  // A row that has taken the keyboard — an open dropdown, a field being typed
  // into — keeps it until it says otherwise. The row reports it rather than
  // the window deducing it, so a list rebuilt mid-edit cannot lose track of
  // who is holding the keys.
  property var navBlocker: null
  readonly property bool navBlocked: navBlocker !== null

  function setNavBlocked(row, blocking) {
    if (blocking) navBlocker = row
    else if (navBlocker === row) navBlocker = null
  }

  // ---------------- sections ----------------------------------------------
  // A section is either a page of its own or a parent holding pages; the
  // sidebar renders parents as headings and only pages are selectable.
  // A new page brings new rows, so the cursor starts at its top rather than
  // wherever it happened to be on the page before.
  onPageIdChanged: {
    navIndex = -1
    navRows = []
    if (String(pageId).indexOf("lockscreen") === 0) reloadLockscreen()
    bodyLoader.setSource(sectionSource(pageId), { app: root })
  }

  // A page may say something truer about itself than its file path — what the
  // adapter is connected to, say. When it does, that is what the header shows.
  // A page that is a list of things can be open on one of them, and then the
  // page's own name is no longer where the reader is. The title is the page's
  // to override for exactly that case, with the way back beside it: back
  // belongs next to the name of the thing you are backing out of, not at the
  // top of the body under it.
  readonly property string pageHeaderTitle: bodyLoader.item
    && bodyLoader.item.headerTitle !== undefined
    && String(bodyLoader.item.headerTitle) !== ""
    ? String(bodyLoader.item.headerTitle) : pageFor(pageId).title
  readonly property bool pageHeaderBack: bodyLoader.item
    && bodyLoader.item.headerBack !== undefined && bodyLoader.item.headerBack === true
  function pageHeaderBackTriggered() {
    if (bodyLoader.item && bodyLoader.item.headerBackTriggered !== undefined)
      bodyLoader.item.headerBackTriggered()
  }

  readonly property string pageHeaderNote: bodyLoader.item && bodyLoader.item.headerNote !== undefined
    ? String(bodyLoader.item.headerNote) : ""

  // Two levels, and the second one only when it has something to say.
  //
  // The rail is ten destinations, always on screen, each on a number key. Five
  // of them *are* a page — Overview, Network, Bluetooth, Sound, Displays — and
  // for those the list beside the rail is not there at all: a column holding
  // one row is a column asking to be clicked through for nothing. The other
  // five open a list of pages, and Apps splits its list under two headings.
  //
  // This replaced a single flat rail of twenty-six rows. Flat put every page
  // one click away and made none of them findable: the eye has no landmarks in
  // a list that long, so it read top-to-bottom every time. Ten icons are
  // *remembered* — the shape of the grid becomes the map — and the pages under
  // them are a short list you scan rather than a long one you search.
  // One sidebar, grouped under quiet headers, rather than a rail of ten icons
  // beside a list of that rail's pages.
  //
  // The rail made every page two keystrokes away and made none of them
  // visible: you had to know which of ten icons held Neovim before you could
  // see that it existed. Here every destination is on screen at once, in
  // clusters, and an item holding more than one page reveals them indented
  // beneath it while it is open — so the second column exists only where there
  // is something to put in it, and only for as long as you are there.
  //
  // Connectivity leads, because that is what people open this window for
  // mid-task; then the desktop they look at, the machine underneath, and the
  // software on top.
  readonly property var navBlocks: [
    { title: "", items: [
      { id: "overview", label: "Overview", icon: "\uf0e4", pages: ["overview"] },
      { id: "net", label: "Network", icon: "\uf1eb", pages: ["network"] },
      { id: "bt", label: "Bluetooth", icon: "\uf293", pages: ["bluetooth"] }
    ] },
    { title: "Experience", items: [
      { id: "syslayout", label: "System Layout", icon: "\uf2d2", pages: ["system-layout"] },
      { id: "look", label: "Appearance", icon: "\uf1fc", pages: ["theme", "icons", "themesync", "font", "wallpaper", "branding"] },
      { id: "lockscreen", label: "Lockscreen", icon: "\uf023",
        pages: ["lockscreen", "lockscreen.look", "lockscreen.security", "lockscreen.boot"] },
      { id: "fx", label: "Effects", icon: "\uf0d0", pages: ["effects"] },
      { id: "bar", label: "Bar", icon: "\uf0c9", pages: ["bar", "pocket"] },
      { id: "wm", label: "Windows", icon: "\uf2d0", pages: ["windows", "layout", "groups"] },
      { id: "ws", label: "Workspaces", icon: "\uf00a", pages: ["workspaces"] },
      { id: "kb", label: "Keyboard", icon: "\uf11c", pages: ["keyboard", "bindings", "compose"] },
      { id: "ptr", label: "Mouse & touchpad", icon: "\uf245", pages: ["pointer"] },
      { id: "sound", label: "Sound", icon: "\uf028", pages: ["audio"] },
      { id: "displays", label: "Displays", icon: "\uf108", pages: ["displays"] }
    ] },
    { title: "System", items: [
      // A bolt: the page is the battery and the profile the machine runs at,
      // which a desktop has too. A power symbol read as shutting the machine
      // down, and a battery promised a page a desktop does not get.
      { id: "pwr", label: "Power", icon: "\uf0e7", pages: ["power"] },
      { id: "idle", label: "Idle", icon: "\uf186", pages: ["idle"] },
      { id: "security", label: "Security", icon: "\uf132", pages: ["security"] },
      { id: "disk", label: "Storage", icon: "\uf0a0", pages: ["disk"] },
      { id: "proc", label: "Processes", icon: "\uf080", pages: ["processes"] },
      { id: "time", label: "Date & Time", icon: "\uf017", pages: ["datetime"] },
      { id: "about", label: "About", icon: "\uf05a", pages: ["about"] }
    ] },
    { title: "Apps & Packages", items: [
      { id: "defaults", label: "Default Apps", icon: "\uf008", pages: ["apps.defaults"] },
      { id: "apps", label: "Apps", icon: "\uf009", pages: ["apps.list"] },
      { id: "pkg", label: "Packages", icon: "\uf187", pages: ["packages"] },
      { id: "plugins", label: "Plugins", icon: "\uf1e6", pages: ["plugins"] },
      { id: "usage", label: "Usage", icon: "\uf201", pages: ["usage"] },
      { id: "cfg", label: "Configs", icon: "\uf121", pages: ["apps.herdr", "apps.tmux", "apps.nvim"] }
    ] },
  ]

  // Flat, for everything that walks items rather than blocks: the number keys,
  // and finding which item holds the open page.
  readonly property var navItems: {
    var out = []
    for (var b = 0; b < navBlocks.length; b++)
      for (var i = 0; i < navBlocks[b].items.length; i++) out.push(navBlocks[b].items[i])
    return out
  }

  function itemPages(item) {
    var out = []
    for (var i = 0; i < item.pages.length; i++)
      if (pageShows(item.pages[i])) out.push(item.pages[i])
    return out
  }

  function itemOf(id) {
    for (var i = 0; i < navItems.length; i++)
      if (navItems[i].pages.indexOf(id) !== -1) return navItems[i]
    return navItems[0]
  }


  // Every page's title, in the order the rail walks them. Most of the window
  // wants the pages and not the nesting, and walking two levels everywhere it
  // asked is how the tree version grew its bugs.
  readonly property var pageTitles: ({
    "overview": "Overview",
    "system-layout": "System Layout",
    "network": "Network",
    "bluetooth": "Bluetooth",
    "audio": "Audio",
    "displays": "Displays",
    "bar": "Bar",
    "pocket": "Pocket",
    "effects": "Effects",
    // "General", not "Windows": the rail is already called Windows, and a page
    // that repeats its rail's name tells the reader nothing — the crumb read
    // "WINDOWS / Windows". General is what it is: the settings that are about
    // windows in general rather than about the layout, the workspaces or the
    // groups beside it.
    "windows": "General",
    "layout": "Layout",
    "workspaces": "Workspaces",
    "groups": "Groups",
    "keyboard": "Keyboard",
    "bindings": "Keybindings",
    "compose": "Compose Keys",
    "pointer": "Mouse & Touchpad",
    "power": "Power",
    "idle": "Idle",
    "security": "Security",
    "disk": "Disk",
    "processes": "Processes",
    "datetime": "Date & Time",
    "about": "About",
    "apps.list": "Apps",
    "apps.defaults": "Defaults",
    "packages": "Packages",
    "plugins": "Plugins",
    "usage": "Agent usage",
    "apps.herdr": "Herdr",
    "apps.tmux": "Tmux",
    "apps.nvim": "Neovim",
    "theme": "Theme",
    "themesync": "Theme Sync",
    "icons": "Icons",
    "font": "Font",
    "wallpaper": "Wallpaper",
    "branding": "Branding",
    "lockscreen": "Design",
    "lockscreen.look": "Look & Unlock",
    "lockscreen.security": "Screen & Security",
    "lockscreen.boot": "Boot & More"
  })

  // Which item is open. Driven by the page rather than held on its own: an
  // item that could disagree with the page on screen is one that will.
  readonly property var openItem: itemOf(pageId)

  // Every page in sidebar order, which is what the arrows walk.
  readonly property var orderedPages: {
    var out = []
    for (var i = 0; i < navItems.length; i++) {
      var pages = itemPages(navItems[i])
      for (var p = 0; p < pages.length; p++) out.push(pages[p])
    }
    return out
  }

  // What the sidebar draws: the blocks, emptied of items whose pages the
  // search or a missing application has taken away, and blocks emptied of the
  // items that went with them.
  readonly property var sidebarBlocks: {
    var out = []
    for (var b = 0; b < navBlocks.length; b++) {
      var items = []
      for (var i = 0; i < navBlocks[b].items.length; i++) {
        var item = navBlocks[b].items[i]
        var pages = itemPages(item)
        if (pages.length === 0) continue
        var hits = 0
        for (var p = 0; p < pages.length; p++) hits += pageMatchCount(pages[p])
        items.push({ id: item.id, label: item.label, icon: item.icon,
                     pages: pages, matches: hits })
      }
      if (items.length > 0) out.push({ title: navBlocks[b].title, items: items })
    }
    return out
  }

  // Picking an item opens its first page that has anything to show, so a
  // search narrowing an item to one page still lands on that page.
  function pickItem(id) {
    for (var i = 0; i < navItems.length; i++) {
      if (navItems[i].id !== id) continue
      var pages = itemPages(navItems[i])
      if (pages.length > 0) { pageId = pages[0]; return }
      // Nothing in it matches the search; open it anyway rather than
      // swallowing the keypress.
      if (navItems[i].pages.length > 0) pageId = navItems[i].pages[0]
      return
    }
  }

  function pageFor(id) {
    // The crumb is the item's label, and only where the item is a grouping
    // rather than a page: "Overview / Overview" says nothing twice.
    var item = itemOf(id)
    return {
      title: pageTitles[id] !== undefined ? pageTitles[id] : "",
      crumb: item.pages.length > 1 ? item.label : "",
      cluster: item.label
    }
  }

  // Pages live one to a file under sections/; the window only has to know
  // which file answers to which id.
  function sectionSource(id) {
    switch (id) {
    case "overview": return "sections/OverviewSection.qml"
    case "system-layout": return "sections/SystemLayoutSection.qml"
    case "theme": return "sections/ThemeSection.qml"
    case "themesync": return "sections/ThemeSyncSection.qml"
    case "icons": return "sections/IconsSection.qml"
    case "font": return "sections/FontSection.qml"
    case "wallpaper": return "sections/WallpaperSection.qml"
    case "branding": return "sections/BrandingSection.qml"
    case "packages": return "sections/PackagesSection.qml"
    case "usage": return "sections/UsageSection.qml"
    case "about": return "sections/AboutSection.qml"
    case "disk": return "sections/DiskSection.qml"
    case "processes": return "sections/ProcessesSection.qml"
    case "security": return "sections/SecuritySection.qml"
    case "bar": return "sections/BarSection.qml"
    case "pocket": return "sections/PocketSection.qml"
    case "workspaces": return "sections/WorkspacesSection.qml"
    case "windows": return "sections/WindowsSection.qml"
    case "keyboard": return "sections/KeyboardSection.qml"
    case "bindings": return "sections/BindingsSection.qml"
    case "pointer": return "sections/PointerSection.qml"
    case "displays": return "sections/DisplaysSection.qml"
    case "idle": return "sections/IdleSection.qml"
    case "lockscreen": return "sections/LockscreenSection.qml"
    case "lockscreen.look": return "sections/LockscreenLookSection.qml"
    case "lockscreen.security": return "sections/LockscreenSecuritySection.qml"
    case "lockscreen.boot": return "sections/LockscreenBootSection.qml"
    case "plugins": return "sections/PluginsSection.qml"
    case "compose": return "sections/ComposeSection.qml"
    case "datetime": return "sections/DateTimeSection.qml"
    case "network": return "sections/NetworkSection.qml"
    case "bluetooth": return "sections/BluetoothSection.qml"
    case "layout": return "sections/LayoutSection.qml"
    case "effects": return "sections/EffectsSection.qml"
    case "groups": return "sections/GroupsSection.qml"
    case "power": return "sections/PowerSection.qml"
    case "audio": return "sections/AudioSection.qml"
    case "apps.list": return "sections/AppsSection.qml"
    case "apps.defaults": return "sections/DefaultsSection.qml"
    case "apps.tmux": return "sections/TmuxSection.qml"
    case "apps.nvim": return "sections/NvimSection.qml"
    // Named rather than left to the default: the search index reads these
    // cases to learn which file holds which page, and a page reachable only
    // through the default is a page it cannot see.
    case "apps.herdr": return "sections/HerdrSection.qml"
    default: return "sections/OverviewSection.qml"
    }
  }

  // An ordinary application window. Hyprland places, sizes, borders, rounds,
  // blurs and animates it like any other app, so Settings looks the way the
  // desktop is set up rather than imitating it (Kaizian floats and centers it:
  // a window rule in hypr/kaizian-look.lua).
  FloatingWindow {
    id: window
    visible: false
    title: "Settings"
    color: root.background
    implicitWidth: Style.space(1200)
    implicitHeight: Style.space(820)
    // Closed by Hyprland (killactive, the window's close) is quit as well.
    onVisibleChanged: if (!visible && !root.leaving) root.hide()

    Rectangle {
      id: card
      anchors.fill: parent
      color: root.background

    // Asked, because this is the one thing here that cannot be undone by
    // clicking again.
    ConfirmDialog {
      id: resetAllDialog
      anchors.fill: parent
      z: 100
      message: root.changedSettings.length === 1
        ? "Reset the one setting changed from this window?"
        : "Reset all " + root.changedSettings.length + " settings changed from this window?"
      confirmText: "Reset all"
      cancelText: "Cancel"
      background: root.background
      foreground: root.foreground
      fontFamily: root.fontFamily
      onConfirmed: {
        opened = false
        root.run(["reset", "--all"])
      }
      onCanceled: opened = false
    }

    ConfirmDialog {
      id: askDialog
      anchors.fill: parent
      z: 100
      cancelText: "Cancel"
      background: root.background
      foreground: root.foreground
      fontFamily: root.fontFamily
      onConfirmed: {
        opened = false
        var action = root.pendingConfirm
        root.pendingConfirm = null
        root.pendingOther = null
        if (action) action()
      }
      onCanceled: {
        opened = false
        var other = root.pendingOther
        root.pendingConfirm = null
        root.pendingOther = null
        if (other) other()
      }
    }

    FocusScope {
      id: keyScope
      anchors.fill: parent
      focus: true

      // Focus given back to the scope itself lands on whichever child held it
      // last — the very field being left — so it is given to a sink that
      // wants nothing, and the navigation keys are handled above it.
      Item { id: keySink; focus: true }

      // The vocabulary every Kaizian panel uses, plus Alt for the sidebar and
      // Home/End for the ends of a long page. Keys.BeforeItem is what lets
      // Up/Down drive the cursor rather than being eaten by the Flickable —
      // except when a row has taken the keyboard for itself.
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        var alt = (event.modifiers & Qt.AltModifier) !== 0
        var ctrl = (event.modifiers & Qt.ControlModifier) !== 0

        // A row holding the keyboard gets every key, Escape included: closing
        // an open dropdown is what Escape means while one is open.
        // The dialog has no keys of its own, so it borrows the window's while
        // it is up, and nothing else gets a look in.
        if (askDialog.opened) {
          if (event.key === Qt.Key_Escape) { askDialog.canceled(); event.accepted = true }
          else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right
                   || event.text === "h" || event.text === "l"
                   || event.key === Qt.Key_Tab) {
            askDialog.selectedIndex = askDialog.selectedIndex === 1 ? 0 : 1
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                     || event.key === Qt.Key_Space) {
            if (askDialog.selectedIndex === 1) askDialog.confirmed()
            else askDialog.canceled()
            event.accepted = true
          }
          return
        }

        if (resetAllDialog.opened) {
          if (event.key === Qt.Key_Escape) { resetAllDialog.opened = false; event.accepted = true }
          else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right
                   || event.text === "h" || event.text === "l"
                   || event.key === Qt.Key_Tab) {
            resetAllDialog.selectedIndex = resetAllDialog.selectedIndex === 1 ? 0 : 1
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                     || event.key === Qt.Key_Space) {
            if (resetAllDialog.selectedIndex === 1) resetAllDialog.confirmed()
            else resetAllDialog.opened = false
            event.accepted = true
          }
          return
        }

        if (root.navBlocked || root.searchFocused) return

        // Undoing everything is a big enough thing to want a key of its own,
        // and a modifier keeps it clear of the Backspace that resets one.
        if (event.key === Qt.Key_Backspace && ctrl) {
          if (root.changedSettings.length > 0) resetAllDialog.opened = true
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Escape) { root.close(); event.accepted = true; return }


        // The two things every search box answers to.
        if (event.text === "/" || (ctrl && event.key === Qt.Key_F)) {
          if (root.searchInput) {
            root.searchInput.forceActiveFocus()
            root.searchInput.selectAll()
          }
          event.accepted = true
          return
        }

        if (event.key === Qt.Key_Down || event.text === "j") {
          alt ? root.navSidebar(1) : root.navMove(1)
          event.accepted = true; return
        }
        if (event.key === Qt.Key_Up || event.text === "k") {
          alt ? root.navSidebar(-1) : root.navMove(-1)
          event.accepted = true; return
        }
        if (event.key === Qt.Key_Right || event.text === "l") {
          root.navStep(1); event.accepted = true; return
        }
        if (event.key === Qt.Key_Left || event.text === "h") {
          root.navStep(-1); event.accepted = true; return
        }
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.navActivate(); event.accepted = true; return
        }
        if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
          root.navReset(); event.accepted = true; return
        }
        if (event.key === Qt.Key_Home) { root.navJump(-1); event.accepted = true; return }
        if (event.key === Qt.Key_End) { root.navJump(1); event.accepted = true; return }
        // Tab moves between the two lists rather than through every control,
        // which is what the sidebar and a page of settings actually are.
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          if (root.navInSidebar) { root.navInSidebar = false; root.navSync() }
          else root.navSidebar(0)
          event.accepted = true; return
        }
      }

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

      // ---------------- window header --------------------------------------
      // Above both columns, because what it holds belongs to the window and
      // not to either of them: what this window is, what it has changed, and
      // the two keys that are true on every page. At the top of the sidebar the
      // name would read as a heading for the menu under it.
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.spacing.controlHeight + Style.space(8)
        color: root.chrome

        Row {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "Settings"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }
        }

        Row {
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          // What has changed is a fact about the window, not about the page
          // on screen — the live pages change nothing this window tracks, and
          // a count beside their name read as though it were about them. So
          // the count and what undoes it sit here, together, once.
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            visible: root.changedLabel !== ""
            text: root.changedLabel
            color: root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          Ui.Chip {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.changedSettings.length > 0
            text: "Undo all"
            onClicked: resetAllDialog.opened = true
          }

          KeyCap {
            anchors.verticalCenter: parent.verticalCenter
            key: "esc"
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.spacing.hairline
        color: root.hairline
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 0

        // ---------------- sidebar ------------------------------------------
        // One column, not two. Every destination is on screen at once, in
        // clusters under quiet headers, and the pages of the open item appear
        // indented beneath it — so a second column exists only where there is
        // something to put in it, and only while you are there.
        Rectangle {
          Layout.fillHeight: true
          Layout.preferredWidth: Style.space(262)
          color: root.surface

          ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: Style.space(12)
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            anchors.bottomMargin: Style.space(14)
            spacing: Style.space(10)

            // At the top of the column it filters. It lived in the window
            // header on the argument that a search crosses every rail — but
            // the rail is gone, and what a search now narrows is this one
            // sidebar, item by item, in front of you.
            Item {
              Layout.fillWidth: true
              Layout.preferredHeight: searchField.implicitHeight

              Text {
                id: searchGlyph
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                text: "\uf002"
                color: root.muted
                font.family: root.fontFamily
                font.pixelSize: Style.font.iconSmall
                z: 1
              }

              // Built only while the window is shown. A live text field reads
              // the clipboard whenever another application changes it, with no
              // size limit and no deadline, so a hidden window that kept one
              // would let any application stall the whole shell without a
              // paste. The query outlives the field, so reopening still shows
              // the last search.
              Loader {
                id: searchField
                anchors.fill: parent
                active: root.shown
                sourceComponent: searchFieldComponent
              }

              Component {
                id: searchFieldComponent

                TextField {
                  id: searchInput
                  Component.onCompleted: text = root.searchQuery
                  // A filled well rather than the kit's outlined form field:
                  // at rest it is a step off the sidebar's surface, and only
                  // the keyboard being in it draws an edge, in the accent.
                  background: Rectangle {
                    radius: Ui.Palette.chipRadius
                    color: Ui.Palette.field
                    border.width: searchInput.activeFocus ? Style.spacing.hairline : 0
                    border.color: root.accent
                  }
                  // The kit's own knob, not an override of the `leftPadding` it
                  // derives from it — that binding also carries the border
                  // inset, and replacing it means re-deriving something the kit
                  // already gets right.
                  horizontalPadding: Style.space(26)
                  placeholderText: "Search settings"
                  foreground: root.foreground
                  accent: root.accent
                  font.family: root.fontFamily
                  onTextChanged: root.searchQuery = text
                  // Escape gives the keyboard back to the page rather than
                  // closing the window out from under a search.
                  Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) {
                      if (text !== "") text = ""
                      root.navTakeFocus()
                      event.accepted = true
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                               || event.key === Qt.Key_Down) {
                      root.navTakeFocus()
                      root.navMove(1)
                      event.accepted = true
                    }
                  }
                }
              }
            }

            Flickable {
              Layout.fillWidth: true
              Layout.fillHeight: true
              clip: true
              contentWidth: width
              contentHeight: sidebarColumn.implicitHeight
              boundsBehavior: Flickable.StopAtBounds

              Column {
                id: sidebarColumn
                width: parent.width
                spacing: Style.space(11)

                Repeater {
                  model: root.sidebarBlocks

                  delegate: Column {
                    id: block
                    required property var modelData
                    required property int index
                    width: sidebarColumn.width
                    spacing: Style.space(2)

                    Text {
                      textFormat: Text.PlainText
                      visible: block.modelData.title !== ""
                      leftPadding: Style.space(11)
                      bottomPadding: Style.space(2)
                      text: block.modelData.title
                      color: root.muted
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                      font.capitalization: Font.AllUppercase
                      font.letterSpacing: Style.space(1)
                    }

                    Repeater {
                      model: block.modelData.items

                      delegate: Column {
                        id: entry
                        required property var modelData
                        readonly property bool current: modelData.id === root.openItem.id
                        width: parent ? parent.width : 0
                        spacing: Style.space(1)

                        Rectangle {
                          width: parent.width
                          implicitHeight: Style.spacing.controlHeight + Style.space(4)
                          radius: Style.cornerRadius
                          color: entry.current ? root.accent
                            : (itemMouse.containsMouse ? Ui.Palette.hover : "transparent")

                          MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.pickItem(entry.modelData.id)
                          }

                          // A fixed column for the glyph, with the glyph
                          // centered in it by its ink. See ui/GlyphIcon.qml:
                          // these glyphs share neither an advance nor an ink
                          // width, so a label anchored to the glyph's own
                          // right edge starts at a different x on every row.
                          Ui.GlyphIcon {
                            id: itemIcon
                            anchors.left: parent.left
                            anchors.leftMargin: Style.space(11)
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: entry.modelData.icon
                            size: Style.font.body
                            // On the accent fill the glyph is struck from
                            // textOnAccent, never from white: a light accent would
                            // swallow it.
                            color: entry.current ? Ui.Palette.textOnAccent : root.muted
                          }

                          Text {
                            textFormat: Text.PlainText
                            anchors.left: itemIcon.right
                            anchors.leftMargin: Style.space(11)
                            anchors.right: itemCount.left
                            anchors.rightMargin: Style.space(8)
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData.label
                            elide: Text.ElideRight
                            color: entry.current ? Ui.Palette.textOnAccent : root.foreground
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.subtitle
                            font.bold: true
                          }

                          // How many settings under this item the search
                          // found. Only while searching: a count beside every
                          // item at rest is a number nobody asked for.
                          Text {
                            id: itemCount
                            textFormat: Text.PlainText
                            anchors.right: parent.right
                            anchors.rightMargin: Style.space(11)
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.searching && entry.modelData.matches > 0
                            text: entry.modelData.matches
                            color: entry.current ? Ui.Palette.textOnAccent : root.accent
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.caption
                            font.bold: true
                          }
                        }

                        // The pages under the open item, and only when it
                        // holds more than one: an item that is a page needs no
                        // list of itself.
                        Repeater {
                          model: entry.current && entry.modelData.pages.length > 1
                            ? entry.modelData.pages : []

                          delegate: Rectangle {
                            id: subPage
                            required property var modelData
                            readonly property bool current: modelData === root.pageId
                            width: entry.width
                            implicitHeight: Style.spacing.controlHeight
                            radius: Style.cornerRadius
                            color: pageMouse.containsMouse ? Ui.Palette.hover : "transparent"

                            MouseArea {
                              id: pageMouse
                              anchors.fill: parent
                              hoverEnabled: true
                              cursorShape: Qt.PointingHandCursor
                              onClicked: root.pageId = subPage.modelData
                            }

                            // A tick rather than a fill: the item above is
                            // already filled, and two filled things one under
                            // the other read as two selections.
                            Rectangle {
                              anchors.left: parent.left
                              anchors.leftMargin: Style.space(18)
                              anchors.verticalCenter: parent.verticalCenter
                              width: Style.space(3)
                              height: Style.space(15)
                              radius: width
                              color: parent.current ? root.accent : "transparent"
                            }

                            Text {
                              textFormat: Text.PlainText
                              anchors.left: parent.left
                              anchors.leftMargin: Style.space(32)
                              anchors.right: parent.right
                              anchors.rightMargin: Style.space(10)
                              anchors.verticalCenter: parent.verticalCenter
                              text: root.pageTitles[subPage.modelData] !== undefined
                                ? root.pageTitles[subPage.modelData] : subPage.modelData
                              elide: Text.ElideRight
                              color: parent.current ? root.foreground : root.muted
                              font.family: root.fontFamily
                              font.pixelSize: Style.font.body
                              font.bold: parent.current
                            }
                          }
                        }
                      }
                    }

                    // Air between clusters, not a rule: the cluster's own
                    // quiet header already says where one starts, as the
                    // steps in Welcome's rail do with spacing alone. Between
                    // blocks only: space under the last one parts it from
                    // nothing.
                    Item {
                      width: parent.width
                      implicitHeight: Style.space(12)
                      visible: block.index < root.sidebarBlocks.length - 1
                    }
                  }
                }

                // Said about the search rather than about any one item: an
                // emptied sidebar is otherwise a blank column that reads as a
                // window which failed to load.
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  visible: root.searching && root.sidebarBlocks.length === 0
                  padding: Style.space(10)
                  text: "Nothing here for what you typed."
                  wrapMode: Text.WordWrap
                  color: root.muted
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

          }
        }

        // No rule down the sidebar's edge: its own surface fill is the edge,
        // as Welcome's rail has it.

        // ---------------- body ---------------------------------------------
        ColumnLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: 0

          // The page names itself once, here, under the thing it belongs to.
          // The crumb is not decoration: a flat rail of twenty-six rows tells
          // the reader where they can go and nothing about where they are, and
          // this is the line that answers it.
          Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(64)

            Column {
              anchors.left: parent.left
              anchors.leftMargin: Style.spacing.panelPadding
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width * 0.5
              spacing: Style.space(2)

              // Only where the rail is a grouping rather than a page.
              // "Overview / Overview" and "Network / Network" say nothing
              // twice, and a crumb that is always there stops being read.
              Text {
                textFormat: Text.PlainText
                visible: text !== ""
                text: root.pageFor(root.pageId).crumb || ""
                color: root.muted
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                // Small caps is what makes it read as a label rather than as
                // a first line of the page.
                font.capitalization: Font.AllUppercase
                font.letterSpacing: Style.space(1)
              }

              Row {
                spacing: Style.space(10)

                // The arrow is the title's, sized with it and on its
                // baseline: a chip here would be a control beside a heading
                // rather than the heading saying where it came from.
                Text {
                  textFormat: Text.PlainText
                  visible: root.pageHeaderBack
                  anchors.baseline: pageTitleText.baseline
                  text: "\u2039"
                  color: root.muted
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                  font.bold: true

                  MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Style.space(6)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pageHeaderBackTriggered()
                  }
                }

                Text {
                  id: pageTitleText
                  textFormat: Text.PlainText
                  text: root.pageHeaderTitle
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                  font.bold: true
                }

                // On the title's baseline rather than centered on it: two
                // sizes centered against each other read as two things, and
                // this is the page said once and then qualified.
                Text {
                  textFormat: Text.PlainText
                  anchors.baseline: pageTitleText.baseline
                  visible: root.pageHeaderNote !== ""
                  text: root.pageHeaderNote
                  color: root.muted
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }
            }

            Row {
              anchors.right: parent.right
              anchors.rightMargin: Style.spacing.panelPadding
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(9)

              // A control that governs the whole page belongs beside the page
              // name rather than repeated as the first row of the body.
              Loader {
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: bodyLoader.item && bodyLoader.item.headerControl
                  ? bodyLoader.item.headerControl : null
              }

            }
          }

          // No rule under the page name: the name's size and the air under it
          // part it from the page, as in Welcome.

          // The clip runs a gutter outside the page, and the page sits back
          // in by the same gutter, so nothing moves on screen. A row's cursor
          // band reaches into the margin to give its text room, and clipped at
          // the page edge it was cut back to flush with the words.
          Flickable {
            id: bodyScroll
            readonly property real gutter: Math.min(Style.space(10), Style.spacing.panelPadding)
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: Style.spacing.panelPadding - gutter
            clip: true
            contentWidth: width
            contentHeight: bodyLoader.implicitHeight + gutter * 2
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            // The wheel and the touchpad move the page by their own delta, clamped to its ends and
            // kept on whole pixels. Left to Flickable, each event started a small flick that
            // StopAtBounds then clamped, so at the top and bottom of a page a touchpad's stream
            // of pixel deltas shook it back and forth, and fractional positions made text shimmer
            // as it scrolled. Rows under the pointer that take the wheel
            // themselves (sliders) still get it first.
            WheelHandler {
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              onWheel: function(event) {
                var dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 120 * Style.space(60)
                var max = Math.max(0, bodyScroll.contentHeight - bodyScroll.height)
                var next = Math.round(Math.max(0, Math.min(max, bodyScroll.contentY - dy)))
                bodyScroll.cancelFlick()
                if (next !== bodyScroll.contentY) bodyScroll.contentY = next
                event.accepted = true
              }
            }

            Loader {
              id: bodyLoader
              x: bodyScroll.gutter
              y: bodyScroll.gutter
              width: bodyScroll.width - bodyScroll.gutter * 2
              // setSource passes `app` in as an initial property, so a page's
              // bindings never evaluate against a null window.
              Component.onCompleted: setSource(root.sectionSource(root.pageId), { app: root })
            }
          }

          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            Layout.margins: Style.spacing.panelPadding
            Layout.topMargin: 0
            visible: root.lastError !== ""
            text: root.lastError
            color: Ui.Palette.urgent
            wrapMode: Text.WordWrap
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.spacing.hairline
        color: root.hairline
      }

      // ---------------- keyhint bar ----------------------------------------
      // Across the foot of the window, under both columns. It follows the
      // cursor rather than listing everything: the keys that always apply,
      // and whatever the row under the cursor answers to. What is happening
      // right now — a write in flight, the first state still loading — goes
      // at the far end, where a status line goes.
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.spacing.controlHeight + Style.space(4)
        color: root.chrome

        Row {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          // Wide enough between entries that each key and what it does read as
          // one thing, rather than the whole bar reading as one long line.
          spacing: Style.space(18)

          Repeater {
            model: root.navLegend

            delegate: Row {
              id: legendKey
              required property var modelData
              spacing: Style.space(5)

              // A hint can answer to more than one key — the arrows, or Alt
              // and an arrow — and a cap per key is what says they are
              // pressed together rather than one key called "alt ↑".
              Repeater {
                model: legendKey.modelData.keys

                delegate: KeyCap {
                  required property var modelData
                  // A delegate is made before it is parented: null for a moment, and the
                  // legend rebuilt on every row change logged that moment thousands of times.
                  anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                  key: modelData
                }
              }

              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: legendKey.modelData.label
                color: root.muted
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          visible: root.statusNote !== ""
          text: root.statusNote
          color: root.muted
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }
      }
    }
    }
  }

  // ---------------- image-only fullscreen lockscreen preview ---------------
  PanelWindow {
    id: lockscreenImagePreview
    visible: root.lockscreenPreviewOpen
    anchors { top: true; bottom: true; left: true; right: true }
    color: Qt.rgba(0, 0, 0, 0.92)
    WlrLayershell.namespace: "kaizian-settings-lockscreen-preview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    Item {
      anchors.fill: parent
      focus: lockscreenImagePreview.visible
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return
            || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
          root.hideLockscreenPreviewImage()
          event.accepted = true
        }
      }

      Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        source: root.lockscreenPreviewImage
        smooth: true
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.hideLockscreenPreviewImage()
      }
    }
  }

  // The bar's center section is anchored on a widget id; offer the ids the
  // user actually has in their bar rather than a hardcoded list.
  function barWidgetIds() {
    var ids = []
    if (!plugins) return ids
    for (var i = 0; i < plugins.length; i++) {
      var kinds = plugins[i].kinds || []
      if (kinds.indexOf("bar-widget") !== -1) ids.push(plugins[i].id)
    }
    return ids
  }
}
