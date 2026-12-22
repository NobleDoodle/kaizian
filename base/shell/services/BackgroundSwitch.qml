import QtQuick
import Quickshell
import Quickshell.Io

// Sequence a background change. A plain change moves the link and hands the
// background service the new still. A theme switch holds the outgoing frame
// under BackgroundIntro's cover; the new still goes in beneath it and the cover
// opens with the ordinary cut. Each step waits on the event that allows it, so
// the commands that start a change only hand it over.
Item {
  id: root

  property var intro: null
  readonly property var backgroundService: intro ? intro.backgroundService : null
  readonly property string home: Quickshell.env("HOME")
  readonly property string backgroundLink: home + "/.local/state/kaizian/current/background"
  readonly property string transitionCache: home + "/.cache/kaizian/background-transitions"
  readonly property string themeSetLock: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/kaizian-theme-set.lock"

  // The change in progress, named by its cover's token.
  property string token: ""
  property string still: ""
  property bool started: false
  // Snapshots a theme switch made for its cover, removed once nothing shows
  // them.
  property var ownedCovers: []
  // A selection made while an earlier change is still covered or revealing
  // waits for it, since its outgoing frame would miss that change's cover.
  property string queuedPath: ""
  // A theme switch leaves Hyprland's reload to this service, which runs it
  // once the cover is down.
  property bool reloadPending: false
  // The link's next target while an earlier ln still runs, so the link always
  // ends on the latest selection.
  property string pendingLink: ""

  // A theme switch waits while this is set, so it cannot capture a frame from
  // under a cover or take over from a change still being set up.
  readonly property bool busy: !!intro && (intro.themeToken !== "" || intro.revealing)

  // The background the latest selection names. The link only moves once a
  // change is under way, so a selection still queued or covered is not there
  // yet.
  function selected() {
    if (queuedPath) return queuedPath
    if (token && intro && token === intro.themeToken) return still
    return backgroundService ? backgroundService.currentBackground : ""
  }

  // kaizian-theme-bg-set's selection. The second argument is a clip, which
  // nothing plays.
  function switchTo(path, clipPath) {
    path = String(path || "").trim()
    if (!path || !intro || !backgroundService) return "unavailable"
    if (busy) {
      queuedPath = path
    } else if (path !== backgroundService.currentBackground) {
      link(path)
      backgroundService.setBackground(path, false)
    }
    return "ok"
  }

  function link(target) {
    pendingLink = target
    if (!linkProc.running) startLink()
  }

  function startLink() {
    linkProc.target = pendingLink
    pendingLink = ""
    linkProc.command = ["ln", "-nsf", "--", linkProc.target, backgroundLink]
    linkProc.running = true
  }

  // A theme switch has put up its cover and repointed the link itself; the
  // still goes in beneath the cover, and Hyprland reloads after. The clip and
  // prepared arguments are kaizian-theme-set's; nothing plays a clip.
  function play(tok, stillPath, clipPath, preparedFlag) {
    reloadPending = true
    if (!intro || tok !== intro.themeToken) return "superseded"
    token = tok
    still = stillPath
    started = false
    own(intro.themeBackground)
    advance()
    return "ok"
  }

  function own(path) {
    var prefix = transitionCache + "/"
    if (!path || path.indexOf(prefix) !== 0) return
    var name = path.slice(prefix.length)
    if (!name || name === "." || name === ".." || name.indexOf("/") !== -1) return
    if (ownedCovers.indexOf(path) === -1)
      ownedCovers = ownedCovers.concat([path])
  }

  function advance() {
    if (!token || !intro || token !== intro.themeToken) return
    var coverStatus = intro.themeCoverStatus(token)
    if (coverStatus === "loading" || started) return
    started = true
    // With the background plugin disabled the cover still has to come down.
    if (backgroundService) backgroundService.setBackground(still, true)
    intro.finishTheme(token, true)
  }

  function settle() {
    if (busy) return
    if (reloadPending && !reloadLock.running) reloadLock.running = true
    var kept = []
    for (var path of ownedCovers) {
      if (path === intro.themeBackground) kept.push(path)
      else Quickshell.execDetached(["rm", "-f", "--", path])
    }
    ownedCovers = kept
    // The queued selection goes back through kaizian-theme-bg-set.
    if (queuedPath) {
      Quickshell.execDetached(["kaizian-theme-bg-set", queuedPath])
      queuedPath = ""
    }
  }

  // A reveal clears its token just before its animation starts, so settling
  // waits until both have changed.
  Connections {
    target: root.intro
    function onCoverPresented() { root.advance() }
    function onThemeTokenChanged() {
      // A theme switch taking the cover brings its own background.
      if (root.intro.themeToken && root.intro.themeToken !== root.token) root.queuedPath = ""
      Qt.callLater(root.settle)
    }
    function onRevealingChanged() { Qt.callLater(root.settle) }
  }

  // A theme switch holds this lock while it stages. The reload is decided
  // once the lock is taken and runs before it is released, so no new switch
  // can put up a cover between.
  Process {
    id: reloadLock
    command: ["flock", root.themeSetLock, "bash", "-c", 'echo locked; read -r go; [[ $go != reload ]] || exec kaizian-restart-hyprctl']
    stdinEnabled: true
    stdout: SplitParser {
      onRead: {
        var go = !root.busy
        if (go) root.reloadPending = false
        reloadLock.write(go ? "reload\n" : "wait\n")
      }
    }
    onExited: root.settle()
  }

  Process {
    id: linkProc
    property string target: ""
    onExited: {
      if (root.pendingLink) root.startLink()
    }
  }
}
