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

// The lock screen's files of the user's: designs customized, made in the
// designer or from a video, and deleted; designer components; the avatar,
// the motion video and the unlock clip. Part of the lock screen service
// (Service.qml), which keeps the members its facade and IPC use under the
// same names.
Item {
  id: store
  required property var service

  // A stock design you have customized before opens that copy, the newest if
  // there are several; `fresh` makes a new copy anyway.
  function customizeDesign(id, fresh) {
    var d = String(id || "") === "new"
      ? { id: "new", file: "MyDesign.qml", name: "new", template: true }
      : Designs.byId(String(id || ""), service.userDesigns)
    if (!d) return false
    if (d.path) { service.designCustomized(d.id, decodeURIComponent(d.path.replace(/^file:\/\//, ""))); return true }
    var source = d.template ? service.pluginDir + "/extras/lock-designs/" + d.file : service.pluginDir + "/designs/" + d.file
    if (customizeProc.running) return false
    var importLine = 'import "../plugins/' + service.pluginId + '/designs"'
    customizeProc.command = Bounded.run(["bash", service.libDir + "/customize-design.sh", source, service.userDesignsDir, d.file.replace(/\.qml$/, ""), d.template ? "" : importLine, d.name, fresh || d.template ? "fresh" : ""], { deadline: 30, cap: 65536 })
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
        if (!Designs.byId(d.id, store.service.userDesigns)) {
          store.service.userDesigns = store.service.userDesigns.concat([d])
          store.service.designsRevision += 1
        }
        store.service.designCustomized(d.id, target)
        store.service.rescanUserDesigns()
      }
    }
  }

  // ---------------------------------------------------------------- designer
  //
  // The visual designer writes ordinary designs into the same folder; a
  // layout comment at the top is what tells it apart, and is what lets the
  // designer open one again. Explorer.qml owns the editing, the service owns
  // the files.


  // Makes the file and hands its path back, so the explorer can drop straight
  // into the designer on it.
  function createDesignerDesign(content) {
    if (designerCreateProc.running) return false
    designerCreateProc.command = Bounded.run(["bash", service.libDir + "/new-designer-design.sh", service.userDesignsDir, String(content)], { deadline: 30, cap: 65536 })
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
        store.service.userDesigns = store.service.userDesigns.concat([d])
        store.service.designsRevision += 1
        store.service.designerDesignCreated(d.id, target)
        store.service.rescanUserDesigns()
        store.service.logEvent("designer-design=" + d.id)
      }
    }
  }

  // -------------------------------------------------------------- components
  //
  // Pieces saved out of the designer, so they can be dropped into any design
  // later. One JSON file each in ~/.config/kaizian/lock-components, written
  // on a single line; the scan below reads them all in one go.

  readonly property string componentsDir: service.home + "/.config/kaizian/lock-components"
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
      'source "$4" && safe_dir "$1" && printf %s "$3" | put_file "$1" "$2.json"', "savecomponent", componentsDir, safe, String(json), service.safePathsLib], { deadline: 15 })
    componentSaveProc.running = true
    service.logEvent("component-saved=" + safe)
    return true
  }

  function deleteComponent(slug) {
    var safe = String(slug || "").toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+|-+$/g, "")
    if (safe.length === 0) return false
    if (componentDeleteProc.running) return false
    componentDeleteProc.command = Bounded.run(["bash", "-c",
      'rm -f -- "$1/$2.json"', "delcomponent", componentsDir, safe], { deadline: 15 })
    componentDeleteProc.running = true
    service.logEvent("component-deleted=" + safe)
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
      "components", store.componentsDir], { deadline: 15, cap: 1048576 })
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
        if (JSON.stringify(list) === JSON.stringify(store.components)) return
        store.components = list
      }
    }
  }

  Process {
    id: componentSaveProc
    onExited: store.rescanComponents()
  }

  Process {
    id: componentDeleteProc
    onExited: store.rescanComponents()
  }

  // The file dialog again, for the designer's Image piece. Same dance as the
  // avatar: the explorer steps aside while it is up.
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
        if (picked.length > 0) store.service.imagePicked(picked)
        if (store.imagePickReopens && store.service.shell && typeof store.service.shell.summon === "function")
          store.service.shell.summon(store.service.pluginId, "{}")
        store.imagePickReopens = false
      }
    }
  }

  // ------------------------------------------------------------------ avatar

  function setAvatar(path) {
    var value = String(path || "").trim()
    if (value.indexOf("file://") === 0) value = decodeURIComponent(value.replace(/^file:\/\//, ""))
    var setting = value.length > 0 ? value : "none"
    service.avatarOverride = setting
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      current.avatar = setting
      service.writeEntry(current)
    }
    service.avatarVersion += 1
    service.logEvent("avatar=" + setting)
    return true
  }

  function clearAvatar() {
    return setAvatar("")
  }

  // Back to the detected ~/.face and friends.
  function resetAvatar() {
    service.avatarOverride = ""
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      delete current.avatar
      service.writeEntry(current)
    }
    service.avatarVersion += 1
    detectAvatar()
    service.logEvent("avatar=auto")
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
    command: Bounded.run(["bash", store.service.libDir + "/detect-avatar.sh"], { deadline: 15, cap: 65536 })
    stdout: StdioCollector {
      id: detectAvatarOut
      waitForEnd: true
      onStreamFinished: {
        var found = String(detectAvatarOut.text || "").trim().split("\n")[0] || ""
        if (found !== store.service.detectedAvatar) {
          store.service.detectedAvatar = found
          store.service.avatarVersion += 1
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
        if (picked.length > 0) store.setAvatar(picked)
        if (store.avatarPickReopens && store.service.shell && typeof store.service.shell.summon === "function")
          store.service.shell.summon(store.service.pluginId, "{}")
        store.avatarPickReopens = false
      }
    }
  }

  // ------------------------------------------------------------------- video

  function setVideo(path) {
    var value = String(path || "").trim()
    if (value.indexOf("file://") === 0) value = decodeURIComponent(value.replace(/^file:\/\//, ""))
    var setting = value.length > 0 ? value : "none"
    service.videoOverride = setting
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (setting === "none") delete current.video
      else current.video = setting
      service.writeEntry(current)
    }
    service.logEvent("video=" + setting)
    return true
  }

  function clearVideo() { return setVideo("") }

  function setSting(path) {
    var value = String(path || "").trim()
    if (value.indexOf("file://") === 0) value = decodeURIComponent(value.replace(/^file:\/\//, ""))
    var setting = value.length > 0 ? value : "none"
    service.stingOverride = setting
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (setting === "none") delete current.sting
      else current.sting = setting
      service.writeEntry(current)
    }
    service.logEvent("sting=" + setting)
    return true
  }

  function clearSting() { return setSting("") }

  function setStingVolume(value) {
    var text = String(value === undefined ? "" : value).trim()
    var v = Math.round(Number(text))
    if (text.length === 0 || !isFinite(v) || v < 0 || v > 100) return false
    service.stingVolumeOverride = v
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (v === 0) delete current.stingVolume
      else current.stingVolume = v
      service.writeEntry(current)
    }
    service.logEvent("sting-volume=" + v)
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
          if (store.videoPickTarget === "sting") store.setSting(picked)
          else if (store.videoPickTarget === "clip") store.createClipDesign(picked)
          else store.setVideo(picked)
        }
        if (store.videoPickReopens && store.service.shell && typeof store.service.shell.summon === "function")
          store.service.shell.summon(store.service.pluginId, "{}")
        store.videoPickReopens = false
      }
    }
  }

  // A picked video becomes a one-line ClipDesign in ~/.config/kaizian/lock-designs,
  // with the file itself copied to ~/.config/kaizian/lock-videos where ClipDesign
  // resolves clips from. Same freeze-then-play-on-unlock behavior as Storm.

  function createClipDesign(path) {
    var src = String(path || "").trim()
    if (src.indexOf("file://") === 0) src = decodeURIComponent(src.replace(/^file:\/\//, ""))
    if (src.length === 0 || clipDesignProc.running) return false
    var importLine = 'import "../plugins/' + service.pluginId + '/designs"'
    clipDesignProc.command = Bounded.run(["bash", service.libDir + "/new-clip-design.sh",
      src, service.home + "/.config/kaizian/lock-videos", service.userDesignsDir, importLine], { deadline: 900, cap: 65536 })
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
        store.service.userDesigns = store.service.userDesigns.concat([d])
        store.service.designsRevision += 1
        store.service.rescanUserDesigns()
        store.service.clipDesignAdded(d.id)
        store.service.logEvent("clip-design=" + target)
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
    var d = Designs.byId(String(id || ""), service.userDesigns)
    if (!d || !d.path) return false
    var file = decodeURIComponent(String(d.path).replace(/^file:\/\//, ""))
    if (file.indexOf(service.userDesignsDir + "/") !== 0) return false
    // The clip name is whatever the design file says; only a plain file name
    // in lock-videos is ever deleted along with it.
    var clip = String(d.clipFile || "")
    if (!fileItemNameValid(clip)) clip = ""
    if (clip.length > 0) {
      var tail = "/" + clip
      var keep = service.bootSetting === "video:" + clip
        || (service.videoPath.length >= tail.length && service.videoPath.lastIndexOf(tail) === service.videoPath.length - tail.length)
        || (service.stingPath.length >= tail.length && service.stingPath.lastIndexOf(tail) === service.stingPath.length - tail.length)
      if (keep) clip = ""
    }
    if (service.designId === d.id) service.setDesign(Designs.DEFAULT_ID)
    deleteDesignProc.command = Bounded.run(["bash", service.libDir + "/delete-design.sh",
      file, service.home + "/.config/kaizian/lock-videos", clip, service.userDesignsDir], { deadline: 30 })
    deleteDesignProc.running = true
    service.logEvent("delete-design=" + d.id)
    return true
  }


  Process {
    id: deleteDesignProc
    onExited: function(exitCode) {
      store.service.rescanUserDesigns()
      store.service.refreshBootLists()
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
      if ((service.videoPath.length >= tail.length && service.videoPath.lastIndexOf(tail) === service.videoPath.length - tail.length)
        || (service.stingPath.length >= tail.length && service.stingPath.lastIndexOf(tail) === service.stingPath.length - tail.length)) return false
    }
    if (service.bootSetting === v) service.setBoot("stock")
    deleteBootItemProc.command = Bounded.run(["bash", service.libDir + "/delete-boot-item.sh",
      v, service.home + "/.config/kaizian/lock-videos", service.home + "/.config/kaizian/boot-designs",
      service.home + "/.config/kaizian/lock-designs",
      service.home + "/.local/state/kaizian/lockscreen-boot-previews"], { deadline: 30 })
    deleteBootItemProc.running = true
    service.logEvent("delete-boot=" + v)
    return true
  }


  Process {
    id: deleteBootItemProc
    onExited: function(exitCode) {
      store.service.refreshBootLists()
      store.service.rescanUserDesigns()
      store.service.refreshBootPreviews()
    }
  }

  // The clip that plays once the lock surface is gone. It runs over the live
  // desktop rather than holding the session lock, so nothing it does can leave
  // the screen stuck: any key, any click, the end of the clip or the failsafe
  // timer takes it away.
  property bool stingPlaying: false

  function playSting() {
    if (service.stingPath.length === 0 || stingPlaying) return false
    // No player without qml6-module-qtmultimedia; setting stingPlaying anyway would
    // stick, since only the window's timers ever call endSting().
    if (!service.multimediaAvailable) return false
    stingPlaying = true
    service.logEvent("sting-playing")
    return true
  }

  function endSting() {
    if (!stingPlaying) return
    stingPlaying = false
    service.logEvent("sting-done")
    commitClipWallpaper()
  }

  // "The last frame becomes your wallpaper": with clipWallpaper on, the frame
  // the unlock video ends on is extracted while the screen is still locked and
  // handed to kaizian-theme-bg-set the moment the clip gives the screen back,
  // so the desktop opens exactly where the video stopped. Saved on the plugin
  // entry as `clipWallpaper: true`, off by default.
  property int clipWallpaperOverride: -1
  readonly property bool configuredClipWallpaper: {
    var entry = service.settingsEntry
    if (entry.clipWallpaper === true) return true
    return false
  }
  readonly property bool clipWallpaper: clipWallpaperOverride === -1 ? configuredClipWallpaper : clipWallpaperOverride === 1

  function setClipWallpaper(on) {
    var enabled = on === true || on === "true" || on === "on"
    clipWallpaperOverride = enabled ? 1 : 0
    if (service.shell && typeof service.shell.updateEntryInline === "function") {
      var current = service.pluginEntry()
      if (enabled) current.clipWallpaper = true
      else delete current.clipWallpaper
      service.writeEntry(current)
    }
    service.logEvent("clip-wallpaper=" + enabled)
    return true
  }

  property string preparedClipWallpaper: ""

  function prepareClipWallpaper(path) {
    if (!clipWallpaper || !path || String(path).length === 0) return
    if (clipWallPrepProc.running) return
    preparedClipWallpaper = ""
    clipWallPrepProc.command = Bounded.run(["bash", service.libDir + "/clip-wallpaper.sh",
      String(path), service.home + "/.local/state/kaizian/lockscreen-clip-wallpapers"], { deadline: 300, cap: 65536 })
    clipWallPrepProc.running = true
  }

  function commitClipWallpaper() {
    if (!clipWallpaper || preparedClipWallpaper.length === 0) return
    Quickshell.execDetached(["kaizian-theme-bg-set", preparedClipWallpaper])
    service.logEvent("clip-wallpaper-set=" + preparedClipWallpaper)
  }


  Process {
    id: clipWallPrepProc
    stdout: StdioCollector {
      id: clipWallPrepOut
      waitForEnd: true
      onStreamFinished: {
        store.preparedClipWallpaper = String(clipWallPrepOut.text || "").trim().split("\n").pop() || ""
      }
    }
  }
}
