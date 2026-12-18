#!/usr/bin/env bash
# The 2G walk, automated part: runs INSIDE a throwaway VM's Kaizian desktop session, as the
# desktop user, never on a real desktop (it runs every safe menu action and restores the
# account's settings between them). Started from a VM console with the session's
# environment; see tests/walk/README.md.
#
#   WALK_IN_THROWAWAY_VM=1 tests/walk/run.sh [conditions|actions|settings|all]
#   WALK_ON_HARDWARE=1 tests/walk/run.sh [...]   a test laptop's fresh install (the hardware
#       part of 2G: Wi-Fi, Bluetooth, brightness, power rows do real work there). Also skips
#       the rows whose effects outlive the walk's restore or must not be cut off at 15 s (see
#       hardware_skip), and never touches the session's stay-awake or display power.
#
# Writes $WALK_OUT (default ~/walk): results.tsv (one line per check: phase, id, verdict,
# rc, seconds, note), shots/<id>.png, logs/<id>.err, and summary.txt. With WALK_UPLOAD
# set (http://10.0.2.2:8766/), PUTs walk-<host>-<time>.tgz there at the end.
set -uo pipefail

[[ ${WALK_IN_THROWAWAY_VM:-} == 1 || ${WALK_ON_HARDWARE:-} == 1 ]] || { echo "walk: refusing to run outside a throwaway VM (WALK_IN_THROWAWAY_VM=1) or a test laptop (WALK_ON_HARDWARE=1)" >&2; exit 2; }
[[ -n ${WAYLAND_DISPLAY:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] || { echo "walk: needs the desktop session's environment" >&2; exit 2; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
phase=${1:-all}
out=${WALK_OUT:-$HOME/walk}
mkdir -p "$out/shots" "$out/logs" "$out/snapshot"
results=$out/results.tsv
[[ -f $results ]] || printf 'phase\tid\tverdict\trc\tseconds\tnote\n' > "$results"
python3 "$here/inventory.py" --tsv > "$out/inventory.tsv"
# Read with a separator that isn't whitespace: `IFS=$'\t' read` merges empty fields, which
# shifted a row's action into its "when" (the first VM run executed power rows that way).
tr '\t' '\037' < "$out/inventory.tsv" > "$out/inventory.us"
awk -F'\037' 'NF != 7 { bad = 1 } END { exit bad }' "$out/inventory.us" || { echo "walk: inventory rows don't all have 7 fields" >&2; exit 2; }
rows() { cat "$out/inventory.us"; }

record() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$@" >> "$results"; }
safe_name() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }
# Never run, as an action or a condition: anything that ends, locks or suspends the session.
ends_session() { grep -qE 'systemctl +(suspend|hibernate|hybrid-sleep|poweroff|reboot|halt|kexec)|kaizian-system[ -](reboot|shutdown|firmware|logout|restart|lock|suspend|hibernate)|kaizian-launch-screensaver|loginctl +(terminate|kill|lock)|\b(reboot|poweroff|shutdown|halt)\b' <<< "$1"; }
# On hardware (WALK_ON_HARDWARE=1), also not run: updates and channel switches (an apt or
# firmware run stopped halfway at 15 s), snapshot and factory restores, system DNS (outside
# the account, so the restore would not put it back), stay-awake, turning the built-in or
# mirrored display off, the Wi-Fi and Bluetooth radios (the walk may be watched over Wi-Fi,
# and rfkill outlives the restore), the sound output switch (PipeWire's, not a file's), the
# text size (it writes the terminals' configs, outside the restore) and the display scale
# (a reload at 200% garbles the screenshots that follow); on a laptop someone uses, also the
# touchpad, touchscreen and GPU switches (their live effect outlives the restore), the Wi-Fi
# and Bluetooth restarts, and the shell's own restart and reset. Walked by hand instead.
hardware_skip() {
  [[ ${WALK_ON_HARDWARE:-} == 1 ]] && grep -qE '^(update\.(kaizian|firmware|channel\..+|hardware\.(wifi|bluetooth)|process\.shell|config\.shell)|system\.(factory-restore|snapshots\.restore)|setup\.network\.dns\..+|trigger\.toggle\.(idle-lock|wifi|bluetooth)-.+|trigger\.hardware\.(laptop|mirror)-display-.+|trigger\.hardware\.(touchpad|touchscreen|hybrid-gpu)-.+|setup\.sound\.next-output|appearance\.display\.(text-size|scale)\..+)$' <<< "$1"
}
# What marks a shell error rather than an honest "no": a missing command or file, bad syntax.
broken() { grep -qE 'command not found|No such file or directory|syntax error|unbound variable|Traceback|cannot execute' "$1"; }

# The account's settings, restored after every action so the rows don't stack up. Hyprland
# and the shell watch these folders, so the restore never empties one: it puts back only the
# files that changed, each with an atomic rename, and removes only the files an action added
# (the first VM run deleted and recopied whole folders, and Hyprland, reloading in between,
# found no hyprland.lua and stopped answering).
snapshot_dirs=(.config/kaizian .config/hypr .config/gtk-3.0 .config/gtk-4.0 .config/fontconfig .local/state/kaizian)
take_snapshot() { local d; for d in "${snapshot_dirs[@]}"; do [[ -d $HOME/$d ]] && rm -rf "$out/snapshot/$d" && mkdir -p "$out/snapshot/$d" && cp -a "$HOME/$d/." "$out/snapshot/$d/"; done; }
restore_snapshot() { timeout 60 python3 -I "$here/restore.py" "$out/snapshot" "$HOME" "${snapshot_dirs[@]}" >> "$out/restore.log" 2>&1; }

# Hyprland and the shell are asked with a timeout: a compositor that stops answering ends the
# walk with what it has, instead of waiting forever.
hypr() { timeout 5 hyprctl "$@"; }
compositor_alive() { hypr version >/dev/null 2>&1; }

# What a row starts through uwsm-app lives in its own systemd scope, outside the row's
# process group: the fourth run left a terminal behind at every terminal row until the
# VM's 3 GB ran out, systemd-oomd started killing, and Hyprland stopped answering. Every
# app scope a row started is stopped after it.
app_scopes() { timeout 5 systemctl --user list-units --type=scope --state=running --no-legend --plain 'app-*' 2>/dev/null | awk '{print $1}' | sort; }
stop_new_scopes() {
  local before=$1 new
  new=$(comm -13 "$before" <(app_scopes))
  [[ -n $new ]] && timeout 15 systemctl --user stop $new >/dev/null 2>&1
  return 0
}

clients() { hypr clients -j 2>/dev/null | python3 -c 'import json,sys; print("\n".join(c["address"] for c in json.load(sys.stdin)))' | sort; }
close_new_windows() {   # closes the windows an action opened, after the screenshot
  local before=$1 a
  comm -13 "$before" <(clients) | while read -r a; do hypr dispatch "hl.dsp.window.close({ window = \"address:$a\" })" >/dev/null 2>&1 || hypr dispatch closewindow "address:$a" >/dev/null 2>&1; done
}
# Shell panels are no windows: the menu (kaizian-menu-select and every picker built on it), the
# emoji and image pickers, reminders... A row leaves one open while it waits for a choice, and
# the next rows' panels would open behind it, so every known panel is hidden after each row.
shell_panels=(kaizian.menu kaizian.emojis kaizian.image-picker kaizian.reminders kaizian.clipboard kaizian.dev-gallery kaizian.weather kaizian.fingerprint kaizian.network kaizian.bluetooth kaizian.audio kaizian.power kaizian.wifiqr kaizian.speedtest kaizian.disk-speedtest io.github.nobledoodle.localsend)
close_panels() {
  local id
  for id in "${shell_panels[@]}" $(grep -oE 'shell (summon|toggle) [A-Za-z0-9._-]+' <<< "$1" | awk '{print $3}'); do
    timeout 5 kaizian-shell shell hide "$id" >/dev/null 2>&1
  done
  return 0
}

# Runs a row in its own process group; the screenshot is taken while it still runs (a terminal
# waiting for an answer, a picker waiting for a choice), and only then is the group stopped.
# Sets rc (124: still running after $1 s) and takes the shot.
run_row() {
  local limit=$1 cmd=$2 errf=$3 shot=$4 pid i
  setsid bash -c "$cmd" >/dev/null 2>"$errf" </dev/null & pid=$!
  for ((i = 0; i < limit; i++)); do sleep 1; kill -0 "$pid" 2>/dev/null || break; done
  if kill -0 "$pid" 2>/dev/null; then
    timeout 10 grim "$shot" 2>/dev/null
    kill -TERM -- "-$pid" 2>/dev/null; sleep 1; kill -KILL -- "-$pid" 2>/dev/null
    wait "$pid" 2>/dev/null; rc=124
  else
    wait "$pid"; rc=$?
    sleep $(( i < 3 ? 3 - i : 1 ))                 # give a window it opened time to draw
    timeout 10 grim "$shot" 2>/dev/null
  fi
}

# A row the menu hides here (its "when" is false: hardware this machine lacks, a state it isn't
# in) is not walked further: the menu never evaluates its other tests or runs it.
shown() { [[ -z $1 ]] || timeout 10 bash -c "$1" >/dev/null 2>&1 </dev/null; }

walk_conditions() {
  local id cls label when action checked disabled field cond rc err hidden
  while IFS=$'\037' read -r id cls label when action checked disabled; do
    [[ $id == id ]] && continue
    hidden=0
    for field in when checked disabled; do
      cond=${!field}; [[ -n $cond ]] || continue
      if ((hidden)); then record condition "$id.$field" SKIP 0 0 "row hidden here (when is false)"; continue; fi
      if ends_session "$cond"; then record condition "$id.$field" SKIP 0 0 "ends the session: not run"; continue; fi
      err=$out/logs/$(safe_name "$id").$field.err
      SECONDS=0; timeout 10 bash -c "$cond" >/dev/null 2>"$err" </dev/null; rc=$?
      if ((rc == 124)); then record condition "$id.$field" HANG "$rc" "$SECONDS" "took over 10 s"
      elif broken "$err"; then record condition "$id.$field" FAIL "$rc" "$SECONDS" "$(head -c 200 "$err" | tr '\n\t' '  ')"
      else record condition "$id.$field" ok "$rc" "$SECONDS" ""; rm -f "$err"; fi
      [[ $field == when ]] && ((rc != 0)) && ! ends_session "$cond" && hidden=1
    done
  done < <(rows)
}

# Rows that refuse on a fresh account by design, with what they say: such an exit is ok.
declare -A refuses_when_empty=(
  [trigger.transcode]="No matching files in"     # nothing in ~/Pictures or ~/Videos yet
)

# Toggles whose state lives in the shell rather than in a file the restore puts back: each is
# read before the walk and set back after it (the first laptop run left Do not disturb on).
shell_toggles_before=""
note_shell_toggles() { shell_toggles_before=$(timeout 5 kaizian-shell notifications isDnd 2>/dev/null); }
restore_shell_toggles() {
  [[ -n $shell_toggles_before && $(timeout 5 kaizian-shell notifications isDnd 2>/dev/null) != "$shell_toggles_before" ]] &&
    timeout 10 kaizian-toggle-notification-silencing >/dev/null 2>&1
  return 0
}

walk_actions() {
  local id cls label when action checked disabled err before cursor rc note jerr verdict
  # A screensaver up when the walk starts stays over every window it opens, and the shots
  # show the screensaver: it is dismissed first, as a key would.
  pkill -x kaizian-screensaver 2>/dev/null || true
  note_shell_toggles
  take_snapshot
  while IFS=$'\037' read -r id cls label when action checked disabled; do
    case $cls in action|toggle|launch) ;; *) continue ;; esac
    [[ $id == apps ]] && continue                          # the dock's own app grid: launch-only
    if ends_session "$action"; then record action "$id" SKIP 0 0 "ends the session: walk by hand"; continue; fi
    if hardware_skip "$id"; then record action "$id" SKIP 0 0 "changes the machine past the walk's restore: walk by hand"; continue; fi
    if ! shown "$when"; then record action "$id" SKIP 0 0 "row hidden here (when is false)"; continue; fi
    err=$out/logs/$(safe_name "$id").err
    before=$(mktemp); clients > "$before"
    scopes=$(mktemp); app_scopes > "$scopes"
    cursor=$(timeout 10 journalctl --user -n 0 --show-cursor 2>/dev/null | sed -n 's/^-- cursor: //p')
    SECONDS=0; run_row 15 "$action" "$err" "$out/shots/$(safe_name "$id").png"
    jerr=$(timeout 10 journalctl --user ${cursor:+--after-cursor "$cursor"} -p err --no-pager -q 2>/dev/null | grep -v 'walk:' | head -3 | tr '\n\t' '  ')
    if broken "$err"; then verdict=FAIL; note=$(head -c 200 "$err" | tr '\n\t' '  ')
    elif ((rc == 124)); then verdict=HANG; note="still running after 15 s: waiting for input or a window that stays (check the shot)"
    elif ((rc != 0)) && [[ -n ${refuses_when_empty[$id]:-} ]] && grep -qF -- "${refuses_when_empty[$id]}" "$err"; then
      verdict=ok; note="refused as expected on a fresh account: $(head -c 120 "$err" | tr '\n\t' '  ')"
    elif ((rc != 0)); then verdict=FAIL; note="exit $rc: $(head -c 160 "$err" | tr '\n\t' '  ')"
    elif [[ -n $jerr ]]; then verdict=WARN; note="journal: $jerr"
    else verdict=ok; note=""; rm -f "$err"; fi
    record action "$id" "$verdict" "$rc" "$SECONDS" "$note"
    close_new_windows "$before"; rm -f "$before"; close_panels "$action"
    stop_new_scopes "$scopes"; rm -f "$scopes"
    restore_snapshot
    if ! compositor_alive; then
      record action "$id" STOP 0 0 "Hyprland stopped answering after this row: walk ended here"
      return 1
    fi
  done < <(rows)
  restore_shell_toggles
}

