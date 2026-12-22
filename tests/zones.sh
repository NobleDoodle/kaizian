#!/usr/bin/env bash
# tests/zones.sh: kaizian-zones against a stand-in hyprctl, so nothing on this machine moves.
# The stand-in serves the monitors, clients and options the test writes, and records every
# dispatch; each check reads the geometry back from that record. Also loads default/hypr/zones.lua
# under a stub hl to check what it binds.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d) || exit 1
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
fails=0 count=0

is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}

cat >"$T/bin/hyprctl" <<'STUB'
#!/bin/bash
# The hyprctl kaizian-zones talks to: JSON from files, dispatches to a log.
T=$(dirname "$(dirname "$(readlink -f "$0")")")
if [[ $1 == --batch ]]; then
  printf '%s\n' "$2" | tr ';' '\n' | sed 's/^ *dispatch //; s/ *$//' | grep -v '^$' >>"$T/dispatch.log"
  grep -o 'dispatch' <<<"$2" | sed 's/.*/ok/'
  exit 0
fi
[[ $1 == -j ]] && shift
case $1 in
  monitors) cat "$T/monitors.json" ;;
  clients) cat "$T/clients.json" ;;
  activewindow) cat "$T/active.json" ;;
  cursorpos) cat "$T/cursor.json" ;;
  getoption) jq -ce --arg k "$2" '.[$k] // error' "$T/options.json" 2>/dev/null || { echo "no such option"; exit 1; } ;;
  reload) echo reload >>"$T/dispatch.log" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$T/bin/hyprctl"
printf '#!/bin/bash\nprintf "%%s\\n" "kaizian-window $*" >>"%s/dispatch.log"\n' "$T" >"$T/bin/kaizian-window"
printf '#!/bin/bash\n[[ $1 == -q ]] && shift\nprintf "%%s\\n" "kaizian-shell $*" >>"%s/shell.log"\n' "$T" >"$T/bin/kaizian-shell"
printf '#!/bin/bash\nprintf "%%s\\n" "notify $*" >>"%s/shell.log"\n' "$T" >"$T/bin/kaizian-notification-send"
chmod +x "$T/bin/kaizian-window" "$T/bin/kaizian-shell" "$T/bin/kaizian-notification-send"
echo '{"x":960,"y":540}' >"$T/cursor.json"

zones() { PATH="$T/bin:/usr/bin:/bin" HYPRLAND_INSTANCE_SIGNATURE="${ZONES_HIS:-}" XDG_STATE_HOME="$T/state" XDG_CONFIG_HOME="$T/config" XDG_RUNTIME_DIR="$T/run" "$REPO/bin/kaizian-zones" "$@"; }
mkdir -p "$T/run"
shown() { cat "$T/shell.log" 2>/dev/null; : >"$T/shell.log"; }
# Written whole and moved in place: a watcher reading it mid-write would see half a position.
cursor() { echo "{\"x\":$1,\"y\":$2}" >"$T/cursor.json.new" && mv "$T/cursor.json.new" "$T/cursor.json"; }
# Workspace 1 is in Floating mode, as Super + L leaves it; 3 is not.
mkdir -p "$T/state/kaizian/workspace-layouts"
echo 'o.workspace_mode({ workspace = "1", mode = "floating" })' >"$T/state/kaizian/workspace-layouts/1.lua"
dispatched() { cat "$T/dispatch.log" 2>/dev/null; : >"$T/dispatch.log"; }
# await <what> <condition>: up to 10 s for a background command to get there, so how fast it
# starts under load decides no check.
await() { for _ in {1..200}; do eval "$2" && return 0; sleep 0.05; done; echo "      (no $1 after 10 s)"; }
logged() { [[ $(wc -l <"$T/shell.log" 2>/dev/null || echo 0) -ge $1 ]]; }

# One 1920x1080 monitor with a 36 px bar on top; tiling's gaps and border; a 30 px title bar.
monitors_single() {
  echo '[{"id":0,"name":"eDP-1","x":0,"y":0,"width":1920,"height":1080,"scale":1.0,"transform":0,"reserved":[0,36,0,0],"focused":true,"activeWorkspace":{"id":1,"name":"1"}}]' >"$T/monitors.json"
}
monitors_two() {
  echo '[{"id":0,"name":"eDP-1","x":0,"y":0,"width":1920,"height":1080,"scale":1.0,"transform":0,"reserved":[0,36,0,0],"focused":true},
         {"id":1,"name":"DP-1","x":-2560,"y":0,"width":2560,"height":1440,"scale":1.0,"transform":0,"reserved":[0,36,0,0],"focused":false}]' >"$T/monitors.json"
}
cat >"$T/options.json" <<'JSON'
{ "general:gaps_out": {"option":"general:gaps_out","css":"10 10 10 10","set":false},
  "general:gaps_in": {"option":"general:gaps_in","css":"5 5 5 5","set":false},
  "general:border_size": {"option":"general:border_size","int":2,"set":false},
  "plugin:hyprbars:enabled": {"option":"plugin:hyprbars:enabled","int":1,"set":true},
  "plugin:hyprbars:bar_height": {"option":"plugin:hyprbars:bar_height","int":30,"set":true},
  "plugin:hyprbars:bar_part_of_window": {"option":"plugin:hyprbars:bar_part_of_window","int":1,"set":true} }
JSON
# window <x> <y> <w> <h> [tag ...]: the one floating window, active, on monitor 0.
window() {
  local x=$1 y=$2 w=$3 h=$4; shift 4
  local tags; tags=$(printf '%s\n' "$@" | jq -R . | jq -sc .)
  jq -nc --argjson x "$x" --argjson y "$y" --argjson w "$w" --argjson h "$h" --argjson tags "$tags" --argjson fl "${FLOATING:-true}" --argjson mon "${MONITOR:-0}" --argjson ws "${WORKSPACE:-1}" --argjson fs "${FULLSCREEN:-0}" \
    '{address:"0xabc",at:[$x,$y],size:[$w,$h],floating:$fl,fullscreen:$fs,monitor:$mon,workspace:{id:$ws,name:($ws|tostring)},tags:$tags,pinned:false}' >"$T/active.json"
  jq -c '[.]' "$T/active.json" >"$T/clients.json"
}
monitors_single

# Usable area: 0,36 1920x1044. Left half, border 2, bar 30: outer 10..955 x 46..1070.
echo "== Halves and quarters"
window 400 300 800 500
zones left
is "left saves the size and place, then fills the left half" \
   'hl.dsp.window.tag({ tag = "+kaizian-zone-saved-800x500+400+300", window = "address:0xabc" })
