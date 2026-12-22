#!/usr/bin/env bash
# Desktop commands (base/bin, the cmd-desktop area), run against stubs in a scratch HOME: hyprctl
# hands every eval and dispatch to a real Lua with a stub `hl` that logs each call, so a value
# that breaks out of its Lua string shows; sudo and pkexec log and run. Nothing reaches the
# session or asks for a password. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BIN=$REPO/base/bin
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
LUA=$(command -v lua lua5.4 lua5.5 2>/dev/null | head -n1)
[[ -n $LUA ]] || { echo "skip  desktop commands (no lua)"; exit 0; }

work=$(mktemp -d -t kz-cmd-desktop.XXXXXX); trap 'rm -rf "$work"' EXIT
stubs=$work/bin
mkdir -p "$stubs"
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"
export KAIZIAN_PATH=$REPO/base CALLS=$work/calls HYPR_LOG=$work/hypr.log LUA PWNED=$work/pwned
export HYPRLAND_INSTANCE_SIGNATURE=test

# The stub hl: every call is logged as path(arg|arg...), strings raw and tables as {k=v,...}.
cat >"$work/hl.lua" <<'LUA'
local log = assert(io.open(os.getenv("HYPR_LOG"), "a"))
local function ser(v)
  if type(v) ~= "table" then return tostring(v) end
  local keys, parts = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. ser(v[k]) end
  return "{" .. table.concat(parts, ",") .. "}"
end
local function proxy(path)
  return setmetatable({}, {
    __index = function(_, k) return proxy(path .. "." .. k) end,
    __call = function(_, ...)
      local args, parts = table.pack(...), {}
      for i = 1, args.n do parts[i] = ser(args[i]) end
      log:write(path, "(", table.concat(parts, "|"), ")\n")
      log:flush()
      return proxy(path .. "()")
    end,
  })
end
hl, o = proxy("hl"), proxy("o")
LUA

# hyprctl: eval runs the chunk, dispatch the expression; Hyprland's answer is "ok" or "error: …",
# and hyprctl exits 0 either way. HYPR_ANSWER overrides the answer. monitors -j prints
# $HYPR_MONITORS.
cat >"$stubs/hyprctl" <<'SH'
#!/bin/bash
printf 'hyprctl %s\n' "$*" >>"$CALLS"
answer() { # <eval|dispatch> <lua>
  local chunk=$2 err
  [[ $1 == dispatch ]] && chunk="local _ = ($2)"
  if [[ -n ${HYPR_ANSWER:-} ]]; then echo "$HYPR_ANSWER"; return; fi
  if err=$("$LUA" -e "dofile('${HYPR_LOG%/*}/hl.lua')" -e "$chunk" 2>&1); then echo ok
  else echo "error: $err"; fi
}
case $1 in
  eval | dispatch) answer "$1" "$2" ;;
  --batch)
    rest=$2
    while [[ -n $rest ]]; do
      item=${rest%% ; *}
      [[ $item == "$rest" ]] && rest="" || rest=${rest#* ; }
      answer "${item%% *}" "${item#* }"
    done ;;
  monitors) cat "$HYPR_MONITORS" ;;
  clients) cat "${HYPR_CLIENTS:-/dev/null}" 2>/dev/null || echo '[]' ;;
  activewindow) cat "${HYPR_ACTIVE:-/dev/null}" 2>/dev/null || echo '{}' ;;
  activeworkspace) echo '{"id":3,"tiledLayout":"dwindle"}' ;;
esac
exit 0
SH
cat >"$stubs/sudo" <<'SH'
#!/bin/bash
echo "sudo $*" >>"$CALLS"
if [[ $1 == -n && $2 == -l ]]; then
  [[ ${SUDO_LIST:-none} == none ]] && exit 1
  # A long listing with the tag near the top: grep -q in a pipe stops reading early.
  echo "Matching Defaults entries for tester:"
  [[ $SUDO_LIST == grant ]] && echo "    Options: !authenticate"
  for ((i = 0; i < 20000; i++)); do echo "    Commands: /usr/bin/some-command-$i"; done
  exit 0
