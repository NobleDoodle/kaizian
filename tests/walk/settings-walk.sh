#!/usr/bin/env bash
# The Settings walk's start, on a test machine as the desktop user (its console, or SSH), from
# the tree tests/live-apply.sh copied there. Runs Settings from that tree (KAIZIAN_SETTINGS_DIR:
# the installed copy is left alone) and settings-walk.py in the session's environment,
# detached. Back up ~/.config and ~/.local/state/kaizian first, and put them back after.
# Needs ydotoold running for the pointer (Debian's ydotool, its user service).
#   bash ~/kaizian/tests/walk/settings-walk.sh [page...]
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); tree=$(cd "$here/../.." && pwd)
out=${WALK_OUT:-$HOME/settings-walk}
sock=${YDOTOOL_SOCKET:-${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/.ydotool_socket}
[[ -S $sock ]] || { echo "settings-walk: no ydotoold socket at $sock (systemctl --user start ydotool)"; exit 1; }
# A Settings left open by an earlier walk runs the code it was started with, and
# kaizian-settings hands every page to a running copy: it goes first.
pkill -f "qs .*-p $tree/apps/settings" 2>/dev/null; sleep 1
mkdir -p "$out"
ln -sfn "$tree/base/shell/Commons" "$tree/apps/settings/Commons"
ln -sfn "$tree/base/shell/Ui" "$tree/apps/settings/Ui"
# The account's settings as they are now, put back when the walk ends (settings-batches.sh).
# shellcheck source=account.sh
source "$here/account.sh"
account_snapshot "$out/snapshot"
pid=$(pgrep -n -f kaizian/shell) || { echo "settings-walk: no desktop session"; exit 1; }
# In a scope of the user's service manager, with the session's whole environment, as walk.sh.
vars=()
while IFS= read -r -d '' kv; do vars+=("$kv"); done < "/proc/$pid/environ"
env -i "${vars[@]}" qs -p /usr/share/kaizian/settings ipc call settings close >/dev/null 2>&1
env -i "${vars[@]}" WALK_ON_BACKED_UP_DESKTOP=1 KAIZIAN_SETTINGS_DIR="$tree/apps/settings" \
  KAIZIAN_SETTINGS_TRACE="$out/trace.log" YDOTOOL_SOCKET="$sock" WALK_OUT="$out" \
  setsid nohup systemd-run --user --scope --quiet bash -c 'bash "$1/tests/walk/settings-batches.sh" "${@:2}"' _ "$tree" "$@" \
  > ~/settings-walk.log 2>&1 < /dev/null &
sleep 5; echo "settings walk started, log ~/settings-walk.log"; tail -3 ~/settings-walk.log
