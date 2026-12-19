import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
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
  property bool applyQueued: false
  property bool shuttingDown: false

  readonly property string spacesStatePath: Quickshell.env("HOME")
    + "/.local/state/kaizian/omission-spaces.json"
  property var managedWorkspaceIds: []
  property bool spacesLoaded: false
  readonly property string spaceNamesPath: Quickshell.env("HOME")
    + "/.local/state/kaizian/omission-space-names.json"
  property var spaceNames: ({})
  property bool namesLoaded: false
  // The overview's settings panel writes these; every bar instance binds them.
  readonly property string settingsPath: Quickshell.env("HOME")
    + "/.local/state/kaizian/omission-settings.json"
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
    keepProcess.command = root.trusted(["hyprctl", "eval", root.keptSpacesLua])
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
  // inactive window opacity and whether blur is on. Read at start, after every
  // config reload, and whenever the switcher opens, so a value changed with
  // `hyprctl keyword` or from Settings is followed without a reload. (The
  // corner radius comes from the shell's Style, which tracks
  // decoration:rounding the same way.)
  property var hyprLook: SwitcherModel.DEFAULT_LOOK
  property bool lookQueued: false

  function refreshLook() {
    if (root.shuttingDown) return
    if (lookProcess.running) {
      root.lookQueued = true
      return
    }
    root.lookQueued = false
    lookProcess.running = true
  }

  Process {
    id: lookProcess
    command: root.trusted(["hyprctl", "-j", "--batch",
      "getoption decoration:active_opacity ; getoption decoration:inactive_opacity ; getoption decoration:blur:enabled"])
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var next = SwitcherModel.parseHyprLook(text, root.hyprLook)
        if (JSON.stringify(next) !== JSON.stringify(root.hyprLook)) root.hyprLook = next
      }
    }
    onExited: if (root.lookQueued) root.refreshLook()
  }

  // Hyprland announces a reload before every option has settled.
  Timer {
    id: lookTimer
    interval: 200
    repeat: false
    onTriggered: root.refreshLook()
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

  function removeGestureLua() {
    return [
      'hl.gesture({ fingers = 3, direction = "up", mods = "", scale = 1.0, action = "unset" })',
      'hl.gesture({ fingers = 3, direction = "down", mods = "", scale = 1.0, action = "unset" })'
    ].join("\n")
  }

  function applyLua() {
    return [
      'local owner = "' + root.ownerToken + '"',
      '_G.omission_owner = owner',
      'if not _G.omission_layer_rule then',
      '  hl.layer_rule({ match = { namespace = "^omission$" }, no_anim = true, animation = "none" })',
      '  _G.omission_layer_rule = true',
      'end',
      // The Alt-Tab switcher's layer: no fade of Hyprland's own, so it is up
      // at once, and blur behind what it paints above 0.3 alpha (the panel,
      // not its scrim). The rule does nothing while decoration:blur is off.
      'if not _G.omission_switcher_layer_rule then',
      '  hl.layer_rule({ match = { namespace = "^omission-switcher$" }, no_anim = true, animation = "none", blur = true, ignore_alpha = 0.3 })',
      '  _G.omission_switcher_layer_rule = true',
      'end',
      'hl.unbind("CTRL + UP")',
      'hl.unbind("CTRL + DOWN")',
      'hl.bind("CTRL + UP",',
      '  hl.dsp.exec_cmd("kaizian-shell -q shell summon kaizian.msn-ctrl {}"),',
      '  { description = "Open Workspaces" })',
      'hl.bind("CTRL + DOWN",',
      '  hl.dsp.exec_cmd("kaizian-shell -q shell hide kaizian.msn-ctrl"),',
      '  { description = "Close Workspaces" })',
      'hl.gesture({',
      '  fingers = 3,',
      '  direction = "up",',
      '  mods = "",',
      '  scale = 1.0,',
      '  action = function()',
      '    hl.exec_cmd("kaizian-shell -q shell summon kaizian.msn-ctrl {}")',
      '  end',
      '})',
      'hl.gesture({',
      '  fingers = 3,',
      '  direction = "down",',
      '  mods = "",',
      '  scale = 1.0,',
      '  action = function()',
      '    hl.exec_cmd("kaizian-shell -q shell call kaizian.msn-ctrl activateDisplayed ignored")',
      '  end',
      '})'
    ].join("\n")
  }

  function cleanupLua() {
    return [
      'local owner = "' + root.ownerToken + '"',
      'if _G.omission_owner == owner then',
      '  _G.omission_owner = nil',
      '  hl.unbind("CTRL + UP")',
      '  hl.unbind("CTRL + DOWN")',
      '  hl.gesture({ fingers = 3, direction = "up", mods = "", scale = 1.0, action = "unset" })',
      '  hl.gesture({ fingers = 3, direction = "down", mods = "", scale = 1.0, action = "unset" })',
      'end'
    ].join("\n")
  }

  function queueApply() {
    if (!root.shuttingDown) applyTimer.restart()
  }

  function applyBindings() {
    if (root.shuttingDown) return
    if (removeGestureProcess.running || applyProcess.running) {
      root.applyQueued = true
      return
    }

    root.applyQueued = false
    removeGestureProcess.command = root.trusted(["hyprctl", "eval", root.removeGestureLua()])
    removeGestureProcess.running = true
  }

  function startApply() {
    if (root.shuttingDown) return
    applyProcess.command = root.trusted(["hyprctl", "eval", root.applyLua()])
    applyProcess.running = true
  }

  Timer {
    id: applyTimer
    interval: 100
    repeat: false
    onTriggered: root.applyBindings()
  }

  Process {
    id: removeGestureProcess
    onExited: root.startApply()
  }

  Process {
    id: applyProcess
    stdout: StdioCollector { id: applyStdout; waitForEnd: true }
    stderr: StdioCollector { id: applyStderr; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.shuttingDown) return
      if (exitCode !== 0) {
        var detail = String(applyStdout.text || applyStderr.text || "").trim()
        console.warn("kaizian.msn-ctrl: failed to register shortcut and gesture (exit "
          + exitCode + ")" + (detail ? ": " + detail : ""))
      }
      if (root.applyQueued) root.queueApply()
    }
  }

  // Alt-Tab registration is delegated to a dedicated binding component.
  // On integrated teardown it launches nothing itself; the destruction
  // handler below sequences its cleanupScript with this service's own
  // cleanup and the single restoring reload in one detached command.
  AltTabService {
    id: altTabService
    shell: root.shell
    integrationMode: true
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") {
        root.queueApply()
        root.queueKeep()
        lookTimer.restart()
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
    root.queueApply()
    root.refreshLook()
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
    applyTimer.stop()
    keepTimer.stop()
    lookTimer.stop()
    if (lookProcess.running) lookProcess.running = false
    if (keepProcess.running) keepProcess.running = false
    if (removeGestureProcess.running) removeGestureProcess.running = false
    if (applyProcess.running) applyProcess.running = false
    // One sequential detached command: Alt-Tab cleanup, then this
    // service's cleanup, then the single restoring reload. Sequencing —
    // never a timed delay — guarantees no Alt-Tab unbind lands after the
    // reload has restored configured bindings.
    Quickshell.execDetached({
      command: root.trusted([
        "sh", "-c",
        'hyprctl eval "$1" >/dev/null 2>&1; hyprctl eval "$2" >/dev/null 2>&1; hyprctl reload >/dev/null 2>&1',
        "omission-cleanup",
        altTabService.cleanupScript,
        root.cleanupLua()
      ])
    })
  }
}