fi
[[ $1 == -n ]] && shift
[[ -n ${PRIV_DRY:-} ]] || "$@"
SH
cat >"$stubs/pkexec" <<'SH'
#!/bin/bash
echo "pkexec $*" >>"$CALLS"
[[ -n ${PRIV_DRY:-} ]] || "$@"
SH
for quiet in kaizian-restart-shell kaizian-osd notify-send kaizian-notification-send kaizian-launch-webapp sleep \
  update-desktop-database gtk-update-icon-cache; do
  printf '#!/bin/bash\necho "%s $*" >>"$CALLS"\n' "$quiet" >"$stubs/$quiet"
done
chmod +x "$stubs"/*
export PATH="$stubs:$BIN:$PATH"
reset() { : >"$CALLS"; : >"$HYPR_LOG"; rm -f "$PWNED"; }

# ---- kaizian-locale-session: values reach hl.env as they are, whatever they hold.
reset
(
  set -euo pipefail
  source kaizian-locale-session
  apply_session_env 'LANG=da_DK.UTF-8' 'LC_TIME=a"b\c' \
    'LC_PAPER=x", true) io.open(os.getenv("PWNED"), "w") --' 'LC_NUMERIC='
)
is "locale-session: each value reaches hl.env exactly" \
  "hl.env(LANG|da_DK.UTF-8|true)
hl.env(LC_TIME|a\"b\\c|true)
hl.env(LC_PAPER|x\", true) io.open(os.getenv(\"PWNED\"), \"w\") --|true)
hl.env(LC_NUMERIC||true)" "$(cat "$HYPR_LOG")"
is "locale-session: a value can't run Lua" no "$([[ -e $PWNED ]] && echo yes || echo no)"
is "locale-session: the shell restarts once" 1 "$(grep -c '^kaizian-restart-shell' "$CALLS")"

# generate_locale picks sudo -n under a grant, even with a long listing and pipefail (SC2337).
generate() { # <sudo listing: grant|plain|none>: the privileged call made
  reset
  (
    set -euo pipefail
    export SUDO_LIST=$1
    source kaizian-locale-session
    locale_generated() { return 1; }
    # shellcheck disable=SC2034 # read by generate_locale
    generator=true
    generate_locale da da_DK.UTF-8 </dev/null
  )
  grep -v -e '^sudo -n -l' "$CALLS" | head -n1
}
is "locale-session: a passwordless grant runs sudo -n" "sudo -n true da" "$(generate grant)"
is "locale-session: no grant and no terminal asks polkit" "pkexec true da" "$(generate plain)"
is "locale-session: no sudo rights asks polkit" "pkexec true da" "$(generate none)"

# ---- Monitors: the change reaches hl.monitor, and a change Hyprland refuses fails the command.
monitor() { # <name> <x>: one monitor's hyprctl -j entry
  printf '{"name":"%s","focused":%s,"x":%s,"y":0,"width":2560,"height":1600,"scale":1.25,"transform":0,"refreshRate":60.0,"mirrorOf":"none","availableModes":["2560x1600@60.00Hz","1920x1200@59.95Hz"]}' \
    "$1" "$([[ $2 == 0 ]] && echo true || echo false)" "$2"
}
printf '#!/bin/bash\necho "id-$1"\n' >"$stubs/kaizian-hyprland-monitor-identity"
chmod +x "$stubs/kaizian-hyprland-monitor-identity"
export HYPR_MONITORS=$work/monitors.json
echo "[$(monitor eDP-1 0)]" >"$HYPR_MONITORS"
monitor_call() { # <command> <args...>: the hl calls it made, and its exit status
  reset
  "$@" >/dev/null 2>&1
  local status=$?
  grep '^hl\.monitor' "$HYPR_LOG"
  echo "exit $status"
}
is "monitor resolution: sets the mode" "hl.monitor({mode=1920x1200@59.95,output=eDP-1,position=auto,scale=1.25})
exit 0" "$(monitor_call kaizian-hyprland-monitor-resolution 1920x1200)"
is "monitor rotate: turns the monitor" "hl.monitor({mode=2560x1600@60.0,output=eDP-1,position=auto,scale=1.25,transform=1})
exit 0" "$(monitor_call kaizian-hyprland-monitor-rotate 90)"
is "monitor scaling: sets the scale" "hl.monitor({mode=2560x1600@60.0,output=eDP-1,position=auto,scale=2})
exit 0" "$(monitor_call kaizian-hyprland-monitor-scaling 2)"
for command in "kaizian-hyprland-monitor-resolution 1920x1200" "kaizian-hyprland-monitor-rotate 90" \
  "kaizian-hyprland-monitor-scaling 2" "kaizian-hyprland-monitor-layout eDP-1=0x0"; do
  # shellcheck disable=SC2086 # the command and its argument
  is "${command%% *}: a refused change fails" "exit 1" "$(HYPR_ANSWER="error: refused" monitor_call $command)"
done
echo "[$(monitor eDP-1 0),$(monitor DP-1 2048)]" >"$HYPR_MONITORS"
is "monitor layout: places each monitor in one eval" "hl.monitor({output=eDP-1,position=0x0})
hl.monitor({output=DP-1,position=2048x0})
exit 0" "$(monitor_call kaizian-hyprland-monitor-layout eDP-1=0x0 DP-1=2048x0)"
is "monitor layout: one eval" 1 "$(grep -c "^hyprctl eval hl.monitor" "$CALLS")"
is "monitor scaling beside another: the layout resizes it" "hl.monitor({mode=2560x1600@60.0,output=eDP-1,position=0x0,scale=2})
hl.monitor({output=DP-1,position=1280x0})
exit 0" "$(monitor_call kaizian-hyprland-monitor-scaling 2)"

# Clamshell: closed with a display attached, the built-in one is turned off by a Lua file the
# config loads.
for stub in kaizian-hyprland-monitor-internal kaizian-hyprland-monitor-internal-mirror kaizian-restart-hyprctl \
  kaizian-hw-clamshell kaizian-hyprland-monitor-external-active; do
  printf '#!/bin/bash\necho "%s $*" >>"$CALLS"\n' "$stub" >"$stubs/$stub"
done
printf '#!/bin/bash\necho eDP-1\n' >"$stubs/kaizian-hyprland-monitor-laptop"
chmod +x "$stubs"/*
reset
kaizian-hyprland-monitor-clamshell >/dev/null 2>&1
flag=$HOME/.local/state/kaizian/toggles/hypr/internal-monitor-clamshell.lua
"$LUA" -e "dofile('$work/hl.lua')" "$flag" 2>/dev/null
is "monitor clamshell: the Lua it writes turns the panel off" "hl.monitor({disabled=true,output=eDP-1})" "$(cat "$HYPR_LOG")"
is "monitor clamshell: and restarts Hyprland's config" 1 "$(grep -c '^kaizian-restart-hyprctl' "$CALLS")"

# ---- Windows: each dispatcher reaches Hyprland as Lua, and a refused one fails the command.
export HYPR_CLIENTS=$work/clients.json HYPR_ACTIVE=$work/active.json
echo '[{"address":"0xa1","class":"Slack","title":"general","initialClass":"Slack","initialTitle":"","focusHistoryID":1,"pid":0}]' >"$HYPR_CLIENTS"
echo '{"address":"0xa1","pinned":false,"fullscreenClient":0,"class":"Slack","size":[800,600],"workspace":{"id":1}}' >"$HYPR_ACTIVE"
run() { # <command> <args...>: the hl calls it made, and its exit status
  reset
  "$@" >/dev/null 2>&1
  local status=$?
  grep '^hl\.\|^o\.' "$HYPR_LOG"
  echo "exit $status"
}
refused() { HYPR_ANSWER="error: refused" run "$@" | tail -n1; }

is "focus app: focuses the match" "hl.dsp.focus({window=address:0xa1})
exit 0" "$(run kaizian-hyprland-focus-app slack)"
is "focus app: a refused focus fails" "exit 1" "$(refused kaizian-hyprland-focus-app slack)"
is "launch-or-focus: focuses the match" "hl.dsp.focus({window=address:0xa1})
exit 0" "$(run kaizian-launch-or-focus slack -- false)"
is "launch-or-focus: a refused focus fails" "exit 1" "$(refused kaizian-launch-or-focus slack -- false)"
reset
kaizian-launch-or-focus nothing -- touch "$work/launched-args"
is "launch-or-focus: -- runs the command as given" yes "$([[ -e $work/launched-args ]] && echo yes || echo no)"
reset
kaizian-launch-or-focus nothing "printf '%s|' \"a b\" ~ >'$work/launched-shell'"
is "launch-or-focus: one string runs as shell code" "a b|$HOME|" "$(cat "$work/launched-shell" 2>/dev/null)"
is "window tile: tiles the window given" "hl.dsp.window.float({action=off,window=address:0xa1})
exit 0" "$(run kaizian-hyprland-window-tile 0xa1)"
rm -f "$XDG_STATE_HOME/kaizian/window-tile-hinted"
is "window tile: a refused tile fails" "exit 1" "$(refused kaizian-hyprland-window-tile 0xa1)"
is "window tile: no hint after a refusal" 0 "$(grep -c kaizian-notification-send "$CALLS")"
is "tiled fullscreen: asks for client fullscreen" "hl.dsp.window.fullscreen_state({client=2,internal=0})
exit 0" "$(run kaizian-hyprland-window-tiled-fullscreen-toggle)"
is "tiled fullscreen: a refusal fails" "exit 1" "$(refused kaizian-hyprland-window-tiled-fullscreen-toggle)"
is "close all: closes each window, then workspace 1" "hl.dsp.window.close({window=address:0xa1})
o.workspaces.focus(1)
exit 0" "$(run kaizian-hyprland-window-close-all)"
is "window pop: floats, sizes, centers, pins, raises and tags in one batch" \
  "hl.dsp.window.float({action=toggle,window=address:0xa1})
hl.dsp.window.resize({window=address:0xa1,x=1300,y=900})
hl.dsp.window.center({window=address:0xa1})
hl.dsp.window.pin({window=address:0xa1})
hl.dsp.window.alter_zorder({mode=top,window=address:0xa1})
hl.dsp.window.tag({tag=+pop,window=address:0xa1})
exit 0" "$(run kaizian-hyprland-window-pop)"
is "window pop: one batch" 1 "$(grep -c '^hyprctl --batch' "$CALLS")"
is "window pop: a refused batch fails" "exit 1" "$(refused kaizian-hyprland-window-pop)"
is "window pop: a size that isn't a number is refused" "exit 1" "$(run kaizian-hyprland-window-pop '1); x(' 2)"
echo '{"address":"0xa1","pinned":true}' >"$HYPR_ACTIVE"
is "window pop: a popped window goes back" "hl.dsp.window.pin({window=address:0xa1})
hl.dsp.window.float({action=toggle,window=address:0xa1})
hl.dsp.window.tag({tag=-pop,window=address:0xa1})
exit 0" "$(run kaizian-hyprland-window-pop)"

# Input devices: the name comes from the device itself.
printf '#!/bin/bash\necho %q\n' 'Pad "9" \ x' >"$stubs/kaizian-hw-touchpad"
chmod +x "$stubs/kaizian-hw-touchpad"
is "input device: turns the touchpad off by its name" 'hl.device({enabled=false,name=Pad "9" \ x})
exit 0' "$(run kaizian-toggle-input-device touchpad off)"
is "input device: remembers the name" 'Pad "9" \ x' "$(cat "$HOME/.local/state/kaizian/toggles/hypr/touchpad-disabled-name")"
is "input device: and turns it back on" 'hl.device({enabled=true,name=Pad "9" \ x})
exit 0' "$(run kaizian-toggle-input-device touchpad toggle)"

# The keybindings menu runs a chosen binding.
is "keybindings menu: runs a command binding" 'hl.dsp.exec_cmd(notify-send "a b" \x)
exit 0' "$(run kaizian-menu-keybindings --dispatch exec 'notify-send "a b" \x')"
is "keybindings menu: a refused command fails" "exit 1" "$(refused kaizian-menu-keybindings --dispatch exec true)"
is "keybindings menu: sends a shortcut down and up" 'hl.dsp.send_key_state({key=L,mods=SHIFT ALT,state=down,window=activewindow})
hl.dsp.send_key_state({key=L,mods=SHIFT ALT,state=up,window=activewindow})
exit 0' "$(run kaizian-menu-keybindings --dispatch sendshortcut 'SHIFT ALT,L,')"
is "keybindings menu: runs a Lua binding" 'hl.dsp.window.close()
exit 0' "$(run kaizian-menu-keybindings --dispatch lua 'hl.dsp.window.close()')"
is "keybindings menu: a dispatcher name it can't run fails" "exit 1" "$(run kaizian-menu-keybindings --dispatch killactive '')"

# Workspace layouts: a layout Hyprland refuses is neither saved nor announced as set.
printf '#!/bin/bash\necho "kaizian-shell $*" >>"$CALLS"\n' >"$stubs/kaizian-shell"
chmod +x "$stubs/kaizian-shell"
layouts=$XDG_STATE_HOME/kaizian/workspace-layouts
is "workspace layout: sets the next layout" 'o.workspace_mode({mode=floating,workspace=3})
exit 0' "$(run kaizian-hyprland-workspace-layout-toggle)"
is "workspace layout: and saves it" 'o.workspace_mode({ workspace = "3", mode = "floating" })' "$(cat "$layouts/3.lua")"
rm -f "$layouts/3.lua"
refused kaizian-hyprland-workspace-layout-toggle >/dev/null
is "workspace layout: a refused layout isn't saved" no "$([[ -e $layouts/3.lua ]] && echo yes || echo no)"
is "workspace layout: a refusal says a reload is needed" 1 "$(grep -c 'kaizian-notification-send.*reload' "$CALLS")"

# ---- Captive portal: the sign-in window's class comes from the network's URL, so it is quoted.
printf '#!/bin/bash\nexit 1\n' >"$stubs/kaizian-cmd-present"
printf '#!/bin/bash\necho full\n' >"$stubs/nmcli"
chmod +x "$stubs/kaizian-cmd-present" "$stubs/nmcli"
echo '[{"address":"0xb2","class":"chrome-portal\".example__Default","title":"","pid":0}]' >"$HYPR_CLIENTS"
is "captive portal: closes the sign-in window, whatever its host" \
  'hl.dsp.window.close({window=class:^chrome-portal"[.]example__.*$})' \
  "$(run kaizian-network-captive-portal 'http://portal".example/login' | sort -u | grep close)"

# ---- Root without a terminal (P4): polkit asks, never a sudo that can't prompt.
root=$work/root
export KAIZIAN_ROOT=$root
printf '#!/bin/bash\n[[ $1 == usbreset ]]\n' >"$stubs/kaizian-cmd-present"
cat >"$stubs/asdcontrol" <<'SH'
#!/bin/bash
echo "asdcontrol $*" >>"$CALLS"
case $1 in
  --detect) echo "$2: Apple Studio Display" ;;
  *) [[ $# == 1 ]] && echo "BRIGHTNESS=30000" ;;
esac
exit 0
SH
cat >"$stubs/usbreset" <<'SH'
#!/bin/bash
echo "usbreset $*" >>"$CALLS"
rm -f "$KAIZIAN_ROOT/audio-stuck"
SH
cat >"$stubs/wpctl" <<'SH'
#!/bin/bash
[[ ! -e $KAIZIAN_ROOT/audio-stuck ]]
SH
printf '#!/bin/bash\nexit 0\n' >"$stubs/systemctl"
chmod +x "$stubs"/*
privileged() { grep -E '^(sudo|pkexec) [^-]' "$CALLS" | sed 's/ --detect.*/ --detect/; s/ -- .*//'; }