hl.dsp.window.resize({ x = 941, y = 990, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-left", window = "address:0xabc" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"

window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
zones up
is "up from the left half is the top-left quarter, keeping what was saved" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-left", window = "address:0xabc" })
hl.dsp.window.resize({ x = 941, y = 473, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-top-left", window = "address:0xabc" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"

window 12 78 941 473 kaizian-zone-top-left kaizian-zone-saved-800x500+400+300
zones down
is "down from the top-left quarter is the left half again" "+kaizian-zone-left" "$(dispatched | grep -o '+kaizian-zone-[a-z-]*')"

# The bottom half of the area starts at 36 + 522 = 558, plus the inner gap: 563.
window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
zones down
is "down from the left half is the bottom-left quarter" \
   'hl.dsp.window.resize({ x = 941, y = 473, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 595, relative = false, window = "address:0xabc" })' "$(dispatched | grep -E 'resize|move')"

window 12 595 941 473 kaizian-zone-bottom-left kaizian-zone-saved-800x500+400+300
zones down
is "down from a bottom quarter restores the saved size and place, and clears the tags" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-bottom-left", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-saved-800x500+400+300", window = "address:0xabc" })
hl.dsp.window.resize({ x = 800, y = 500, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 400, y = 300, relative = false, window = "address:0xabc" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"

window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
zones right
is "right from the left half is the right half" \
   'hl.dsp.window.move({ x = 967, y = 78, relative = false, window = "address:0xabc" })' "$(dispatched | grep move)"

window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
zones left
is "left from the left half, with no monitor there, goes round to the right half" "+kaizian-zone-right" "$(dispatched | grep -o '+kaizian-zone-[a-z-]*')"

echo "== Maximize, restore, minimize"
window 400 300 800 500
zones up
is "up from a window at its own size maximizes it" \
   'hl.dsp.window.resize({ x = 1896, y = 990, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-max", window = "address:0xabc" })' "$(dispatched | grep -E 'resize|move|\+kaizian-zone-max')"

window 12 78 1896 990 kaizian-zone-max kaizian-zone-saved-800x500+400+300
zones up
is "up from maximized does nothing" "" "$(dispatched | grep -vE 'dock.geometry')"
zones toggle-maximize
is "toggle-maximize from maximized restores" 'hl.dsp.window.move({ x = 400, y = 300, relative = false, window = "address:0xabc" })' "$(dispatched | grep move)"

window 400 300 800 500
zones down
is "down at its own size minimizes through kaizian-window" "kaizian-window minimize 0xabc" "$(dispatched)"

echo "== The title bar's maximize button: maximized any way comes back"
window 400 300 800 500
zones toggle-maximize
is "toggle-maximize at its own size maximizes, saving where it was" \
   'hl.dsp.window.tag({ tag = "+kaizian-zone-saved-800x500+400+300", window = "address:0xabc" })
hl.dsp.window.resize({ x = 1896, y = 990, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-max", window = "address:0xabc" })' "$(dispatched | grep -v dock.geometry)"
# Moved by Hyprland (Super + drag) or a bar that changed height: no longer exactly in place.
window 40 90 1896 990 kaizian-zone-max kaizian-zone-saved-800x500+400+300
zones toggle-maximize
is "a maximized window moved off its place still restores: the tag decides, as the icon does" \
   'hl.dsp.window.resize({ x = 800, y = 500, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 400, y = 300, relative = false, window = "address:0xabc" })' "$(dispatched | grep -E 'resize|move')"
FULLSCREEN=1 window 5 41 1910 1034
zones toggle-maximize; rc=$?
is "Hyprland's own maximize (Super + Alt + F) is taken back, on a floating workspace" \
   '0 hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = "address:0xabc" })' "$rc $(dispatched)"
FULLSCREEN=1 WORKSPACE=3 window 5 41 1910 1034
zones toggle-maximize
is "and on one that is not" 'hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = "address:0xabc" })' "$(dispatched)"
FULLSCREEN=2 window 0 0 1920 1080
zones toggle-maximize; rc=$?
is "fullscreen (no title bar) is left alone" "0 " "$rc $(dispatched)"
FLOATING=false window 12 78 941 990
zones toggle-maximize; rc=$?
is "a tiled window with a bar (title bars always) gets Hyprland's maximize" \
   '0 hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = "address:0xabc" })' "$rc $(dispatched)"

# A saved place under the bar comes down to the area's top: 36, the border and the title bar.
window 400 300 800 500 kaizian-zone-saved-1000x700+50+50
zones restore
is "restore with no zone still puts the saved size back, in view, and drops the tag" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-saved-1000x700+50+50", window = "address:0xabc" })
hl.dsp.window.resize({ x = 1000, y = 700, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 50, y = 68, relative = false, window = "address:0xabc" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"

echo "== A window dragged out of its zone"
window 500 400 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
is "state sees the tag but not the zone" '[null,"left"]' "$(zones state | jq -c '[.zone, .taggedZone]')"
zones right
is "the next zone forgets the old saved place and saves where it was dragged to" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-left", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-saved-800x500+400+300", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-saved-941x990+500+400", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-right", window = "address:0xabc" })' "$(dispatched | grep tag)"

echo "== Monitors"
monitors_two
window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
zones left
is "left from the left half goes to the right half of the monitor on the left" \
   'hl.dsp.window.move({ monitor = "DP-1", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-left", window = "address:0xabc" })
hl.dsp.window.resize({ x = 1261, y = 1350, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = -1273, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-right", window = "address:0xabc" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"

window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-800x500+400+300
zones monitor l
is "monitor l keeps the zone on the other monitor" '+kaizian-zone-left' "$(dispatched | grep -o '+kaizian-zone-[a-z-]*')"

window 400 300 800 500
zones monitor l
# 400/1120 of the way across and 264/544 of the way down, on a 2560x1404 area at -2560,36.
is "monitor l with no zone keeps the window's place in proportion" \
   'hl.dsp.window.move({ monitor = "DP-1", window = "address:0xabc" })
hl.dsp.window.resize({ x = 800, y = 500, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = -1931, y = 475, relative = false, window = "address:0xabc" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"

window 400 300 800 500
zones monitor r
is "monitor r with nothing there does nothing" "" "$(dispatched)"

window 12 78 941 990 kaizian-zone-left kaizian-zone-saved-3000x2000+0+0
zones restore
is "a saved size wider than the monitor is drawn in to fit" \
   'hl.dsp.window.resize({ x = 1916, y = 1010, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 2, y = 68, relative = false, window = "address:0xabc" })' "$(dispatched | grep -E 'resize|move')"
monitors_single

echo "== Scale, no title bar, tiled"
echo '[{"id":0,"name":"eDP-1","x":0,"y":0,"width":3840,"height":2160,"scale":2.0,"transform":0,"reserved":[0,36,0,0],"focused":true}]' >"$T/monitors.json"
is "the usable area is in layout pixels, less what the bar reserves" '{"monitor":"eDP-1","x":0,"y":36,"width":1920,"height":1044}' "$(zones area | jq -c .)"
monitors_single
window 400 300 800 500 pip
zones left
is "picture-in-picture has no title bar to leave room for" \
   'hl.dsp.window.resize({ x = 941, y = 1020, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 48, relative = false, window = "address:0xabc" })' "$(dispatched | grep -E 'resize|move')"
jq 'del(."plugin:hyprbars:enabled")' "$T/options.json" >"$T/o.json" && mv "$T/o.json" "$T/options.json"
window 400 300 800 500
zones left
is "without kaizian-hyprbars no room is left for a title bar" \
   'hl.dsp.window.move({ x = 12, y = 48, relative = false, window = "address:0xabc" })' "$(dispatched | grep move)"
FLOATING=false window 0 36 960 1044
zones left >/dev/null 2>&1; rc=$?
is "a tiled window is left to Hyprland (exit 1, nothing dispatched)" "1 " "$rc $(dispatched)"
is "zones lists every zone on the focused monitor" "16 left max" "$(zones zones | jq -r '[(.zones | length), (.zones | keys_unsorted | first), (.zones | keys_unsorted | last)] | join(" ")')"
window 400 300 800 500
zones zone sideways >/dev/null 2>&1; rc=$?
is "an unknown zone is refused" 2 "$rc"

echo "== A workspace that is not floating"
WORKSPACE=3 window 400 300 800 500
is "state says so" "false" "$(zones state | jq .workspaceFloats)"
zones left >/dev/null 2>&1; rc=$?
is "the keys do nothing there (exit 1, nothing dispatched)" "1 " "$rc $(dispatched)"
zones monitor l >/dev/null 2>&1; rc=$?
is "nor the monitor move" "1 " "$rc $(dispatched)"
zones toggle-maximize
is "toggle-maximize is Hyprland's own maximize there, for the title bar" \
   'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = "address:0xabc" })' "$(dispatched)"
zones zone right
is "an explicit zone still works on any floating window" "+kaizian-zone-right" "$(dispatched | grep -o '+kaizian-zone-right')"
echo 'o.workspace_mode({ default = "floating" })' >"$T/state/kaizian/workspace-layouts/default.lua"
is "a floating default covers a workspace with no layout of its own" "true" "$(zones state | jq .workspaceFloats)"
rm "$T/state/kaizian/workspace-layouts/default.lua"

echo "== The drag by the title bar: drop at an edge"
window 400 300 800 500
cursor 3 500; zones drop
is "dropped at the left edge: the left half" "+kaizian-zone-left" "$(dispatched | grep -o '+kaizian-zone-left')"
is "and the preview is taken away" "kaizian-shell org.kaizian.zones hide" "$(shown)"
window 400 300 800 500
cursor 1916 60; zones drop
is "dropped at a top corner: that quarter" "+kaizian-zone-top-right" "$(dispatched | grep -o '+kaizian-zone-top-right')"
window 400 300 800 500
cursor 900 2; zones drop
is "dropped at the top edge: maximized" "+kaizian-zone-max" "$(dispatched | grep -o '+kaizian-zone-max')"
window 400 300 800 500
cursor 900 1078; zones drop
is "dropped at the bottom edge: nothing (the dock lives there)" "" "$(dispatched)"
window 400 300 800 500
cursor 900 540; zones drop
is "dropped in the middle: nothing" "" "$(dispatched)"
WORKSPACE=3 window 400 300 800 500
cursor 3 500; zones drop
is "no snapping on a workspace that is not floating" "" "$(dispatched)"
: >"$T/shell.log"

echo "== The drag by the title bar: the watcher"
window 400 300 800 500
cursor 900 540
zones drag-watch & watcher=$!
await "watcher" '[[ -f $T/run/kaizian-zones-drag ]]'
cursor 3 500; await "left-half preview" 'logged 1'
cursor 1916 900; await "quarter preview" 'logged 2'
cursor 900 540; await "hide" 'logged 3'
is "the watcher left its marker" "yes" "$([[ -f $T/run/kaizian-zones-drag ]] && echo yes)"
zones drop; wait "$watcher"
is "the preview followed the cursor: left half, bottom-right quarter, away, and off at the drop" \
   'kaizian-shell org.kaizian.zones preview {"monitor": "eDP-1", "x": 10, "y": 46, "width": 945, "height": 1024}
kaizian-shell org.kaizian.zones preview {"monitor": "eDP-1", "x": 965, "y": 563, "width": 945, "height": 507}
kaizian-shell org.kaizian.zones hide
kaizian-shell org.kaizian.zones hide' "$(shown)"
is "the marker is gone" "gone" "$([[ -f $T/run/kaizian-zones-drag ]] || echo gone)"
WORKSPACE=3 window 400 300 800 500
zones drag-watch; rc=$?
is "no watcher on a workspace that is not floating" "0 gone" "$rc $([[ -f $T/run/kaizian-zones-drag ]] || echo gone)"

echo "== Settings"
cfg=$T/config/kaizian/zones.json
is "the defaults, without a settings file" \
   '{"keys":true,"edges":true,"preview":true,"edgeWidth":10,"layouts":["halves","sixty-forty","thirds","two-thirds","quarters","one-and-two","maximized"],"offer":true,"groups":true,"reflow":true,"hover":true,"hoverDelay":500}' \
   "$(zones settings | jq -c .)"
zones settings set offer off; zones settings set layouts "quarters, halves"; zones settings set edgeWidth 24
is "set writes only what differs from the default, layouts in the picker's order" \
   '{"offer":false,"layouts":["halves","quarters"],"edgeWidth":24}' "$(jq -c . "$cfg")"
is "get reads one" "24 false" "$(zones settings get edgeWidth) $(zones settings get offer)"
zones settings set offer true
is "setting a default takes it out of the file" '["layouts","edgeWidth"]' "$(jq -c keys_unsorted "$cfg")"
for bad in "edgeWidth 1" "edgeWidth 61" "edgeWidth wide" "hoverDelay 100" "hoverDelay 2001" "offer maybe" "layouts nonsense" "layouts ," "colour red"; do
  # shellcheck disable=SC2086
  zones settings set $bad 2>/dev/null; rc=$?
  is "set refuses '$bad'" "2 unchanged" "$rc $([[ $(jq -c . "$cfg") == '{"layouts":["halves","quarters"],"edgeWidth":24}' ]] && echo unchanged)"
done
zones settings reset edgeWidth
is "reset <key> puts one back" '{"layouts":["halves","quarters"]}' "$(jq -c . "$cfg")"
echo '{"keys": "sideways", "edgeWidth": 500, "offer": false, "future": 1}' >"$cfg"
is "a value a hand made wrong reads as its default; what is fine stays" 'true 10 false' "$(zones settings | jq -r '"\(.keys) \(.edgeWidth) \(.offer)"')"
zones settings reset; : >"$T/dispatch.log"
is "reset puts all back" '{}' "$(jq -c . "$cfg")"
ZONES_HIS=signature zones settings set preview off
is "a change other than the keys reloads nothing" "" "$(dispatched)"
ZONES_HIS=signature zones settings set keys off
is "the keys reload Hyprland, which binds them from zones.json" "reload" "$(dispatched)"
ZONES_HIS=signature zones settings set keys off
is "but not when they do not change" "" "$(dispatched)"
zones settings reset

echo "== Settings: the drag by the title bar"
zones settings set edges off
window 400 300 800 500; cursor 3 500; zones drop
is "edges off: a drop at the edge does nothing" "" "$(dispatched)"
zones drag-watch; rc=$?
is "edges off: no watcher" "0 gone" "$rc $([[ -f $T/run/kaizian-zones-drag ]] || echo gone)"
zones settings reset; zones settings set preview off; : >"$T/shell.log"
zones drag-watch; rc=$?
is "preview off: no watcher, so no outline" "0 gone " "$rc $([[ -f $T/run/kaizian-zones-drag ]] || echo gone) $(shown | grep preview)"
window 400 300 800 500; cursor 3 500; zones drop
is "preview off: the drop still snaps" "+kaizian-zone-left" "$(dispatched | grep -o '+kaizian-zone-left')"
zones settings reset; zones settings set edgeWidth 30
window 400 300 800 500; cursor 25 500; zones drop
is "a wider edge: 25 px in counts" "+kaizian-zone-left" "$(dispatched | grep -o '+kaizian-zone-left')"
zones settings reset
window 400 300 800 500; cursor 25 500; zones drop
is "the default edge: 25 px in does not" "" "$(dispatched)"
: >"$T/shell.log"

echo "== The picker"
window 400 300 800 500
zones pick
out=$(shown)
is "pick opens the picker for the window" 'kaizian-shell org.kaizian.zones pick' "$(cut -d' ' -f1-3 <<<"$out")"
spec=$(cut -d' ' -f4- <<<"$out")
is "and sends the monitor, the workspace and every zone's rectangle there, for the offer" \
   '0xabc eDP-1 1 16 {"x":10,"y":46,"width":945,"height":1024}' \
   "$(jq -r '[.address, .monitor, (.workspace | tostring), (.zones | length | tostring), (.zones.left | tojson)] | join(" ")' <<<"$spec")"
is "then puts the pointer where it is, so the picker under it gets the first click" \
   "$(jq -r '"hl.dsp.cursor.move({ x = \(.x), y = \(.y) })"' "$T/cursor.json")" "$(dispatched)"
WORKSPACE=3 window 400 300 800 500
zones pick
is "on a workspace that is not floating it says so instead" "notify" "$(shown | cut -d' ' -f1)"
echo "== The maximize button's hover"
zones settings set hoverDelay 150
window 400 300 800 500; : >"$T/shell.log"
zones hover 0xabc
is "resting on the button opens the picker for that window, without toggling it" "0xabc false" "$(shown | cut -d' ' -f4- | jq -r '"\(.address) \(.toggle)"')"
is "and its marker is gone" "gone" "$([[ -f $T/run/kaizian-zones-hover ]] || echo gone)"
KAIZIAN_HYPRBARS_BUTTON=1499,177,30,30 zones hover 0xabc
is "the button's rectangle from kaizian-hyprbars goes to the picker" '{"x":1499,"y":177,"width":30,"height":30}' "$(shown | cut -d' ' -f4- | jq -c .button)"
KAIZIAN_HYPRBARS_BUTTON=nonsense zones hover 0xabc
is "a rectangle that is not one is left out" "null" "$(shown | cut -d' ' -f4- | jq -c .button)"
# A wait long enough for the cancel to land in it, once the hover has started (the most there is).
zones settings set hoverDelay 2000
is "the longest hover wait is taken" "2000" "$(zones settings get hoverDelay)"
# Each leave or click comes once the hover has written its marker (the window's address in it).
hovering() { zones hover 0xabc & h=$!; await "hover marker" 'grep -qs 0xabc "$T/run/kaizian-zones-hover"'; }
hovering; zones hover-end 0xabc; wait "$h"
is "leaving before the wait is over: no picker" "" "$(shown)"
hovering; zones hover-end 0xdef; wait "$h"
is "another window's leave does not cancel it" "pick" "$(shown | cut -d' ' -f3)"
# A quick pass: the hover process starts first (kaizian-hyprbars' order) but writes its marker
# only after the hover-end has come and gone. exec keeps the subshell's start time.
rm -f "$T/left"
( for _ in {1..500}; do [[ -e $T/left ]] && break; sleep 0.02; done
  PATH="$T/bin:/usr/bin:/bin" HYPRLAND_INSTANCE_SIGNATURE="${ZONES_HIS:-}" XDG_STATE_HOME="$T/state" XDG_CONFIG_HOME="$T/config" XDG_RUNTIME_DIR="$T/run" exec "$REPO/bin/kaizian-zones" hover 0xabc ) & h=$!
zones hover-end 0xabc; touch "$T/left"; wait "$h"
is "a leave that ends before the hover has started its wait still cancels it" "" "$(shown)"
zones hover 0xabc
is "a later hover on the same button is not cancelled by that leave" "pick" "$(shown | cut -d' ' -f3)"
hovering; zones toggle-maximize >/dev/null; wait "$h"; dispatched >/dev/null
is "a click on the button cancels it" "" "$(shown)"
zones settings set hoverDelay 150
WORKSPACE=3 window 400 300 800 500
zones hover 0xabc
is "on a workspace that is not floating: nothing, and no notification" "" "$(shown)"
window 400 300 800 500; zones settings set hover off
zones hover 0xabc
is "hover off: nothing" "gone " "$([[ -f $T/run/kaizian-zones-hover ]] || echo gone) $(shown)"
zones settings reset

echo "== Place: a window offered for a zone"
# 0xabc was placed by the picker; 0xb is another window here, 0xc one minimized from here.
# (No title bar from the section above on: the zone's window box is its outer box less the border.)
place_clients() {
  jq -nc '[{address:"0xabc",at:[10,76],size:[941,992],floating:true,fullscreen:0,monitor:0,workspace:{id:1,name:"1"},tags:["kaizian-zone-left","kaizian-zone-saved-800x500+400+300"],pinned:false},
           {address:"0xb",at:[300,200],size:[700,400],floating:true,fullscreen:0,monitor:0,workspace:{id:1,name:"1"},tags:[],pinned:false},
           {address:"0xc",at:[500,500],size:[600,300],floating:true,fullscreen:0,monitor:1,workspace:{id:-98,name:"special:minimized"},tags:["kaizian-minimized-from-1*"],pinned:false},
           {address:"0xd",at:[500,500],size:[600,300],floating:true,fullscreen:0,monitor:0,workspace:{id:3,name:"3"},tags:[],pinned:false}]' >"$T/clients.json"
}
window 10 76 941 992 kaizian-zone-left; place_clients; : >"$T/dispatch.log"
zones place right 0xb
is "a window here: raised, its size saved, snapped, without taking the focus" \
   'hl.dsp.window.alter_zorder({ mode = "top", window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-saved-700x400+300+200", window = "address:0xb" })
hl.dsp.window.resize({ x = 941, y = 1020, relative = false, window = "address:0xb" })
hl.dsp.window.move({ x = 967, y = 48, relative = false, window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-right", window = "address:0xb" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"
zones place right 0xc
is "a minimized window: back to the workspace it left, untagged, then snapped on that workspace's monitor" \
   'hl.dsp.window.move({ workspace = "1", follow = false, window = "address:0xc" })
hl.dsp.window.tag({ tag = "-kaizian-minimized-from-1", window = "address:0xc" })
hl.dsp.window.alter_zorder({ mode = "top", window = "address:0xc" })
hl.dsp.window.move({ x = 967, y = 48, relative = false, window = "address:0xc" })' \
   "$(dispatched | grep -v 'saved\|resize\|zone-right\|global')"
zones place right 0xd; rc=$?
is "a window on a workspace that is not floating: refused" "1 " "$rc $(dispatched)"
zones place sideways 0xb 2>/dev/null; rc=$?
is "an unknown zone: refused" "2 " "$rc $(dispatched)"

if command -v node >/dev/null; then
  ids=$(sed -n 's/^LAYOUT_IDS = \[\(.*\)\]$/\1/p' "$REPO/bin/kaizian-zones" | tr -d '" ')
  is "the settings' layout ids are the picker's" "$ids" \
     "$(node -e 'const fs=require("fs"); const src=fs.readFileSync(process.argv[1],"utf8").replace(".pragma library",""); const m={}; new Function("exports", src+"; exports.LAYOUTS=LAYOUTS;")(m); console.log(m.LAYOUTS.map(l=>l.id).join(","))' "$REPO/plugins/org.kaizian.zones/ZonesModel.js")"
  out=$(node --test "$REPO/plugins/org.kaizian.zones/tests/" 2>&1)
  is "the plugin's model tests (node --test plugins/org.kaizian.zones/tests/)" "0" "$(grep -c '^not ok\|✖' <<<"$out")"
  js=$(node -e 'import("'"$REPO"'/plugins/org.kaizian.zones/ZonesModel.js").catch(()=>null); const fs=require("fs"); const src=fs.readFileSync("'"$REPO"'/plugins/org.kaizian.zones/ZonesModel.js","utf8").replace(".pragma library",""); const m={}; new Function("exports", src+"; exports.ZONES=ZONES; exports.LAYOUTS=LAYOUTS;")(m); console.log(Object.keys(m.ZONES).sort().join(" ")); console.log([...new Set(m.LAYOUTS.flatMap(l=>l.slots))].every(z=>m.ZONES[z]) ? "slots ok" : "slot missing")')
  is "the picker's zones are the CLI's zones" "$(zones zones | jq -r '.zones | keys | sort | join(" ")')
slots ok" "$js"
else
  echo "skip  ZonesModel.js (no node)"
fi

echo "== Snap groups"
# Back to the 30 px title bar. Content boxes: the left half 12,78 941x990, the right 967,78
# 941x990 (14 px between: two inner gaps and two borders); quarters 941x473, the bottom row at
# y 595 (44 px below the top row: the gaps, the borders and the lower one's title bar).
cat >"$T/options.json" <<'JSON'
{ "general:gaps_out": {"option":"general:gaps_out","css":"10 10 10 10","set":false},
  "general:gaps_in": {"option":"general:gaps_in","css":"5 5 5 5","set":false},
  "general:border_size": {"option":"general:border_size","int":2,"set":false},
  "plugin:hyprbars:enabled": {"option":"plugin:hyprbars:enabled","int":1,"set":true},
  "plugin:hyprbars:bar_height": {"option":"plugin:hyprbars:bar_height","int":30,"set":true},
  "plugin:hyprbars:bar_part_of_window": {"option":"plugin:hyprbars:bar_part_of_window","int":1,"set":true} }
JSON
rm -f "$T/config/kaizian/zones.json"
# clients <active> <address x y w h tags-csv> ...: floating windows on workspace 1, monitor 0.
clients() {
  local active=$1; shift
  printf '%s\n' "$@" | jq -Rnc '[inputs | split(" ") | {address:.[0], at:[(.[1]|tonumber),(.[2]|tonumber)], size:[(.[3]|tonumber),(.[4]|tonumber)],
     floating:true, fullscreen:0, monitor:0, workspace:{id:1,name:"1"}, pinned:false, mapped:true, hidden:false,
     tags:((.[5] // "") | split(",") | map(select(. != "")))}]' >"$T/clients.json"
  jq -c --arg a "$active" '.[] | select(.address == $a)' "$T/clients.json" >"$T/active.json"
  : >"$T/dispatch.log"; : >"$T/shell.log"
}
L="kaizian-zone-left,kaizian-zone-saved-800x500+400+300"
R="kaizian-zone-right,kaizian-zone-saved-700x400+300+200"
clients 0xabc "0xabc 400 300 800 500" "0xb 967 78 941 990 $R"
zones left
is "snapped beside a window in its zone: both join one group, named after the new one" \
   'hl.dsp.window.tag({ tag = "+kaizian-zone-group-abc", window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-group-abc", window = "address:0xabc" })' "$(dispatched | grep group)"
is "and nothing is offered: the right half is taken" "" "$(shown)"

clients 0xabc "0xabc 400 300 800 500" "0xb 1200 300 600 400 kaizian-zone-right"
zones left
is "beside a window moved out of its zone: no group" "" "$(dispatched | grep group)"

clients 0xabc "0xabc 400 300 800 500" "0xb 967 78 941 990 $R,kaizian-zone-group-b" "0xc 12 595 941 473 kaizian-zone-bottom-left,kaizian-zone-group-c" "0xd 967 595 941 473 kaizian-zone-bottom-right,kaizian-zone-group-c"
zones up
is "maximized over a workspace of snapped windows: no group" "" "$(dispatched | grep group)"
clients 0xabc "0xabc 12 78 941 473 kaizian-zone-top-left,kaizian-zone-saved-800x500+400+300" "0xb 967 78 941 990 $R,kaizian-zone-group-b" "0xc 12 595 941 473 kaizian-zone-bottom-left,kaizian-zone-group-c" "0xd 967 595 941 473 kaizian-zone-bottom-right,kaizian-zone-group-c"
zones zone top-left
is "snapped between two groups: they merge into the first by name" \
   'hl.dsp.window.tag({ tag = "+kaizian-zone-group-b", window = "address:0xc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-group-c", window = "address:0xd" })
hl.dsp.window.tag({ tag = "+kaizian-zone-group-b", window = "address:0xd" })
hl.dsp.window.tag({ tag = "+kaizian-zone-group-b", window = "address:0xabc" })' \
   "$(dispatched | grep group | grep -v -- '-kaizian-zone-group-c", window = "address:0xc"')"

echo "== Snap groups: the keys move a shared edge"
G=kaizian-zone-group-abc
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G"
zones resize -100 0
is "Super + minus on the left half: the shared edge goes 100 px left, the right half follows, both keep their place as a box" \
   'hl.dsp.window.resize({ x = 841, y = 990, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 12, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-box-841x990+12+78", window = "address:0xabc" })
hl.dsp.window.resize({ x = 1041, y = 990, relative = false, window = "address:0xb" })
hl.dsp.window.move({ x = 867, y = 78, relative = false, window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-box-1041x990+867+78", window = "address:0xb" })
hl.dsp.global("kaizian:dock.geometry")' "$(dispatched)"
clients 0xb "0xabc 12 78 841 990 $L,$G,kaizian-zone-box-841x990+12+78" "0xb 867 78 1041 990 $R,$G,kaizian-zone-box-1041x990+867+78"
is "a window at its box counts as in its zone" "right abc" "$(zones state | jq -r '"\(.zone) \(.group)"')"
zones resize -100 0
is "Super + minus on the right half: it has no neighbor after it, so its left edge moves right; back on their zones, the boxes go" \
   'hl.dsp.window.resize({ x = 941, y = 990, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-box-841x990+12+78", window = "address:0xabc" })
hl.dsp.window.resize({ x = 941, y = 990, relative = false, window = "address:0xb" })
hl.dsp.window.move({ x = 967, y = 78, relative = false, window = "address:0xb" })
hl.dsp.window.tag({ tag = "-kaizian-zone-box-1041x990+867+78", window = "address:0xb" })' "$(dispatched | grep -vF -e 'move({ x = 12,' -e global)"
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G"
zones resize -900 0
is "no further than leaves the left half 200 px wide" "200 1682" \
   "$(dispatched | sed -n 's/.*resize({ x = \([0-9]*\),.*/\1/p' | tr '\n' ' ' | sed 's/ $//')"
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G"
zones resize 0 -100
is "up and down with no neighbor above or below: Hyprland's own resize" \
   'hl.dsp.window.resize({ x = 0, y = -100, relative = true, window = "address:0xabc" })' "$(dispatched | grep -v global)"
clients 0xabc "0xabc 300 200 800 500"
zones resize 25 0
is "a window in no group: Hyprland's own resize" 'hl.dsp.window.resize({ x = 25, y = 0, relative = true, window = "address:0xabc" })' "$(dispatched)"
Q="kaizian-zone-group-q"
clients 0xa "0xa 12 78 941 473 kaizian-zone-top-left,$Q" "0xb 967 78 941 473 kaizian-zone-top-right,$Q" "0xc 12 595 941 473 kaizian-zone-bottom-left,$Q" "0xd 967 595 941 473 kaizian-zone-bottom-right,$Q"
zones resize 100 0
is "quarters: the edge between the columns runs down the screen, so all four follow" \
   "0xa 1041x473+12+78 0xb 841x473+1067+78 0xc 1041x473+12+595 0xd 841x473+1067+595" \
   "$(dispatched | sed -n 's/.*tag = "+kaizian-zone-box-\([^"]*\)", window = "address:\(0x[0-9a-f]*\)".*/\2 \1/p' | tr '\n' ' ' | sed 's/ $//')"
clients 0xa "0xa 12 78 941 473 kaizian-zone-top-left,$Q" "0xb 967 78 941 473 kaizian-zone-top-right,$Q" "0xc 12 595 941 473 kaizian-zone-bottom-left,$Q" "0xd 967 595 941 473 kaizian-zone-bottom-right"
zones resize 0 400
is "a window that left the group stays put; down, no lower than leaves 150 px" \
   "0xa 941x796+12+78 0xb 941x796+967+78 0xc 941x150+12+918" \
   "$(dispatched | sed -n 's/.*tag = "+kaizian-zone-box-\([^"]*\)", window = "address:\(0x[0-9a-f]*\)".*/\2 \1/p' | tr '\n' ' ' | sed 's/ $//')"

echo "== Snap groups: leaving"
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G"
zones restore
is "restored: the other is a group of one, so its tag goes too" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xb" })
hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xabc" })' "$(dispatched | grep group | sort -u | sort -r)"
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G" "0xc 12 595 941 473 kaizian-zone-bottom-left,$G"
zones restore
is "restored from a group of three: the other two stay a group" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xabc" })' "$(dispatched | grep group)"
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G"
zones maximize
is "maximized: out of the group, and the other with it" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xb" })' "$(dispatched | grep group)"

echo "== Snap groups: a window snapped beside a moved edge fills up to it"
clients 0xabc "0xabc 400 300 800 500" "0xb 1067 78 841 990 $R,kaizian-zone-box-841x990+1067+78"
zones left
is "the left half reaches the right one's edge, 14 px before it" \
   'hl.dsp.window.resize({ x = 1041, y = 990, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-box-1041x990+12+78", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-group-abc", window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-group-abc", window = "address:0xabc" })' "$(dispatched | grep 'resize\|box\|group')"

echo "== Snap groups: the setting"
zones settings set groups false
clients 0xabc "0xabc 400 300 800 500" "0xb 967 78 941 990 $R"
zones left
is "groups off: no group on a snap" "" "$(dispatched | grep group)"
zones settings reset groups
clients 0xabc "0xabc 12 78 941 990 $L,$G" "0xb 967 78 941 990 $R,$G"
ZONES_HIS=session zones settings set groups false
is "turned off in a session: every group tag goes" \
   'hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xabc" })
hl.dsp.window.tag({ tag = "-kaizian-zone-group-abc", window = "address:0xb" })' "$(dispatched)"
zones settings reset groups

echo "== Snap Assist after the keys and a drag"
clients 0xabc "0xabc 400 300 800 500" "0xc 300 200 700 400"
zones left; dispatched >/dev/null
is "Super + Left: the right half is offered the workspace's other windows" \
   '{"address":"0xabc","monitor":"eDP-1","workspace":1,"zones":{"right":{"x":965,"y":46,"width":945,"height":1024}},"remaining":["right"],"placed":["0xabc"]}' \
   "$(shown | sed -n 's/^kaizian-shell org.kaizian.zones assist //p' | jq -c .)"
clients 0xabc "0xabc 12 78 941 990 $L" "0xb 967 595 941 473 kaizian-zone-bottom-right" "0xc 300 200 700 400"
zones up; dispatched >/dev/null
is "then Super + Up, the top-left quarter: the quarters left empty, in order, the bottom-right taken" \
   'top-right bottom-left ["0xabc","0xb"]' "$(shown | sed -n 's/^kaizian-shell org.kaizian.zones assist //p' | jq -r '"\(.remaining | join(" ")) \(.placed | tojson)"')"
clients 0xabc "0xabc 12 78 941 990 $L"
zones right; dispatched >/dev/null
is "no other window here: nothing offered" "" "$(shown)"
clients 0xabc "0xabc 12 78 941 990 $L" "0xc 300 200 700 400 kaizian-minimized-from-1*"
jq -c '.[1].workspace = {id:-98,name:"special:minimized"}' "$T/clients.json" >"$T/c.json" && mv "$T/c.json" "$T/clients.json"
zones right; dispatched >/dev/null
is "a window minimized from here is offered too" "left" "$(shown | sed -n 's/^kaizian-shell org.kaizian.zones assist //p' | jq -r '.remaining | join(" ")')"
clients 0xabc "0xabc 400 300 800 500" "0xc 300 200 700 400"
zones up; dispatched >/dev/null
is "maximized: nothing offered" "" "$(shown)"
zones settings set offer false
clients 0xabc "0xabc 400 300 800 500" "0xc 300 200 700 400"
zones left; dispatched >/dev/null
is "the offer off in the settings: nothing offered" "" "$(shown)"
zones settings reset offer
clients 0xabc "0xabc 400 300 800 500" "0xc 300 200 700 400"
echo "$$ 0xabc" >"$T/run/kaizian-zones-drag"; cursor 1915 600
zones drop; dispatched >/dev/null
is "dropped at the right edge: the left half is offered" "left" "$(shown | sed -n 's/^kaizian-shell org.kaizian.zones assist //p' | jq -r '.remaining | join(" ")')"
cursor 960 540
clients 0xabc "0xabc 400 300 800 500" "0xc 300 200 700 400"
zones zone left; dispatched >/dev/null
is "the picker's zone command offers nothing itself (the picker starts its own)" "" "$(shown)"
if command -v node >/dev/null; then
  is "the layouts' zones are the picker's" "$(python3 -c 'import re,sys,ast; s=open(sys.argv[1]).read(); m=re.search(r"^LAYOUT_SLOTS = (\{.*?^\})", s, re.S|re.M); d=ast.literal_eval(m.group(1)); print(";".join(k+":"+",".join(v) for k,v in d.items()))' "$REPO/bin/kaizian-zones")" \
     "$(node -e 'const fs=require("fs"); const src=fs.readFileSync(process.argv[1],"utf8").replace(".pragma library",""); const m={}; new Function("exports", src+"; exports.LAYOUTS=LAYOUTS;")(m); console.log(m.LAYOUTS.map(l=>l.id+":"+l.slots.join(",")).join(";"))' "$REPO/plugins/org.kaizian.zones/ZonesModel.js")"
fi
echo "== Making room: the layout steps up"
# room_moves on its own: the windows already snapped ({address: zone}) and the corner a window
# is snapped to; out, the moves, as address:zone sorted, or "-" for none.
room() {
  python3 - "$REPO/bin/kaizian-zones" "$@" <<'PY'
import ast, json, re, sys
source = open(sys.argv[1]).read()
source = source[source.index("<<'PY'\n") + 7:source.rindex("\nPY")]
tree = ast.parse(source)
names = {"ZONES", "QUARTERS", "HALF_QUARTERS"}
keep = [n for n in tree.body if (isinstance(n, ast.FunctionDef) and n.name in ("zones_overlap", "room_moves"))
        or (isinstance(n, ast.Assign) and any(getattr(t, "id", "") in names for t in n.targets))]
env = {}
exec(compile(ast.Module(body=keep, type_ignores=[]), "kaizian-zones", "exec"), env)
placed = dict(item.split("=") for item in sys.argv[3:])
moves = env["room_moves"](sys.argv[2], placed)
print(" ".join(f"{a}:{z}" for a, z in sorted(moves.items())) or "-")
PY
}
is "halves, a third to the top-right: the right half's window takes the bottom-right (one and two)" "b:bottom-right" "$(room top-right a=left b=right)"
is "to the bottom-right: the right half's window takes the top-right" "b:top-right" "$(room bottom-right a=left b=right)"
is "to the top-left: the left side stacks, the big zone on the right" "a:bottom-left" "$(room top-left a=left b=right)"
is "top and bottom halves, to the bottom-left: the bottom splits" "b:bottom-right" "$(room bottom-left a=top b=bottom)"
is "one and two, a fourth to a corner of the big zone: quarters" "a:top-left" "$(room bottom-left a=left b=top-right c=bottom-right)"
is "one and two, a fourth to a stacked quarter: that window moves across beside it, the big one takes the rest" \
   "a:bottom-left b:top-left" "$(room top-right a=left b=top-right c=bottom-right)"
is "mirrored (the big zone on the right), a fourth to the bottom-left quarter: across to the bottom-right, the big one to the top-right" "a:top-right c:bottom-right" "$(room bottom-left a=right b=top-left c=bottom-left)"
is "a quarter's window with a free quarter in its column moves there" "b:bottom-right" "$(room top-right a=left b=top-right)"
is "or in its row when the column is full" "b:top-left" "$(room top-right b=top-right c=bottom-right)"
is "quarters full, a fifth: nothing moves" "-" "$(room top-left a=top-left b=top-right c=bottom-left d=bottom-right)"
is "a free corner: nothing moves" "-" "$(room top-right a=left)"
is "a half or maximize: nothing moves" "- -" "$(room left a=left b=right) $(room max a=left b=right)"
is "among thirds, or over a maximized window: nothing moves" "- -" "$(room top-left a=left-third b=center-third) $(room top-left a=max)"
is "windows that already overlap: nothing moves" "-" "$(room top-right a=left b=right c=bottom-right)"

# Through the keys and a drop. Content boxes as above: halves 941x990 at x 12 and 967, y 78;
# quarters 941x473, the bottom row at y 595.
Lg="kaizian-zone-left,kaizian-zone-saved-600x400+100+100,$G"
Rg="kaizian-zone-right,kaizian-zone-saved-700x400+300+200,$G"
clients 0xabc "0xa 12 78 941 990 $Lg" "0xb 967 78 941 990 $Rg" "0xabc 967 78 941 990 kaizian-zone-right,kaizian-zone-saved-800x500+400+300"
zones up
is "halves, a third snapped right then Super + Up: the right half's window moves down to the bottom-right first, keeping its group and saved size" \
   'hl.dsp.window.resize({ x = 941, y = 473, relative = false, window = "address:0xb" })
hl.dsp.window.move({ x = 967, y = 595, relative = false, window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-bottom-right", window = "address:0xb" })
hl.dsp.window.tag({ tag = "+kaizian-zone-group-abc", window = "address:0xb" })
hl.dsp.window.resize({ x = 941, y = 473, relative = false, window = "address:0xabc" })
hl.dsp.window.move({ x = 967, y = 78, relative = false, window = "address:0xabc" })
hl.dsp.window.tag({ tag = "+kaizian-zone-top-right", window = "address:0xabc" })' \
   "$(dispatched | tee "$T/room.log" | grep -v 'tag = "-\|global\|group-abc", window = "address:0xa"\|group-abc", window = "address:0xabc"')"
is "and its saved size stays, its old zone goes" 'hl.dsp.window.tag({ tag = "-kaizian-zone-right", window = "address:0xb" })' \
   "$(grep 'tag = "-' "$T/room.log" | grep 'address:0xb"' | grep -v group)"
clients 0xabc "0xa 12 78 941 990 $Lg" "0xb 967 78 941 990 $Rg" "0xabc 400 300 800 500"
echo "$$ 0xabc" >"$T/run/kaizian-zones-drag"; cursor 5 1000
zones drop
is "dropped in the bottom-left corner: the left half's window takes the top-left" \
   "0xa top-left 941x473+12+78; 0xabc bottom-left 941x473+12+595" \
   "$(dispatched | python3 -c '
import re, sys
out, size = {}, {}
for line in sys.stdin:
    m = re.search(r"resize\(\{ x = (\d+), y = (\d+).*address:(0x\w+)", line) or re.search(r"move\(\{ x = (\d+), y = (\d+).*address:(0x\w+)", line)
    t = re.search(r"tag = \"\+kaizian-zone-((?:top|bottom)-(?:left|right))\".*address:(0x\w+)", line)
    if t: out[t.group(2)] = t.group(1)
    elif m and "resize" in line: size[m.group(3)] = f"{m.group(1)}x{m.group(2)}"
    elif m: size[m.group(3)] += f"+{m.group(1)}+{m.group(2)}"
print("; ".join(f"{a} {out[a]} {size[a]}" for a in sorted(out)))')"
cursor 960 540
Q3="kaizian-zone-group-q"
clients 0xabc "0xa 12 78 941 990 kaizian-zone-left,$Q3" "0xb 967 78 941 473 kaizian-zone-top-right,$Q3" "0xc 967 595 941 473 kaizian-zone-bottom-right,$Q3" "0xabc 967 78 941 990 kaizian-zone-right"
zones up
is "one and two, a fourth snapped right then up: the top-right's window moves across to the top-left, the big one to the bottom-left (quarters)" \
   "0xa bottom-left; 0xabc top-right; 0xb top-left" \
   "$(dispatched | sed -n 's/.*tag = "+kaizian-zone-\(\(top\|bottom\)-\(left\|right\)\)", window = "address:\(0x[0-9a-f]*\)".*/\4 \1/p' | LC_ALL=C sort | paste -sd';' | sed 's/;/; /g')"
clients 0xabc "0xa 12 78 941 990 $Lg" "0xb 967 78 941 990 $Rg" "0xabc 967 78 941 990 kaizian-zone-right"
zones zone top-right
is "the picker's zone command makes no room (a layout picked is the layout)" "" "$(dispatched | grep 'address:0xb' | grep -v tag)"
zones settings set reflow false
clients 0xabc "0xa 12 78 941 990 $Lg" "0xb 967 78 941 990 $Rg" "0xabc 967 78 941 990 kaizian-zone-right"
zones up
is "making room off in the settings: the others stay" "" "$(dispatched | grep 'address:0xb' | grep -v tag)"
zones settings reset reflow
clients 0xabc "0xa 12 78 941 990 $Lg" "0xb 967 595 941 473 kaizian-zone-bottom-right,$G" "0xabc 967 78 941 473 kaizian-zone-top-right,kaizian-zone-saved-800x500+400+300,$G"
zones restore
is "a window leaving one and two: the others stay where they are (no step back down)" "" "$(dispatched | grep -v 'address:0xabc' | grep -v -e 'tag = "-kaizian-zone-group' -e global)"
echo
echo "== Migration 0005: the title bar file in existing homes"
m=$T/m; mkdir -p "$m/skel/.config/hypr" "$m/home/.config/hypr"
cp "$REPO/files/defaults/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/"
migrate() { (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" HYPRLAND_INSTANCE_SIGNATURE='' bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/0005.sh | bash' 2>&1); }
git -C "$REPO" show dc3b7a4:files/defaults/hypr/kaizian-titlebars.lua >"$m/home/.config/hypr/kaizian-titlebars.lua"
migrate >/dev/null
is "a copy Kaizian shipped is replaced" "same" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" && echo same)"
echo '-- mine' >>"$m/home/.config/hypr/kaizian-titlebars.lua"
out=$(migrate)
is "a copy the account changed is left, with a note" "left: kaizian-zones toggle-maximize" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" || printf 'left: %s' "$(grep -o 'kaizian-zones toggle-maximize' <<<"$out")")"
rm "$m/home/.config/hypr/kaizian-titlebars.lua"; migrate >/dev/null
is "a missing copy is installed" "same" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" && echo same)"

echo "== Migration 0016: the title bar file with the maximize button's hover"
migrate16() { (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" HYPRLAND_INSTANCE_SIGNATURE='' bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/0016.sh | bash' 2>&1); }
cp "$REPO/files/defaults/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/"
git -C "$REPO" show 4214b16:files/defaults/hypr/kaizian-titlebars.lua >"$m/home/.config/hypr/kaizian-titlebars.lua"
migrate16 >/dev/null
is "the copy migration 0014 left is replaced" "kaizian-zones hover" "$(grep -o '"kaizian-zones hover"' "$m/home/.config/hypr/kaizian-titlebars.lua" | tr -d '"')"
echo '-- mine' >>"$m/home/.config/hypr/kaizian-titlebars.lua"
is "a copy the account changed is left, with a note" "left as it is" "$(migrate16 | grep -o 'left as it is')"

echo "== Migration 0019: the title bar file with the restore icon"
migrate19() { (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" HYPRLAND_INSTANCE_SIGNATURE='' bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/0019.sh | bash' 2>&1); }
git -C "$REPO" show a510c2a:files/defaults/hypr/kaizian-titlebars.lua >"$m/home/.config/hypr/kaizian-titlebars.lua"
migrate19 >/dev/null
is "the copy migration 0016 left is replaced" "icon_maximized" "$(grep -o 'icon_maximized' "$m/home/.config/hypr/kaizian-titlebars.lua" | head -1)"
is "and is now the one new accounts get" "same" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" && echo same)"
echo '-- mine' >>"$m/home/.config/hypr/kaizian-titlebars.lua"
is "a copy the account changed is left, with a note" "left as it is" "$(migrate19 | grep -o 'left as it is')"
# Every version of the file Kaizian shipped (from git history), as an account's copy, through
# 0015, 0016, 0019 and 0021 (which renames the generated file the copy's note names) in order:
# each ends as the new file, with circles in the theme's tones, the hover on maximize and the
# restore icon. Skipped in a clone without the history.
if [[ $(git -C "$REPO" rev-parse --is-shallow-repository 2>/dev/null) == false ]]; then
  mkdir -p "$m/kaizian-path/settings/bin"; touch "$m/kaizian-path/settings/bin/settings-helper"
  chain() { local n; for n in 0015 0016 0019 0021; do (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" KAIZIAN_PATH="$m/kaizian-path" HYPRLAND_INSTANCE_SIGNATURE='' bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/'"$n"'.sh | bash' >/dev/null 2>&1); done; }
  versions=0 ended=0
  for c in $(git -C "$REPO" log --format=%h -- files/defaults/hypr/kaizian-titlebars.lua); do
    git -C "$REPO" show "$c:files/defaults/hypr/kaizian-titlebars.lua" >"$m/home/.config/hypr/kaizian-titlebars.lua" 2>/dev/null || continue
    versions=$((versions + 1)); chain
    f=$m/home/.config/hypr/kaizian-titlebars.lua
    cmp -s "$f" "$m/skel/.config/hypr/kaizian-titlebars.lua" && grep -q 'options.circles ~= "classic"' "$f" && grep -q '"kaizian-zones hover"' "$f" && grep -q 'icon_maximized' "$f" && ended=$((ended + 1))
  done
  is "0015, 0016, 0019 then 0021 bring every shipped copy to the new file, with all three changes" "$versions" "$ended"
fi

echo "== default/hypr/zones.lua"
if command -v lua >/dev/null; then
  zones_lua() { cd "$REPO/base" && XDG_CONFIG_HOME="$T/config" lua -E - <<'LUA'
package.path = "./?.lua;" .. package.path
local binds, unbinds, fns, handlers, ran = {}, {}, {}, {}, {}
local active = nil
hl = setmetatable({
  bind = function(keys, fn, opts) fns[keys] = fn; binds[#binds + 1] = keys .. " = " .. (opts and opts.description or "?") .. " -> " .. (type(fn) == "string" and fn or tostring(o.bind_commands[fn])) end,
  unbind = function(keys) unbinds[#unbinds + 1] = keys end,
  exec_cmd = function(cmd) ran[#ran + 1] = "exec " .. cmd end,
  dispatch = function(d) ran[#ran + 1] = "dispatch " .. tostring(d) end,
  get_active_window = function() return active end,
  on = function(name, fn) handlers[name] = fn end,
}, { __index = function() return setmetatable({}, { __index = function() return function() return {} end end }) end })
hl.dsp = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __call = function() return k end, __index = function(_, k2) return function() return k .. "." .. k2 end end }) end })
package.loaded["default.hypr.helpers"] = true
o = { bind_commands = {}, bind_expressions = {} }
function o.bind(keys, description, dispatcher, options)
  local opts = options or {}
  opts.description = description
  hl.bind(keys, dispatcher, opts)
end
function o.rebind(keys, description, dispatcher, options) hl.unbind(keys); o.bind(keys, description, dispatcher, options) end
dofile("default/hypr/zones.lua")
if os.getenv("RUN") then
  -- The resize key and the group hooks, for a window on a floating workspace.
  o.workspace_floats = function() return true end
  local function W(tags, fullscreen) return { address = "0xa", floating = true, fullscreen = fullscreen or 0, workspace = { id = 1 }, tags = tags } end
  active = W({ "kaizian-zone-left", "kaizian-zone-group-a*" }); fns["SUPER + code:20"]()
  active = W({ "kaizian-zone-left" }); fns["SUPER + code:20"]()
  active = nil; fns["SUPER + SHIFT + code:21"]()
  handlers["window.fullscreen"](W({ "kaizian-zone-group-a" }, 1))
  handlers["window.fullscreen"](W({ "kaizian-zone-group-a" }, 0))
  handlers["window.move_to_workspace"](W({ "kaizian-zone-group-a", "kaizian-zone-left" }), { id = 2 })
  for _, r in ipairs(ran) do print(r) end
  return
end
print(#unbinds .. " unbound; " .. #binds .. " bound")
for _, b in ipairs(binds) do print(b) end
LUA
}
  out=$(zones_lua)
  is "zones.lua rebinds the six keys to the kaizian-zones commands and the twelve resize keys, and binds Super + Z" \
     '18 unbound; 19 bound
SUPER + LEFT = Focus left; on a floating workspace, snap the window left -> kaizian-zones left
SUPER + RIGHT = Focus right; on a floating workspace, snap the window right -> kaizian-zones right
SUPER + UP = Focus up; on a floating workspace, maximize the window -> kaizian-zones up
SUPER + DOWN = Focus down; on a floating workspace, restore the window, then minimize it -> kaizian-zones down
SUPER + SHIFT + LEFT = Swap window left; on a floating workspace, move it to the left monitor -> kaizian-zones monitor l
SUPER + SHIFT + RIGHT = Swap window right; on a floating workspace, move it to the right monitor -> kaizian-zones monitor r
SUPER + code:20 = Expand window left; in a snap group, its shared edge with the neighbors -> kaizian-zones resize -100 0
SUPER + code:21 = Shrink window left; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 100 0
SUPER + SHIFT + code:20 = Shrink window up; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 0 -100
SUPER + SHIFT + code:21 = Expand window down; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 0 100
SUPER + ALT + code:20 = Expand window left a little; in a snap group, its shared edge with the neighbors -> kaizian-zones resize -25 0
SUPER + ALT + code:21 = Shrink window left a little; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 25 0
SUPER + SHIFT + ALT + code:20 = Shrink window up a little; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 0 -25
SUPER + SHIFT + ALT + code:21 = Expand window down a little; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 0 25
SUPER + CTRL + code:20 = Expand window left a lot; in a snap group, its shared edge with the neighbors -> kaizian-zones resize -300 0
SUPER + CTRL + code:21 = Shrink window left a lot; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 300 0
SUPER + CTRL + SHIFT + code:20 = Shrink window up a lot; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 0 -300
SUPER + CTRL + SHIFT + code:21 = Expand window down a lot; in a snap group, its shared edge with the neighbors -> kaizian-zones resize 0 300
SUPER + Z = Zone layouts for the window -> kaizian-zones pick' "$out"
  is "a resize key: kaizian-zones for a window in a snap group, Hyprland's resize otherwise; maximize and another workspace end the group" \
     'exec kaizian-zones resize -100 0
dispatch window.resize
dispatch window.resize
dispatch window.tag
dispatch window.tag' "$(RUN=1 zones_lua)"
  zones settings set keys off
  is "with the keys off in the settings, Super + Z alone; the arrows stay tiling's" \
     '0 unbound; 1 bound
SUPER + Z = Zone layouts for the window -> kaizian-zones pick' "$(zones_lua)"
  zones settings reset
else
  echo "skip  zones.lua (no lua)"
fi

echo "== default/hypr/workspace-modes.lua: leaving Floating"
if command -v lua >/dev/null; then
  out=$(cd "$REPO/base" && lua -E - <<'LUA'
package.path = "./?.lua;" .. package.path
local log = {}
local function rec(name) return function(args) return { name = name, args = args } end end
hl = setmetatable({
  dispatch = function(d) log[#log + 1] = d end,
  on = function() end, timer = function() end, config = function() end,
  workspace_rule = function() end, window_rule = function() end, layer_rule = function() end,
}, { __index = function() return function() return {} end end })
hl.dsp = { window = { tag = rec("tag"), float = rec("float"), move = rec("move"), resize = rec("resize"), fullscreen = rec("fullscreen") } }
package.loaded["default.hypr.helpers"] = true
o = {}
function o.has_tag(window, name) for _, t in ipairs(window.tags or {}) do if t == name or t == name .. "*" then return true end end return false end
local function W(addr, tags) return { address = addr, floating = true, pinned = false, fullscreen = 0, tags = tags, workspace = { id = 8 }, at = { x = 0, y = 0 }, size = { x = 100, y = 100 } } end
local wins = {
  W("mode-floated", { "kaizian-floating-workspace", "kaizian-mode-floated" }),
  W("snapped-own-float", { "kaizian-floating-workspace", "kaizian-zone-left", "kaizian-zone-saved-875x600+5+5" }),
  W("own-float", { "kaizian-floating-workspace" }),
  W("snapped-on-tiled", { "kaizian-zone-right" }),
}
hl.get_windows = function(q) local out = {} for _, w in ipairs(wins) do if not (q and q.tag) or o.has_tag(w, q.tag) then out[#out + 1] = w end end return out end
hl.get_workspace_windows = function() return wins end
dofile("default/hypr/workspace-modes.lua")
o.workspace_mode({ workspace = "8", mode = "dwindle" })
local tiled, untagged = {}, {}
for _, d in ipairs(log) do
  if d.name == "float" and d.args.action == "off" then tiled[#tiled + 1] = d.args.window.address end
  if d.name == "tag" and d.args.tag:find("^%-kaizian%-zone%-") then untagged[#untagged + 1] = d.args.window.address .. " " .. d.args.tag end
end
print("tiled: " .. table.concat(tiled, " "))
print("zone dropped: " .. table.concat(untagged, " "))
LUA
)
  is "leaving Floating tiles the mode's windows and snapped ones, not others; a snap's zone goes, its saved size stays" \
     'tiled: mode-floated snapped-own-float
zone dropped: snapped-own-float -kaizian-zone-left' "$out"
else
  echo "skip  workspace-modes.lua (no lua)"
fi

echo
echo "zones: $((count - fails))/$count passed"
exit $((fails > 0))
