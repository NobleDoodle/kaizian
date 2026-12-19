#!/usr/bin/env bash
# tests/zones.sh: kaizian-zones against a stand-in hyprctl, so nothing on this machine moves.
# The stand-in serves the monitors, clients and options the test writes, and records every
# dispatch; each check reads the geometry back from that record. Also loads default/hypr/zones.lua
# under a stub hl to check what it binds.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d) || exit 1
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
  *) exit 1 ;;
esac
STUB
chmod +x "$T/bin/hyprctl"
printf '#!/bin/bash\nprintf "%%s\\n" "kaizian-window $*" >>"%s/dispatch.log"\n' "$T" >"$T/bin/kaizian-window"
printf '#!/bin/bash\n[[ $1 == -q ]] && shift\nprintf "%%s\\n" "kaizian-shell $*" >>"%s/shell.log"\n' "$T" >"$T/bin/kaizian-shell"
printf '#!/bin/bash\nprintf "%%s\\n" "notify $*" >>"%s/shell.log"\n' "$T" >"$T/bin/kaizian-notification-send"
chmod +x "$T/bin/kaizian-window" "$T/bin/kaizian-shell" "$T/bin/kaizian-notification-send"
echo '{"x":960,"y":540}' >"$T/cursor.json"

zones() { PATH="$T/bin:/usr/bin:/bin" XDG_STATE_HOME="$T/state" XDG_RUNTIME_DIR="$T/run" "$REPO/bin/kaizian-zones" "$@"; }
mkdir -p "$T/run"
shown() { cat "$T/shell.log" 2>/dev/null; : >"$T/shell.log"; }
cursor() { echo "{\"x\":$1,\"y\":$2}" >"$T/cursor.json"; }
# Workspace 1 is in Floating mode, as Super + L leaves it; 3 is not.
mkdir -p "$T/state/kaizian/workspace-layouts"
echo 'o.workspace_mode({ workspace = "1", mode = "floating" })' >"$T/state/kaizian/workspace-layouts/1.lua"
dispatched() { cat "$T/dispatch.log" 2>/dev/null; : >"$T/dispatch.log"; }

# One 1920x1080 monitor with a 36 px bar on top; tiling's gaps and border; a 30 px title bar.
monitors_single() {
  echo '[{"id":0,"name":"eDP-1","x":0,"y":0,"width":1920,"height":1080,"scale":1.0,"transform":0,"reserved":[0,36,0,0],"focused":true}]' >"$T/monitors.json"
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
  jq -nc --argjson x "$x" --argjson y "$y" --argjson w "$w" --argjson h "$h" --argjson tags "$tags" --argjson fl "${FLOATING:-true}" --argjson mon "${MONITOR:-0}" --argjson ws "${WORKSPACE:-1}" \
    '{address:"0xabc",at:[$x,$y],size:[$w,$h],floating:$fl,fullscreen:0,monitor:$mon,workspace:{id:$ws,name:($ws|tostring)},tags:$tags,pinned:false}' >"$T/active.json"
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
sleep 0.3; cursor 3 500; sleep 0.3; cursor 1916 900; sleep 0.3; cursor 900 540; sleep 0.3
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

echo "== The picker"
window 400 300 800 500
zones pick
is "pick opens the picker for the window" 'kaizian-shell org.kaizian.zones pick {"address": "0xabc"}' "$(shown)"
WORKSPACE=3 window 400 300 800 500
zones pick
is "on a workspace that is not floating it says so instead" "notify" "$(shown | cut -d' ' -f1)"
if command -v node >/dev/null; then
  js=$(node -e 'import("'"$REPO"'/plugins/org.kaizian.zones/ZonesModel.js").catch(()=>null); const fs=require("fs"); const src=fs.readFileSync("'"$REPO"'/plugins/org.kaizian.zones/ZonesModel.js","utf8").replace(".pragma library",""); const m={}; new Function("exports", src+"; exports.ZONES=ZONES; exports.LAYOUTS=LAYOUTS;")(m); console.log(Object.keys(m.ZONES).sort().join(" ")); console.log([...new Set(m.LAYOUTS.flatMap(l=>l.slots))].every(z=>m.ZONES[z]) ? "slots ok" : "slot missing")')
  is "the picker's zones are the CLI's zones" "$(zones zones | jq -r '.zones | keys | sort | join(" ")')
slots ok" "$js"
else
  echo "skip  ZonesModel.js (no node)"
fi

echo "== Migration 0005: the title bar file in existing homes"
m=$T/m; mkdir -p "$m/skel/.config/hypr" "$m/home/.config/hypr"
cp "$REPO/files/defaults/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/"
migrate() { (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" HYPRLAND_INSTANCE_SIGNATURE= bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/0005.sh | bash' 2>&1); }
git -C "$REPO" show dc3b7a4:files/defaults/hypr/kaizian-titlebars.lua >"$m/home/.config/hypr/kaizian-titlebars.lua"
migrate >/dev/null
is "a copy Kaizian shipped is replaced" "same" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" && echo same)"
echo '-- mine' >>"$m/home/.config/hypr/kaizian-titlebars.lua"
out=$(migrate)
is "a copy the account changed is left, with a note" "left: kaizian-zones toggle-maximize" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" || printf 'left: %s' "$(grep -o 'kaizian-zones toggle-maximize' <<<"$out")")"
rm "$m/home/.config/hypr/kaizian-titlebars.lua"; migrate >/dev/null
is "a missing copy is installed" "same" "$(cmp -s "$m/home/.config/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/kaizian-titlebars.lua" && echo same)"

echo "== default/hypr/zones.lua"
if command -v lua >/dev/null; then
  out=$(cd "$REPO/base" && lua -E - <<'LUA'
package.path = "./?.lua;" .. package.path
local binds, unbinds = {}, {}
hl = setmetatable({
  bind = function(keys, fn, opts) binds[#binds + 1] = keys .. " = " .. (opts and opts.description or "?") .. " -> " .. (type(fn) == "string" and fn or tostring(o.bind_commands[fn])) end,
  unbind = function(keys) unbinds[#unbinds + 1] = keys end,
  exec_cmd = function() end,
  dispatch = function() end,
  get_active_window = function() return nil end,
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
print(#unbinds .. " unbound; " .. #binds .. " bound")
for _, b in ipairs(binds) do print(b) end
LUA
)
  is "zones.lua rebinds the six keys to the kaizian-zones commands, and binds Super + Z" \
     '6 unbound; 7 bound
SUPER + LEFT = Focus left; on a floating workspace, snap the window left -> kaizian-zones left
SUPER + RIGHT = Focus right; on a floating workspace, snap the window right -> kaizian-zones right
SUPER + UP = Focus up; on a floating workspace, maximize the window -> kaizian-zones up
SUPER + DOWN = Focus down; on a floating workspace, restore the window, then minimize it -> kaizian-zones down
SUPER + SHIFT + LEFT = Swap window left; on a floating workspace, move it to the left monitor -> kaizian-zones monitor l
SUPER + SHIFT + RIGHT = Swap window right; on a floating workspace, move it to the right monitor -> kaizian-zones monitor r
SUPER + Z = Zone layouts for the window -> kaizian-zones pick' "$out"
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
