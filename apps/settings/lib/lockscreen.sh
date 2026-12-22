# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.
#
# The Lockscreen page. Kaizian's lock screen is its own plugin (Lockscreen Settings,
# org.kaizian.lockscreen), and everything it can be asked lives behind its IPC
# target, `kaizian-shell lock`: this reads that into one document for the page and
# passes the page's changes back. Nothing here writes a file of its own; the lock
# screen keeps its settings on its shell.json entry, as it does when they are
# changed in its own explorer, so the two always agree.

# Every call the page may make, and nothing else: a name from the window is never
# run as a command of its own.
LOCKSCREEN_CALLS=" lock explore explorePanel exploreFull exploreTab openDesigner tour
  setDesign setDesignForAll previewDesign hidePreview previewUnlock previewFail toggleFavorite customize
  setFollowTheme setRotateDesigns setOwnerMessage setOpenAs setBarIcon
  setUnlockAnimation setUnlockDuration setClockFormat setWallpaperBlur setWallpaperDim
  setReduceMotion setSize setFieldItem setInputMonitor setClipSpeed setClipWallpaper
  setKeepDisplayOn setBlankDelay setWakeGrace setPowerActions setMediaControls setAwayReport
  setFingerprintInDark setFido2Enabled setLockOnKeyRemoval setWakeOnKeyInsert doctor
  setBoot useBoot setBootShutdown setBootClock setBootResync
  pickAvatar clearAvatar resetAvatar pickVideo clearVideo pickSting clearSting newClipDesign "

# Replies are a line or a small JSON document from the shell; read directly (capture's
# drain wait costs a second a call, and the page asks for sixteen), capped all the same.
lockscreen_get() { timeout 5 kaizian-shell lock "$@" 2>/dev/null | head -c 262144; }

lockscreen_state() {
  local dir k
  dir=$(mktemp -d) || { echo '{"available":false}'; return; }
  # One reply per file, all asked at once: sixteen in a row is two seconds.
  for k in status designs monitors favorites followTheme rotateDesigns ownerMessage openAs \
           barIcon clockFormat inputMonitor bootShutdown bootClock avatar \
           lockOnKeyRemoval wakeOnKeyInsert clipSpeed clipWallpaper video sting; do
    lockscreen_get "$k" > "$dir/$k" &
  done
  wait
  r() { cat "$dir/$1"; }
  # Anything but the plugin's status (the stock lock, or no shell) has no design.
  if ! jq -e 'type == "object" and has("design")' "$dir/status" >/dev/null 2>&1; then
    rm -rf "$dir"
    echo '{"available":false}'
    return
  fi
  jq -e 'type == "array"' "$dir/designs" >/dev/null 2>&1 || echo '[]' > "$dir/designs"
  jq -e 'type == "array"' "$dir/monitors" >/dev/null 2>&1 || echo '[]' > "$dir/monitors"
  local bg
  bg=$(readlink -f "$HOME_DIR/.local/state/kaizian/current/background" 2>/dev/null || true)
  [[ -f $bg ]] || bg=""
  jq -n -c \
    --slurpfile status "$dir/status" --slurpfile designs "$dir/designs" --slurpfile monitors "$dir/monitors" \
    --arg backgroundPath "$bg" \
    --arg favorites "$(r favorites)" \
    --arg followTheme "$(r followTheme)" \
    --arg rotateDesigns "$(r rotateDesigns)" \
    --arg ownerMessage "$(r ownerMessage)" \
    --arg openAs "$(r openAs)" \
    --arg barIcon "$(r barIcon)" \
    --arg clock "$(r clockFormat)" \
    --arg inputMonitor "$(r inputMonitor)" \
    --arg bootShutdown "$(r bootShutdown)" \
    --arg bootClock "$(r bootClock)" \
    --arg avatar "$(r avatar)" \
    --arg lockOnKeyRemoval "$(r lockOnKeyRemoval)" \
    --arg wakeOnKeyInsert "$(r wakeOnKeyInsert)" \
    --arg clipSpeed "$(r clipSpeed)" \
    --arg clipWallpaper "$(r clipWallpaper)" \
    --arg video "$(r video)" \
    --arg sting "$(r sting)" \
    '{ available: true, status: $status[0], designs: $designs[0], monitors: $monitors[0],
       backgroundPath: $backgroundPath,
       favorites: ($favorites | split("\n") | map(select(length > 0))),
       followTheme: ($followTheme == "on"), rotateDesigns: $rotateDesigns,
       ownerMessage: $ownerMessage, openAs: $openAs, barIcon: ($barIcon == "on"),
       clock: $clock, inputMonitor: $inputMonitor,
       bootShutdown: $bootShutdown, bootClock: $bootClock, avatar: $avatar,
       lockOnKeyRemoval: ($lockOnKeyRemoval == "on"), wakeOnKeyInsert: ($wakeOnKeyInsert == "on"),
       clipSpeed: ($clipSpeed | tonumber? // 1), clipWallpaper: ($clipWallpaper == "on"),
       video: (if $video == "none" then "" else $video end),
       sting: (if $sting == "none" then "" else $sting end) }'
  rm -rf "$dir"
}

# Only the plugin's status, for the page to follow a boot screen apply (about a
# minute) once a second without asking the other sixteen each time.
lockscreen_status() {
  local st
  st=$(lockscreen_get status)
  jq -c -e 'select(type == "object" and has("design"))' <<<"$st" 2>/dev/null || echo '{"available":false}'
}

lockscreen_call() {
  local fn=${1:-} w known=0
  for w in $LOCKSCREEN_CALLS; do [[ $w == "$fn" ]] && known=1; done
  ((known)) || die "not a lock screen call: $fn"
  shift
  timeout 10 kaizian-shell lock "$fn" "$@"
}

lockscreen_cmd() {
  case ${1:-} in
    state) lockscreen_state ;;
    status) lockscreen_status ;;
    call) shift; lockscreen_call "$@" ;;
    # Video designs, clip designs and the unlock clip need Qt's multimedia module; the
    # shell loads it at start, hence the restart. In a terminal: it asks for a password.
    install-multimedia)
      setsid -f kaizian-launch-floating-terminal-with-presentation \
        "kaizian-pkg-add qml6-module-qtmultimedia && kaizian restart shell" >/dev/null 2>&1 ;;
    *) die "usage: settings-helper lockscreen state | status | call <function> [args...] | install-multimedia" ;;
  esac
}