mkdir -p "$root/dev/usb"
: >"$root/dev/usb/hiddev0"
chmod 444 "$root/dev/usb/hiddev0"
reset
kaizian-brightness-display-apple +5% </dev/null >/dev/null 2>&1
is "Apple display brightness: as root through polkit" "pkexec asdcontrol --detect
pkexec asdcontrol $root/dev/usb/hiddev0
pkexec asdcontrol $root/dev/usb/hiddev0" "$(privileged)"
is "Apple display brightness: the OSD shows the new level" "kaizian-osd -i brightness -p 50" "$(grep kaizian-osd "$CALLS")"
chmod 644 "$root/dev/usb/hiddev0"
reset
kaizian-brightness-display-apple --no-osd 40% </dev/null >/dev/null 2>&1
is "Apple display brightness: a device the user may write needs no root" "" "$(privileged)"
is "Apple display brightness: sets the level asked" "asdcontrol --detect $root/dev/usb/hiddev0
asdcontrol $root/dev/usb/hiddev0 -- 40%" "$(grep ^asdcontrol "$CALLS")"

# A USB audio device stuck in SETUP under WirePlumber gets a reset.
usb=$root/sys/bus/usb/devices/1-2
mkdir -p "$usb/sound/card1" "$root/sys/class/sound" "$root/proc/asound/card1/pcm0p/sub0" "$root/proc/4242"
printf '%s\n' 1234 >"$usb/idVendor"; printf '%s\n' 5678 >"$usb/idProduct"
printf '%s\n' 1 >"$usb/busnum"; printf '%s\n' 2 >"$usb/devnum"; printf '%s\n' 'USB Mic' >"$usb/product"
ln -sfn "$usb/sound/card1" "$root/sys/class/sound/card1"
printf 'state: SETUP\nowner_pid   : 4242\n' >"$root/proc/asound/card1/pcm0p/sub0/status"
echo wireplumber >"$root/proc/4242/comm"
: >"$root/audio-stuck"
reset
kaizian-restart-audio </dev/null >/dev/null 2>&1
status=$?
is "restart audio: resets the stuck device as root through polkit" "pkexec timeout 25s usbreset 001/002" "$(privileged)"
is "restart audio: and audio comes back" 0 "$status"
unset KAIZIAN_ROOT

