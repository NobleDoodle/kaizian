#!/usr/bin/env bash
# One window mode for every workspace at once (Welcome's window behavior, a saved layout
# loaded): `kaizian-hyprland-workspace-layout-default --all <mode>` on a scratch state folder
# with Hyprland stubbed, then o.workspace_mode_all in base/default/hypr/workspace-modes.lua
# run outside Hyprland with hl stubbed. Touches nothing of the running desktop. Exits 1 on a
# finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0 count=0
is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; failures=$((failures + 1)); fi
}
T=$(mktemp -d) || exit 1
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT

echo "== The command"
mkdir -p "$T/bin"
# hyprctl: eval prints what $T/eval-says says ("ok" unless a test changes it) and is logged;
# hyprbars is loaded unless $T/no-hyprbars exists; two busy workspaces for the default alone.
cat >"$T/bin/hyprctl" <<STUB
#!/bin/bash
case \$1 in
  eval) echo "\$2" >>"$T/evals"; cat "$T/eval-says" 2>/dev/null || echo ok ;;
  plugin) [[ -e "$T/no-hyprbars" ]] && echo '[]' || echo '[{"name":"hyprbars"}]' ;;
  workspaces) echo '[{"id":2,"windows":1,"tiledLayout":"dwindle"},{"id":3,"windows":1,"tiledLayout":"scrolling"}]' ;;
  clients) echo '[]' ;;
  activeworkspace) echo '{"id":2,"tiledLayout":"dwindle"}' ;;
  getoption) echo '{"str":"dwindle"}' ;;
