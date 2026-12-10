import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "org.kaizian.chroma"
  ipcTarget: "org.kaizian.chroma"
  manageIpc: false

  property var hostWidget: null
  property var anchorItem: null
  readonly property var barIdentity: hostWidget || root
  readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") !== ""
    ? Quickshell.env("XDG_STATE_HOME") + "/hyprchroma"
    : Quickshell.env("HOME") + "/.local/state/hyprchroma"
  readonly property string dataDir: Quickshell.env("XDG_DATA_HOME") !== ""
    ? Quickshell.env("XDG_DATA_HOME") + "/hyprchroma"
    : Quickshell.env("HOME") + "/.local/share/hyprchroma"
  // Commands these run resolve from here, not from the PATH the shell happened
  // to inherit. They start unattended -- at login, and on every window event --
  // so a directory earlier in the ambient PATH holding something called jq or
  // hyprctl would be executed with nobody watching. Everything they call lives
  // in a root-owned system directory; the last entry is Kaizian's own. The
  // rest of the environment is preserved, so HOME and the session bus survive.
  // Fixed absolute identities. /usr/local/* is excluded because nothing
  // this plugin invokes lives there and it is the entry most often left
  // group-writable; the helpers launched below re-derive and verify their
  // own PATH regardless, so this is a floor rather than the whole defense.
  readonly property string trustedPath: "/usr/bin:/usr/share/omarchy/bin"

  // A file other programs running as this user can write, read without
  // trusting it: a watcher that never loads the file says when it changed,
  // and head reads at most limit bytes of it, under a time limit, in a
  // process of its own. A file larger than limit is refused rather than
  // loaded into the shell, and a FIFO in its place costs one short-lived
  // process instead of a stuck read.
  component CappedFile: Item {
    id: capped
    property string path: ""
    property int limit: 65536
    signal loaded(string text)
    signal loadFailed()
    function reload() {
      // Setting the path again also starts watching a file whose folder did
      // not exist when it was first set, without loading it.
      watcher.path = ""
      watcher.path = capped.path
      if (capped.path === "") return
      reader.running = false
      reader.running = true
    }
    FileView {
      id: watcher
      path: capped.path
      watchChanges: true
      preload: false
      blockLoading: false
      printErrors: false
      onFileChanged: capped.reload()
    }
    Process {
      id: reader
      command: [ "/usr/bin/timeout", "-k", "1", "5", "/usr/bin/head", "-c", String(capped.limit + 1), "--", capped.path ]
      environment: ({ PATH: "/usr/bin" })
      stdout: StdioCollector {
        onStreamFinished: {
          var content = text
          // UTF-8 bytes, which is what limit counts.
          if (content === "" || unescape(encodeURIComponent(content)).length > capped.limit) capped.loadFailed()
          else capped.loaded(content)
        }
      }
    }
    Component.onCompleted: reload()
  }

  CappedFile {
    id: themeNameFile
    path: root.omarchyCurrent + "/theme.name"
    limit: 256
    onLoaded: (text) => {
      root.themeName = String(text || "").trim()
      themeColorsFile.reload()
    }
  }

  CappedFile {
    id: themeColorsFile
    path: root.omarchyCurrent + "/theme/colors.toml"
    onLoaded: (text) => root.readThemeColors(text)
  }

  readonly property string settingsPath: stateDir + "/settings.json"
  readonly property string statusPath: stateDir + "/status.json"
  // The running Kaizian theme. theme.name is rewritten in place; colors.toml
  // is replaced with the theme directory, so a name change reloads the colors.
  readonly property string omarchyCurrent: (Quickshell.env("XDG_STATE_HOME") !== ""
    ? Quickshell.env("XDG_STATE_HOME")
    : Quickshell.env("HOME") + "/.local/state") + "/omarchy/current"
  property string themeName: ""
  property var themeSwatches: []

  function readThemeColors(text) {
    var wanted = ["background", "dark_background", "foreground", "accent", "selection"]
    var found = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      var eq = line.indexOf("=")
      if (eq < 1) continue
      var key = line.slice(0, eq).trim()
      var raw = line.slice(eq + 1).trim().replace(/^["']|["']$/g, "")
      if (wanted.indexOf(key) !== -1 && /^#[0-9A-Fa-f]{6}$/.test(raw))
        found[key] = raw
    }
    var swatches = []
    for (var j = 0; j < wanted.length; j++) {
      if (found[wanted[j]]) swatches.push(found[wanted[j]])
    }
    root.themeSwatches = swatches
  }

  function themeStatus() {
    var name = String(root.themeName || "").replace(/[^A-Za-z0-9 _.-]/g, "").trim()
    if (!name) return ""
    return name.replace(/[-_.]+/g, " ").toUpperCase()
  }

  // hyprchroma, the service this panel drives, is part of Kaizian: installed
  // and enabled with the system, so there is nothing here to install, update
  // or start. Its files are read once the shell starts, so the bar icon counts
  // apps on the old theme without the panel being opened.
  Component.onCompleted: {
    root.reloadStateFiles()
    root.refreshStaleApps()
  }

  function toggleRestartMode() {
    root.setRestartMode(root.restartMode === "confirm" ? "off" : "confirm")
  }

  // The bar's urgent color and count. On unless this widget's shell.json entry
  // says otherwise, so an existing layout keeps the display it already had.
  // The panel's own list does not follow this: hiding the badge is not hiding
  // the applications.
  readonly property bool barAlert: setting("barAlert", true) !== false

  function setBarAlert(shown) {
    var next = shown === true
    if (next === root.barAlert) return
    var entry = { id: root.moduleName }
    var existing
    for (existing in root.settings) if (existing !== "id") entry[existing] = root.settings[existing]
    entry.barAlert = next
    root.settings = entry
    if (root.hostWidget && "settings" in root.hostWidget) root.hostWidget.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function toggleBarAlert() {
    root.setBarAlert(!root.barAlert)
  }

  // Every option, the service's state among them, is on Settings' own page:
  // Appearance > Theme Sync.
  function openSettingsPage() {
    root.close()
    Quickshell.execDetached(["kaizian-settings", "themesync"])
  }

  // Additional Apps: Thunderbird and Pear Desktop, in a drop-down under its
  // row on the main list. Its row has no switch of its own: it only opens this.
  property bool appsOpen: false
  // Icons: a view of its own, like Settings, opened from its row on the main
  // list: the switch, the folder color, the icon set and app covers.
  property bool iconsOpen: false
  readonly property bool mainShown: !root.guideOpen && !root.settingsOpen
                                    && !root.confirmRestartOpen && !root.iconsOpen

  // Applications with a window open that started before the palette was last
  // written, so they are still drawing the previous theme. Kept in the panel
  // rather than only in a notification: a notification is gone in seconds, and
  // this is a list you work through at your own pace.
  property var staleApps: []
  // How many windows each has open, since that is what there is to close. An
  // app missing from it -- a service older than the counts -- has one.
  property var staleWindows: ({})
  readonly property int staleWindowCount: {
    var counts = root.staleWindows
    var total = 0
    for (var i = 0; i < root.staleApps.length; i++) total += root.windowsOf(root.staleApps[i], counts)
    return total
  }

  function windowsOf(name, counts) {
    var count = (counts || root.staleWindows)[name]
    return (typeof count === "number" && count >= 1 && count <= 999 && count === Math.floor(count))
      ? count : 1
  }

  // The service keeps only letters, digits and " .+-_" in a name, but status.json
  // can be written by anything this account runs -- a Flatpak app granted
  // ~/.local/state among them -- so what is shown is checked again here, and
  // drawn as plain text: as rich text, an <img> in a planted name had the shell
  // fetch whatever address it gave.
  readonly property int staleListed: 256

  function validStaleName(name) {
    return typeof name === "string" && name.length > 0 && name.length <= 64
      && !/[\u0000-\u001f\u007f<>&]/.test(name)
  }

  function windowsPhrase(count) {
    return count === 1 ? "1 window" : count + " windows"
  }

  // The guide replaces the panel body rather than sitting inside it: the list
  // is as long as the user has windows open, and growing the panel by one row
  // per application would push the frameworks off the screen.
  property bool guideOpen: false
  // Settings is a view of its own, on "s" with a gear, apart from the list of
  // windows to close on "/": each is the whole panel body while showing.
  property bool settingsOpen: false

  // What happens once a theme change leaves applications on the old theme:
  // open the confirmation on its own ("confirm"), or nothing, leaving the
  // guide's Restart All as the way in ("off", the default -- restarting a
  // window is exactly the kind of thing an install or an update may not decide
  // on the user's behalf). There is no mode that restarts without asking: a
  // restart can lose unsaved work, and only the user can say it is safe.
  property string restartMode: "off"
  readonly property var restartModes: ["confirm", "off"]

  // The same confirmation the global hotkey opens, reachable with the panel
  // already open too -- there is no reason the one reachable from outside it
  // should be the only way in. Mutually exclusive with the guide: each is the
  // whole panel body while it is showing, the way the guide already is.
  property bool confirmRestartOpen: false
  // Ctrl+Enter both opens the confirmation from the list and confirms it, so
  // the confirmation ignores it until it has been on screen a moment: a
  // double press must not skip the list of what will close.
  property bool restartArmed: false
  onConfirmRestartOpenChanged: {
    root.restartArmed = false
    if (root.confirmRestartOpen) restartArmTimer.restart()
  }
  Timer {
    id: restartArmTimer
    interval: 600
    onTriggered: root.restartArmed = true
  }

  // However many are open, the panel stays a readable size and says how many
  // it did not name.
  readonly property int staleShown: 8

  property string activeTarget: ""

  // One list drives both the rows and the keyboard shortcuts, so the digit a
  // row shows is always the digit that toggles it.
  //
  // Digits rather than initials: PanelKeyCatcher already consumes h/j/k/l for
  // cursor movement and x for delete, so "k" cannot reach this panel to mean
  // KDE; and "q" reads as quit in almost every keyboard UI, which is a poor
  // thing to wire to a toggle that reverts the framework it switches off.
  // Qt and KDE is locked off where Kaizian themes Qt itself (4.6+), so it is
  // not shown at all there.
  readonly property var visibleFrameworks:
    allFrameworks.filter(function(entry) {
      return !(entry.target === "qt-kde" && root.omarchyThemesQt)
    })

  readonly property var allFrameworks: [
    { target: "gtk", label: "GTK and GNOME", icon: "󰍛" },
    { target: "qt-kde", label: "Qt and KDE", icon: "󰖯" },
    { target: "dark-reader", label: "Dark Reader", icon: "󰈈" },
    { target: "flatpak", label: "Flatpak apps", icon: "󰏗" },
    { target: "browsers", label: "Additional browsers", icon: "󰖟" },
    { target: "icons", label: "Icons", icon: "\uf07b", view: true },
    { target: "apps", label: "Additional Apps", icon: "󰀻", menu: true }
  ]

  // Under the Additional Apps row. Thunderbird is opt-in: it writes into mail
  // profiles. So is Vesktop: it writes into the user's own QuickCSS. Pear
  // stays on unless settings say otherwise.
  readonly property bool appsListShown: root.appsOpen
  readonly property var appFrameworks: [
    { target: "thunderbird", label: "Thunderbird", icon: "󰇮" },
    { target: "vesktop", label: "Vesktop (Discord)", icon: "󰙯" },
    { target: "pear", label: "Pear Desktop (YouTube Music)", icon: "󰎆" }
  ]

  // All non-locked frameworks default on so every framework is themed at install.
  // qtKde is null until settings record it; on Kaizian 4.6 it is locked off
  // whatever they record, see omarchyThemesQt.
  property var enabledTargets: ({
    gtk: true,
    qtKde: null,
    darkReader: true,
    pear: true,
    flatpak: true,
    browsers: true,
    thunderbird: true,
    vesktop: true,
    icons: true
  })

  function targetKey(target) {
    if (target === "qt-kde") return "qtKde"
    if (target === "dark-reader") return "darkReader"
    return target
  }

  function targetEnabled(target) {
    var key = targetKey(target)
    // Locked off where Kaizian themes Qt itself, whatever is recorded.
    if (key === "qtKde" && root.omarchyThemesQt) return false
    return enabledTargets[key] !== false
  }

  // Kaizian 4.6 themes Qt itself, through qtengine, so Qt/KDE here is locked
  // off and hidden. Decided the way the service decides it (omarchy_themes_qt
  // in bin/hyprchroma): Kaizian's omarchy-theme-set-qt is there. Assumed
  // until the check answers, so the row never flashes up.
  property bool omarchyThemesQt: true
  Process {
    id: omarchyQtProcess
    running: true
    command: [ "/usr/bin/bash", "-c",
      "[[ -e /usr/share/omarchy/bin/omarchy-theme-set-qt ]] || "
      + "[[ ${OMARCHY_PATH:-} == /* && -e $OMARCHY_PATH/bin/omarchy-theme-set-qt ]]" ]
    environment: ({ PATH: root.trustedPath })
    onExited: function(code) { root.omarchyThemesQt = code === 0 }
  }

  function setTargetEnabled(target, enabled) {
    if (refreshProcess.running) return
    // The bar's toggleQtKde included: the service refuses it there anyway.
    if (target === "qt-kde" && root.omarchyThemesQt) return
    var key = targetKey(target)
    var next = {
      gtk: enabledTargets.gtk !== false,
      qtKde: root.targetEnabled("qt-kde"),
      darkReader: enabledTargets.darkReader !== false,
      pear: enabledTargets.pear !== false,
      flatpak: enabledTargets.flatpak !== false,
      browsers: enabledTargets.browsers !== false,
      thunderbird: enabledTargets.thunderbird !== false,
      vesktop: enabledTargets.vesktop !== false,
      icons: enabledTargets.icons !== false
    }
    next[key] = enabled
    enabledTargets = next
    activeTarget = target
    refreshProcess.command = [
      "/usr/bin/hyprchroma",
      "--target=" + target,
      "--set-enabled=" + (enabled ? "true" : "false"),
      "--notify"
    ]
    refreshProcess.running = true
  }

  function refresh(target) {
    if (refreshProcess.running) return
    activeTarget = target
    refreshProcess.command = [
      "/usr/bin/hyprchroma",
      "--target=" + target,
      "--force",
      "--notify"
    ]
    refreshProcess.running = true
  }

  // A write of its own, not a sync -- modeProcess rather than refreshProcess,
  // so choosing a mode is never blocked behind, or seen to be, a sync already
  // running, and setting it does not show as "Synchronizing all...".
  function setRestartMode(mode) {
    if (restartModes.indexOf(mode) === -1 || modeProcess.running) return
    modeProcess.command = [ "/usr/bin/hyprchroma", "--restart-mode=" + mode ]
    modeProcess.running = true
  }

  Process {
    id: modeProcess
    environment: ({ PATH: root.trustedPath })
    onExited: settingsFile.reload()
  }

  // ---- Icons -------------------------------------------------------------
  // What the Icons view shows comes from the service's icons/status.json,
  // rewritten after every folder recolor and around every apply, so a theme
  // change repaints this without polling. Anything in it is drawn as plain
  // text and every color is checked before it is used.
  property var iconStatus: ({})
  property string iconsError: ""
  readonly property bool iconsBusy: iconsProcess.running || iconStatus.applying === true
    || (refreshProcess.running && (root.activeTarget === "icons" || root.activeTarget === "all"))
  readonly property string folderMode: ["background", "accent", "border", "yaru"].indexOf(String(iconStatus.mode)) !== -1
    ? String(iconStatus.mode) : "accent"
  readonly property string iconSet: ["yaru", "adwaita", "whitesur"].indexOf(String(iconStatus.icon_set)) !== -1
    ? String(iconStatus.icon_set) : "reversal"
  readonly property var iconSetLabels: ({ reversal: "Reversal", yaru: "Yaru", adwaita: "Adwaita", whitesur: "WhiteSur" })
  readonly property bool iconCovers: iconStatus.covers !== false
  readonly property bool coversApply: root.iconSet === "reversal"
  readonly property var folderModes: [
    { id: "background", label: "Sidebar highlight", key: "1" },
    { id: "accent", label: "Accent", key: "2" },
    { id: "border", label: "Window border", key: "3" },
    { id: "yaru", label: "Theme's Yaru color", key: "4" }
  ]
  // The theme's Yaru color only for a theme that names one: Kaizian's own
  // themes stopped doing so in 4.6, and there it would be the accent again.
  readonly property var folderModesHere: root.folderModes.filter(function(mode) {
    var info = (root.iconStatus.modes || {})[mode.id] || {}
    return info.available !== false
  })
  function folderModeHere(id) {
    return root.folderModesHere.some(function(mode) { return mode.id === id })
  }
  // Its row's number on the main list, which also takes the view back.
  readonly property int iconsRowNumber: {
    for (var i = 0; i < root.visibleFrameworks.length; i++)
      if (root.visibleFrameworks[i].view === true) return i + 1
    return 0
  }

  function validHex(value) { return /^#[0-9a-fA-F]{6}$/.test(String(value || "")) }
  function folderFace() {
    return root.validHex(root.iconStatus.face) ? root.iconStatus.face
      : (root.bar ? root.bar.foreground : Commons.Color.popups.text)
  }
  function setInstalled(name) {
    var sets = root.iconStatus.sets || {}
    return !!(sets[name] && sets[name].installed === true)
  }

  function openIcons() {
    root.guideOpen = false
    root.settingsOpen = false
    root.appsOpen = false
    root.iconsOpen = true
    iconsStatusProcess.running = true
  }

  function runIcons(args) {
    if (iconsProcess.running) return
    root.iconsError = ""
    iconsProcess.command = [ "/usr/bin/hyprchroma", "icons" ].concat(args)
    iconsProcess.running = true
  }

  function setFolderMode(mode) { if (mode !== root.folderMode) root.runIcons(["folders", mode]) }
  function nextFolderMode() { root.runIcons(["folders", "next"]) }
  // Every set ships with Kaizian; one that is missing anyway is not chosen.
  function setIconSet(name) {
    if (name !== root.iconSet && root.setInstalled(name)) root.runIcons(["set", name])
  }
  readonly property bool iconStatusKnown: root.iconStatus.sets !== undefined

  // Plates are Reversal's shape; with Yaru or Adwaita every app keeps its own icon.
  function toggleCovers() {
    if (root.coversApply) root.runIcons(["covers", root.iconCovers ? "off" : "on"])
  }
  function reapplyIcons() { if (root.targetEnabled("icons")) root.runIcons(["apply"]) }

  Process {
    id: iconsProcess
    environment: ({ PATH: root.trustedPath })
    stderr: StdioCollector {
      id: iconsStderr
      waitForEnd: true
    }
    onExited: function(code) {
      var lines = String(iconsStderr.text || "").trim().split("\n")
      root.iconsError = code === 0 ? "" : lines[lines.length - 1].replace(/^Hyprchroma: /, "").slice(0, 160)
      iconsStatusProcess.running = true
      root.refreshStaleApps()
    }
  }

  Process {
    id: iconsStatusProcess
    command: [ "/usr/bin/hyprchroma", "icons", "status" ]
    environment: ({ PATH: root.trustedPath })
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.readIconStatus(text)
    }
  }

  function readIconStatus(raw) {
    try {
      var data = JSON.parse(String(raw || ""))
      if (data && typeof data === "object" && !Array.isArray(data) && data.mode)
        root.iconStatus = data
    } catch (error) {
      // A partial write; the next change notice brings the whole file.
    }
  }

  CappedFile {
    id: iconsStatusFile
    path: root.stateDir + "/icons/status.json"
    onLoadFailed: root.iconStatusLoaded = false
    onLoaded: (text) => { root.iconStatusLoaded = true; root.readIconStatus(text) }
  }

  function iconsCoversText() {
    var last = root.iconStatus.last_apply || {}
    if (last.clip === undefined) return "not applied yet"
    var drawn = (last.clip || 0) + (last.plate || 0) + (last.plain || 0)
    if (root.iconSet !== "reversal") return drawn + " as " + root.iconSetLabels[root.iconSet] + " or the app's own"
    if (!root.iconCovers) return (last.plain || 0) + " drawn as they are"
    return drawn + " (" + (last.plate || 0) + " on a plate, " + (last.clip || 0) + " clipped)"
  }

  function iconsAppliedText() {
    var last = root.iconStatus.last_apply || {}
    if (!root.targetEnabled("icons")) return "off"
    if (!last.applied_at) return "never"
    var seconds = Math.max(0, Math.round(Date.now() / 1000 - last.applied_at))
    if (seconds < 60) return "just now"
    if (seconds < 3600) return Math.round(seconds / 60) + " min ago"
    if (seconds < 86400) return Math.round(seconds / 3600) + " h ago"
    return Math.round(seconds / 86400) + " d ago"
  }

  // Closes and relaunches every application the guide lists, the one
  // mechanism behind the guide's own button, the confirmation popup's "yes",
  // and (from the service's side, on its own) restartMode=force. Always
  // --notify: whichever of those called it, this is the only report of an
  // action that just happened out of sight.
  function runRestart() {
    if (restartProcess.running) return
    restartProcess.running = true
    // Out of the way of what is about to close and reopen: the restart runs
    // on without the panel, and reports through its notification.
    root.guideOpen = false
    root.settingsOpen = false
    root.appsOpen = false
    root.iconsOpen = false
    root.close()
  }

  // What the popup's "yes" does: close it, then restart, in that order, so a
  // restart that takes a moment is not shown behind a popup still claiming to
  // be asking.
  function confirmRestart() {
    if (!root.confirmRestartOpen || !root.restartArmed || root.staleWindowCount === 0) return
    root.confirmRestartOpen = false
    root.runRestart()
  }

  // Every way to a restart leads here first -- the guide's Restart All, its
  // Ctrl+Enter, the global hotkey and Confirm mode alike -- so nothing restarts
  // without the user having seen what will close and what it can cost.
  function openRestartConfirm() {
    root.refreshStaleApps()
    root.guideOpen = false
    root.settingsOpen = false
    root.appsOpen = false
    root.iconsOpen = false
    root.confirmRestartOpen = true
  }

  Process {
    id: restartProcess
    command: [ "/usr/bin/hyprchroma", "restart-stale", "--notify" ]
    environment: ({ PATH: root.trustedPath })
    onExited: root.refreshStaleApps()
  }

  // Dismiss: leave the applications on the previous theme and stop counting
  // them -- on the bar and here -- until the next theme change lists whatever
  // it leaves behind. Nothing is closed or restarted. The list empties at
  // once; the service's own record follows, and is read back when it has.
  // Like a restart, it is the end of the matter, so the panel closes rather
  // than going back to its main view.
  function dismissStale() {
    if (dismissProcess.running || root.staleWindowCount === 0) return
    root.staleApps = []
    root.staleWindows = ({})
    root.confirmRestartOpen = false
    root.guideOpen = false
    root.settingsOpen = false
    root.appsOpen = false
    root.iconsOpen = false
    dismissProcess.running = true
    root.close()
  }

  Process {
    id: dismissProcess
    command: [ "/usr/bin/hyprchroma", "dismiss-stale" ]
    environment: ({ PATH: root.trustedPath })
    onExited: root.refreshStaleApps()
  }

  // "r" matches the convention PanelKeyCatcher documents for refresh; the
  // digits match each row's position, which the row displays.
  function handleKey(text) {
    var key = (text || "").toLowerCase()
    // The confirmation takes no single key as a yes -- only Ctrl+Enter (the
    // Shortcut beside it), so a stray keypress can never close the user's
    // applications. Its one key is "d", Dismiss, which closes nothing; every
    // other key is ignored while it is up.
    if (root.confirmRestartOpen) {
      if (key === "d") root.dismissStale()
      return
    }
    // "/" rather than "?" so no shift is needed, and rather than "h" because
    // PanelKeyCatcher consumes h/j/k/l before a panel sees them -- the same
    // reason the framework rows are numbered.
    if (key === "/") {
      root.settingsOpen = false
      root.appsOpen = false
      root.iconsOpen = false
      root.guideOpen = !root.guideOpen
      if (root.guideOpen) root.refreshStaleApps()
      return
    }
    if (key === "s") {
      root.guideOpen = false
      root.appsOpen = false
      root.iconsOpen = false
      root.settingsOpen = !root.settingsOpen
      return
    }
    // While the guide is up, its keys are Ctrl+Enter (the Shortcut), which
    // opens the confirmation, and "d", Dismiss; other letters and digits do
    // nothing there.
    if (root.guideOpen) {
      if (key === "d") root.dismissStale()
      return
    }
    // Settings: c flips the restart mode, b the bar alert, o opens every
    // option in Kaizian's Settings.
    if (root.settingsOpen) {
      if (key === "c") { root.toggleRestartMode(); return }
      if (key === "b") { root.toggleBarAlert(); return }
      if (key === "o") { root.openSettingsPage(); return }
      return
    }
    // Icons: i switches it, 1-4 pick where folders take their color, r, y and
    // d and w the icon set, c covers, a applies again; its own row's number
    // goes back.
    if (root.iconsOpen) {
      if (key === "i") { root.setTargetEnabled("icons", !root.targetEnabled("icons")); return }
      if (key === "1") { root.setFolderMode("background"); return }
      if (key === "2") { root.setFolderMode("accent"); return }
      if (key === "3") { root.setFolderMode("border"); return }
      if (key === "4") { if (root.folderModeHere("yaru")) root.setFolderMode("yaru"); return }
      if (key === "r") { root.setIconSet("reversal"); return }
      if (key === "y") { root.setIconSet("yaru"); return }
      if (key === "d") { root.setIconSet("adwaita"); return }
      if (key === "w") { root.setIconSet("whitesur"); return }
      if (key === "c") { root.toggleCovers(); return }
      if (key === "a") { root.reapplyIcons(); return }
      if (key === String(root.iconsRowNumber)) { root.iconsOpen = false; return }
      return
    }
    if (key === "r") {
      root.refresh("all")
      return
    }
    var index = parseInt(key, 10) - 1
    if (index >= 0 && index < root.visibleFrameworks.length) {
      var entry = root.visibleFrameworks[index]
      if (entry.menu === true) root.appsOpen = !root.appsOpen
      else if (entry.view === true) root.openIcons()
      else root.setTargetEnabled(entry.target, !root.targetEnabled(entry.target))
    } else if (root.appsListShown) {
      // The drop-down's rows are numbered on from the list above them, and
      // those keys do nothing while it is closed.
      var appIndex = index - root.visibleFrameworks.length
      if (appIndex >= 0 && appIndex < root.appFrameworks.length) {
        var appTarget = root.appFrameworks[appIndex].target
        root.setTargetEnabled(appTarget, !root.targetEnabled(appTarget))
      }
    }
  }

  function refreshStaleApps() {
    if (!staleProcess.running) staleProcess.running = true
  }

  // One app per line, "Vivaldi (2 windows)" where it has more than one.
  function applyStaleApps(output) {
    var names = []
    var counts = {}
    var lines = (output || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      if (line === "") continue
      var match = /^(.*\S) \(([0-9]+) windows\)$/.exec(line)
      var name = match ? match[1] : line
      if (!root.validStaleName(name) || names.length >= root.staleListed) continue
      names.push(name)
      counts[name] = match ? parseInt(match[2], 10) : 1
    }
    root.staleWindows = counts
    root.staleApps = names
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  Process {
    id: refreshProcess
    environment: ({ PATH: root.trustedPath })
    onExited: function() {
      root.activeTarget = ""
      settingsFile.reload()
      root.refreshStaleApps()
    }
  }

  // Measured against the last recorded sync rather than the last theme switch:
  // the question this answers is "did this application start before the palette
  // it is drawing was written", which a toggle changes just as a theme does.
  Process {
    id: staleProcess
    command: [ "/usr/bin/hyprchroma", "stale-apps" ]
    environment: ({ PATH: root.trustedPath })
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStaleApps(text)
    }
  }

  onOpenedChanged: {
    if (root.opened) {
      root.reloadStateFiles()
      iconsStatusProcess.running = true
    } else {
      root.iconsOpen = false
    }
  }

  CappedFile {
    id: settingsFile
    path: root.settingsPath
    onLoaded: (text) => {
      root.settingsLoaded = true
      try {
        var parsed = JSON.parse(text)
        var frameworks = parsed.frameworks || {}
        root.enabledTargets = {
          gtk: frameworks.gtk !== false,
          qtKde: frameworks.qtKde === undefined || frameworks.qtKde === null ? null : frameworks.qtKde !== false,
          darkReader: frameworks.darkReader !== false,
          pear: frameworks.pear !== false,
          flatpak: frameworks.flatpak !== false,
          browsers: frameworks.browsers !== false,
          thunderbird: frameworks.thunderbird !== false,
          vesktop: frameworks.vesktop !== false,
          icons: frameworks.icons !== false
        }
        // "force", from before it was removed, now means the confirmation.
        var mode = parsed.restartMode === "force" ? "confirm" : parsed.restartMode
        root.restartMode = root.restartModes.indexOf(mode) !== -1 ? mode : "off"
      } catch (error) {
        root.enabledTargets = { gtk: true, qtKde: null, darkReader: true, pear: true, flatpak: true, browsers: true, thunderbird: true, vesktop: true, icons: true }
        root.restartMode = "off"
      }
    }
    onLoadFailed: {
      root.settingsLoaded = false
      root.enabledTargets = { gtk: true, qtKde: null, darkReader: true, pear: true, flatpak: true, browsers: true, thunderbird: true, vesktop: true, icons: true }
      root.restartMode = "off"
    }
  }

  // The applications still showing the previous theme, as the service keeps
  // them: after each sync, and each time a window opens or closes. Watched
  // rather than asked for, so the bar icon's count follows an application
  // being closed without anything here polling.
  // At most 256 KiB: the list is capped at staleListed names of at most 64
  // characters, with a count each, so a real file is a small fraction of it.
  CappedFile {
    id: statusFile
    path: root.statusPath
    limit: 262144
    onLoadFailed: root.statusLoaded = false
    onLoaded: (text) => {
      root.statusLoaded = true
      try {
        var status = JSON.parse(text)
        var names = status.staleApps
        if (Array.isArray(names)) {
          var counts = status.staleWindows
          root.staleWindows = (counts && typeof counts === "object" && !Array.isArray(counts)) ? counts : ({})
          root.staleApps = names.filter(root.validStaleName).slice(0, root.staleListed)
        }
      } catch (error) {
        // A partly written or foreign file: keep the last list rather than
        // flicker the count to zero.
      }
    }
  }

  // A file whose folder does not exist yet is never watched: the folder is
  // made later -- by the service's first sync -- and the file appears without
  // a word. Measured on Quickshell: a
  // missing file in an existing folder is noticed when it is created; one in
  // a missing folder is not, until its watcher's path is set again, which
  // CappedFile.reload() does, after which changes are watched as usual. So
  // while the service is here and a file has not loaded, it is asked again
  // every two seconds; once all have, this stops.
  property bool settingsLoaded: false
  property bool statusLoaded: false
  property bool iconStatusLoaded: false
  function reloadStateFiles() {
    if (!root.settingsLoaded) settingsFile.reload()
    if (!root.statusLoaded) statusFile.reload()
    if (!root.iconStatusLoaded && root.targetEnabled("icons")) iconsStatusFile.reload()
  }
  Timer {
    id: stateFileRetry
    interval: 2000
    repeat: true
    running: (!root.settingsLoaded || !root.statusLoaded
          || (!root.iconStatusLoaded && root.targetEnabled("icons")))
    onTriggered: root.reloadStateFiles()
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    // Wide enough for the settings rows to stay one line: "Restart apps at
    // theme change" is the longest, beside its icon, key and switch.
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      // Escape leaves the nearest view first -- the popup, then the guide --
      // so it never strands the user on one they cannot back out of.
      onCloseRequested: {
        if (root.confirmRestartOpen) root.confirmRestartOpen = false
        else if (root.guideOpen) root.guideOpen = false
        else if (root.settingsOpen) root.settingsOpen = false
        else if (root.iconsOpen) root.iconsOpen = false
        else if (root.appsOpen) root.appsOpen = false
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) { root.handleKey(text) }
      // Restart All is always Ctrl+Enter: from the list it opens the
      // confirmation, and there it confirms -- a combination, so it cannot be
      // pressed by accident. PanelKeyCatcher reports Enter the same with or
      // without Ctrl held, so this is a Shortcut, which Qt matches before key
      // handling. No auto-repeat, so holding it cannot run both steps.
      Shortcut {
        sequences: ["Ctrl+Return", "Ctrl+Enter"]
        autoRepeat: false
        enabled: (root.confirmRestartOpen || root.guideOpen) && root.staleWindowCount > 0
        onActivated: root.confirmRestartOpen ? root.confirmRestart() : root.openRestartConfirm()
      }

      Column {
        id: content
        width: parent.width
        spacing: Style.space(4)

        // Main view matches the fan panel's header: a large mark, a bold
        // title, and a small tracked line under it. Other views keep a title
        // only. Settings and Help stay at the right of the main header.
        Item {
          id: header
          readonly property bool hero: root.mainShown
          width: content.width
          height: header.hero
                  ? Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)
                  : Math.max(heading.implicitHeight, headerIcons.visible ? headerIcons.implicitHeight : 0)

          Text {
            id: heroIcon
            visible: header.hero
            text: "\udb80\udfd8"
            textFormat: Text.PlainText
            color: root.bar ? root.bar.foreground : Commons.Color.popups.text
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            visible: header.hero
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: headerIcons.visible ? headerIcons.left : parent.right
            anchors.rightMargin: headerIcons.visible ? Style.space(8) : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "Theme Sync"
              textFormat: Text.PlainText
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              visible: root.themeStatus() !== ""
              text: root.themeStatus()
              textFormat: Text.PlainText
              color: root.bar ? Qt.darker(root.bar.foreground, 1.4) : Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }

            Row {
              id: swatchRow
              spacing: Style.space(4)
              visible: root.themeSwatches.length > 0
              // Fade in on each open. Cleared on close, so the next open does
              // not flash the cells that were already showing.
              property bool reveal: root.opened && header.hero
              onRevealChanged: {
                for (var i = 0; i < swatchRepeater.count; i++) {
                  var cell = swatchRepeater.itemAt(i)
                  if (!cell) continue
                  if (reveal) cell.playReveal()
                  else cell.hideSwatch()
                }
              }
              Repeater {
                id: swatchRepeater
                model: root.themeSwatches
                Rectangle {
                  id: swatch
                  required property string modelData
                  required property int index
                  function playReveal() {
                    opacity = 0
                    revealAnim.restart()
                  }
                  function hideSwatch() {
                    revealAnim.stop()
                    opacity = 0
                  }
                  Component.onCompleted: if (swatchRow.reveal) playReveal()
                  width: Style.space(16)
                  height: Style.space(8)
                  radius: Style.space(2)
                  color: modelData
                  opacity: 0
                  border.width: 1
                  border.color: Qt.rgba(root.bar ? root.bar.foreground.r : 1,
                                        root.bar ? root.bar.foreground.g : 1,
                                        root.bar ? root.bar.foreground.b : 1, 0.28)

                  SequentialAnimation {
                    id: revealAnim
                    PauseAnimation { duration: swatch.index * 120 }
                    NumberAnimation {
                      target: swatch
                      property: "opacity"
                      from: 0
                      to: 1
                      duration: 280
                      easing.type: Easing.OutCubic
                    }
                  }
                }
              }
            }
          }

          Text {
            id: heading
            visible: !header.hero
            text: root.confirmRestartOpen
              ? (root.staleWindowCount > 0 ? "Save your work first" : "Nothing to restart")
                : root.settingsOpen
                ? "Settings"
                : root.iconsOpen
                ? "Icons"
                : root.guideOpen
                  ? (root.staleWindowCount > 0 ? root.windowsPhrase(root.staleWindowCount) + " to close"
                                              : "Nothing to close")
                  : ""
            color: root.bar ? root.bar.foreground : Commons.Color.popups.text
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
          }

          Row {
            id: headerIcons
            visible: header.hero
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: Style.space(2)

            Button {
              iconText: "\udb81\udc93"
              tooltipText: "Settings  (s)"
              foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
              onClicked: root.settingsOpen = true
            }

          }
        }

        // The same confirmation the global hotkey opens -- bound to a key of
        // the user's own choosing in bindings.lua, matching every other
        // hotkey this plugin exposes -- so it works whether the panel was
        // already open or not. Its own small view rather than a dialog of its
        // own kind: the panel is already the one popup this plugin shows.
        Column {
          id: confirmRestart
          visible: root.confirmRestartOpen
          width: content.width
          spacing: Style.space(6)

          Text {
            width: confirmRestart.width
            text: root.staleWindowCount > 0
              ? "These will be closed and reopened on the new theme:"
              : "Nothing is showing the previous theme."
            color: root.bar ? root.bar.foreground : Commons.Color.popups.text
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          // Exactly what will close, by application and window count -- the
          // same list the guide shows, so nothing closes unnamed.
          Repeater {
            model: root.confirmRestartOpen ? root.staleApps : []
            delegate: Text {
              required property var modelData
              width: confirmRestart.width
              text: "\u2022 " + modelData + " \u2014 " + root.windowsPhrase(root.windowsOf(modelData))
              textFormat: Text.PlainText
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          // The risks, stated plainly rather than played down: nothing here
          // can promise an application will ask before discarding work.
          Text {
            visible: root.staleWindowCount > 0
            width: confirmRestart.width
            topPadding: Style.space(4)
            text: "\u2022 Unsaved work may be lost\n"
              + "\u2022 Save prompts are up to each app\n"
              + "\u2022 Multi-window apps close without asking"
            color: root.bar ? root.bar.urgent : Commons.Color.urgent
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.WordWrap
          }

          Button {
            visible: root.staleWindowCount > 0
            width: confirmRestart.width
            text: "Restart  (Ctrl+Enter)"
            iconText: "\udb81\udf09"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.confirmRestart()
          }

          Button {
            visible: root.staleWindowCount > 0
            width: confirmRestart.width
            text: "Dismiss  (d)"
            iconText: "\udb80\udd56"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.dismissStale()
          }

          Button {
            width: confirmRestart.width
            text: "Cancel  (Esc)"
            iconText: "󰌍"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.confirmRestartOpen = false
          }
        }

        Column {
          id: guide
          visible: root.guideOpen && !root.confirmRestartOpen
          width: content.width
          spacing: Style.space(6)

          // The heading already says what the list is, so nothing is said twice.
          // Only the empty case needs a word, because an empty list says nothing.
          Text {
            visible: root.staleApps.length === 0
            width: guide.width
            text: "Nothing to close."
            color: Commons.Color.muted
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
          }

          Repeater {
            model: root.staleApps.slice(0, root.staleShown)

            // Each app with how many of its windows are open, spelled out so it
            // is not taken for a key like the numbers beside the frameworks.
            delegate: Item {
              id: staleRow
              required property string modelData
              width: guide.width
              height: Math.max(staleName.implicitHeight, staleRowWindows.implicitHeight)

              Text {
                id: staleName
                text: "\u2022  " + staleRow.modelData
                textFormat: Text.PlainText
                color: root.bar ? root.bar.foreground : Commons.Color.popups.text
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                anchors.left: parent.left
                anchors.right: staleRowWindows.left
                anchors.rightMargin: Style.space(10)
                elide: Text.ElideRight
              }

              Text {
                id: staleRowWindows
                text: root.windowsPhrase(root.windowsOf(staleRow.modelData))
                // The name's color, dimmed: Commons.Color.muted all but vanishes on some
                // themes' panels, and this is a count to read, not a hint.
                color: root.bar ? root.bar.foreground : Commons.Color.popups.text
                opacity: 0.7
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                anchors.right: parent.right
              }
            }
          }

          Text {
            visible: root.staleApps.length > root.staleShown
            width: guide.width
            text: "and " + (root.staleApps.length - root.staleShown) + " more"
            color: Commons.Color.muted
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
          }

          // Both toggles live here rather than beside the framework list: this
          // is the one place that already talks about applications left on
          // the previous theme, and the only place the user ever sees them.
          PanelSeparator {
            visible: root.staleApps.length > 0
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
          }

          // Present in every mode, not only "off": restartMode decides what
          // happens on its own, never whether this still works by hand.
          Button {
            visible: root.staleWindowCount > 0
            width: guide.width
            text: "Restart All\u2026  (Ctrl+Enter)"
            iconText: "\udb81\udf09"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.openRestartConfirm()
          }

          // Leave them as they are: they stop being counted until the next
          // theme change, and nothing closes.
          Button {
            visible: root.staleWindowCount > 0
            width: guide.width
            text: "Dismiss  (d)"
            iconText: "\udb80\udd56"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.dismissStale()
          }

          Button {
            width: guide.width
            text: "Back  (/)"
            iconText: "\udb80\udf0d"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.guideOpen = false
          }
        }

        // Settings: the restart switch and the bar alert, and the way to every
        // other option in Kaizian's Settings. Its own view, on "s", so the list of windows to close on "/"
        // stays just that.
        Column {
          id: settings
          visible: root.settingsOpen && !root.confirmRestartOpen
          width: content.width
          spacing: Style.space(6)

          // Settings, drawn like the framework rows in the panel itself --
          // icon, label, the key that flips it, a switch -- so it reads as the
          // same kind of thing rather than a page of buttons and prose.

          Item {
            width: settings.width
            height: Math.max(Style.spacing.controlHeight, askLabel.implicitHeight)

            Text {
              id: askIcon
              text: "\udb81\udf09"
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              id: askLabel
              text: "Restart apps at theme change"
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: askIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: askKey.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
            }

            Text {
              id: askKey
              text: "c"
              color: Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              anchors.right: askSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: askSwitch
              checked: root.restartMode === "confirm"
              busy: modeProcess.running
              foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onToggled: root.toggleRestartMode()
            }
          }

          Item {
            width: settings.width
            height: Math.max(Style.spacing.controlHeight, barAlertLabel.implicitHeight)

            Text {
              id: barAlertIcon
              text: "\udb80\udfd8"
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              id: barAlertLabel
              text: "Show alerts on the bar"
              elide: Text.ElideRight
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: barAlertIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: barAlertKey.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              id: barAlertKey
              text: "b"
              color: Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              anchors.right: barAlertSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: barAlertSwitch
              checked: root.barAlert
              foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onToggled: root.toggleBarAlert()
            }
          }

          PanelSeparator {
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
          }

          Button {
            width: settings.width
            text: "All options in Settings  (o)"
            iconText: "\udb81\udc93"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.openSettingsPage()
          }

          Button {
            width: settings.width
            text: "Back  (s)"
            iconText: "\udb80\udf0d"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.settingsOpen = false
          }
        }

        // Icons: the framework's switch, then where folders take their color,
        // the icon set, and app covers. Choices made while it is off are kept
        // and applied once it is switched on.
        Column {
          id: iconsView
          visible: root.iconsOpen && !root.confirmRestartOpen
          width: content.width
          spacing: Style.space(4)

          Item {
            width: iconsView.width
            height: Math.max(Style.spacing.controlHeight, iconsSwitchLabel.implicitHeight)

            Text {
              id: iconsSwitchIcon
              text: ""
              color: root.targetEnabled("icons") ? root.folderFace() : Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              Behavior on color { ColorAnimation { duration: 220 } }
            }

            Text {
              id: iconsSwitchLabel
              text: "Icons follow the theme"
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: iconsSwitchIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: iconsSwitchKey.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
            }

            Text {
              id: iconsSwitchKey
              text: "i"
              color: Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              anchors.right: iconsSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: iconsSwitch
              checked: root.targetEnabled("icons")
              busy: refreshProcess.running && root.activeTarget === "icons"
              foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onToggled: root.setTargetEnabled("icons", !checked)
            }
          }

          Text {
            width: iconsView.width
            text: refreshProcess.running && root.activeTarget === "icons"
              ? (root.targetEnabled("icons") ? "Applying icons..." : "Restoring each theme's own icons...")
              : root.targetEnabled("icons")
                ? "Every Kaizian theme uses these; a theme change recolors them."
                : "Off: each theme keeps its own icons. Choices below apply once on."
            textFormat: Text.PlainText
            color: Commons.Color.muted
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Item { width: iconsView.width; height: Style.space(4) }

          PanelSectionHeader {
            text: "Folder color"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          }

          Repeater {
            model: root.folderModesHere
            delegate: Item {
              id: modeRow
              required property var modelData
              readonly property bool selected: root.folderMode === modelData.id
              readonly property var info: (root.iconStatus.modes || {})[modelData.id] || {}
              readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.popups.text
              width: iconsView.width
              height: Style.spacing.controlHeight

              Rectangle {
                anchors.fill: parent
                radius: Style.cornerRadius
                color: Qt.rgba(modeRow.fg.r, modeRow.fg.g, modeRow.fg.b,
                               modeRow.selected ? 0.10 : (modeMouse.containsMouse ? 0.05 : 0))
              }

              Rectangle {
                id: modeSwatch
                width: Style.space(18)
                height: Style.space(14)
                radius: Math.min(Style.cornerRadius, Style.space(3))
                color: root.validHex(modeRow.info.face) ? modeRow.info.face : "transparent"
                border.width: 1
                border.color: Qt.rgba(modeRow.fg.r, modeRow.fg.g, modeRow.fg.b, 0.28)
                anchors.left: parent.left
                anchors.leftMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                text: modeRow.modelData.label
                textFormat: Text.PlainText
                color: modeRow.fg
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.body
                font.bold: modeRow.selected
                anchors.left: modeSwatch.right
                anchors.leftMargin: Style.space(10)
                anchors.right: modeHex.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
              }

              Text {
                id: modeHex
                text: root.validHex(modeRow.info.face) ? modeRow.info.face : ""
                textFormat: Text.PlainText
                color: Commons.Color.muted
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                anchors.right: modeKey.left
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: modeKey
                text: modeRow.selected ? "" : modeRow.modelData.key
                textFormat: Text.PlainText
                color: modeRow.selected ? modeRow.fg : Commons.Color.muted
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                width: Style.space(12)
                horizontalAlignment: Text.AlignHCenter
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
              }

              MouseArea {
                id: modeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setFolderMode(modeRow.modelData.id)
              }
            }
          }

          Item { width: iconsView.width; height: Style.space(6) }

          PanelSectionHeader {
            text: "Icon set  (r / y / d / w)"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          }

          ButtonGroup {
            width: iconsView.width
            value: root.iconSet
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            focusable: false
            options: [
              { value: "reversal", label: "Reversal" + (root.setInstalled("reversal") ? "" : " (not installed)"),
                tooltip: root.setInstalled("reversal") ? "" : "Not installed: Kaizian ships it; press r to switch to it once it is back" },
              { value: "yaru", label: "Yaru" + (root.setInstalled("yaru") ? "" : " (not installed)"),
                tooltip: root.setInstalled("yaru") ? "" : "Not installed: Kaizian ships it (yaru-theme-icon)" },
              { value: "adwaita", label: "Adwaita" + (root.setInstalled("adwaita") ? "" : " (missing)"),
                tooltip: root.setInstalled("adwaita") ? "" : "Not installed: Kaizian ships it (adwaita-icon-theme)" },
              { value: "whitesur", label: "WhiteSur" + (root.setInstalled("whitesur") ? "" : " (not installed)"),
                tooltip: root.setInstalled("whitesur") ? "" : "Not installed: Kaizian ships it" }
            ]
            onChanged: function(value) { root.setIconSet(value) }
          }

          Item { width: iconsView.width; height: Style.space(2) }

          Item {
            width: iconsView.width
            height: Math.max(Style.spacing.controlHeight, coversLabel.implicitHeight)
            opacity: root.coversApply ? 1 : 0.45

            Text {
              id: coversIcon
              text: "󰁝"
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              id: coversLabel
              text: root.coversApply ? "Cover missing app icons" : "Covers: Reversal only"
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: coversIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: coversKey.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
            }

            Text {
              id: coversKey
              text: "c"
              color: Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              anchors.right: coversSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: coversSwitch
              checked: root.iconCovers && root.coversApply
              interactive: root.coversApply
              busy: root.iconsBusy
              foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onToggled: root.toggleCovers()
            }
          }

          Item { width: iconsView.width; height: Style.space(4) }
          PanelSeparator { foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text }
          Item { width: iconsView.width; height: Style.space(4) }

          Repeater {
            model: [
              { label: "Inherits", value: root.targetEnabled("icons") ? String(root.iconStatus.base || "") : "off" },
              { label: "Folder source", value: root.validHex(root.iconStatus.source) ? root.iconStatus.source : "" },
              { label: "App covers", value: root.iconsCoversText() },
              { label: "Last applied", value: root.iconsAppliedText() }
            ]
            delegate: Item {
              id: iconFact
              required property var modelData
              width: iconsView.width
              height: Math.max(iconFactLabel.implicitHeight, iconFactValue.implicitHeight) + Style.space(2)

              Text {
                id: iconFactLabel
                text: iconFact.modelData.label
                color: Commons.Color.muted
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: iconFactValue
                text: iconFact.modelData.value
                textFormat: Text.PlainText
                color: root.bar ? root.bar.foreground : Commons.Color.popups.text
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                horizontalAlignment: Text.AlignRight
                anchors.left: iconFactLabel.right
                anchors.leftMargin: Style.space(10)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideLeft
              }
            }
          }

          Text {
            readonly property string problem: root.iconsError !== "" ? root.iconsError
              : (root.targetEnabled("icons") ? String(root.iconStatus.error || "").slice(0, 160) : "")
            visible: root.iconsBusy || problem !== ""
            width: iconsView.width
            topPadding: Style.space(4)
            text: root.iconsBusy ? "Applying..." : problem
            textFormat: Text.PlainText
            color: root.iconsBusy ? Commons.Color.muted : (root.bar ? root.bar.urgent : Commons.Color.urgent)
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          PanelSeparator { foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text }

          Button {
            width: iconsView.width
            visible: root.targetEnabled("icons")
            enabled: !root.iconsBusy
            text: root.iconsBusy ? "Applying..." : "Apply again  (a)"
            iconText: "󰑐"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.reapplyIcons()
          }

          Button {
            width: iconsView.width
            text: "Back  (" + root.iconsRowNumber + ")"
            iconText: "󰌍"
            foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
            onClicked: root.iconsOpen = false
          }
        }

        // Same break the fan panel uses between its header and its controls:
        // a gap, a rule, and a gap. It sits above the status line.
        Item {
          visible: header.hero
          width: parent.width
          height: Style.space(10)
        }

        PanelSeparator {
          visible: header.hero
          foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
        }

        Item {
          visible: header.hero
          width: parent.width
          height: Style.space(10)
        }

        Text {
          visible: root.mainShown
          text: refreshProcess.running
            ? (root.targetEnabled(root.activeTarget)
                ? "Synchronizing " + root.activeTarget + "..."
                : "Reverting " + root.activeTarget + "...")
            : "Off restores the look without theme sync."
          color: Commons.Color.muted
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
        }

        Repeater {
          model: root.visibleFrameworks

          delegate: Item {
            id: row
            visible: root.mainShown
            required property var modelData
            required property int index
            width: content.width
            height: Math.max(Style.spacing.controlHeight, label.implicitHeight)

            // The whole row opens the drop-down; there is no switch to aim at.
            MouseArea {
              visible: row.modelData.menu === true
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.appsOpen = !root.appsOpen
            }

            // Icons: the row opens its view; the switch is inside it.
            MouseArea {
              visible: row.modelData.view === true
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openIcons()
            }

            Text {
              id: icon
              text: row.modelData.icon
              // The Icons row's folder is drawn in the folder color itself.
              color: row.modelData.view === true && root.targetEnabled("icons")
                ? root.folderFace()
                : (root.bar ? root.bar.foreground : Commons.Color.popups.text)
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              id: label
              text: row.modelData.label
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              anchors.left: icon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: rowState.visible ? rowState.left : keyHint.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
            }

            // A view row has no switch to show its state, so it says it.
            Text {
              id: rowState
              visible: row.modelData.view === true
              text: root.targetEnabled("icons") ? root.iconSetLabels[root.iconSet] : "Off"
              textFormat: Text.PlainText
              color: Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              anchors.right: keyHint.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            // The key that toggles this row, shown so the shortcut is
            // discoverable without reading the README.
            Text {
              id: keyHint
              text: String(row.index + 1)
              color: Commons.Color.muted
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              anchors.right: toggle.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
            }

            ToggleSwitch {
              id: toggle
              visible: row.modelData.menu !== true && row.modelData.view !== true
              checked: root.targetEnabled(row.modelData.target)
              busy: refreshProcess.running
              foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onToggled: root.setTargetEnabled(row.modelData.target, !checked)
            }

            // Where the others have their switch, so the keys stay in a column.
            Text {
              visible: row.modelData.menu === true || row.modelData.view === true
              text: row.modelData.view === true ? "\udb80\udd42"
                : (root.appsOpen ? "\udb80\udd43" : "\udb80\udd40")
              color: root.bar ? root.bar.foreground : Commons.Color.popups.text
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              // Larger and bold, to hold its own beside the switches above it.
              font.pixelSize: Math.round(Style.font.body * 1.6)
              font.bold: true
              anchors.centerIn: toggle
            }
          }
        }

        // The Additional Apps drop-down: Thunderbird and Pear Desktop, the two
        // frameworks behind that row. It is the last row, so this sits under it.
        Column {
          id: apps
          visible: root.appsListShown && root.mainShown
          width: content.width
          leftPadding: Style.space(16)
          spacing: Style.space(4)

          Repeater {
            model: root.appFrameworks
            delegate: Item {
              id: appRow
              required property var modelData
              required property int index
              width: apps.width - apps.leftPadding
              height: Math.max(Style.spacing.controlHeight, appLabel.implicitHeight)

              Text {
                id: appIcon
                text: appRow.modelData.icon
                color: root.bar ? root.bar.foreground : Commons.Color.popups.text
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.body
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: appLabel
                text: appRow.modelData.label
                color: root.bar ? root.bar.foreground : Commons.Color.popups.text
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.body
                anchors.left: appIcon.right
                anchors.leftMargin: Style.space(10)
                anchors.right: appKey.left
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
              }

              Text {
                id: appKey
                text: String(root.visibleFrameworks.length + appRow.index + 1)
                color: Commons.Color.muted
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.caption
                anchors.right: appSwitch.left
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
              }

              ToggleSwitch {
                id: appSwitch
                checked: root.targetEnabled(appRow.modelData.target)
                busy: refreshProcess.running
                foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                onToggled: root.setTargetEnabled(appRow.modelData.target, !checked)
              }
            }
          }
        }

        PanelSeparator {
          visible: root.mainShown
          foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
        }


        Button {
          visible: root.mainShown
          width: content.width
          text: "Refresh enabled  (r)"
          iconText: "󰑐"
          foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
          enabled: !refreshProcess.running
          onClicked: root.refresh("all")
        }

        // Reachable by mouse as well as by "/", and carries the count so the
        // number of windows waiting is visible without opening it.
        Button {
          visible: root.mainShown
          width: content.width
          text: root.staleWindowCount > 0
            ? "View " + root.windowsPhrase(root.staleWindowCount) + " to close  (/)"
            : "Nothing to close  (/)"
          iconText: "󰖯"
          foreground: root.bar ? root.bar.foreground : Commons.Color.popups.text
          onClicked: {
            root.refreshStaleApps()
            root.guideOpen = true
          }
        }
      }
    }
  }
}
