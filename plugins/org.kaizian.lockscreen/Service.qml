import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Designs.js" as Designs
import "DisplayPower.js" as DisplayPower
import "designs/Bounded.js" as Bounded
import "designs" as Parts

Item {
  id: root

  property var shell: null
  property var manifest: null
  property string kaizianPath: ""

  // This plugin's entry in shell.json's plugins[], which the shell keeps
  // current (pluginConfig); every setting below is read from it and written
  // back whole through updateEntryInline (writeEntry).
  readonly property var settingsEntry: shell && shell.pluginConfig && typeof shell.pluginConfig === "object"
    ? shell.pluginConfig : ({})

  // selected design lives on this plugin's entry in shell.json
  readonly property string pluginId: manifest && manifest.id ? String(manifest.id) : "org.kaizian.lockscreen"
  property string designOverride: ""
  readonly property string configuredDesignId: {
    var entry = root.settingsEntry
    if (entry.design) return String(entry.design)
    return Designs.DEFAULT_ID
  }
  readonly property string designId: designOverride.length > 0 ? designOverride : configuredDesignId
  readonly property bool designHasClip: {
    var r = designsRevision
    var d = Designs.byId(designId, userDesigns)
    return !!(d && d.clip)
  }
  // The video file behind the current clip design; user ClipDesigns get their
  // clipFile filled in by the lock-designs scan.
  readonly property string designClipPath: {
    var r = designsRevision
    var d = Designs.byId(designId, userDesigns)
    if (!d || !d.clip || !d.clipFile) return ""
    return home + "/.config/kaizian/lock-videos/" + d.clipFile
  }

  // "all" or an output name (see `kaizian-shell lock monitors`). Other
  // monitors get the companion screen.
  property string inputMonitorOverride: ""
  readonly property string configuredInputMonitor: {
    var entry = root.settingsEntry
    if (entry.inputMonitor) return String(entry.inputMonitor)
    return "all"
  }
  readonly property string inputMonitor: inputMonitorOverride.length > 0 ? inputMonitorOverride : configuredInputMonitor

  // How the lock screen leaves the screen when the password checks out. Off by
  // default, the unlock stays instant until it is turned on. Saved on the
  // plugin entry as `unlock` and `unlockMs`.
  readonly property var unlockAnimations: ["fade", "zoom", "rise", "none"]
  readonly property int defaultUnlockDuration: 400
  property string unlockOverride: ""
  property int unlockDurationOverride: -1
  readonly property string configuredUnlock: {
    var entry = root.settingsEntry
    if (entry.unlock) return String(entry.unlock)
    return "none"
  }
  readonly property int configuredUnlockDuration: {
    var entry = root.settingsEntry
    if (entry.unlockMs !== undefined)
      return Math.max(0, Math.min(2000, Number(entry.unlockMs) || 0))
    return defaultUnlockDuration
  }
  readonly property string unlockAnimation: {
    var value = unlockOverride.length > 0 ? unlockOverride : configuredUnlock
    return unlockAnimations.indexOf(value) === -1 ? "none" : value
  }
  readonly property int unlockDuration: unlockDurationOverride >= 0 ? unlockDurationOverride : configuredUnlockDuration
  readonly property bool unlockAnimated: unlockAnimation !== "none" && unlockDuration > 0

  // How long the unlock screen stays lit before the display is blanked. The
  // session is locked before every suspend, so on a machine that sleeps this
  // delay is what the user sees on resume: too short and the screen goes dark
  // before there is time to type. Saved on the plugin entry as `blankMs`.
  readonly property int defaultBlankDelay: 5000
  property int blankDelayOverride: -1
  readonly property int configuredBlankDelay: {
    var entry = root.settingsEntry
    if (entry.blankMs !== undefined)
      return Math.max(1000, Math.min(3600000, Number(entry.blankMs) || defaultBlankDelay))
    return defaultBlankDelay
  }
  readonly property int blankDelay: blankDelayOverride >= 0 ? blankDelayOverride : configuredBlankDelay

  // How long after the wake has run the password field stays inert, so the
  // keys that lit a dark panel do not land in the password. Nothing reports a
  // panel as physically lit, so this is the allowance for one to come up; 0
  // drops only the keys pressed before the wake ran. Saved on the plugin entry
  // as `wakeGraceMs`.
  readonly property int defaultWakeGrace: 1000
  readonly property int maxWakeGrace: 5000
  property int wakeGraceOverride: -1
  readonly property int configuredWakeGrace: {
    var entry = root.settingsEntry
    if (entry.wakeGraceMs !== undefined)
      return Math.max(0, Math.min(maxWakeGrace, Number(entry.wakeGraceMs) || 0))
    return defaultWakeGrace
  }
  readonly property int wakeInputGrace: wakeGraceOverride >= 0 ? wakeGraceOverride : configuredWakeGrace

  // Sleep, restart and shut down from the lock screen. Off by default: a
  // locked machine anyone can reboot is a different trade than a locked
  // machine that only takes a password, and that is the owner's call. Saved
  // on the plugin entry as `powerActions`.
  property int powerActionsOverride: -1
  readonly property bool configuredPowerActions: {
    var entry = root.settingsEntry
    return entry.powerActions === true
  }
  readonly property bool powerActions: powerActionsOverride >= 0 ? powerActionsOverride === 1 : configuredPowerActions

  // Kaizian's own command, so a lock screen reboot is the reboot the menu
  // does. Nothing here runs without the setting on and a second click.
  function runPowerAction(action) {
    if (!powerActions) return false
    if (action === "suspend") Quickshell.execDetached(["systemctl", "suspend"])
    else if (action === "reboot" || action === "shutdown") Quickshell.execDetached(["kaizian-system", action])
    else return false
    logEvent("power-action=" + action)
    return true
  }

  // When true the display stays powered while locked: the DPMS-off is skipped
  // entirely, so video designs keep playing and slow monitors are never
  // re-blanked. Takes precedence over blankDelay. Lives on the plugin entry
  // in shell.json.
  property int keepDisplayOnOverride: -1
  readonly property bool configuredKeepDisplayOn: {
    var entry = root.settingsEntry
    return entry.keepDisplayOn === true
  }
  readonly property bool keepDisplayOn: keepDisplayOnOverride >= 0 ? keepDisplayOnOverride === 1 : configuredKeepDisplayOn

  // Some monitors drop off the bus when DPMS turns them off (a lone DisplayPort
  // panel on NVIDIA). With no output left while the session lock is
  // held the shell dies, relaunches, recovers the stranded lock and blanks
  // again -- a loop for as long as the session stays locked. The blank leaves
  // a marker in the runtime dir that the wake removes, so a shell that starts
  // up and finds it knows its predecessor died with the display off, and
  // keeps the displays lit for the rest of this login instead.
  // Never /tmp: a shared directory where another account could plant a link.
  readonly property string blankMarkerDir: (Quickshell.env("XDG_RUNTIME_DIR") || (Quickshell.env("HOME") + "/.cache")) + "/kaizian-lockscreen"
  property bool blankCrashed: false

  // Opt-in HDMI workaround; Never still applies independently on every setup.
  readonly property bool displayBlankingSuppressed: keepDisplayOn || blankCrashed || DisplayPower.keepDisplaysOn(
    root.settingsEntry, Quickshell.screens)
  onDisplayBlankingSuppressedChanged: {
    // The one-shot blank timer may already have fired while HDMI was present.
    // Start a fresh delay on disconnect (or when the option is turned off).
    if (lockRequested && !displayBlankingSuppressed) armBlankTimer()
  }

  // Avatar picture for the designs that show the user. The chosen path lives on
  // the plugin entry in shell.json; "none" there means the user cleared it and
  // wants the initial back, an empty setting falls back to the usual dotfiles.
  property string avatarOverride: ""
  readonly property string configuredAvatar: {
    var entry = root.settingsEntry
    if (entry.avatar) return String(entry.avatar)
    return ""
  }
  property string detectedAvatar: ""
  property int avatarVersion: 0
  readonly property string avatarSetting: avatarOverride.length > 0 ? avatarOverride : configuredAvatar
  readonly property string avatarPath: avatarSetting === "none" ? ""
    : (avatarSetting.length > 0 ? avatarSetting : detectedAvatar)
  readonly property string avatarUrl: {
    if (avatarPath.length === 0) return ""
    var encoded = String(avatarPath).split("/").map(encodeURIComponent).join("/")
    return "file://" + encoded + "?v=" + avatarVersion
  }

  // A looping video for the designs that show one (Motion), and a clip that
  // plays over the desktop right after the password checks out. Both live on
  // the plugin entry in shell.json, as `video` and `sting`; "none" there means
  // it was cleared on purpose.
  property string videoOverride: ""
  readonly property string configuredVideo: {
    var entry = root.settingsEntry
    if (entry.video) return String(entry.video)
    return ""
  }
  readonly property string videoSetting: videoOverride.length > 0 ? videoOverride : configuredVideo
  readonly property string videoPath: videoSetting === "none" ? "" : videoSetting

  property string stingOverride: ""
  readonly property string configuredSting: {
    var entry = root.settingsEntry
    if (entry.sting) return String(entry.sting)
    return ""
  }
  readonly property string stingSetting: stingOverride.length > 0 ? stingOverride : configuredSting
  readonly property string stingPath: stingSetting === "none" ? "" : stingSetting
  readonly property string stingUrl: {
    if (stingPath.length === 0) return ""
    var encoded = String(stingPath).split("/").map(encodeURIComponent).join("/")
    return "file://" + encoded
  }

  property int stingVolumeOverride: -1
  readonly property int configuredStingVolume: {
    var entry = root.settingsEntry
    if (entry.stingVolume !== undefined)
      return Math.max(0, Math.min(100, Number(entry.stingVolume) || 0))
    return 0
  }
  readonly property int stingVolume: stingVolumeOverride >= 0 ? stingVolumeOverride : configuredStingVolume

  // How fast unlock clips play, 1.0 is natural speed. Applies to the clip
  // designs and the separate unlock clip. Saved on the plugin entry as
  // `clipSpeed` when it is not 1.
  property real clipSpeedOverride: -1
  readonly property real configuredClipSpeed: {
    var entry = root.settingsEntry
    if (entry.clipSpeed !== undefined) {
      var v = Number(entry.clipSpeed)
      if (isFinite(v) && v > 0) return Math.max(0.25, Math.min(4, v))
    }
    return 1
  }
  readonly property real clipSpeed: clipSpeedOverride > 0 ? clipSpeedOverride : configuredClipSpeed

  function setClipSpeed(v) {
    var speed = Number(v)
    if (!isFinite(speed) || speed <= 0) return false
    speed = Math.max(0.25, Math.min(4, speed))
    clipSpeedOverride = speed
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (speed === 1) delete current.clipSpeed
      else current.clipSpeed = speed
      writeEntry(current)
    }
    logEvent("clip-speed=" + speed)
    return true
  }

  // 24-hour clocks by default; on, every design's clock reads 12-hour with
  // AM/PM. Saved on the plugin entry as `clock12` only when it is on, so a
  // 24-hour setup keeps the entry it always had.
  property int twelveHourOverride: -1
  readonly property bool configuredTwelveHour: {
    var entry = root.settingsEntry
    if (entry.clock12 !== undefined)
      return entry.clock12 === true || String(entry.clock12) === "true"
    return false
  }
  readonly property bool twelveHour: twelveHourOverride >= 0 ? twelveHourOverride === 1 : configuredTwelveHour

  function setTwelveHour(v) {
    var on = v === true || v === 1 || v === "true" || v === "12" || v === "on"
    twelveHourOverride = on ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) current.clock12 = true
      else delete current.clock12
      writeEntry(current)
    }
    logEvent("clock=" + (on ? "12h" : "24h"))
    return true
  }

  // What `kaizian-shell lock explore` opens: the side panel, which has a
  // button for the full explorer, or the full explorer straight away. Saved on
  // the plugin entry as `openAs`. An entry from before the side panel has
  // settings on it and no `openAs`, and keeps opening the full explorer; a new
  // install opens the panel. writeEntry() puts the answer on the entry with
  // the first setting saved, so it does not flip once there is one.
  property string openAsOverride: ""
  readonly property string configuredOpenAs: {
    var entry = root.settingsEntry
    if (entry.openAs === "panel" || entry.openAs === "full") return entry.openAs
    return settingKeys(entry).length > 0 ? "full" : "panel"
  }
  readonly property string openAs: openAsOverride.length > 0 ? openAsOverride : configuredOpenAs

  function setOpenAs(value) {
    var v = String(value || "")
    if (v !== "panel" && v !== "full") return false
    openAsOverride = v
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      current.openAs = v
      writeEntry(current)
    }
    logEvent("open-as=" + v)
    return true
  }

  // Lockscreen Settings' card size, from its zoom slider: the width in pixels
  // a design's card aims for. 0 is the smallest, the most columns that fit (up
  // to three). The window turns it into columns as it is resized. Saved on the
  // plugin entry as `explorerZoom`.
  property int explorerZoomOverride: -1
  readonly property int configuredExplorerZoom: {
    var entry = root.settingsEntry
    var n = Math.round(Number(entry.explorerZoom))
    return isFinite(n) && n > 0 ? Math.min(n, 4000) : 0
  }
  readonly property int explorerZoom: explorerZoomOverride >= 0 ? explorerZoomOverride : configuredExplorerZoom

  function setExplorerZoom(value) {
    var n = Math.round(Number(value))
    if (!isFinite(n) || n < 0 || n > 4000) return false
    if (n === root.explorerZoom) return true
    explorerZoomOverride = n
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      current.explorerZoom = n
      writeEntry(current)
    }
    return true
  }

  // The side panel's first-open tour has been through, or skipped. Saved on
  // the plugin entry as `tourSeen`, so it shows once per install.
  property int tourSeenOverride: -1
  readonly property bool configuredTourSeen: {
    var entry = root.settingsEntry
    if (entry.tourSeen !== undefined)
      return entry.tourSeen === true || String(entry.tourSeen) === "true"
    return false
  }
  readonly property bool tourSeen: tourSeenOverride >= 0 ? tourSeenOverride === 1 : configuredTourSeen

  function setTourSeen(value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    if (on === tourSeen) return true
    tourSeenOverride = on ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) current.tourSeen = true
      else delete current.tourSeen
      writeEntry(current)
    }
    return true
  }

  // After an unlock, a notification for the failed attempts made while you
  // were away. On by default: it says nothing unless somebody tried. Saved on
  // the plugin entry as `awayReportOff` only when it is turned off.
  property int awayReportOverride: -1
  readonly property bool configuredAwayReport: {
    var entry = root.settingsEntry
    if (entry.awayReportOff !== undefined)
      return !(entry.awayReportOff === true || String(entry.awayReportOff) === "true")
    return true
  }
  readonly property bool awayReport: awayReportOverride >= 0 ? awayReportOverride === 1 : configuredAwayReport

  // Both off by default. Pulling the security key out locks the session, and
  // plugging it in lights a blanked lock screen ready for a touch. Saved on
  // the plugin entry as `lockOnKeyRemoval` and `wakeOnKeyInsert`, only when on.
  property int lockOnKeyRemovalOverride: -1
  readonly property bool configuredLockOnKeyRemoval: pluginFlag("lockOnKeyRemoval")
  readonly property bool lockOnKeyRemoval: lockOnKeyRemovalOverride >= 0 ? lockOnKeyRemovalOverride === 1 : configuredLockOnKeyRemoval
  property int wakeOnKeyInsertOverride: -1
  readonly property bool configuredWakeOnKeyInsert: pluginFlag("wakeOnKeyInsert")
  readonly property bool wakeOnKeyInsert: wakeOnKeyInsertOverride >= 0 ? wakeOnKeyInsertOverride === 1 : configuredWakeOnKeyInsert

  // On by default: the reader keeps listening behind a dark panel, so a touch
  // unlocks it. Off rests the reader until the panel wakes, for readers that
  // reset on every claim. Saved on the plugin entry as `fingerprintDarkOff`,
  // only when off.
  property int fingerprintDarkOffOverride: -1
  readonly property bool configuredFingerprintDarkOff: pluginFlag("fingerprintDarkOff")
  readonly property bool fingerprintInDark: !(fingerprintDarkOffOverride >= 0 ? fingerprintDarkOffOverride === 1 : configuredFingerprintDarkOff)

  function pluginFlag(name) {
    var entry = root.settingsEntry
    return entry[name] === true
  }

  function setPluginFlag(name, value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    var off = value === false || value === "false" || value === 0 || value === "0" || value === "off"
    if (!on && !off) return false
    if (name === "lockOnKeyRemoval") lockOnKeyRemovalOverride = on ? 1 : 0
    else if (name === "wakeOnKeyInsert") wakeOnKeyInsertOverride = on ? 1 : 0
    else if (name === "fingerprintDarkOff") fingerprintDarkOffOverride = on ? 1 : 0
    else return false
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) current[name] = true
      else delete current[name]
      writeEntry(current)
    }
    logEvent(name + "=" + (on ? "on" : "off"))
    return true
  }

  function setLockOnKeyRemoval(value) { return setPluginFlag("lockOnKeyRemoval", value) }
  function setWakeOnKeyInsert(value) { return setPluginFlag("wakeOnKeyInsert", value) }

  function setFingerprintInDark(value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    var off = value === false || value === "false" || value === 0 || value === "0" || value === "off"
    if (!on && !off) return false
    setPluginFlag("fingerprintDarkOff", !on)
    if (on) Qt.callLater(startFingerprint)
    return true
  }

  function setAwayReport(value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    var off = value === false || value === "false" || value === 0 || value === "0" || value === "off"
    if (!on && !off) return false

    awayReportOverride = on ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) delete current.awayReportOff
      else current.awayReportOff = true
      writeEntry(current)
    }
    logEvent("away-report=" + (on ? "on" : "off"))
    return true
  }

  // When each failed attempt of this lock happened. The ones that run into
  // the unlock, each within awayGapMs of the next, are the person unlocking
  // getting it wrong on the way in; anything before that is reported.
  readonly property int awayGapMs: 30000
  property var failureTimes: []
  property var pendingAwayReport: null

  function awayFailures(unlockAt) {
    var times = failureTimes.slice()
    var edge = unlockAt
    while (times.length > 0 && edge - times[times.length - 1] <= awayGapMs)
      edge = times.pop()
    return times
  }

  function sendAwayReport(times) {
    var count = times.length
    var last = new Date(times[count - 1])
    var today = new Date()
    var locale = Qt.locale(lockStrings.formatLocale)
    var clock = last.toLocaleString(locale, twelveHour ? "h:mm AP" : "HH:mm")
    var when = last.toDateString() === today.toDateString() ? clock : last.toLocaleString(locale, "ddd") + " " + clock
    var summary = count === 1 ? t("1 failed attempt to unlock") : t("%1 failed attempts to unlock").arg(count)
    Quickshell.execDetached(["notify-send", "-a", t("Lock screen"), summary,
                             t("While the screen was locked, the last at %1").arg(when)])
    logEvent("away-report count=" + count)
  }

  // Designs starred with F in the explorer, listed under Favorites. Saved on
  // the plugin entry as `favorites`, a list of design ids, only once there is
  // one; ids of designs that no longer exist are kept and simply not shown.
  property var favoritesOverride: null
  readonly property var configuredFavorites: {
    var entry = root.settingsEntry
    if (Array.isArray(entry.favorites))
      return entry.favorites.map(function(id) { return String(id) })
    return []
  }
  readonly property var favorites: favoritesOverride !== null ? favoritesOverride : configuredFavorites

  function setFavorite(id, on) {
    var key = String(id || "")
    if (key.length === 0 || !Designs.byId(key, root.userDesigns)) return false
    var next = favorites.filter(function(f) { return f !== key })
    if (on) next.push(key)
    favoritesOverride = next
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (next.length > 0) current.favorites = next
      else delete current.favorites
      writeEntry(current)
    }
    logEvent("favorite " + key + "=" + (on ? "on" : "off"))
    return true
  }

  function toggleFavorite(id) {
    return setFavorite(id, favorites.indexOf(String(id || "")) === -1)
  }

  // What the password field shows beside the text, each shown unless hidden
  // in Settings. Saved on the plugin entry as hideLayoutBadge, hideCapsBadge,
  // hidePasswordToggle and hideAuthIcons, and only while hidden.
  readonly property var fieldItems: ({ layout: "hideLayoutBadge", caps: "hideCapsBadge",
                                       reveal: "hidePasswordToggle", icons: "hideAuthIcons" })
  property var fieldItemOverrides: ({})
  function fieldItemHidden(key) {
    if (fieldItemOverrides[key] !== undefined) return fieldItemOverrides[key]
    var entry = root.settingsEntry
    return entry[key] === true
  }
  readonly property bool showLayoutBadge: !fieldItemHidden("hideLayoutBadge")
  readonly property bool showCapsBadge: !fieldItemHidden("hideCapsBadge")
  readonly property bool allowPasswordToggle: !fieldItemHidden("hidePasswordToggle")
  readonly property bool showAuthIcons: !fieldItemHidden("hideAuthIcons")

  function setFieldItem(name, show) {
    var key = fieldItems[String(name || "")]
    if (!key) return false
    var on = show === true || show === "true" || show === "on" || show === "show" || show === 1
    var next = {}
    for (var k in fieldItemOverrides) next[k] = fieldItemOverrides[k]
    next[key] = !on
    fieldItemOverrides = next
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) delete current[key]
      else current[key] = true
      writeEntry(current)
    }
    logEvent("field-" + name + "=" + (on ? "show" : "hide"))
    return true
  }

  // The lock screen's language is Kaizian's (LockStrings.qml): designs read
  // it as lock.language, and t() gives the service's own text in it.
  LockStrings { id: lockStrings }
  readonly property string language: lockStrings.language
  function t(text) { return lockStrings.tr(text) }

  // Reduce motion: off, on, or only while on battery. Size: how much larger
  // than the design drew itself the lock screen is shown. Both are applied by
  // LockHost to every design, and saved on the plugin entry as `reduceMotion`
  // and `uiScale` only once they are changed.
  readonly property var reduceMotionOptions: ["off", "on", "battery"]
  readonly property var uiScaleOptions: [1, 1.25, 1.5]
  property string reduceMotionOverride: ""
  property real uiScaleOverride: 0
  readonly property string configuredReduceMotion: {
    var entry = root.settingsEntry
    if (reduceMotionOptions.indexOf(String(entry.reduceMotion)) !== -1)
      return String(entry.reduceMotion)
    return "off"
  }
  readonly property real configuredUiScale: {
    var entry = root.settingsEntry
    if (uiScaleOptions.indexOf(Number(entry.uiScale)) !== -1)
      return Number(entry.uiScale)
    return 1
  }
  readonly property string reduceMotion: reduceMotionOverride.length > 0 ? reduceMotionOverride : configuredReduceMotion
  readonly property real uiScale: uiScaleOverride > 0 ? uiScaleOverride : configuredUiScale
  readonly property bool onBattery: powerState.item ? powerState.item.onBattery === true : false
  // A battery running down while the screen is locked is easy to miss: the
  // lock screen says so at this level or below, on every design, while the
  // machine is not charging.
  readonly property int batteryLowAt: 15
  readonly property int batteryPercent: powerState.item ? powerState.item.percent : -1
  readonly property bool batteryLow: onBattery && batteryPercent >= 0 && batteryPercent <= batteryLowAt
  readonly property bool motionReduced: reduceMotion === "on" || (reduceMotion === "battery" && onBattery)

  Loader {
    id: powerState
    source: "PowerState.qml"
  }

  function setReduceMotion(value) {
    var text = String(value === undefined ? "" : value).trim().toLowerCase()
    if (text === "true" || text === "1") text = "on"
    if (text === "false" || text === "0") text = "off"
    if (reduceMotionOptions.indexOf(text) === -1) return false
    reduceMotionOverride = text
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (text === "off") delete current.reduceMotion
      else current.reduceMotion = text
      writeEntry(current)
    }
    logEvent("reduce-motion=" + text)
    return true
  }

  function setUiScale(value) {
    var text = String(value === undefined ? "" : value).trim().replace(/%$/, "")
    var n = Number(text)
    if (n >= 50) n = n / 100
    if (uiScaleOptions.indexOf(n) === -1) return false
    uiScaleOverride = n
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (n === 1) delete current.uiScale
      else current.uiScale = n
      writeEntry(current)
    }
    logEvent("ui-scale=" + n)
    return true
  }

  // How the wallpaper behind a design looks. Blur replaces the design's own
  // (sharp, soft or heavy); dim moves the design's own up or down, since some
  // designs darken the picture a lot to keep their text readable and one
  // value for all of them would undo that. "design" leaves both alone and is
  // not written, so the entry only gets `wallpaperBlur` / `wallpaperDim` once
  // they are changed.
  readonly property var wallpaperBlurOptions: ({ design: -1, sharp: 0, soft: 0.45, heavy: 1 })
  readonly property var wallpaperDimOptions: ({ design: 0, lighter: -0.15, darker: 0.2 })
  property string wallpaperBlurOverride: ""
  property string wallpaperDimOverride: ""
  function configuredWallpaperOption(key, options) {
    var entry = root.settingsEntry
    if (options[String(entry[key])] !== undefined)
      return String(entry[key])
    return "design"
  }
  readonly property string wallpaperBlur: wallpaperBlurOverride.length > 0 ? wallpaperBlurOverride
                                                                           : configuredWallpaperOption("wallpaperBlur", wallpaperBlurOptions)
  readonly property string wallpaperDim: wallpaperDimOverride.length > 0 ? wallpaperDimOverride
                                                                         : configuredWallpaperOption("wallpaperDim", wallpaperDimOptions)
  readonly property real wallpaperBlurValue: wallpaperBlurOptions[wallpaperBlur]
  readonly property real wallpaperDimShift: wallpaperDimOptions[wallpaperDim]

  function setWallpaperOption(key, value, options) {
    var text = String(value === undefined ? "" : value).trim().toLowerCase()
    if (options[text] === undefined) return false
    if (key === "wallpaperBlur") wallpaperBlurOverride = text
    else wallpaperDimOverride = text
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (text === "design") delete current[key]
      else current[key] = text
      writeEntry(current)
    }
    logEvent(key + "=" + text)
    return true
  }
  function setWallpaperBlur(value) { return setWallpaperOption("wallpaperBlur", value, wallpaperBlurOptions) }
  function setWallpaperDim(value) { return setWallpaperOption("wallpaperDim", value, wallpaperDimOptions) }

  // Security-key unlock, on whenever a key is set up. Saved on the plugin
  // entry as `fido2Off` only when it is turned off, so a setup that never
  // touches this keeps the entry it always had.
  property int fido2EnabledOverride: -1
  readonly property bool configuredFido2Enabled: {
    var entry = root.settingsEntry
    if (entry.fido2Off !== undefined)
      return !(entry.fido2Off === true || String(entry.fido2Off) === "true")
    return true
  }
  readonly property bool fido2Enabled: fido2EnabledOverride >= 0 ? fido2EnabledOverride === 1 : configuredFido2Enabled

  function setFido2Enabled(v) {
    var on = v === true || v === 1 || v === "true" || v === "on"
    fido2EnabledOverride = on ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) delete current.fido2Off
      else current.fido2Off = true
      writeEntry(current)
    }
    // Turning it off mid-lock hands the screen back to the password.
    if (!on && fido2Active) setAuthMode("password")
    logEvent("fido2=" + (on ? "on" : "off"))
    return true
  }

  readonly property string backgroundUrl: {
    if (backgroundPath.length === 0) return ""
    var encoded = String(backgroundPath).split("/").map(encodeURIComponent).join("/")
    return "file://" + encoded + "?v=" + backgroundVersion
  }

  function showsInput(screen) {
    if (inputMonitor === "all" || !screen) return true
    var names = []
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) if (screens[i] && screens[i].name) names.push(screens[i].name)
    if (names.indexOf(inputMonitor) === -1) return true
    return screen.name === inputMonitor
  }

  function pluginEntry() {
    return Util.cloneJson(root.settingsEntry)
  }

  // Every setting is saved read-modify-write on this plugin's entry, and the
  // shell replaces the entry with what it is handed and updates pluginConfig
  // before it returns, so two changes made back to back both land.
  function writeEntry(entry) {
    if (entry.openAs === undefined) entry.openAs = root.openAs
    saveSettingsBackup(entry)
    return shell.updateEntryInline(pluginId, entry)
  }

  // A copy of these settings outside ~/.config/kaizian/plugins/. Kaizian drops
  // a plugin's entry from shell.json when the plugin is removed, so removing
  // and adding it again -- the usual way out of a broken install -- started
  // over from every default. Every write is mirrored here, and at startup an
  // entry with no settings left takes them back from the copy. The copy always
  // matches the last write, so settings put back to their defaults stay that
  // way; deleting the file is how to really start over.
  readonly property string settingsBackupPath: home + "/.config/kaizian/lockscreen.json"
  // Keys Kaizian keeps on the entry for itself.
  readonly property var hostEntryKeys: ["id", "enabled"]
  property bool settingsRestoreChecked: false
  // The copy is a few hundred bytes of settings; anything bigger is not it.
  readonly property int settingsCopyMaxBytes: 65536

  // Writes only. The file is the user's to edit or replace with anything, and
  // a FileView loads whatever sits at its path: a FIFO would stall the shell
  // and an oversized file would sit in its memory. Reads go through
  // settingsCopyRead, which checks the file before handing it over.
  FileView {
    id: settingsBackup
    path: root.settingsBackupPath
    preload: false
    atomicWrites: true
    printErrors: false
  }

  function settingKeys(entry) {
    return Object.keys(entry || {}).filter(function(k) { return hostEntryKeys.indexOf(k) === -1 })
  }

  function saveSettingsBackup(entry) {
    var copy = {}
    settingKeys(entry).forEach(function(k) { copy[k] = entry[k] })
    settingsBackup.setText(JSON.stringify(copy, null, 2) + "\n")
  }

  // Exit 0 with the file on stdout, 1 when there is nothing at the path,
  // 2 when what is there is not a plain file (a symlink or FIFO included),
  // 3 when it is over the cap. The cap bounds the read as well as the
  // check, so a file growing in between still cannot get past it.
  Process {
    id: settingsCopyRead
    command: Bounded.run(["bash", "-c",
      "f=$1; max=$2; " +
      "[ -e \"$f\" ] || [ -L \"$f\" ] || exit 1; " +
      "[ -f \"$f\" ] && [ ! -L \"$f\" ] || exit 2; " +
      "[ \"$(stat -c %s -- \"$f\")\" -le \"$max\" ] || exit 3; " +
      "head -c \"$max\" -- \"$f\"",
      "bash", root.settingsBackupPath, String(root.settingsCopyMaxBytes)], { deadline: 10, cap: 1048576 })
    stdout: StdioCollector { id: settingsCopyOut; waitForEnd: true }
    onExited: function(exitCode) { root.applySettingsCopy(exitCode, String(settingsCopyOut.text || "")) }
  }

  function restoreSettings() {
    if (settingsRestoreChecked) return
    settingsRestoreChecked = true
    if (!shell || typeof shell.updateEntryInline !== "function") return
    var current = pluginEntry()
    if (settingKeys(current).length > 0) {
      // The entry is the settings; the copy only has to match it. Writing it
      // here, without reading it first, is also what gives an install from
      // before the copy existed one.
      saveSettingsBackup(current)
      return
    }
    settingsCopyRead.running = true
  }

  function applySettingsCopy(exitCode, text) {
    if (exitCode === 1) return
    if (exitCode !== 0) {
      logEvent("settings-copy-skipped: " + (exitCode === 2 ? "not a plain file" : "over " + settingsCopyMaxBytes + " bytes"))
      return
    }
    var saved = null
    try { saved = JSON.parse(text) } catch (e) { saved = null }
    if (!saved || typeof saved !== "object" || Array.isArray(saved)) return
    var keys = settingKeys(saved)
    if (keys.length === 0) return
    // A setting saved while the copy was being read is newer than the copy.
    var current = pluginEntry()
    if (settingKeys(current).length > 0) return
    keys.forEach(function(k) { current[k] = saved[k] })
    writeEntry(current)
    logEvent("settings-restored " + keys.join(","))
  }

  // Once the entry has been read and the host has settled after a reload.
  Timer {
    id: settingsRestoreTimer
    interval: 2000
    onTriggered: root.restoreSettings()
  }

  function setInputMonitor(name) {
    var value = String(name || "all")
    inputMonitorOverride = value
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (value === "all") delete current.inputMonitor
      else current.inputMonitor = value
      writeEntry(current)
    }
    logEvent("input-monitor=" + value)
    return true
  }

  function setUnlockAnimation(name) {
    var value = String(name || "").trim().toLowerCase()
    if (unlockAnimations.indexOf(value) === -1) return false

    unlockOverride = value
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (value === "none") delete current.unlock
      else current.unlock = value
      writeEntry(current)
    }
    logEvent("unlock=" + value)
    return true
  }

  function setUnlockDuration(ms) {
    var text = String(ms === undefined ? "" : ms).trim()
    var value = Math.round(Number(text))
    if (text.length === 0 || !isFinite(value) || value < 0 || value > 2000) return false

    unlockDurationOverride = value
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (value === defaultUnlockDuration) delete current.unlockMs
      else current.unlockMs = value
      writeEntry(current)
    }
    logEvent("unlock-ms=" + value)
    return true
  }

  // Previous, play or pause, and next on the lock screen for whatever is
  // playing, with its title. Off by default: a locked screen says nothing
  // about what is playing unless asked to. Saved on the plugin entry as
  // `mediaControls`, and only on the screen the password goes in.
  property int mediaControlsOverride: -1
  readonly property bool configuredMediaControls: {
    var entry = root.settingsEntry
    return entry.mediaControls === true
  }
  readonly property bool mediaControls: mediaControlsOverride >= 0 ? mediaControlsOverride === 1 : configuredMediaControls

  function setMediaControls(value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    var off = value === false || value === "false" || value === 0 || value === "0" || value === "off"
    if (!on && !off) return false

    mediaControlsOverride = on ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) current.mediaControls = true
      else delete current.mediaControls
      writeEntry(current)
    }
    logEvent("media-controls=" + (on ? "on" : "off"))
    return true
  }

  // The design can follow the Kaizian theme. While this is on, the design
  // picked in the explorer is remembered for the theme that is active, and a
  // theme change brings that theme's design back; a theme with nothing
  // remembered keeps whatever is up. Saved on the plugin entry as `followTheme`
  // and `themeDesigns` ({ theme name: design id }). Off by default, and the
  // map stays when it is turned off, so turning it on again finds it.
  property int followThemeOverride: -1
  readonly property bool configuredFollowTheme: {
    var entry = root.settingsEntry
    return entry.followTheme === true
  }
  readonly property bool followTheme: followThemeOverride >= 0 ? followThemeOverride === 1 : configuredFollowTheme
  // The entry may load after the theme name did; the check runs again then.
  onConfiguredFollowThemeChanged: followThemeDesign()
  property var themeDesignsOverride: null
  readonly property var configuredThemeDesigns: {
    var entry = root.settingsEntry
    var map = entry.themeDesigns
    return map && typeof map === "object" && !Array.isArray(map) ? map : {}
  }
  readonly property var themeDesigns: themeDesignsOverride ? themeDesignsOverride : configuredThemeDesigns

  // themeDesigns with the current theme set to `id`; also the new override.
  function rememberThemeDesign(id) {
    var map = Util.cloneJson(themeDesigns) || {}
    if (bootCurrentTheme.length > 0) map[bootCurrentTheme] = String(id)
    themeDesignsOverride = map
    return map
  }

  function setFollowTheme(value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    var off = value === false || value === "false" || value === 0 || value === "0" || value === "off"
    if (!on && !off) return false

    followThemeOverride = on ? 1 : 0
    // Turning it on starts from the design that is up, so the current theme
    // has one straight away.
    var map = on ? rememberThemeDesign(designId) : themeDesigns
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) current.followTheme = true
      else delete current.followTheme
      if (Object.keys(map).length > 0) current.themeDesigns = map
      writeEntry(current)
    }
    logEvent("follow-theme=" + (on ? "on" : "off"))
    return true
  }

  // On a theme change, and once at startup for a theme switched while the
  // shell was off: the design remembered for the theme that is now active.
  function followThemeDesign() {
    if (!followTheme || rotateDesigns !== "off" || bootCurrentTheme.length === 0) return
    var want = themeDesigns[bootCurrentTheme]
    if (!want || String(want) === designId || !Designs.byId(String(want), root.userDesigns)) return
    logEvent("theme-design " + bootCurrentTheme + " -> " + want)
    setDesign(String(want))
  }

  // A line for whoever finds the computer, drawn by DesignBase in the bottom
  // left corner of every design. Saved on the plugin entry as `ownerMessage`;
  // empty, the default, draws nothing. Whitespace is collapsed and the
  // length capped so a corner note stays one.
  property var ownerMessageOverride: null
  readonly property string configuredOwnerMessage: {
    var entry = root.settingsEntry
    // The same cap as setOwnerMessage: the file can say anything.
    if (entry.ownerMessage !== undefined) return String(entry.ownerMessage).substring(0, 120)
    return ""
  }
  readonly property string ownerMessage: ownerMessageOverride !== null ? ownerMessageOverride : configuredOwnerMessage
  readonly property int ownerMessageMaxLength: 120

  function setOwnerMessage(value) {
    var text = String(value === undefined || value === null ? "" : value).replace(/\s+/g, " ").trim()
    if (text.length > ownerMessageMaxLength) return false
    ownerMessageOverride = text
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (text.length > 0) current.ownerMessage = text
      else delete current.ownerMessage
      writeEntry(current)
    }
    logEvent("owner-message=" + (text.length > 0 ? "set" : "cleared"))
    return true
  }

  // The favorites can take turns: the next one each time the screen locks,
  // or a new one each day. Saved on the plugin entry as `rotateDesigns` (lock
  // or day; absent is off) and, for the daily turn, `rotatedOn`, the day it
  // last turned. Fewer than two favorites leaves nothing to rotate. While it
  // is on the rotation has the design, so the theme does not
  // (followThemeDesign).
  readonly property var rotateDesignsOptions: ["off", "lock", "day"]
  property string rotateDesignsOverride: ""
  readonly property string configuredRotateDesigns: {
    var entry = root.settingsEntry
    if ((entry.rotateDesigns === "lock" || entry.rotateDesigns === "day"))
      return entry.rotateDesigns
    return "off"
  }
  readonly property string rotateDesigns: rotateDesignsOverride.length > 0 ? rotateDesignsOverride : configuredRotateDesigns
  property string rotatedOnOverride: ""
  readonly property string configuredRotatedOn: {
    var entry = root.settingsEntry
    if (entry.rotatedOn) return String(entry.rotatedOn)
    return ""
  }
  readonly property string rotatedOn: rotatedOnOverride.length > 0 ? rotatedOnOverride : configuredRotatedOn

  function setRotateDesigns(value) {
    var v = String(value || "")
    if (rotateDesignsOptions.indexOf(v) === -1) return false
    rotateDesignsOverride = v
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (v === "off") {
        delete current.rotateDesigns
        delete current.rotatedOn
      } else {
        current.rotateDesigns = v
      }
      writeEntry(current)
    }
    logEvent("rotate-designs=" + v)
    return true
  }

  function localDay() {
    var d = new Date()
    return d.getFullYear() + "-" + ("0" + (d.getMonth() + 1)).slice(-2) + "-" + ("0" + d.getDate()).slice(-2)
  }

  // As the screen locks: the next favorite, when it is time for one. A
  // current design that is not a favorite hands over to the first.
  function rotateDesign() {
    if (rotateDesigns === "off") return
    var pool = favorites.filter(function(id) { return !!Designs.byId(id, root.userDesigns) })
    if (pool.length < 2) return
    var day = localDay()
    if (rotateDesigns === "day" && rotatedOn === day) return
    var next = pool[(pool.indexOf(designId) + 1) % pool.length]
    if (rotateDesigns === "day") rotatedOnOverride = day
    logEvent("rotate-design " + designId + " -> " + next)
    setDesign(next, rotateDesigns === "day" ? day : "turn")
  }

  function setPowerActions(value) {
    var on = value === true || value === "true" || value === 1 || value === "1" || value === "on"
    var off = value === false || value === "false" || value === 0 || value === "0" || value === "off"
    if (!on && !off) return false

    powerActionsOverride = on ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (on) current.powerActions = true
      else delete current.powerActions
      writeEntry(current)
    }
    logEvent("power-actions=" + (on ? "on" : "off"))
    return true
  }

  function setWakeGrace(ms) {
    var text = String(ms === undefined ? "" : ms).trim()
    var value = Math.round(Number(text))
    if (text.length === 0 || !isFinite(value) || value < 0 || value > maxWakeGrace) return false

    wakeGraceOverride = value
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (value === defaultWakeGrace) delete current.wakeGraceMs
      else current.wakeGraceMs = value
      writeEntry(current)
    }
    logEvent("wake-grace=" + value)
    return true
  }

  function setBlankDelay(ms) {
    var text = String(ms === undefined ? "" : ms).trim()
    var value = Math.round(Number(text))
    if (text.length === 0 || !isFinite(value) || value < 1000 || value > 3600000) return false

    blankDelayOverride = value
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (value === defaultBlankDelay) delete current.blankMs
      else current.blankMs = value
      writeEntry(current)
    }
    logEvent("blank-ms=" + value)
    return true
  }

  function setKeepDisplayOn(on) {
    var value = on === true || on === "true" || on === 1 || on === "1" || on === "on"
    var off = on === false || on === "false" || on === 0 || on === "0" || on === "off"
    if (!value && !off) return false
    keepDisplayOnOverride = value ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (!value) delete current.keepDisplayOn
      else current.keepDisplayOn = true
      writeEntry(current)
    }
    logEvent("keep-display-on=" + value)
    return true
  }

  property string previewDesignId: ""
  property string previewTyped: ""
  property string previewFailure: ""
  property bool previewUnlocking: false
  Timer { id: previewFailureTimer; interval: 2500; onTriggered: root.previewFailure = "" }
  function clearPreviewFailureSoon() { previewFailureTimer.restart() }

  // Runs the unlock animation on the preview so it can be seen without locking.
  function startPreviewUnlock() { previewUnlockTimer.restart() }
  function stopPreviewUnlock() { previewUnlockTimer.stop() }
  Timer {
    id: previewUnlockTimer
    interval: Math.max(1, root.unlockDuration + 80)
    repeat: false
    onTriggered: {
      root.previewVisible = false
      root.previewDesignId = ""
      root.previewTyped = ""
      root.previewUnlocking = false
    }
  }

  readonly property string userDesignsDir: home + "/.config/kaizian/lock-designs"
  property int designsRevision: 0
  // Designs found in userDesignsDir, see Designs.fromUserFile. Every reader
  // gets this list passed in rather than reading Designs.js module state.
  property var userDesigns: []

  function rescanUserDesigns() {
    if (!userDesignsProc.running) userDesignsProc.running = true
  }

  // The clip designs' videos ship in <plugin>/videos; link any that are
  // missing into ~/.config/kaizian/lock-videos, where ClipDesign and the
  // boot twins resolve them. Idempotent, never overwrites a user's file.
  Process {
    id: shippedClipsProc
    running: true
    command: Bounded.run(["bash", "-c",
      "dst=\"$HOME/.config/kaizian/lock-videos\"; mkdir -p \"$dst\"; for f in \"$0\"/videos/*.mp4; do [ -e \"$f\" ] || continue; b=$(basename \"$f\"); [ -e \"$dst/$b\" ] || ln -s \"$f\" \"$dst/$b\"; done",
      root.pluginDir], { deadline: 30 })
  }

  // Bumps the revision so every LockHost showing a user design reloads it.
  function reloadDesigns() {
    designsRevision += 1
  }

  readonly property string pluginDir: {
    var u = String(Qt.resolvedUrl("."))
    return decodeURIComponent(u.replace(/^file:\/\//, "")).replace(/\/$/, "")
  }

  // A timestamped backup copy left in ~/.config/kaizian/plugins/ is found as a
  // second plugin with this same id, and which of the two the shell loads is
  // not something either copy decides. It costs an afternoon to work out from
  // the symptoms, so say it plainly at startup.
  property var shadowingDirs: []

  Process {
    id: duplicatePluginProc
    // The id is matched in the manifest rather than parsed out of it: a
    // grep says whether this file claims the same id, which is the whole
    // question. Hidden directories count, and a backup copy is usually one.
    command: Bounded.run(["bash", "-c",
      "find \"$1\" -mindepth 2 -maxdepth 2 -name manifest.json -type f 2>/dev/null | while read -r m; do " +
      "grep -D skip -q \"\\\"id\\\"[[:space:]]*:[[:space:]]*\\\"$2\\\"\" \"$m\" && dirname \"$m\"; done",
      "bash", Quickshell.env("HOME") + "/.config/kaizian/plugins", root.pluginId], { deadline: 15, cap: 1048576 })
    stdout: StdioCollector { id: duplicatePluginStdout; waitForEnd: true }
    onExited: {
      var found = String(duplicatePluginStdout.text || "").split("\n")
        .map(function(line) { return line.trim().replace(/\/$/, "") })
        .filter(function(line) { return line.length > 0 && line !== root.pluginDir })
      root.shadowingDirs = found
      if (found.length === 0) return
      root.logEvent("shadowed-by " + found.join(" "))
      console.warn("lockscreen: another copy of this plugin is installed under the same id and"
        + " may load instead of this one: " + found.join(", ")
        + ". Move it out of ~/.config/kaizian/plugins/ (a backup belongs anywhere else).")
    }
  }

  // A third-party lock screen made to replace Kaizian's lock (clonedFrom
  // kaizian.lock) registers the same `lock` IPC target. Whichever loads first
  // keeps it, so `kaizian-shell lock explore` answers "Function not found" and
  // nothing in the shell says why. Ask the shell which plugins are on and name
  // the other one.
  property var rivalLockPlugins: []
  property bool rivalLockNotified: false

  Timer {
    id: rivalLockCheckTimer
    // After the shell has settled; right after a reload it may still list
    // plugins being swapped out.
    interval: 5000
    onTriggered: if (!rivalLockProc.running) rivalLockProc.running = true
  }

  Process {
    id: rivalLockProc
    command: Bounded.run(["kaizian-shell", "shell", "listPlugins"], { deadline: 15, cap: 1048576 })
    stdout: StdioCollector { id: rivalLockStdout; waitForEnd: true }
    onExited: {
      var plugins = []
      try { plugins = JSON.parse(String(rivalLockStdout.text || "[]")) } catch (e) { return }
      if (!Array.isArray(plugins)) return
      var found = plugins.filter(function(p) {
        return p && p.enabled === true && String(p.clonedFrom || "") === "kaizian.lock"
          && String(p.id || "") !== root.pluginId
      }).map(function(p) { return String(p.id) })
      root.rivalLockPlugins = found
      if (found.length === 0) return
      root.logEvent("rival-lock " + found.join(" "))
      console.warn("lockscreen: another lock screen plugin is enabled and may own the `lock` IPC target: "
        + found.join(", ") + ". Keep one: kaizian plugin disable " + found[0] + " && kaizian restart shell")
      if (root.rivalLockNotified) return
      root.rivalLockNotified = true
      Quickshell.execDetached(["notify-send", "-a", "Lockscreen Settings", found.join(", ") + " is also enabled",
        "Two lock screen plugins are on. Keep one:\nkaizian plugin disable " + found[0] + "\nkaizian restart shell"])
    }
  }

  // What the explorer's Settings offers when something is missing. Both run
  // in a terminal the user can see: apt asks for the password there, and
  // the doctor's report stays on screen until a key is pressed. Only the
  // packages the plugin itself uses can be asked for.
  readonly property var installablePackages: ["qml6-module-qtmultimedia", "qt6-image-formats-plugins"]
  readonly property string doctorPath: pluginDir + "/extras/doctor.sh"

  function shellQuote(text) { return "'" + String(text).replace(/'/g, "'\\''") + "'" }

  // The terminal is Kaizian's floating one. Whether it came up is read off
  // Hyprland's window list: a terminal that cannot start (Ghostty without
  // OpenGL 4.3, a missing default) would otherwise close the explorer onto
  // nothing at all, so then a notification gives the command to run by hand.
  property string terminalFallback: ""
  Process {
    id: terminalProc
    onExited: function(exitCode) {
      if (exitCode === 0) return
      root.logEvent("terminal-missing")
      Quickshell.execDetached(["notify-send", "-a", "Lockscreen Settings", "No terminal opened",
                               "Run this in a terminal instead:\n" + root.terminalFallback])
    }
  }

  function openInTerminal(command, fallback) {
    if (terminalProc.running) return false
    terminalFallback = fallback || command
    terminalProc.command = Bounded.run(["bash", root.libDir + "/open-in-terminal.sh", command], { deadline: 30 })
    terminalProc.running = true
    return true
  }

  function installPackages(names) {
    var list = (names || []).map(String).filter(function(n) { return installablePackages.indexOf(n) !== -1 })
    if (list.length === 0) return false
    var command = "kaizian-pkg-add " + list.join(" ") + " && kaizian restart shell"
    openInTerminal(command, command)
    logEvent("install " + list.join(" "))
    return true
  }

  // A second copy of the plugin found at startup (shadowingDirs), moved out of
  // the plugins folder by the doctor's --fix, which only ever moves what its
  // own check found. The check runs again after, so the warning goes.
  property bool movingCopies: false
  Process {
    id: moveCopiesProc
    command: Bounded.run(["bash", root.doctorPath, "--fix"], { deadline: 60 })
    onExited: {
      root.movingCopies = false
      root.logEvent("doctor-fix exit=" + exitCode)
      duplicatePluginProc.running = true
    }
  }
  function moveCopies() {
    if (moveCopiesProc.running || shadowingDirs.length === 0) return false
    movingCopies = true
    moveCopiesProc.running = true
    return true
  }

  function runDoctor() {
    if (!openInTerminal("bash " + shellQuote(doctorPath), "bash " + shellQuote(doctorPath))) return false
    logEvent("doctor")
    return true
  }

  readonly property string checkFido2AuthPath: pluginDir + "/check-fido2-auth.sh"

  // The lock in the bar (BarWidget.qml), a custom module in the bar layout
  // of shell.json put there by extras/bar-icon.sh: the Settings tab's "Bar
  // icon" row and `kaizian-shell lock setBarIcon on`. Whether it is there is
  // read off the file, which the shell rewrites when the layout changes.
  readonly property string barIconPath: pluginDir + "/extras/bar-icon.sh"
  readonly property bool barIconShown: {
    var layout = shell && shell.barConfig && shell.barConfig.layout ? shell.barConfig.layout : null
    var sections = ["left", "center", "right"]
    for (var s = 0; layout && s < sections.length; s++) {
      var items = Array.isArray(layout[sections[s]]) ? layout[sections[s]] : []
      for (var i = 0; i < items.length; i++)
        if (items[i] && String(items[i].id || "") === "lockscreen") return true
    }
    return false
  }

  function setBarIcon(v) {
    var on = v === true || v === 1 || v === "true" || v === "on" || v === "1"
    if (barIconApplyProc.running) return false
    barIconApplyProc.command = Bounded.run(on ? ["bash", barIconPath] : ["bash", barIconPath, "--remove"], { deadline: 30 })
    barIconApplyProc.running = true
    logEvent("bar-icon=" + (on ? "on" : "off"))
    return true
  }

  Process {
    id: barIconApplyProc
  }

  // Every embedded script that writes a file of the user's sources this first
  // (it arrives as the script's $0): an owner-checked, symlink-free directory
  // chain under $HOME and atomic replacement from inside the target directory.
  readonly property string safePathsLib: pluginDir + "/extras/safe-paths.sh"
  // The helper scripts the service runs (lib/*.sh), each taking its input as
  // arguments.
  readonly property string libDir: pluginDir + "/lib"

  signal designCustomized(string id, string path)

  // A stock design you have customized before opens that copy, the newest if
  // there are several; `fresh` makes a new copy anyway.
  function customizeDesign(id, fresh) {
    var d = String(id || "") === "new"
      ? { id: "new", file: "MyDesign.qml", name: "new", template: true }
      : Designs.byId(String(id || ""), root.userDesigns)
    if (!d) return false
    if (d.path) { designCustomized(d.id, decodeURIComponent(d.path.replace(/^file:\/\//, ""))); return true }
    var source = d.template ? pluginDir + "/extras/lock-designs/" + d.file : pluginDir + "/designs/" + d.file
    if (customizeProc.running) return false
    var importLine = 'import "../plugins/' + pluginId + '/designs"'
    customizeProc.command = Bounded.run(["bash", root.libDir + "/customize-design.sh", source, userDesignsDir, d.file.replace(/\.qml$/, ""), d.template ? "" : importLine, d.name, fresh || d.template ? "fresh" : ""], { deadline: 30, cap: 65536 })
    customizeProc.running = true
    return true
  }


  Process {
    id: customizeProc
    stdout: StdioCollector {
      id: customizeOut
      waitForEnd: true
      onStreamFinished: {
        var target = String(customizeOut.text || "").trim()
        if (target.length === 0) return
        var d = Designs.fromUserFile(target)
        if (!Designs.byId(d.id, root.userDesigns)) {
          root.userDesigns = root.userDesigns.concat([d])
          root.designsRevision += 1
        }
        root.designCustomized(d.id, target)
        root.rescanUserDesigns()
      }
    }
  }

  // ---------------------------------------------------------------- designer
  //
  // The visual designer writes ordinary designs into the same folder; a
  // layout comment at the top is what tells it apart, and is what lets the
  // designer open one again. Explorer.qml owns the editing, the service owns
  // the files.

  signal designerDesignCreated(string id, string path)

  // Makes the file and hands its path back, so the explorer can drop straight
  // into the designer on it.
  function createDesignerDesign(content) {
    if (designerCreateProc.running) return false
    designerCreateProc.command = Bounded.run(["bash", root.libDir + "/new-designer-design.sh", userDesignsDir, String(content)], { deadline: 30, cap: 65536 })
    designerCreateProc.running = true
    return true
  }


  Process {
    id: designerCreateProc
    stdout: StdioCollector {
      id: designerCreateOut
      waitForEnd: true
      onStreamFinished: {
        var target = String(designerCreateOut.text || "").trim()
        if (target.length === 0) return
        var d = Designs.fromUserFile(target)
        d.designer = true
        root.userDesigns = root.userDesigns.concat([d])
        root.designsRevision += 1
        root.designerDesignCreated(d.id, target)
        root.rescanUserDesigns()
        root.logEvent("designer-design=" + d.id)
      }
    }
  }

  // -------------------------------------------------------------- components
  //
  // Pieces saved out of the designer, so they can be dropped into any design
  // later. One JSON file each in ~/.config/kaizian/lock-components, written
  // on a single line; the scan below reads them all in one go.

  readonly property string componentsDir: home + "/.config/kaizian/lock-components"
  property var components: []

  function rescanComponents() {
    if (!componentsProc.running) componentsProc.running = true
  }

  function saveComponent(slug, json) {
    var safe = String(slug || "").toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+|-+$/g, "")
    if (safe.length === 0 || String(json || "").length === 0) return false
    if (componentSaveProc.running) return false
    if (String(json).length > 65536) return false
    componentSaveProc.command = Bounded.run(["bash", "-c",
      'source "$4" && safe_dir "$1" && printf %s "$3" | put_file "$1" "$2.json"', "savecomponent", componentsDir, safe, String(json), safePathsLib], { deadline: 15 })
    componentSaveProc.running = true
    logEvent("component-saved=" + safe)
    return true
  }

  function deleteComponent(slug) {
    var safe = String(slug || "").toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+|-+$/g, "")
    if (safe.length === 0) return false
    if (componentDeleteProc.running) return false
    componentDeleteProc.command = Bounded.run(["bash", "-c",
      'rm -f -- "$1/$2.json"', "delcomponent", componentsDir, safe], { deadline: 15 })
    componentDeleteProc.running = true
    logEvent("component-deleted=" + safe)
    return true
  }

  Process {
    id: componentsProc
    running: true
    // slug<TAB>json, one component per line. The files the designer writes
    // have no newlines in them; tr keeps a hand-edited one from splitting the
    // listing across lines. Plain files of at most 64 KiB only: a FIFO or a
    // huge file would hold the scan up.
    command: Bounded.run(["bash", "-c",
      'dir="$1"; mkdir -p "$dir"; for f in "$dir"/*.json; do [ -f "$f" ] && [ ! -L "$f" ] && [ "$(stat -c %s -- "$f")" -le 65536 ] || continue; printf "%s\\t" "$(basename "$f" .json)"; head -c 65536 -- "$f" | tr -d "\\n"; printf "\\n"; done',
      "components", root.componentsDir], { deadline: 15, cap: 1048576 })
    stdout: StdioCollector {
      id: componentsOut
      waitForEnd: true
      onStreamFinished: {
        var lines = String(componentsOut.text || "").split("\n")
        var list = []
        for (var i = 0; i < lines.length; i++) {
          var tab = lines[i].indexOf("\t")
          if (tab === -1) continue
          var slug = lines[i].substring(0, tab).trim()
          try {
            var comp = JSON.parse(lines[i].substring(tab + 1))
            if (comp && comp.nodes instanceof Array) list.push({ slug: slug, comp: comp })
          } catch (e) {
            console.warn("lockscreen: cannot read component", slug, e)
          }
        }
        list.sort(function(a, b) { return String(a.comp.name).localeCompare(String(b.comp.name)) })
        if (JSON.stringify(list) === JSON.stringify(root.components)) return
        root.components = list
      }
    }
  }

  Process {
    id: componentSaveProc
    onExited: root.rescanComponents()
  }

  Process {
    id: componentDeleteProc
    onExited: root.rescanComponents()
  }

  // The file dialog again, for the designer's Image piece. Same dance as the
  // avatar: the explorer steps aside while it is up.
  signal imagePicked(string path)
  property bool imagePickReopens: false

  function pickImage(reopenExplorer) {
    if (imagePickProc.running) return false
    imagePickReopens = reopenExplorer === true
    imagePickProc.running = true
    return true
  }

  Process {
    id: imagePickProc
    command: Bounded.run(["kaizian-file-select", "--title", "Pick an image for the design", "--extensions", "png jpg jpeg webp svg"], { deadline: 1800, cap: 65536 })
    stdout: StdioCollector {
      id: imagePickOut
      waitForEnd: true
      onStreamFinished: {
        var picked = String(imagePickOut.text || "").trim().split("\n")[0] || ""
        if (picked.length > 0) root.imagePicked(picked)
        if (root.imagePickReopens && root.shell && typeof root.shell.summon === "function")
          root.shell.summon(root.pluginId, "{}")
        root.imagePickReopens = false
      }
    }
  }

  // ------------------------------------------------------------------ avatar

  function setAvatar(path) {
    var value = String(path || "").trim()
    if (value.indexOf("file://") === 0) value = decodeURIComponent(value.replace(/^file:\/\//, ""))
    var setting = value.length > 0 ? value : "none"
    avatarOverride = setting
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      current.avatar = setting
      writeEntry(current)
    }
    avatarVersion += 1
    logEvent("avatar=" + setting)
    return true
  }

  function clearAvatar() {
    return setAvatar("")
  }

  // Back to the detected ~/.face and friends.
  function resetAvatar() {
    avatarOverride = ""
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      delete current.avatar
      writeEntry(current)
    }
    avatarVersion += 1
    detectAvatar()
    logEvent("avatar=auto")
    return true
  }

  function detectAvatar() {
    if (!detectAvatarProc.running) detectAvatarProc.running = true
  }

  // The desktop file chooser, so picking a picture is a normal file dialog.
  // The explorer grabs the keyboard, so it closes itself before asking for one
  // and comes back when the dialog is answered.
  property bool avatarPickReopens: false
  function pickAvatar(reopenExplorer) {
    if (avatarPickProc.running) return false
    avatarPickReopens = reopenExplorer === true
    avatarPickProc.running = true
    return true
  }


  Process {
    id: detectAvatarProc
    command: Bounded.run(["bash", root.libDir + "/detect-avatar.sh"], { deadline: 15, cap: 65536 })
    stdout: StdioCollector {
      id: detectAvatarOut
      waitForEnd: true
      onStreamFinished: {
        var found = String(detectAvatarOut.text || "").trim().split("\n")[0] || ""
        if (found !== root.detectedAvatar) {
          root.detectedAvatar = found
          root.avatarVersion += 1
        }
      }
    }
  }

  Process {
    id: avatarPickProc
    command: Bounded.run(["kaizian-file-select", "--title", "Pick a lock screen avatar", "--extensions", "png jpg jpeg webp"], { deadline: 1800, cap: 65536 })
    stdout: StdioCollector {
      id: avatarPickOut
      waitForEnd: true
      onStreamFinished: {
        var picked = String(avatarPickOut.text || "").trim().split("\n")[0] || ""
        if (picked.length > 0) root.setAvatar(picked)
        if (root.avatarPickReopens && root.shell && typeof root.shell.summon === "function")
          root.shell.summon(root.pluginId, "{}")
        root.avatarPickReopens = false
      }
    }
  }

  // ------------------------------------------------------------------- video

  function setVideo(path) {
    var value = String(path || "").trim()
    if (value.indexOf("file://") === 0) value = decodeURIComponent(value.replace(/^file:\/\//, ""))
    var setting = value.length > 0 ? value : "none"
    videoOverride = setting
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (setting === "none") delete current.video
      else current.video = setting
      writeEntry(current)
    }
    logEvent("video=" + setting)
    return true
  }

  function clearVideo() { return setVideo("") }

  function setSting(path) {
    var value = String(path || "").trim()
    if (value.indexOf("file://") === 0) value = decodeURIComponent(value.replace(/^file:\/\//, ""))
    var setting = value.length > 0 ? value : "none"
    stingOverride = setting
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (setting === "none") delete current.sting
      else current.sting = setting
      writeEntry(current)
    }
    logEvent("sting=" + setting)
    return true
  }

  function clearSting() { return setSting("") }

  function setStingVolume(value) {
    var text = String(value === undefined ? "" : value).trim()
    var v = Math.round(Number(text))
    if (text.length === 0 || !isFinite(v) || v < 0 || v > 100) return false
    stingVolumeOverride = v
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (v === 0) delete current.stingVolume
      else current.stingVolume = v
      writeEntry(current)
    }
    logEvent("sting-volume=" + v)
    return true
  }

  // Same dance as the avatar picker: the explorer steps aside for the dialog.
  property bool videoPickReopens: false
  property string videoPickTarget: "video"
  function pickVideo(reopenExplorer, target) {
    if (videoPickProc.running) return false
    videoPickTarget = String(target || "video")
    videoPickReopens = reopenExplorer === true
    videoPickProc.command = Bounded.run(["kaizian-file-select",
      "--title", videoPickTarget === "sting" ? "Pick an unlock clip"
        : videoPickTarget === "clip" ? "Pick a video for a new clip design"
        : "Pick a lock screen video",
      "--extensions", "mp4 mkv webm mov m4v"], { deadline: 1800, cap: 65536 })
    videoPickProc.running = true
    return true
  }

  Process {
    id: videoPickProc
    stdout: StdioCollector {
      id: videoPickOut
      waitForEnd: true
      onStreamFinished: {
        var picked = String(videoPickOut.text || "").trim().split("\n")[0] || ""
        if (picked.length > 0) {
          if (root.videoPickTarget === "sting") root.setSting(picked)
          else if (root.videoPickTarget === "clip") root.createClipDesign(picked)
          else root.setVideo(picked)
        }
        if (root.videoPickReopens && root.shell && typeof root.shell.summon === "function")
          root.shell.summon(root.pluginId, "{}")
        root.videoPickReopens = false
      }
    }
  }

  // A picked video becomes a one-line ClipDesign in ~/.config/kaizian/lock-designs,
  // with the file itself copied to ~/.config/kaizian/lock-videos where ClipDesign
  // resolves clips from. Same freeze-then-play-on-unlock behavior as Storm.
  signal clipDesignAdded(string id)

  function createClipDesign(path) {
    var src = String(path || "").trim()
    if (src.indexOf("file://") === 0) src = decodeURIComponent(src.replace(/^file:\/\//, ""))
    if (src.length === 0 || clipDesignProc.running) return false
    var importLine = 'import "../plugins/' + pluginId + '/designs"'
    clipDesignProc.command = Bounded.run(["bash", root.libDir + "/new-clip-design.sh",
      src, home + "/.config/kaizian/lock-videos", userDesignsDir, importLine], { deadline: 900, cap: 65536 })
    clipDesignProc.running = true
    return true
  }


  Process {
    id: clipDesignProc
    stdout: StdioCollector {
      id: clipDesignOut
      waitForEnd: true
      onStreamFinished: {
        var last = String(clipDesignOut.text || "").trim().split("\n").pop() || ""
        var parts = last.split("\t")
        var target = (parts[0] || "").trim()
        if (target.length === 0) return
        var d = Designs.fromUserFile(target)
        d.anim = true
        d.clip = true
        if (parts.length > 1 && parts[1].trim().length > 0) d.clipFile = parts[1].trim()
        root.userDesigns = root.userDesigns.concat([d])
        root.designsRevision += 1
        root.rescanUserDesigns()
        root.clipDesignAdded(d.id)
        root.logEvent("clip-design=" + target)
      }
    }
  }

  // Names that are joined into a path under one of the plugin's folders. They
  // arrive over IPC (any process of the account can call it), from the saved
  // settings and from design files, so they are held to a pattern instead of
  // trusted: no separator, no leading dot, no "..".
  function fileItemNameValid(n) {
    var v = String(n || "")
    return /^[A-Za-z0-9_-][A-Za-z0-9._ -]{0,127}$/.test(v) && v.indexOf("..") === -1
  }
  function layoutNameValid(n) {
    return /^[A-Za-z0-9_-]{1,64}$/.test(String(n || ""))
  }
  // A boot option: a design id, or video:/custom:/snapshot: and a name.
  function bootItemValid(v) {
    v = String(v || "")
    if (v.indexOf("custom:") === 0) return layoutNameValid(v.substring(7))
    if (v.indexOf("video:") === 0) return fileItemNameValid(v.substring(6))
    if (v.indexOf("snapshot:") === 0) return fileItemNameValid(v.substring(9))
    return /^[a-z0-9-]{1,32}$/.test(v)
  }

  // Delete a user design from ~/.config/kaizian/lock-designs. A clip design's
  // video goes with it, unless the boot screen, the Motion video or the unlock
  // clip still point at it, or another design names it.
  function deleteDesign(id) {
    var d = Designs.byId(String(id || ""), root.userDesigns)
    if (!d || !d.path) return false
    var file = decodeURIComponent(String(d.path).replace(/^file:\/\//, ""))
    if (file.indexOf(userDesignsDir + "/") !== 0) return false
    // The clip name is whatever the design file says; only a plain file name
    // in lock-videos is ever deleted along with it.
    var clip = String(d.clipFile || "")
    if (!fileItemNameValid(clip)) clip = ""
    if (clip.length > 0) {
      var tail = "/" + clip
      var keep = bootSetting === "video:" + clip
        || (videoPath.length >= tail.length && videoPath.lastIndexOf(tail) === videoPath.length - tail.length)
        || (stingPath.length >= tail.length && stingPath.lastIndexOf(tail) === stingPath.length - tail.length)
      if (keep) clip = ""
    }
    if (designId === d.id) setDesign(Designs.DEFAULT_ID)
    deleteDesignProc.command = Bounded.run(["bash", root.libDir + "/delete-design.sh",
      file, home + "/.config/kaizian/lock-videos", clip, userDesignsDir], { deadline: 30 })
    deleteDesignProc.running = true
    logEvent("delete-design=" + d.id)
    return true
  }


  Process {
    id: deleteDesignProc
    onExited: function(exitCode) {
      root.rescanUserDesigns()
      root.refreshBootLists()
    }
  }

  // Delete a boot card of the user's own: a video from
  // ~/.config/kaizian/lock-videos (video:<file>) or a custom boot layout
  // (custom:<name>, taking its generated lock design along). Videos still
  // used as the Motion video or the unlock clip are left alone.
  function deleteBootItem(id) {
    var v = String(id || "")
    if (v.indexOf("video:") !== 0 && v.indexOf("custom:") !== 0) return false
    if (!bootItemValid(v)) return false
    if (v.indexOf("video:") === 0) {
      var tail = "/" + v.substring(6)
      if ((videoPath.length >= tail.length && videoPath.lastIndexOf(tail) === videoPath.length - tail.length)
        || (stingPath.length >= tail.length && stingPath.lastIndexOf(tail) === stingPath.length - tail.length)) return false
    }
    if (bootSetting === v) setBoot("stock")
    deleteBootItemProc.command = Bounded.run(["bash", root.libDir + "/delete-boot-item.sh",
      v, home + "/.config/kaizian/lock-videos", home + "/.config/kaizian/boot-designs",
      home + "/.config/kaizian/lock-designs",
      home + "/.local/state/kaizian/lockscreen-boot-previews"], { deadline: 30 })
    deleteBootItemProc.running = true
    logEvent("delete-boot=" + v)
    return true
  }


  Process {
    id: deleteBootItemProc
    onExited: function(exitCode) {
      root.refreshBootLists()
      root.rescanUserDesigns()
      root.refreshBootPreviews()
    }
  }

  // The clip that plays once the lock surface is gone. It runs over the live
  // desktop rather than holding the session lock, so nothing it does can leave
  // the screen stuck: any key, any click, the end of the clip or the failsafe
  // timer takes it away.
  property bool stingPlaying: false

  function playSting() {
    if (stingPath.length === 0 || stingPlaying) return false
    // No player without qml6-module-qtmultimedia; setting stingPlaying anyway would
    // stick, since only the window's timers ever call endSting().
    if (!multimediaAvailable) return false
    stingPlaying = true
    logEvent("sting-playing")
    return true
  }

  function endSting() {
    if (!stingPlaying) return
    stingPlaying = false
    logEvent("sting-done")
    commitClipWallpaper()
  }

  // "The last frame becomes your wallpaper": with clipWallpaper on, the frame
  // the unlock video ends on is extracted while the screen is still locked and
  // handed to kaizian-theme-bg-set the moment the clip gives the screen back,
  // so the desktop opens exactly where the video stopped. Saved on the plugin
  // entry as `clipWallpaper: true`, off by default.
  property int clipWallpaperOverride: -1
  readonly property bool configuredClipWallpaper: {
    var entry = root.settingsEntry
    if (entry.clipWallpaper === true) return true
    return false
  }
  readonly property bool clipWallpaper: clipWallpaperOverride === -1 ? configuredClipWallpaper : clipWallpaperOverride === 1

  function setClipWallpaper(on) {
    var enabled = on === true || on === "true" || on === "on"
    clipWallpaperOverride = enabled ? 1 : 0
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      if (enabled) current.clipWallpaper = true
      else delete current.clipWallpaper
      writeEntry(current)
    }
    logEvent("clip-wallpaper=" + enabled)
    return true
  }

  property string preparedClipWallpaper: ""

  function prepareClipWallpaper(path) {
    if (!clipWallpaper || !path || String(path).length === 0) return
    if (clipWallPrepProc.running) return
    preparedClipWallpaper = ""
    clipWallPrepProc.command = Bounded.run(["bash", root.libDir + "/clip-wallpaper.sh",
      String(path), home + "/.local/state/kaizian/lockscreen-clip-wallpapers"], { deadline: 300, cap: 65536 })
    clipWallPrepProc.running = true
  }

  function commitClipWallpaper() {
    if (!clipWallpaper || preparedClipWallpaper.length === 0) return
    Quickshell.execDetached(["kaizian-theme-bg-set", preparedClipWallpaper])
    logEvent("clip-wallpaper-set=" + preparedClipWallpaper)
  }


  Process {
    id: clipWallPrepProc
    stdout: StdioCollector {
      id: clipWallPrepOut
      waitForEnd: true
      onStreamFinished: {
        root.preparedClipWallpaper = String(clipWallPrepOut.text || "").trim().split("\n").pop() || ""
      }
    }
  }

  signal bootResnapshotRequested(string designId, bool persist)
  signal exploreTabRequested(string tab)
  signal exploreViewRequested(string view)
  signal bootDesignLoaded(string name, string content)

  // The boot screen (BootScreen.qml), and what the rest of the service, the
  // facade and the IPC use of it.
  BootScreen { id: boot; service: root }
  function applyBoot(force, explicitTarget) { return boot.applyBoot(force, explicitTarget) }
  function applyBootSnapshot(id, persist, entryRect, extraRects) { return boot.applyBootSnapshot(id, persist, entryRect, extraRects) }
  property alias bootApplied: boot.bootApplied
  property alias bootAppliedTheme: boot.bootAppliedTheme
  property alias bootAppliedVersion: boot.bootAppliedVersion
  property alias bootApplying: boot.bootApplying
  property alias bootBusy: boot.bootBusy
  property alias bootClipSeconds: boot.bootClipSeconds
  property alias bootClock: boot.bootClock
  property alias bootCurrentTheme: boot.bootCurrentTheme
  property alias bootCustomDesigns: boot.bootCustomDesigns
  property alias bootPhase: boot.bootPhase
  property alias bootPhaseError: boot.bootPhaseError
  property alias bootPhaseTarget: boot.bootPhaseTarget
  property alias bootPreviewsPending: boot.bootPreviewsPending
  property alias bootPreviewsRunning: boot.bootPreviewsRunning
  property alias bootPreviewsVersion: boot.bootPreviewsVersion
  property alias bootResync: boot.bootResync
  property alias bootRotation: boot.bootRotation
  property alias bootSetting: boot.bootSetting
  property alias bootShutdown: boot.bootShutdown
  property alias bootVideos: boot.bootVideos
  function createBootDesign() { return boot.createBootDesign() }
  function enableBootRotation() { return boot.enableBootRotation() }
  function loadBootDesign(name) { return boot.loadBootDesign(name) }
  function maybeResyncBoot() { return boot.maybeResyncBoot() }
  function noteBootSnapshot(id) { return boot.noteBootSnapshot(id) }
  function noteBootSnapshotFailed(reason) { return boot.noteBootSnapshotFailed(reason) }
  function refreshBootLists() { return boot.refreshBootLists() }
  function refreshBootPreviews() { return boot.refreshBootPreviews() }
  function saveBootDesign(name, content) { return boot.saveBootDesign(name, content) }
  function setBoot(value) { return boot.setBoot(value) }
  function setBootClipSeconds(n) { return boot.setBootClipSeconds(n) }
  function setBootClock(value) { return boot.setBootClock(value) }
  function setBootResync(on) { return boot.setBootResync(on) }
  function setBootShutdown(value) { return boot.setBootShutdown(value) }
  function toggleBootRotation(id) { return boot.toggleBootRotation(id) }
  function useBoot(value) { return boot.useBoot(value) }

  // The Kaizian theme that is on: the boot screen resyncs its palette to it,
  // and the design follows it when asked to (followThemeDesign).
  // Watched by a FileView that never reads; the read is a CappedFile.
  FileView {
    path: root.stateHome + "/kaizian/current/theme.name"
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: themeNameFile.reload()
  }
  Parts.CappedFile {
    id: themeNameFile
    path: root.stateHome + "/kaizian/current/theme.name"
    maxBytes: 256
    onLoaded: {
      // Joined into preview file names; anything off a plain name is ignored.
      var t = String(text()).trim()
      root.bootCurrentTheme = /^[A-Za-z0-9._-]{1,64}$/.test(t) && t.indexOf("..") === -1 ? t : ""
      root.maybeResyncBoot()
      root.followThemeDesign()
    }
    onLoadFailed: root.bootCurrentTheme = ""
  }

  // `how` says what kind of pick this is. Nothing: a pick, filed under the
  // theme that is on while the design follows the theme. "all": a pick for
  // every theme, which forgets the per-theme picks so this design shows
  // whatever theme comes up. "turn", or a day: a rotation turn (rotateDesign),
  // which is not a pick, so the theme does not remember it; the day is saved.
  function setDesign(id, how) {
    var d = Designs.byId(String(id || ""), root.userDesigns)
    if (!d) return false
    designOverride = d.id
    var everywhere = how === "all"
    var map = followTheme && !how ? rememberThemeDesign(d.id) : null
    if (everywhere) themeDesignsOverride = {}
    if (shell && typeof shell.updateEntryInline === "function") {
      var current = pluginEntry()
      current.design = d.id
      if (map) current.themeDesigns = map
      if (everywhere) delete current.themeDesigns
      if (how && how !== "turn" && !everywhere) current.rotatedOn = how
      writeEntry(current)
    }
    logEvent("design=" + d.id + (everywhere ? " all-themes" : ""))
    if (bootSetting === "follow") applyBoot(false)
    return true
  }

  readonly property string home: Quickshell.env("HOME")
  readonly property string stateHome: home + "/.local/state"
  readonly property string userName: Quickshell.env("USER") || Quickshell.env("LOGNAME")
  readonly property string currentBackgroundLink: stateHome + "/kaizian/current/background"

  property bool lockRequested: false
  property bool pendingSessionLock: false
  property bool authenticatingPassword: false
  property bool fingerprintAuthenticating: false
  // Every fingerprint round is a PAM claim on the reader, and pam_fprintd resets
  // the device on each claim (the kernel logs a USB port reset per round). On a
  // dark panel nobody is there to touch it, so the rounds have to stop with the
  // screen, and a reader that errors out at once does not spin the PAM stack for
  // as long as the screen stays locked.
  readonly property int fingerprintRetryLimit: 5
  property int fingerprintMisses: 0
  property bool passwordPamConfigured: false
  property bool fingerprintConfigured: false
  // Security-key unlock is a mode the user is in. It does not run alongside
  // the password: pam_u2f gets its own PAM service and its own context, since
  // sharing kaizian-lock-password would send every mistyped password to the
  // key as a PIN attempt, and a key locks itself out after eight.
  property string authMode: "password" // "password" | "fido2"
  // Picked once per lock by the probe; a later probe never overrides a choice.
  property bool authModeSettled: false
  // What the probe found, and what the lock screen does with it. Everything
  // downstream reads fido2Configured, so the Settings toggle only has to turn
  // this one property off.
  property bool fido2Installed: false
  readonly property bool fido2Configured: fido2Installed && fido2Enabled
  property bool fido2TokenPresent: false
  property bool fido2Authenticating: false
  property bool fido2NeedsPin: false
  property string fido2Status: ""
  // What the fingerprint reader is saying, in pam_fprintd's own words: "Place
  // your finger on the fingerprint reader", "Failed to match fingerprint".
  // Empty while no scan is running. The fido2Status of the fingerprint path.
  property string fingerprintStatus: ""
  property bool fingerprintStatusIsError: false
  property string fingerprintPendingStatus: ""

  // A failed match is followed within a moment by the next attempt's prompt,
  // which would wipe it before anyone could read it. It is held on screen for
  // a beat, with the prompt that arrives meanwhile queued behind it. None of
  // it wakes the display: the prompt repeats after every attempt, and
  // pam_fprintd reports its own periodic timeout as an error too, so waking
  // on either would keep a blanked screen lit for as long as it is locked.
  // What a PAM module says is shown on the lock screen, so it is treated as
  // foreign text: the first line only, capped, and every design renders it as
  // PlainText. A module that sends markup, a novel or a screenful of newlines
  // cannot reshape the lock screen with it.
  readonly property int pamMessageMax: 120

  function pamMessageText(raw) {
    var text = String(raw || "").replace(/\s+/g, " ").trim()
    return text.length > pamMessageMax ? text.substring(0, pamMessageMax - 1) + "…" : text
  }

  function handleFingerprintMessage() {
    if (!lockRequested) return
    var text = pamMessageText(fingerprintPam.message)
    if (text.length === 0) return
    if (fingerprintPam.messageIsError) {
      fingerprintPendingStatus = ""
      fingerprintStatus = text
      fingerprintStatusIsError = true
      fingerprintErrorHold.restart()
      return
    }
    if (fingerprintErrorHold.running) {
      fingerprintPendingStatus = text
      return
    }
    fingerprintStatus = text
    fingerprintStatusIsError = false
  }

  function clearFingerprintStatus() {
    fingerprintErrorHold.stop()
    fingerprintPendingStatus = ""
    fingerprintStatus = ""
    fingerprintStatusIsError = false
  }
  // Last thing pam_u2f said that did not want an answer, i.e. the cue.
  property string fido2Cue: ""
  // PIN attempts in this lock. A wrong PIN costs one of the key's retries,
  // and the key itself refuses further PINs after three in a row until it is
  // replugged, so the screen stops offering it at the same point and asks for
  // the password. Attempts that never reached a PIN (no touch, no key) are
  // free and do not count.
  property int fido2PinAttempts: 0
  property bool fido2PinSubmitted: false
  readonly property int fido2PinAttemptLimit: 3
  // pam_u2f waits about 30s for a touch and then returns PamResult.Failed --
  // the same code a touch that did not verify gives. A round that ran the
  // whole wait with no PIN typed is the no-touch case, and it spends nothing:
  // no PIN retry, no on-key biometric retry. Anything shorter had a user in it.
  readonly property int fido2NoTouchMs: 20000
  property real fido2RoundStarted: 0
  // A touch that did not verify costs one of the key's own UV retries, not a
  // PIN retry, and the key caps those itself and resets them on a match. The
  // round is offered again rather than the user having to Tab back, and this
  // many in a row is the key at its own limit: hand over the password.
  readonly property int fido2TouchRetryLimit: 3
  property int fido2TouchMisses: 0
  // A failed round with no PIN in it waits here while the probe says whether
  // the key is still attached; see handleFido2Finished.
  property bool fido2FailurePending: false
  readonly property bool fido2Exhausted: fido2PinAttempts >= fido2PinAttemptLimit
  readonly property bool fido2Active: authMode === "fido2"
  property bool previewVisible: false
  property string enteredPassword: ""
  property string pendingPassword: ""
  property string failureMessage: ""
  property int failedAttempts: 0
  property string backgroundPath: ""
  property int backgroundVersion: 0
  property string lastEvent: "init"
  property string lastEventAt: ""
  property bool strandedLock: false
  property bool strandedLockResolved: false
  property bool unlocking: false
  // The clip designs (Storm, Eyes, ...) hold the lock surface while their
  // video plays through as the unlock. unlockPlayback reaches the design,
  // clipUnlocking is the hold, clipFailsafe the way out if the file misbehaves.
  property bool clipUnlocking: false
  property bool unlockPlayback: false
  // Set only by finishUnlock, which only a successful password, fingerprint
  // or security-key check reaches; releaseLock drops the session lock
  // for nothing else. A design says when its unlock clip is done, and a user
  // design is arbitrary QML: its word must never be enough on its own.
  property bool unlockAuthorized: false
  property bool previewClipPlaying: false
  // Nothing should decode video into a screen that is switched off.
  property bool screenBlanked: false
  // The layout being typed on, as a short code ("DK"), and whether that is
  // something other than a plain US keyboard. A password is typed blind, so a
  // layout switched since last time is invisible without this: the field shows
  // the code when it is not US. Read from Hyprland, which is what the session
  // is running under; anywhere else this stays empty and nothing is shown.
  property string keyboardLayout: ""
  // Caps lock, the other thing a password typed blind cannot show. The state
  // is read from Hyprland, never inferred from a key: Kaizian maps Caps Lock
  // to Compose by default (`compose:caps`), so the key that looks like it
  // toggles caps usually does not, and a lock screen that says CAPS when it
  // does not is worse than one that says nothing. Hyprland raises no event
  // for it either, so the lock screen asks while someone is typing into it,
  // at most this often.
  property bool capsLock: false
  readonly property int capsProbeInterval: 1500
  property double lastCapsProbe: 0

  function probeCapsLock() {
    var now = Date.now()
    if (now - lastCapsProbe < capsProbeInterval) return
    lastCapsProbe = now
    refreshKeyboardLayout()
  }
  readonly property bool foreignLayout: keyboardLayout.length > 0 && keyboardLayout !== "US"
  // With more than one layout configured the badge in the field switches to
  // the next one when clicked, the same as Hyprland's own layout toggle.
  property int keyboardLayoutCount: 1
  property string keyboardDevice: ""

  Process {
    id: switchLayoutProc
    command: Bounded.run(["hyprctl", "switchxkblayout", root.keyboardDevice.length > 0 ? root.keyboardDevice : "all", "next"], { deadline: 10 })
    onExited: root.refreshKeyboardLayout()
  }

  function switchKeyboardLayout() {
    if (keyboardLayoutCount < 2 || switchLayoutProc.running) return false
    switchLayoutProc.running = true
    logEvent("layout-switch")
    return true
  }

  function refreshKeyboardLayout() {
    if (!keyboardLayoutProc.running) keyboardLayoutProc.running = true
  }

  // Keys pressed into a dark panel only wake it: the field stays inert until
  // the wake has run and the panel has had wakeInputGrace to light up, so the
  // keystrokes that switched the screen on never land in the password.
  property bool inputBlocked: false
  // Set by a blank, taken by the one wake that undoes it. Only that wake runs
  // kaizian-system-wake and so starts the grace: if every key or pointer move
  // ran the helpers again, each run would push the grace back and the field
  // would stay inert for as long as anyone kept typing. A shell started over
  // a panel left dark still owes it one.
  property bool wakePending: true
  // Set for the wake that a resume from suspend runs. Nothing typed lit the
  // panel then, so that wake skips the grace.
  property bool resumeWake: false
  // A wake that came while the blank was still running, held until it is done.
  property bool wakeAfterBlank: false

  // With `misc:session_lock_xray` the compositor keeps drawing the desktop
  // under the lock surface, so the unlock fades straight into it and the
  // wallpaper the animation otherwise lands on would only be in the way.
  property bool sessionLockXray: false

  // Quickshell 0.3.2 omits lockStateChanged on normal unlock. Re-read
  // the native properties after release rather than retaining a stale binding.
  property int lockStateRevision: 0
  readonly property bool locked: {
    root.lockStateRevision
    return lockRequested || sessionLock.locked || sessionLock.secure
  }

  function refreshLockState() {
    lockStateRevision += 1
  }
  readonly property bool authenticating: authenticatingPassword || fingerprintAuthenticating || fido2Authenticating

  function realScreenCount() {
    var screens = Quickshell.screens || []
    var count = 0

    for (var i = 0; i < screens.length; i++) {
      var screen = screens[i]
      if (screen && screen.name && screen.width > 0 && screen.height > 0) count += 1
    }

    return count
  }

  function hasRealScreen() {
    return realScreenCount() > 0
  }

  function queueSessionLock() {
    pendingSessionLock = true
    if (!sessionLockStabilizeTimer.running) logEvent("lock-pending: screen-stabilizing")
    sessionLockStabilizeTimer.restart()
    if (!pendingSessionLockTimer.running) pendingSessionLockTimer.start()
  }

  function requestSessionLock() {
    // Only this copy's own request counts. `secure` can already be true with
    // no surface of ours -- a copy of this service that held the lock was
    // reloaded away, and Hyprland is showing its crashed-lock screen -- and
    // waiting on it then leaves that screen up for good.
    if (!lockRequested || sessionLock.locked) return
    if (sessionLockStabilizeTimer.running) return

    if (!hasRealScreen()) {
      if (!pendingSessionLock || lastEvent !== "lock-pending: no-real-screen") logEvent("lock-pending: no-real-screen")
      pendingSessionLock = true
      if (!pendingSessionLockTimer.running) pendingSessionLockTimer.start()
      return
    }

    pendingSessionLock = false
    pendingSessionLockTimer.stop()
    sessionLock.locked = true
  }

  // ext-session-lock outlives its client, and a restart carries no lock over, so
  // a session locked this early is an orphan behind Hyprland's failsafe. Outputs
  // are often still absent here, so ask until the answer means something.
  function checkStrandedLock() {
    if (strandedLockResolved || strandedLockCheckProc.running) return

    // A lock this shell took is nobody's orphan.
    if (locked || lockRequested) {
      strandedLockResolved = true
      return
    }

    strandedLockCheckProc.running = true
  }

  // Which copy of this service holds the lock. Kaizian hot-reloads a local
  // plugin when its files change and can run the new copy next to the old one
  // for a while; a lock the old copy holds is not an orphan, and locking again
  // from the new one leaves a second lock that never comes up. The holder says
  // so once a second in this file; a check that finds the session locked and
  // the claim fresh and someone else's waits, and takes over only once the
  // claim goes stale -- the holder gone with the session still locked.
  // The account's full name, for the designs' greetings (DesignBase.displayName).
  property string accountName: ""
  Process {
    id: accountNameProc
    running: true
    command: Bounded.run(["bash", "-c", "getent passwd -- \"$(id -un)\" | cut -d: -f5 | cut -d, -f1"], { deadline: 10, cap: 65536 })
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.accountName = String(text || "").trim().substring(0, 80)
    }
  }

  readonly property string lockClaimPath: (Quickshell.env("XDG_RUNTIME_DIR") || (Quickshell.env("HOME") + "/.cache")) + "/kaizian-lockscreen.lock-held"
  readonly property string instanceToken: String(Date.now()) + "-" + String(Math.floor(Math.random() * 1e9))
  readonly property bool holdsLock: {
    root.lockStateRevision
    return sessionLock.locked || sessionLock.secure
  }

  FileView {
    id: lockClaim
    path: root.lockClaimPath
    // Written, never read here.
    preload: false
    atomicWrites: true
    printErrors: false
  }

  Timer {
    id: lockClaimHeartbeat
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: root.holdsLock
    onTriggered: lockClaim.setText(root.instanceToken + "\n")
  }

  onHoldsLockChanged: if (!holdsLock) lockClaim.setText("")

  // A claim that was fresh: ask again until it is released or goes stale.
  Timer {
    id: strandedDeferTimer
    interval: 1500
    onTriggered: root.checkStrandedLock()
  }

  function recoverStrandedLock() {
    if (!strandedLock || locked || !passwordPamConfigured) return

    strandedLock = false
    logEvent("lock-stranded: recovering")
    beginLock()
  }

  function refreshBackground() {
    if (!readlinkProc.running) readlinkProc.running = true
  }

  function refreshFingerprintStatus() {
    if (!fingerprintCheckProc.running) fingerprintCheckProc.running = true
  }

  // A probe already running is not an answer to a request made after it
  // started, so the request is queued and the probe runs once more.
  // Capped: a flapping hidraw device (a bad cable, a receiver reconnecting)
  // could otherwise keep every answer discarded and a pending failure or the
  // next round waiting on it for good.
  property bool fido2ProbeQueued: false
  property int fido2ProbeReruns: 0
  readonly property int fido2ProbeRerunLimit: 2
  function refreshFido2Status() {
    if (fido2CheckProc.running) fido2ProbeQueued = true
    else fido2CheckProc.running = true
  }

  function refreshSessionLockXray() {
    if (!sessionLockXrayProc.running) sessionLockXrayProc.running = true
  }

  function logEvent(event) {
    lastEvent = event
    lastEventAt = new Date().toISOString()
    console.log("kaizian lock " + lastEventAt + " " + event)
  }

  function resetAuthenticationState() {
    enteredPassword = ""
    pendingPassword = ""
    failureMessage = ""
    failedAttempts = 0
    failureTimes = []
    fido2FailurePending = false
    authenticatingPassword = false
    fingerprintAuthenticating = false
    fingerprintRetryTimer.stop()
    fingerprintMisses = 0
    clearFingerprintStatus()
    if (passwordPam.active) passwordPam.abort()
    if (fingerprintPam.active) fingerprintPam.abort()
    abortFido2()
    fido2PinAttempts = 0
    fido2PinSubmitted = false
    fido2TouchMisses = 0
    authMode = "password"
    authModeSettled = false
  }

  function beginLock() {
    if (!passwordPamConfigured) {
      logEvent("lock-denied: missing-pam")
      return false
    }

    rotateDesign()
    cancelUnlockAnimation()
    resetAuthenticationState()
    inputBlocked = false
    inputUnblockTimer.stop()
    lockRequested = true
    armBlankTimer()
    logEvent("lock-requested")
    queueSessionLock()

    Qt.callLater(function() {
      root.refreshBackground()
      root.refreshFingerprintStatus()
      root.refreshFido2Status()
      root.refreshKeyboardLayout()
      root.refreshSessionLockXray()
      root.rescanUserDesigns()
      // The frame is ready before the unlock needs it.
      if (root.designHasClip) root.prepareClipWallpaper(root.designClipPath)
      else if (root.stingPath.length > 0) root.prepareClipWallpaper(root.stingPath)
    })

    return true
  }

  function finishUnlock() {
    if (!root.locked && !lockRequested) return
    if (unlocking || clipUnlocking) return
    unlockAuthorized = true

    var away = awayReport ? awayFailures(Date.now()) : []
    pendingAwayReport = away.length > 0 ? away : null
    lockRequested = false
    pendingSessionLock = false
    sessionLockStabilizeTimer.stop()
    pendingSessionLockTimer.stop()
    resetAuthenticationState()
    idleBlankTimer.stop()
    runWake()

    // The surface has to stay up while it animates away -- dropping the lock
    // first takes the screen with it. The timer also releases the lock if the
    // animation never runs, so nothing can leave the session stuck behind it.
    // A clip design keeps the surface and plays its video as the unlock. The
    // design says when it is done; the failsafe does not care what it thinks.
    // Without qml6-module-qtmultimedia a clip design has already fallen back to
    // Classic, so unlock instantly instead of waiting on the clip failsafe.
    // Reduce motion means no moving unlock either: no clip, no animation.
    if (designHasClip && multimediaAvailable && !motionReduced && (sessionLock.locked || sessionLock.secure)) {
      clipUnlocking = true
      unlockPlayback = true
      clipFailsafe.restart()
      // Second chance for designs picked while already locked.
      if (preparedClipWallpaper.length === 0) prepareClipWallpaper(designClipPath)
      logEvent("unlocking=clip")
      return
    }

    if (unlockAnimated && !motionReduced && (sessionLock.locked || sessionLock.secure)) {
      unlocking = true
      logEvent("unlocking=" + unlockAnimation)
      unlockTimer.restart()
      return
    }

    releaseLock()
  }

  function releaseLock() {
    if (!unlockAuthorized) {
      logEvent("unlock-refused (no authentication)")
      return
    }
    unlockAuthorized = false
    unlockTimer.stop()
    clipFailsafe.stop()
    var hadClip = clipUnlocking
    clipUnlocking = false
    unlockPlayback = false
    unlocking = false
    sessionLock.locked = false
    refreshLockState()
    logEvent("unlocked")
    if (pendingAwayReport) sendAwayReport(pendingAwayReport)
    pendingAwayReport = null
    // The clip was the whole show, no second video on top of it; and none at
    // all while motion is reduced.
    if (hadClip) commitClipWallpaper()
    else if (!motionReduced) playSting()
  }

  function cancelUnlockAnimation() {
    if (!unlocking && !clipUnlocking) return
    unlockAuthorized = false
    unlockTimer.stop()
    clipFailsafe.stop()
    unlocking = false
    clipUnlocking = false
    unlockPlayback = false
    logEvent("unlock-canceled")
  }

  function armBlankTimer() {
    idleBlankTimer.armedAt = Date.now()
    idleBlankTimer.restart()
  }

  function runWake() {
    var wasBlanked = screenBlanked
    screenBlanked = false
    if (wasBlanked && lockRequested && sessionLock.secure) Qt.callLater(retryFido2)
    // The panel coming back is the first moment a finger can be on the reader
    // again, and the misses from before the blank no longer describe this round.
    // A reader that paused on misses comes back the same way: any key, click or
    // pointer move lands here, and under Never no blank ever follows.
    if ((wasBlanked || fingerprintMisses >= fingerprintRetryLimit)
        && lockRequested && sessionLock.secure && fingerprintConfigured) {
      fingerprintMisses = 0
      Qt.callLater(startFingerprint)
    }
    // Failsafe: a wake that never exits must not leave the field inert.
    if (inputBlocked && !inputUnblockTimer.running) {
      inputUnblockTimer.interval = 3000
      inputUnblockTimer.restart()
    }
    if (wakePending && !wakeProcess.running) {
      wakePending = false
      // A key while the blank is still on its way would light the displays
      // before the blank switches them off, leaving the lock awake on dark
      // screens. The wake follows the blank instead.
      if (blankProcess.running) {
        wakeAfterBlank = true
        logEvent("wake: after the blank")
      } else {
        wakeProcess.running = true
      }
    }
    if (lockRequested) armBlankTimer()
  }

  // A lock that comes back from suspend comes back lit and ready to type,
  // whether its own blank or hypridle left the panel dark before the sleep.
  // A key that already woke it has started the grace; that ends here too.
  function wakeFromResume() {
    if (!lockRequested) return
    logEvent("resume")
    if (inputBlocked && !screenBlanked) {
      inputUnblockTimer.stop()
      inputBlocked = false
    }
    resumeWake = inputBlocked
    if (!wakeProcess.running) wakePending = true
    runWake()
  }

  function runBlank() {
    if (keepDisplayOn) return
    screenBlanked = !displayBlankingSuppressed
    inputBlocked = screenBlanked
    inputUnblockTimer.stop()
    wakePending = true
    wakeAfterBlank = false
    // A reader kept listening in the dark starts over there, even one that
    // paused on misses while the panel was lit.
    if (screenBlanked && fingerprintInDark && lockRequested && fingerprintConfigured) {
      fingerprintMisses = 0
      Qt.callLater(startFingerprint)
    }
    if (!blankProcess.running) blankProcess.running = true
  }

  function submitPassword(value) {
    var password = String(value || "")
    // A password submitted while on the key (emergency field, custom design)
    // is a password: leave key mode first so it never meets fido2Pam.
    if (password.length > 0 && fido2Active) setAuthMode("password")
    if (!lockRequested || authenticatingPassword || password.length === 0) return

    runWake()
    pendingPassword = password
    failureMessage = ""
    authenticatingPassword = true

    if (!passwordPam.start()) {
      handlePasswordFailure()
      return
    }

    Qt.callLater(respondToPasswordPrompt)
  }

  function respondToPasswordPrompt() {
    if (!authenticatingPassword || !passwordPam.active || !passwordPam.responseRequired) return
    passwordPam.respond(pendingPassword)
  }

  function handlePasswordFailure() {
    if (!lockRequested) return

    authenticatingPassword = false
    enteredPassword = ""
    pendingPassword = ""
    failedAttempts += 1
    failureTimes = failureTimes.concat([Date.now()])
    failureMessage = t("Authentication failed (%1)").arg(failedAttempts)
    runWake()
  }

  function startFingerprint() {
    if (!lockRequested || !sessionLock.secure || !fingerprintConfigured) return
    // Unless the reader is to keep listening in the dark, a round behind a
    // dark panel only claims the reader and resets it. Blanking stops the
    // rounds; the wake starts a fresh one.
    if (screenBlanked && !fingerprintInDark) return
    if (fingerprintPam.active || fingerprintAuthenticating) return

    fingerprintAuthenticating = true
    if (!fingerprintPam.start()) {
      fingerprintAuthenticating = false
    }
  }

  function handleFingerprintFinished(result) {
    fingerprintAuthenticating = false

    if (!lockRequested) return
    // A match is a match even if the panel went dark mid-round. A miss from
    // that round says nothing about who is in front of the screen now.
    if (result === PamResult.Success) {
      finishUnlock()
    } else if (!screenBlanked) {
      fingerprintMissed()
    } else if (fingerprintInDark && fingerprintConfigured) {
      // Nobody can be counted as missing in the dark: keep listening.
      fingerprintRetryTimer.restart()
    }
  }

  function fingerprintMissed() {
    if (!lockRequested || !fingerprintConfigured || screenBlanked) return
    fingerprintMisses += 1
    if (fingerprintMisses < fingerprintRetryLimit) fingerprintRetryTimer.restart()
    else logEvent("fingerprint-paused after " + fingerprintMisses + " misses")
  }

  // Wake and retry ask the probe rather than trusting the last answer: a key
  // that left while the session slept is otherwise still "present", and the
  // first round after wake is charged for it. The probe starts the round.
  function retryFido2() {
    fido2TouchMisses = 0
    refreshFido2Status()
  }

  // Key mode when a key is enrolled and plugged in at lock time, password
  // otherwise. Runs from the probe, not beginLock(): the answer is a
  // subprocess away when the lock is requested.
  function settleAuthMode() {
    if (authModeSettled || !lockRequested) return
    if (!fido2Configured || !fido2TokenPresent || fido2Exhausted) return
    if (authenticatingPassword || enteredPassword.length > 0) return
    setAuthMode("fido2")
  }

  function setAuthMode(mode) {
    if (mode !== "password" && mode !== "fido2") return
    // Never yank the field while a password check is in flight.
    if (authenticatingPassword) return
    var switching = authMode !== mode && !(mode === "fido2" && !fido2Configured)
    if (switching) {
      if (authMode === "fido2") abortFido2()
      authMode = mode
      failureMessage = ""
      enteredPassword = ""
      pendingPassword = ""
      logEvent("auth-mode=" + mode)
    }
    // A request for a mode that cannot be entered still settles, so a later
    // probe does not override what the user asked for. A key plugged in
    // afterwards is still offered to an empty field; see fido2CheckProc.
    authModeSettled = true
  }

  // Glyph click, Tab from the password, Enter on the inert field: switch to
  // the key if not there yet, then look for it again and start. The probe's
  // onExited does the starting.
  function requestFido2() {
    if (!lockRequested || !fido2Configured) return
    if (fido2Exhausted) {
      failureMessage = t("Use your password")
      return
    }
    if (!fido2Active) setAuthMode("fido2")
    if (!fido2Active || fido2Authenticating) return
    failureMessage = ""
    fido2Status = t("Looking for your key…")
    refreshFido2Status()
  }

  // The key runs only behind a lock screen someone can actually see: a dark
  // panel means nobody is in front of it, and a key blinking there is asking
  // for a finger that is not coming.
  // Blanking ends the round; the wake starts a fresh one.
  function startFido2() {
    // Same gate as startFingerprint: a success before the surface is secure
    // would unlock a lock that never took.
    if (!lockRequested || !sessionLock.secure) return
    if (!fido2Active || !fido2Configured || fido2Exhausted) return
    if (fido2Pam.active || fido2Authenticating) return
    if (screenBlanked) return
    if (!fido2TokenPresent) {
      fido2Status = t("No security key found")
      return
    }

    // Anything typed before the key was found would be read-only in the field
    // from here on and end up in front of the PIN, costing a retry for nothing.
    enteredPassword = ""
    fido2NeedsPin = false
    fido2PinSubmitted = false
    fido2Cue = ""
    fido2Status = t("Waiting for your key…")
    fido2Authenticating = true
    fido2RoundStarted = Date.now()
    if (!fido2Pam.start()) {
      fido2Authenticating = false
      fido2Status = t("Could not start the key")
    }
  }

  function abortFido2() {
    // Cleared before abort(): whatever completed/error the abort emits is
    // then ignored by handleFido2Finished instead of counted as a failure.
    fido2Authenticating = false
    fido2NeedsPin = false
    fido2Status = ""
    fido2Cue = ""
    if (fido2Pam.active) fido2Pam.abort()
  }

  // pam_u2f asks for the PIN with a prompt that wants a response and announces
  // the touch with one that does not. The kind decides, never the wording.
  // It says nothing after a PIN is accepted, even though it then waits for a
  // touch, so the cue it did send is kept and put back at that point.
  function handleFido2Message() {
    if (!fido2Authenticating) return
    // Only the PIN prompt is asking the user for something. Waking on the
    // touch cue instead re-arms the blank timer once per round, so a lock with
    // a key plugged in would never go dark.
    if (fido2Pam.responseRequired) runWake()

    if (fido2Pam.responseRequired) {
      fido2NeedsPin = true
      fido2Status = t("Enter the PIN for your key")
      return
    }

    fido2NeedsPin = false
    var text = pamMessageText(fido2Pam.message)
    if (text.length > 0) {
      fido2Cue = text
      fido2Status = text
    }
  }

  function submitFido2Pin(pin) {
    var value = String(pin || "")
    if (!fido2Active || !fido2Authenticating || value.length === 0) return
    if (!fido2Pam.active || !fido2Pam.responseRequired) return

    fido2Pam.respond(value)
    fido2NeedsPin = false
    fido2PinSubmitted = true
    enteredPassword = ""
    // Not "Checking…": the key is lit and waiting for a finger, and the only
    // other sign of that is the light on the key itself.
    fido2Status = fido2Cue.length > 0 ? fido2Cue : "Touch your security key"
  }

  function handleFido2Finished(result) {
    if (!fido2Authenticating) return

    fido2Authenticating = false
    fido2NeedsPin = false
    enteredPassword = ""

    var elapsed = fido2RoundStarted ? Date.now() - fido2RoundStarted : 0
    fido2RoundStarted = 0

    if (!lockRequested) return
    // A touch is unambiguous even in the dark, so a success still unlocks.
    if (result === PamResult.Success) {
      finishUnlock()
      return
    }

    // A result from a round the blanking cut short says nothing about who is
    // in front of the screen now, and waking the panel to report it would
    // light the lock up for no one.
    if (screenBlanked) {
      fido2Status = ""
      logEvent("fido2-round dropped, screen dark")
      return
    }

    // Nobody touched the key: the module waited its whole time and gave up.
    // Nothing was spent and nobody tried, so it is not held against the user
    // and the round simply starts again -- otherwise a lock left alone for
    // longer than that wait looks like it is still on the key while nothing
    // is listening, and Tab is the only way back.
    if (!fido2PinSubmitted && elapsed >= fido2NoTouchMs) {
      fido2Status = ""
      logEvent("fido2-round again after " + elapsed + "ms")
      fido2RetryTimer.restart()
      return
    }

    // A key pulled out mid-round fails it at once, and so does every retry
    // after it: counted as misses, three of those arrive within a second and
    // a half, park the lock on the password, stop the hotplug watcher, and
    // report three failed attempts when nobody tried anything. A round with
    // no PIN in it asks the probe first; see fido2FailureChecked.
    // PAM can see the USB loss before udev removes the node, so a probe sent
    // at once can still find the key and charge a miss for an unplug. Give
    // it the same settle the hotplug path uses before asking.
    if (!fido2PinSubmitted) {
      fido2FailurePending = true
      fido2FailureSettle.restart()
      return
    }
    countFido2Failure()
  }

  // The probe answered for a round that failed without a PIN. Gone: say so,
  // stay on the key, and let the hotplug watcher (which runs while the key is
  // absent in key mode) start the next round when it is back. Still there:
  // it was a real miss.
  function fido2FailureChecked() {
    fido2FailurePending = false
    if (!lockRequested) return
    if (!fido2TokenPresent) {
      fido2Status = t("No security key found")
      failureMessage = ""
      logEvent("fido2-round ended, key removed")
      runWake()
      return
    }
    countFido2Failure()
  }

  function countFido2Failure() {
    // A PIN that went to the key is still the user's to spend again.
    var pinWasSubmitted = fido2PinSubmitted
    failedAttempts += 1
    failureTimes = failureTimes.concat([Date.now()])
    if (fido2PinSubmitted) fido2PinAttempts += 1
    fido2PinSubmitted = false
    fido2Status = ""
    if (fido2Exhausted) {
      // Three PINs went to the key in this lock. Whether they were wrong or a
      // bystander was guessing, the key is at its own limit and the rest of
      // its retries are not the lock screen's to spend. Back to the password;
      // setAuthMode clears failureMessage, so the message goes after it.
      setAuthMode("password")
      failureMessage = t("Use your password")
      logEvent("fido2-exhausted")
    } else {
      failureMessage = t("Security key failed (%1)").arg(failedAttempts)
      if (!pinWasSubmitted && fido2Active && fido2TokenPresent) {
        fido2TouchMisses += 1
        if (fido2TouchMisses < fido2TouchRetryLimit) fido2RetryTimer.restart()
        else {
          setAuthMode("password")
          // Short: the field elides, and the switch to the password is what
          // says where to go next.
          failureMessage = t("Too many tries")
          logEvent("fido2-paused after " + fido2TouchMisses + " misses")
        }
      }
    }
    runWake()
  }

  // The session lock's own state, for status (LockIpc.qml).
  readonly property bool sessionLocked: sessionLock.locked
  readonly property bool sessionSecure: sessionLock.secure

  WlSessionLock {
    id: sessionLock

    locked: false

    onSecureStateChanged: {
      // The native manager finishes changing its state after this signal.
      Qt.callLater(root.refreshLockState)
      root.logEvent("secure=" + secure)
      if (secure) {
        root.pendingSessionLock = false
        sessionLockStabilizeTimer.stop()
        pendingSessionLockTimer.stop()
        root.startFingerprint()
        root.startFido2()
      }
    }

    onLockStateChanged: {
      root.refreshLockState()
      root.logEvent("session-locked=" + locked)

      if (locked) {
        root.pendingSessionLock = false
        sessionLockStabilizeTimer.stop()
        pendingSessionLockTimer.stop()
      }

      if (!locked && root.lockRequested) {
        root.lockRequested = false
        root.pendingSessionLock = false
        sessionLockStabilizeTimer.stop()
        pendingSessionLockTimer.stop()
        root.resetAuthenticationState()
        root.runWake()
      }
    }

    WlSessionLockSurface {
      id: lockSurface
      color: Commons.Color.background

      UnlockLayer {
        anchors.fill: parent
        animation: root.unlockAnimation
        duration: root.unlockDuration
        active: root.unlocking
        backgroundUrl: root.locked && !root.sessionLockXray ? root.backgroundUrl : ""

        LockHost {
          id: lockView
          anchors.fill: parent
          fadeIn: true
          designId: root.showsInput(lockSurface.screen) ? root.designId : "companion"
          revision: root.designsRevision
          userDesigns: root.userDesigns
          backgroundPath: root.backgroundPath
          backgroundVersion: root.backgroundVersion
          avatarPath: root.avatarPath
          avatarVersion: root.avatarVersion
          fingerprintConfigured: root.fingerprintConfigured
          keyboardLayout: root.keyboardLayout
          keyboardLayoutCount: root.keyboardLayoutCount
          batteryLow: root.batteryLow
          batteryPercent: root.batteryPercent
          ownerMessage: root.ownerMessage
          onLayoutSwitchRequested: root.switchKeyboardLayout()
          capsLock: root.capsLock
          onCapsProbeRequested: root.probeCapsLock()
          powerActions: root.powerActions
          mediaControls: root.mediaControls && root.showsInput(lockSurface.screen)
          onPowerActionRequested: function(action) { root.runPowerAction(action) }
          fido2Configured: root.fido2Configured
          fido2Active: root.fido2Active
          fido2Authenticating: root.fido2Authenticating
          fido2NeedsPin: root.fido2NeedsPin
          fido2Status: root.fido2Status
          fingerprintStatus: root.fingerprintStatus
          fingerprintStatusIsError: root.fingerprintStatusIsError
          authenticatingPassword: root.authenticatingPassword
          failureMessage: root.failureMessage
          failedAttempts: root.failedAttempts
          inputEnabled: root.lockRequested
          inputBlocked: root.inputBlocked
          loadBackground: root.locked
          passwordText: root.enteredPassword
          videoPath: root.videoPath
          videoPlaying: root.locked && !root.screenBlanked
          screenAwake: !root.screenBlanked
          unlockPlayback: root.unlockPlayback && root.showsInput(lockSurface.screen)
          clipSpeed: root.clipSpeed
          twelveHour: root.twelveHour
          wallpaperBlur: root.wallpaperBlurValue
          wallpaperDim: root.wallpaperDimShift
          uiScale: root.uiScale
          holdStill: root.motionReduced
          strings: lockStrings
          fullName: root.accountName
          showLayoutBadge: root.showLayoutBadge
          showCapsBadge: root.showCapsBadge
          allowPasswordToggle: root.allowPasswordToggle
          showAuthIcons: root.showAuthIcons
          // Only ends a clip unlock that authentication started.
          onUnlockFinished: if (root.clipUnlocking) root.releaseLock()
          onPasswordTextEdited: function(password) { root.enteredPassword = password }
          onSubmitPassword: function(password) { root.submitPassword(password) }
          onClearFailureRequested: root.failureMessage = ""
          onWakeRequested: root.runWake()
          onFido2Requested: root.requestFido2()
          onPasswordRequested: root.setAuthMode("password")
          onSubmitFido2Pin: function(pin) { root.submitFido2Pin(pin) }
        }
      }
    }
  }

  PanelWindow {
    id: previewWindow
    visible: root.previewVisible
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "kaizian-lockscreen-preview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    UnlockLayer {
      anchors.fill: parent
      animation: root.unlockAnimation
      duration: root.unlockDuration
      active: root.previewUnlocking

      LockHost {
        anchors.fill: parent
        designId: root.previewDesignId.length > 0 ? root.previewDesignId : root.designId
        revision: root.designsRevision
        userDesigns: root.userDesigns
        backgroundPath: root.backgroundPath
        backgroundVersion: root.backgroundVersion
        avatarPath: root.avatarPath
        avatarVersion: root.avatarVersion
        fingerprintConfigured: root.fingerprintConfigured
        authenticatingPassword: false
        failureMessage: root.previewFailure
        failedAttempts: root.previewFailure.length > 0 ? 1 : 0
        inputEnabled: root.previewVisible && !root.previewUnlocking
        loadBackground: root.previewVisible
        passwordText: root.previewTyped
        videoPath: root.videoPath
        videoPlaying: root.previewVisible
        fido2Configured: root.fido2Configured
        unlockPlayback: root.previewClipPlaying
        clipSpeed: root.clipSpeed
        twelveHour: root.twelveHour
        wallpaperBlur: root.wallpaperBlurValue
        wallpaperDim: root.wallpaperDimShift
        uiScale: root.uiScale
        holdStill: root.motionReduced
        strings: lockStrings
        fullName: root.accountName
        showLayoutBadge: root.showLayoutBadge
        showCapsBadge: root.showCapsBadge
        allowPasswordToggle: root.allowPasswordToggle
        showAuthIcons: root.showAuthIcons
        batteryLow: root.batteryLow
        batteryPercent: root.batteryPercent
        ownerMessage: root.ownerMessage
        // Hold the clip's last frame in the preview instead of snapping back
        // to the start; Esc (hidePreview) resets it.
        onUnlockFinished: {}
        onPasswordTextEdited: function(password) { root.previewTyped = password }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: { root.previewVisible = false; root.previewDesignId = "" }
    }
  }

  // The unlock clip window (see StingWindow.qml). It is the only part of the
  // service that touches QtMultimedia, so it loads through this Loader:
  // without qml6-module-qtmultimedia the load fails, the video features switch off and
  // the rest of the service — the lock screen and the `lock` IPC target —
  // carries on. Importing QtMultimedia at the top of this file instead would
  // take the whole service down with a bare "Target not found".
  readonly property bool multimediaAvailable: stingLoader.status === Loader.Ready

  Loader {
    id: stingLoader
    source: Qt.resolvedUrl("StingWindow.qml")
    onLoaded: item.lock = root
    onStatusChanged: {
      if (status === Loader.Error) {
        console.warn("lockscreen: qml6-module-qtmultimedia is not installed; video designs and unlock clips are disabled."
          + " Install it with `kaizian-pkg-add qml6-module-qtmultimedia`, then run `kaizian restart shell`.")
      }
    }
  }

  PamContext {
    id: passwordPam
    config: "kaizian-lock-password"
    user: root.userName

    onResponseRequiredChanged: root.respondToPasswordPrompt()
    onPamMessage: root.respondToPasswordPrompt()

    onCompleted: function(result) {
      root.authenticatingPassword = false
      root.pendingPassword = ""

      if (!root.lockRequested) return
      if (result === PamResult.Success) root.finishUnlock()
      else root.handlePasswordFailure()
    }

    onError: function(error) {
      root.handlePasswordFailure()
    }
  }

  PamContext {
    id: fingerprintPam
    config: "kaizian-lock-fingerprint"
    user: root.userName

    onPamMessage: root.handleFingerprintMessage()

    onCompleted: function(result) {
      root.handleFingerprintFinished(result)
    }

    // completed(PamResult.Error) follows every error and counts the miss.
    onError: function(error) {
      root.fingerprintAuthenticating = false
    }
  }

  PamContext {
    id: fido2Pam
    config: "kaizian-lock-fido2"
    user: root.userName

    onResponseRequiredChanged: root.handleFido2Message()
    onPamMessage: root.handleFido2Message()

    onCompleted: function(result) {
      root.handleFido2Finished(result)
    }

    onError: function(error) {
      root.handleFido2Finished(PamResult.Error)
    }
  }

  Timer {
    id: unlockTimer
    interval: Math.max(1, root.unlockDuration + 80)
    repeat: false
    onTriggered: root.releaseLock()
  }

  // However long the clip claims to be, the screen comes back.
  Timer {
    id: clipFailsafe
    interval: 15000
    repeat: false
    onTriggered: root.releaseLock()
  }

  Timer {
    id: fingerprintRetryTimer
    interval: 250
    repeat: false
    onTriggered: root.startFingerprint()
  }

  Timer {
    id: fingerprintErrorHold
    interval: 2500
    onTriggered: {
      if (root.fingerprintPendingStatus.length > 0) {
        root.fingerprintStatus = root.fingerprintPendingStatus
        root.fingerprintStatusIsError = false
        root.fingerprintPendingStatus = ""
      } else if (root.fingerprintStatusIsError) {
        root.fingerprintStatus = ""
        root.fingerprintStatusIsError = false
      }
    }
  }

  // A round that ends the instant it starts would otherwise spin.
  Timer {
    id: fido2RetryTimer
    interval: 500
    repeat: false
    onTriggered: root.refreshFido2Status()
  }

  // See handleFido2Finished: the probe for a failed round without a PIN.
  Timer {
    id: fido2FailureSettle
    interval: 400
    repeat: false
    onTriggered: root.refreshFido2Status()
  }

  // A key plugged in or pulled out while locked has to be noticed, and polling
  // for it would mean spawning a probe every couple of seconds for as long as
  // the screen is locked. This sleeps on the udev netlink socket instead and
  // wakes only when a hidraw device comes or goes. It runs for the whole lock,
  // a round in flight included: watching only while no key was attached left
  // a key pulled mid-round or during sleep cached as present. The probe it
  // asks for never interrupts a running round or half-typed input; see
  // startFido2 and fido2CheckProc. With wakeOnKeyInsert on, an add while the
  // screen is dark goes through keyInsertSettle instead, which wakes the
  // display only when the probe finds the key.
  Process {
    id: fido2HotplugWatch
    running: root.lockRequested && root.fido2Configured
      && (!root.fido2Exhausted || root.wakeOnKeyInsert)
    command: Bounded.run(["udevadm", "monitor", "--udev", "--subsystem-match=hidraw"], { deadline: 0, line: 4096 })
    stdout: SplitParser {
      // "UDEV  [123.4] add  /devices/.../hidraw/hidraw0 (hidraw)"
      onRead: function(line) {
        var text = String(line)
        var added = text.indexOf(" add ") >= 0
        if (!added && text.indexOf(" remove ") < 0) return
        if (added && root.wakeOnKeyInsert && root.screenBlanked) keyInsertSettle.restart()
        else fido2HotplugSettle.restart()
      }
    }
  }

  // udev announces the device before its permissions are in place, so give the
  // node a moment before asking whether libfido2 can open it. Also collapses
  // the burst of events one plug produces into a single probe.
  Timer {
    id: fido2HotplugSettle
    interval: 400
    repeat: false
    onTriggered: root.refreshFido2Status()
  }

  // Lock-on-removal, while unlocked. Wake-on-insert rides on
  // fido2HotplugWatch, which already runs for the whole lock, so the two never
  // run side by side. Any hidraw device comes and goes here -- a mouse
  // receiver, a game pad -- so a removal is only acted on once the probe says
  // the key itself is gone.
  property bool keyEventProbe: false
  property bool keyInsertProbe: false
  Process {
    id: keyEventWatch
    running: root.fido2Configured && root.lockOnKeyRemoval && !root.lockRequested
    command: Bounded.run(["udevadm", "monitor", "--udev", "--subsystem-match=hidraw"], { deadline: 0, line: 4096 })
    // Lock-on-removal compares against the last answer, so that answer has
    // to be current from the moment the watch starts -- after an unlock the
    // key may have come or gone while the lock was up.
    onRunningChanged: if (running && !root.lockRequested) root.refreshFido2Status()
    stdout: SplitParser {
      onRead: function(line) {
        var text = String(line)
        var added = text.indexOf(" add ") >= 0
        var removed = text.indexOf(" remove ") >= 0
        // Unlocked, both directions keep the presence current: a key plugged
        // in after a password unlock has to be known before it can be missed.
        if ((added || removed) && !root.lockRequested) keyEventSettle.restart()
      }
    }
  }

  // Same settle as fido2HotplugSettle: collapses the burst of events one plug
  // produces, and gives the node time to get its permissions.
  Timer {
    id: keyEventSettle
    interval: 400
    repeat: false
    onTriggered: {
      root.keyEventProbe = true
      root.refreshFido2Status()
    }
  }

  // Any HID device can be what went in, so the probe decides: the display
  // wakes only when the key is there (see fido2CheckProc), and the same
  // answer starts the round.
  Timer {
    id: keyInsertSettle
    interval: 400
    repeat: false
    onTriggered: {
      if (!root.lockRequested || !root.screenBlanked) return
      root.keyInsertProbe = true
      root.refreshFido2Status()
    }
  }

  Process {
    id: userDesignsProc
    // Files built on ClipDesign are tagged (with their clip file when it is
    // named inline) so they keep their animation flag and their video across
    // rescans.
    command: Bounded.run(["bash", root.libDir + "/scan-user-designs.sh", root.userDesignsDir], { deadline: 30, cap: 1048576 })
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").split("\n").filter(function(l) { return l.trim().length > 0 })
        var list = lines.map(function(l) {
          var parts = l.split("\t")
          var d = Designs.fromUserFile(parts[0].trim())
          if (parts.length > 1 && parts[1].trim() === "clip") { d.anim = true; d.clip = true }
          // Made in the designer: E opens it there instead of in the code editor.
          if (parts.length > 1 && parts[1].trim() === "designer") {
            d.designer = true
            d.description = "Made in the designer"
          }
          if (parts.length > 2 && parts[2].trim().length > 0) d.clipFile = parts[2].trim()
          return d
        })
        if (JSON.stringify(list) !== JSON.stringify(root.userDesigns)) {
          root.userDesigns = list
          root.designsRevision += 1
        }
      }
    }
  }

  Process {
    id: readlinkProc
    command: Bounded.run(["readlink", "-f", root.currentBackgroundLink], { deadline: 10, cap: 65536 })
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var next = String(text || "").trim()
        if (next !== root.backgroundPath) {
          root.backgroundPath = next
          root.backgroundVersion += 1
        }
      }
    }
  }

  // The background is a symlink retarget with no file content to watch, so
  // poll it the way the stock background plugin does. Keeps backgroundPath
  // live for the boot-screen background resync.
  Timer {
    interval: 5000
    running: true
    repeat: true
    onTriggered: root.refreshBackground()
  }

  // A theme switch changes the colors at once and points the link at the new
  // theme's wallpaper with them: look straight away, and once more in case the
  // link moved just after, instead of showing the old wallpaper under the new
  // colors until the next poll -- or missing a theme picked within it.
  readonly property color themeColorProbe: Commons.Color.background
  onThemeColorProbeChanged: themeBackgroundTimer.restart()
  Timer {
    id: themeBackgroundTimer
    interval: 150
    onTriggered: { root.refreshBackground(); themeBackgroundLateTimer.restart() }
  }
  Timer {
    id: themeBackgroundLateTimer
    interval: 900
    onTriggered: root.refreshBackground()
  }

  // The active layout of the keyboard being typed on. `layout` is the list
  // from the config ("us,dk") and `active_layout_index` picks from it, which
  // gives a short code without a table to look it up in.
  Process {
    id: keyboardLayoutProc
    command: Bounded.run(["hyprctl", "-j", "devices"], { deadline: 10, cap: 1048576 })
    stdout: StdioCollector { id: keyboardLayoutStdout; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) { root.keyboardLayout = ""; return }
      var listed = []
      try {
        listed = JSON.parse(String(keyboardLayoutStdout.text || "{}")).keyboards || []
      } catch (e) {
        root.keyboardLayout = ""
        return
      }
      var kb = null
      for (var i = 0; i < listed.length; i++) {
        if (!listed[i] || !listed[i].active_keymap) continue
        if (listed[i].main === true) { kb = listed[i]; break }
        if (!kb) kb = listed[i]
      }
      if (!kb) { root.keyboardLayout = ""; return }
      var codes = String(kb.layout === undefined ? "" : kb.layout).split(",")
      var at = Number(kb.active_layout_index || 0)
      var code = codes.length > at ? codes[at] : codes[0]
      // Hyprland reports the configured layout verbatim, and a custom XKB
      // layout is a free-form name. The badge bounds what it draws; this
      // bounds what is kept.
      root.keyboardLayout = String(code || "").trim().toUpperCase().substring(0, 24)
      root.keyboardLayoutCount = codes.filter(function(c) { return String(c).trim().length > 0 }).length
      root.keyboardDevice = String(kb.name || "")
      // Older Hyprland does not report it; then it stays off rather than lying.
      root.capsLock = kb.capsLock === true
    }
  }

  // Hyprland announces a layout switch on its event socket, so the code stays
  // right when the layout is toggled with the screen already locked.
  Socket {
    id: hyprEvents
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/hypr/"
      + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "") + "/.socket2.sock"
    connected: root.locked && (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "").length > 0
    parser: SplitParser {
      onRead: function(line) {
        if (String(line).indexOf("activelayout") === 0) root.refreshKeyboardLayout()
      }
    }
  }

  Process {
    id: fingerprintCheckProc
    command: Bounded.run(["bash", "-c", "if [[ -f /etc/pam.d/kaizian-lock-fingerprint ]] && command -v fprintd-list >/dev/null 2>&1 && fprintd-list \"$USER\" 2>/dev/null | grep -qi finger; then echo yes; else echo no; fi"], { deadline: 20, cap: 65536 })
    stdout: StdioCollector { id: fingerprintCheckStdout; waitForEnd: true }
    onExited: {
      root.fingerprintConfigured = String(fingerprintCheckStdout.text || "").trim() === "yes"
      if (root.lockRequested && root.fingerprintConfigured) root.startFingerprint()
      else if (!root.fingerprintConfigured && fingerprintPam.active) fingerprintPam.abort()
    }
  }

  Process {
    id: fido2CheckProc
    command: Bounded.run([root.checkFido2AuthPath], { deadline: 20, cap: 65536 })
    stdout: StdioCollector { id: fido2CheckStdout; waitForEnd: true }
    onExited: {
      // A request that arrived while this probe ran may be about a change
      // this probe started too early to see -- a key pulled after it had
      // already listed the devices. Its answer is not acted on; the next one is.
      if (root.fido2ProbeQueued && root.fido2ProbeReruns < root.fido2ProbeRerunLimit) {
        root.fido2ProbeQueued = false
        root.fido2ProbeReruns += 1
        Qt.callLater(function() { fido2CheckProc.running = true })
        return
      }
      root.fido2ProbeQueued = false
      root.fido2ProbeReruns = 0

      var answer = String(fido2CheckStdout.text || "").trim().split(/\s+/)
      var wasPresent = root.fido2TokenPresent
      root.fido2Installed = answer[0] === "yes"
      root.fido2TokenPresent = answer[1] === "present"
      var keyEvent = root.keyEventProbe
      var keyInsert = root.keyInsertProbe
      root.keyEventProbe = false
      root.keyInsertProbe = false

      // Not configured any more wins over a pending failure: the round is
      // moot, and the lock goes back to the password rather than waiting on
      // a key it will not use.
      if (!root.fido2Configured) {
        root.fido2FailurePending = false
        if (root.fido2Active) root.setAuthMode("password")
        return
      }

      // Only a probe a hidraw event asked for can lock: a settings refresh
      // that happens to find no key is not somebody walking away with it.
      if (keyEvent && !root.lockRequested && root.lockOnKeyRemoval
          && wasPresent && !root.fido2TokenPresent) {
        if (root.passwordPamConfigured && !root.lockRequested) {
          root.logEvent("lock-on-key-removal")
          root.beginLock()
        }
        return
      }

      // The device that went in while the screen was dark was the key: it was
      // not there before and is now. With the key left in, a mouse or headset
      // reconnecting would otherwise light the lock for nobody. The watcher
      // sees removals while dark too, so a key that left is known as gone.
      // runWake clears screenBlanked, so the round below can start.
      if (keyInsert && root.lockRequested && root.screenBlanked
          && !wasPresent && root.fido2TokenPresent) {
        root.logEvent("wake-on-key-insert")
        root.runWake()
      }

      if (root.fido2FailurePending) {
        // A probe that finished inside the failure's settle window (one the
        // hotplug watcher asked for, say) may predate the node going away.
        // The one fido2FailureSettle sends decides.
        if (fido2FailureSettle.running) return
        root.fido2FailureChecked()
        return
      }

      if (!root.lockRequested) return
      // A key plugged back in is offered again, even after the user went to
      // the password, but only to an empty field: typed input, a check in
      // flight and a key at its PIN limit are left alone.
      if (!wasPresent && root.fido2TokenPresent && !root.fido2Active && !root.fido2Exhausted
          && !root.authenticatingPassword && root.enteredPassword.length === 0) {
        root.fido2TouchMisses = 0
        root.setAuthMode("fido2")
      }
      if (!root.fido2Active) root.settleAuthMode()
      if (root.fido2Active) root.startFido2()
    }
  }

  Process {
    id: sessionLockXrayProc
    command: Bounded.run(["hyprctl", "getoption", "misc:session_lock_xray", "-j"], { deadline: 10, cap: 65536 })
    stdout: StdioCollector {
      id: sessionLockXrayOut
      waitForEnd: true
      onStreamFinished: {
        try {
          root.sessionLockXray = JSON.parse(String(sessionLockXrayOut.text || "{}")).bool === true
        } catch (e) {
          root.sessionLockXray = false
        }
      }
    }
  }

  Process {
    id: strandedLockCheckProc
    // 0 locked and nobody holds it, 1 not locked, 2 no answer yet,
    // 3 locked and another copy of this service still holds it.
    command: Bounded.run(["bash", "-c",
      "kaizian-hyprland-session-locked || exit $?; " +
      "[[ -s $1 ]] || exit 0; " +
      "[[ $(head -n1 -- \"$1\") == \"$2\" ]] && exit 0; " +
      "age=$(( $(date +%s) - $(stat -c %Y -- \"$1\") )); " +
      "(( age <= 2 )) && exit 3; exit 0",
      "bash", root.lockClaimPath, root.instanceToken], { deadline: 10 })
    onExited: function(exitCode) {
      // No output to read the lock off yet.
      if (exitCode === 2) return

      if (exitCode === 3) {
        if (root.lastEvent !== "lock-held-elsewhere: waiting") root.logEvent("lock-held-elsewhere: waiting")
        strandedDeferTimer.restart()
        return
      }

      root.strandedLockResolved = true

      // A lock taken while this was in flight is this shell's own.
      root.strandedLock = exitCode === 0 && !root.locked && !root.lockRequested
      root.recoverStrandedLock()
    }
  }

  Process {
    id: wakeProcess
    command: Bounded.run(["bash", "-c", "rm -f \"$1/display-off\"; kaizian-system-wake", "bash", root.blankMarkerDir], { deadline: 30 })
    onExited: {
      var grace = root.resumeWake ? 0 : root.wakeInputGrace
      root.resumeWake = false
      if (!root.inputBlocked || root.screenBlanked) return
      inputUnblockTimer.interval = grace
      inputUnblockTimer.restart()
    }
  }

  // Suspend stops the monotonic clock the timers run on but not the wall
  // clock, so the first tick after a resume finds the wall clock far ahead.
  // A clock step looks the same, and at worst lights the lock.
  Timer {
    id: resumeWatch
    interval: 1000
    repeat: true
    running: root.lockRequested
    property double lastTick: 0
    onRunningChanged: lastTick = running ? Date.now() : 0
    onTriggered: {
      var now = Date.now()
      if (lastTick > 0 && now - lastTick > interval + 3000) root.wakeFromResume()
      lastTick = now
    }
  }

  Timer {
    id: inputUnblockTimer
    repeat: false
    onTriggered: if (!root.screenBlanked) root.inputBlocked = false
  }

  Process {
    id: blankProcess
    // The marker goes down before the display does: the shell can be gone
    // within two seconds of the output dropping.
    command: Bounded.run(["bash", "-c", root.displayBlankingSuppressed
      ? "kaizian-brightness-keyboard off"
      : "mkdir -p \"$1\" && : > \"$1/display-off\"; kaizian-brightness-keyboard off; kaizian-brightness-display off",
      "bash", root.blankMarkerDir], { deadline: 30 })
    onExited: {
      if (!root.wakeAfterBlank) return
      root.wakeAfterBlank = false
      if (!wakeProcess.running) wakeProcess.running = true
    }
  }

  // Runs once at startup. A display-off marker still there means the last
  // shell never reached a wake; it is kept as blank-crashed so every later
  // relaunch in this login sees it too (the runtime dir goes with the login).
  Process {
    id: blankCrashCheckProc
    command: Bounded.run(["bash", "-c",
      "[[ -e $1/display-off ]] && mv -f \"$1/display-off\" \"$1/blank-crashed\"; [[ -e $1/blank-crashed ]]",
      "bash", root.blankMarkerDir], { deadline: 10 })
    onExited: function(exitCode) {
      if (exitCode !== 0) return
      root.blankCrashed = true
      root.logEvent("blank-crashed: keeping displays on for this login")
    }
  }

  Timer {
    id: idleBlankTimer
    interval: root.blankDelay
    repeat: false
    property double armedAt: 0
    onTriggered: {
      // A countdown frozen by suspend fires right after resume, which would
      // blank the freshly woken unlock screen under the user. Wall-clock time
      // exposes the gap: take a fresh run-up instead of blanking.
      if (Date.now() - armedAt > interval + 2000) {
        root.armBlankTimer()
        return
      }
      // Only a password check in flight should hold the display up. The
      // fingerprint PAM stays armed for the whole lock, so gating on
      // `authenticating` here would keep the panel lit until unlock.
      if (root.lockRequested && !root.authenticatingPassword) root.runBlank()
    }
  }

  Timer {
    id: sessionLockStabilizeTimer
    interval: 500
    repeat: false
    onTriggered: root.requestSessionLock()
  }

  Timer {
    id: pendingSessionLockTimer
    interval: 100
    repeat: true
    onTriggered: root.requestSessionLock()
  }

  Timer {
    id: strandedLockRetryTimer
    interval: 500
    repeat: true
    // Covers the compositor settling; screens coming back re-arm it.
    readonly property int budget: 20
    property int remaining: 20
    running: !root.strandedLockResolved && remaining > 0

    function rearm() {
      if (!root.strandedLockResolved) remaining = budget
    }

    onTriggered: {
      remaining -= 1
      root.checkStrandedLock()
    }
  }

  Connections {
    target: Quickshell
    function onScreensChanged() {
      root.requestSessionLock()

      // A monitor still coming up has no workspace, so cannot answer yet.
      strandedLockRetryTimer.rearm()
      root.checkStrandedLock()
    }
  }

  onAuthenticatingPasswordChanged: {
    if (!lockRequested) return
    if (authenticatingPassword) idleBlankTimer.stop()
    else armBlankTimer()
  }

  FileView {
    path: "/etc/pam.d/kaizian-lock-password"
    watchChanges: true
    printErrors: false
    onLoaded: root.passwordPamConfigured = true
    onLoadFailed: root.passwordPamConfigured = false
    onFileChanged: reload()
  }

  // No lock before PAM is known good. An answer from before then may be stale --
  // the failsafe can be cleared from a TTY -- so re-ask rather than act on it.
  onPasswordPamConfiguredChanged: {
    if (!passwordPamConfigured) return

    strandedLock = false
    strandedLockResolved = false
    strandedLockRetryTimer.rearm()
    checkStrandedLock()
  }

  // ------------------------------------------------- explorer facade
  // What the explorer, editor and designer get to see of this service: the
  // shell keeps authentication services private and hands the plugin's own
  // overlay this instead (overlayApi). It has no QObject parent and no
  // reference back to this object, so nothing here leads to the PAM contexts
  // or the typed password. The Lockscreen Settings application gets a mirror
  // of it (ExplorerLink.qml); tests/explorer-protocol.test.mjs keeps the two
  // in step.
  property var explorerApi: null
  readonly property var overlayApi: explorerApi

  Component {
    id: explorerApiComponent
    QtObject {
      readonly property string designId: root.designId
      readonly property string safePathsLib: root.safePathsLib
      readonly property int designsRevision: root.designsRevision
      readonly property var userDesigns: root.userDesigns
      readonly property string backgroundPath: root.backgroundPath
      readonly property int backgroundVersion: root.backgroundVersion
      readonly property string avatarPath: root.avatarPath
      readonly property int avatarVersion: root.avatarVersion
      readonly property string avatarUrl: root.avatarUrl
      readonly property string videoPath: root.videoPath
      readonly property string stingPath: root.stingPath
      readonly property int stingVolume: root.stingVolume
      readonly property real clipSpeed: root.clipSpeed
      readonly property bool clipWallpaper: root.clipWallpaper
      readonly property bool twelveHour: root.twelveHour
      readonly property string inputMonitor: root.inputMonitor
      readonly property string unlockAnimation: root.unlockAnimation
      readonly property int unlockDuration: root.unlockDuration
      readonly property var unlockAnimations: root.unlockAnimations
      readonly property int defaultUnlockDuration: root.defaultUnlockDuration
      readonly property int blankDelay: root.blankDelay
      readonly property int defaultBlankDelay: root.defaultBlankDelay
      readonly property int wakeGrace: root.wakeInputGrace
      readonly property int defaultWakeGrace: root.defaultWakeGrace
      readonly property bool powerActions: root.powerActions
      readonly property bool mediaControls: root.mediaControls
      readonly property bool followTheme: root.followTheme
      readonly property var themeDesigns: root.themeDesigns
      readonly property string rotateDesigns: root.rotateDesigns
      readonly property string ownerMessage: root.ownerMessage
      readonly property int ownerMessageMaxLength: root.ownerMessageMaxLength
      readonly property bool awayReport: root.awayReport
      readonly property string openAs: root.openAs
      readonly property int explorerZoom: root.explorerZoom
      readonly property bool barIconShown: root.barIconShown
      readonly property bool tourSeen: root.tourSeen
      readonly property bool lockOnKeyRemoval: root.lockOnKeyRemoval
      readonly property bool wakeOnKeyInsert: root.wakeOnKeyInsert
      readonly property bool fingerprintInDark: root.fingerprintInDark
      readonly property var favorites: root.favorites
      readonly property bool showLayoutBadge: root.showLayoutBadge
      readonly property string accountName: root.accountName
      readonly property bool showCapsBadge: root.showCapsBadge
      readonly property bool allowPasswordToggle: root.allowPasswordToggle
      readonly property bool showAuthIcons: root.showAuthIcons
      readonly property var shadowingDirs: root.shadowingDirs
      readonly property var rivalLockPlugins: root.rivalLockPlugins
      readonly property string doctorPath: root.doctorPath
      readonly property string wallpaperBlur: root.wallpaperBlur
      readonly property string wallpaperDim: root.wallpaperDim
      readonly property real wallpaperBlurValue: root.wallpaperBlurValue
      readonly property real wallpaperDimShift: root.wallpaperDimShift
      readonly property string reduceMotion: root.reduceMotion
      readonly property bool motionReduced: root.motionReduced
      readonly property real uiScale: root.uiScale
      readonly property string language: root.language
      readonly property bool keepDisplayOn: root.keepDisplayOn
      readonly property bool displayBlankingSuppressed: root.displayBlankingSuppressed
      readonly property bool fingerprintConfigured: root.fingerprintConfigured
      readonly property bool fido2Configured: root.fido2Configured
      readonly property bool fido2Installed: root.fido2Installed
      readonly property bool fido2Enabled: root.fido2Enabled
      readonly property bool multimediaAvailable: root.multimediaAvailable
      readonly property var components: root.components
      readonly property bool locked: root.locked
      readonly property bool previewVisible: root.previewVisible
      readonly property bool stingPlaying: root.stingPlaying
      readonly property string bootSetting: root.bootSetting
      readonly property bool bootApplying: root.bootApplying
      readonly property string bootApplied: root.bootApplied
      readonly property int bootAppliedVersion: root.bootAppliedVersion
      readonly property string bootAppliedTheme: root.bootAppliedTheme
      readonly property string bootCurrentTheme: root.bootCurrentTheme
      readonly property bool bootResync: root.bootResync
      readonly property int bootPreviewsVersion: root.bootPreviewsVersion
      readonly property bool bootPreviewsRunning: root.bootPreviewsRunning
      readonly property bool bootPreviewsPending: root.bootPreviewsPending
      readonly property var bootVideos: root.bootVideos
      readonly property var bootCustomDesigns: root.bootCustomDesigns
      readonly property int bootClipSeconds: root.bootClipSeconds
      readonly property string bootShutdown: root.bootShutdown
      readonly property string bootClock: root.bootClock
      readonly property var bootRotation: root.bootRotation
      // The full explorer is the Lockscreen Settings application when it is installed
      // (ExplorerLink.qml); the side panel stays the shell's.
      readonly property bool appAvailable: explorerLink.active

      signal designCustomized(string id, string path)
      signal designerDesignCreated(string id, string path)
      signal imagePicked(string path)
      signal clipDesignAdded(string id)
      signal bootResnapshotRequested(string designId, bool persist)
      signal exploreTabRequested(string tab)
      signal exploreViewRequested(string view)
      signal bootDesignLoaded(string name, string content)

      function setDesign(id, how) { return root.setDesign(id, how) }
      function customizeDesign(id, fresh) { return root.customizeDesign(id, fresh) }
      function createDesignerDesign(content) { return root.createDesignerDesign(content) }
      function deleteDesign(id) { return root.deleteDesign(id) }
      function rescanUserDesigns() { return root.rescanUserDesigns() }
      function reloadDesigns() { return root.reloadDesigns() }
      function rescanComponents() { return root.rescanComponents() }
      function saveComponent(slug, json) { return root.saveComponent(slug, json) }
      function deleteComponent(slug) { return root.deleteComponent(slug) }
      function pickAvatar(reopenExplorer) { return root.pickAvatar(reopenExplorer) }
      function setAvatar(path) { return root.setAvatar(path) }
      function clearAvatar() { return root.clearAvatar() }
      function resetAvatar() { return root.resetAvatar() }
      function pickImage(reopenExplorer) { return root.pickImage(reopenExplorer) }
      function pickVideo(reopenExplorer, target) { return root.pickVideo(reopenExplorer, target) }
      function setVideo(path) { return root.setVideo(path) }
      function clearVideo() { return root.clearVideo() }
      function setSting(path) { return root.setSting(path) }
      function clearSting() { return root.clearSting() }
      function setStingVolume(value) { return root.setStingVolume(value) }
      function playSting() { return root.playSting() }
      function endSting() { return root.endSting() }
      function createClipDesign(path) { return root.createClipDesign(path) }
      function setClipSpeed(v) { return root.setClipSpeed(v) }
      function setClipWallpaper(on) { return root.setClipWallpaper(on) }
      function setTwelveHour(v) { return root.setTwelveHour(v) }
      function setInputMonitor(name) { return root.setInputMonitor(name) }
      function setUnlockAnimation(name) { return root.setUnlockAnimation(name) }
      function setUnlockDuration(ms) { return root.setUnlockDuration(ms) }
      function setBlankDelay(ms) { return root.setBlankDelay(ms) }
      function setWakeGrace(ms) { return root.setWakeGrace(ms) }
      function setPowerActions(value) { return root.setPowerActions(value) }
      function setMediaControls(value) { return root.setMediaControls(value) }
      function setFollowTheme(value) { return root.setFollowTheme(value) }
      function setRotateDesigns(value) { return root.setRotateDesigns(value) }
      function setOwnerMessage(value) { return root.setOwnerMessage(value) }
      function setAwayReport(value) { return root.setAwayReport(value) }
      function setOpenAs(value) { return root.setOpenAs(value) }
      function setExplorerZoom(value) { return root.setExplorerZoom(value) }
      function setBarIcon(value) { return root.setBarIcon(value) }
      function setTourSeen(value) { return root.setTourSeen(value) }
      function setLockOnKeyRemoval(value) { return root.setLockOnKeyRemoval(value) }
      function setWakeOnKeyInsert(value) { return root.setWakeOnKeyInsert(value) }
      function setFingerprintInDark(value) { return root.setFingerprintInDark(value) }
      function toggleFavorite(id) { return root.toggleFavorite(id) }
      function setFieldItem(name, show) { return root.setFieldItem(name, show) }
      function installPackages(names) { return root.installPackages(names) }
      function runDoctor() { return root.runDoctor() }
      function moveCopies() { return root.moveCopies() }
      readonly property bool movingCopies: root.movingCopies
      function setWallpaperBlur(value) { return root.setWallpaperBlur(value) }
      function setWallpaperDim(value) { return root.setWallpaperDim(value) }
      function setReduceMotion(value) { return root.setReduceMotion(value) }
      function setUiScale(value) { return root.setUiScale(value) }
      function runPowerAction(action) { return root.runPowerAction(action) }
      function setKeepDisplayOn(on) { return root.setKeepDisplayOn(on) }
      function refreshBackground() { return root.refreshBackground() }
      function refreshFingerprintStatus() { return root.refreshFingerprintStatus() }
      function refreshFido2Status() { return root.refreshFido2Status() }
      function setFido2Enabled(v) { return root.setFido2Enabled(v) }
      function logEvent(event) { return root.logEvent(event) }
      function setBoot(value) { return root.setBoot(value) }
      function applyBoot(force, explicitTarget) { return root.applyBoot(force, explicitTarget) }
      function applyBootSnapshot(id, persist, entryRect, extraRects) { return root.applyBootSnapshot(id, persist, entryRect, extraRects) }
      function noteBootSnapshot(id) { return root.noteBootSnapshot(id) }
      function noteBootSnapshotFailed(reason) { return root.noteBootSnapshotFailed(reason) }
      function setBootResync(on) { return root.setBootResync(on) }
      function refreshBootPreviews() { return root.refreshBootPreviews() }
      function setBootClipSeconds(n) { return root.setBootClipSeconds(n) }
      function setBootShutdown(v) { return root.setBootShutdown(v) }
      function setBootClock(v) { return root.setBootClock(v) }
      function loadBootDesign(name) { return root.loadBootDesign(name) }
      function saveBootDesign(name, content) { return root.saveBootDesign(name, content) }
      function createBootDesign() { return root.createBootDesign() }
      function deleteBootItem(id) { return root.deleteBootItem(id) }
      function toggleBootRotation(id) { return root.toggleBootRotation(id) }
      function enableBootRotation() { return root.enableBootRotation() }
      function openFullExplorer(tab, select) { return root.openExplorerApp({ tab: String(tab || ""), select: String(select || "") }) }
      function showSidePanel(select) { return root.showSidePanel(select) }
    }
  }

  ExplorerLink {
    id: explorerLink
    api: root.explorerApi
    pluginDir: root.pluginDir
    onLogEvent: function(text) { root.logEvent(text) }
    onGaveUp: function(request) { root.openExplorerOverlay(request) }
  }

  // The full explorer: the Lockscreen Settings application's window (a new one, or
  // the one that is open, brought forward), on the tab, designer or design
  // `request` names; the overlay where the application is not installed.
  function openExplorerApp(request) {
    var r = request || {}
    root.watchLaunchOsd()
    if (explorerLink.openApp(r)) return "ok"
    return root.openExplorerOverlay(r)
  }

  function openExplorerOverlay(request) {
    var r = request || {}
    if (r.designer === true || r.tab === "designer") root.exploreTabRequested("designer")
    else if (r.tab) root.exploreTabRequested(String(r.tab))
    root.exploreViewRequested("full")
    if (root.shell && typeof root.shell.summon === "function")
      return root.shell.summon(root.pluginId, JSON.stringify(r.select ? { select: String(r.select) } : {})) ? "ok" : "failed"
    return "no-shell"
  }

  // The side panel, on `select` when it names a design.
  function showSidePanel(select) {
    root.exploreViewRequested("panel")
    var payload = String(select || "").length > 0 ? { select: String(select) } : {}
    if (root.shell && typeof root.shell.summon === "function")
      return root.shell.summon(root.pluginId, JSON.stringify(payload)) ? "ok" : "failed"
    return "no-shell"
  }

  function publishExplorerApi() {
    if (explorerApi) return
    var api = explorerApiComponent.createObject(null)
    if (!api) return
    root.designCustomized.connect(api.designCustomized)
    root.designerDesignCreated.connect(api.designerDesignCreated)
    root.imagePicked.connect(api.imagePicked)
    root.clipDesignAdded.connect(api.clipDesignAdded)
    root.bootResnapshotRequested.connect(api.bootResnapshotRequested)
    root.exploreTabRequested.connect(api.exploreTabRequested)
    root.exploreViewRequested.connect(api.exploreViewRequested)
    root.bootDesignLoaded.connect(api.bootDesignLoaded)
    explorerApi = api
  }

  function retireExplorerApi() {
    if (!explorerApi) return
    var api = explorerApi
    explorerApi = null
    api.destroy()
  }

  Component.onCompleted: {
    publishExplorerApi()
    refreshBackground()
    refreshFingerprintStatus()
    refreshFido2Status()
    refreshSessionLockXray()
    rescanUserDesigns()
    detectAvatar()
    blankCrashCheckProc.running = true
    duplicatePluginProc.running = true
    rivalLockCheckTimer.start()
    checkStrandedLock()
    settingsRestoreTimer.start()
  }

  Component.onDestruction: retireExplorerApi()

  // Opened from the app launcher, the shell's app library shows a
  // "Launching …" OSD 2s after the launch unless a new toplevel window appears
  // by then. The explorer is layer-shell, so none does, and the OSD would
  // otherwise stay up until the launcher's 15s timeout. The explorer's own
  // close on open runs before the OSD exists, so watch for it for a few
  // seconds after `explore` and close it 2s after it shows, long enough to
  // read.
  function watchLaunchOsd() {
    launchOsdWatch.ticks = 0
    launchOsdWatch.restart()
  }

  Timer {
    id: launchOsdWatch
    property int ticks: 0
    interval: 150
    repeat: true
    onTriggered: {
      // About 3.5s: the app library's 2s delay plus a slow summon.
      if (++ticks > 24) { stop(); return }
      if (!launchOsdStateProc.running) launchOsdStateProc.running = true
    }
  }

  Process {
    id: launchOsdStateProc
    command: Bounded.run(["kaizian-shell", "osd", "state"], { deadline: 10, cap: 65536 })
    stdout: StdioCollector { id: launchOsdStateOut; waitForEnd: true }
    onExited: function(code) {
      if (String(launchOsdStateOut.text || "").trim() !== "open") return
      launchOsdWatch.stop()
      launchOsdClose.restart()
    }
  }

  Timer {
    id: launchOsdClose
    interval: 2000
    onTriggered: Quickshell.execDetached(["kaizian-shell", "osd", "close"])
  }

  function summonExplorer(view) {
    root.rescanUserDesigns()
    if (view === "full") return root.openExplorerApp({})
    root.watchLaunchOsd()
    root.exploreViewRequested(view)
    if (root.shell && typeof root.shell.summon === "function")
      return root.shell.summon(root.pluginId, "{}") ? "ok" : "failed"
    return "no-shell"
  }

  LockIpc { service: root }
}
