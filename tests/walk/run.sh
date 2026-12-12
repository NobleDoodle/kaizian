#!/usr/bin/env bash
# The 2G walk, automated part: runs INSIDE a throwaway VM's Kaizian desktop session, as the
# desktop user, never on a real desktop (it runs every safe menu action and restores the
# account's settings between them). Started from a VM console with the session's
# environment; see tests/walk/README.md.
#
#   WALK_IN_THROWAWAY_VM=1 tests/walk/run.sh [conditions|actions|settings|all]
#
# Writes $WALK_OUT (default ~/walk): results.tsv (one line per check: phase, id, verdict,
# rc, seconds, note), shots/<id>.png, logs/<id>.err, and summary.txt. With WALK_UPLOAD
# set (http://10.0.2.2:8766/), PUTs walk-<host>-<time>.tgz there at the end.
set -uo pipefail

[[ ${WALK_IN_THROWAWAY_VM:-} == 1 ]] || { echo "walk: refusing to run outside a throwaway VM (set WALK_IN_THROWAWAY_VM=1 there)" >&2; exit 2; }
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
safe_name() { tr -c 'A-Za-z0-9._-' '_' <<< "$1"; }
# Never run, as an action or a condition: anything that ends, locks or suspends the session.
ends_session() { grep -qE 'systemctl +(suspend|hibernate|hybrid-sleep|poweroff|reboot|halt|kexec)|kaizian-system[ -](reboot|shutdown|firmware|logout|restart|lock|suspend|hibernate)|kaizian-launch-screensaver|loginctl +(terminate|kill|lock)|\b(reboot|poweroff|shutdown|halt)\b' <<< "$1"; }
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

clients() { hypr clients -j 2>/dev/null | python3 -c 'import json,sys; print("\n".join(c["address"] for c in json.load(sys.stdin)))' | sort; }
close_new_windows() {   # closes the windows an action opened, after the screenshot
  local before=$1 a
  comm -13 "$before" <(clients) | while read -r a; do hypr dispatch "hl.dsp.window.close({ window = \"address:$a\" })" >/dev/null 2>&1 || hypr dispatch closewindow "address:$a" >/dev/null 2>&1; done
}
close_panel() {   # a shell panel the row summoned (the image picker, the menu) is no window
  local id
  id=$(grep -oE 'shell (summon|toggle) [A-Za-z0-9._-]+' <<< "$1" | awk '{print $3}' | head -1)
  [[ -n $id ]] && timeout 5 kaizian-shell shell hide "$id" >/dev/null 2>&1
  return 0
}

walk_conditions() {
  local id cls label when action checked disabled field cond rc err
  while IFS=$'\037' read -r id cls label when action checked disabled; do
    [[ $id == id ]] && continue
    for field in when checked disabled; do
      cond=${!field}; [[ -n $cond ]] || continue
      if ends_session "$cond"; then record condition "$id.$field" SKIP 0 0 "ends the session: not run"; continue; fi
      err=$out/logs/$(safe_name "$id").$field.err
      SECONDS=0; timeout 10 bash -c "$cond" >/dev/null 2>"$err" </dev/null; rc=$?
      if ((rc == 124)); then record condition "$id.$field" HANG "$rc" "$SECONDS" "took over 10 s"
      elif broken "$err"; then record condition "$id.$field" FAIL "$rc" "$SECONDS" "$(head -c 200 "$err" | tr '\n\t' '  ')"
      else record condition "$id.$field" ok "$rc" "$SECONDS" ""; rm -f "$err"; fi
    done
  done < <(rows)
}

walk_actions() {
  local id cls label when action checked disabled err before cursor rc note jerr verdict
  take_snapshot
  while IFS=$'\037' read -r id cls label when action checked disabled; do
    case $cls in action|toggle|launch) ;; *) continue ;; esac
    [[ $id == apps ]] && continue                          # the dock's own app grid: launch-only
    if ends_session "$action"; then record action "$id" SKIP 0 0 "ends the session: walk by hand"; continue; fi
    err=$out/logs/$(safe_name "$id").err
    before=$(mktemp); clients > "$before"
    cursor=$(timeout 10 journalctl --user -n 0 --show-cursor 2>/dev/null | sed -n 's/^-- cursor: //p')
    SECONDS=0; timeout 20 bash -c "$action" >/dev/null 2>"$err" </dev/null; rc=$?
    sleep 2
    timeout 10 grim "$out/shots/$(safe_name "$id").png" 2>/dev/null
    jerr=$(timeout 10 journalctl --user ${cursor:+--after-cursor "$cursor"} -p err --no-pager -q 2>/dev/null | grep -v 'walk:' | head -3 | tr '\n\t' '  ')
    if broken "$err"; then verdict=FAIL; note=$(head -c 200 "$err" | tr '\n\t' '  ')
    elif ((rc == 124)); then verdict=HANG; note="still running after 20 s (may be a window that stays: check the shot)"
    elif ((rc != 0)); then verdict=FAIL; note="exit $rc: $(head -c 160 "$err" | tr '\n\t' '  ')"
    elif [[ -n $jerr ]]; then verdict=WARN; note="journal: $jerr"
    else verdict=ok; note=""; rm -f "$err"; fi
    record action "$id" "$verdict" "$rc" "$SECONDS" "$note"
    close_new_windows "$before"; rm -f "$before"; close_panel "$action"
    restore_snapshot
    if ! compositor_alive; then
      record action "$id" STOP 0 0 "Hyprland stopped answering after this row: walk ended here"
      return 1
    fi
  done < <(rows)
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
