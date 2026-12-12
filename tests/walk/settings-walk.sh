# The Settings walk's start, typed into a throwaway VM's console as the desktop user:
#   curl -fsS http://10.0.2.2:8765/settings-walk.sh | bash
# Fetches the tree, runs Settings from it (KAIZIAN_SETTINGS_DIR: the installed copy is left
# alone), starts ydotoold for the pointer, and runs settings-walk.py in the session's
# environment, detached; the results go to the walk's receiver at the end.
set -u
U=http://10.0.2.2:8765 R=http://10.0.2.2:8766
rm -rf ~/kz ~/settings-walk && mkdir -p ~/kz ~/settings-walk
curl -fsS $U/kaizian-walk.tgz | tar -xz -C ~/kz || { echo "settings-walk: fetch failed"; exit 1; }
ln -sfn ~/kz/base/shell/Commons ~/kz/apps/settings/Commons
ln -sfn ~/kz/base/shell/Ui ~/kz/apps/settings/Ui
pid=$(pgrep -n -f kaizian/shell) || { echo "settings-walk: no desktop session"; exit 1; }
vars=()
while IFS= read -r -d '' kv; do
  case $kv in HOME=*|USER=*|LOGNAME=*|PATH=*|LANG=*|LC_*=*|XDG_*=*|WAYLAND_DISPLAY=*|HYPRLAND_INSTANCE_SIGNATURE=*|DBUS_SESSION_BUS_ADDRESS=*|KAIZIAN_*=*) vars+=("$kv") ;; esac
done < /proc/$pid/environ
# ydotool is not in the image (only an optional extra names it): the VM gets it from apt.
command -v ydotoold >/dev/null || echo kaizian | sudo -S apt-get install -y -q ydotool >/dev/null 2>&1
command -v ydotoold >/dev/null || { echo "settings-walk: could not install ydotool"; exit 1; }
echo kaizian | sudo -S -b ydotoold --socket-path=/tmp/.ydotool_socket --socket-own="$(id -u):$(id -g)" >/dev/null 2>&1
sleep 1; [[ -S /tmp/.ydotool_socket ]] || { echo "settings-walk: ydotoold did not start"; exit 1; }
env -i "${vars[@]}" qs -p /usr/share/kaizian/settings ipc call settings close >/dev/null 2>&1
env -i "${vars[@]}" kaizian-toggle-idle stay-awake >/dev/null 2>&1
env -i "${vars[@]}" WALK_IN_THROWAWAY_VM=1 KAIZIAN_SETTINGS_DIR="$HOME/kz/apps/settings" \
  KAIZIAN_SETTINGS_TRACE="$HOME/settings-walk/trace.log" YDOTOOL_SOCKET=/tmp/.ydotool_socket \
  setsid nohup bash -c 'python3 ~/kz/tests/walk/settings-walk.py "$@"; tar -czf /tmp/settings-walk.tgz -C ~ settings-walk &&
    curl -fsS --max-time 120 -T /tmp/settings-walk.tgz '"$R"'/walk-settings-$(date +%H%M%S).tgz && echo uploaded' _ "$@" \
  > ~/settings-walk.log 2>&1 < /dev/null &
sleep 5; echo "settings walk started, log ~/settings-walk.log"; tail -3 ~/settings-walk.log