esac
STUB
printf '#!/bin/sh\necho reload >>"%s/reloads"\n' "$T" >"$T/bin/kaizian-restart-hyprctl"
printf '#!/bin/sh\necho "$*" >>"%s/shell"\n' "$T" >"$T/bin/kaizian-shell"
printf '#!/bin/sh\necho 7\n' >"$T/bin/kaizian-notification-send"
printf '#!/bin/sh\necho "$1"\n' >"$T/bin/kaizian-i18n"
# The menu's question: what it was asked goes to $T/asked, one argument a line; it answers
# with $T/answer, or is dismissed (exit 1) when there is none.
cat >"$T/bin/kaizian-menu-select" <<STUB
#!/bin/bash
printf '%s\n' "\$@" >"$T/asked"
[[ -f "$T/answer" ]] || exit 1
cat "$T/answer"
STUB
ln -s "$REPO/base/bin/kaizian-hyprland-workspace-layout-current" "$REPO/base/bin/kaizian-hyprland-workspace-layout-default" "$T/bin/"
chmod +x "$T/bin"/*
export PATH=$T/bin:/usr/bin:/bin XDG_STATE_HOME=$T/state HOME=$T/home
modes=$T/state/kaizian/workspace-layouts
cmd=$REPO/base/bin/kaizian-hyprland-workspace-layout-default
# A desktop in mixed modes: a tiled default, 2 floating, 3 scrolling, 5 (closed) tiled.
mixed() {
  rm -rf "$modes" "$T/evals" "$T/reloads" "$T/shell" "$T/eval-says" "$T/no-hyprbars" "$T/asked" "$T/answer"
  mkdir -p "$modes"
  echo 'o.workspace_mode({ default = "dwindle" })' >"$modes/default.lua"
  echo 'o.workspace_mode({ workspace = "2", mode = "floating" })' >"$modes/2.lua"
  echo 'o.workspace_mode({ workspace = "3", mode = "scrolling" })' >"$modes/3.lua"
  echo 'o.workspace_mode({ workspace = "5", mode = "dwindle" })' >"$modes/5.lua"
}
files() { (cd "$modes" && ls | paste -sd' '); }

mixed
bash "$cmd" --all floating; rc=$?
is "--all exits 0" 0 "$rc"
is "the default is the mode" 'o.workspace_mode({ default = "floating" })' "$(cat "$modes/default.lua")"
is "no workspace keeps a mode of its own" "default.lua" "$(files)"
is "applied live, in one eval" 'o.workspace_mode_all("floating")' "$(cat "$T/evals")"
is "without a reload" "" "$(cat "$T/reloads" 2>/dev/null)"
is "the bar's widget reads again" "-q kaizian.workspace-layout refresh" "$(cat "$T/shell")"
is "and it reads back" floating "$(bash "$cmd")"
for ws in 2 3 5 9; do
  is "workspace $ws reads as floating" floating "$(kaizian-hyprland-workspace-layout-current "$ws")"
done

mixed
bash "$cmd" scrolling --all
is "the flag after the mode" 'o.workspace_mode_all("scrolling")' "$(cat "$T/evals")"
is "every workspace follows it" "default.lua" "$(files)"

mixed
echo 'error: attempt to call a nil value' >"$T/eval-says"
bash "$cmd" --all dwindle; rc=$?
is "a config that cannot apply it live is reloaded" "0 reload" "$rc $(cat "$T/reloads" 2>/dev/null)"
is "with the files already saying it" "default.lua dwindle" "$(files) $(bash "$cmd")"

mixed
touch "$T/no-hyprbars"
bash "$cmd" --all floating
is "floating without the titlebar plugin loaded reloads, as Super + L does" reload "$(cat "$T/reloads" 2>/dev/null)"

for bad in "--all" "--all sideways" "--all --all" "sideways --all" "--ask --all floating" "--others" "floating dwindle"; do
  mixed
  # shellcheck disable=SC2086 # the words are the arguments
  bash "$cmd" $bad 2>/dev/null; rc=$?
  is "'$bad' is refused, nothing changed" "1 2.lua 3.lua 5.lua default.lua" "$rc $(files)"
done

mixed
bash "$cmd" floating
is "without --all, busy workspaces keep their modes" "2.lua 3.lua default.lua" "$(files)"
is "and nothing is evaluated" "" "$(cat "$T/evals" 2>/dev/null)"

echo "== Asking first (the System Menu, Settings)"
mixed
is "--others: the busy workspaces with another layout" "3" "$(bash "$cmd" --others floating)"
is "for tiling, both" "2 3" "$(bash "$cmd" dwindle --others | paste -sd' ')"
is "and nothing changed" "2.lua 3.lua 5.lua default.lua|" "$(files)|$(cat "$T/evals" "$T/reloads" 2>/dev/null)"

mixed
printf 'Every workspace\tWorkspaces with another layout switch now\n' >"$T/answer"
bash "$cmd" --ask floating
is "--ask, the question" "Floating on every workspace?" "$(head -n1 "$T/asked")"
is "its two answers, every workspace first" "Every workspace|Keep workspaces as they are" \
  "$(sed -n '2,3p' "$T/asked" | cut -f2 | paste -sd'|')"
is "answered every workspace: all of them, live" "default.lua o.workspace_mode_all(\"floating\")" "$(files) $(cat "$T/evals")"

mixed
printf 'Keep workspaces as they are\tOnly empty and new workspaces follow it\n' >"$T/answer"
bash "$cmd" --ask floating
is "answered keep: the default alone, busy workspaces keep theirs" \
  "2.lua 3.lua default.lua floating reload|" "$(files) $(bash "$cmd") $(cat "$T/reloads")|$(cat "$T/evals" 2>/dev/null)"

mixed
bash "$cmd" --ask dwindle
is "dismissed: the same as keep" "2.lua 3.lua default.lua dwindle|" "$(files) $(bash "$cmd")|$(cat "$T/evals" 2>/dev/null)"

mixed
rm "$modes/2.lua" "$modes/3.lua"
bash "$cmd" --ask dwindle
is "nothing to keep: no question, every workspace" "no question default.lua o.workspace_mode_all(\"dwindle\")" \
  "$([[ -e $T/asked ]] && echo asked || echo no question) $(files) $(cat "$T/evals")"

echo "== The Lua"
LUA=$(command -v lua lua5.4 lua5.5 luajit | head -n1)
if [[ -z $LUA ]]; then
  echo "skip  no lua"
else
  out=$(cd "$REPO/base" && HOME=$T/home XDG_STATE_HOME=$T/state "$LUA" - <<'LUA'
package.path = "./?.lua;" .. package.path
package.preload["default.hypr.helpers"] = function()
  function o.has_tag(window, name)
    for _, tag in ipairs(window.tags or {}) do
      if tag == name or tag == name .. "*" then return true end
    end
    return false
  end
  function o.window() end
end
o = {}
local monitor = { x = 0, y = 0, width = 1920, height = 1080, scale = 1, reserved = { top = 30 } }
local function win(address, ws, floating, tags)
  return { address = address, workspace = { id = ws }, floating = floating, fullscreen = 0, tags = tags or {},
    at = { x = 100, y = 100 }, size = { x = 600, y = 400 }, monitor = monitor }
end
-- 1: one tiled window; 2 (floating): one the mode floated, one floating on its own; 3: tiled,
-- on the other monitor. Workspace 4 was given scrolling and is closed now.
local windows = {
  win("a", 1, false), win("b", 2, true, { "kaizian-mode-floated", "kaizian-floating-workspace" }),
  win("c", 2, true, { "kaizian-floating-workspace" }), win("d", 3, false),
}
local rules, layout, open_rules, raised, active = {}, nil, {}, {}, nil
local function has(window, tag)
  for _, t in ipairs(window.tags) do if t == tag then return true end end
end
hl = {
  dsp = { window = {
    float = function(a) return function() a.window.floating = a.action == "on" end end,
    tag = function(a) return function()
      local sign, name = a.tag:sub(1, 1), a.tag:sub(2)
      local kept = {}
      for _, t in ipairs(a.window.tags) do if t ~= name then kept[#kept + 1] = t end end
      if sign == "+" then kept[#kept + 1] = name end
      a.window.tags = kept
    end end,
    resize = function() return function() end end, move = function() return function() end end,
    center = function() return function() end end, fullscreen = function() return function() end end,
    alter_zorder = function(a) return function() raised[#raised + 1] = a.window.address .. ":" .. a.mode end end,
  } },
  dispatch = function(f) f() end,
  get_windows = function(q)
    if not q then return windows end
    local r = {}
    for _, w in ipairs(windows) do if has(w, q.tag) then r[#r + 1] = w end end
    return r
  end,
  get_workspace_windows = function(id)
    local r = {}
    for _, w in ipairs(windows) do if tostring(w.workspace.id) == id then r[#r + 1] = w end end
    return r
  end,
  get_active_window = function() return active end,
  get_workspaces = function() return { { id = 1 }, { id = 2 }, { id = 3 }, { id = -98 } } end,
  workspace_rule = function(r) rules[r.workspace] = r.layout end,
  config = function(c) if c.general then layout = c.general.layout end end,
  window_rule = function(r) open_rules[r.name] = r.enabled and r.match.workspace or nil end,
  get_config = function() return nil end,
  on = function() end, timer = function() end,
}
local M = dofile("default/hypr/workspace-modes.lua")
o.workspace_mode({ default = "dwindle" })
o.workspace_mode({ workspace = "2", mode = "floating" })
o.workspace_mode({ workspace = "3", mode = "scrolling" })
o.workspace_mode({ workspace = "4", mode = "scrolling" })
M.apply()

local function state()
  local s = {}
  for _, w in ipairs(windows) do
    s[#s + 1] = w.address .. (w.floating and "F" or "T") .. (has(w, "kaizian-mode-floated") and "c" or "")
  end
  local floats = {}
  for _, id in ipairs({ 1, 2, 3, 4, 9 }) do floats[#floats + 1] = o.workspace_floats(id) and "F" or "T" end
  local r = {}
  for _, id in ipairs({ "1", "2", "3", "4" }) do r[#r + 1] = id .. "=" .. tostring(rules[id]) end
  local open = {}
  for name, ws in pairs(open_rules) do open[#open + 1] = ws end
  table.sort(open)
  return table.concat(s, " ") .. " | " .. table.concat(floats) .. " | " .. table.concat(r, " ")
    .. " | " .. tostring(layout) .. " | " .. table.concat(open, ",")
end
print("before " .. state())
-- Chosen in a window that floats on its own account (Welcome): it is raised over the rest.
active = windows[3]
o.workspace_mode_all("floating")
print("floating " .. state())
print("raised " .. table.concat(raised, " "))
-- A tiled active window is left as it is.
active, raised = windows[4], {}
o.workspace_mode_all("scrolling")
print("scrolling " .. state())
print("raised-tiled " .. table.concat(raised, " "))
print("bad " .. tostring(pcall(o.workspace_mode_all, "sideways")))
LUA
)
  line() { sed -n "s/^$1 //p" <<<"$out"; }
  is "mixed modes to start with" "aT bFc cF dT | TFTTT | 1=nil 2=nil 3=scrolling 4=scrolling | dwindle | r[2-2]" "$(line before)"
  is "all floating: every window on every workspace floats, the ones the mode floated claimed" \
    "aFc bFc cF dFc | FFFFF | 1=nil 2=nil 3=scrolling 4=scrolling | dwindle | r[1-2147483647]" "$(line floating)"
  is "all scrolling: every open workspace and the closed one ruled, the mode's windows tiled, the window floating on its own still floats" \
    "aT bT cF dT | TTTTT | 1=scrolling 2=scrolling 3=scrolling 4=scrolling | scrolling | " "$(line scrolling)"
  is "the active window stays on top of the windows floated around it" "c:top" "$(line raised)"
  is "a tiled one is not raised" "" "$(line raised-tiled)"
  is "another mode is an error" false "$(line bad)"
fi

echo "$count checks, $failures failed"
((failures == 0))
