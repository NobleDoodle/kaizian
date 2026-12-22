pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "ui" as Ui

// The part of Settings that is not drawn: the state document and its reads, the
// live pages' readers and watches, and the queue every change goes through.
// SettingsWindow.qml derives from it and adds the windows, search, keyboard
// navigation and the pages; the pages reach all of it as `app`.
Item {
  id: root

  // ---------------- window lifecycle ---------------------------------------
  // Whether the window is on screen: the watches and live readers run only then.
  property bool shown: false
  // The page on screen. The window loads it; what is read and watched follows it.
  property string pageId: "overview"

  // An application: closing the window is quitting it. But quitting kills the
  // command still running, and most buttons that close the window have just
  // started one — the update, the channel switch, a setup script. So the window
  // goes at once and the application when that command has handed off. Asked a
  // beat later, since some callers hide first and run second.
  property bool leaving: false
  function quitWhenIdle() { if (leaving && !applyProc.running && applyQueue.length === 0) Qt.quit() }

  // ---------------- palette ------------------------------------------------
  // Settings tracks the foundational palette rather than a themable surface of
  // its own, so it renders consistently under every theme.
  readonly property color foreground: Ui.Palette.foreground
  readonly property color background: Ui.Palette.background
  readonly property color accent: Ui.Palette.accent
  readonly property color muted: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.6)
  readonly property color hairline: Ui.Palette.hairline
  // The rail beside the page, and the two strips of chrome that frame both
  // columns. Three steps off the window and no more: anything finer stops
  // being visible once a theme supplies the colours.
  readonly property color surface: Ui.Palette.surface
  readonly property color chrome: Ui.Palette.chrome
  readonly property string fontFamily: Style.font.family

  // Decoded, or a home directory with a space in it runs a path with %20 in it.
  readonly property string helperPath: decodeURIComponent(String(Qt.resolvedUrl("bin/settings-helper")).replace(/^file:\/\//, ""))

  // ---------------- state --------------------------------------------------
  property var stateDoc: ({})
  property bool loaded: false
  property bool busy: false
  property string lastError: ""

  readonly property var hypr: stateDoc.hypr !== undefined ? stateDoc.hypr : ({})
  readonly property var barState: stateDoc.bar !== undefined ? stateDoc.bar : ({})
  readonly property var idleState: stateDoc.idle !== undefined ? stateDoc.idle : ({})
  readonly property var pocketState: stateDoc.pocket !== undefined ? stateDoc.pocket : ({})
  readonly property var monitors: stateDoc.monitors !== undefined ? stateDoc.monitors : []
  readonly property var composeEntries: stateDoc.compose !== undefined ? stateDoc.compose : []
  readonly property var plugins: stateDoc.plugins !== undefined ? stateDoc.plugins : []
  readonly property var agentsState: stateDoc.agents !== undefined ? stateDoc.agents : ({})
  readonly property var datetime: stateDoc.datetime !== undefined ? stateDoc.datetime : ({})
  readonly property var groups: stateDoc.groups !== undefined ? stateDoc.groups : ({})
  readonly property var branding: stateDoc.branding !== undefined ? stateDoc.branding : ({})
  readonly property var systemLayout: stateDoc.systemLayout !== undefined ? stateDoc.systemLayout : ({})

  // Shared Lockscreen Settings state and image-only preview modal across all
  // Lockscreen submenu pages.
  property var lockscreenState: ({ available: true, status: {}, designs: [], monitors: [], favorites: [], backgroundPath: "" })
  property bool lockscreenLoaded: false
  property bool lockscreenPreviewOpen: false
  property url lockscreenPreviewImage: ""

  function reloadLockscreen() {
    if (!readLockscreenProc.running) readLockscreenProc.running = true
  }

  function lockscreenCall(fn, args) {
    var argv = ["env", "KAIZIAN_SETTINGS_WRITE=1", "bash", root.helperPath, "lockscreen", "call", String(fn)].concat((args || []).map(String))
    var queue = callLockscreenProc.queue.slice()
    // A setter with one value (setWakeGrace 1250, setBlankDelay 60000) still waiting is
    // replaced by the newer value, as the apply queue merges a setting: six arrow presses
    // on a slider queued six round trips to the lock screen, each 150 ms, and the row
    // showed the last value long before the lock screen held it.
    var at = -1
    if (/^set/.test(String(fn)) && (args || []).length === 1)
      at = queue.findIndex(function(waiting) { return waiting.length === argv.length && waiting[6] === argv[6] })
    if (at >= 0) queue[at] = argv
    else queue.push(argv)
    callLockscreenProc.queue = queue
    callLockscreenProc.next()
  }

  function showLockscreenPreviewImage(url) {
    if (!url || String(url) === "") return
    lockscreenPreviewImage = url
    lockscreenPreviewOpen = true
  }

  function hideLockscreenPreviewImage() {
    lockscreenPreviewOpen = false
    lockscreenPreviewImage = ""
  }

  Process {
    id: readLockscreenProc
    command: ["bash", root.helperPath, "lockscreen", "state"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.lockscreenState = JSON.parse(text) } catch (_e) { root.lockscreenState = { available: false } }
        root.lockscreenLoaded = true
      }
    }
  }

  // The lock screen calls still running or waiting, for the Settings walk's rows().
  function lockscreenCallsPending() {
    return { running: callLockscreenProc.running, queued: callLockscreenProc.queue.length }
  }
  Process {
    id: callLockscreenProc
    property var queue: []
    function next() {
      if (callLockscreenProc.running || callLockscreenProc.queue.length === 0) return
      callLockscreenProc.command = callLockscreenProc.queue[0]
      callLockscreenProc.queue = callLockscreenProc.queue.slice(1)
      callLockscreenProc.running = true
    }
    onExited: {
      if (callLockscreenProc.queue.length > 0) callLockscreenProc.next()
      else lockscreenRefreshTimer.restart()
    }
  }

  Timer {
    id: lockscreenRefreshTimer
    interval: 350
    onTriggered: root.reloadLockscreen()
  }

  // A boot screen change runs in the lock screen's shell for about a minute
  // (snapshot, password, rebuild): while it does, the page follows its status
  // once a second, and reads everything again when it has ended. The state is
  // the shell's, so a window opened mid-change picks it up from there.
  readonly property bool lockscreenBootBusy: {
    var s = root.lockscreenState && root.lockscreenState.status ? root.lockscreenState.status : {}
    return s.bootApplying === true || ["snapshot", "preparing", "password", "applying"].indexOf(String(s.bootPhase || "")) !== -1
  }
  Timer {
    interval: 1000
    repeat: true
    running: root.shown && root.lockscreenBootBusy && String(root.pageId).indexOf("lockscreen") === 0
    onTriggered: if (!lockscreenStatusProc.running && !readLockscreenProc.running) lockscreenStatusProc.running = true
  }
  Process {
    id: lockscreenStatusProc
    command: ["bash", root.helperPath, "lockscreen", "status"]
    stdout: StdioCollector {
      onStreamFinished: {
        var s
        try { s = JSON.parse(text) } catch (_e) { return }
        if (!s || s.available === false) { root.reloadLockscreen(); return }
        var next = Object.assign({}, root.lockscreenState)
        next.status = s
        root.lockscreenState = next
        if (!root.lockscreenBootBusy) root.reloadLockscreen()
      }
    }
  }

  // Mute and volume are the server's, not this window's: the media keys, the
  // bar widget and any other panel move them too. While the Audio page is up,
  // PulseAudio's event stream is followed directly so the switches and sliders
  // track what is actually happening rather than what was true at last read.
  property var audioLive: null
  readonly property var audio: audioLive !== null ? audioLive
    : (stateDoc.audio !== undefined ? stateDoc.audio : ({}))

  Process {
    id: audioWatchProcess
    command: root.watchCommand("audio")
    running: root.shown && root.pageId === "audio"
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        try {
          var next = JSON.parse(line)
          if (next && typeof next === "object") root.audioLive = next
        } catch (e) {
          // A half-written line is not worth acting on; the next event
          // brings the whole state again.
        }
      }
    }
    // A stale live reading is worse than none: the page falls back to the
    // state document once nothing is watching.
    onRunningChanged: if (!running) root.audioLive = null
  }

  // Input devices. Each page lists its own, one group per device, so the
  // Keyboard and Mouse pages never have to say which device a control means.
  readonly property var devices: stateDoc.devices !== undefined ? stateDoc.devices : ({})

  function setDevice(name, key, value, kind) {
    run(["devices", "set", name, key, String(value), kind])
  }

  function clearDevice(name) { run(["devices", "clear", name]) }

  // Removes everything for a device, including an hl.device the user wrote
  // themselves — that one is commented out rather than deleted.
  function removeDevice(name) { run(["devices", "remove", name]) }

  // The profile is moved by the bar's power plugin, the menu and the daemon
  // itself, and the battery reading changes on its own. While the Power page
  // is up, those events are followed directly rather than waited for.
  property var powerLive: null
  readonly property var power: powerLive !== null ? powerLive
    : (stateDoc.power !== undefined ? stateDoc.power : ({}))

  Process {
    id: powerWatchProcess
    command: root.watchCommand("power")
    running: root.shown && root.pageId === "power"
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        try {
          var next = JSON.parse(line)
          if (next && typeof next === "object") root.powerLive = next
        } catch (e) {
          // A half-written line is not worth acting on; the next event
          // brings the whole state again.
        }
      }
    }
    onRunningChanged: if (!running) root.powerLive = null
  }

  // Like Wi-Fi: the Bluetooth page keeps its own list current while it is on
  // screen, without re-reading the whole state to do it.
  // The page's poll is the only source: BlueZ is not read by the state
  // document at all, so nothing outside the Bluetooth page asks about it.
  property var bluetoothLive: null
  readonly property var bluetooth: bluetoothLive !== null ? bluetoothLive : ({})

  function pollBluetooth() {
    if (bluetoothPollProcess.running) return
    bluetoothPollProcess.command = ["bash", root.helperPath, "bluetooth", "poll"]
    bluetoothPollProcess.running = true
  }

  Process {
    id: bluetoothPollProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (next && typeof next === "object") root.bluetoothLive = next
        } catch (e) {
          // A failed poll leaves the last good list on screen.
        }
      }
    }
  }

  // ---------------- live pages ---------------------------------------------
  //
  // Overview, Disk and Processes are readings rather than settings, and none of
  // them is in the state document: a state read happens after every write in
  // the window, and `df` on a machine with a network mount, or two frames of
  // `top`, would be paid for by every switch on every other page. Each polls
  // for itself while it is the page on screen.
  //
  // One shape, three pages. A reader that fails leaves the last good answer on
  // screen rather than blanking the page — the previous reading is a second
  // old and still true enough to look at, and a page that empties itself on a
  // dropped read flickers every time the machine is busy.
  property var overviewLive: null
  readonly property var overview: overviewLive !== null ? overviewLive : ({})
  function pollOverview() { pollInto(overviewPoll, ["overview", "poll"]) }
  Poller { id: overviewPoll; onParsed: function(value) { root.overviewLive = value } }

  property var diskLive: null
  readonly property var disk: diskLive !== null ? diskLive : ({})
  function pollDisk() { pollInto(diskPoll, ["disk", "poll"]) }
  Poller { id: diskPoll; onParsed: function(value) { root.diskLive = value } }

  // Asked once when the page opens, not on the poll: the only way to answer it
  // is to walk directories, and doing that every five seconds would be a
  // window that spins a disk for as long as the reader looks at it.
  property var diskBreakdown: null
  property bool diskBreakdownAsked: false
  function fetchDiskBreakdown() {
    if (diskBreakdownAsked) return
    diskBreakdownAsked = true
    pollInto(breakdownPoll, ["disk", "breakdown"])
  }
  Poller { id: breakdownPoll; onParsed: function(value) { root.diskBreakdown = value } }

  // Several hundred desktop entries, and what is in force for each. A list
  // this long re-read after every write anywhere in the window would be paid
  // for by every other page, so the page that wants it polls for it.
  property var appsLive: null
  readonly property var apps: appsLive !== null ? appsLive : []
  function pollApps() { pollInto(appsPoll, ["apps", "poll"]) }
  Poller { id: appsPoll; onParsed: function(value) { root.appsLive = value } }

  // Theme Sync's service, frameworks and icons, from the hyprchroma it drives.
  // Read by the page while it is on screen: a sync it starts rewrites the
  // files this reads for seconds after the command returns.
  property var themeSyncLive: null
  readonly property var themeSync: themeSyncLive !== null ? themeSyncLive : ({})
  function pollThemeSync() { pollInto(themeSyncPoll, ["themesync", "poll"]) }
  Poller { id: themeSyncPoll; onParsed: function(value) { root.themeSyncLive = value } }

  // The Icons page: Theme Sync's icon status and each set's preview files.
  property var iconsLive: null
  readonly property var iconsInfo: iconsLive !== null ? iconsLive : ({})
  function pollIcons() { pollInto(iconsPoll, ["icons", "poll"]) }
  Poller { id: iconsPoll; onParsed: function(value) { root.iconsLive = value } }

  // The same asking, for anything a page cannot take back by being clicked
  // again. A page hands over the words and what to do, and the window owns
  // the dialog: a page is unloaded the moment the reader navigates, and a
  // question that leaves with its page is a question that answers itself.
  //
  // The callback is held in a plain var, never a property named `onSomething`
  // — that name is the signal-handler syntax, and the assignment is quietly
  // kept as null.
  //
  // A question with two ways forward passes `other`: { text, action } for the second
  // button, which also answers Escape and a click beside the dialog; neither is drawn as
  // a warning.
  // The helpers that run as long as a page is shown (`settings-helper state|audio|power watch`)
  // hear TERM when this window goes, however it goes, killed with SIGKILL too
  // (setpriv: the parent-death signal), and take everything they started with them
  // (watch_run in lib/core.sh).
  function watchCommand(name) {
    return ["setpriv", "--pdeathsig", "TERM", "bash", root.helperPath, name, "watch"]
  }

  // The window draws the question (confirmAsked); the answer runs the action kept here.
  property var pendingConfirm: null
  property var pendingOther: null
  signal confirmAsked(string message, string confirmText, string cancelText, bool destructive, int selected)
  function askConfirm(message, confirmText, action, other) {
    root.pendingConfirm = action
    root.pendingOther = other && other.action ? other.action : null
    root.confirmAsked(message, confirmText, other && other.text ? other.text : "Cancel", !other, other ? 1 : 0)
  }

  // System Layout > Window mode. Every workspace takes the mode at once, as in Welcome
  // (owner, 2026-12-20); when workspaces with windows have another layout, which is read
  // fresh as the mode is picked, the window asks first, and dismissed they keep theirs.
  Poller {
    id: windowModeOthers
    property string mode: ""
    onParsed: function(ids) { root.askWindowMode(windowModeOthers.mode, Array.isArray(ids) ? ids : []) }
  }
  function pickWindowMode(mode) {
    windowModeOthers.mode = mode
    pollInto(windowModeOthers, ["layout", "window-mode-others", mode])
  }
  function askWindowMode(mode, ids) {
    var all = function() { root.run(["layout", "window-mode", mode, "--all"]) }
    if (ids.length === 0) { all(); return }
    var name = ({ dwindle: "Tiling", floating: "Floating", scrolling: "Scrolling" })[mode] || mode
    var which = ids.length === 1 ? "Workspace " + ids[0] + " has"
      : "Workspaces " + ids.slice(0, -1).join(", ") + " and " + ids[ids.length - 1] + " have"
    askConfirm(name + " on every workspace? " + which + " another layout.",
      "Every workspace", all,
      { text: "Keep as they are", action: function() { root.run(["layout", "window-mode", mode]) } })
  }

  property var packagesLive: null
  readonly property var packages: packagesLive !== null ? packagesLive : ({})
  function pollPackages() { pollInto(packagesPoll, ["packages", "poll"]) }
  Poller { id: packagesPoll; onParsed: function(value) { root.packagesLive = value } }

  // A database sync, so it is asked for and never assumed: the page offers it,
  // and the poll above picks up whatever it wrote.
  property bool packagesSyncing: false
  function refreshPackages() {
    if (packagesSync.running) return
    packagesSyncing = true
    packagesSync.command = ["bash", root.helperPath, "packages", "refresh"]
    packagesSync.running = true
  }
  Process {
    id: packagesSync
    onRunningChanged: if (!running) { root.packagesSyncing = false; root.pollPackages() }
  }

  // Asking is free: `packages fetch` compares the cache's age itself and does
  // nothing if the last check is under a day old, so the page asks on open
  // without that being a sync. It goes through the same process as the button
  // so the page shows "Checking…" for an automatic check exactly as it does
  // for one the reader asked for.
  function fetchPackages() {
    if (packagesSync.running) return
    packagesSyncing = true
    packagesSync.command = ["bash", root.helperPath, "packages", "fetch"]
    packagesSync.running = true
  }

  // Every installed package — what it costs, why it is here, what version is
  // on the disk and which repository put it there — asked once when the page
  // opens rather than on its poll. It is 1339 rows and a read of the sync
  // databases, and none of it changes between two ticks of a ten-second timer.
  // The counts and the pending list stay on the poll, where they are cheap.
  property var packageList: []
  function pollPackageList() { pollInto(packageListPoll, ["packages", "list"]) }
  Poller { id: packageListPoll; onParsed: function(value) { root.packageList = value } }

  // One package, read when the reader opens it rather than on the poll. The
  // list already carries the name, the size and why it is there; the rest —
  // what it is, where it came from, what would break without it — is only
  // ever wanted for the one on screen, and asking for all 1339 of them every
  // ten seconds to have it ready would be the whole local database.
  property var packageInfo: ({})
  function pollPackageInfo(name) {
    if (String(name) === "") { packageInfo = ({}); return }
    pollInto(packageInfoPoll, ["packages", "info", String(name)])
  }
  Poller { id: packageInfoPoll; onParsed: function(value) { root.packageInfo = value } }

  // The Plugins page reports as much as it configures: what each plugin
  // declares, what it occupies, and where it was cloned from.
  // None of that belongs in the state document — a state read happens after
  // every write anywhere in the window — so the page polls for it, like Disk,
  // Packages and Apps. `plugins` stays in the document for the Bar page's
  // widget ids, which is all the Bar page needs.
  property var pluginsReportLive: null
  readonly property var pluginsReport: pluginsReportLive !== null ? pluginsReportLive : ({})
  function pollPlugins() { pollInto(pluginsPoll, ["plugin", "poll"]) }
  Poller { id: pluginsPoll; onParsed: function(value) { root.pluginsReportLive = value } }

  // What the update cache says: which plugins have a job in flight, how the
  // last one went, and the verdicts the sweep left behind. Read here rather
  // than in the page, because a page calls `app` and does not shell out — the
  // Plugins page was the only one in the window that did.
  //
  // Two readers and not one. `pollInto` remembers a single owed command, so a
  // start sharing a reader with the one-second watch could be overwritten by
  // the next tick before it ran — the click would spin a spinner and begin
  // nothing. They share the property they write into, which is the same race
  // the two processes had and settles on the next tick.
  property var pluginUpdateCache: ({})
  function pollPluginUpdates() { pollInto(pluginUpdatesPoll, ["plugin", "updates-cached"]) }
  function startPluginUpdate(id) {
    pollInto(pluginUpdateStart, ["plugin", "update", String(id)])
  }
  // Both halves of adding one answer with the same document the update does,
  // so the page takes them in the same way and there is one thing to absorb.
  function startPluginAdd(url, enable) {
    pollInto(pluginUpdateStart,
             ["plugin", "add", String(url), enable ? "enable" : "leave"])
  }
  function clearPluginAdd() { pollInto(pluginUpdateStart, ["plugin", "add-clear"]) }
  Poller { id: pluginUpdatesPoll; onParsed: function(value) { root.pluginUpdateCache = value } }
  Poller { id: pluginUpdateStart; onParsed: function(value) { root.pluginUpdateCache = value } }

  // Brightness is a reading, not a setting: the media keys and Kaizian's own
  // OSD move it, and on a desktop monitor asking costs a DDC round trip over
  // the video cable. So it is not in the state document — the Displays page
  // asks while it is the page on screen, exactly as Network and Bluetooth do.
  property var displayBrightness: ({})
  function pollBrightness() { pollInto(brightnessPoll, ["display", "brightness"]) }
  Poller { id: brightnessPoll; onParsed: function(value) { root.displayBrightness = value } }

  property var usageLive: null
  readonly property var usage: usageLive !== null ? usageLive : ({})
  function pollUsage() { pollInto(usagePoll, ["usage", "poll"]) }
  Poller { id: usagePoll; onParsed: function(value) { root.usageLive = value } }

  property var aboutLive: null
  readonly property var about: aboutLive !== null ? aboutLive : ({})
  function pollAbout() { pollInto(aboutPoll, ["about", "poll"]) }
  Poller { id: aboutPoll; onParsed: function(value) { root.aboutLive = value } }

  property var securityLive: null
  readonly property var security: securityLive !== null ? securityLive : ({})
  function pollSecurity() { pollInto(securityPoll, ["security", "poll"]) }
  Poller { id: securityPoll; onParsed: function(value) { root.securityLive = value } }

  // Read when the Network page opens and when the window comes back to it:
  // the file is only ever changed in an editor this window hands off to, and
  // the window is hidden for as long as that takes.
  property var hostsLive: null
  readonly property var hosts: hostsLive !== null ? hostsLive : ({})
  function pollHosts() { pollInto(hostsPoll, ["hosts", "list"]) }
  Poller { id: hostsPoll; onParsed: function(value) { root.hostsLive = value } }

  property var processesLive: null
  readonly property var processes: processesLive !== null ? processesLive : ({})
  function pollProcesses() { pollInto(processPoll, ["processes", "poll"]) }
  Poller { id: processPoll; onParsed: function(value) { root.processesLive = value } }

  // A poll asked for while one is in flight is *owed*, not dropped. Dropped
  // was the first version, and it cost every action on every live page up to a
  // full poll interval of staleness: dismissing a notice wrote the store
  // immediately and the notice sat there for another five seconds, because the
  // poll that would have noticed was refused while the timer's own poll — which
  // had already read the old value — finished.
  //
  // The command is remembered rather than reissued, so a page whose reader
  // takes an argument (the package being looked at) re-runs with the argument it asked
  // for and not the one before it.
  function pollInto(process, argv) {
    var command = ["bash", root.helperPath]
    for (var i = 0; i < argv.length; i++) command.push(argv[i])
    if (process.running) { process.owedCommand = command; return }
    process.command = command
    process.running = true
  }

  // One reader: run it, parse what it printed, hand it over. A failed read
  // leaves the last good answer on screen rather than blanking the page.
  component Poller: Process {
    id: poller
    signal parsed(var value)
    property var owedCommand: null

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (next !== null && typeof next === "object") poller.parsed(next)
        } catch (e) {
          // Left as it was.
        }
      }
    }

    onRunningChanged: {
      if (running || poller.owedCommand === null) return
      var next = poller.owedCommand
      poller.owedCommand = null
      poller.command = next
      poller.running = true
    }
  }

  // ---------------- reading numbers out loud -------------------------------
  //
  // Sizes and spans, said the way a person would say them. Both live here
  // rather than in the pages because two pages ask the same questions of them
  // and the answers have to match: 1.4 GB on the Disk page and 1.4 GB on the
  // Processes page cannot be arrived at two different ways.
  function formatBytes(bytes) {
    var n = Number(bytes)
    if (!isFinite(n) || n < 0) return ""
    var units = ["B", "kB", "MB", "GB", "TB", "PB"]
    var unit = 0
    while (n >= 1000 && unit < units.length - 1) { n = n / 1000; unit++ }
    // One decimal up to a hundred, none past it: "255.2 GB" is a size someone
    // reads, "255.23 GB" is a measurement, and "1004 GB" should have been TB.
    var digits = unit === 0 ? 0 : (n < 100 ? 1 : 0)
    return n.toFixed(digits) + " " + units[unit]
  }

  // A span, said the way someone would say it: minutes until an hour, then
  // hours. Not the same question as formatWhen, which is about a moment.
  function formatSpan(seconds) {
    var n = Number(seconds)
    if (!isFinite(n) || n < 0) return "—"
    if (n < 60) return Math.round(n) + " s"
    if (n < 3600) return Math.floor(n / 60) + " min " + Math.round(n % 60) + " s"
    var hours = Math.floor(n / 3600)
    return hours + " h " + Math.round((n % 3600) / 60) + " min"
  }

  // How long ago something happened, said the way someone would say it. Takes
  // a unix stamp because that is what a shell reader can hand over without
  // committing to a format the window would then have to parse back.
  function formatWhen(stamp) {
    var seconds = Math.floor(Date.now() / 1000) - Number(stamp)
    if (!isFinite(seconds)) return ""
    if (seconds < 90) return "just now"
    if (seconds < 5400) return Math.round(seconds / 60) + " min ago"
    if (seconds < 172800) return Math.round(seconds / 3600) + " h ago"
    return Math.round(seconds / 86400) + " days ago"
  }

  // Token counts run to the hundreds of millions, and formatBytes would call
  // those gigabytes. Same shortening, different unit and no unit suffix — the
  // column heading already says what is being counted.
  function formatTokens(count) {
    var n = Number(count)
    if (!isFinite(n) || n < 0) return ""
    if (n < 1000) return String(Math.round(n))
    if (n < 1000000) return (n / 1000).toFixed(n < 100000 ? 1 : 0) + "k"
    if (n < 1000000000) return (n / 1000000).toFixed(n < 100000000 ? 1 : 0) + "M"
    return (n / 1000000000).toFixed(1) + "B"
  }

  // Whole units, largest first, and never more than two of them: "6 d 3 h" is
  // an uptime, "6 d 3 h 14 m 22 s" is a stopwatch.
  function formatDuration(seconds) {
    var total = Math.max(0, Math.floor(Number(seconds) || 0))
    var days = Math.floor(total / 86400)
    var hours = Math.floor((total % 86400) / 3600)
    var minutes = Math.floor((total % 3600) / 60)
    if (days > 0) return days + " d" + (hours > 0 ? " " + hours + " h" : "")
    if (hours > 0) return hours + " h" + (minutes > 0 ? " " + minutes + " m" : "")
    return minutes + " m"
  }

  // While the Network page is open it polls Wi-Fi on its own, far more often
  // than the whole state is worth re-reading. That poll's answer stands in
  // for the Wi-Fi part of the state until the next full read replaces it.
  // As with Bluetooth: the page's poll is the only source.
  property var wifiLive: null
  readonly property var wifi: wifiLive !== null ? wifiLive : ({})

  function pollWifi() {
    if (wifiPollProcess.running) return
    wifiPollProcess.command = ["bash", root.helperPath, "wifi", "poll"]
    wifiPollProcess.running = true
  }

  Process {
    id: wifiPollProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (next && typeof next === "object") root.wifiLive = next
        } catch (e) {
          // A failed poll leaves the last good list on screen.
        }
      }
    }
  }
  // What the connection is doing, asked for by the Network page alone. It is
  // not in the state document for the same reason Disk and Processes are not:
  // it changes by the second, and a state read happens after every write
  // anywhere in the window.
  property var wifiLink: ({})
  // The sample before this one, which is the whole of what makes a rate out
  // of a counter. Two reads of a total since boot are a rate; one is a number
  // that never moves.
  property var wifiLinkPrev: null
  property real wifiRxRate: -1
  property real wifiTxRate: -1

  // The other half of a page called Network. Cheap, and read on the page's own
  // poll rather than with the state: a cable is not a setting.
  property var wifiWired: []
  function pollWifiWired() {
    if (wifiWiredProcess.running) return
    wifiWiredProcess.command = ["bash", root.helperPath, "wifi", "wired"]
    wifiWiredProcess.running = true
  }

  Process {
    id: wifiWiredProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (Array.isArray(next)) root.wifiWired = next
        } catch (e) {
          // Leaves the last answer on screen.
        }
      }
    }
  }

  // The themes and the wallpapers, as pictures. Read when their page opens and
  // again after one is set — a theme changes when somebody changes it, so
  // there is nothing here for a timer to watch.
  property var themeList: []
  property var wallpaperList: []

  // The theme a click claimed, until a read confirms it. It lives here rather
  // than on the page because applying a theme rewrites a dozen configs and
  // can take the page down and rebuild it — and a mark that dies with the
  // page is a ring that jumps back to the old theme half way through.
  property string themePending: ""
  property int themeTries: 0

  function setTheme(name) {
    themePending = name
    themeTries = 0
    set("theme", name)
  }

  // A font is applied the same way a theme is — a dozen configs rewritten —
  // so the mark it leaves behaves the same way: claimed on the click, cleared
  // only when the state read says that font is the one in force.
  property string fontPending: ""

  function setFont(name) {
    fontPending = name
    set("font", name)
  }

  function readThemes() {
    if (themeProcess.running) return
    themeProcess.command = ["bash", root.helperPath, "theme", "list"]
    themeProcess.running = true
  }

  // Asked again while the claim is unconfirmed. `kaizian-theme-set` returns
  // before everything it started has finished, so the first read back can
  // still name the old theme; clearing the mark on any answer at all is what
  // made the ring jump back and forth.
  Timer {
    id: themeConfirm
    interval: 500
    onTriggered: root.readThemes()
  }

  function readWallpapers() {
    if (wallpaperProcess.running) return
    wallpaperProcess.command = ["bash", root.helperPath, "theme", "backgrounds"]
    wallpaperProcess.running = true
  }

  Process {
    id: themeProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (!Array.isArray(next)) return
          root.themeList = next
          if (root.themePending === "") return
          for (var i = 0; i < next.length; i++)
            if (next[i].current === true && next[i].name === root.themePending) {
              root.themePending = ""
              root.themeTries = 0
              return
            }
          // Not yet. Ask again — but not forever: a set that failed must not
          // leave the ring sitting on a theme this machine is not wearing.
          if (root.themeTries < 12) { root.themeTries++; themeConfirm.restart() }
          else { root.themePending = ""; root.themeTries = 0 }
        } catch (e) {
          // Leaves the last good list on screen.
        }
      }
    }
  }

  Process {
    id: wallpaperProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (Array.isArray(next)) root.wallpaperList = next
        } catch (e) {
          // Leaves the last good list on screen.
        }
      }
    }
  }

  // The address the internet sees. Asked for when the page opens and not on
  // the poll: the reader decides for itself whether its cache has aged out, so
  // this is a request at most once an hour however often the page is opened.
  property var publicIp: ({})
  function readPublicIp() {
    if (publicIpProcess.running) return
    publicIpProcess.command = ["bash", root.helperPath, "wifi", "publicip"]
    publicIpProcess.running = true
  }

  Process {
    id: publicIpProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (next && typeof next === "object") root.publicIp = next
        } catch (e) {
          // No answer leaves the row saying nothing, which is the truth.
        }
      }
    }
  }

  function pollWifiLink() {
    if (wifiLinkProcess.running) return
    wifiLinkProcess.command = ["bash", root.helperPath, "wifi", "link"]
    wifiLinkProcess.running = true
  }

  Process {
    id: wifiLinkProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (!next || typeof next !== "object") return
          var now = Date.now() / 1000
          var prev = root.wifiLinkPrev
          // A first sample, or a counter that went backwards because the
          // interface was reset, reports nothing rather than a spike.
          if (prev !== null && now > prev.at && next.rx !== null && next.tx !== null
              && next.rx >= prev.rx && next.tx >= prev.tx) {
            root.wifiRxRate = (next.rx - prev.rx) / (now - prev.at)
            root.wifiTxRate = (next.tx - prev.tx) / (now - prev.at)
          }
          root.wifiLinkPrev = { rx: next.rx, tx: next.tx, at: now }
          root.wifiLink = next
        } catch (e) {
          // A failed read leaves the last figures on screen.
        }
      }
    }
  }

  // Bytes per second, said with the window's own `formatBytes` rather than the
  // bar panel's: its steps are binary where this window's are decimal, and a
  // second byte formatter in here would put two answers to "how big" on two
  // pages of the same window. Bytes per second, never bits — which is what
  // the panel says too.
  function formatRate(bytesPerSecond) {
    return bytesPerSecond < 0 ? "\u2014" : formatBytes(bytesPerSecond) + "/s"
  }

  readonly property var wifiNetworks: wifi.networks !== undefined ? wifi.networks : []
  readonly property var wifiConnection: wifi.connection !== undefined ? wifi.connection : ({})

  // The network you are on, and the ones you are not. The page shows the first
  // as a block of its own, so leaving it in the list underneath would describe
  // the same connection twice, a few rows apart.
  readonly property var activeNetwork: {
    for (var i = 0; i < wifiNetworks.length; i++)
      if (wifiNetworks[i].active === true) return wifiNetworks[i]
    return null
  }
  readonly property var otherNetworks: {
    var out = []
    for (var i = 0; i < wifiNetworks.length; i++)
      if (wifiNetworks[i].active !== true) out.push(wifiNetworks[i])
    return out
  }
  readonly property var wifiBand: wifi.band !== undefined ? wifi.band : ({})

  // Automatic plus whichever bands this radio and access point actually
  // offer, so a 2.4-only network never shows a 5 GHz choice that cannot work.
  function bandOptions() {
    var out = [{ value: "auto", label: "Automatic" }]
    var available = wifiBand.available !== undefined ? wifiBand.available : []
    for (var i = 0; i < available.length; i++)
      out.push({ value: String(available[i]), label: String(available[i]) + " GHz" })
    return out
  }
  // The network whose password field is open, if any.
  property string wifiPrompting: ""

  // The network being joined. Association, DHCP and a wrong-password rejection
  // all take seconds, and a row that does not say so reads as a click that
  // missed.
  property string wifiConnecting: ""
  onWifiChanged: if (wifiConnecting !== "" && wifi.connected === wifiConnecting) wifiConnecting = ""

  function connectWifi(ssid, password) {
    wifiPrompting = ""
    wifiConnecting = ssid
    if (password !== undefined && password !== "") {
      // The passphrase goes over stdin, never argv: anything on the command
      // line is readable by every process on the machine for as long as the
      // connection takes.
      root.busy = true
      wifiConnectProc.secret = password
      wifiConnectProc.command = ["bash", root.helperPath, "wifi", "connect", ssid, "--password-stdin"]
      wifiConnectProc.running = true
    } else {
      run(["wifi", "connect", ssid])
    }
  }

  Process {
    id: wifiConnectProc
    property string secret: ""
    stdinEnabled: true
    onStarted: {
      write(secret + "\n")
      secret = ""
      stdinEnabled = false
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.lastError = text.trim()
    }
    onRunningChanged: if (!running) {
      root.busy = false
      root.wifiConnecting = ""
      settleTimer.restart()
    }
  }

  readonly property var bindings: stateDoc.bindings !== undefined ? stateDoc.bindings : ({})

  // Which workspace an application opens on: the applications that can be
  // picked, and the rules in force for the ones already bound.
  readonly property var workspaces: stateDoc.workspaces !== undefined ? stateDoc.workspaces : ({})
  readonly property var workspaceRules: workspaces.rules !== undefined ? workspaces.rules : []
  readonly property var workspaceSetups: workspaces.setups !== undefined ? workspaces.setups : []
  property string bindingFilter: ""

  // Matching on keys and description together is what people actually search
  // by: "super f" for the chord, "screenshot" for the thing it does.
  readonly property var visibleBindings: {
    var items = bindings.items !== undefined ? bindings.items : []
    var needle = bindingFilter.trim().toLowerCase()
    if (needle === "") return items
    var words = needle.split(/\s+/)
    var out = []
    for (var i = 0; i < items.length; i++) {
      var hay = (String(items[i].keys) + " " + String(items[i].description) + " " + String(items[i].command)).toLowerCase()
      var all = true
      for (var w = 0; w < words.length; w++)
        if (hay.indexOf(words[w]) === -1) { all = false; break }
      if (all) out.push(items[i])
    }
    return out
  }

  readonly property var herdr: stateDoc.herdr !== undefined ? stateDoc.herdr : ({})
  readonly property var herdrValues: herdr.values !== undefined ? herdr.values : ({})

  function herdrValue(key, fallback) {
    var value = herdrValues ? herdrValues[key] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function setHerdr(key, value) { run(["herdr", "set", key, String(value)]) }

  readonly property var tmux: stateDoc.tmux !== undefined ? stateDoc.tmux : ({})
  readonly property var tmuxValues: tmux.values !== undefined ? tmux.values : ({})

  function tmuxValue(key, fallback) {
    var value = tmuxValues ? tmuxValues[key] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function setTmux(key, value) { run(["tmux", "set", key, String(value)]) }

  // Window zones (Settings > Windows > Zones): kaizian-zones' own settings,
  // written through `set zones:<name>` so they can be put back like the rest.
  readonly property var zones: stateDoc.zones !== undefined ? stateDoc.zones : ({})
  readonly property var zonesValues: zones.values !== undefined ? zones.values : ({})

  function setZones(key, value) { set("zones:" + key, Array.isArray(value) ? value.join(",") : value) }

  readonly property var nvim: stateDoc.nvim !== undefined ? stateDoc.nvim : ({})
  readonly property var nvimValues: nvim.values !== undefined ? nvim.values : ({})

  function nvimValue(key, fallback) {
    var value = nvimValues ? nvimValues[key] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function setNvim(key, value) { run(["nvim", "set", key, String(value)]) }

  function editConfig(path) {
    editProcess.command = ["bash", "-lc", "kaizian-launch-editor \"" + path + "\""]
    editProcess.running = true
  }

  Process { id: editProcess }

  function group(name) {
    var g = groups ? groups[name] : undefined
    return g !== undefined && g !== null ? g : { items: [], current: "" }
  }

  function agentOptions() {
    var items = agentsState.items !== undefined ? agentsState.items : []
    var out = []
    for (var i = 0; i < items.length; i++)
      out.push({ value: String(items[i].id), label: String(items[i].label) })
    return out
  }

  // A menu group as dropdown options, labelled the way the menu labels them.
  function groupOptions(name) {
    var items = group(name).items || []
    var out = []
    for (var i = 0; i < items.length; i++)
      out.push({ value: String(items[i].id), label: String(items[i].label) })
    return out
  }

  // Which Hyprland settings this window has written, and the way to hand one
  // back. Anything not in this list is showing a value the system supplies,
  // which is not ours to reset.
  // Not "hyprChanged": the hypr property above already generates a signal of
  // that name, and the two would collide.
  readonly property var changedSettings: stateDoc.hyprChanged !== undefined ? stateDoc.hyprChanged : []
  function isChanged(key) { return changedSettings.indexOf(key) !== -1 }

  // Said the same way in both places it appears — beside the window's name and
  // beside the page's — so the two read as one fact rather than two counts.
  readonly property string changedLabel: changedSettings.length === 0 ? ""
    : (changedSettings.length === 1 ? "1 setting changed"
                                    : changedSettings.length + " settings changed")

  // The far end of the keyhint bar, and only when something is actually
  // happening. "Ready" was none of those — it reported that nothing was.
  readonly property string statusNote: busy ? "Applying\u2026" : (!loaded ? "Loading\u2026" : "")
  // Both families: a Hyprland key is dropped, anything else is written back
  // the way it was found. The helper knows which is which.
  function resetSetting(key) { run(["reset", key]) }

  function hyprValue(key, fallback) {
    var value = hypr ? hypr[key] : undefined
    return value === undefined || value === null ? fallback : value
  }

  // A refresh asked for while one is already out used to be dropped. The read
  // in flight had left before the write it would have shown, so the second of
  // two quick presses moved the file and nothing on screen — which reads as a
  // window that ignored you, not one that was busy. One is owed instead, and
  // runs when this one lands. Owed, not queued: any number of presses during
  // a read are answered by a single re-read, since the state is whatever it
  // is by the time it is asked.
  property bool refreshOwed: false

  // A read that a write finished during may carry what the write replaced:
  // the whole document takes seconds on a slow machine, and one started after
  // write A landed after write B's own quick read, putting A's values back on
  // screen (a switch flipped back, a slider jumped to where it had been two
  // moves ago). Every read notes how many writes had finished when it left;
  // one that comes back to a different count is dropped, and is either read
  // again (the document) or answered by the newer write's own read (slices).
  property int writesDone: 0
  property int stateReadAt: 0
  property int sliceReadAt: 0

  function refresh() {
    if (stateProc.running) { refreshOwed = true; return }
    refreshOwed = false
    stateReadAt = writesDone
    stateProc.command = ["bash", root.helperPath, "state"]
    stateProc.running = true
  }

  // Every mutation is the same shape: hand the helper a command, then re-read
  // the world once it settles rather than guessing what changed.
  // Writes go out one at a time, in the order they were asked for. A Process
  // asked to run again while running runs only the latest command once it is
  // free, so the second of three quick switches, or every key step but the
  // last, used to be dropped without a word. Now they wait here instead. A
  // waiting write that sets the same setting as a newer one is replaced by it:
  // twenty wheel notches or key presses on one slider are one write of where
  // it ended, and no other setting's write is lost.
  property var applyQueue: []

  function run(args) {
    if (!applyProc.running && applyQueue.length === 0) { startApply(args); return }
    var queue = applyQueue.slice()
    var key = mergeKey(args)
    var at = key === "" ? -1 : queue.findIndex(function(waiting) { return mergeKey(waiting) === key })
    if (at >= 0) queue[at] = args
    else queue.push(args)
    applyQueue = queue
    root.busy = true
  }

  // Commands that set one setting to a value, named by everything but the
  // value. Anything else (a menu flow, a reset, adding or removing something)
  // is never merged: each of those is a change of its own.
  function mergeKey(args) {
    if (!args || args.length < 3) return ""
    var head = String(args[0]), second = String(args[1])
    var setsValue = head === "set" || second === "set" || (head === "audio" && second === "volume")
    return setsValue ? args.slice(0, -1).map(String).join("\u001f") : ""
  }

  function startApply(args) {
    root.busy = true
    root.lastArgs = args
    applyProc.command = ["env", "KAIZIAN_SETTINGS_WRITE=1", "bash", root.helperPath].concat(args)
    applyProc.running = true
  }

  function startNextApply() {
    if (applyProc.running || applyQueue.length === 0) return
    var next = applyQueue[0]
    applyQueue = applyQueue.slice(1)
    startApply(next)
  }

  // ---------------- what a change is worth re-reading ----------------------
  //
  // A click used to be answered by re-reading everything: the theme, the
  // plugins, the battery, bluetoothctl — for moving a widget one place up.
  // Which parts a command can have changed is knowable, and it is knowable
  // *here*, from the command itself, rather than at the two hundred and eighty
  // places that call this. A page cannot forget to declare what it changed if
  // it never declares anything.
  //
  // Under-naming is safe by construction: the whole document is read a beat
  // behind every one of these, so a command whose effects are wider than its
  // slices leaves the window a moment late, never wrong. Anything not named
  // here — reset, a menu flow, whatever is added next — waits for that read
  // and is simply as fast as it was before.
  property var lastArgs: []

  // A live page's own reader, re-run once the write it asked for has actually
  // finished. Pages used to call their poller on the line after `run`, which
  // races the write: dismissing a notice marks it in the store while the poll
  // that would notice is already reading it, so it went five seconds later on
  // the next tick instead of at once.
  function pollFor(args) {
    if (!args || args.length === 0) return
    switch (String(args[0])) {
      case "overview": pollOverview(); return
      case "disk": pollDisk(); return
      case "processes": pollProcesses(); return
      case "packages": pollPackages(); return
      // Switching one on or off changes the document as well, so this is the
      // page's own reading and not a substitute for the slices beside it.
      case "plugin": pollPlugins(); return
      case "apps": pollApps(); return
      case "themesync": pollThemeSync(); return
      case "icons": pollIcons(); return
      case "usage": pollUsage(); return
      case "about": pollAbout(); return
      // The command has returned, so the wait is over either way.
      case "wifi": wifiConnecting = ""; pollWifi(); return
      // A new theme brings a new set of wallpapers with it, so both lists are
      // stale the moment either is set.
      case "theme": readThemes(); readWallpapers(); return
      case "set": if (args.length > 1 && String(args[1]) === "theme") {
          readThemes(); readWallpapers()
        }
        return
      case "bluetooth": pollBluetooth(); return
    }
  }

  function slicesFor(args) {
    if (!args || args.length === 0) return []
    switch (String(args[0])) {
      case "bar": return ["bar"]
      case "pocket": return ["pocket"]
      case "layout": return ["systemLayout", "bar", "hypr"]
      case "plugin": return ["plugins", "pluginUpdates"]
      case "keys": return ["bindings"]
      case "workspaces": return ["workspaces"]
      case "compose": return ["compose"]
      case "devices": return ["devices", "hyprChanged"]
      case "herdr": return ["herdr", "hyprChanged"]
      case "tmux": return ["tmux", "hyprChanged"]
      case "nvim": return ["nvim", "hyprChanged"]
      case "wifi": return ["wifi"]
      case "bluetooth": return ["bluetooth"]
      case "audio": return ["audio"]
      case "power": return ["power"]
      // The three live pages keep their own readings and poll for them, so a
      // command of theirs has nothing in the state document to re-read — bar
      // the night light, which the bar's own indicator shares with them.
      case "overview": return args.length > 2 && String(args[2]) === "nightlight"
        ? ["nightlight"] : []
      case "disk": return []
      case "processes": return []
      case "packages": return []
      case "apps": return []
      case "themesync": return []
      case "icons": return []
      case "usage": return []
      case "about": return []
      case "set": return slicesForKey(args.length > 1 ? args[1] : "")
    }
    return []
  }

  // The commands whose slices name everything they can change. Only what has
  // been checked: a workspace rule touches the store and Hyprland's window
  // rules, and nothing else this window shows.
  function slicesSuffice(args) {
    if (!args || args.length === 0) return false
    var command = String(args[0])
    if (command === "workspaces") return true
    // Ending a process or trimming a drive changes nothing this window holds:
    // the page that asked for it polls, and it is the only thing that has to
    // hear back. Re-reading the whole document for a mount would be seconds
    // spent to learn nothing.
    return command === "overview" || command === "disk" || command === "processes"
      || command === "packages" || command === "apps" || command === "usage"
      || command === "themesync" || command === "icons"
      || command === "about"
      // Opening an editor, or a terminal for an install, changes nothing until it is closed.
      || command === "hosts" || command === "lockscreen"
      // Brightness is the screen in front of you and nothing this window holds.
      || command === "display"
  }

  // `set` is the one command that is many: what it touches is named by its
  // key. Every setting also carries whether it now differs from what it was,
  // which is why the changed list comes along with all of them.
  function slicesForKey(key) {
    var name = String(key || "")
    if (name.indexOf("bar-") === 0) return ["bar", "systemLayout", "hyprChanged"]
    if (name.indexOf("idle-") === 0) return ["idle", "hyprChanged"]
    if (name.indexOf("menu-") === 0) return ["bar", "hyprChanged"]
    if (name.indexOf("monitor") === 0) return ["monitors", "hyprChanged"]
    if (name.indexOf("herdr:") === 0) return ["herdr", "hyprChanged"]
    if (name.indexOf("tmux:") === 0) return ["tmux", "hyprChanged"]
    if (name.indexOf("zones:") === 0) return ["zones", "hyprChanged"]
    if (name.indexOf("nvim:") === 0) return ["nvim", "hyprChanged"]
    if (name === "font") return ["font", "hyprChanged"]
    if (name === "text-scale") return ["textScale", "hyprChanged"]
    if (name === "nightlight") return ["nightlight"]
    // A theme moves more than it is asked to — colours, fonts, the bar — so
    // it is left to the whole read rather than guessed at in parts.
    if (name === "theme") return []
    return ["hypr", "hyprChanged"]
  }

  function refreshSlices(names) {
    if (!names || names.length === 0) return
    if (sliceProc.running) { sliceOwed = names; return }
    sliceOwed = []
    sliceReadAt = writesDone
    sliceProc.command = ["bash", root.helperPath, "state"].concat(names)
    sliceProc.running = true
  }

  property var sliceOwed: []

  Process {
    id: sliceProc
    stdout: StdioCollector {
      waitForEnd: true
      // The keys that came back replace the ones on the window; everything
      // else stays as it was. A fresh object, because assigning the same one
      // back tells no binding anything.
      onStreamFinished: {
        try {
          var part = JSON.parse(text)
          if (!part || typeof part !== "object") return
          if (root.sliceReadAt !== root.writesDone) return
          var next = {}
          for (var k in root.stateDoc) next[k] = root.stateDoc[k]
          for (var j in part) next[j] = part[j]
          root.stateDoc = next
          root.loaded = true
          // Wi-Fi and Bluetooth are not in the document any more, so nothing
          // here can be newer than what their pages are already polling.
        } catch (e) {
          // The whole document is already on its way; it will say the same.
        }
      }
    }
    onRunningChanged: if (!running && root.sliceOwed.length > 0) {
      var owed = root.sliceOwed
      root.sliceOwed = []
      root.refreshSlices(owed)
    }
  }

  function set(key, value) { run(["set", key, String(value)]) }
  function setHypr(key, value) { set(key, value) }

  Process {
    id: stateProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (next && typeof next === "object") {
            if (root.loaded && root.stateReadAt !== root.writesDone) { Qt.callLater(root.refresh); return }
            root.stateDoc = next
            root.loaded = true
          }
        } catch (e) {
          // A partial read leaves the last good state on screen.
        }
      }
    }
    onRunningChanged: if (!running && root.refreshOwed) root.refresh()
  }

  Process {
    id: applyProc
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.lastError = text.trim()
    }
    onRunningChanged: if (!running) {
      root.writesDone++
      var finished = root.lastArgs
      // The next waiting write starts once this handler is done with the
      // process, not from inside its own running change.
      if (root.applyQueue.length > 0) Qt.callLater(root.startNextApply)
      else root.busy = false
      if (root.leaving) { if (root.applyQueue.length === 0) root.quitWhenIdle(); return }
      // What the change was about, answered now; everything else a beat
      // later. The wait used to come first, so a click that had already
      // landed sat there for 400ms before the window even asked what it did.
      root.refreshSlices(root.slicesFor(finished))
      root.pollFor(finished)
      // Theme and font switches ripple through other processes; re-reading a
      // beat later picks up settled values rather than mid-switch ones — and
      // catches anything the slices above did not name. A command whose slice
      // is the whole story skips it: the full read costs seconds under load,
      // and landing after a second click it put the older value back on
      // screen until its own settle read corrected it.
      if (!root.slicesSuffice(finished)) settleTimer.restart()
    }
  }

  Timer {
    id: settleTimer
    interval: 400
    onTriggered: root.refresh()
  }

  // ---------------- changes made elsewhere ----------------------------------
  // The System Menu, kaizian-layout and kaizian bar change the layout without this window:
  // a preset or saved layout loaded, a saved layout added, renamed or deleted, the bar, the
  // dock, the window mode or the title bar set. One watcher in the helper follows the files
  // they write and names the slices to read again, for every page at once.
  //
  // This window's own writes come through it too, and are left to the reads that follow
  // them: a write still going or waiting, or a settle read still owed, means those reads
  // are about to happen anyway, and a second one landing between them is what would make
  // a switch flicker.
  property var outsideSlices: []

  Process {
    id: outsideWatch
    command: root.watchCommand("state")
    running: root.shown
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        var names = root.outsideSlices.slice()
        String(line).split(" ").forEach(function(name) {
          if (name !== "" && names.indexOf(name) < 0) names.push(name)
        })
        root.outsideSlices = names
        outsideTimer.restart()
      }
    }
  }

  // A short wait more, so a menu load and the widgets reloading behind it are one read.
  Timer {
    id: outsideTimer
    interval: 150
    onTriggered: root.readOutside()
  }

  function readOutside() {
    if (outsideSlices.length === 0) return
    if (applyProc.running || applyQueue.length > 0 || settleTimer.running) { outsideSlices = []; return }
    // A slice read still out would take these as owed in place of its own; wait for it.
    if (sliceProc.running) { outsideTimer.restart(); return }
    var names = outsideSlices
    outsideSlices = []
    refreshSlices(names)
  }

}
