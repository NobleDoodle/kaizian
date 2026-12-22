import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "WindowModel.js" as WindowModel
import "SwitcherModel.js" as SwitcherModel

Item {
  id: root

  property var shell: null
  property string kaizianPath: ""
  readonly property string ownerToken: "kaizian.msn-ctrl-" + Date.now()
    + "-" + Math.random().toString(36).slice(2)
  // Commands resolve through root-owned directories only, never the PATH the
  // shell inherited, so nothing earlier in that PATH can stand in for them.
  readonly property string trustedPath: "/usr/local/bin:/usr/bin:/bin"
  // Every command runs through env with this PATH, so the command and all it
  // starts resolve there. A Process environment never arrives on Qt 6.8
  // (Debian 13), which cannot convert a JS object to its QVariantHash
  // ("Unable to assign QJSValue to QVariantHash"): the commands then ran
  // with the shell's own PATH.
  function trusted(command) { return ["/usr/bin/env", "PATH=" + root.trustedPath].concat(command) }
  property bool readyQueued: false
  property bool shuttingDown: false

  readonly property string spacesStatePath: Quickshell.env("HOME")
    + "/.local/state/kaizian/workspaces-spaces.json"
  property var managedWorkspaceIds: []
  property bool spacesLoaded: false
  readonly property string spaceNamesPath: Quickshell.env("HOME")
    + "/.local/state/kaizian/workspaces-space-names.json"
  property var spaceNames: ({})
  property bool namesLoaded: false
  // The overview's settings panel writes these; every bar instance binds them.
  readonly property string settingsPath: Quickshell.env("HOME")
    + "/.local/state/kaizian/workspaces-settings.json"
  property var settings: WindowModel.normalizedSettings({})
  property bool settingsLoaded: false

  // Every monitor has at least two spaces. This is the one place that decides
  // which ones: the overview and the bars draw it, and Hyprland is told to
  // keep the same ones, so a key or a swipe reaches whatever they show.
  readonly property var keptSpaces: {
    if (!root.spacesLoaded) return []
    var monitors = []
    var screens = Hyprland.monitors.values
    for (var i = 0; i < screens.length; i++) {
      monitors.push({
        id: screens[i].id,
        name: screens[i].name,
        activeId: screens[i].activeWorkspace ? screens[i].activeWorkspace.id : -1
      })
    }
    var live = []
    var workspaces = Hyprland.workspaces.values
    for (var j = 0; j < workspaces.length; j++) {
      live.push({
        id: workspaces[j].id,
        monitorId: workspaces[j].monitor ? workspaces[j].monitor.id : -1,
        windows: workspaces[j].toplevels.values.length
      })
    }
    return WindowModel.keptSpaces(monitors, live, root.managedWorkspaceIds)
  }
  readonly property string keptSpacesLua: root.keptSpaces.length > 0
    ? WindowModel.keptSpacesLua(root.keptSpaces) : ""
  property bool keepQueued: false
  onKeptSpacesLuaChanged: root.queueKeep()

  function keptFor(monitorId) {
    for (var i = 0; i < root.keptSpaces.length; i++)
      if (root.keptSpaces[i].id === Number(monitorId)) return root.keptSpaces[i].ids
    return []
  }

  function queueKeep() {
    if (!root.shuttingDown) keepTimer.restart()
  }

  function keepSpaces() {
    if (root.shuttingDown || !root.keptSpacesLua) return
    if (keepProcess.running) {
      root.keepQueued = true
      return
    }
    root.keepQueued = false
    // The newest instance owns what it asks for: a restarted shell's old
    // instance, cleaning up late, then leaves these spaces alone.
    keepProcess.command = root.trusted(["hyprctl", "eval",
      '_G.kaizian_workspaces_owner = "' + root.ownerToken + '"\n' + root.keptSpacesLua])
    keepProcess.running = true
  }

  // One change arrives as several events (a window leaves, a workspace goes);
  // wait for the last, so no rule is made for a state in between.
  Timer {
    id: keepTimer
    interval: 100
    repeat: false
    onTriggered: root.keepSpaces()
  }

  Process {
    id: keepProcess
    stdout: StdioCollector { id: keepStdout; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.shuttingDown) return
      if (exitCode !== 0)
        console.warn("kaizian.msn-ctrl: failed to keep the minimum spaces (exit "
          + exitCode + "): " + String(keepStdout.text || "").trim())
      if (root.keepQueued) root.queueKeep()
    }
  }

  function normalizedManagedSpaces(values) {
    return WindowModel.normalizedSpaceIds(values)
  }

  function loadManagedSpaces(raw) {
    var values = []
    try {
      var parsed = JSON.parse(String(raw || "[]"))
      if (Array.isArray(parsed)) values = parsed
    } catch (_error) { }
    var next = root.normalizedManagedSpaces(values)
    if (JSON.stringify(next) !== JSON.stringify(root.managedWorkspaceIds))
      root.managedWorkspaceIds = next
    root.spacesLoaded = true
  }

  function setManagedSpaces(values) {
    var next = root.normalizedManagedSpaces(values)
    if (JSON.stringify(next) !== JSON.stringify(root.managedWorkspaceIds))
      root.managedWorkspaceIds = next
    root.spacesLoaded = true
    spacesStateFile.setText(JSON.stringify(next) + "\n")
    return next
  }

  function normalizedSpaceNames(values) {
    var source = values && typeof values === "object" ? values : ({})
    var next = ({})
    for (var key in source) {
      var id = Math.floor(Number(key))
      var name = WindowModel.normalizedSpaceName(source[key], 32)
      if (WindowModel.isSpaceId(id) && name) next[String(id)] = name
    }
    return next
  }

  function loadSpaceNames(raw) {
    var values = ({})
    try {
      var parsed = JSON.parse(String(raw || "{}"))
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
        values = parsed
    } catch (_error) { }
    var next = root.normalizedSpaceNames(values)
    if (JSON.stringify(next) !== JSON.stringify(root.spaceNames))
      root.spaceNames = next
    root.namesLoaded = true
  }

  function setSpaceNames(values) {
    var next = root.normalizedSpaceNames(values)
    if (JSON.stringify(next) !== JSON.stringify(root.spaceNames))
      root.spaceNames = next
    root.namesLoaded = true
    spaceNamesFile.setText(JSON.stringify(next) + "\n")
    return next
  }

  function spaceName(workspaceId) {
    return String(root.spaceNames[String(Math.floor(Number(workspaceId)))] || "")
  }

  function setSpaceName(workspaceId, value) {
    var id = Math.floor(Number(workspaceId))
    if (!WindowModel.isSpaceId(id)) return ""
    var next = JSON.parse(JSON.stringify(root.spaceNames || ({})))
    var name = WindowModel.normalizedSpaceName(value, 32)
    if (name) next[String(id)] = name
    else delete next[String(id)]
    root.setSpaceNames(next)
    return name
  }

  function remapNames(currentIds, desiredIds) {
    return root.setSpaceNames(
      WindowModel.remapSpaceNames(root.spaceNames, currentIds, desiredIds))
  }

  function loadSettings(raw) {
    var values = ({})
    try { values = JSON.parse(String(raw || "{}")) } catch (_error) { }
    var next = WindowModel.normalizedSettings(values)
    if (JSON.stringify(next) !== JSON.stringify(root.settings))
      root.settings = next
    root.settingsLoaded = true
  }

  function setSettings(changes) {
    var merged = JSON.parse(JSON.stringify(root.settings))
    for (var key in changes) merged[key] = changes[key]
    var next = WindowModel.normalizedSettings(merged)
    if (JSON.stringify(next) !== JSON.stringify(root.settings))
      root.settings = next
    root.settingsLoaded = true
    settingsFile.setText(JSON.stringify(next) + "\n")
    return next
  }

  function setBarStyle(style) {
    return root.setSettings({ barStyle: String(style || "") })
  }

  function setShowBarSpaces(shown) {
    return root.setSettings({ showBarSpaces: shown === true })
  }

  function setBarSpacesMode(mode) {
    return root.setSettings({ barSpacesMode: String(mode || "") })
  }

  // Hyprland's own window look, for the Alt-Tab switcher: the active and
  // inactive window opacity and whether blur is on. The shell's Style reads
  // them (base/shell/Commons/HyprLook.js) at start and after every config
  // reload; the switcher asks it again whenever it opens, so a value changed
  // with `hyprctl eval` or from Settings is followed without a reload. (The
  // corner radius is Style's too.)
  readonly property var hyprLook: ({
    activeOpacity: Style.activeOpacity,
    inactiveOpacity: Style.inactiveOpacity,
    blur: Style.blurEnabled
  })

  function refreshLook() {
    if (!root.shuttingDown) Style.refresh()
  }

  // Alt-Tab's two switches ("Only this workspace", "Scratchpad windows") are
  // keys of the plugin's entry on the
  // bar (its manifest schema), where the shell's widget settings and Settings
  // write it. Read from the file, as the dock reads its own keys: what the
  // shell hands a plugin of the bar's settings can be one change behind.
  readonly property string shellJsonPath: (Quickshell.env("XDG_CONFIG_HOME")
    || (Quickshell.env("HOME") + "/.config")) + "/kaizian/shell.json"
  property bool altTabOnlyThisWorkspace: false
  property bool altTabScratchpads: true

  function applyRawShellJson(raw) {
    try {
      var parsed = JSON.parse(String(raw || "{}"))
      var settings = SwitcherModel.switcherSettings(
        parsed ? parsed.bar : null, "kaizian.msn-ctrl")
      root.altTabOnlyThisWorkspace = settings.onlyWorkspace
      root.altTabScratchpads = settings.scratchpads
    } catch (_error) { }
  }

  FileView {
    path: root.shellJsonPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyRawShellJson(text())
    onFileChanged: reload()
  }

  // Workspaces' keys and swipes are Kaizian's default bindings
  // (base/default/hypr/bindings/workspaces.lua and gestures.lua). They reach
  // the overview and the switcher while _G.kaizian_workspaces_ready is set,
  // and do what Hyprland does without it, so Settings > Keybindings shows and
  // moves them and nothing is rebound here. A config reload starts Hyprland's
  // Lua over, so the flag and the surfaces' layer rules are set again then.
  function readyLua() {
    return [
      'local owner = "' + root.ownerToken + '"',
      '_G.kaizian_workspaces_owner = owner',
      '_G.kaizian_workspaces_ready = true',
      'if not _G.kaizian_workspaces_layer_rule then',
      '  hl.layer_rule({ match = { namespace = "^kaizian-workspaces$" }, no_anim = true, animation = "none" })',
      '  _G.kaizian_workspaces_layer_rule = true',
      'end',
      // The Alt-Tab switcher's layer: no fade of Hyprland's own, so it is up
      // at once, and blur behind what it paints above 0.3 alpha (the panel,
      // not its scrim). The rule does nothing while decoration:blur is off.
      'if not _G.kaizian_workspaces_switcher_layer_rule then',
      '  hl.layer_rule({ match = { namespace = "^kaizian-workspaces-switcher$" }, no_anim = true, animation = "none", blur = true, ignore_alpha = 0.3 })',
      '  _G.kaizian_workspaces_switcher_layer_rule = true',
      'end'
    ].join("\n")
  }

  // Run when the service goes: the keys go back to Hyprland's own behavior,
  // a switch under way ends, and the spaces kept only for the overview are
  // let go. A newer instance that has taken over is left alone.
  function cleanupLua() {
    return [
      'local owner = "' + root.ownerToken + '"',
      'if _G.kaizian_workspaces_owner == owner then',
      '  _G.kaizian_workspaces_owner = nil',
      '  _G.kaizian_workspaces_ready = nil',
      '  if hl.get_current_submap() == "kaizian-workspaces-alt-tab" then',
      '    hl.dispatch(hl.dsp.submap("reset"))',
      '  end',
      '  for id in pairs(_G.kaizian_workspaces_kept_spaces or {}) do',
      '    hl.workspace_rule({ workspace = tostring(id), persistent = false })',
      '  end',
      '  _G.kaizian_workspaces_kept_spaces = nil',
      'end'
    ].join("\n")
  }

  function queueReady() {
    if (!root.shuttingDown) readyTimer.restart()
  }

  function markReady() {
    if (root.shuttingDown) return
    if (readyProcess.running) {
      root.readyQueued = true
      return
    }
    root.readyQueued = false
    readyProcess.command = root.trusted(["hyprctl", "eval", root.readyLua()])
    readyProcess.running = true
  }

  Timer {
    id: readyTimer
    interval: 100
    repeat: false
    onTriggered: root.markReady()
  }

  Process {
    id: readyProcess
    stdout: StdioCollector { id: readyStdout; waitForEnd: true }
    stderr: StdioCollector { id: readyStderr; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.shuttingDown) return
      if (exitCode !== 0) {
        var detail = String(readyStdout.text || readyStderr.text || "").trim()
        console.warn("kaizian.msn-ctrl: failed to tell Hyprland the overview is ready (exit "
          + exitCode + ")" + (detail ? ": " + detail : ""))
      }
      if (root.readyQueued) root.queueReady()
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") {
        // The reload ended any switch under way in Hyprland; end the shown one too.
        if (root.shell && typeof root.shell.callIfLoaded === "function")
          root.shell.callIfLoaded("kaizian.msn-ctrl", "cancel", "config-reload")
        root.queueReady()
        root.queueKeep()
      }
      // Quickshell credits a workspace switch to the focused monitor and does
      // not follow a workspace that changes monitor or number: ask Hyprland.
      if (name === "workspacev2" || name === "moveworkspacev2"
          || name === "changeworkspaceid" || name === "monitoraddedv2"
          || name === "monitorremovedv2") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  Component.onCompleted: {
    root.queueReady()
  }

  FileView {
    id: spacesStateFile
    path: root.spacesStatePath
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onLoaded: root.loadManagedSpaces(text())
    onLoadFailed: if (!root.spacesLoaded) {
      root.managedWorkspaceIds = []
      root.spacesLoaded = true
    }
    onFileChanged: reload()
  }

  FileView {
    id: spaceNamesFile
    path: root.spaceNamesPath
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onLoaded: root.loadSpaceNames(text())
    onLoadFailed: if (!root.namesLoaded) {
      root.spaceNames = ({})
      root.namesLoaded = true
    }
    onFileChanged: reload()
  }

  FileView {
    id: settingsFile
    path: root.settingsPath
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onLoaded: root.loadSettings(text())
    onLoadFailed: if (!root.settingsLoaded) {
      root.settings = WindowModel.normalizedSettings({})
      root.settingsLoaded = true
    }
    onFileChanged: reload()
  }

  IpcHandler {
    // Deregister while the QML context exists (Quickshell 0.3.0: see ShellIpc.qml).
    Component.onDestruction: enabled = false
    target: "kaizian.msn-ctrl-state"

    function get(): string {
      return JSON.stringify(root.managedWorkspaceIds)
    }

    function kept(): string {
      return JSON.stringify(root.keptSpaces)
    }

    function set(ids: string): string {
      var raw = String(ids || "").trim()
      var values = raw ? raw.split(":") : []
      for (var i = 0; i < values.length; i++) {
        if (!/^\d+$/.test(values[i])) return "invalid"
        values[i] = Number(values[i])
      }
      return JSON.stringify(root.setManagedSpaces(values))
    }

    function names(): string {
      return JSON.stringify(root.spaceNames)
    }

    function name(id: string): string {
      return root.spaceName(id)
    }

    function rename(id: string, value: string): string {
      return root.setSpaceName(id, value)
    }

    function clearName(id: string): string {
      return root.setSpaceName(id, "")
    }

    function clearNames(): string {
      return JSON.stringify(root.setSpaceNames(({})))
    }

    function settings(): string {
      return JSON.stringify(root.settings)
    }

    function barStyle(style: string): string {
      if (WindowModel.BAR_STYLES.indexOf(String(style)) < 0) return "invalid"
      return JSON.stringify(root.setBarStyle(style))
    }

    function showBarSpaces(shown: string): string {
      if (shown !== "true" && shown !== "false") return "invalid"
      return JSON.stringify(root.setShowBarSpaces(shown === "true"))
    }

    function barSpacesMode(mode: string): string {
      if (WindowModel.BAR_SPACES_MODES.indexOf(String(mode)) < 0) return "invalid"
      return JSON.stringify(root.setBarSpacesMode(mode))
    }
  }

  Component.onDestruction: {
    root.shuttingDown = true
    readyTimer.stop()
    keepTimer.stop()
    if (keepProcess.running) keepProcess.running = false
    if (readyProcess.running) readyProcess.running = false
    Quickshell.execDetached({ command: root.trusted(["hyprctl", "eval", root.cleanupLua()]) })
  }
}
