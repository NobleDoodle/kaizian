#!/bin/bash
# tests/qml-smoke.sh [settings|welcome]...: starts Settings and Welcome from this tree in a
# headless sway of their own, opens every page Settings has, and fails on any QML error
# or warning they log. Everything runs in a scratch HOME and runtime folder, with no
# Hyprland, no session bus and stand-ins for the commands that change things, so nothing
# on this machine is read, launched or changed; only the processes started here are stopped.
set -u
APP=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TREE=$(cd "$APP/../.." && pwd)
command -v sway >/dev/null && command -v qs >/dev/null || { echo "skip  sway and qs are needed"; exit 0; }
T=$(mktemp -d -t kz-apps.XXXXXX) || exit 1
pids=()
finish() {
  local p
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
  for p in "${pids[@]}"; do for _ in {1..20}; do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done; done
  rm -rf "$T"
}
trap finish EXIT
mkdir -p "$T"/{home,run,bin,apps}
chmod 700 "$T/run"
fails=0 count=0
is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}

# What would change something or reach the desktop answers no.
for c in hyprctl kaizian-shell notify-send sudo pkexec systemctl xdg-open setsid; do
  printf '#!/bin/bash\nexit 1\n' >"$T/bin/$c"; chmod +x "$T/bin/$c"
done
run_env=(env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" XDG_RUNTIME_DIR="$T/run"
         LANG=C.UTF-8 TZ=UTC USER=tester KAIZIAN_PATH="$TREE")

cat >"$T/sway.conf" <<'CONF'
output HEADLESS-1 resolution 1920x1080 position 0,0
CONF
"${run_env[@]}" WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
  sway -c "$T/sway.conf" >"$T/sway.log" 2>&1 </dev/null &
pids+=($!)
display=""
for _ in {1..50}; do
  for s in "$T"/run/wayland-*; do [[ -S $s ]] && display=${s##*/}; done
  [[ -n $display ]] && break
  sleep 0.2
done
[[ -n $display ]] || { echo "FAIL  sway did not start"; tail -5 "$T/sway.log"; exit 1; }

# The app as the package installs it: its folder, with the shell's Commons and Ui beside it.
stage() { # <app>
  mkdir -p "$T/apps/$1"
  cp -a "$TREE/apps/$1/." "$T/apps/$1/"
  ln -sfn "$TREE/base/shell/Commons" "$T/apps/$1/Commons"
  ln -sfn "$TREE/base/shell/Ui" "$T/apps/$1/Ui"
}
# Starts an app and waits for its IPC to answer; the log is $T/<app>.log.
start() { # <app> [VAR=value...]
  local app=$1; shift
  "${run_env[@]}" WAYLAND_DISPLAY="$display" QT_QPA_PLATFORM=wayland "$@" \
    qs -n -p "$T/apps/$app" >>"$T/$app.log" 2>&1 </dev/null &
  pids+=($!)
  for _ in {1..100}; do
    ipc "$app" show >/dev/null 2>&1 && return 0
    kill -0 "${pids[-1]}" 2>/dev/null || return 1
    sleep 0.1
  done
  return 1
}
ipc() { # <app> <function> [args...]
  local app=$1; shift
  "${run_env[@]}" WAYLAND_DISPLAY="$display" qs -p "$T/apps/$app" ipc call "$app" "$@"
}
# Every line Quickshell logged as a QML warning or error, its own start-up lines left out.
# Left out: what this sandbox lacks on purpose (Hyprland, the session bus), and the
# lock screen preview trying the user's copy of the lock screen before Kaizian's.
problems() { # <log>
  sed 's/\x1b\[[0-9;]*m//g' "$1" | grep -E 'WARN|ERROR|qml:|\.qml:[0-9]+' \
    | grep -vE 'INFO|HYPRLAND_INSTANCE_SIGNATURE is unset|Could not connect to DBus|/home/\.config/kaizian/plugins/org\.kaizian\.lockscreen/LockHost\.qml\[-1:-1\]: No such file' || true
}

apps=("$@")
(( ${#apps[@]} )) || apps=(settings welcome)
for app in "${apps[@]}"; do
  echo "== $app"
  stage "$app"
  [[ $app == welcome && ! -d $T/apps/settings ]] && stage settings
  start "$app"; is "$app starts and answers its IPC" 0 "$?"
  if [[ $app == settings ]]; then
    pages=$(sed -n 's/^ *case "\([a-z.-]*\)": return "sections\/.*/\1/p' "$APP/SettingsWindow.qml")
    opened=0 missed=""
    for page in $pages; do
      # A page for an app that is not installed is refused by name: opened at start instead.
      if ! ipc settings showPage "$page" >/dev/null 2>&1 || [[ $(ipc settings rows | jq -r .page) != "$page" ]]; then
        ipc settings close >/dev/null 2>&1; sleep 0.5
        start settings KAIZIAN_SETTINGS_PAGE="$page"
      fi
      ready=""
      for _ in {1..50}; do
        ready=$(ipc settings rows 2>/dev/null | jq -r 'select(.page == "'"$page"'") | .pageReady')
        [[ $ready == true ]] && break
        sleep 0.1
      done
      if [[ $ready == true ]]; then opened=$((opened + 1)); else missed+=" $page"; fi
      sleep "${QML_SMOKE_PAGE_WAIT:-1}"
    done
    is "every page opens ($(wc -w <<<"$pages"))" "$(wc -w <<<"$pages") " "$opened$missed "
    # A name that is no page: a running window stays where it is, and a start opens the
    # Overview (it once showed Herdr's page with the Overview lit in the rail).
    before=$(ipc settings rows | jq -r .page)
    ipc settings showPage no-such-page >/dev/null 2>&1; sleep 0.5
    is "an unknown page leaves the open window where it was" "$before" "$(ipc settings rows | jq -r .page)"
    ipc settings close >/dev/null 2>&1; sleep 0.5
    start settings KAIZIAN_SETTINGS_PAGE=no-such-page; sleep 1
    is "an unknown page at start opens the Overview" overview "$(ipc settings rows | jq -r .page)"
  else
    # The pages with cards, each opened at start: the default apps come from the menu
    # through Settings' helper.
    sleep 3
    for page in layout browser editor dictation agent; do
      ipc welcome close >/dev/null 2>&1; sleep 0.5
      start welcome KAIZIAN_WELCOME_PAGE="$page" KAIZIAN_PATH="$TREE/base" KAIZIAN_SETTINGS_DIR="$T/apps/settings"
      sleep 3
    done
  fi
  is "$app logs no QML warning or error" "" "$(problems "$T/$app.log")"
  ipc "$app" close >/dev/null 2>&1
done

echo
echo "$((count - fails)) of $count passed"
((fails == 0))
