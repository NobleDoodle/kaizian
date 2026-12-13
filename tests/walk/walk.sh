# The menu walk's start, typed into a throwaway VM's console as the desktop user:
#   curl -fsS http://10.0.2.2:8765/walk.sh | bash
# Fetches the tree and runs tests/walk/run.sh all in the session's environment, detached.
rm -rf ~/kz && mkdir -p ~/kz && curl -fsS http://10.0.2.2:8765/kaizian-walk.tgz | tar -xz -C ~/kz || { echo "walk: fetch failed"; exit 1; }
pid=$(pgrep -n -f kaizian/shell) || { echo "walk: no desktop session"; exit 1; }
# The walk runs in a scope of the user's service manager, not in this console's (or an SSH)
# login: polkit allows a power profile switch only to the active session, and a process in
# an inactive one was refused (every Power choice failed on a laptop). Outside any login it
# is treated as the user's graphical session, as an app started from the desktop is.
# The session's whole environment (a filtered one loses LIBGL_ALWAYS_SOFTWARE, which a VM
# without 3D needs).
vars=()
while IFS= read -r -d '' kv; do vars+=("$kv"); done < /proc/$pid/environ
env -i "${vars[@]}" kaizian-toggle-idle stay-awake >/dev/null 2>&1; echo "stay awake: $(env -i "${vars[@]}" kaizian-toggle-idle status 2>&1 | head -c 60)"
env -i "${vars[@]}" WALK_IN_THROWAWAY_VM=1 WALK_UPLOAD=http://10.0.2.2:8766/ \
  setsid nohup systemd-run --user --scope --quiet bash ~/kz/tests/walk/run.sh all > ~/walk.log 2>&1 < /dev/null &
sleep 3; echo "walk started (pid $!), log ~/walk.log"; tail -3 ~/walk.log
