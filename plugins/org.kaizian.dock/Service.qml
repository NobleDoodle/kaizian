import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel

Item {
  id: root

  property var shell: null
  property string kaizianPath: ""
  property var manifest: null
  readonly property var appLibrary: root.shell && root.shell.appLibrary ? root.shell.appLibrary : null

  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string xdgConfigHome: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
  readonly property string xdgDataHome: Quickshell.env("XDG_DATA_HOME") || (homeDir + "/.local/share")
  readonly property string xdgStateHome: Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")
  readonly property string shellJsonPath: xdgConfigHome + "/kaizian/shell.json"
  readonly property string layoutStatePath: xdgStateHome + "/kaizian/layout.json"
  readonly property string iconsRevisionPath: xdgStateHome + "/kaizian/current/icons.revision"
  property bool shellBarFloating: true
  property bool shellBarFloatingLoaded: false
  readonly property bool barFloating: shellBarFloatingLoaded
    ? shellBarFloating
    : !(root.shell && root.shell.barConfig && root.shell.barConfig.floating === false)
  property int floatGap: 7
  property int floatBorderWidth: 2
  property bool blurEnabled: false
  property var iconIndex: ({})
  property var pendingIconIndex: ({})
  property int iconIndexVersion: 0
  property var layoutConfig: DockModel.normalizeLayout({})
  property bool layoutLoaded: false

  readonly property string preset: layoutConfig.preset
  readonly property var dockConfig: layoutConfig.dock
  readonly property var taskbarConfig: layoutConfig.taskbar
  readonly property bool dockEnabled: dockConfig.enabled === true
  readonly property bool taskbarInBar: shellBarHasTaskbar
  property bool shellBarHasTaskbar: false
  property var workspaceModes: ({})
  readonly property int minimizedCount: {
    var n = 0
    for (var i = 0; i < toplevelSnapshots.length; i++) if (toplevelSnapshots[i].minimized) n++
    return n
  }
  // Some workspace may show the dock: which ones is each DockWindow's question.
  readonly property bool dockNeeded: DockModel.dockShown(dockConfig, taskbarInBar, true, minimizedCount)
  readonly property bool minimizeSupported: DockModel.minimizeSupported(dockConfig, taskbarInBar)
  readonly property string dockPosition: dockConfig.position
  readonly property string dockMode: dockConfig.mode
  readonly property string dockVisibility: dockConfig.visibility
  readonly property int dockIconSize: dockConfig.iconSize
  readonly property bool showLauncher: dockConfig.showLauncher
  readonly property bool launcherAtEnd: dockConfig.launcherAtEnd === true
  readonly property bool taskbarShowLabels: taskbarConfig.showLabels === true
  readonly property int taskbarIconSize: taskbarConfig.iconSize

  function dockShownOn(workspaceId) {
    return DockModel.dockShown(dockConfig, taskbarInBar,
      DockModel.workspaceFloats(workspaceModes, workspaceId), minimizedCount)
  }

  // The title bars have a minimize button only where this is true, and find out as
  // Hyprland's config loads. A layout is two files, so wait for both to be written.
  property var titleBarsKnow: undefined
  readonly property bool layoutKnown: layoutLoaded && shellBarFloatingLoaded
  onLayoutKnownChanged: titleBarsTimer.restart()
  onMinimizeSupportedChanged: titleBarsTimer.restart()
  Timer {
    id: titleBarsTimer
    interval: 400
    onTriggered: {
      if (!root.layoutKnown || root.titleBarsKnow === root.minimizeSupported) return
      var first = root.titleBarsKnow === undefined
      root.titleBarsKnow = root.minimizeSupported
      if (!first) Quickshell.execDetached(["hyprctl", "reload"])
    }
  }

  // A workspace's mode changes without any Hyprland event, so its files are watched.
  readonly property string workspaceModesDir: xdgStateHome + "/kaizian/workspace-layouts"
  Process {
    id: modesScan
    running: true
    command: ["sh", "-c", "mkdir -p \"$1\" && grep -Hos -e 'mode = \"[a-z]*\"' -e 'default = \"[a-z]*\"' \"$1\"/*.lua; true", "_", root.workspaceModesDir]
    property bool again: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.workspaceModes = DockModel.parseWorkspaceModes(text)
    }
    onExited: if (again) { again = false; running = true } else if (!modesWatch.running) modesWatch.running = true
  }
  Process {
    id: modesWatch
    command: ["inotifywait", "-mq", "-e", "close_write,moved_to,delete", root.workspaceModesDir]
    stdout: SplitParser { onRead: function(_line) { modesTimer.restart() } }
  }
  Timer {
    id: modesTimer
    interval: 60
    onTriggered: if (modesScan.running) modesScan.again = true; else modesScan.running = true
  }

  function applyRawLayout(raw) {
    var parsed = {}
    try {
      parsed = JSON.parse(String(raw || "{}"))
    } catch (_e) {
      parsed = {}
    }
    root.layoutConfig = DockModel.normalizeLayout(parsed)
    root.layoutLoaded = true
  }

  FileView {
    id: layoutFile
    path: root.layoutStatePath
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onLoaded: root.applyRawLayout(text())
    onLoadFailed: {
      root.layoutConfig = DockModel.normalizeLayout({})
      root.layoutLoaded = true
    }
    onFileChanged: reload()
  }

  // No AI (`kaizian-ai off`, the marker kaizian-toggle-enabled reads): the agent pins are
  // hidden, not forgotten. The toggles folder is watched, since the marker comes and goes.
  readonly property string aiTogglesDir: homeDir + "/.local/state/kaizian/toggles"
  property bool aiOff: false
  Process {
    id: aiScan
    running: true
    command: ["sh", "-c", "mkdir -p \"$1\"; test -e \"$1/ai-off\" && echo off || echo on", "_", root.aiTogglesDir]
    property bool again: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.aiOff = text.trim() === "off"
    }
    onExited: if (again) { again = false; running = true } else if (!aiWatch.running) aiWatch.running = true
  }
  Process {
    id: aiWatch
    command: ["inotifywait", "-mq", "-e", "create,delete,moved_to,moved_from", root.aiTogglesDir]
    stdout: SplitParser { onRead: function(_line) { aiTimer.restart() } }
  }
  Timer {
    id: aiTimer
    interval: 60
    onTriggered: if (aiScan.running) aiScan.again = true; else aiScan.running = true
  }

  // Build snapshot of desktop entries and open Hyprland toplevels so pure
  // DockModel.js logic drives both the standalone DockWindow and TaskbarWidget.
  readonly property var desktopEntrySnapshots: {
    var list = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < list.length; i++) {
      var e = list[i]
      if (!e) continue
      out.push({
        id: String(e.id || ""),
        name: String(e.name || e.id || ""),
        icon: String(e.icon || ""),
        startupClass: String(e.startupClass || ""),
        execString: String(e.execString || ""),
        noDisplay: e.noDisplay === true
      })
    }
    return out
  }

  readonly property string focusedWindowAddress: {
    var ft = Hyprland.focusedToplevel
    if (!ft) return ""
    var ipc = ft.lastIpcObject
    return String(ft.address || (ipc && ipc.address) || "")
  }

  readonly property var toplevelSnapshots: {
    var list = Hyprland.toplevels.values
    var out = []
    for (var i = 0; i < list.length; i++) {
      var tl = list[i]
      var wl = tl ? tl.wayland : null
      if (!wl) continue
      var ws = tl.workspace
      if (ws && ws.id < 1 && String(ws.name || "") !== "special:minimized") continue
      var ipc = tl.lastIpcObject || ({})
      out.push({
        address: String(tl.address || ipc.address || ""),
        appId: String(wl.appId || ""),
        title: String(wl.title || ""),
        workspaceId: ws ? ws.id : -1,
        minimized: !!ws && String(ws.name || "") === "special:minimized"
      })
    }
    return out
  }

  readonly property var items: DockModel.buildItems(
    DockModel.visiblePins(root.dockConfig.pinned, root.aiOff),
    root.desktopEntrySnapshots,
    root.toplevelSnapshots,
    root.focusedWindowAddress)

  function normalizeAddr(address) {
    var s = String(address || "").trim()
    if (s && s.indexOf("0x") !== 0) s = "0x" + s
    return /^0x[0-9a-f]+$/i.test(s) ? s : ""
  }

  function focusAddress(address) {
    var addr = normalizeAddr(address)
    if (!addr) return
    // A minimized window goes back to its workspace first: focused where it is, it would
    // only open the hidden workspace over this one.
    for (var i = 0; i < root.toplevelSnapshots.length; i++) {
      var win = root.toplevelSnapshots[i]
      if (win.minimized && normalizeAddr(win.address).toLowerCase() === addr.toLowerCase()) {
        Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-window", "restore", addr.toLowerCase()])
        return
      }
    }
    Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + addr + "\" })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", window = \"address:" + addr + "\" })")
  }

  function launchDesktopId(desktopId, name) {
    var id = String(desktopId || "").trim()
    if (!id) return
    var appLib = root.shell && root.shell.appLibrary ? root.shell.appLibrary : null
    if (appLib && typeof appLib.launch === "function") {
      appLib.launch(id, name || id)
      return
    }
    var entry = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id)
    if (entry && typeof entry.execute === "function") {
      entry.execute()
      return
    }
    Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "gtk-launch", id])
  }

  function activateItem(item) {
    if (!item) return
    var addrs = item.addresses || []
    if (addrs.length === 0) {
      launchDesktopId(item.id, item.name)
      return
    }
    if (addrs.length === 1) {
      focusAddress(addrs[0])
      return
    }
    var cur = normalizeAddr(root.focusedWindowAddress).toLowerCase()
    var nextIndex = 0
    for (var i = 0; i < addrs.length; i++) {
      if (normalizeAddr(addrs[i]).toLowerCase() === cur) {
        nextIndex = (i + 1) % addrs.length
        break
      }
    }
    focusAddress(addrs[nextIndex])
  }

  function launchNew(item) {
    if (!item) return
    launchDesktopId(item.id, item.name)
  }

  function closeItem(item) {
    if (!item) return
    var addrs = item.addresses || []
    for (var i = 0; i < addrs.length; i++) {
      var addr = normalizeAddr(addrs[i])
      if (!addr) continue
      Hyprland.dispatch("hl.dsp.window.close({ window = \"address:" + addr + "\" })")
    }
  }

  function togglePin(item) {
    if (!item || !item.id) return
    var verb = item.pinned ? "unpin" : "pin"
    Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-layout", verb, String(item.id)])
  }

  function isPinned(desktopId) {
    var needle = DockModel.normalizeAppKey(desktopId)
    if (!needle) return false
    var pins = root.dockConfig && Array.isArray(root.dockConfig.pinned) ? root.dockConfig.pinned : []
    for (var i = 0; i < pins.length; i++) {
      if (DockModel.normalizeAppKey(pins[i]) === needle) return true
    }
    return false
  }

  function setPinned(desktopId, pinned) {
    var id = String(desktopId || "").trim()
    if (!id) return
    Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-layout", pinned ? "pin" : "unpin", id])
  }

  function launchEntry(entry) {
    if (!entry) return
    root.launchDesktopId(entry.id, entry.name)
  }

  function toggleApps() {
    appGrid.toggle()
  }

  function openApps() {
    appGrid.open()
  }

  function closeApps() {
    appGrid.close()
  }

  // The launcher button opens the Kaizian menu, out of the button when it
  // is given (anchor: MenuAnchors.rect of it), else as the menu's hotkey does.
  function openLauncher(anchor) {
    var payload = JSON.stringify(anchor ? { menu: "root", anchor: anchor } : { menu: "root" })
    if (root.shell && typeof root.shell.toggle === "function"
        && root.shell.toggle("kaizian.menu", payload))
      return
    Quickshell.execDetached(["sh", "-c", "kaizian-menu toggle root >/dev/null 2>&1"])
  }

  function openSettings() {
    Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-settings", "system-layout"])
  }

  FileView {
    id: iconsRevisionFile
    path: root.iconsRevisionPath
    watchChanges: true
    printErrors: false
    onLoaded: root.refreshIconIndex()
    onFileChanged: root.refreshIconIndex()
  }

  FileView {
    id: shellJsonFile
    path: root.shellJsonPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyRawShellJson(text())
    onFileChanged: reload()
  }

  function applyRawShellJson(raw) {
    try {
      var parsed = JSON.parse(String(raw || "{}"))
      root.shellBarFloating = !(parsed && parsed.bar && parsed.bar.floating === false)
      root.shellBarHasTaskbar = DockModel.barHasTaskbar(parsed ? parsed.bar : null)
      root.shellBarFloatingLoaded = true
    } catch (_e) {
    }
  }

  function applyHyprOption(raw, apply) {
    try {
      var json = JSON.parse(String(raw || "{}"))
      var parts = String(json.css || "").match(/-?\d+(?:\.\d+)?/g) || []
      var n = parts.length > 0 ? Number(parts[0]) : Number(json.int)
      if (isFinite(n) && n >= 0) apply(Math.round(n))
    } catch (_e) {
    }
  }

  function refreshFloatGeometry() {
    if (!floatGapProc.running) floatGapProc.running = true
    if (!floatBorderProc.running) floatBorderProc.running = true
    if (!blurEnabledProc.running) blurEnabledProc.running = true
  }

  Process {
    id: floatGapProc
    command: ["hyprctl", "-j", "getoption", "general:gaps_out"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyHyprOption(text, function(n) { root.floatGap = n })
    }
  }

  Process {
    id: floatBorderProc
    command: ["hyprctl", "-j", "getoption", "general:border_size"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyHyprOption(text, function(n) { root.floatBorderWidth = n })
    }
  }

  Process {
    id: blurEnabledProc
    command: ["hyprctl", "-j", "getoption", "decoration:blur:enabled"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyHyprOption(text, function(n) { root.blurEnabled = (n !== 0) })
    }
  }

  Timer {
    id: floatRefreshTimer
    interval: 200
    repeat: false
    onTriggered: root.refreshFloatGeometry()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && String(event.name || "") === "configreloaded")
        floatRefreshTimer.restart()
    }
  }

  function refreshIconIndex() {
    if (iconScan.running) return
    root.pendingIconIndex = ({})
    iconScan.running = true
  }

  // Theme Sync puts its app icons in a new folder for each theme and deletes the last
  // one, some seconds after the shell has heard of the theme: the paths the shell and the
  // dock hold are then gone, and every icon drawn from then on (another layout) is blank.
  // So look again when that icon theme is rewritten, or when an icon fails to load.
  property var failedIcons: ({})

  function iconFailed(source) {
    // Once for each file: an icon that is simply broken must not keep the scan going.
    var file = String(source || "").split("?")[0]
    if (!file || root.failedIcons[file]) return
    root.failedIcons[file] = true
    iconsMovedTimer.restart()
  }

  Timer {
    id: iconsMovedTimer
    interval: 300
    onTriggered: {
      if (root.appLibrary && typeof root.appLibrary.refreshIcons === "function")
        root.appLibrary.refreshIcons()
      root.refreshIconIndex()
    }
  }

  FileView {
    path: root.homeDir + "/.icons/Kaizian-Icons/index.theme"
    watchChanges: true
    printErrors: false
    onFileChanged: {
      reload()
      root.failedIcons = ({})
      iconsMovedTimer.restart()
    }
  }

  Component.onCompleted: {
    root.refreshIconIndex()
    root.refreshFloatGeometry()
  }

  Process {
    id: iconScan
    command: [
      "bash", "-c",
      [
        'scan() {',
        '  for d in "$1" "$2"; do',
        '    [ -d "$d" ] && find -L "$d" -path "*/apps/*" -name "*.svg" -readable 2>/dev/null;',
        '    [ -d "$d" ] && find -L "$d" -path "*/apps/*" -name "*.png" -readable 2>/dev/null;',
        '  done;',
        '  if [ -d "$3" ]; then',
        '    find -L "$3" -maxdepth 1 -name "*.svg" -readable 2>/dev/null;',
        '    find -L "$3" -maxdepth 1 -name "*.png" -readable 2>/dev/null;',
        '  fi;',
        '  if [ -d /usr/share/icons/hicolor ]; then',
        '    find -L /usr/share/icons/hicolor -path "*/apps/*" -name "*.svg" -readable 2>/dev/null;',
        '    find -L /usr/share/icons/hicolor -path "*/apps/*" -name "*.png" -readable 2>/dev/null | sort -r;',
        '  fi;',
        '  if [ -d /usr/share/pixmaps ]; then',
        '    find -L /usr/share/pixmaps -maxdepth 1 -name "*.svg" -readable 2>/dev/null;',
        '    find -L /usr/share/pixmaps -maxdepth 1 -name "*.png" -readable 2>/dev/null;',
        '  fi;',
        '};',
        'scan "$1" "$2" "$3" | awk \'{ p=$0; n=p; sub(/^.*\\//, "", n); sub(/\\.[^.]+$/, "", n); if (length(n) && !(n in seen)) { seen[n]=1; print n "\\t" p } }\''
      ].join(" "),
      "_",
      root.xdgDataHome + "/icons",
      root.homeDir + "/.icons",
      (root.kaizianPath || "/usr/share/kaizian") + "/applications/icons"
    ]
    stdout: SplitParser {
      onRead: function(line) {
        var tab = line.indexOf("\t")
        if (tab <= 0) return
        var name = line.slice(0, tab)
        var path = line.slice(tab + 1)
        if (!name || !path) return
        if (root.pendingIconIndex[name] === undefined)
          root.pendingIconIndex[name] = path
        var lower = name.toLowerCase()
        if (root.pendingIconIndex[lower] === undefined)
          root.pendingIconIndex[lower] = path
      }
    }
    onExited: {
      root.iconIndex = root.pendingIconIndex
      root.iconIndexVersion++
    }
  }

  function iconSourceFor(iconName) {
    var ver = root.iconIndexVersion
    var appLib = root.shell && root.shell.appLibrary ? root.shell.appLibrary : null
    if (appLib && typeof appLib.iconSource === "function")
      return appLib.iconSource(iconName)
    var name = String(iconName || "").trim()
    if (!name) return ""
    if (name.indexOf("file://") === 0 || name.indexOf("image://") === 0)
      return name
    if (name.charAt(0) === "/")
      return "file://" + name.replace(/ /g, "%20") + "?v=" + ver
    var idx = root.iconIndex || ({})
    var hit = idx[name] || idx[name.toLowerCase()] || ""
    if (hit)
      return "file://" + String(hit).replace(/ /g, "%20") + "?v=" + ver
    var resolved = Quickshell.iconPath(name, true)
    if (resolved) return resolved
    var fallbackHit = idx["application-x-executable"] || ""
    if (fallbackHit)
      return "file://" + String(fallbackHit).replace(/ /g, "%20") + "?v=" + ver
    return Quickshell.iconPath("application-x-executable", true) || ""
  }

  // Hyprland 0.55 sends no event when a window is floated or tiled, and the dock hides from
  // what covers it: Super+T (default/hypr/bindings/tiling.lua) says so through this global.
  signal geometryHint()
  GlobalShortcut {
    appid: "kaizian"
    name: "dock.geometry"
    description: "The dock re-reads where the windows are"
    onPressed: root.geometryHint()
  }

  Variants {
    model: root.dockNeeded ? Quickshell.screens : []

    DockWindow {
      required property var modelData
      screen: modelData
      service: root
    }
  }

  AppGrid {
    id: appGrid
    appLibrary: root.appLibrary
    dock: root
  }

  IpcHandler {
    // Deregister while the QML context exists (Quickshell 0.3.0: see ShellIpc.qml).
    Component.onDestruction: enabled = false
    target: "org.kaizian.dock"

    function status(): string {
      return JSON.stringify({
        preset: root.preset,
        dockEnabled: root.dockEnabled,
        taskbarInBar: root.taskbarInBar,
        minimizeSupported: root.minimizeSupported,
        minimized: root.minimizedCount,
        shown: Hyprland.focusedWorkspace ? root.dockNeeded && root.dockShownOn(Hyprland.focusedWorkspace.id) : false,
        position: root.dockPosition,
        mode: root.dockMode,
        visibility: root.dockVisibility,
        itemCount: root.items.length,
        hasAppLibrary: !!root.appLibrary,
        appGridOpen: appGrid.opened,
        appGridCount: appGrid.apps.length
      })
    }

    function reload(): string {
      layoutFile.reload()
      return "ok"
    }

    function apps(): string {
      appGrid.toggle()
      return appGrid.opened ? "shown" : "hidden"
    }

    function openApps(): string {
      appGrid.open()
      return "shown"
    }

    function closeApps(): string {
      appGrid.close()
      return "hidden"
    }

    function openLauncher(): string {
      root.openLauncher()
      return "ok"
    }

    function pin(id: string): string {
      Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-layout", "pin", String(id || "")])
      return "ok"
    }

    function unpin(id: string): string {
      Quickshell.execDetached(["env", "-u", "MALLOC_CONF", "kaizian-layout", "unpin", String(id || "")])
      return "ok"
    }
  }
}
