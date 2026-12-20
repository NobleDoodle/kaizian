pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
// Named as well: Qt 6.12 gave QtQuick a `Color` of its own (see Settings' Palette).
import qs.Commons as Commons
import qs.Ui

// Kaizian Welcome (alpha): a first-login walk through the default apps — browser,
// file manager, terminal, shell, editor, media player, image viewer, AI agent and dictation. Every choice is made with the same
// `kaizian default ...` command the Setup menu and Settings use, so Welcome never writes
// a setting itself; a choice that has to be installed opens a terminal for the password,
// and Welcome watches until the choice has taken.
Item {
  id: root

  // ---------------- palette: Kaizian's application palette, the one Settings draws with ----
  // Shared (shell/Ui/AppPalette.qml), so the two windows are one family and follow the
  // theme the same way. Type sizes are Style's, so the text size setting reaches here too.
  AppPalette { id: appPalette }
  readonly property color foreground: appPalette.foreground
  readonly property color background: appPalette.background
  readonly property color accent: appPalette.accent
  // Text on an accent fill: measured against the accent, never the window's background.
  readonly property color textOnAccent: appPalette.textOnAccent
  function shade(a) { return appPalette.shade(a) }
  function tint(a) { return appPalette.tint(a) }
  readonly property color muted: appPalette.muted
  readonly property color hairline: appPalette.hairline
  readonly property color surface: appPalette.surface
  readonly property color card: appPalette.card
  readonly property color hover: appPalette.hover
  readonly property color chrome: appPalette.chrome
  readonly property string fontFamily: appPalette.fontFamily
  function px(n) { return Style.space(n) }

  readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("bin/welcome-state")).replace(/^file:\/\//, ""))
  readonly property string doneFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/kaizian/welcome-done"

  // corner and buttonStyle: the title bar buttons each preset sets, as in bin/kaizian-layout's
  // PRESETS, so the page shows them the moment a preset is picked.
  readonly property var layoutPresets: [
    { id: "kaizian", name: "Kaizian", tagline: "Top bar, no dock", corner: "right", buttonStyle: "kaizian" },
    { id: "macos", name: "macOS", tagline: "Top bar + dock", corner: "left", buttonStyle: "circles" },
    { id: "win11", name: "Windows 11", tagline: "Centered taskbar", corner: "right", buttonStyle: "kaizian" },
    { id: "ubuntu", name: "Ubuntu", tagline: "Top bar + left dock", corner: "right", buttonStyle: "gnome" },
    { id: "elementary", name: "elementary", tagline: "Minimal bar + dock", corner: "left", buttonStyle: "gnome" },
    { id: "chromeos", name: "ChromeOS", tagline: "Bottom shelf", corner: "right", buttonStyle: "kaizian" },
    { id: "compact", name: "Compact Island", tagline: "Floating island", corner: "right", buttonStyle: "kaizian" },
    { id: "cinnamon", name: "Cinnamon", tagline: "Classic bottom bar", corner: "right", buttonStyle: "kaizian" }
  ]

  // ---------------- the steps --------------------------------------------------
  // Every page there is. The walk shown is `steps`: all of them but the live page on an
  // installed system; in the Try Kaizian live session, the ones welcome-state names (the live
  // page, the layout and the last page; it says why the others are left out).
  readonly property var allSteps: [
    { id: "live", title: "Try Kaizian", liveOnly: true },
    { id: "welcome", title: "Welcome" },
    { id: "layout", title: "Layout",
      lead: "Pick your desktop layout. Your bar, dock, and taskbar update immediately — customize details later in Settings > System Layout." },
    { id: "browser", title: "Browser", command: "kaizian-default-browser",
      lead: "The browser links open in. Brave Origin comes with Kaizian; the others install when you choose them.",
      options: [
        { id: "brave-origin", name: "Brave Origin", note: "Brave, without the extras. Included." },
        { id: "chromium", name: "Chromium", note: "The open-source base of Chrome." },
        { id: "firefox", name: "Firefox", note: "Mozilla's browser." },
        { id: "zen", name: "Zen", note: "A calm Firefox, with vertical tabs." },
        { id: "vivaldi", name: "Vivaldi", note: "Every setting you could want." },
        { id: "brave", name: "Brave", note: "Brave, with Rewards, Wallet and Leo." },
        { id: "chrome", name: "Chrome", note: "Google's browser." },
        { id: "edge", name: "Edge", note: "Microsoft's browser." },
        { id: "ladybird", name: "Ladybird", note: "A new, independent engine. Alpha." }
      ] },
    { id: "files", title: "File manager", command: "kaizian-default-files",
      lead: "The file manager Super+Shift+F and folders open in. Nautilus comes with Kaizian; the others install when you choose them.",
      options: [
        { id: "nautilus", name: "Nautilus", note: "GNOME Files. Included." },
        { id: "flea", name: "Flea", note: "Fast and keyboard-first, with its own file dialog." },
        { id: "dolphin", name: "Dolphin", note: "KDE's full-featured file manager." },
        { id: "strata", name: "Strata", note: "Columns, previews and its own file dialog." },
        { id: "yazi", name: "Yazi", note: "Fast file manager in the terminal." }
      ] },
    { id: "terminal", title: "Terminal", command: "kaizian-default-terminal",
      lead: "The terminal Super+Return opens.",
      options: [
        { id: "ghostty", name: "Ghostty", note: "Fast and native. The default." },
        { id: "foot", name: "Foot", note: "Small and quick, Wayland only." },
        { id: "alacritty", name: "Alacritty", note: "GPU-drawn and minimal." },
        { id: "kitty", name: "Kitty", note: "GPU-drawn, with images and tabs." }
      ] },
    { id: "shell", title: "Shell", command: "kaizian-default-shell",
      lead: "The shell your terminals start. Each comes with Kaizian's prompt, tools and shortcuts.",
      options: [
        { id: "fish", name: "Fish", note: "Suggests as you type. The default." },
        { id: "zsh", name: "Zsh", note: "Bash-like, with better completion." },
        { id: "bash", name: "Bash", note: "The classic most guides assume." }
      ] },
    { id: "editor", title: "Editor", command: "kaizian-default-editor",
      lead: "The editor that opens text and config files, and the one git and sudoedit use.",
      options: [
        { id: "plain", name: "Plain", note: "A simple editor for config files. The default." },
        { id: "nvim", name: "Neovim", note: "Vim, extended. In the terminal." },
        { id: "vim", name: "Vim", note: "In the terminal." },
        { id: "helix", name: "Helix", note: "A modal editor that works out of the box." },
        { id: "emacs", name: "Emacs", note: "With Kaizian's Emacs setup." },
        { id: "code", name: "VS Code", note: "Microsoft's editor." },
        { id: "cursor", name: "Cursor", note: "An editor built around AI." },
        { id: "zed", name: "Zed", note: "Fast and collaborative." },
        { id: "sublime_text", name: "Sublime Text", note: "Quick, and paid after the trial." }
      ] },
    { id: "media", title: "Media player", command: "kaizian-default-media",
      lead: "The player music and video files open in. mpv comes with Kaizian; the others install when you choose them.",
      options: [
        { id: "mpv", name: "mpv", note: "Plays almost anything. Included." },
        { id: "ferricone", name: "Ferricone", note: "Modern VLC redux, live theme sync." },
        { id: "vlc", name: "VLC", note: "The classic, with every option." }
      ] },
    { id: "image", title: "Image viewer", command: "kaizian-default-image",
      lead: "The app pictures open in. imv comes with Kaizian; GIMP installs when you choose it.",
      options: [
        { id: "imv", name: "imv", note: "Keyboard-driven. Included." },
        { id: "gimp", name: "GIMP", note: "Opens pictures ready to edit." }
      ] },
    { id: "agent", title: "AI agent", command: "kaizian-ai", optional: true,
      lead: "The coding agent the Agent launcher opens. Or no AI at all: it disappears from the bar, the menus and the shortcuts. You can change this later in Settings.",
      options: [
        { id: "none", name: "No AI", note: "Off everywhere." },
        { id: "claude", name: "Claude Code", note: "Anthropic." },
        { id: "codex", name: "Codex", note: "OpenAI." },
        { id: "agy", name: "Gemini", note: "Google Antigravity." },
        { id: "opencode", name: "OpenCode", note: "Open source, any model." },
        { id: "grok", name: "Grok", note: "xAI." },
        { id: "copilot", name: "Copilot", note: "GitHub." },
        { id: "crush", name: "Crush", note: "Charm." },
        { id: "cursor-agent", name: "Cursor", note: "Its terminal agent." },
        { id: "amp", name: "Amp", note: "Sourcegraph." },
        { id: "kimi", name: "Kimi", note: "Moonshot AI." },
        { id: "qwen", name: "Qwen Code", note: "Alibaba." },
        { id: "kilo", name: "Kilo", note: "Open source." },
        { id: "devin", name: "Devin", note: "Cognition." },
        { id: "pi", name: "Pi", note: "A small, open agent." },
        { id: "openclaw", name: "OpenClaw", note: "A personal assistant." }
      ] },
    { id: "dictation", title: "Dictation", command: "kaizian-default-dictation", optional: true,
      lead: "Speech to text that runs 100% locally and offline — your voice never leaves this machine. It stays off until you choose it; then press Super+Ctrl (or right Ctrl+Alt) to dictate.",
      options: [
        { id: "voxtype", name: "Voxtype", note: "100% local & offline, on Parakeet Ultra." },
        { id: "hex", name: "Hex", note: "100% local & offline (Linux beta)." },
        { id: "none", name: "No dictation", note: "Off. No background service or keys." }
      ] },
    { id: "tailscale", title: "Tailscale", command: "kaizian-setup-tailscale", optional: true,
      lead: "Tailscale joins your computers and phone in one private network, so you can reach this one from anywhere, and send files to it. Setting it up installs Tailscale and signs you in in your browser. Already set up, choose No Tailscale to remove it. Later, it's in the menu under Install › Service and Remove › Services.",
      options: [
        { id: "none", name: "No Tailscale", note: "Nothing installed. The default." },
        { id: "tailscale", name: "Tailscale", note: "Install it and sign in. Free for personal use." }
      ] },
    { id: "done", title: "Done" }
  ]
  // The live walk from welcome-state ("steps"), or null on an installed system; known once
  // stepsProc has answered, before the window shows.
  property var liveSteps: null
  property bool stepsKnown: false
  property bool showAsked: false
  readonly property bool live: liveSteps !== null
  readonly property var steps: {
    var out = [], i, j
    if (liveSteps) {
      for (i = 0; i < liveSteps.length; i++)
        for (j = 0; j < allSteps.length; j++) if (allSteps[j].id === liveSteps[i]) out.push(allSteps[j])
      if (out.length > 0) return out
    }
    for (i = 0; i < allSteps.length; i++) if (!allSteps[i].liveOnly) out.push(allSteps[i])
    return out
  }

  property int index: 0
  readonly property var step: steps[index]
  property var state: ({})
  property bool loaded: false
  // What is picked on each page; starts at the current default.
  property var picked: ({})
  // A choice being applied: the option, and how long Welcome has waited for it.
  property string applying: ""
  property int waited: 0
  // The command behind the choice returned a failure (its installer was refused,
  // or the terminal was closed on it): said so, rather than waited for.
  property bool applyFailed: false
  // An offer to delete what a choice left unused: Brave Origin once another browser is the
  // default, Voxtype and its speech model once dictation is off. { step, opt, title, body(),
  // keep, keepAction() (optional: otherwise keep and move on), leave (optional: a button that
  // keeps everything as it is and moves on), remove, busy, done, command };
  // null while nothing is offered.
  property var removal: null
  property bool removing: false

  function voxtypeOnDisk() { return installed("dictation", "voxtype") || Number(state.voxtypeBytes || 0) > 0 }
  function voxtypeSize() {
    var gb = Number(state.voxtypeBytes || 0) / 1e9
    return gb >= 1 ? gb.toFixed(1) + " GB" : Math.max(1, Math.round(gb * 1000)) + " MB"
  }
  function offerBraveRemoval(browserName) {
    removal = { step: "browser", opt: "brave-origin", title: "Uninstall Brave Origin?",
      body: function() { return (browserName || "Your new browser") + " is now your default browser. Would you like to uninstall Brave Origin?" },
      keep: "Keep Brave Origin", remove: "Uninstall Brave Origin", busy: "Removing Brave Origin…",
      done: "Welcome moves on once it's removed.",
      command: ["kaizian-launch-floating-terminal-with-presentation", "kaizian-remove-browser", "brave-origin"] }
  }
  function offerVoxtypeRemoval() {
    // Off with the files on disk: use them, free the space, or knowingly keep them for later.
    removal = { step: "dictation", opt: "voxtype", title: "Enable or delete Voxtype?",
      body: function() { return "Dictation is off, but Voxtype and its Parakeet speech model are on this computer, taking "
        + root.voxtypeSize() + ". Enable dictation with them, delete them, or keep them for later? Deleted, choosing Voxtype later, here or in Settings > Defaults, downloads them again." },
      keep: "Enable Voxtype", keepAction: function() { root.removal = null; root.pick("voxtype"); root.next() },
      leave: "Keep Voxtype (Disabled)",
      remove: "Delete Voxtype", busy: "Deleting Voxtype…",
      done: "Welcome moves on once it's deleted.",
      command: ["kaizian-launch-floating-terminal-with-presentation", "kaizian-remove-dictation-voxtype"] }
  }
  function removalDone() {
    if (!removal) return false
    return removal.opt === "voxtype" ? !voxtypeOnDisk() : !installed(removal.step, removal.opt)
  }

  function nameFor(stepId, opt) {
    if (stepId === "layout") {
      for (var k = 0; k < layoutPresets.length; k++)
        if (layoutPresets[k].id === opt) return layoutPresets[k].name
      return opt
    }
    for (var i = 0; i < allSteps.length; i++) {
      if (allSteps[i].id !== stepId) continue
      var o = allSteps[i].options || []
      for (var j = 0; j < o.length; j++) if (o[j].id === opt) return o[j].name
    }
    return opt
  }
  function current(stepId) { return (state[stepId] || {}).current || "" }
  function currentWindowMode() { return String(state.windowMode || "dwindle") }
  function currentBarStyle() { return state.barFloating === false ? "pinned" : "floating" }
  function currentBarIconSize() { return String(state.barIconSize || "compact") }
  // Circles are in the theme's tones; in red, yellow and green they show as a style of their
  // own here: "circles-classic".
  function currentButtonStyle() {
    var style = String(state.titleBarStyle || "kaizian")
    return style === "circles" && state.titleBarColors === "classic" ? "circles-classic" : style
  }
  function currentButtonCorner() { return String(state.titleBarCorner || "right") }
  function installed(stepId, opt) { return !!(((state[stepId] || {}).installed || {})[opt]) }
  function pickedFor(stepId) {
    if (picked[stepId] !== undefined) return picked[stepId]
    return current(stepId)
  }
  function pickedWindowMode() {
    if (picked._windowMode !== undefined) return picked._windowMode
    return currentWindowMode()
  }
  function pickedBarStyle() {
    if (picked._barStyle !== undefined) return picked._barStyle
    return currentBarStyle()
  }
  function pickedBarIconSize() {
    if (picked._barIconSize !== undefined) return picked._barIconSize
    return currentBarIconSize()
  }
  function pickedButtonStyle() {
    if (picked._buttonStyle !== undefined) return picked._buttonStyle
    return currentButtonStyle()
  }
  function pickedButtonCorner() {
    if (picked._buttonCorner !== undefined) return picked._buttonCorner
    return currentButtonCorner()
  }
  function pick(opt) {
    var p = Object.assign({}, picked); p[step.id] = opt; picked = p
  }
  // The cards a key can move the pick along on this page: a choice page's
  // options, or the layout page's presets, which take effect as they are
  // picked, as clicking one does. Pages with no cards answer false, so the
  // key goes on to whatever else wants it.
  function moveChoice(delta) {
    if (applying !== "" || removal) return false
    var ids = []
    if (step.id === "layout") for (var k = 0; k < layoutPresets.length; k++) ids.push(String(layoutPresets[k].id))
    else if (step.options) for (var i = 0; i < step.options.length; i++) ids.push(String(step.options[i].id))
    if (ids.length < 2) return false
    var now = step.id === "layout" ? String(pickedFor("layout") || "kaizian") : String(pickedFor(step.id))
    var at = ids.indexOf(now)
    var to = at < 0 ? (delta > 0 ? 0 : ids.length - 1) : (at + delta + ids.length) % ids.length
    if (step.id === "layout") applyLayoutLive(ids[to]); else pick(ids[to])
    return true
  }
  function applyLayoutLive(presetId) {
    pick(presetId)
    var p = Object.assign({}, picked)
    if (presetId === "compact") p._barStyle = "floating"
    // A preset sets the title bar buttons' corner and style too (kaizian-layout apply).
    for (var k = 0; k < layoutPresets.length; k++) {
      if (layoutPresets[k].id !== presetId) continue
      p._buttonCorner = layoutPresets[k].corner
      p._buttonStyle = layoutPresets[k].buttonStyle
    }
    picked = p
    layoutProc.command = ["kaizian-layout", "apply", presetId]
    layoutProc.running = true
  }
  function applyWindowModeLive(mode) {
    var p = Object.assign({}, picked); p._windowMode = mode; picked = p
    windowModeProc.command = ["kaizian-layout", "window-mode", mode]
    windowModeProc.running = true
  }
  function applyBarStyleLive(style) {
    var p = Object.assign({}, picked); p._barStyle = style; picked = p
    barStyleProc.command = ["kaizian-layout", "bar", "style", style]
    barStyleProc.running = true
  }
  function applyBarIconSizeLive(size) {
    var p = Object.assign({}, picked); p._barIconSize = size; picked = p
    barIconSizeProc.command = ["kaizian-layout", "bar", "icon-size", size]
    barIconSizeProc.running = true
  }
  function applyButtonStyleLive(style) {
    var p = Object.assign({}, picked); p._buttonStyle = style; picked = p
    // Circles also set their colors: tones of the theme's accent, or its red, yellow and green.
    var circles = style === "circles-classic" ? "classic" : style === "circles" ? "theme" : ""
    buttonStyleProc.command = ["bash", "-c", "kaizian-layout titlebar style \"$1\" && { [ -z \"$2\" ] || kaizian-layout titlebar colors \"$2\"; }",
      "welcome", circles !== "" ? "circles" : style, circles]
    buttonStyleProc.running = true
  }
  function applyButtonCornerLive(corner) {
    var p = Object.assign({}, picked); p._buttonCorner = corner; picked = p
    buttonCornerProc.command = ["kaizian-layout", "titlebar", "corner", corner]
    buttonCornerProc.running = true
  }
  function layoutOptionValue(key) {
    if (key === "windowMode") return pickedWindowMode()
    if (key === "barStyle") return pickedBarStyle()
    if (key === "barIconSize") return pickedBarIconSize()
    if (key === "buttonStyle") return pickedButtonStyle()
    if (key === "buttonCorner") return pickedButtonCorner()
    return ""
  }
  function applyLayoutOption(key, value) {
    if (key === "windowMode") applyWindowModeLive(value)
    else if (key === "barStyle") applyBarStyleLive(value)
    else if (key === "barIconSize") applyBarIconSizeLive(value)
    else if (key === "buttonStyle") applyButtonStyleLive(value)
    else if (key === "buttonCorner") applyButtonCornerLive(value)
  }
  function refresh() { stateProc.running = true }

  // The last page's next steps: the guide first, then what still applies here.
  readonly property var nextSteps: {
    var list = []
    // Live, the way to keep it comes first.
    if (live)
      list.push({ glyph: "\uf0a0", title: "Install Kaizian", note: "Put it on this computer's disk, to keep it.", command: ["kaizian-live-install"] })
    list = list.concat([
      { glyph: "\uf02d", title: "Read the user guide", note: "Keybindings, defaults, and where every setting lives.", command: ["kaizian-launch-manual"] },
      { glyph: "\uf11c", title: "Learn the keybindings", note: "Super + K lists them all.", command: ["kaizian-menu-keybindings"] },
      { glyph: "\uf1fc", title: "Try another theme", note: "Super + Ctrl + T, any time.", command: ["kaizian-shell", "shell", "summon", "kaizian.image-picker", "{\"source\":\"themes\"}"] }
    ])
    if (state.online === false)
      list.push({ glyph: "\uf1eb", title: "Connect to Wi-Fi", note: "For updates and new apps.", command: ["kaizian-shell", "shell", "toggle", "kaizian.network"] })
    if (state.fingerprint === true)
      list.push({ glyph: "\uf577", title: "Set up fingerprint", note: "Unlock and sudo with a touch.", command: ["kaizian-setup-security-fingerprint"] })
    list.push({ glyph: "\uf013", title: "Open Settings", note: "Everything else, in one place.", command: ["kaizian-settings"] })
    return list
  }
  // Starts something of its own, detached, so closing Welcome leaves it running.
  function launch(cmd) { Quickshell.execDetached(cmd) }
  // The live page's Install Kaizian: the same installer as the menu's and the launcher's, full
  // screen; Welcome steps aside for it.
  function installNow() { launch(["kaizian-live-install"]); Qt.quit() }
  // What Enter and the accent button do on this page.
  function primary() {
    if (step.id === "done") Qt.quit()
    else if (step.id === "live") installNow()
    else next()
  }
  readonly property string primaryLabel: step.id === "welcome" ? "Get started" : step.id === "done" ? "Close"
    : step.id === "live" ? "Install Kaizian" : "Continue"

  function next() {
    if (!step.command) { go(index + 1); return }
    var choice = pickedFor(step.id)
    // Dictation already off, with Voxtype still on disk (a new install has it, off).
    if (step.id === "dictation" && choice === "none" && choice === current(step.id) && voxtypeOnDisk()) {
      offerVoxtypeRemoval(); return
    }
    if (choice === "" || choice === current(step.id)) { go(index + 1); return }
    applying = choice; waited = 0; applyFailed = false
    applyProc.command = step.id === "agent"
      ? (choice === "none" ? [step.command, "off"] : [step.command, "use", choice])
      : [step.command, choice]
    applyProc.running = true
    watch.start()
  }
  function go(i) {
    applying = ""; removal = null; removing = false; watch.stop()
    index = Math.max(0, Math.min(steps.length - 1, i))
    if (step.id === "done") markDone.running = true
  }
  function keepInstalled() {
    removal = null; removing = false; watch.stop()
    go(index + 1)
  }
  function removeOffered() {
    if (removing || !removal) return
    removing = true; waited = 0
    removeProc.command = removal.command
    removeProc.running = true
    watch.start()
  }

  // Which walk this is, asked before the window shows so the live page is the first one seen.
  Process {
    id: stepsProc
    command: ["bash", root.helper, "steps"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var answer = JSON.parse(text)
          if (answer && Array.isArray(answer.steps)) root.liveSteps = answer.steps
        } catch (e) {}
        root.stepsReady()
      }
    }
  }
  // Should it not answer, the full walk after a second rather than no window.
  Timer { id: stepsLate; interval: 1500; running: true; onTriggered: root.stepsReady() }
  function stepsReady() {
    if (stepsKnown) return
    stepsKnown = true; stepsLate.stop()
    // KAIZIAN_WELCOME_PAGE=<step id> opens on that page (for checking a page by itself).
    var page = Quickshell.env("KAIZIAN_WELCOME_PAGE") || ""
    for (var i = 0; i < steps.length; i++) if (steps[i].id === page) index = i
    if (showAsked) window.visible = true
  }

  Process {
    id: stateProc
    command: ["bash", root.helper]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var next = JSON.parse(text)
          if (next && typeof next === "object") { root.state = next; root.loaded = true }
        } catch (e) {}
        // A choice taken (in its terminal, perhaps): offer to remove Brave Origin
        // when switching away from it, otherwise move on to the next page.
        if (root.applying !== "" && root.current(root.step.id) === root.applying) {
          if (root.step.id === "browser" && root.applying !== "brave-origin" && root.installed("browser", "brave-origin")) {
            const switchedTo = root.nameFor("browser", root.applying)
            root.applying = ""; watch.stop()
            root.offerBraveRemoval(switchedTo)
          } else if (root.step.id === "dictation" && root.applying === "none" && root.voxtypeOnDisk()) {
            root.applying = ""; watch.stop()
            root.offerVoxtypeRemoval()
          } else {
            root.go(root.index + 1)
          }
        } else if (root.removing && root.removalDone()) {
          root.removing = false; root.removal = null; watch.stop()
          root.go(root.index + 1)
        }
      }
    }
  }
  // The choice's command has returned: read the state at once rather than at the
  // next tick, and a failure is reported instead of polled for ever.
  Process {
    id: applyProc
    onExited: function(code) {
      if (root.applying === "") return
      if (code !== 0) root.applyFailed = true
      if (!stateProc.running) root.refresh()
    }
  }
  Process { id: removeProc }
  Process { id: layoutProc; onExited: root.refresh() }
  Process { id: windowModeProc; onExited: root.refresh() }
  Process { id: barStyleProc; onExited: root.refresh() }
  Process { id: barIconSizeProc; onExited: root.refresh() }
  Process { id: buttonStyleProc; onExited: root.refresh() }
  Process { id: buttonCornerProc; onExited: root.refresh() }
  Process { id: markDone; command: ["bash", "-c", "mkdir -p \"$(dirname \"$1\")\" && touch \"$1\"", "welcome", root.doneFile] }
  // While a choice installs in its terminal, ask again every two seconds.
  Timer {
    id: watch
    interval: 2000; repeat: true
    onTriggered: { root.waited += 2; if (!stateProc.running) root.refresh() }
  }

  Component.onCompleted: {
    stepsProc.running = true
    if (Quickshell.env("KAIZIAN_WELCOME_CONFIRM_BRAVE") === "1") {
      offerBraveRemoval(nameFor("browser", Quickshell.env("KAIZIAN_WELCOME_SWITCHED") || "firefox"))
    }
    if (Quickshell.env("KAIZIAN_WELCOME_CONFIRM_VOXTYPE") === "1") offerVoxtypeRemoval()
    refresh()
  }

  function show() { showAsked = true; if (stepsKnown) window.visible = true }

  // A key, drawn as Settings draws one (its ui/KeyCap.qml).
  component KeyCap: Rectangle {
    id: cap
    property string key: ""
    implicitWidth: Math.max(Style.space(18), capLabel.implicitWidth + Style.space(10))
    implicitHeight: Style.space(18)
    radius: appPalette.chipRadius
    color: root.shade(0.11)
    Text {
      id: capLabel
      anchors.centerIn: parent
      text: cap.key
      color: root.shade(0.8)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }
  }

  FloatingWindow {
    id: window
    visible: false
    title: "Welcome"
    color: root.background
    implicitWidth: root.px(1040)
    // The page, with Settings' title strip above it and the keys below. Under 725 px, so
    // it fits a 1366x768 or 1280x800 screen under the bar.
    implicitHeight: root.px(720)
    onVisibleChanged: if (!visible) Qt.quit()

    Item {
      anchors.fill: parent
      focus: true
      Keys.onPressed: function(event) {
        if (root.removal) {
          // Escape on Enable-or-delete decides neither: back to the page.
          if (event.key === Qt.Key_Escape) {
            if (root.removal.keepAction && !root.removing) root.removal = null
            else root.keepInstalled()
            event.accepted = true
          }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { event.accepted = true }
          return
        }
        if (event.key === Qt.Key_Escape) { Qt.quit(); event.accepted = true }
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          // The primary button's own action: Close on the last page, Install on the live one.
          root.primary()
          event.accepted = true
        }
        // The arrows and Tab move the pick along the page's cards, as a click
        // would: Right, Down and Tab to the next card, Left, Up and Shift+Tab
        // to the one before, around the ends. Enter then takes it.
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
          if (root.moveChoice(1)) event.accepted = true
        }
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
          if (root.moveChoice(-1)) event.accepted = true
        }
        else if (event.key === Qt.Key_Backspace && root.index > 0 && root.step.id !== "done") {
          root.go(root.index - 1); event.accepted = true
        }
      }

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

      // The strip above the window, as Settings has it: what this window is, and Esc.
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.spacing.controlHeight + Style.space(8)
        color: root.chrome
        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          text: "Welcome"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
          font.bold: true
        }
        KeyCap {
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          key: "esc"
        }
      }
      Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Style.spacing.hairline; color: root.hairline }

      RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        // What is left between the two strips, whatever the page holds: on a screen
        // shorter than the window, the page is cut short rather than the keys pushed off.
        Layout.minimumHeight: 0
        Layout.preferredHeight: 0
        clip: true
        spacing: 0

        // ---- the steps -------------------------------------------------------
        Rectangle {
          Layout.fillHeight: true
          Layout.preferredWidth: root.px(260)
          color: root.surface
          Column {
            anchors.fill: parent
            anchors.margins: root.px(28)
            spacing: root.px(6)
            // The mark beside the full wordmark, in the theme's colors.
            Item {
              width: parent.width
              height: rowLogo.height + root.px(22)
              LockupRow {
                id: rowLogo
                color: root.accent
                textColor: root.foreground
                width: parent.width - root.px(8)
                height: width * implicitHeight / implicitWidth
              }
            }
            Repeater {
              model: root.steps
              // As Settings draws its sidebar: the current one filled with the accent.
              delegate: Rectangle {
                id: stepRow
                required property var modelData
                required property int index
                readonly property bool current: stepRow.index === root.index
                width: parent ? parent.width : 0
                height: Style.spacing.controlHeight + Style.space(4)
                radius: Style.cornerRadius
                color: stepRow.current ? root.accent : (stepMouse.containsMouse ? root.hover : "transparent")
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  x: Style.space(11)
                  text: stepRow.modelData.title
                  color: stepRow.current ? root.textOnAccent : (stepRow.index < root.index ? root.foreground : root.muted)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.right: parent.right
                  anchors.rightMargin: root.px(12)
                  visible: !!stepRow.modelData.command || stepRow.modelData.id === "layout"
                  text: root.nameFor(stepRow.modelData.id, root.pickedFor(stepRow.modelData.id))
                  color: stepRow.current ? appPalette.onAccentWash(0.8) : root.muted
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea { id: stepMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.go(stepRow.index) }
              }
            }
          }
        }

        // ---- the page --------------------------------------------------------
        ColumnLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          Layout.margins: root.px(32)
          spacing: root.px(18)

          // The full logo opens and closes the walk, in the theme's colors.
          LockupStacked {
            visible: root.step.id === "welcome" || root.step.id === "done" || root.step.id === "live"
            color: root.accent
            textColor: root.foreground
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: root.px(8)
            Layout.bottomMargin: root.px(14)
            Layout.preferredHeight: root.px(150)
            Layout.preferredWidth: Layout.preferredHeight * implicitWidth / implicitHeight
          }
          Text {
            Layout.fillWidth: true
            horizontalAlignment: (root.step.id === "welcome" || root.step.id === "done" || root.step.id === "live") ? Text.AlignHCenter : Text.AlignLeft
            text: root.step.id === "live" ? "You're trying Kaizian" :
                  root.step.id === "welcome" ? ("Welcome" + (root.state.user ? ", " + root.state.user : "")) :
                  root.step.id === "done" ? "You're all set" : root.step.title
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.display
            font.weight: Font.DemiBold
          }
          Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            horizontalAlignment: (root.step.id === "welcome" || root.step.id === "done" || root.step.id === "live") ? Text.AlignHCenter : Text.AlignLeft
            color: root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            text: root.step.id === "live"
              ? "Nothing is saved: everything you change is kept in memory and lost at shutdown. Install Kaizian to keep it, or carry on trying: the layout is next, and the menu's first row installs at any time."
              : root.step.id === "done" && root.live
              ? "That's the tour. Everything here is lost at shutdown: install Kaizian to keep it. The installed system's Welcome then asks for your browser, editor and other apps."
              : root.step.id === "welcome"
              ? "Let's choose the apps you work with: your browser, file manager, terminal, shell, editor, media player, image viewer, AI agent and dictation. Kaizian has picked a default for each; keep it, or choose another and Kaizian installs it. You can change any of them later from Setup > Defaults in the menu, or in Settings."
              : root.step.id === "done"
              ? "Your defaults are set; change them any time in Settings. A few things to try next. Welcome won't open by itself again; find it in the app launcher."
              : root.step.lead
          }

          // The user guide, offered on the first page, and the network the apps install over.
          ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            visible: root.step.id === "welcome"
            spacing: root.px(12)

            Rectangle {
              Layout.alignment: Qt.AlignHCenter
              Layout.preferredHeight: root.px(40)
              Layout.preferredWidth: guideLink.implicitWidth + root.px(36)
              radius: appPalette.pillRadius
              color: guideHover.containsMouse ? root.hover : root.card
              border.width: 1
              border.color: root.hairline
              Text {
                id: guideLink
                anchors.centerIn: parent
                text: "New to Kaizian? Read the user guide  \u2192"
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.subtitle
                font.weight: Font.DemiBold
              }
              MouseArea { id: guideHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.launch(["kaizian-launch-manual"]) }
            }

            Rectangle {
              Layout.fillWidth: true
              visible: root.loaded && root.state.online === false
              Layout.preferredHeight: offlineRow.implicitHeight + root.px(24)
              radius: appPalette.cardRadius
              color: root.card
              border.width: 1
              border.color: root.accent
              RowLayout {
                id: offlineRow
                anchors.fill: parent
                anchors.margins: root.px(12)
                spacing: root.px(12)
                Text {
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                  text: "You're offline. Connect to a network first, so Kaizian can install the apps you choose."
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
                Rectangle {
                  Layout.preferredHeight: root.px(34)
                  Layout.preferredWidth: connectLabel.implicitWidth + root.px(28)
                  radius: appPalette.chipRadius
                  color: connectHover.containsMouse ? Qt.lighter(root.accent, 1.12) : root.accent
                  Text { id: connectLabel; anchors.centerIn: parent; text: "Connect"; color: root.textOnAccent; font.family: root.fontFamily; font.pixelSize: Style.font.subtitle; font.weight: Font.DemiBold }
                  MouseArea { id: connectHover; anchors.fill: parent; hoverEnabled: true; onClicked: root.launch(["kaizian-shell", "shell", "toggle", "kaizian.network"]) }
                }
              }
            }
          }

          // The live page: a warning when memory is short (kaizian-live-session's words).
          Rectangle {
            Layout.fillWidth: true
            visible: root.step.id === "live" && String(root.state.memory || "") !== ""
            Layout.preferredHeight: memoryText.implicitHeight + root.px(24)
            radius: appPalette.cardRadius
            color: root.card
            border.width: 1
            border.color: root.accent
            Text {
              id: memoryText
              anchors.fill: parent
              anchors.margins: root.px(12)
              wrapMode: Text.WordWrap
              text: String(root.state.memory || "")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
            }
          }

          // What the first-login notifications used to offer, as one set of next steps.
          GridLayout {
            Layout.fillWidth: true
            visible: root.step.id === "done"
            columns: 2
            columnSpacing: root.px(10)
            rowSpacing: root.px(10)
            Repeater {
              model: root.nextSteps
              delegate: Rectangle {
                id: tile
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.columnSpan: tile.index === 0 ? 2 : 1
                Layout.preferredHeight: tileCol.implicitHeight + root.px(26)
                radius: appPalette.cardRadius
                color: tile.index === 0
                  ? (tileHover.containsMouse ? Qt.lighter(root.accent, 1.12) : root.accent)
                  : (tileHover.containsMouse ? root.hover : root.card)
                border.width: 1
                border.color: tile.index === 0 ? root.accent : root.hairline
                RowLayout {
                  anchors.fill: parent
                  anchors.margins: root.px(13)
                  spacing: root.px(12)
                  Text {
                    text: tile.modelData.glyph
                    color: tile.index === 0 ? root.textOnAccent : root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.display
                    Layout.preferredWidth: root.px(28)
                    horizontalAlignment: Text.AlignHCenter
                  }
                  ColumnLayout {
                    id: tileCol
                    Layout.fillWidth: true
                    spacing: root.px(2)
                    Text {
                      Layout.fillWidth: true
                      text: tile.modelData.title
                      color: tile.index === 0 ? root.textOnAccent : root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.title
                      font.weight: Font.DemiBold
                      elide: Text.ElideRight
                    }
                    Text {
                      Layout.fillWidth: true
                      text: tile.modelData.note
                      color: tile.index === 0 ? appPalette.onAccentWash(0.8) : root.muted
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      wrapMode: Text.WordWrap
                    }
                  }
                }
                MouseArea { id: tileHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.launch(tile.modelData.command) }
              }
            }
          }

          // Zorin-style System Layout picker (4x2 preset grid + Window, Bar style & icon size,
          // the title bar buttons' style and corner).
          // Five rows of choices under the cards: kept tight so the page fits the window.
          ColumnLayout {
            Layout.fillWidth: true
            visible: root.step.id === "layout"
            spacing: root.px(6)

            GridLayout {
              Layout.fillWidth: true
              columns: 4
              columnSpacing: root.px(10)
              rowSpacing: root.px(8)

              Repeater {
                model: root.layoutPresets
                delegate: LayoutPreviewCard {
                  required property var modelData
                  Layout.fillWidth: true
                  Layout.preferredHeight: root.px(106)
                  layoutId: String(modelData.id)
                  title: String(modelData.name)
                  tagline: String(modelData.tagline)
                  selected: (root.pickedFor("layout") || "kaizian") === String(modelData.id)
                  foregroundColor: root.foreground
                  surfaceColor: root.surface
                  accentColor: root.accent
                  fontFamily: root.fontFamily
                  onPicked: function(id) { root.applyLayoutLive(id) }
                }
              }
            }

            Repeater {
              model: [
                {
                  key: "windowMode",
                  title: "Window behavior",
                  desc: "Kaizian defaults to tiling windows across every layout.",
                  opts: [
                    { id: "dwindle", label: "Tiling (Default)" },
                    { id: "floating", label: "Floating" }
                  ]
                },
                {
                  key: "barStyle",
                  title: "Bar style",
                  desc: "Float off the screen edge like a window, or pin flush to the edge.",
                  opts: [
                    { id: "floating", label: "Floating (Default)" },
                    { id: "pinned", label: "Pinned to edge" }
                  ]
                },
                {
                  key: "barIconSize",
                  title: "Bar icon size",
                  desc: "Adjust bar height and icon size across the panel.",
                  opts: [
                    { id: "compact", label: "Compact (Default)" },
                    { id: "medium", label: "Medium" },
                    { id: "large", label: "Large" }
                  ]
                },
                {
                  key: "buttonStyle",
                  title: "Window buttons",
                  desc: "Circles follow the theme; classic ones are red, yellow, green.",
                  opts: [
                    { id: "kaizian", label: "Kaizian (Default)" },
                    { id: "circles", label: "Circles" },
                    { id: "circles-classic", label: "Classic circles" },
                    { id: "gnome", label: "GNOME" }
                  ]
                },
                {
                  key: "buttonCorner",
                  title: "Buttons corner",
                  desc: "Which end of the title bar they sit at. On the left they run as on macOS.",
                  opts: [
                    { id: "right", label: "Right (Default)" },
                    { id: "left", label: "Left" }
                  ]
                }
              ]

              delegate: RowLayout {
                id: optRow
                required property var modelData
                Layout.fillWidth: true
                spacing: root.px(12)

                Column {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: root.px(2)
                  Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: optRow.modelData.title
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.subtitle
                    font.weight: Font.Medium
                  }
                  Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: optRow.modelData.desc
                    color: root.muted
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }
                }

                Row {
                  spacing: root.px(6)
                  Repeater {
                    model: optRow.modelData.opts
                    delegate: Rectangle {
                      id: pillBtn
                      required property var modelData
                      readonly property bool chosen: root.layoutOptionValue(optRow.modelData.key) === String(pillBtn.modelData.id)
                      height: root.px(30)
                      width: pillLabel.implicitWidth + root.px(22)
                      radius: appPalette.chipRadius
                      color: pillBtn.chosen ? root.tint(0.18) : (pillHover.containsMouse ? root.hover : root.card)
                      border.width: pillBtn.chosen ? 2 : 1
                      border.color: pillBtn.chosen ? root.accent : root.hairline
                      Text {
                        id: pillLabel
                        anchors.centerIn: parent
                        text: pillBtn.modelData.label
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.body
                        font.weight: pillBtn.chosen ? Font.DemiBold : Font.Normal
                      }
                      MouseArea {
                        id: pillHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.applyLayoutOption(optRow.modelData.key, String(pillBtn.modelData.id))
                      }
                    }
                  }
                }
              }
            }
          }

          // Options, two columns of cards.
          GridLayout {
            Layout.fillWidth: true
            visible: !!root.step.options
            columns: (root.step.options || []).length > 9 ? 3 : 2
            columnSpacing: root.px(12)
            rowSpacing: (root.step.options || []).length > 9 ? root.px(8) : root.px(12)
            Repeater {
              model: root.step.options || []
              delegate: Rectangle {
                id: card
                required property var modelData
                readonly property bool chosen: root.pickedFor(root.step.id) === card.modelData.id
                readonly property bool isDefault: root.current(root.step.id) === card.modelData.id
                readonly property bool have: root.installed(root.step.id, card.modelData.id)
                Layout.fillWidth: true
                Layout.preferredHeight: (root.step.options || []).length > 9 ? root.px(56) : root.px(66)
                radius: appPalette.cardRadius
                color: card.chosen ? root.tint(0.16) : (hover.containsMouse ? root.hover : root.card)
                border.width: card.chosen ? 2 : 1
                border.color: card.chosen ? root.accent : root.hairline
                Column {
                  anchors.left: parent.left
                  anchors.right: badge.left
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: root.px(16)
                  anchors.rightMargin: root.px(8)
                  spacing: root.px(4)
                  Text {
                    text: card.modelData.name
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    font.weight: Font.Medium
                  }
                  Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: card.modelData.note
                    color: root.muted
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Text {
                  id: badge
                  anchors.right: parent.right
                  anchors.rightMargin: root.px(16)
                  anchors.verticalCenter: parent.verticalCenter
                  text: card.isDefault ? "Current" : card.modelData.id === "none" ? "" : (card.have ? "Installed" : "Installs")
                  color: card.isDefault ? root.accent : root.muted
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: hover
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: root.pick(card.modelData.id)
                  onDoubleClicked: { root.pick(card.modelData.id); root.next() }
                }
              }
            }
          }

          Item { Layout.fillHeight: true }

          // What is happening with a choice being applied.
          Text {
            Layout.fillWidth: true
            visible: root.applying !== ""
            wrapMode: Text.WordWrap
            color: root.accent
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            text: root.applyFailed ? "That did not take: " + root.nameFor(root.step.id, root.applying) + " could not be set up. Pick again, or skip."
                : root.waited < 4 ? "Setting up " + root.nameFor(root.step.id, root.applying) + "…"
                : root.waited < 90 ? "Finish in the terminal that opened (it may ask for your password). Welcome moves on once it's done. " + root.waited + " s so far."
                : "Still waiting after " + root.waited + " s. If that terminal is closed, nothing more will happen: pick again, or skip."
          }

          // ---- buttons ---------------------------------------------------------
          RowLayout {
            Layout.fillWidth: true
            spacing: root.px(10)
            Repeater {
              model: [
                { label: "Back", show: root.index > 0 && root.step.id !== "done", act: function() { root.go(root.index - 1) } },
                { label: "Keep trying", show: root.step.id === "live", act: function() { root.go(root.index + 1) } },
                { label: root.applying !== "" ? "Continue anyway" : "Skip", show: !!root.step.command, act: function() { root.go(root.index + 1) } }
              ]
              delegate: Rectangle {
                id: btn
                required property var modelData
                visible: btn.modelData.show
                Layout.preferredHeight: root.px(42)
                Layout.preferredWidth: label.implicitWidth + root.px(36)
                radius: appPalette.chipRadius
                color: btnHover.containsMouse ? root.hover : "transparent"
                border.width: 1
                border.color: root.hairline
                Text { id: label; anchors.centerIn: parent; text: btn.modelData.label; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.subtitle }
                MouseArea { id: btnHover; anchors.fill: parent; hoverEnabled: true; onClicked: btn.modelData.act() }
              }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
              Layout.preferredHeight: root.px(42)
              Layout.preferredWidth: primary.implicitWidth + root.px(44)
              radius: appPalette.chipRadius
              color: primaryHover.containsMouse ? Qt.lighter(root.accent, 1.12) : root.accent
              opacity: root.applying !== "" ? 0.5 : 1
              Text {
                id: primary
                anchors.centerIn: parent
                text: root.primaryLabel
                color: root.textOnAccent
                font.family: root.fontFamily
                font.pixelSize: Style.font.subtitle
                font.weight: Font.DemiBold
              }
              MouseArea {
                id: primaryHover
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.applying === ""
                onClicked: root.primary()
              }
            }
          }
        }
      }

      Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Style.spacing.hairline; color: root.hairline }

      // The keys, along the foot as in Settings.
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.spacing.controlHeight + Style.space(4)
        color: root.chrome
        Row {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(18)
          Repeater {
            model: (root.step.id === "layout" || !!root.step.options ? [{ key: "\u2190\u2192", label: "Pick" }] : []).concat([
              { key: "enter", label: root.primaryLabel },
              { key: "esc", label: "Close" }
            ])
            delegate: Row {
              id: hint
              required property var modelData
              spacing: Style.space(5)
              KeyCap { anchors.verticalCenter: parent.verticalCenter; key: hint.modelData.key }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: hint.modelData.label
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

      // ---- offer to delete what a choice left unused (Brave Origin, Voxtype) -----
      Rectangle {
        anchors.fill: parent
        visible: root.removal !== null
        color: Qt.rgba(0, 0, 0, 0.55)
        z: 10

        MouseArea { anchors.fill: parent }

        Rectangle {
          anchors.centerIn: parent
          width: root.px(root.removal && root.removal.leave ? 620 : 460)
          height: modalCol.implicitHeight + root.px(48)
          radius: appPalette.cardRadius
          color: root.background
          border.width: 1
          border.color: root.hairline

          ColumnLayout {
            id: modalCol
            anchors.fill: parent
            anchors.margins: root.px(24)
            spacing: root.px(14)

            Text {
              Layout.fillWidth: true
              text: root.removal ? root.removal.title : ""
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.weight: Font.DemiBold
            }

            Text {
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
              color: root.muted
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              text: root.removal ? root.removal.body() : ""
            }

            Text {
              Layout.fillWidth: true
              visible: root.removing
              wrapMode: Text.WordWrap
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              text: !root.removal ? "" : root.waited < 4
                ? root.removal.busy
                : "Finish in the terminal that opened (it may ask for your password). " + root.removal.done
            }

            RowLayout {
              Layout.fillWidth: true
              Layout.topMargin: root.px(6)
              spacing: root.px(10)

              Item { Layout.fillWidth: true }

              Rectangle {
                visible: !!(root.removal && root.removal.leave) && !root.removing
                Layout.preferredHeight: root.px(40)
                Layout.preferredWidth: leaveLabel.implicitWidth + root.px(32)
                radius: appPalette.chipRadius
                color: leaveHover.containsMouse ? root.hover : "transparent"
                border.width: 1
                border.color: root.hairline
                Text {
                  id: leaveLabel
                  anchors.centerIn: parent
                  text: root.removal && root.removal.leave ? root.removal.leave : ""
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
                MouseArea {
                  id: leaveHover
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: root.keepInstalled()
                }
              }

              Rectangle {
                Layout.preferredHeight: root.px(40)
                Layout.preferredWidth: keepLabel.implicitWidth + root.px(32)
                radius: appPalette.chipRadius
                color: keepHover.containsMouse ? root.hover : "transparent"
                border.width: 1
                border.color: root.hairline
                Text {
                  id: keepLabel
                  anchors.centerIn: parent
                  text: root.removing ? "Continue anyway" : (root.removal ? root.removal.keep : "")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
                MouseArea {
                  id: keepHover
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: !root.removing && root.removal && root.removal.keepAction ? root.removal.keepAction() : root.keepInstalled()
                }
              }

              Rectangle {
                Layout.preferredHeight: root.px(40)
                Layout.preferredWidth: removeLabel.implicitWidth + root.px(36)
                radius: appPalette.chipRadius
                color: removeHover.containsMouse && !root.removing ? Qt.lighter(root.accent, 1.12) : root.accent
                opacity: root.removing ? 0.5 : 1
                Text {
                  id: removeLabel
                  anchors.centerIn: parent
                  text: root.removal ? root.removal.remove : ""
                  color: root.textOnAccent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.weight: Font.DemiBold
                }
                MouseArea {
                  id: removeHover
                  anchors.fill: parent
                  hoverEnabled: true
                  enabled: !root.removing
                  onClicked: root.removeOffered()
                }
              }

              // With the spacer before the buttons, the row is centered.
              Item { Layout.fillWidth: true }
            }
          }
        }
      }
    }
  }
}