# The commands with their own sudoers grant (P5): a long listing under pipefail still finds it.
grant() { # <sudo listing> <command> <args...>: the privileged call made, run nothing
  reset
  SUDO_LIST=$1 PRIV_DRY=1 "${@:2}" </dev/null >/dev/null 2>&1
  grep -v '^sudo -n -l' "$CALLS" | grep -E '^(sudo|pkexec) ' | head -n1
}
is "dns: the grant runs it through sudo -n" "sudo -n /usr/bin/kaizian-dns Cloudflare" "$(grant grant kaizian-dns Cloudflare)"
is "dns: no grant and no terminal asks polkit" "pkexec /usr/bin/kaizian-dns Cloudflare" "$(grant plain kaizian-dns Cloudflare)"
is "browser policy: the grant runs it through sudo -n" "sudo -n /usr/bin/kaizian-theme-set-browser-policy 336699" \
  "$(grant grant kaizian-theme-set-browser-policy 336699)"
is "browser policy: no grant and no terminal asks polkit" "pkexec /usr/bin/kaizian-theme-set-browser-policy 336699" \
  "$(grant plain kaizian-theme-set-browser-policy 336699)"

# as_root from base/lib: sudo for a user, nothing for root.
reset
PRIV_DRY=1 kaizian-apply-fingerprint-pam --remove </dev/null >/dev/null 2>&1
is "apply fingerprint pam: removes through sudo" \
  "sudo env DEBIAN_FRONTEND=noninteractive /usr/sbin/pam-auth-update --disable kaizian-fingerprint fprintd" "$(cat "$CALLS")"

