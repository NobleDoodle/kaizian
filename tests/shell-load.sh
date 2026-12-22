#!/bin/bash
# Load the whole shell, Kaizian's packaged plugins included, in a headless sway
# with a scratch HOME and runtime folder, and fail on any QML error or a
# desktop that never gets ready (the bar built, the plugins scanned).
#   tests/shell-load.sh [--keep]     needs sway and quickshell
# A plugin that fails to load (a service, panel or bar) fails it too, as does
# any QML syntax error the log reports (tests/shell-load-selftest.sh proves it).
#   KAIZIAN_SUMMON="kaizian.agents kaizian.clock" also opens those panels, and
#   their QML errors count too.
# Kaizian's commands are not on PATH, so every one the shell runs fails to
# start, and no D-Bus is reachable: it changes nothing outside the scratch
# folder. The polkit agent's system bus is pointed at nothing for the same
# reason.
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
for tool in sway quickshell; do
  command -v "$tool" >/dev/null 2>&1 || { echo "skip: $tool is not installed"; exit 0; }
done

scratch=$(mktemp -d -t kz-shell.XXXXXX)
[[ ${1:-} == --keep ]] && echo "scratch: $scratch" || trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/home" "$scratch/kaizian"
mkdir -m 700 "$scratch/run"
printf '\x89PNG\r\n\x1a\n' >"$scratch/still.png"
# KAIZIAN_PATH as a package installs it: base/ with the plugins beside the shell.
for entry in "$repo"/base/*; do ln -s "$entry" "$scratch/kaizian/"; done
# Kaizian's plugins, plus the fixtures in tests/fixtures/shell-plugins, which the
# account's shell.json (the shipped one) turns on.
mkdir "$scratch/kaizian/plugins"
# KAIZIAN_EXTRA_PLUGINS names more plugin folders to install and turn on
# (tests/shell-load-selftest.sh plants a broken one).
extra_ids=()
for plugin in "$repo"/plugins/*/ "$repo"/tests/fixtures/shell-plugins/*/ ${KAIZIAN_EXTRA_PLUGINS:-}; do
  ln -s "${plugin%/}" "$scratch/kaizian/plugins/"
done
for plugin in ${KAIZIAN_EXTRA_PLUGINS:-}; do extra_ids+=("$(jq -r .id "$plugin/manifest.json")"); done
mkdir -p "$scratch/home/.config/kaizian" "$scratch/home/.local/state/kaizian/current"
jq '.plugins += [{id: "org.kaizian.test-auth", word: "configured"}] + [$ARGS.positional[] | {id: .}]' \
  "$repo/base/config/kaizian/shell.json" --args "${extra_ids[@]}" >"$scratch/home/.config/kaizian/shell.json"

shell_qml="$repo/base/shell/shell.qml"
cat >"$scratch/inner.sh" <<INNER
#!/bin/bash
QT_QPA_PLATFORM=wayland KAIZIAN_PATH="$scratch/kaizian" KAIZIAN_SESSION_ID=kz-shell-load \
  quickshell --no-duplicate -p "$shell_qml" >"$scratch/shell.log" 2>&1 &
shell=\$!
ready=false
for _ in \$(seq 1 40); do
  sleep 0.5
  answer=\$(timeout 5 quickshell ipc -p "$shell_qml" call shell desktopReady 2>&1)
  echo "\$answer" >>"$scratch/ipc.log"
  if [[ \$answer == true ]]; then ready=true; break; fi
done
echo "\$ready" >"$scratch/ready"
timeout 5 quickshell ipc -p "$shell_qml" call shell listPlugins >"$scratch/plugins.json" 2>/dev/null
for id in ${KAIZIAN_SUMMON:-}; do
  echo "summon \$id: \$(timeout 5 quickshell ipc -p "$shell_qml" call shell summon "\$id" '{}' 2>&1)" >>"$scratch/ipc.log"
  sleep 2
  timeout 5 quickshell ipc -p "$shell_qml" call shell hide "\$id" >/dev/null 2>&1
done
timeout 5 quickshell ipc -p "$shell_qml" call shell switchBackground "$scratch/still.png" >"$scratch/switch" 2>&1
sleep 1
timeout 5 quickshell ipc -p "$shell_qml" call shell selectedBackground >>"$scratch/switch" 2>&1
timeout 5 quickshell ipc -p "$shell_qml" call shell toggleBarTransparency >"$scratch/toggle" 2>/dev/null
sleep 1
kill \$shell; wait \$shell
swaymsg exit
INNER
chmod +x "$scratch/inner.sh"
printf 'output HEADLESS-1 resolution 1920x1080\nexec %s\n' "$scratch/inner.sh" >"$scratch/sway.conf"

env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$scratch/home" XDG_RUNTIME_DIR="$scratch/run" \
    XDG_CONFIG_HOME="$scratch/home/.config" XDG_DATA_HOME="$scratch/home/.local/share" \
    XDG_STATE_HOME="$scratch/home/.local/state" XDG_CACHE_HOME="$scratch/home/.cache" \
  DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
  WLR_RENDERER=pixman timeout 90 sway -c "$scratch/sway.conf" >"$scratch/sway.log" 2>&1

failed=0
errors=$(sed 's/\x1b\[[0-9;]*m//g' "$scratch/shell.log" \
  | grep -iE 'TypeError|ReferenceError|SyntaxError|Syntax error|Expected token|Unexpected token|is not a function|Cannot (read|assign)|unavailable|is not a type|failed to load|load failed for|is not installed|not found|Binding loop' \
  | grep -v 'binary could not be found' | sort -u)
if [[ -n $errors ]]; then
  echo "not ok - QML errors:"
  printf '%s\n' "$errors" | head -40
  failed=1
else
  echo "ok - no QML errors"
fi
if [[ $(cat "$scratch/ready" 2>/dev/null) == true ]]; then
  echo "ok - the desktop got ready"
else
  echo "not ok - the desktop never got ready"
  failed=1
fi
bars=$(jq -r '.[] | select(.enabled and (.kinds | index("bar"))) | .id' "$scratch/plugins.json" 2>/dev/null)
if [[ $bars == "${KAIZIAN_EXPECT_BAR:-kaizian.bar}" ]]; then
  echo "ok - the bar is $bars"
else
  echo "not ok - the enabled bar is '${bars//$'\n'/ }', not ${KAIZIAN_EXPECT_BAR:-kaizian.bar}"
  failed=1
fi
background=$(jq -r '.bar.background // empty' "$scratch/home/.config/kaizian/shell.json" 2>/dev/null)
if [[ $(cat "$scratch/toggle" 2>/dev/null) == ok && $background == none ]]; then
  echo "ok - toggleBarTransparency makes the opaque bar clear"
else
  echo "not ok - toggleBarTransparency answered '$(cat "$scratch/toggle" 2>/dev/null)', bar.background '$background'"
  failed=1
fi
log=$(sed 's/\x1b\[[0-9;]*m//g' "$scratch/shell.log")
if grep -q 'test-auth service: config {"id":"org.kaizian.test-auth","word":"configured"}' <<<"$log"; then
  echo "ok - a packaged service gets its own shell.json entry (pluginConfig)"
else
  echo "not ok - the test service's pluginConfig: $(grep -o 'test-auth service: .*' <<<"$log" | head -1)"
  failed=1
fi
if [[ $(grep -o 'test-auth overlay: service .*' <<<"$log" | tail -1) == "test-auth overlay: service facade" ]] \
   && ! grep -q 'test-auth overlay: service service' <<<"$log"; then
  echo "ok - an authentication service's overlay is handed its facade, never the service"
else
  echo "not ok - the test overlay was handed: $(grep -o 'test-auth overlay: service .*' <<<"$log" | tr '\n' ' ')"
  failed=1
fi
if [[ $(tr '\n' ' ' <"$scratch/switch") == "ok $scratch/still.png " ]] \
   && [[ $(readlink "$scratch/home/.local/state/kaizian/current/background") == "$scratch/still.png" ]]; then
  echo "ok - switchBackground takes the still and moves the link"
else
  echo "not ok - switchBackground: $(tr '\n' ' ' <"$scratch/switch"), link $(readlink "$scratch/home/.local/state/kaizian/current/background")"
  failed=1
fi
if [[ $(cat "$scratch/home/.local/state/kaizian/background-intro.session-id" 2>/dev/null) == kz-shell-load ]]; then
  echo "ok - a new login writes the session marker"
else
  echo "not ok - the session marker is '$(cat "$scratch/home/.local/state/kaizian/background-intro.session-id" 2>/dev/null)'"
  failed=1
fi
# listPlugins' active: loaded now. The bar in use, a service that runs, a
# widget on the bar; an overlay nobody opened is not.
loaded=$(jq -r '[.[] | select(.active) | .id] | join(" ")' "$scratch/plugins.json" 2>/dev/null)
missing="" wrong=""
for id in kaizian.bar org.kaizian.lockscreen org.kaizian.test-auth kaizian.clock org.kaizian.pocket; do
  [[ " $loaded " == *" $id "* ]] || missing+=" $id"
done
[[ " $loaded " == *" kaizian.emojis "* ]] && wrong=" kaizian.emojis"
if [[ -z $missing && -z $wrong ]]; then
  echo "ok - listPlugins marks what is loaded active"
else
  echo "not ok - listPlugins active: missing${missing:- none}, wrongly active${wrong:- none}"
  failed=1
fi
exit "$failed"
