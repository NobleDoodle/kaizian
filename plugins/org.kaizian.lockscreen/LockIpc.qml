import QtQuick
import Quickshell
import Quickshell.Io
import "Designs.js" as Designs

// `kaizian-shell lock <function>`: the lock screen's public commands, on the
// service (Service.qml) that creates it. Settings > Lockscreen drives the lock
// screen through these, and tests/lock-ipc.mjs pins the list. The handler
// holds no properties of its own: Quickshell offers those over IPC too.
Item {
  id: ipc
  required property var service

  IpcHandler {
    // Deregister while the QML context exists (Quickshell 0.3.0: see ShellIpc.qml).
    Component.onDestruction: enabled = false
    target: "lock"

    function lock(): string {
      if (!ipc.service.passwordPamConfigured) return "missing-pam"
      // lockRequested, not locked: during the unlock animation the session is
      // still locked but on its way out, and a lock asked for then (before
      // sleep, say) has to cancel that instead of being answered "ok".
      if (!ipc.service.lockRequested && !ipc.service.beginLock()) return "failed"
      return "ok"
    }

    function isLocked(): string {
      return ipc.service.locked ? "true" : "false"
    }

    function status(): string {
      return JSON.stringify({
        locked: ipc.service.locked,
        requested: ipc.service.lockRequested,
        pending: ipc.service.pendingSessionLock,
        sessionLocked: ipc.service.sessionLocked,
        secure: ipc.service.sessionSecure,
        realScreens: ipc.service.realScreenCount(),
        passwordPam: ipc.service.passwordPamConfigured,
        multimedia: ipc.service.multimediaAvailable,
        fingerprint: ipc.service.fingerprintConfigured,
        fingerprintConfigured: ipc.service.fingerprintConfigured,
        fido2Configured: ipc.service.fido2Configured,
        fido2Installed: ipc.service.fido2Installed,
        fido2Enabled: ipc.service.fido2Enabled,
        fido2Token: ipc.service.fido2TokenPresent,
        fido2Authenticating: ipc.service.fido2Authenticating,
        fido2PinAttempts: ipc.service.fido2PinAttempts,
        authMode: ipc.service.authMode,
        authenticating: ipc.service.authenticating,
        lastEvent: ipc.service.lastEvent,
        lastEventAt: ipc.service.lastEventAt,
        design: ipc.service.designId,
        boot: ipc.service.bootSetting,
        bootApplied: ipc.service.bootApplied,
        bootApplying: ipc.service.bootApplying,
        bootPhase: ipc.service.bootPhase,
        bootPhaseTarget: ipc.service.bootPhaseTarget,
        bootPhaseError: ipc.service.bootPhaseError,
        bootPhaseAt: ipc.service.bootPhaseAt,
        bootResync: ipc.service.bootResync,
        unlock: ipc.service.unlockAnimation,
        unlockMs: ipc.service.unlockDuration,
        unlockAnimated: ipc.service.unlockAnimated,
        blankMs: ipc.service.blankDelay,
        inputBlocked: ipc.service.inputBlocked,
        keyboardLayout: ipc.service.keyboardLayout,
        capsLock: ipc.service.capsLock,
        fingerprintStatus: ipc.service.fingerprintStatus,
        shadowedBy: ipc.service.shadowingDirs,
        rivalLockPlugins: ipc.service.rivalLockPlugins,
        wakeGraceMs: ipc.service.wakeInputGrace,
        powerActions: ipc.service.powerActions,
        mediaControls: ipc.service.mediaControls,
        awayReport: ipc.service.awayReport,
        fingerprintInDark: ipc.service.fingerprintInDark,
        wallpaperBlur: ipc.service.wallpaperBlur,
        wallpaperDim: ipc.service.wallpaperDim,
        reduceMotion: ipc.service.reduceMotion,
        motionReduced: ipc.service.motionReduced,
        onBattery: ipc.service.onBattery,
        batteryPercent: ipc.service.batteryPercent,
        batteryLow: ipc.service.batteryLow,
        uiScale: ipc.service.uiScale,
        language: ipc.service.language,
        fieldItems: { layout: ipc.service.showLayoutBadge, caps: ipc.service.showCapsBadge, reveal: ipc.service.allowPasswordToggle, icons: ipc.service.showAuthIcons },
        keepDisplayOn: ipc.service.keepDisplayOn,
        displayBlankingSuppressed: ipc.service.displayBlankingSuppressed,
        unlocking: ipc.service.unlocking,
        clipDesign: ipc.service.designHasClip,
        clipUnlocking: ipc.service.clipUnlocking,
        video: ipc.service.videoPath,
        sting: ipc.service.stingPath,
        stingPlaying: ipc.service.stingPlaying,
        previewTyped: ipc.service.previewTyped.length
      })
    }

    function preview(): string {
      ipc.service.previewUnlocking = false
      ipc.service.previewClipPlaying = false
      ipc.service.refreshBackground()
      ipc.service.refreshFingerprintStatus()
      ipc.service.previewVisible = true
      return "ok"
    }

    function hidePreview(): string {
      ipc.service.stopPreviewUnlock()
      ipc.service.previewUnlocking = false
      ipc.service.previewClipPlaying = false
      ipc.service.previewVisible = false
      ipc.service.previewDesignId = ""
      ipc.service.previewTyped = ""
      return "ok"
    }

    function design(): string {
      return ipc.service.designId
    }

    function designs(): string {
      return JSON.stringify(Designs.all(ipc.service.userDesigns).map(function(d) {
        return { id: d.id, name: d.name, description: d.description, active: d.id === ipc.service.designId }
      }))
    }

    function setDesign(id: string): string {
      return ipc.service.setDesign(id) ? "ok" : "unknown-design"
    }

    // The same, for every theme at once: the per-theme picks are forgotten.
    function setDesignForAll(id: string): string {
      return ipc.service.setDesign(id, "all") ? "ok" : "unknown-design"
    }

    function setKeepDisplayOn(value: string): string {
      return ipc.service.setKeepDisplayOn(value) ? "ok" : "invalid-value"
    }

    function setBlankDelay(value: string): string {
      return ipc.service.setBlankDelay(value) ? "ok" : "invalid-value"
    }

    function powerActions(): string {
      return ipc.service.powerActions ? "on" : "off"
    }

    function setPowerActions(value: string): string {
      return ipc.service.setPowerActions(value) ? "ok" : "invalid-value"
    }

    function mediaControls(): string {
      return ipc.service.mediaControls ? "on" : "off"
    }

    function setMediaControls(value: string): string {
      return ipc.service.setMediaControls(value) ? "ok" : "invalid-value"
    }

    function followTheme(): string {
      return ipc.service.followTheme ? "on" : "off"
    }

    // on or off: remember a design per Kaizian theme and switch with the theme.
    function setFollowTheme(value: string): string {
      return ipc.service.setFollowTheme(value) ? "ok" : "invalid-value"
    }

    function rotateDesigns(): string {
      return ipc.service.rotateDesigns
    }

    // off, lock or day: the favorites take turns on each lock, or daily.
    function setRotateDesigns(value: string): string {
      return ipc.service.setRotateDesigns(value) ? "ok" : "invalid-value"
    }

    function ownerMessage(): string {
      return ipc.service.ownerMessage
    }

    // A line in the bottom left corner of every design; empty clears it.
    function setOwnerMessage(value: string): string {
      return ipc.service.setOwnerMessage(value) ? "ok" : "too-long"
    }

    function awayReport(): string {
      return ipc.service.awayReport ? "on" : "off"
    }

    function setAwayReport(value: string): string {
      return ipc.service.setAwayReport(value) ? "ok" : "invalid-value"
    }

    function openAs(): string {
      return ipc.service.openAs
    }

    // panel or full: what `explore` opens.
    function setOpenAs(value: string): string {
      return ipc.service.setOpenAs(value) ? "ok" : "invalid-value"
    }

    // The side panel with its first-open tour, again.
    function tour(): string {
      ipc.service.setTourSeen(false)
      return ipc.service.summonExplorer("panel")
    }

    function barIcon(): string {
      return ipc.service.barIconShown ? "on" : "off"
    }

    function setBarIcon(value: string): string {
      return ipc.service.setBarIcon(value) ? "ok" : "invalid-value"
    }

    function lockOnKeyRemoval(): string {
      return ipc.service.lockOnKeyRemoval ? "on" : "off"
    }

    function setLockOnKeyRemoval(value: string): string {
      return ipc.service.setLockOnKeyRemoval(value) ? "ok" : "invalid-value"
    }

    function wakeOnKeyInsert(): string {
      return ipc.service.wakeOnKeyInsert ? "on" : "off"
    }

    function setWakeOnKeyInsert(value: string): string {
      return ipc.service.setWakeOnKeyInsert(value) ? "ok" : "invalid-value"
    }

    function fingerprintInDark(): string {
      return ipc.service.fingerprintInDark ? "on" : "off"
    }

    function setFingerprintInDark(value: string): string {
      return ipc.service.setFingerprintInDark(value) ? "ok" : "invalid-value"
    }

    function favorites(): string {
      return ipc.service.favorites.join("\n")
    }

    function toggleFavorite(id: string): string {
      return ipc.service.toggleFavorite(id) ? (ipc.service.favorites.indexOf(id) !== -1 ? "on" : "off") : "unknown-design"
    }

    function wallpaperBlur(): string {
      return ipc.service.wallpaperBlur
    }

    function setWallpaperBlur(value: string): string {
      return ipc.service.setWallpaperBlur(value) ? "ok" : "invalid-value"
    }

    function reduceMotion(): string {
      return ipc.service.reduceMotion
    }

    function setReduceMotion(value: string): string {
      return ipc.service.setReduceMotion(value) ? "ok" : "invalid-value"
    }

    function fieldItems(): string {
      return "layout=" + (ipc.service.showLayoutBadge ? "show" : "hide") + " caps=" + (ipc.service.showCapsBadge ? "show" : "hide")
        + " reveal=" + (ipc.service.allowPasswordToggle ? "show" : "hide") + " icons=" + (ipc.service.showAuthIcons ? "show" : "hide")
    }

    function setFieldItem(name: string, value: string): string {
      if (["show", "hide", "on", "off"].indexOf(value) === -1) return "invalid-value"
      return ipc.service.setFieldItem(name, value === "show" || value === "on") ? "ok" : "invalid-item"
    }

    // Kaizian's language, which the lock screen follows.
    function language(): string {
      return ipc.service.language
    }

    function size(): string {
      return Math.round(ipc.service.uiScale * 100) + "%"
    }

    function setSize(value: string): string {
      return ipc.service.setUiScale(value) ? "ok" : "invalid-value"
    }

    function wallpaperDim(): string {
      return ipc.service.wallpaperDim
    }

    function setWallpaperDim(value: string): string {
      return ipc.service.setWallpaperDim(value) ? "ok" : "invalid-value"
    }

    function wakeGrace(): string {
      return String(ipc.service.wakeInputGrace)
    }

    function setWakeGrace(value: string): string {
      return ipc.service.setWakeGrace(value) ? "ok" : "invalid-value"
    }

    function boot(): string {
      var applied = ipc.service.bootApplied.length > 0 ? ipc.service.bootApplied : "stock"
      return ipc.service.bootSetting + " (applied: " + applied + (ipc.service.bootApplying ? ", rebuilding" : "") + ")"
    }

    function setBoot(value: string): string {
      if (ipc.service.bootBusy) return "busy"
      return ipc.service.setBoot(value) ? "ok" : "unknown-boot"
    }

    // Record a boot choice and apply it now (Settings' boot screen row).
    function useBoot(value: string): string {
      if (ipc.service.bootBusy) return "busy"
      return ipc.service.useBoot(value) ? "ok" : "unknown-boot"
    }

    function setBootResync(value: string): string {
      return ipc.service.setBootResync(value === "on" || value === "true") ? "ok" : "failed"
    }

    function bootRotation(): string {
      return (ipc.service.bootRotation || []).join(",")
    }

    function toggleBootRotation(id: string): string {
      return ipc.service.toggleBootRotation(id) ? "ok" : "failed"
    }

    function enableBootRotation(): string {
      ipc.service.enableBootRotation()
      return "ok"
    }

    function setBootClipSeconds(value: string): string {
      return ipc.service.setBootClipSeconds(value) ? "ok" : "failed"
    }

    // design or plain, see bootShutdown.
    function bootShutdown(): string {
      return ipc.service.bootShutdown
    }

    function setBootShutdown(value: string): string {
      return ipc.service.setBootShutdown(value) ? "ok" : "invalid-value (design or plain)"
    }

    // show or hide, see bootClock.
    function bootClock(): string {
      return ipc.service.bootClock
    }

    function setBootClock(value: string): string {
      return ipc.service.setBootClock(value) ? "ok" : "invalid-value (show or hide)"
    }

    function previewDesign(id: string): string {
      ipc.service.rescanUserDesigns()
      if (!Designs.byId(String(id || ""), ipc.service.userDesigns)) return "unknown-design"
      ipc.service.previewDesignId = String(id)
      ipc.service.previewUnlocking = false
      ipc.service.refreshBackground()
      ipc.service.refreshFingerprintStatus()
      ipc.service.previewVisible = true
      return "ok"
    }

    function monitors(): string {
      var screens = Quickshell.screens || []
      return JSON.stringify(screens.map(function(s) { return { name: s.name, width: s.width, height: s.height, input: ipc.service.showsInput(s) } }))
    }

    function inputMonitor(): string {
      return ipc.service.inputMonitor
    }

    function setInputMonitor(name: string): string {
      return ipc.service.setInputMonitor(name) ? "ok" : "failed"
    }

    function unlockAnimation(): string {
      return ipc.service.unlockAnimated ? ipc.service.unlockAnimation + " " + ipc.service.unlockDuration + "ms" : "none"
    }

    function setUnlockAnimation(name: string): string {
      return ipc.service.setUnlockAnimation(name) ? "ok" : "unknown-animation"
    }

    function setUnlockDuration(ms: string): string {
      return ipc.service.setUnlockDuration(ms) ? "ok" : "out-of-range"
    }

    function previewUnlock(): string {
      if (!ipc.service.previewVisible) return "no-preview"
      var pd = Designs.byId(ipc.service.previewDesignId.length > 0 ? ipc.service.previewDesignId : ipc.service.designId, ipc.service.userDesigns)
      if (pd && pd.clip) {
        ipc.service.previewClipPlaying = true
        return "ok"
      }
      if (!ipc.service.unlockAnimated) {
        ipc.service.previewVisible = false
        ipc.service.previewDesignId = ""
        ipc.service.previewTyped = ""
        return "ok"
      }
      ipc.service.previewUnlocking = true
      ipc.service.startPreviewUnlock()
      return "ok"
    }

    // Feeds the preview's password field, so a demo can type without hands.
    function previewType(text: string): string {
      if (!ipc.service.previewVisible) return "no-preview"
      ipc.service.previewTyped = String(text || "")
      return "ok"
    }

    function previewFail(): string {
      ipc.service.previewFailure = ""
      ipc.service.previewFailure = "Authentication failed (1)"
      ipc.service.clearPreviewFailureSoon()
      return "ok"
    }

    function customize(id: string): string {
      return ipc.service.customizeDesign(id) ? "ok" : "unknown-design"
    }

    function editDesign(id: string): string {
      var d = Designs.byId(String(id || ""), ipc.service.userDesigns)
      if (!d || !d.path) return "not-a-custom-design"
      Quickshell.execDetached(["kaizian-launch-editor", decodeURIComponent(d.path.replace(/^file:\/\//, ""))])
      return "ok"
    }

    function reloadDesigns(): string {
      ipc.service.reloadDesigns()
      return "ok"
    }

    function rescanDesigns(): string {
      ipc.service.rescanUserDesigns()
      return "ok"
    }

    function rescanComponents(): string {
      ipc.service.rescanComponents()
      return "ok"
    }

    function components(): string {
      var names = []
      for (var i = 0; i < ipc.service.components.length; i++) names.push(ipc.service.components[i].comp.name)
      return names.length > 0 ? names.join("\n") : "none"
    }

    function avatar(): string {
      return ipc.service.avatarPath
    }

    function setAvatar(path: string): string {
      return ipc.service.setAvatar(path) ? "ok" : "failed"
    }

    function clearAvatar(): string {
      return ipc.service.clearAvatar() ? "ok" : "failed"
    }

    function resetAvatar(): string {
      return ipc.service.resetAvatar() ? "ok" : "failed"
    }

    function pickAvatar(): string {
      return ipc.service.pickAvatar(false) ? "ok" : "busy"
    }

    function video(): string {
      return ipc.service.videoPath.length > 0 ? ipc.service.videoPath : "none"
    }

    function setVideo(path: string): string {
      return ipc.service.setVideo(path) ? "ok" : "failed"
    }

    function clearVideo(): string {
      return ipc.service.clearVideo() ? "ok" : "failed"
    }

    function pickVideo(): string {
      return ipc.service.pickVideo(false, "video") ? "ok" : "busy"
    }

    function sting(): string {
      return ipc.service.stingPath.length > 0 ? ipc.service.stingPath : "none"
    }

    function setSting(path: string): string {
      return ipc.service.setSting(path) ? "ok" : "failed"
    }

    function clearSting(): string {
      return ipc.service.clearSting() ? "ok" : "failed"
    }

    function pickSting(): string {
      return ipc.service.pickVideo(false, "sting") ? "ok" : "busy"
    }

    function newClipDesign(): string {
      return ipc.service.pickVideo(false, "clip") ? "ok" : "busy"
    }

    function clipWallpaper(): string {
      return ipc.service.clipWallpaper ? "on" : "off"
    }

    function setClipWallpaper(on: string): string {
      return ipc.service.setClipWallpaper(on) ? "ok" : "failed"
    }

    function clipSpeed(): string {
      return String(ipc.service.clipSpeed)
    }

    function setClipSpeed(v: string): string {
      return ipc.service.setClipSpeed(v) ? "ok" : "failed"
    }

    // Security-key sign-in on the lock screen (status: fido2Installed,
    // fido2Enabled). Off leaves PAM alone, so the key still works elsewhere.
    function setFido2Enabled(on: string): string {
      if (["on", "off", "true", "false"].indexOf(on) === -1) return "invalid-value (on or off)"
      return ipc.service.setFido2Enabled(on) ? "ok" : "failed"
    }

    // The install check (extras/doctor.sh), in a terminal, with its fixes.
    function doctor(): string {
      return ipc.service.runDoctor() ? "ok" : "busy"
    }

    function clockFormat(): string {
      return ipc.service.twelveHour ? "12" : "24"
    }

    function setClockFormat(v: string): string {
      return ipc.service.setTwelveHour(v === "12" || v === "12h" || v === "true" || v === "on") ? "ok" : "failed"
    }

    function createClipDesign(path: string): string {
      return ipc.service.createClipDesign(path) ? "ok" : "failed"
    }

    function deleteDesign(id: string): string {
      return ipc.service.deleteDesign(id) ? "ok" : "failed"
    }

    function deleteBootItem(id: string): string {
      return ipc.service.deleteBootItem(id) ? "ok" : "failed"
    }

    function stingVolume(): string {
      return String(ipc.service.stingVolume)
    }

    function setStingVolume(value: string): string {
      return ipc.service.setStingVolume(value) ? "ok" : "failed"
    }

    function previewSting(): string {
      if (ipc.service.stingPath.length === 0) return "no-clip"
      return ipc.service.playSting() ? "ok" : "busy"
    }

    // The side panel or the full explorer, whichever Settings > System >
    // Opens as says.
    function explore(): string {
      return ipc.service.summonExplorer(ipc.service.openAs)
    }

    // The same, whatever the setting says.
    function explorePanel(): string {
      return ipc.service.summonExplorer("panel")
    }

    function exploreFull(): string {
      return ipc.service.summonExplorer("full")
    }

    // Open the built-in editor on a custom boot layout.
    function editBootLayout(name: string): string {
      if (!ipc.service.loadBootDesign(String(name || ""))) return "invalid-name"
      // The layout arrives (bootDesignLoaded) once the file is read: after
      // the window's open, in order.
      return ipc.service.openExplorerApp({})
    }

    function openDesigner(): string {
      ipc.service.rescanUserDesigns()
      return ipc.service.openExplorerApp({ designer: true })
    }

    // Open the explorer on a specific tab: styling, animation, boot or
    // settings. Also handy for scripting and screenshots.
    function exploreTab(tab: string): string {
      ipc.service.rescanUserDesigns()
      return ipc.service.openExplorerApp({ tab: String(tab || "styling") })
    }
  }
}
