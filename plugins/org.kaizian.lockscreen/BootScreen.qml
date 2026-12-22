import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "Designs.js" as Designs
import "designs/Bounded.js" as Bounded
import "designs" as Parts

// The boot screen (the disk unlock prompt, a Plymouth theme): the setting,
// applying it through plymouth/apply.sh, the previews, custom layouts and
// the rotation. Part of the lock screen service (Service.qml), which keeps
// the members its facade and IPC use under the same names.
Item {
  id: boot
  required property var service

  // The boot (LUKS decrypt) screen, styled with Plymouth. Saved on the plugin
  // entry as `boot`: "follow" keeps it matched to the lock design whenever the
  // design has a twin under plymouth/, a design id pins it to that design, and
  // absent means the stock Kaizian boot theme is left alone. Applying bakes the
  // current theme colors into a generated theme and rebuilds the initramfs
  // through a single polkit prompt (see plymouth/apply.sh).
  property string bootOverride: ""
  readonly property string configuredBoot: {
    var entry = service.settingsEntry
    if (entry.boot) return String(entry.boot)
    return "stock"
  }
  readonly property string bootSetting: {
    var value = bootOverride.length > 0 ? bootOverride : configuredBoot
    if (value === "follow" || value === "stock" || value === "theme" || value === "rotate") return value
    if (value.indexOf("snapshot:") === 0 || value.indexOf("video:") === 0 || value.indexOf("custom:") === 0)
      return service.bootItemValid(value) ? value : "stock"
    var d = Designs.byId(value, service.userDesigns)
    return d && d.boot === true ? value : "stock"
  }
  property bool bootApplying: false
  property string bootApplyTarget: ""
  property string bootApplied: ""  // last installed twin, "" = stock/untouched
  property int bootAppliedVersion: 0

  // Where a boot screen change is, start to end, for Settings (it reads this
  // through the IPC status, so it is right however often the window is closed
  // and opened again): "snapshot" while the explorer grabs the lock design,
  // "preparing" while apply.sh builds the theme, "password" while pkexec asks,
  // "applying" once root is installing it; "done" or "failed" when it ends,
  // failed with bootPhaseError, a short reason. bootPhaseTarget is what is
  // being applied, bootPhaseAt when the phase began (ms since the epoch).
  property string bootPhase: ""
  property string bootPhaseTarget: ""
  property string bootPhaseError: ""
  property double bootPhaseAt: 0
  // A snapshot being taken is a change under way as much as a rebuild is.
  readonly property bool bootBusy: bootApplying || bootPhase === "snapshot"

  function setBootPhase(phase, target, error) {
    bootPhase = phase
    if (target !== undefined) bootPhaseTarget = String(target)
    bootPhaseError = String(error || "")
    bootPhaseAt = Date.now()
    if (phase === "snapshot") bootSnapshotWatch.restart()
    else bootSnapshotWatch.stop()
  }

  // The explorer's snapshot flow, as it goes (see Explorer.qml snapshotAndApply).
  function noteBootSnapshot(id) {
    if (!bootApplying) setBootPhase("snapshot", "snapshot:" + id)
  }
  function noteBootSnapshotFailed(reason) {
    if (bootPhase !== "snapshot") return
    setBootPhase("failed", undefined, reason)
    service.logEvent("boot-snapshot-failed " + reason)
  }

  // A snapshot that never ends (the explorer could not be built, say) must
  // not leave Settings saying it is being taken.
  Timer {
    id: bootSnapshotWatch
    interval: 60000
    onTriggered: boot.noteBootSnapshotFailed("The snapshot of the lock screen design was not taken.")
  }

  // The reason Settings shows for a failed apply: what pkexec's exit says when
  // the password was what stopped it, else the first line of the error.
  function bootFailureReason(exitCode, stderrText) {
    if (bootPhase === "password" && exitCode === 126) return "The password dialog was dismissed."
    if (bootPhase === "password" && exitCode === 127) return "The password was not accepted."
    if (exitCode === 124 || exitCode === 137) return "It took longer than 20 minutes and was stopped."
    var lines = String(stderrText || "").split("\n").map(function(l) { return l.trim() })
      .filter(function(l) { return l.length > 0 })
    // update-initramfs' warnings and notes come ahead of the error itself.
    var real = lines.filter(function(l) { return !/^[WI]: /.test(l) })
    var first = real.length > 0 ? real[0] : (lines.length > 0 ? lines[0] : "")
    if (first.length > 160) first = first.substring(0, 157) + "..."
    return first.length > 0 ? first : "It stopped with exit code " + exitCode + "."
  }

  readonly property string bootTarget: {
    if (bootSetting === "stock") return "stock"
    if (bootSetting === "theme") return "theme"
    if (bootSetting === "rotate") return ""
    if (bootSetting.indexOf("snapshot:") === 0) return bootSetting
    if (bootSetting === "follow") {
      var d = Designs.byId(service.designId, service.userDesigns)
      return d && d.boot === true ? d.id : ""
    }
    return bootSetting
  }

  function setBoot(value) {
    var v = String(value || "").trim().toLowerCase()
    if (v !== "follow" && v !== "stock" && v !== "theme" && v !== "rotate" && v.indexOf("video:") !== 0 && v.indexOf("custom:") !== 0 && v.indexOf("snapshot:") !== 0) {
      var d = Designs.byId(v, service.userDesigns)
      if (!d || d.boot !== true) return false
    } else if (v.indexOf(":") > 0 && !service.bootItemValid(v)) {
      return false
    }
    if (bootApplying) return false
    bootOverride = v
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (v === "stock") delete current.boot
      else current.boot = v
      service.writeEntry(current)
    }
    service.logEvent("boot=" + v)
    // Redesign: picking a boot option only sets the desired choice; the
    // rebuild happens when the Apply button is pressed.
    return true
  }

  // Settings' boot choice: record it and apply it at once, behind one password
  // prompt (the explorer records first and applies on its Apply button). Follow
  // on a lock design without a Plymouth twin needs a snapshot of the design,
  // which the explorer takes in the background and then applies.
  function useBoot(value) {
    if (bootBusy || !setBoot(value)) return false
    if (bootSetting === "follow" && bootTarget.length === 0) {
      service.bootResnapshotRequested(service.designId, false)
      return true
    }
    if (bootTarget.length > 0) applyBoot(true, bootTarget)
    return true
  }

  // force reapplies even when the target already matches, so a changed Kaizian
  // theme gets its colors baked in again.
  function applyBoot(force, explicitTarget) {
    if (bootApplying) return
    var target = explicitTarget !== undefined && String(explicitTarget).length > 0 ? String(explicitTarget) : bootTarget
    if (target.length === 0) return  // follow, but this design has no twin
    if (target === "stock" && bootApplied.length === 0) return  // nothing to restore
    if (!force && target === bootApplied) return
    bootApplying = true
    bootApplyTarget = target
    setBootPhase("preparing", target)
    bootApplyProc.command = Bounded.run(["env", "BOOT_CLIP_SECONDS=" + bootClipSeconds, "BOOT_SHUTDOWN=" + bootShutdown, "bash", service.pluginDir + "/plymouth/apply.sh", target], { deadline: 1200, line: 4096 })
    bootApplyProc.running = true
  }

  Process {
    id: bootApplyProc
    // apply.sh says when it hands over to pkexec, and install-root.sh when
    // it has been let in: the rest of what they print is not for the shell.
    // Read line by line (Bounded's line mode): a total cap goes through
    // head -c, which holds every line back until the apply has ended.
    stdout: SplitParser {
      onRead: function(line) {
        var m = /^kaizian-boot-phase (password|applying)$/.exec(String(line).trim())
        if (m && boot.bootApplying) boot.setBootPhase(m[1])
      }
    }
    stderr: StdioCollector {
      id: bootApplyErr
      waitForEnd: true
    }
    onExited: function(exitCode) {
      boot.bootApplying = false
      if (exitCode === 0) {
        boot.bootApplied = boot.bootApplyTarget === "stock" ? "" : boot.bootApplyTarget
        boot.setBootPhase("done", boot.bootApplyTarget)
        boot.service.logEvent("boot-applied=" + (boot.bootApplied.length > 0 ? boot.bootApplied : "stock"))
      } else {
        var err = String(bootApplyErr.text || "").trim()
        boot.setBootPhase("failed", boot.bootApplyTarget, boot.bootFailureReason(exitCode, err))
        boot.service.logEvent("boot-apply-failed=" + exitCode + " " + boot.bootPhaseError)
        console.warn("lockscreen: plymouth apply failed:", err)
      }
    }
  }

  // apply.sh records what it installed and which Kaizian theme the colors
  // came from; picking it up here keeps the state right across shell restarts
  // and command line applies.
  // Watched by a FileView that never reads; the read is a CappedFile.
  FileView {
    path: boot.service.stateHome + "/kaizian/lockscreen-boot"
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: bootStateFile.reload()
  }
  Parts.CappedFile {
    id: bootStateFile
    path: boot.service.stateHome + "/kaizian/lockscreen-boot"
    maxBytes: 4096
    onLoaded: {
      var parts = String(text()).trim().split(/\s+/)
      var value = parts[0] || ""
      boot.bootApplied = value === "stock" ? "" : value
      boot.bootAppliedTheme = parts.length > 1 ? parts[1] : ""
      // Cache-buster for the applied-boot preview image, which is rewritten
      // on every apply (same-id re-applies included).
      boot.bootAppliedVersion += 1
    }
    onLoadFailed: { boot.bootApplied = ""; boot.bootAppliedTheme = "" }
  }

  // The boot screen colors are baked in at apply time, so a theme switch
  // would leave it in the old palette right until the retained last frame
  // hands over to the new wallpaper. Regenerate when the theme changes,
  // unless the user opted out (`bootResync: false` on the plugin entry).
  property string bootAppliedTheme: ""
  property string bootCurrentTheme: ""
  property int bootResyncOverride: -1
  readonly property bool configuredBootResync: {
    var entry = service.settingsEntry
    if (entry.bootResync === false) return false
    return true
  }
  readonly property bool bootResync: bootResyncOverride === -1 ? configuredBootResync : bootResyncOverride === 1

  function setBootResync(on) {
    var enabled = on === true || on === "on" || on === "true"
    bootResyncOverride = enabled ? 1 : 0
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (enabled) delete current.bootResync
      else current.bootResync = false
      service.writeEntry(current)
    }
    service.logEvent("boot-resync=" + (enabled ? "on" : "off"))
    if (enabled) maybeResyncBoot()
    return true
  }

  // Snapshot boot screens can't be re-baked from the old picture: the theme
  // change moved the wallpaper and colors, so the explorer has to take a
  // fresh snapshot (which also carries the entry geometry).
  // However it was asked for, a snapshot is the first step of a change.
  Connections {
    target: boot.service
    function onBootResnapshotRequested(designId) { boot.noteBootSnapshot(designId) }
    function onBackgroundPathChanged() { boot.backgroundChanged() }
  }

  function maybeResyncBoot() {
    if (!bootResync || bootApplying || !bootResyncArmed) return
    if (bootApplied.length === 0 || bootAppliedTheme.length === 0 || bootCurrentTheme.length === 0) return
    if (bootAppliedTheme === bootCurrentTheme) return
    service.logEvent("boot-resync " + bootAppliedTheme + " -> " + bootCurrentTheme)
    if (bootApplied.indexOf("snapshot:") === 0) {
      // The fresh snapshot carries the new background too.
      bootBgResyncTimer.stop()
      service.bootResnapshotRequested(bootApplied.substring(9), bootSetting !== "follow")
      return
    }
    // Re-bake what is actually installed: with follow and a twin-less lock
    // design the setting resolves to nothing, but the installed twin still
    // needs the new colors.
    applyBoot(true, bootApplied)
  }

  // Cycling the background inside a theme leaves an applied snapshot showing
  // the old wallpaper. Retake it once the cycling settles; same opt-out as
  // the theme resync.
  property string bootLastBackground: ""

  function backgroundChanged() {
    if (service.backgroundPath.length === 0) return
    if (bootLastBackground.length === 0) { bootLastBackground = service.backgroundPath; return }
    if (bootLastBackground === service.backgroundPath) return
    bootLastBackground = service.backgroundPath
    if (!bootResync || !bootResyncArmed) return
    if (bootApplied.indexOf("snapshot:") !== 0) return
    bootBgResyncTimer.restart()
  }

  Timer {
    id: bootBgResyncTimer
    interval: 8000
    onTriggered: {
      if (!boot.bootResync || boot.bootApplying) return
      if (boot.bootApplied.indexOf("snapshot:") !== 0) return
      boot.service.logEvent("boot-resync background")
      boot.service.bootResnapshotRequested(boot.bootApplied.substring(9), boot.bootSetting !== "follow")
    }
  }


  // Thumbnails for the explorer's boot cards, one per option and theme,
  // rendered in the background by plymouth/previews.sh.
  property int bootPreviewsVersion: 0
  property bool bootPreviewsRunning: false

  property bool bootPreviewsPending: false

  function refreshBootPreviews() {
    refreshBootLists()
    // A request landing mid-run must queue a follow-up: the running pass
    // rendered the state before this change and would leave stale previews.
    if (bootPreviewsRunning) { bootPreviewsPending = true; return }
    bootPreviewsRunning = true
    bootPreviewsProc.command = Bounded.run(["bash", service.pluginDir + "/plymouth/previews.sh"], { deadline: 600, cap: 1048576 })
    bootPreviewsProc.running = true
  }

  Process {
    id: bootPreviewsProc
    stdout: StdioCollector { }
    stderr: StdioCollector { }
    onExited: function(exitCode) {
      boot.bootPreviewsRunning = false
      boot.bootPreviewsVersion++
      if (boot.bootPreviewsPending) {
        boot.bootPreviewsPending = false
        boot.refreshBootPreviews()
      }
    }
  }


  // The user's own clips and boot layouts, listed as cards on the boot tab.
  property var bootVideos: []
  property var bootCustomDesigns: []

  function refreshBootLists() { bootListsProc.running = true }

  Process {
    id: bootListsProc
    command: Bounded.run(["bash", "-c", "ls -1 \"$HOME/.config/kaizian/lock-videos\" 2>/dev/null; echo ::; for f in \"$HOME\"/.config/kaizian/boot-designs/*.conf; do [ -f \"$f\" ] && basename \"$f\" .conf; done"], { deadline: 15, cap: 1048576 })
    stdout: StdioCollector {
      id: bootListsOut
      waitForEnd: true
      onStreamFinished: {
        var parts = String(bootListsOut.text || "").split("::")
        boot.bootVideos = (parts[0] || "").split("\n")
          .map(function(l) { return l.trim() })
          .filter(function(l) { return /\.(mp4|mkv|webm|mov|m4v)$/i.test(l) })
        boot.bootCustomDesigns = (parts.length > 1 ? parts[1] : "").split("\n")
          .map(function(l) { return l.trim() })
          .filter(function(l) { return l.length > 0 })
      }
    }
  }

  // How much of a clip boot screen plays, in seconds; 0 plays it all. Saved
  // on the plugin entry as bootClipSeconds.
  property int bootClipSecondsOverride: -1
  readonly property int configuredBootClipSeconds: {
    var entry = service.settingsEntry
    if (entry.bootClipSeconds !== undefined)
      return Math.max(0, Math.min(30, Number(entry.bootClipSeconds) || 0))
    return 0
  }
  readonly property int bootClipSeconds: bootClipSecondsOverride >= 0 ? bootClipSecondsOverride : configuredBootClipSeconds

  function setBootClipSeconds(n) {
    var v = Math.max(0, Math.min(30, Math.round(Number(n) || 0)))
    bootClipSecondsOverride = v
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (v === 0) delete current.bootClipSeconds
      else current.bootClipSeconds = v
      service.writeEntry(current)
    }
    service.logEvent("boot-clip=" + v)
    var appliedIsClip = bootApplied.indexOf("video:") === 0
    if (!appliedIsClip) {
      var d = Designs.byId(bootApplied, service.userDesigns)
      appliedIsClip = !!(d && d.bootKind === "clip")
    }
    if (appliedIsClip) applyBoot(true, bootApplied)
    return true
  }

  // Whether a design snapshot used as the boot screen keeps the design's clock.
  // Plymouth cannot read the time, so a clock in the snapshot shows the moment
  // it was grabbed: "show" keeps the design as it is, "hide" leaves
  // its time, date and day-bound parts out (DesignBase.hideTime). Saved on
  // the plugin entry as bootClock; absent means "show".
  property string bootClockOverride: ""
  readonly property string configuredBootClock: {
    var entry = service.settingsEntry
    if (entry.bootClock === "hide")
      return "hide"
    return "show"
  }
  readonly property string bootClock: bootClockOverride.length > 0 ? bootClockOverride : configuredBootClock

  function setBootClock(value) {
    var v = String(value || "")
    if (v !== "show" && v !== "hide") return false
    bootClockOverride = v
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (v === "show") delete current.bootClock
      else current.bootClock = v
      service.writeEntry(current)
    }
    service.logEvent("boot-clock=" + v)
    // Only a snapshot carries the design's clock; it is grabbed again.
    if (bootApplied.indexOf("snapshot:") === 0)
      service.bootResnapshotRequested(bootApplied.substring(9), bootSetting !== "follow")
    return true
  }

  // What reboot and shutdown show while a design snapshot or a custom layout
  // is the boot screen: "design" keeps the design's box-free capture up,
  // "plain" leaves only the theme's background color. Saved on
  // the plugin entry as bootShutdown; absent means "design".
  property string bootShutdownOverride: ""
  readonly property string configuredBootShutdown: {
    var entry = service.settingsEntry
    if (entry.bootShutdown === "plain")
      return "plain"
    return "design"
  }
  readonly property string bootShutdown: bootShutdownOverride.length > 0 ? bootShutdownOverride : configuredBootShutdown

  function setBootShutdown(value) {
    var v = String(value || "")
    if (v !== "design" && v !== "plain") return false
    bootShutdownOverride = v
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (v === "design") delete current.bootShutdown
      else current.bootShutdown = v
      service.writeEntry(current)
    }
    service.logEvent("boot-shutdown=" + v)
    // Baked into the generated theme, so an installed snapshot or layout is
    // rebuilt with it. A snapshot goes back through the explorer, which
    // carries the entry geometry the boot theme needs.
    if (bootApplied.indexOf("snapshot:") === 0)
      service.bootResnapshotRequested(bootApplied.substring(9), bootSetting !== "follow")
    else if (bootApplied.indexOf("custom:") === 0)
      applyBoot(true, bootApplied)
    return true
  }

  // Plumbing for the boot layout editor in the explorer.
  property string bootDesignPendingLoad: ""

  // Layouts are read as a plain file of at most 64 KiB, never through a link
  // or anything that could block (a FIFO), and only by a checked name.
  function loadBootDesign(name) {
    if (!service.layoutNameValid(name)) return false
    bootDesignPendingLoad = String(name)
    bootLoadProc.command = Bounded.run(["bash", "-c",
      'f="$1"; [ -f "$f" ] && [ ! -L "$f" ] && [ "$(stat -c %s -- "$f")" -le 65536 ] && head -c 65536 -- "$f"',
      "--", service.home + "/.config/kaizian/boot-designs/" + bootDesignPendingLoad + ".conf"], { deadline: 15, cap: 1048576 })
    bootLoadProc.running = true
    return true
  }

  Process {
    id: bootLoadProc
    stdout: StdioCollector {
      id: bootLoadOut
      waitForEnd: true
      onStreamFinished: boot.service.bootDesignLoaded(boot.bootDesignPendingLoad, String(bootLoadOut.text || ""))
    }
  }

  property string bootSaveName: ""
  function saveBootDesign(name, content) {
    if (!service.layoutNameValid(name)) return false
    var text = String(content || "")
    if (text.length > 65536) return false
    bootSaveName = String(name)
    bootSaveProc.command = Bounded.run(["bash", "-c",
      'source "$1" && d="$HOME/.config/kaizian/boot-designs" && safe_dir "$d" && printf %s "$2" | put_file "$d" "$3.conf"',
      "--", service.safePathsLib, text, bootSaveName], { deadline: 15 })
    bootSaveProc.running = true
    return true
  }

  Process {
    id: bootSaveProc
    onExited: function(exitCode) {
      // Generate the matching lock screen QML + its preview from the same
      // layout, so the pair stays in sync.
      var previews = boot.service.stateHome + "/kaizian/lockscreen-boot-previews"
      lockGenProc.command = Bounded.run(["bash", "-c",
        'mkdir -p "$3" && bash "$1" "$HOME/.config/kaizian/boot-designs/$2.conf" "$2" "$3/custom-$2-lock-$4.png"',
        "--", boot.service.pluginDir + "/plymouth/custom/genlock.sh", boot.bootSaveName, previews, boot.bootCurrentTheme], { deadline: 600 })
      lockGenProc.running = true
    }
  }

  Process {
    id: lockGenProc
    onExited: function(exitCode) {
      boot.refreshBootPreviews()
      boot.service.rescanUserDesigns()
      boot.service.logEvent("boot-design-saved")
    }
  }

  function createBootDesign() {
    bootCreateProc.command = Bounded.run(["bash", service.libDir + "/new-boot-design.sh", service.pluginDir + "/plymouth/custom/template.conf"], { deadline: 600, cap: 65536 })
    bootCreateProc.running = true
  }

  Process {
    id: bootCreateProc
    stdout: StdioCollector {
      id: bootCreateOut
      waitForEnd: true
      onStreamFinished: {
        var n = String(bootCreateOut.text || "").trim()
        if (n.length > 0) {
          boot.refreshBootLists()
          boot.loadBootDesign(n)
        }
      }
    }
  }


  // Boot screen rotation: a set of options that advances one step after
  // every boot. The screen is baked into the boot image, so the swap happens
  // right after login, through the same polkit prompt as any boot screen
  // change. Saved on the plugin entry as bootRotation.
  property var bootRotationOverride: null
  readonly property var configuredBootRotation: {
    var entry = service.settingsEntry
    if (Array.isArray(entry.bootRotation))
      return entry.bootRotation.filter(function(x) { return service.bootItemValid(x) })
    return []
  }
  readonly property var bootRotation: bootRotationOverride !== null ? bootRotationOverride : configuredBootRotation
  property string bootRotateNext: ""

  function toggleBootRotation(id) {
    var v = String(id || "")
    if (v.length === 0 || v === "stock" || !service.bootItemValid(v)) return false
    var list = bootRotation.slice()
    var idx = list.indexOf(v)
    if (idx === -1) list.push(v)
    else list.splice(idx, 1)
    bootRotationOverride = list
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (list.length === 0) delete current.bootRotation
      else current.bootRotation = list
      service.writeEntry(current)
    }
    service.logEvent("boot-rotation=" + list.join(","))
    return true
  }

  // persist=false applies the snapshot as the on-disk artifact but leaves the
  // saved boot setting alone (used by follow mode, which stays "follow").
  // entryRect ("cx,cy,w,h" in percent) is where the design's own input box
  // sits in the snapshot; the boot theme puts its bullets there.
  // extraRects ("WxH=cx,cy,w,h,align;...") are the same for the captures of
  // the other monitor sizes (<id>@WxH.png, see the explorer's snapshot flow).
  function applyBootSnapshot(id, persist, entryRect, extraRects) {
    if (bootApplying) return
    if (persist === undefined) persist = true
    if (persist) {
      bootOverride = "snapshot:" + id
      if (service.shell && typeof service.shell.updateEntryInline === "function") {
        var current = service.pluginEntry()
        current.boot = "snapshot:" + id
        service.writeEntry(current)
      }
    }
    bootApplying = true
    bootApplyTarget = "snapshot:" + id
    setBootPhase("preparing", bootApplyTarget)
    bootApplyProc.command = Bounded.run(["env", "BOOT_CLIP_SECONDS=0", "BOOT_SHUTDOWN=" + bootShutdown,
      "SNAPSHOT_ENTRY=" + String(entryRect || ""),
      "SNAPSHOT_ENTRY_EXTRA=" + String(extraRects || ""),
      "bash", service.pluginDir + "/plymouth/apply.sh", "snapshot:" + id], { deadline: 1200, line: 4096 })
    bootApplyProc.running = true
    service.logEvent("boot-snapshot=" + id + (persist ? "" : " (follow)"))
  }

  function enableBootRotation() {
    setBoot("rotate")
  }


  // Advance at most once per boot: the stamp file keeps the boot id, so
  // shell restarts inside the same boot leave the rotation alone.
  function maybeRotateBoot() {
    if (bootSetting !== "rotate") return
    var list = bootRotation
    if (!list || list.length === 0) return
    var idx = list.indexOf(bootApplied)
    var next = list[(idx + 1) % list.length]
    if (next === bootApplied) return
    bootRotateNext = next
    bootRotateStampProc.running = true
  }

  Process {
    id: bootRotateStampProc
    command: Bounded.run(["bash", "-c", "bid=$(cat /proc/sys/kernel/random/boot_id); f=\"$HOME/.local/state/kaizian/lockscreen-boot-rotated\"; [ -f \"$f\" ] && [ ! -L \"$f\" ] && [ \"$(head -c 64 -- \"$f\")\" = \"$bid\" ] && echo skip || { [ ! -L \"$f\" ] || rm -f -- \"$f\"; echo \"$bid\" > \"$f\"; echo go; }"], { deadline: 10, cap: 65536 })
    stdout: StdioCollector {
      id: bootRotateStampOut
      waitForEnd: true
      onStreamFinished: {
        if (String(bootRotateStampOut.text || "").trim() !== "go") return
        if (boot.bootRotateNext.length === 0 || boot.bootApplying) return
        boot.service.logEvent("boot-rotate -> " + boot.bootRotateNext)
        boot.applyBoot(true, boot.bootRotateNext)
      }
    }
  }

  // Armed a little after startup so a stale palette right after login gets
  // one polkit prompt once the desktop has settled, not mid-splash.
  property bool bootResyncArmed: false

  Timer {
    interval: 12000
    running: true
    onTriggered: {
      boot.bootResyncArmed = true
      boot.refreshBootLists()
      // The resync runs after the rotation so one that just advanced
      // satisfies it.
      boot.maybeRotateBoot()
      boot.maybeResyncBoot()
    }
  }
}
