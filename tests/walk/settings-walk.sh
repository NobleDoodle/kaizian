# The Settings walk's start, typed into a throwaway VM's console as the desktop user:
#   curl -fsS http://10.0.2.2:8765/settings-walk.sh | bash
# Fetches the tree, runs Settings from it (KAIZIAN_SETTINGS_DIR: the installed copy is left
# alone), starts ydotoold for the pointer, and runs settings-walk.py in the session's
# environment, detached; the results go to the walk's receiver at the end.
set -u
U=http://10.0.2.2:8765 R=http://10.0.2.2:8766
# A Settings left open by an earlier walk runs the code it was started with, and
# kaizian-settings hands every page to a running copy: it goes before its files do.
pkill -f "qs .*-p $HOME/kz/apps/settings" 2>/dev/null; sleep 1
rm -rf ~/kz ~/settings-walk && mkdir -p ~/kz ~/settings-walk
curl -fsS $U/kaizian-walk.tgz | tar -xz -C ~/kz || { echo "settings-walk: fetch failed"; exit 1; }
ln -sfn ~/kz/base/shell/Commons ~/kz/apps/settings/Commons
ln -sfn ~/kz/base/shell/Ui ~/kz/apps/settings/Ui
pid=$(pgrep -n -f kaizian/shell) || { echo "settings-walk: no desktop session"; exit 1; }
# The walk runs in a scope of the user's service manager, not in this console's (or an SSH)
# login: polkit allows a power profile switch only to the active session, and a process in
# an inactive one was refused (every Power choice failed on a laptop). Outside any login it
# is treated as the user's graphical session, as an app started from the desktop is.
# The session's whole environment: a filtered one lost LIBGL_ALWAYS_SOFTWARE, which a VM
# without 3D needs, and Settings never mapped its window.
vars=()
while IFS= read -r -d '' kv; do vars+=("$kv"); done < /proc/$pid/environ
# ydotool is not in the image (only an optional extra names it): the VM gets it from apt.
command -v ydotoold >/dev/null || echo kaizian | sudo -S apt-get install -y -q ydotool >/dev/null 2>&1
command -v ydotoold >/dev/null || { echo "settings-walk: could not install ydotool"; exit 1; }
echo kaizian | sudo -S -b ydotoold --socket-path=/tmp/.ydotool_socket --socket-own="$(id -u):$(id -g)" >/dev/null 2>&1
sleep 1; [[ -S /tmp/.ydotool_socket ]] || { echo "settings-walk: ydotoold did not start"; exit 1; }
env -i "${vars[@]}" qs -p /usr/share/kaizian/settings ipc call settings close >/dev/null 2>&1
env -i "${vars[@]}" kaizian-toggle-idle stay-awake >/dev/null 2>&1
env -i "${vars[@]}" WALK_IN_THROWAWAY_VM=1 KAIZIAN_SETTINGS_DIR="$HOME/kz/apps/settings" \
  KAIZIAN_SETTINGS_TRACE="$HOME/settings-walk/trace.log" YDOTOOL_SOCKET=/tmp/.ydotool_socket \
  setsid nohup systemd-run --user --scope --quiet bash -c 'python3 ~/kz/tests/walk/settings-walk.py "$@"; qs -p ~/kz/apps/settings ipc call settings close >/dev/null 2>&1; tar -czf /tmp/settings-walk.tgz -C ~ settings-walk &&
    curl -fsS --max-time 120 -T /tmp/settings-walk.tgz '"$R"'/walk-settings-$(date +%H%M%S).tgz && echo uploaded' _ "$@" \
  > ~/settings-walk.log 2>&1 < /dev/null &
sleep 5; echo "settings walk started, log ~/settings-walk.log"; tail -3 ~/settings-walk.log