# ---- Desktop entries: every value is escaped, so none can add a key.
apps=$HOME/.local/share/applications
reset
kaizian-webapp-install ' Web\App' 'https://example.com/a"b$c%d`e' Discord >/dev/null 2>&1
is "webapp install: the entry's values, escaped" 'Name=\sWeb\\App
Comment=\sWeb\\App
Exec=kaizian-launch-webapp "https://example.com/a\\"b\\$c%%d\\`e"
Icon=Discord' "$(grep -E '^(Name|Comment|Exec|Icon)=' "$apps/ Web\\App.desktop" 2>/dev/null)"
kaizian-webapp-install Mail 'https://example.com/' Mail $'kaizian-launch-webapp x\nExec=evil' >/dev/null 2>&1
is "webapp install: a newline in a custom Exec stays in it" 'Exec=kaizian-launch-webapp x\nExec=evil' "$(grep '^Exec=' "$apps/Mail.desktop")"

mkdir -p "$work/roms" "$work/cores"
: >"$work/roms/super \$game\` (usa).sfc"; : >"$work/cores/snes9x_libretro.so"
kaizian-games-retro-install "$work/cores/snes9x_libretro.so" "$work/roms/super \$game\` (usa).sfc" >/dev/null 2>&1
is "retro install: the entry's values, escaped" "Name=Super \$game\`
Comment=Play Super \$game\` with RetroArch
Exec=retroarch -L \"$work/cores/snes9x_libretro.so\" \"$work/roms/super \\\\\$game\\\\\` (usa).sfc\"" \
  "$(grep -E '^(Name|Comment|Exec)=' "$apps/super-game.desktop" 2>/dev/null)"

# ---- Plugin validation: kaizian.* is reserved, except for Kaizian's own packaged plugins.
plugin() { # <dir> <id>: a minimal valid plugin
  mkdir -p "$1"
  printf '{"schemaVersion":1,"id":"%s","name":"T","version":"1","kinds":["panel"],"entryPoints":{"panel":"Panel.qml"}}\n' "$2" >"$1/manifest.json"
  : >"$1/Panel.qml"
}
validate() { kaizian-plugin-validate "$@" >/dev/null 2>&1; echo $?; }
plugin "$work/p/third" com.example.thing
plugin "$work/p/ours" kaizian.thing
plugin "$work/p/org" org.kaizian.thing
is "plugin validate: a third-party id" 0 "$(validate "$work/p/third")"
is "plugin validate: kaizian.* is reserved" 1 "$(validate "$work/p/ours")"
is "plugin validate: org.kaizian.* passes as before" 0 "$(validate "$work/p/org")"
is "plugin validate --first-party: kaizian.* passes" 0 "$(validate --first-party "$work/p/ours")"
is "plugin validate --first-party: org.kaizian.* passes" 0 "$(validate --first-party "$work/p/org")"
is "plugin validate --first-party: the other checks still apply" 1 "$(rm "$work/p/ours/Panel.qml"; validate --first-party "$work/p/ours")"
is "plugin validate: no folder is an error" 1 "$(validate --first-party)"

# ---- Migration 0027: an account's bindings move off the removed names.
mhome=$work/mhome
mkdir -p "$mhome/.config/hypr/bindings" "$mhome/.config/kaizian/extensions" "$mhome/.local/state/kaizian/toggles"
cat >"$mhome/.config/hypr/bindings/mine.lua" <<'LUA'
o.bind("SUPER + F", "Files", "kaizian-launch-nautilus")
o.bind("SUPER + ALT + F", "Files here", "kaizian-launch-nautilus-cwd --new")
o.bind("XF86TouchpadToggle", "Touchpad", "kaizian-toggle-touchpad toggle")
o.bind("SUPER + G", "GPU", "kaizian-toggle-hybrid-gpu; kaizian-toggle-touchscreen")
o.bind("SUPER + X", "Mine", "kaizian-toggle-touchpads-of-my-own")
LUA
echo '{"x": {"action": "kaizian-launch-nautilus-cwd"}}' >"$mhome/.config/kaizian/extensions/kaizian-menu.jsonc"
ln -s "$mhome/.config/hypr/bindings/mine.lua" "$mhome/.config/hypr/linked.lua"
touch "$mhome/.local/state/kaizian/toggles/background-intros-off"
HOME=$mhome bash "$REPO/base/migrations/0027.sh" >/dev/null
is "migration 0027: bindings run the current names" 'o.bind("SUPER + F", "Files", "kaizian-launch-files")
o.bind("SUPER + ALT + F", "Files here", "kaizian-launch-files-cwd --new")
o.bind("XF86TouchpadToggle", "Touchpad", "kaizian-device-touchpad toggle")
o.bind("SUPER + G", "GPU", "kaizian-device-gpu-hybrid; kaizian-device-touchscreen")
o.bind("SUPER + X", "Mine", "kaizian-toggle-touchpads-of-my-own")' "$(cat "$mhome/.config/hypr/bindings/mine.lua")"
is "migration 0027: and the menu extensions" '{"x": {"action": "kaizian-launch-files-cwd"}}' "$(cat "$mhome/.config/kaizian/extensions/kaizian-menu.jsonc")"
is "migration 0027: a symlink stays a symlink" yes "$([[ -L $mhome/.config/hypr/linked.lua ]] && echo yes || echo no)"
is "migration 0027: the intro toggle's file goes" no "$([[ -e $mhome/.local/state/kaizian/toggles/background-intros-off ]] && echo yes || echo no)"
is "migration 0027: an account with none of it" 0 "$(HOME=$work/empty bash "$REPO/base/migrations/0027.sh" >/dev/null; echo $?)"

# ---- GPU memory: an integrated AMD GPU may map all of RAM but 8 GiB, from the next boot.
gpu=$work/gpu
mkdir -p "$gpu/pci/0000:c5:00.0" "$gpu/conf"
echo 0x030000 >"$gpu/pci/0000:c5:00.0/class"; echo 0x1002 >"$gpu/pci/0000:c5:00.0/vendor"
echo 'MemTotal:       67108864 kB' >"$gpu/meminfo"
gpu_memory() {
  KAIZIAN_PCI_DEVICES_PATH=$gpu/pci KAIZIAN_MEMINFO=$gpu/meminfo KAIZIAN_AMD_GPU_MEMORY_CONF=$gpu/conf/amd-gpu-memory.conf \
    kaizian-apply-gpu-memory 2>&1
}
pages=$(( (67108864 - 8388608) / ($(getconf PAGESIZE) / 1024) ))
is "gpu memory: raises the cap" "Letting the GPU map 56 GiB from the next boot" "$(gpu_memory)"
is "gpu memory: in its own boot group" "ttm.pages_limit=$pages" "$(cat "$gpu/conf/amd-gpu-memory.conf" 2>/dev/null)"
is "gpu memory: a second run changes nothing" "The GPU can already map 56 GiB" "$(gpu_memory)"
echo 0x8086 >"$gpu/pci/0000:c5:00.0/vendor"
rm -f "$gpu/conf/amd-gpu-memory.conf"
is "gpu memory: no integrated GPU, nothing set" "" "$(gpu_memory; cat "$gpu/conf/amd-gpu-memory.conf" 2>/dev/null)"

# ---- Rollcall: its report names the machine's architecture.
mkdir -p "$work/rollcall"
is "rollcall: the report's platform is the architecture" "$(uname -m)" \
  "$(KAIZIAN_ROLLCALL_ROOT=$work/rollcall kaizian-rollcall --json battery 2>/dev/null | jq -r .platform)"

# ---- Web apps: removal takes webapp-install's launchers and the icon it copied, in any format.
wa=$work/wa
waapps=$wa/.local/share/applications waicons=$wa/.local/share/icons/hicolor/256x256/apps
webapp() { # <name> <Icon= value>: a launcher as kaizian-webapp-install writes it
  printf '[Desktop Entry]\nName=%s\nExec=kaizian-launch-webapp "https://%s.example"\nIcon=%s\n' "$1" "$1" "$2" >"$waapps/$1.desktop"
}
reset_webapps() {
  rm -rf "$wa"; mkdir -p "$waapps" "$waicons"
  webapp Mail mail; : >"$waicons/mail.svg"
  webapp Chat chat; : >"$waicons/chat.png"
  webapp Discord Discord; : >"$waicons/discord.png"
  printf '[Desktop Entry]\nName=Editor\nExec=editor %%F\n' >"$waapps/Editor.desktop"
}
left() { local f out=(); for f in "$waapps"/* "$waicons"/*; do [[ -e $f ]] && out+=("${f##*/}"); done; echo "${out[*]}"; }
reset_webapps
HOME=$wa KAIZIAN_REMOVE_NOTIFY=false kaizian-webapp-remove Mail >/dev/null 2>&1
is "webapp remove: the launcher and its copied icon, an .svg too" "Chat.desktop Discord.desktop Editor.desktop chat.png discord.png" \
  "$(left)"
reset_webapps
HOME=$wa kaizian-webapp-remove-all >/dev/null 2>&1
is "webapp remove all: every web app goes, with the icons copied for them; a bundled icon's name and other apps stay" \
  "Editor.desktop discord.png" "$(left)"

echo "== tailscale-receive: a received file takes a free name"
# claim_path alone, from the command: it moves a staged file into $dir under its own name, or
# under <name>-<n><ext> when that is taken.
tsr=$work/tailscale-receive
mkdir -p "$tsr/downloads" "$tsr/staging"
echo new >"$tsr/staging/photo.jpg"; echo old >"$tsr/downloads/photo.jpg"
got=$(bash -c 'eval "$(sed -n "/^claim_path() {/,/^}/p" "$1")"; dir=$2; claim_path "$3"' _ \
  "$REPO/base/bin/kaizian-tailscale-receive" "$tsr/downloads" "$tsr/staging/photo.jpg")
is "a taken name gets -1 before its extension" "$tsr/downloads/photo-1.jpg new" "$got $(cat "$tsr/downloads/photo-1.jpg" 2>/dev/null)"

if (( failures )); then echo "$failures failure(s)" >&2; exit 1; fi
echo "all ok"
