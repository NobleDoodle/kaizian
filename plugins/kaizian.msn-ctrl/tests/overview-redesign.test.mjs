import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"

const qml = readFileSync(new URL("../Overview.qml", import.meta.url), "utf8")
const service = readFileSync(new URL("../Service.qml", import.meta.url), "utf8")
const overlay = readFileSync(new URL("../Overlay.qml", import.meta.url), "utf8")
const stage = qml.slice(qml.indexOf("id: windowGrid"))

test("the overview stays transparent until it can take the desktop's place", () => {
  // Drawn too faint to see (but above Qt's 0.001 cutoff) while it primes.
  assert.match(qml, /FocusScope \{\s*id: keyScope[\s\S]*?opacity: root\.stageReady \? 1 : root\.priming \? 0\.002 : 0/)
  assert.match(qml, /stageCanShow: root\.opened && !root\.closing && !root\.stageReady\s*&& root\.backgroundSettled && root\.stageCaptured && root\.stagePrimed/)
  assert.match(qml, /id: stageSettleTimer\s*interval: 24/)
  assert.match(qml, /id: stageGiveUpTimer\s*interval: 250/)
  assert.match(qml, /function revealStage\(\)[\s\S]*?root\.stageReady = true\s*root\.revealProgress = 1/)
  assert.match(qml, /function finishClose\(\)[\s\S]*?root\.stageReady = false/)
})

test("keyboard focus is held only while showing, and through the close of an activation", () => {
  assert.match(qml, /WlrLayershell\.keyboardFocus: root\.stageReady\s*&& \(!root\.closing \|\| root\.pendingFocus\.length > 0\)\s*\? WlrKeyboardFocus\.Exclusive : WlrKeyboardFocus\.None/)
})

test("the wallpaper is resolved and decoded before the first opening", () => {
  assert.match(qml, /id: backgroundPrewarmTimer[\s\S]*?running: true/)
  assert.match(qml, /function prewarmBackground\(\)[\s\S]*?root\.backgroundResolved/)
})

test("the backdrop is the wallpaper, solid where the windows live while cards hand over", () => {
  assert.doesNotMatch(qml, /color: root\.scrimColor\s*opacity: 0\.94/)
  assert.match(qml, /id: wallpaperSource[\s\S]*?visible: false[\s\S]*?sourceSize\.width: panel\.screen/)
  assert.match(qml, /id: workArea[\s\S]*?opacity: root\.handOver \? 1 : root\.shown/)
})

test("the space strip spans the screen over a cached blur of the wallpaper", () => {
  const rail = qml.slice(qml.indexOf("id: workspaceRail"), qml.indexOf("id: workspaceRow"))
  assert.match(rail, /width: parent\.width/)
  assert.match(rail, /y: -height \* \(1 - root\.revealProgress\)/)
  assert.match(rail, /MultiEffect \{[\s\S]*?source: wallpaperSource[\s\S]*?blurEnabled: true[\s\S]*?layer\.enabled: true/)
  assert.match(rail, /color: Util\.alpha\(Commons\.Color\.background, 0\.85\)/, "tinted with the theme's own background")
})

test("windows move from their real place to the tiled stage, bare and rounded", () => {
  assert.match(stage, /windowCell\.realRect\.x\s*\+ \(windowCell\.targetRect\.x \+ windowCell\.carryX - windowCell\.realRect\.x\)\s*\* root\.revealProgress/)
  assert.match(stage, /ClippingRectangle \{[\s\S]*?color: "transparent"/)
  assert.match(stage, /colors: windowCell\.focusedWindow \? root\.activeBorderColors : root\.inactiveBorderColors/)
  assert.doesNotMatch(stage, /id: previewFrame|chromeHeight|root\.cellWidth/)
})

test("a floating space fans its overlapping windows out, and cards glide to new places", () => {
  // Only on a space in Floating mode; laid out by the tested model.
  assert.match(qml, /readonly property var fanLayout: \{[\s\S]*?var floating = WindowModel\.isFloatingSpace\(toplevels\)[\s\S]*?WindowModel\.fanOutRects\(rects, \{[\s\S]*?enabled: floating/)
  // Keyed by address from the list the layout was made from: a card rebuilt
  // before the layout is redone never takes another window's place.
  assert.match(qml, /var key = String\(windows\[j\]\.address \|\| ""\)\s*if \(key && layout\.rects\[j\]\) byAddress\[key\] = layout\.rects\[j\]/)
  assert.match(qml, /function targetRectFor\(window\) \{[\s\S]*?root\.fanLayout\.byAddress\[key\][\s\S]*?root\.cardPlaces\[key\][\s\S]*?root\.stageRect\(root\.realRect\(window\.toplevel\)\)/)
  // Re-laid rows keep the order the cards stand in, once the overview is up.
  assert.match(qml, /standing\.push\(root\.stageReady && standingKey \? \(root\.cardPlaces\[standingKey\] \|\| null\) : null\)/)
  assert.match(qml, /orderRects: standing/)
  assert.match(stage, /readonly property var targetRect: windowCell\.realRect\s*\? root\.targetRectFor\(windowCell\.modelData\) : null/)
  assert.doesNotMatch(stage, /fanLayout\.rects\[index\]/)
  // The arrow keys move over the cards as they stand.
  assert.match(qml, /WindowModel\.spatialNeighborIndex\(\s*root\.targetRects\(\)/)
  // After the reveal, a new target is reached by a glide, not a jump; during it, never.
  assert.match(stage, /onTargetRectChanged: \{\s*if \(root\.stageReady && !root\.closing && windowCell\.shownTarget\) \{/)
  assert.match(stage, /var earlier = windowCell\.placeKey \? root\.cardPlaces\[windowCell\.placeKey\] : null\s*if \(earlier && root\.stageReady && !root\.closing\) windowCell\.glideFrom\(earlier\)/)
  assert.match(stage, /id: carryMotion[\s\S]*?property: "carryHeight"; to: 0/)
  assert.match(qml, /root\.windows = \[\]\s*root\.cardPlaces = \(\{\}\)/)
})

test("previews refresh off the 30 fps beat, live only at the hand-over ends", () => {
  assert.match(qml, /id: captureBeatTimer\s*interval: 33\s*repeat: true/)
  assert.match(stage, /live: root\.opened && \(!hasContent\s*\|\| \(root\.revealProgress > 0\.0005 && root\.revealProgress < 0\.15\)\)/)
  assert.match(stage, /function onCaptureBeatChanged\(\)[\s\S]*?preview\.captureFrame\(\)/)
})

test("titles appear on hover in the space cards' own bar, as plain text", () => {
  assert.match(stage, /showTitle: root\.stageInteractive && !windowCell\.beingDragged\s*&& \(windowCell\.hovered \|\| \(windowCell\.selected && root\.keyboardSelecting\)\)/)
  assert.match(stage, /id: titleBar[\s\S]*?height: Math\.min\(44, Math\.max\(34, parent\.height \* 0\.36\)\)\s*color: Util\.alpha\(root\.backgroundColor, 0\.94\)/)
  // Bound to the live toplevel title, so refreshes can keep the same cards.
  assert.match(stage, /text: WindowModel\.shortenedTitle\(String\(\s*\(windowCell\.modelData\.toplevel && windowCell\.modelData\.toplevel\.title\)\s*\|\| windowCell\.modelData\.title \|\| ""\), 120\)\s*textFormat: Text\.PlainText/)
})

test("keys move spatially, tab cycles, and activation animates back", () => {
  assert.match(qml, /function moveSelection\(horizontal, vertical\)[\s\S]*?WindowModel\.spatialNeighborIndex\(/)
  assert.match(qml, /root\.cycleSelection\(reverse \? -1 : 1\)/)
  // The focus is queued before close() starts, so holding keyboard focus through the close sees it.
  assert.match(qml, /function activateWindow\(index\)[\s\S]*?root\.focusAfterClose\([\s\S]*?hl\.dsp\.focus[\s\S]*?\n    root\.close\(\)/)
})

test("hyprland's layer fade is disabled for the overlay, once per Lua state", () => {
  assert.match(service, /if not _G\.kaizian_workspaces_layer_rule then/)
  assert.match(service, /hl\.layer_rule\(\{ match = \{ namespace = "\^kaizian-workspaces\$" \}, no_anim = true, animation = "none" \}\)/)
})

test("the selection ring is the active window's outline: colors, gradient angle, border_size", () => {
  assert.match(qml, /next\.activeGradient = WindowModel\.hyprBorderGradient\(value\)/)
  assert.match(qml, /next\.inactiveGradient = WindowModel\.hyprBorderGradient\(value\)/)
  assert.match(qml, /next\.power = Math\.max\(1, Math\.min\(10, Number\(value\)\)\)/)
  assert.match(qml, /j\/getoption decoration:rounding_power/)
  assert.match(qml, /readonly property real selectionBorder: Number\(root\.hyprDeco\.border\) > 0\s*\? Number\(root\.hyprDeco\.border\) : 2/)
  assert.match(stage, /HyprBorder \{\s*x: -root\.selectionBorder[\s\S]*?innerRadius: windowCell\.cornerRadius\s*thickness: root\.selectionBorder\s*roundingPower: root\.hyprDeco\.power\s*colors: root\.activeBorderColors\s*angle: root\.hyprDeco\.activeGradient\.angle\s*opacity: windowCell\.selected/)
  assert.doesNotMatch(qml, /border\.width: 3\s*border\.color: root\.hyprDeco\.active/, "no fixed 3 px single-color ring")
  assert.doesNotMatch(qml, /themeSelectionColor/)
})

test("adding a space is a bare plus at the far right of the strip", () => {
  const plus = qml.slice(qml.indexOf("id: addWorkspaceButton"), qml.indexOf("id: addWorkspaceMouse"))
  const row = qml.slice(qml.indexOf("id: workspaceRow"), qml.indexOf("id: addWorkspaceButton"))
  assert.match(plus, /anchors\.right: parent\.right/)
  assert.doesNotMatch(plus, /border\.|radius:|Rectangle \{/)
  assert.match(row, /Repeater \{[\s\S]*\n          \}\n\n          Item \{\n            $/, "the plus sits after the row, not in it")
})

test("the overview follows the desktop's workspace when a swipe switches it", () => {
  const follow = qml.match(/onShownWorkspaceIdChanged: \{[\s\S]*?\n  \}/)?.[0] || ""
  assert.match(follow, /root\.opened && !root\.closing && root\.shownWorkspaceId > 0/)
  assert.match(follow, /root\.selectWorkspace\(root\.shownWorkspaceId\)/)
})

test("swipe down goes to the shown space, and only while the overview is open", () => {
  const fn = overlay.match(/function activateDisplayed\(argument\)\s*\{[\s\S]*?\n  \}/)?.[0] || ""
  assert.match(fn, /if \(overviewSurface\.opened && !overviewSurface\.closing\)/)
  assert.match(fn, /overviewSurface\.activateWorkspace\(\)/)
  assert.match(fn, /\n    close\(\)\n/, "with no overview up it still dismisses the switcher")
})

test("the swipe-down gesture calls it, while Ctrl+Down still just closes", () => {
  assert.match(service, /direction = "down"[\s\S]*?shell call kaizian\.msn-ctrl activateDisplayed ignored/)
  assert.match(service, /CTRL \+ DOWN[\s\S]{0,160}?shell hide kaizian\.msn-ctrl/)
})

test("focus changes wait for the overlay to unmap, then dispatch in-process", () => {
  const activateWorkspace = qml.match(/function activateWorkspace\(\)\s*\{[\s\S]*?\n  \}\n\n  function activateWindow/)?.[0] || ""
  const activateWindow = qml.match(/function activateWindow\(index\)\s*\{[\s\S]*?\n  \}\n\n  function activateSelected/)?.[0] || ""
  for (const fn of [activateWorkspace, activateWindow]) {
    assert.match(fn, /root\.focusAfterClose\(/)
    assert.doesNotMatch(fn, /execDetached/, "a dispatch during the fade is undone when the overlay unmaps")
  }
  assert.match(activateWindow, /hl\.dsp\.focus\(\{ window = "address:[\s\S]*?hl\.dsp\.window\.alter_zorder\(/)
  assert.match(activateWorkspace, /hl\.dsp\.focus\(\{ workspace = /)
  assert.match(qml, /function finishClose\(\)[\s\S]*?if \(root\.pendingFocus\.length > 0\) pendingFocusTimer\.restart\(\)/)
  assert.match(qml, /id: pendingFocusTimer\s*interval: \d+/)
  assert.match(qml, /"closelayer"\s*&& String\(event\.data\) === "kaizian-workspaces"\)\s*root\.runPendingFocus\(\)/)
  assert.match(qml, /function runPendingFocus\(\)[\s\S]*?if \(root\.opened\) return[\s\S]*?Hyprland\.dispatch\(list\[i\]\)/)
  assert.match(qml, /function open\(payloadJson\)[\s\S]*?pendingFocusTimer\.stop\(\)\s*root\.pendingFocus = \[\]/)
})

test("the focused space is ringed like the focused window", () => {
  const chip = qml.slice(qml.indexOf("id: workspaceChip"), qml.indexOf("id: removeSpaceButton"))
  const ring = chip.match(/HyprBorder \{\s*x: -root\.selectionBorder[\s\S]*?\n                \}\n/)?.[0] || ""
  assert.match(ring, /innerRadius: workspaceChip\.radius\s*thickness: root\.selectionBorder[\s\S]*?colors: root\.activeBorderColors[\s\S]*?opacity: workspaceChip\.selected \? 1 : 0/)
  const windowRing = stage.match(/x: -root\.selectionBorder[\s\S]*?colors: root\.activeBorderColors/)?.[0] || ""
  assert.ok(windowRing, "the window ring is the model")
  assert.doesNotMatch(chip, /workspaceChip\.windowDropTarget \|\| workspaceChip\.selected\s*\? root\.selectedBorderColor : Util\.alpha/, "no faint inner ring for the selected space")
})

test("space card contents are clipped to the card's rounded outline", () => {
  const surface = qml.match(/ClippingRectangle \{\s*id: desktopSurface[\s\S]*?\n                  clip|ClippingRectangle \{\s*id: desktopSurface[\s\S]{0,200}/)?.[0] || ""
  assert.match(surface, /ClippingRectangle \{\s*id: desktopSurface\s*anchors\.fill: parent\s*radius: workspaceChip\.radius\s*color: "transparent"/)
  assert.doesNotMatch(qml, /Item \{\s*id: desktopSurface/, "a plain Item's clip is rectangular")
})

test("the open/close motion runs 20% faster than upstream's 240/160 ms", () => {
  assert.match(qml, /readonly property int openDuration: Style\.duration\(192\)/)
  assert.match(qml, /readonly property int closeDuration: Style\.duration\(128\)/)
  assert.match(qml, /duration: root\.closing \? root\.closeDuration : root\.openDuration/)
  assert.match(qml, /id: closeAnimationTimer\s*interval: root\.closeDuration \+ 24/)
})

test("the strip has no hairline along its bottom edge", () => {
  const rail = qml.slice(qml.indexOf("id: workspaceRail"), qml.indexOf("id: workspaceRow"))
  assert.doesNotMatch(rail, /anchors\.bottom: parent\.bottom\s*height: 1/)
  assert.doesNotMatch(rail, /border\.width: [1-9]/)
})

test("an inactive space card is outlined in Hyprland's inactive window border color", () => {
  const chip = qml.slice(qml.indexOf("id: workspaceChip"), qml.indexOf("id: removeSpaceButton"))
  assert.match(chip, /border\.color: windowDropTarget\s*\? root\.selectedBorderColor : root\.hyprDeco\.inactive\s*border\.width: windowDropTarget \? 3 : 1/)
  assert.match(chip, /border\.color: workspaceChip\.windowDropTarget\s*\? root\.selectedBorderColor : root\.hyprDeco\.inactive/)
  assert.match(qml, /inactive: Qt\.rgba\(0\.35, 0\.35, 0\.35, 0\.67\)|next\.inactive = root\.hyprColor\(value, next\.inactive\)/)
})

test("space cards and windows take their corners from Hyprland's rounding", () => {
  assert.match(qml, /"j\/getoption decoration:rounding ; j\/getoption decoration:rounding_power ; "/)
  assert.match(qml, /entry\.option === "decoration:rounding" && isFinite\(Number\(value\)\)\)\s*\n\s*next\.rounding = Math\.max\(0, Math\.min\(100, Number\(value\)\)\)/)
  const chip = qml.slice(qml.indexOf("id: workspaceChip"), qml.indexOf("id: removeSpaceButton"))
  assert.match(chip, /radius: root\.hyprRounding\n/, "a space card wears the rounding as is")
  assert.doesNotMatch(chip, /radius: Math\.max\(/, "no minimum radius on a space card")
  assert.match(qml, /radius: \{[\s\S]*?root\.hyprRounding \* thumbnailWindow\.width \/ realWidth : 0\s*\}/, "mini windows scale it")
  assert.match(stage, /readonly property real cornerRadius: root\.hyprRounding\s*\n\s*\* \(windowCell\.realRect \? windowCell\.width \/ windowCell\.realRect\.width : 1\)/)
  assert.match(qml, /readonly property real hyprRounding: Math\.max\(0, Number\(root\.hyprDeco\.rounding\) \|\| 0\)\s*\* root\.hyprDeco\.power \/ 2/, "scaled by rounding_power / 2, as Hyprland scales it")
  assert.equal((stage.match(/innerRadius: windowCell\.cornerRadius/g) || []).length, 2, "both window rings follow the card's corners")
})

test("a gear at the strip's top left, or S, opens the bar settings panel", () => {
  const rail = qml.slice(qml.indexOf("id: workspaceRail"), qml.indexOf("id: windowGrid"))
  assert.match(rail, /id: settingsButton\s*anchors\.left: parent\.left\s*anchors\.top: parent\.top/)
  assert.match(rail, /text: "\\uF013"/)
  assert.match(rail, /onClicked: root\.toggleSettings\(\)/)
  assert.match(qml, /event\.key === Qt\.Key_S && event\.modifiers === Qt\.NoModifier\) \{\s*root\.settingsOpen = true/)
  assert.match(qml, /if \(root\.settingsOpen\) \{\s*root\.handleSettingsKey\(event\)\s*event\.accepted = true\s*return/)
  assert.match(qml, /Ui\.Toggle \{[\s\S]*?checked: root\.spaceSettings\.showBarSpaces[\s\S]*?onClicked: root\.setShowBarSpaces\(!checked\)/)
  assert.match(qml, /model: WindowModel\.BAR_STYLES/)
  // Closing or resetting the overview always closes the panel too.
  assert.equal((qml.match(/root\.settingsOpen = false\n/g) || []).length >= 3, true)
})

test("the service owns the settings file the bar and overview bind to", () => {
  assert.match(service, /"\/\.local\/state\/kaizian\/workspaces-settings\.json"/)
  assert.match(service, /id: settingsFile[\s\S]*?atomicWrites: true[\s\S]*?onLoaded: root\.loadSettings\(text\(\)\)/)
  assert.match(service, /var next = WindowModel\.normalizedSettings\(merged\)/)
  const bar = readFileSync(new URL("../BarWidget.qml", import.meta.url), "utf8")
  assert.match(bar, /root\.spaceService\.settingsLoaded \? root\.spaceService\.settings : null/)
  assert.match(bar, /readonly property var shownIds: showSpaces \? spaceIds : \[\]/)
  assert.match(bar, /visible: shownIds\.length > 0/)
})

test("switching spaces moves the stage with Hyprland's workspace animation", () => {
  assert.match(qml, /command: root\.trusted\(\["hyprctl", "-j", "animations"\]\)/)
  assert.match(qml, /j\/getoption general:gaps_workspaces ; j\/getoption animations:workspace_wraparound/)
  assert.match(qml, /root\.switchIn = root\.switchSide\("workspacesIn", true\)\s*root\.switchOut = root\.switchSide\("workspacesOut", false\)/)
  assert.match(qml, /root\.switchLeft = WindowModel\.workspaceSlideLeft\(nextId, root\.selectedWorkspaceId,\s*openIds, root\.hyprDeco\.wraparound\)/)
  assert.match(qml, /easing\.type: Easing\.BezierSpline/)
  assert.match(stage, /id: windowGrid[\s\S]*?transform: Translate \{\s*x: root\.switchValue\(root\.switchInMotion, "X", root\.switchInProgress\)/)
  assert.match(qml, /id: stageSnapshot[\s\S]*?\|\| root\.stageSwitching[\s\S]*?x: root\.switchValue\(root\.switchOutMotion, "X", root\.switchOutProgress\)/)
  // Disabled in Hyprland, or animations off as a whole, means an instant cut here too.
  assert.match(qml, /duration: animation\.enabled && Style\.duration\(1\) > 0 \? animation\.duration : 0/)
})

test("a cold open primes the stage and moves only once frames keep pace", () => {
  assert.match(qml, /readonly property bool priming: root\.opened && !root\.closing && !root\.stageReady/)
  assert.match(qml, /id: stagePrimeFrames\s*running: root\.priming && !root\.stagePrimed/)
  assert.match(qml, /frameTime > 0 && frameTime < 0\.03[\s\S]*?if \(root\.primeSmoothFrames >= 2\) root\.stagePrimed = true/)
  // Giving up on captures still waits for priming; the hard cap does not.
  assert.match(qml, /id: stageGiveUpTimer[\s\S]*?if \(root\.stagePrimed\) root\.revealStage\(\)\s*else root\.stageGiveUpDue = true/)
  assert.match(qml, /onStagePrimedChanged: if \(root\.stagePrimed && root\.stageGiveUpDue\) root\.revealStage\(\)/)
  assert.match(qml, /id: stageHardCapTimer\s*interval: 1000\s*repeat: false\s*onTriggered: root\.revealStage\(\)/)
  assert.match(qml, /if \(!wasVisible\) \{[\s\S]*?root\.stagePrimed = false[\s\S]*?stageHardCapTimer\.restart\(\)/)
  assert.match(qml, /function finishClose\(\)[\s\S]*?root\.stagePrimed = false/)
  assert.doesNotMatch(qml, /opacity: root\.revealProgress\n/, "every reveal fade primes through root.shown")
})
