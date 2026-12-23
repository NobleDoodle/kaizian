#!/bin/bash
# tests/walk/sway-walk.sh [page...]: the Settings walk in a headless sway on this machine, for
# a desktop whose own session is locked or in use. Settings runs from the tree this script
# sits in (KAIZIAN_SETTINGS_DIR), writes to this account, and its live Hyprland changes go to
# the running session (HYPRLAND_INSTANCE_SIGNATURE from the shell's environment). Back up
# ~/.config and ~/.local/state/kaizian first: the walk changes every setting it reaches and
# puts each back, but a crash leaves one where it stopped.
#   WALK_LEAVE_ALONE="overview:Stay awake" tests/walk/sway-walk.sh network bar
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); tree=$(cd "$here/../.." && pwd)
out=${WALK_OUT:-$HOME/settings-walk}; mkdir -p "$out"
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
# The session's environment (D-Bus, Hyprland's signature, the theme), its display replaced by sway's.
pid=$(pgrep -n -f kaizian/shell) || { echo "sway-walk: no desktop session"; exit 1; }
vars=()
while IFS= read -r -d '' kv; do
    case $kv in WAYLAND_DISPLAY=*|SWAYSOCK=*|DISPLAY=*) ;; *) vars+=("$kv") ;; esac
done < "/proc/$pid/environ"
# Settings links the shell's modules beside itself, as the installed copy has them.
ln -sfn "$tree/base/shell/Commons" "$tree/apps/settings/Commons"
ln -sfn "$tree/base/shell/Ui" "$tree/apps/settings/Ui"
pkill -f "qs .*-p $tree/apps/settings" 2>/dev/null
# qs matches instances by display, so under sway's display the kaizian-shell command (and
# every command that calls it) would not find the shell: a stand-in first on PATH gives it
# the session's display back. Settings itself keeps sway's.
session_display=$(tr '\0' '\n' < "/proc/$pid/environ" | sed -n 's/^WAYLAND_DISPLAY=//p')
mkdir -p "$out/shim"
printf '#!/bin/bash\nWAYLAND_DISPLAY=%q exec /usr/bin/kaizian-shell "$@"\n' "$session_display" > "$out/shim/kaizian-shell"
chmod +x "$out/shim/kaizian-shell"
session_path=$(tr '\0' '\n' < "/proc/$pid/environ" | sed -n 's/^PATH=//p')
conf=$out/sway.conf
cat >"$conf" <<CONF
output HEADLESS-1 resolution 1920x1080 position 0,0
default_border none
default_floating_border none
focus_follows_mouse no
seat * hide_cursor 0
for_window [app_id="kaizian-settings"] floating enable, resize set 1200 820, move position 360 148
for_window [title="Settings"] floating enable, resize set 1200 820, move position 360 148
CONF
# An earlier walk's sway goes first, and its socket with it, so the new one's is the new name.
pkill -f "sway -c $conf" 2>/dev/null
for _ in $(seq 1 20); do pgrep -f "sway -c $conf" >/dev/null || break; sleep 0.2; done
sleep 0.5
sockets() { local s; for s in "$XDG_RUNTIME_DIR"/wayland-*; do [[ -e $s && $s != *.lock ]] && echo "$s"; done; }
before=$(sockets)
env -i "${vars[@]}" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
    setsid nohup sway -c "$conf" >"$out/sway.log" 2>&1 </dev/null &
disp=""
for _ in $(seq 1 50); do
    for s in $(sockets); do
        grep -qx "$s" <<<"$before" || disp=$(basename "$s")
    done
    [[ -n $disp ]] && break
    sleep 0.2
done
[[ -n $disp ]] || { echo "sway-walk: sway did not start"; tail "$out/sway.log"; exit 1; }
sock=$(ls -t "$XDG_RUNTIME_DIR"/sway-ipc.*.sock | head -1)
echo "sway on $disp ($sock)"
# The account's settings as they are now, put back when the walk ends (settings-batches.sh).
# shellcheck source=account.sh
source "$here/account.sh"
account_snapshot "$out/snapshot"
# A seat with no devices sends a window no keys: a virtual keyboard held open for the whole
# walk (wtype's sleep) gives sway's seat one before Settings opens. The walk is driven by
# keys (settings-walk.py's KEYS); nothing holds a virtual pointer, so there is no pointer.
pkill -f "wtype -s 36000000" 2>/dev/null
env -i "${vars[@]}" WAYLAND_DISPLAY="$disp" setsid nohup wtype -s 36000000 >/dev/null 2>&1 </dev/null &
sleep 1
env -i "${vars[@]}" WAYLAND_DISPLAY="$disp" SWAYSOCK="$sock" PATH="$out/shim:${session_path:-/usr/bin:/bin}" \
    WALK_COMPOSITOR=sway WALK_ON_BACKED_UP_DESKTOP=1 \
    WALK_LEAVE_ALONE="${WALK_LEAVE_ALONE:-}" KAIZIAN_SETTINGS_DIR="$tree/apps/settings" \
    KAIZIAN_SETTINGS_TRACE="$out/trace.log" WALK_OUT="$out" \
    setsid nohup systemd-run --user --scope --quiet bash -c 'bash "$0" "$@"; r=$?; pkill -f "wtype -s 36000000"; echo "WALK-DONE $r"' "$here/settings-batches.sh" "$@" \
    >"$out/walk.log" 2>&1 </dev/null &
sleep 2; echo "walk started: $* (log $out/walk.log)"
