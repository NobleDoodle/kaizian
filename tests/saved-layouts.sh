#!/usr/bin/env bash
# Saved layouts (`kaizian-layout save|load|saved|delete|rename`): what is saved comes back as it
# was, a widget that is no longer installed is left off and named, bad names are refused, an
# existing layout is only replaced with --force, and "current" says a preset, a saved layout or
# custom. Runs in a scratch HOME with Hyprland's window mode stubbed: touches nothing of the
# running desktop. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fails=0 count=0
is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}

T=$(mktemp -d) || exit 1
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/kaizian"
# The window mode, kept in a file instead of Hyprland; each call's arguments in another, to
# tell the default alone from every workspace (--all).
cat >"$T/bin/kaizian-hyprland-workspace-layout-default" <<STUB
#!/bin/bash
if ((\$#)); then echo "\${@: -1}" >"$T/mode"; echo "\$*" >"$T/mode-call"; else cat "$T/mode" 2>/dev/null || echo dwindle; fi
STUB
# Hyprland itself, for Settings' writes (title bar buttons a preset or a layout sets).
printf '#!/bin/sh\nexit 0\n' >"$T/bin/hyprctl"
chmod +x "$T/bin"/*
# The plugins an installed system has: the shell's own and Kaizian's packaged ones.
ln -s "$REPO/base/shell" "$T/kaizian/shell"
ln -s "$REPO/plugins" "$T/kaizian/plugins"

export HOME=$T/home XDG_CONFIG_HOME=$T/home/.config XDG_STATE_HOME=$T/home/.local/state
# Settings from this tree: the title bar buttons are written through it.
export KAIZIAN_PATH=$T/kaizian KAIZIAN_SETTINGS_DIR=$REPO/apps/settings PATH=$T/bin:/usr/bin:/bin
sj=$XDG_CONFIG_HOME/kaizian/shell.json
lj=$XDG_STATE_HOME/kaizian/layout.json
dir=$XDG_CONFIG_HOME/kaizian/layouts
marker=$HOME/.local/state/kaizian/toggles/ai-off
kl() { bash "$REPO/bin/kaizian-layout" "$@"; }
mkdir -p "$(dirname "$sj")"
echo '{"version":1,"idle":{"lock":600},"appearance":{"gradient":true}}' >"$sj"

echo "== Presets read as current"
presets=$(kl state | jq -r '.presets[].id')
for p in $presets; do
  kl apply "$p"
  is "$p applied is current" "$p" "$(kl current)"
  kl save "probe $p" >/dev/null
  is "$p has every widget installed" "[]" "$(kl saved | jq -c '.[0].missing')"
  kl delete "probe $p"
done
mkdir -p "$(dirname "$marker")" && echo '{}' >"$marker"
for p in $presets; do kl apply "$p"; is "$p applied with AI off is current" "$p" "$(kl current)"; done
rm -f "$marker"
kl apply macos
kl bar floating false
is "bar style is not part of a preset" macos "$(kl current)"
kl pin org.example.App
is "nor are the pins" macos "$(kl current)"
kl dock position left
is "a dock moved is custom" custom "$(kl current)"
is "the state says so" '{"kind":"custom","id":""}' "$(kl state | jq -c .active)"

echo "== Save and load, round trip"
kl apply win11
kl dock enabled true; kl dock position right; kl dock icon-size 52; kl taskbar show-labels true
kl bar floating false; kl bar icon-size large; kl window-mode floating
jq '.bar.layout.right |= map(if .id == "kaizian.clock" then .format = "HH:mm" else . end)' "$sj" >"$T/x" && cp "$T/x" "$sj"
bar_before=$(jq -cS '{bar, menu}' "$sj"); lay_before=$(jq -cS 'del(.loaded)' "$lj")
is "save prints the slug" my-desk "$(kl save 'My  Desk')"
is "the file is versioned and named" '[1,"My Desk","win11","floating"]' "$(jq -c '[.version, .name, .preset, .windowMode]' "$dir/my-desk.json")"
is "a layout just saved is current" saved:my-desk "$(kl current)"
kl apply kaizian; kl window-mode dwindle
is "another preset replaced it" kaizian "$(kl current)"
kl load 'my desk'; rc=$?
is "load by name exits 0" 0 "$rc"
is "the bar and menu come back identical" "$bar_before" "$(jq -cS '{bar, menu}' "$sj")"
is "the dock and taskbar come back identical" "$lay_before" "$(jq -cS 'del(.loaded)' "$lj")"
is "the window mode comes back" floating "$(cat "$T/mode")"
is "to every workspace" "--all floating" "$(cat "$T/mode-call")"
is "what else shell.json holds is kept" '[600,true]' "$(jq -c '[.idle.lock, .appearance.gradient]' "$sj")"
is "the loaded layout is current" saved:my-desk "$(kl current)"
is "and active in the state" '{"kind":"saved","id":"my-desk"}' "$(kl state | jq -c .active)"
kl load my-desk
is "load by slug" saved:my-desk "$(kl current)"
kl taskbar show-labels false
is "a change after loading is no longer it" custom "$(kl current)"
kl load my-desk
is "loading again" saved:my-desk "$(kl current)"
kl window-mode dwindle
is "a window mode change too" custom "$(kl current)"
is "window-mode alone sets the default" dwindle "$(cat "$T/mode-call")"
kl load my-desk; kl window-mode scrolling --all
is "window-mode --all, every workspace" "--all scrolling" "$(cat "$T/mode-call")"
kl window-mode --all floating
is "the flag first" "--all floating" "$(cat "$T/mode-call")"
kl load my-desk
is "loading with the mode already the default still sets every workspace" "--all floating" "$(cat "$T/mode-call")"
kl window-mode dwindle --every >/dev/null 2>&1; rc=$?
is "another flag is refused" "2 floating" "$rc $(cat "$T/mode")"
kl window-mode sideways --all >/dev/null 2>&1; rc=$?
is "so is another mode" "2 floating" "$rc $(cat "$T/mode")"
is "no temporary file left" "" "$(find "$dir" "$(dirname "$sj")" "$(dirname "$lj")" -name '.tmp-*')"

echo "== A widget no longer installed"
jq '.bar.layout.left += [{"id":"someone.gone"}] | .bar.layout.right |= map(if .id == "org.kaizian.pocket" then .members += ["someone.gone"] else . end)' \
  "$dir/my-desk.json" >"$T/x" && cp "$T/x" "$dir/my-desk.json"
is "the list names it" '["someone.gone"]' "$(kl saved | jq -c '.[] | select(.id == "my-desk") | .missing')"
err=$(kl load my-desk 2>&1 >/dev/null); rc=$?
is "load still exits 0" 0 "$rc"
is "and says what it left off" "kaizian-layout: not installed, left off the bar: someone.gone" "$err"
is "it is not on the bar" 0 "$(jq '[.bar.layout[][] | select(.id == "someone.gone")] | length' "$sj")"
is "nor in a Pocket" '["kaizian.tailscale","kaizian.tray"]' "$(jq -c '.bar.layout.right[] | select(.id == "org.kaizian.pocket") | .members' "$sj")"
is "the saved file keeps it" 1 "$(jq '[.bar.layout.left[] | select(.id == "someone.gone")] | length' "$dir/my-desk.json")"

echo "== Names"
before=$(ls "$dir")
for bad in "" "   " "$(printf 'x%.0s' {1..49})" "macOS" "Windows 11" "!!!" "$(printf 'a\001b')"; do
  kl save "$bad" 2>/dev/null; is "'$bad' is refused" 2 "$?"
done
is "nothing was written" "$before" "$(ls "$dir")"
is "a name in another script still has a slug" buro "$(kl save 'Büro')"
kl save 'my desk' </dev/null >/dev/null 2>"$T/err"; rc=$?
is "an existing name is not replaced without --force" 3 "$rc"
is "and says how" yes "$(grep -q -- '--force' "$T/err" && echo yes)"
is "--force replaces it" my-desk "$(kl save 'My Desk' --force)"
is "--force first works too" my-desk "$(kl save --force 'My Desk')"
kl load nothing-here 2>/dev/null; is "loading a layout that is not there fails" 1 "$?"
echo '{"version":1,"name":"Broken"' >"$dir/broken.json"
shell_before=$(cat "$sj")
kl load broken 2>/dev/null; is "a file that cannot be read is not loaded" 1 "$?"
is "and shell.json is untouched" "$shell_before" "$(cat "$sj")"
is "the list shows it as broken" true "$(kl saved | jq '.[] | select(.id == "broken") | .broken')"
kl delete broken

echo "== Rename and delete"
kl load my-desk 2>/dev/null
is "rename prints the new slug" work "$(kl rename 'My Desk' Work)"
is "the old file is gone" no "$([[ -e $dir/my-desk.json ]] && echo yes || echo no)"
is "the loaded one follows the rename" saved:work "$(kl current)"
is "a change of case keeps the file" work "$(kl rename work WORK)"
is "and the new name" WORK "$(jq -r .name "$dir/work.json")"
kl rename work buro 2>/dev/null; is "renaming onto another layout is refused" 3 "$?"
kl rename work macos 2>/dev/null; is "renaming to a preset's name is refused" 2 "$?"
is "the menu rows" "$(printf 'Büro\tburo\twork\nWORK\twork\twork')" "$(kl saved --menu)"
kl delete WORK
is "delete takes the file" no "$([[ -e $dir/work.json ]] && echo yes || echo no)"
is "and it is no longer current" no "$([[ $(kl current) == saved:* ]] && echo yes || echo no)"
kl delete work 2>/dev/null; is "deleting twice fails" 1 "$?"
is "the rest stay" '["buro"]' "$(kl saved | jq -c 'map(.id)')"

echo "== AI off"
kl apply macos
kl save 'With agents' >/dev/null
echo '{}' >"$marker"
kl apply macos
kl save 'AI off' >/dev/null
is "a layout saved with AI off keeps the Agents widget's place" 5 \
  "$(jq '.bar.layout.right | map(.id) | index("kaizian.agents")' "$dir/ai-off.json")"
kl load with-agents
is "loaded with AI off, the widget stays off" 0 "$(jq '[.bar.layout[][] | select(.id == "kaizian.agents")] | length' "$sj")"
is "and its place is remembered" '{"section":"right","index":5}' "$(jq -c . "$marker")"
is "and it is current" saved:with-agents "$(kl current)"
rm -f "$marker"
kl load ai-off
is "loaded with AI on, it is back in its place" 5 "$(jq '.bar.layout.right | map(.id) | index("kaizian.agents")' "$sj")"

echo "== Title bar buttons"
# Kept and put back once the title bar hooks report them (Settings > Windows).
if [[ -n $(kl state | jq -r '.titleBar.corner // empty') ]]; then
  kl apply macos; kl save 'Mac buttons' >/dev/null
  is "a layout keeps the corner and style" '["left","circles"]' "$(jq -c '.titleBar | [.corner, .style]' "$dir/mac-buttons.json")"
  kl apply kaizian
  is "another preset moved them" '["right","kaizian"]' "$(kl state | jq -c '.titleBar | [.corner, .style]')"
  kl load 'mac buttons'
  is "loading puts them back" '["left","circles"]' "$(kl state | jq -c '.titleBar | [.corner, .style]')"
  is "and it is current" saved:mac-buttons "$(kl current)"
  kl delete mac-buttons
else
  echo "skip  title bar buttons: nothing in this tree reports them yet"
fi

echo "== The state document"
is "state has the saved list and the title bar" '["array","object"]' "$(kl state | jq -c '[(.saved | type), (.titleBar | type)]')"
is "a card's fields" '["buro","Büro","Windows 11","bottom",true,false]' \
  "$(kl saved | jq -c '.[] | select(.id == "buro") | [.id, .name, .presetName, .bar.position, .bar.taskbar, .broken]')"

echo "$count checks, $fails failed"
((fails == 0))
