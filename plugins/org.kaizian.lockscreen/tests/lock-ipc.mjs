// Shared by surface.test.mjs and offscreen.test.mjs.
// Every public `kaizian-shell lock <fn>`. Removing one is an API change for
// the owner's review; adding one, a line here.
export const LOCK_IPC = `
  lock isLocked status preview hidePreview design designs setDesign setDesignForAll
  setKeepDisplayOn setBlankDelay powerActions setPowerActions mediaControls setMediaControls
  followTheme setFollowTheme rotateDesigns setRotateDesigns ownerMessage setOwnerMessage
  awayReport setAwayReport openAs setOpenAs tour barIcon setBarIcon lockOnKeyRemoval
  setLockOnKeyRemoval wakeOnKeyInsert setWakeOnKeyInsert fingerprintInDark setFingerprintInDark
  favorites toggleFavorite wallpaperBlur setWallpaperBlur reduceMotion setReduceMotion fieldItems
  setFieldItem language setLanguage size setSize wallpaperDim setWallpaperDim wakeGrace setWakeGrace
  boot setBoot useBoot setBootResync bootRotation toggleBootRotation
  enableBootRotation setBootClipSeconds bootShutdown setBootShutdown
  bootClock setBootClock previewDesign monitors inputMonitor setInputMonitor unlockAnimation
  setUnlockAnimation setUnlockDuration previewUnlock previewType previewFail customize editDesign
  reloadDesigns rescanDesigns rescanComponents components avatar setAvatar clearAvatar resetAvatar
  pickAvatar video setVideo clearVideo pickVideo sting setSting clearSting pickSting newClipDesign
  clipWallpaper setClipWallpaper clipSpeed setClipSpeed menuEntry setMenuEntry clockFormat
  setClockFormat createClipDesign deleteDesign deleteBootItem stingVolume setStingVolume
  previewSting explore explorePanel exploreFull editBootLayout openDesigner exploreTab
`.trim().split(/\s+/)
