#!/usr/bin/env bash
# The menu walk's start, on a test machine as the desktop user (its console, or SSH), from the
# tree tests/live-apply.sh copied there: runs tests/walk/run.sh in the desktop session's
# environment, detached. Results in ~/walk, the log in ~/walk.log.
#   bash ~/kaizian/tests/walk/walk.sh [conditions|actions|settings|all]
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
pid=$(pgrep -n -f kaizian/shell) || { echo "walk: no desktop session"; exit 1; }
# The walk runs in a scope of the user's service manager, not in this console's (or an SSH)
# login: polkit allows a power profile switch only to the active session, and a process in
# an inactive one was refused (every Power choice failed on a laptop). Outside any login it
# is treated as the user's graphical session, as an app started from the desktop is.
# The session's whole environment, unfiltered.
vars=()
while IFS= read -r -d '' kv; do vars+=("$kv"); done < "/proc/$pid/environ"
env -i "${vars[@]}" WALK_ON_HARDWARE=1 \
  setsid nohup systemd-run --user --scope --quiet bash "$here/run.sh" "${1:-all}" > ~/walk.log 2>&1 < /dev/null &
sleep 3; echo "walk started (pid $!), log ~/walk.log"; tail -3 ~/walk.log
