pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import "SwitcherModel.js" as SwitcherModel

// Alt-Tab: a grid of live window previews for every window the user has (all
// workspaces, all monitors, the minimized ones), most recently used first.
// The panel looks as Hyprland makes windows look: its corners follow
// decoration:rounding, its background the active window opacity, and it is
// see-through with Hyprland's blur behind it when blur is on.
Item {
  id: root

  property string kaizianPath: Quickshell.env("KAIZIAN_PATH")
  property var shell: null
  property var manifest: null
  readonly property string pluginId: "kaizian.msn-ctrl"

  property bool opened: false
  property bool loading: false
  property bool commitWhenReady: false
  // A quick tap sends `advance` and, on Alt's release, `commit` as two separate
  // calls. Should the commit arrive first, it is held this long and applied as
  // soon as the switcher opens, so a tap never leaves it standing open.
  readonly property int earlyCommitWindowMs: 400
  property real earlyCommitAt: 0
  property int pendingDirection: 1
  property int queuedDelta: 0
  property int selectedIndex: -1
  property int targetMonitorId: -1
  property string targetMonitorName: ""
  property int targetWorkspaceId: -1
  // "Only this workspace" (the bar entry's altTabOnlyThisWorkspace, which the
  // plugin service reads from shell.json), taken when the switcher opens: the active workspace's windows plus the minimized ones.
  property bool onlyWorkspace: false
  // "Scratchpad windows" (altTabScratchpads, on by default): off, windows on
  // special workspaces other than the minimized one are left out.
  property bool scratchpads: true
  readonly property var scope: ({
    onlyWorkspace: root.onlyWorkspace,
    scratchpads: root.scratchpads,
    workspace: root.targetWorkspaceId
  })
  property var clients: []
  property var desktopRows: []
  property var desktopCache: ({})
  // Commands resolve through root-owned directories only, never the PATH the
  // shell inherited, so nothing earlier in that PATH can stand in for them.
  readonly property string trustedPath: "/usr/local/bin:/usr/bin:/bin"
  // Every command runs through env with this PATH, so the command and all it
  // starts resolve there. A Process environment never arrives on Qt 6.8
  // (Debian 13), which cannot convert a JS object to its QVariantHash
  // ("Unable to assign QJSValue to QVariantHash"): the commands then ran
  // with the shell's own PATH.
  function trusted(command) { return ["/usr/bin/env", "PATH=" + root.trustedPath].concat(command) }
  property string modelError: ""

  // Hyprland's own look, read by the plugin service (at start, after every
  // config reload, and again each time the switcher opens).
  readonly property var lookService: root.shell && typeof root.shell.serviceFor === "function"
    ? root.shell.serviceFor(root.pluginId) : null
  readonly property var look: root.lookService && root.lookService.hyprLook
    ? root.lookService.hyprLook : SwitcherModel.DEFAULT_LOOK
  // See-through over blur, nearly opaque without, at the focused window
  // opacity (Style.panelAlpha, base/shell/Commons/HyprLook.js).
  readonly property real panelAlpha: Style.panelAlpha(true)

  readonly property color transparentColor: Util.alpha(Commons.Color.background, 0)
  readonly property color backgroundColor: Commons.Color.menu.background
  readonly property color foregroundColor: Commons.Color.menu.text
  readonly property color borderColor: Commons.Color.menu.border
  readonly property color scrimColor: Commons.Color.menu.scrim
  readonly property color accentColor: Commons.Color.accent
  // Effects > Gradient fades a surface toward its lower edge; flat otherwise.
  readonly property bool fade: Style.surfaceGradient === true
  readonly property color surfaceTopColor: Util.alpha(backgroundColor, panelAlpha)
  readonly property color surfaceBottomColor: Util.alpha(
    backgroundColor, fade ? panelAlpha * 0.86 : panelAlpha)
  readonly property color surfaceBorderColor: Util.alpha(foregroundColor, 0.22)
  readonly property color selectedColor: Util.alpha(accentColor, 0.16)
  readonly property color secondaryTextColor: Util.alpha(foregroundColor, 0.62)
  readonly property color idleCardColor: Style.normalFillFor(foregroundColor, foregroundColor)
  readonly property color hoverCardColor: Style.hoverFillFor(foregroundColor, foregroundColor)
  readonly property color quietBorderColor: Util.alpha(foregroundColor, 0.14)
  readonly property color previewGroundColor: Util.alpha(foregroundColor, 0.06)

  readonly property real displayScale: Math.max(1, Math.min(1.6,
    panel.height / Math.max(1, Style.space(1080))))
  // Hyprland's decoration:rounding, as windows wear it (Style tracks it).
  readonly property int panelRadius: Math.max(0, Style.cornerRadius)
  readonly property int cardRadius: Math.max(0, Style.cornerRadius)
  readonly property int cardSpacing: Math.round(Style.space(10) * displayScale)
  readonly property int panelPadding: Math.round(Style.space(16) * displayScale)
  readonly property int cardPadding: Math.round(Style.space(8) * displayScale)
  readonly property int labelHeight: Math.round(Style.space(40) * displayScale)
  readonly property int labelIconSize: Math.round(Style.space(22) * displayScale)
  readonly property int fallbackIconSize: Math.round(Style.space(56) * displayScale)
  readonly property int selectedBorderWidth: Math.max(Style.space(2), Style.selectedBorderWidth)
  readonly property int quietBorderWidth: Math.max(Style.spacing.hairline, Style.normalBorderWidth)
  readonly property int screenMargin: Math.max(
    Style.space(40), Math.round(panel.width * 0.04))
  // Style.duration: 0 with animations off (Settings > Effects, or the menu's
  // Animations Off), so the switcher jumps instead of moving.
  readonly property int quickMotionDuration: Style.duration(110)
  readonly property bool errorState: root.opened && !root.loading && root.modelError.length > 0
  readonly property bool emptyState: root.opened && !root.loading
    && !root.errorState && root.clients.length === 0
  readonly property bool compactState: root.loading || root.emptyState || root.errorState
  readonly property int compactPanelWidth: Math.round(Style.space(300) * displayScale)
  readonly property int compactPanelHeight: Math.round(Style.space(84) * displayScale)

  // Rows of cards that wrap; every preview at one height, as wide as its
  // window is. Laid out by the model so the arithmetic is tested.
  readonly property var grid: SwitcherModel.gridLayout(root.clients, {
    maxWidth: Math.max(1, panel.width - root.screenMargin * 2 - root.panelPadding * 2),
    maxHeight: Math.max(1, panel.height - root.screenMargin * 2 - root.panelPadding * 2),
    previewHeight: Math.round(panel.height * 0.17),
    minPreviewHeight: Math.round(panel.height * 0.09),
    labelHeight: root.labelHeight,
    cardPadding: root.cardPadding,
    spacing: root.cardSpacing
  })

  // Previews refresh off one beat instead of running live: a live capture
  // makes the whole layer redraw on every frame of every window.
  property int captureBeat: 0
  // The app icon stands in for a window that has no capture, but only once
  // the capture has had a few frames to arrive, so no icon flashes first.
  property bool fallbackDue: false
  // A pointer that happens to rest where the switcher opens must not pick a
  // card: hover selects only once the pointer has moved.
  property var pointerOrigin: null
  property bool pointerArmed: false
  // How fast it came up, for `switcherStatus`: milliseconds from the call
  // that opened it to the window list being built, to the panel's first
  // frame, and to the first and the last window capture.
  property real openedAt: 0
  property int frameCount: 0
  property real modelMs: -1
  property real firstFrameMs: -1
  property real firstPreviewMs: -1
  property real allPreviewsMs: -1
  property int previewCount: 0

  function monitorScreen(name) {
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) {
      if (String(screens[i].name || "") === String(name || "")) return screens[i]
    }
    return screens.length > 0 ? screens[0] : null
  }

  function desktopEntry(data) {
    var cacheKey = (String(data.initialClass || "") + "\n"
      + String(data.class || "") + "\n" + String(data.title || "")).toLowerCase()
    if (root.desktopCache[cacheKey] !== undefined) return root.desktopCache[cacheKey]
    var entry = SwitcherModel.desktopEntry(root.desktopRows,
      data.initialClass, data.class, data.title)
    root.desktopCache[cacheKey] = entry || null
    return entry
  }

  function rebuildDesktopCatalog() {
    root.desktopCache = ({})
    root.desktopRows = DesktopEntries.applications.values || []
  }

  // Plugins only receive the shell's appLibrary when they declare the "menu"
  // kind, so read the desktop entries and icon theme directly.
  function resolveIcon(iconName) {
    var name = String(iconName || "")
    if (name.charAt(0) === "/") return "file://" + name
    var themed = name ? String(Quickshell.iconPath(name, true) || "") : ""
    return themed || Quickshell.iconPath("application-x-executable", true)
  }

  function placeLabel(toplevel) {
    if (SwitcherModel.isMinimized(toplevel)) return "Minimized"
    var workspace = SwitcherModel.workspaceId(toplevel)
    if (workspace === root.targetWorkspaceId) return ""
    var name = SwitcherModel.workspaceName(toplevel)
    if (name.indexOf("special:") === 0) return "Scratchpad"
    return workspace > 0 ? "Workspace " + workspace : ""
  }

  function decorate(toplevel) {
    var data = SwitcherModel.metadata(toplevel)
    var entry = root.desktopEntry(data)
    var fallbackClass = String(data.initialClass || data.class || "")
    var appName = entry ? String(entry.name || "") : ""
    var iconName = entry ? String(entry.icon || "") : SwitcherModel.safeIconName(fallbackClass)
    var size = data.size && data.size.length === 2 ? data.size : [0, 0]
    return {
      toplevel: toplevel,
      stableId: SwitcherModel.stableId(toplevel),
      address: SwitcherModel.address(toplevel),
      appName: appName || SwitcherModel.classLabel(data.class || data.initialClass),
      displayTitle: SwitcherModel.shortenedTitle(
        String(toplevel.title || data.title || appName || ""), 96),
      iconSource: root.resolveIcon(iconName),
      placeLabel: root.placeLabel(toplevel),
      minimized: SwitcherModel.isMinimized(toplevel),
      width: Number(size[0]) || 0,
      height: Number(size[1]) || 0
    }
  }

  function currentStableId() {
    if (root.selectedIndex < 0 || root.selectedIndex >= root.clients.length) return ""
    return String(root.clients[root.selectedIndex].stableId || "")
  }

  function selectedIndexForStableId(id, windows) {
    var wanted = String(id || "")
    if (!wanted) return -1
    for (var i = 0; i < windows.length; i++) {
      if (String(windows[i].stableId || "") === wanted) return i
    }
    return -1
  }

  function refreshClients(initial) {
    if (!root.opened) return
    var previousStableId = root.currentStableId()
    var previousIndex = root.selectedIndex
    try {
      var filtered = SwitcherModel.switchableClients(Hyprland.toplevels.values,
        root.scope, SwitcherModel.MAX_CLIENTS)
      var decorated = []
      for (var i = 0; i < filtered.length; i++) decorated.push(root.decorate(filtered[i]))
      root.clients = decorated
      root.modelError = ""

      if (initial) {
        root.selectedIndex = SwitcherModel.initialIndex(root.pendingDirection, decorated.length)
        if (root.queuedDelta !== 0)
          root.selectedIndex = SwitcherModel.nextIndex(
            root.selectedIndex, root.queuedDelta, decorated.length)
      } else {
        var preserved = root.selectedIndexForStableId(previousStableId, decorated)
        root.selectedIndex = preserved >= 0 ? preserved
          : decorated.length > 0 ? Math.min(Math.max(previousIndex, 0), decorated.length - 1) : -1
      }
    } catch (error) {
      root.clients = []
      root.selectedIndex = -1
      root.modelError = "Could not read Hyprland windows"
      console.warn("kaizian.msn-ctrl: native toplevel refresh failed:", error)
    }
    root.loading = false
    Qt.callLater(function() {
      root.revealSelection()
      if (root.commitWhenReady) root.commit()
    })
  }

  // Keep the selected card inside the viewport when the grid scrolls.
  function revealSelection() {
    var cells = root.grid.cells
    if (root.selectedIndex < 0 || root.selectedIndex >= cells.length) return
    var cell = cells[root.selectedIndex]
    if (cell.y < viewport.contentY) viewport.contentY = cell.y
    else if (cell.y + cell.height > viewport.contentY + viewport.height)
      viewport.contentY = cell.y + cell.height - viewport.height
  }

  function focusedScopeStillMatches() {
    var monitor = Hyprland.focusedMonitor
    var workspace = Hyprland.focusedWorkspace
    return monitor && workspace
      && Number(monitor.id) === root.targetMonitorId
      && Number(workspace.id) === root.targetWorkspaceId
  }

  function queueLiveRefresh() {
    if (!root.opened) return
    if (!root.focusedScopeStillMatches()) {
      root.cancel()
      return
    }
    refreshTimer.restart()
  }

  function showForFocusedMonitor(direction) {
    var monitor = Hyprland.focusedMonitor
    var workspace = Hyprland.focusedWorkspace
    if (!monitor || !workspace) return false

    root.openedAt = Date.now()
    root.frameCount = 0
    root.modelMs = -1
    root.firstFrameMs = -1
    root.firstPreviewMs = -1
    root.allPreviewsMs = -1
    root.previewCount = 0
    root.fallbackDue = false
    root.pointerOrigin = null
    root.pointerArmed = false
    root.pendingDirection = Number(direction) < 0 ? -1 : 1
    root.queuedDelta = 0
    root.commitWhenReady = root.earlyCommitAt > 0
      && Date.now() - root.earlyCommitAt < root.earlyCommitWindowMs
    root.earlyCommitAt = 0
    root.targetMonitorId = Number(monitor.id)
    root.targetMonitorName = String(monitor.name || "")
    root.targetWorkspaceId = Number(workspace.id)
    root.onlyWorkspace = !!root.lookService
      && root.lookService.altTabOnlyThisWorkspace === true
    root.scratchpads = !root.lookService
      || root.lookService.altTabScratchpads !== false
    root.clients = []
    root.selectedIndex = -1
    root.modelError = ""
    root.loading = true
    root.opened = true
    viewport.contentY = 0
    // Ask Hyprland again, so a value changed without a config reload
    // (hyprctl, Settings) is followed too: the shell's Style for the rounding,
    // the plugin service for opacity and blur.
    if (typeof Style.refresh === "function") Style.refresh()
    if (root.lookService && typeof root.lookService.refreshLook === "function")
      root.lookService.refreshLook()
    root.rebuildDesktopCatalog()
    root.refreshClients(true)
    root.modelMs = Date.now() - root.openedAt
    Hyprland.refreshToplevels()
    ipcSettleTimer.restart()
    fallbackTimer.restart()
    return true
  }

  function advance(direction) {
    var numeric = Number(direction)
    var delta = isFinite(numeric) && numeric !== 0 ? Math.trunc(numeric) : 1
    if (!root.opened) return root.showForFocusedMonitor(delta < 0 ? -1 : 1)
      ? "ok" : "unavailable"
    if (root.loading) root.queuedDelta += delta
    else root.select(delta)
    return "ok"
  }

  // Up and Down: to the nearest card in the row above or below.
  function moveRow(direction) {
    if (!root.opened || root.loading) return "ignored"
    var next = SwitcherModel.rowNeighbor(root.grid, root.selectedIndex,
      Number(direction) < 0 ? -1 : 1)
    if (next >= 0) root.selectedIndex = next
    root.revealSelection()
    return "ok"
  }

  function open(payloadJson) {
    var direction = 1
    try {
      var payload = JSON.parse(payloadJson || "{}")
      direction = Number(payload.direction)
      if (!isFinite(direction) || direction === 0) direction = 1
    } catch (_error) { }
    return root.advance(direction)
  }

  function close() {
    root.cancel()
  }

  function cancel() {
    root.opened = false
    root.loading = false
    root.commitWhenReady = false
    root.clients = []
    root.selectedIndex = -1
    refreshTimer.stop()
    fallbackTimer.stop()
  }

  function select(delta) {
    root.selectedIndex = SwitcherModel.nextIndex(root.selectedIndex, delta, root.clients.length)
    root.revealSelection()
  }

  // Whether the pointer has moved since the switcher opened. Cards and the
  // scrim report every position they see, in panel coordinates.
  function pointerMoved(x, y) {
    if (root.pointerArmed) return true
    if (!root.pointerOrigin) {
      root.pointerOrigin = { x: x, y: y }
      return false
    }
    if (Math.abs(x - root.pointerOrigin.x) + Math.abs(y - root.pointerOrigin.y) > 3)
      root.pointerArmed = true
    return root.pointerArmed
  }

  function previewArrived() {
    root.previewCount += 1
    var elapsed = Date.now() - root.openedAt
    if (root.firstPreviewMs < 0) root.firstPreviewMs = elapsed
    if (root.previewCount >= root.clients.length) root.allPreviewsMs = elapsed
  }

  function commit(argument) {
    if (!root.opened) {
      root.earlyCommitAt = Date.now()
      return
    }
    var numeric = Number(argument)
    var finalDelta = isFinite(numeric) ? Math.trunc(numeric) : 0
    if (root.loading) {
      root.queuedDelta += finalDelta
      root.commitWhenReady = true
      return
    }
    if (finalDelta !== 0) root.select(finalDelta)
    if (root.selectedIndex < 0 || root.selectedIndex >= root.clients.length) {
      root.cancel()
      return
    }

    var selectedStableId = String(root.clients[root.selectedIndex].stableId || "")
    var live = SwitcherModel.findSwitchableByStableId(Hyprland.toplevels.values,
      selectedStableId, root.scope)
    root.cancel()
    if (!live || !/^[0-9A-Fa-f]+$/.test(selectedStableId)) return
    // A minimized window goes back to the workspace it left, focused and on
    // top: kaizian-window owns that, as the dock's restore does.
    if (SwitcherModel.isMinimized(live)) {
      var minimizedAddress = SwitcherModel.hexAddress(live)
      if (!minimizedAddress) return
      Quickshell.execDetached({
        command: root.trusted(["kaizian-window", "restore", minimizedAddress])
      })
      return
    }
    // Focusing a window on another workspace or monitor takes Hyprland there.
    // The window is named by its address, a validated hex number: Hyprland
    // 0.55 has no stable-id selector ("window not found").
    var selectedAddress = SwitcherModel.hexAddress(live)
    if (!selectedAddress) return
    Quickshell.execDetached({
      command: root.trusted([
        "hyprctl", "eval",
        'hl.dispatch(hl.dsp.focus({ window = "address:' + selectedAddress + '" }))\n'
          + 'hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:'
          + selectedAddress + '" }))'
      ])
    })
  }

  function status(_argument) {
    return JSON.stringify({
      open: root.opened,
      loading: root.loading,
      monitor: root.targetMonitorName,
      workspace: root.targetWorkspaceId,
      onlyWorkspace: root.onlyWorkspace,
      scratchpads: root.scratchpads,
      count: root.clients.length,
      capped: root.clients.length >= SwitcherModel.MAX_CLIENTS,
      state: root.modelError ? "error"
        : root.loading ? "loading"
        : root.clients.length === 0 ? "empty"
        : root.clients.length === 1 ? "single" : "multiple",
      error: root.modelError,
      selectedIndex: root.selectedIndex,
      selectedStableId: root.currentStableId(),
      panelWidth: panel.width,
      panelHeight: panel.height,
      cardPanelWidth: switcherPanel.width,
      cardPanelHeight: switcherPanel.height,
      cardPanelOpacity: switcherPanel.opacity,
      surfaceKept: root.surfaceKept,
      rows: root.grid.rows,
      previewHeight: root.grid.previewHeight,
      scrolls: root.grid.scrolls,
      look: {
        rounding: root.panelRadius,
        activeOpacity: root.look.activeOpacity,
        inactiveOpacity: root.look.inactiveOpacity,
        blur: root.look.blur,
        panelAlpha: root.panelAlpha
      },
      pointer: { seen: root.pointerOrigin !== null, moved: root.pointerArmed },
      timing: {
        modelMs: root.modelMs,
        firstFrameMs: root.firstFrameMs,
        firstPreviewMs: root.firstPreviewMs,
        allPreviewsMs: root.allPreviewsMs,
        previews: root.previewCount
      }
    })
  }

  // Card rectangles in screen coordinates, for scripts that drive the pointer.
  function geometry(_argument) {
    var cards = []
    var cells = root.grid.cells
    for (var i = 0; i < cells.length && i < root.clients.length; i++) {
      var point = cardLayer.mapToItem(keyScope, cells[i].x, cells[i].y)
      cards.push({
        index: i,
        stableId: String(root.clients[i].stableId || ""),
        x: point.x, y: point.y, width: cells[i].width, height: cells[i].height
      })
    }
    return JSON.stringify({ cards: cards })
  }

  Timer {
    id: refreshTimer
    interval: 16
    repeat: false
    onTriggered: root.refreshClients(false)
  }

  // A window that has just mapped reaches Hyprland.toplevels with a partial
  // IPC record (no class yet, or not mapped), which yields a generic icon or
  // hides it. Re-read the records once the compositor has settled.
  Timer {
    id: ipcSettleTimer
    interval: 90
    repeat: false
    onTriggered: {
      Hyprland.refreshToplevels()
      ipcApplyTimer.restart()
    }
  }

  Timer {
    id: ipcApplyTimer
    interval: 120
    repeat: false
    onTriggered: root.refreshClients(false)
  }

  Timer {
    id: fallbackTimer
    interval: 150
    repeat: false
    onTriggered: root.fallbackDue = true
  }

  // 15 captures a second: enough for a preview to read as live.
  Timer {
    interval: 66
    repeat: true
    running: root.opened && !root.compactState
    onTriggered: root.captureBeat += 1
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!root.opened) return
      var name = String(event && event.name || "")
      if (name === "openwindow" || name === "windowtitlev2" || name === "movewindowv2")
        ipcSettleTimer.restart()
    }
  }

  Connections {
    target: Hyprland.toplevels
    function onValuesChanged() { root.queueLiveRefresh() }
  }

  Connections {
    target: Hyprland.workspaces
    function onValuesChanged() { root.queueLiveRefresh() }
  }

  Connections {
    target: Hyprland.monitors
    function onValuesChanged() { root.queueLiveRefresh() }
  }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() {
      if (!root.opened) return
      root.rebuildDesktopCatalog()
      refreshTimer.restart()
    }
  }

  // The layer surface is kept, not made anew for each Alt-Tab: creating one
  // (a window, its surface, the compositor's configure and a first render)
  // took 35 to 50 ms on the laptop. Between uses it is parked: empty, taking
  // no input, on the background layer under every window, where it costs
  // Hyprland one transparent quad and never stands over a fullscreen window.
  // Opening moves it to the overlay layer and shows its content, in one
  // commit. It is first made a moment after the shell starts, and made again
  // if the switcher opens on another monitor.
  property bool surfaceKept: false

  Timer {
    interval: 1500
    running: true
    repeat: false
    onTriggered: root.surfaceKept = true
  }

  PanelWindow {
    id: panel
    visible: root.opened || root.surfaceKept
    screen: root.monitorScreen(root.targetMonitorName)
    anchors { top: true; right: true; bottom: true; left: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // The service's layer rule for this namespace turns Hyprland's own fade
    // off and asks for blur behind every pixel above 0.3 alpha: the panel,
    // never the scrim.
    WlrLayershell.namespace: "omission-switcher"
    WlrLayershell.layer: root.opened ? WlrLayer.Overlay : WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Parked, it takes no pointer input: an empty region.
    mask: Region { item: root.opened ? keyScope : null }

    FrameAnimation {
      running: root.opened && root.firstFrameMs < 0
      onTriggered: {
        root.frameCount += 1
        if (root.frameCount === 1) root.firstFrameMs = Date.now() - root.openedAt
      }
    }

    FocusScope {
      id: keyScope
      anchors.fill: parent
      focus: root.opened
      visible: root.opened

      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        var reverse = !!(event.modifiers & Qt.ShiftModifier)
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          root.advance(reverse || event.key === Qt.Key_Backtab ? -1 : 1)
          event.accepted = true
        } else if (event.key === Qt.Key_Left) {
          root.select(-1)
          event.accepted = true
        } else if (event.key === Qt.Key_Right) {
          root.select(1)
          event.accepted = true
        } else if (event.key === Qt.Key_Up) {
          root.moveRow(-1)
          event.accepted = true
        } else if (event.key === Qt.Key_Down) {
          root.moveRow(1)
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.commit()
          event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
          root.cancel()
          event.accepted = true
        }
      }
      Keys.onReleased: function(event) {
        if (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) {
          root.commit()
          event.accepted = true
        }
      }

      // A light scrim, kept under the layer rule's 0.3 alpha so Hyprland
      // blurs behind the panel only.
      Rectangle {
        anchors.fill: parent
        color: Util.alpha(root.scrimColor, Math.min(0.22, root.scrimColor.a * 0.45))

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          onPositionChanged: function(mouse) { root.pointerMoved(mouse.x, mouse.y) }
          onClicked: root.cancel()
        }
      }

      Item {
        id: switcherPanel
        anchors.centerIn: parent
        width: root.compactState ? root.compactPanelWidth
          : root.grid.width + root.panelPadding * 2
        height: root.compactState ? root.compactPanelHeight
          : Math.min(root.grid.height, viewport.maxHeight) + root.panelPadding * 2
        // No entrance motion: the panel is whole in its first frame.
        opacity: root.opened ? 1 : 0

        Rectangle {
          id: panelSurface
          anchors.fill: parent
          radius: root.panelRadius
          border.color: root.surfaceBorderColor
          border.width: root.quietBorderWidth
          gradient: Gradient {
            GradientStop { position: 0; color: root.surfaceTopColor }
            GradientStop { position: 1; color: root.surfaceBottomColor }
          }
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          onPositionChanged: function(mouse) {
            var point = mapToItem(keyScope, mouse.x, mouse.y)
            root.pointerMoved(point.x, point.y)
          }
          onClicked: function(mouse) { mouse.accepted = true }
        }

        Row {
          anchors.centerIn: parent
          spacing: Math.round(Style.space(10) * root.displayScale)
          visible: root.loading

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(Style.space(7) * root.displayScale)
            height: width
            radius: width / 2
            color: root.foregroundColor

            // A pulse that cannot move would spin in place: it stays lit.
            SequentialAnimation on opacity {
              running: root.loading && root.quickMotionDuration > 0
              loops: Animation.Infinite
              NumberAnimation {
                from: 0.38
                to: 1
                duration: root.quickMotionDuration * 2
                easing.type: Easing.OutCubic
              }
              NumberAnimation {
                from: 1
                to: 0.38
                duration: root.quickMotionDuration * 2
                easing.type: Easing.InCubic
              }
            }
          }

          Text {
            text: "Loading windows…"
            color: root.foregroundColor
            font.family: Style.font.menuFamily
            font.pixelSize: Math.round(Style.font.title * root.displayScale)
            font.weight: Font.Medium
          }
        }

        Row {
          anchors.centerIn: parent
          spacing: Math.round(Style.space(12) * root.displayScale)
          visible: root.emptyState

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍲"
            color: root.foregroundColor
            opacity: 0.82
            font.family: Style.font.menuFamily
            font.pixelSize: Math.round(Style.font.displayLarge * root.displayScale)
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(Style.space(2) * root.displayScale)

            Text {
              text: "No windows to switch"
              color: root.foregroundColor
              font.family: Style.font.menuFamily
              font.pixelSize: Math.round(Style.font.title * root.displayScale)
              font.weight: Font.DemiBold
            }

            Text {
              text: !root.onlyWorkspace ? "Nothing is open"
                : root.targetWorkspaceId > 0
                  ? "Workspace " + root.targetWorkspaceId : "Current workspace"
              color: root.secondaryTextColor
              font.family: Style.font.menuFamily
              font.pixelSize: Math.round(Style.font.bodySmall * root.displayScale)
            }
          }
        }

        Row {
          anchors.centerIn: parent
          spacing: Math.round(Style.space(12) * root.displayScale)
          visible: root.errorState

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰅚"
            color: Commons.Color.urgent
            font.family: Style.font.menuFamily
            font.pixelSize: Math.round(Style.font.displayLarge * root.displayScale)
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(Style.space(2) * root.displayScale)

            Text {
              text: "Window list unavailable"
              color: root.foregroundColor
              font.family: Style.font.menuFamily
              font.pixelSize: Math.round(Style.font.title * root.displayScale)
              font.weight: Font.DemiBold
            }

            Text {
              text: root.modelError
              textFormat: Text.PlainText
              color: root.secondaryTextColor
              font.family: Style.font.menuFamily
              font.pixelSize: Math.round(Style.font.bodySmall * root.displayScale)
            }
          }
        }

        Flickable {
          id: viewport
          readonly property int maxHeight: Math.max(1,
            panel.height - root.screenMargin * 2 - root.panelPadding * 2)

          visible: !root.compactState
          anchors.fill: parent
          anchors.margins: root.panelPadding
          contentWidth: width
          contentHeight: root.grid.height
          clip: root.grid.scrolls
          interactive: root.grid.scrolls
          boundsBehavior: Flickable.StopAtBounds

          Behavior on contentY {
            NumberAnimation {
              duration: root.quickMotionDuration
              easing.type: Easing.OutCubic
            }
          }

          Item {
            id: cardLayer
            width: root.grid.width
            height: root.grid.height

            Repeater {
              model: root.clients

              Rectangle {
                id: windowCard
                required property var modelData
                required property int index
                readonly property var cell: index < root.grid.cells.length
                  ? root.grid.cells[index] : ({ x: 0, y: 0, width: 0, height: 0 })
                readonly property bool selected: index === root.selectedIndex
                readonly property bool hot: cardPointer.containsMouse && root.pointerArmed
                // The window's own proportions, fitted into the preview box.
                readonly property real sourceAspect: modelData.width > 0 && modelData.height > 0
                  ? modelData.width / modelData.height : 16 / 9
                readonly property bool captured: preview.hasContent

                x: cell.x
                y: cell.y
                width: cell.width
                height: cell.height
                radius: root.cardRadius
                color: selected ? root.selectedColor
                  : hot ? root.hoverCardColor : root.idleCardColor
                // The selected card wears the theme's accent; the others a
                // quiet line.
                border.color: selected ? root.accentColor : root.quietBorderColor
                border.width: selected ? root.selectedBorderWidth : root.quietBorderWidth
                // Drawn as the window is: active opacity for the selected
                // card, inactive opacity for the rest.
                opacity: SwitcherModel.cardOpacity(root.look, selected)
                Accessible.role: Accessible.Button
                Accessible.name: String(windowCard.modelData.appName || "Application")
                Accessible.description: String(windowCard.modelData.displayTitle || "")
                Accessible.onPressAction: {
                  root.selectedIndex = windowCard.index
                  root.commit()
                }

                Behavior on color {
                  ColorAnimation { duration: root.quickMotionDuration }
                }
                Behavior on border.color {
                  ColorAnimation { duration: root.quickMotionDuration }
                }

                onCapturedChanged: if (captured) root.previewArrived()

                Item {
                  id: previewBox
                  x: root.cardPadding
                  y: root.cardPadding
                  width: parent.width - root.cardPadding * 2
                  height: root.grid.previewHeight

                  ClippingRectangle {
                    id: previewFrame
                    anchors.centerIn: parent
                    width: Math.round(Math.min(previewBox.width,
                      previewBox.height * windowCard.sourceAspect))
                    height: Math.round(Math.min(previewBox.height,
                      previewBox.width / windowCard.sourceAspect))
                    radius: Math.max(0, root.cardRadius - root.cardPadding)
                    // ClippingRectangle paints white under its content by default.
                    color: windowCard.captured ? "transparent" : root.previewGroundColor

                    ScreencopyView {
                      id: preview
                      anchors.fill: parent
                      captureSource: windowCard.modelData.toplevel
                        ? windowCard.modelData.toplevel.wayland : null
                      paintCursor: false
                      // Live only until the first frame is in; the shared
                      // beat refreshes it from then on.
                      live: root.opened && !hasContent

                      Connections {
                        target: root
                        function onCaptureBeatChanged() {
                          if (!preview.live && preview.captureSource) preview.captureFrame()
                        }
                      }
                    }

                    // No capture (Hyprland could not export this window):
                    // the app icon on the card.
                    Image {
                      anchors.centerIn: parent
                      visible: !windowCard.captured && root.fallbackDue
                      width: Math.min(root.fallbackIconSize, parent.height * 0.6)
                      height: width
                      source: visible ? String(windowCard.modelData.iconSource || "") : ""
                      fillMode: Image.PreserveAspectFit
                      sourceSize.width: Math.round(width * Screen.devicePixelRatio)
                      sourceSize.height: Math.round(height * Screen.devicePixelRatio)
                      asynchronous: true
                      smooth: true
                    }
                  }
                }

                Item {
                  id: label
                  x: root.cardPadding
                  y: root.cardPadding + root.grid.previewHeight
                  width: parent.width - root.cardPadding * 2
                  height: root.labelHeight

                  Image {
                    id: labelIcon
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: Math.round(Style.space(2) * root.displayScale)
                    width: root.labelIconSize
                    height: width
                    source: String(windowCard.modelData.iconSource || "")
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: Math.round(width * Screen.devicePixelRatio)
                    sourceSize.height: Math.round(height * Screen.devicePixelRatio)
                    asynchronous: true
                    smooth: true
                  }

                  Column {
                    anchors.left: labelIcon.right
                    anchors.leftMargin: Math.round(Style.space(8) * root.displayScale)
                    anchors.right: parent.right
                    anchors.verticalCenter: labelIcon.verticalCenter

                    Text {
                      width: parent.width
                      text: String(windowCard.modelData.displayTitle
                        || windowCard.modelData.appName || "Application")
                      textFormat: Text.PlainText
                      color: root.foregroundColor
                      elide: Text.ElideRight
                      maximumLineCount: 1
                      font.family: Style.font.menuFamily
                      font.pixelSize: Math.round(Style.font.bodySmall * root.displayScale)
                      font.weight: windowCard.selected ? Font.DemiBold : Font.Medium
                    }

                    Text {
                      width: parent.width
                      text: String(windowCard.modelData.appName || "Application")
                        + (windowCard.modelData.placeLabel
                          ? "  ·  " + windowCard.modelData.placeLabel : "")
                      textFormat: Text.PlainText
                      color: root.secondaryTextColor
                      elide: Text.ElideRight
                      maximumLineCount: 1
                      font.family: Style.font.menuFamily
                      font.pixelSize: Math.round(Style.font.caption * root.displayScale)
                    }
                  }
                }

                MouseArea {
                  id: cardPointer
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  // Hover selects, once the pointer has really moved.
                  onPositionChanged: function(mouse) {
                    var point = mapToItem(keyScope, mouse.x, mouse.y)
                    if (root.pointerMoved(point.x, point.y))
                      root.selectedIndex = windowCard.index
                  }
                  onClicked: {
                    root.selectedIndex = windowCard.index
                    root.commit()
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