walk_settings() {
  local id cls label when action checked disabled page err rc
  while IFS=$'\037' read -r id cls label when action checked disabled; do
    [[ $cls == settings-page ]] || continue
    page=${label}
    err=$out/logs/settings.$(safe_name "$page").err
    kaizian-settings "$page" >"$err" 2>&1 &
    sleep 4
    timeout 10 grim "$out/shots/settings.$(safe_name "$page").png" 2>/dev/null
    if grep -qE 'TypeError|ReferenceError|is not defined|Cannot read property|Unable to assign|QML .*: .*(Error|error)' "$err"; then
      record settings "$page" FAIL 0 4 "$(grep -m1 -E 'TypeError|ReferenceError|is not defined|Cannot read|Unable to assign|Error' "$err" | head -c 200 | tr '\t' ' ')"
    else record settings "$page" ok 0 4 ""; fi
  done < <(rows)
  pkill -f 'qs -n -p .*settings' 2>/dev/null
}

case $phase in
  conditions) walk_conditions ;;
  actions) walk_actions ;;
  settings) walk_settings ;;
  all) walk_conditions; walk_actions && walk_settings ;;
  *) echo "walk: unknown phase $phase" >&2; exit 2 ;;
esac

awk -F'\t' 'NR>1 {n[$1" "$3]++} END {for (k in n) print k": "n[k]}' "$results" | sort > "$out/summary.txt"
cat "$out/summary.txt"
if [[ -n ${WALK_UPLOAD:-} ]]; then
  tgz=walk-$(hostname)-$(date +%H%M%S).tgz
  tar -czf "/tmp/$tgz" --exclude=snapshot -C "$(dirname "$out")" "$(basename "$out")" &&
    curl -fsS --max-time 120 -T "/tmp/$tgz" "${WALK_UPLOAD%/}/$tgz" && echo "uploaded $tgz"
fi
