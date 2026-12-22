#!/bin/bash
# tests/run.sh: checks Welcome's reader (bin/welcome-state) in a scratch HOME with a PATH of
# stand-ins, so nothing on this machine is read, launched or changed.
set -u
APP=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TREE=$(cd "$APP/../.." && pwd)
T=$(mktemp -d -t kz-apps.XXXXXX) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T"/{bin,home,run}
chmod 700 "$T/run"
fails=0 count=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}
ws() {
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" USER=tester LANG=C.UTF-8 \
    KAIZIAN_PATH="$TREE/base" KAIZIAN_SETTINGS_DIR="$TREE/apps/settings" bash "$APP/bin/welcome-state" "$@"
}

for c in kaizian-live-session kaizian-install-ai-cli kaizian-install-openclaw-cli kaizian-ai kaizian-hw-fingerprint \
         kaizian-default-agent kaizian-hyprland-workspace-layout-default nm-online hyprctl kaizian-shell; do
  stub "$c" 'exit 1'
done
stub kaizian-layout 'echo "{}"'
for c in browser files terminal shell editor media image dictation; do stub "kaizian-default-$c" 'exit 1'; done
stub kaizian-setup-tailscale 'exit 1'

echo "== The whole state is one JSON document"
is "parses" object "$(ws | jq -r type)"
is "steps alone" '{"live":false}' "$(ws steps | jq -c .)"

echo "== Answers that are not plain words stay inside their strings"
stub kaizian-default-shell $'printf \'fi"sh\\\\\\\\x\\tq\\n\''
printf '%s\n' 'tester:x:1000:1000:Ann "The" O\Brien,,,:/home/tester:/bin/bash' >"$T/passwd"
stub getent "cat '$T/passwd'"
out=$(ws)
is "still parses" object "$(jq -r type <<<"$out" 2>/dev/null)"
is "the shell's answer, whole" $'fi"sh\\\\x\tq' "$(jq -r .shell.current <<<"$out" 2>/dev/null)"
is "the user's name, whole" 'Ann "The" O\Brien' "$(jq -r .user <<<"$out" 2>/dev/null)"

echo "== Default apps: the Setup menu's groups, as Settings reads them"
for c in browser files terminal editor media image dictation; do stub "kaizian-default-$c" 'exit 1'; done
stub kaizian-default-editor 'echo zeditor'
stub zen-browser 'exit 0'
out=$(ws)
settings_groups=$(env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" KAIZIAN_PATH="$TREE/base" \
  bash "$TREE/apps/settings/bin/settings-helper" state groups)
is "each group as Settings shows it: the menu's entries, in its order" \
  "$(jq -c '[.groups | (.browser, .files, .terminal, .editor, .media, .image, .dictation) | [.items[] | [.id, .label]]]' <<<"$settings_groups")" \
  "$(jq -c '[(.browser, .files, .terminal, .editor, .media, .image, .dictation) | [.options[] | [.id, .label]]]' <<<"$out")"
is "Sublime Text by the menu: its label and the argument kaizian-default-editor takes" '{"id":"sublime","label":"Sublime Text","arg":"sublime_text"}' \
  "$(jq -c '.editor.options[] | select(.id == "sublime")' <<<"$out")"
is "current by the menu's own check (zeditor is Zed)" zed "$(jq -r .editor.current <<<"$out")"
is "installed by its program (zen-browser, microsoft-edge-stable)" \
  "true $(PATH="$T/bin:/usr/bin:/bin" command -v microsoft-edge-stable >/dev/null && echo true || echo false)" \
  "$(jq -r '[.browser.installed.zen, .browser.installed.edge] | map(tostring) | join(" ")' <<<"$out")"
is "dictation off is the menu's Off" off "$(jq -r .dictation.current <<<"$out")"
is "the shell and Tailscale, which the menu has no group for, as before" '["fish","zsh","bash"] ["tailscale"]' \
  "$(jq -c '.shell.installed | keys_unsorted' <<<"$out") $(jq -c '.tailscale.installed | keys_unsorted' <<<"$out")"

echo "== kaizian-welcome: one window"
kw() { env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" KAIZIAN_WELCOME_DIR="$APP" QS_RUNNING="${QS_RUNNING:-1}" bash "$APP/kaizian-welcome" "$@"; }
stub qs 'echo "qs $*" >>'"'$T/calls'"'; [[ $* == *"ipc call welcome show"* ]] && exit ${QS_RUNNING:-1}; exit 0'
stub kaizian-hyprland-focus-app 'echo "focus $*" >>'"'$T/calls'"
rm -f "$T/calls"; QS_RUNNING=0 kw
is "already open: shown and brought to the front, no second copy" "qs -p $APP ipc call welcome show|focus ^kaizian-welcome\$" \
  "$(paste -sd'|' "$T/calls")"
rm -f "$T/calls"; kw
is "not open: started" "qs -p $APP ipc call welcome show|qs -n -p $APP" "$(paste -sd'|' "$T/calls")"
mkdir -p "$T/home/.local/state/kaizian"; touch "$T/home/.local/state/kaizian/welcome-done"
rm -f "$T/calls"; kw --first-run
is "first run, already finished: nothing" "" "$(cat "$T/calls" 2>/dev/null)"

echo
echo "$((count - fails)) of $count passed"
((fails == 0))
