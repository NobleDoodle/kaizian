#!/usr/bin/env bash
# Title bar buttons and System Layout presets: each preset sets the buttons' corner and style
# (macOS: left, circles in the theme's tones), a change by hand stays until the next preset, `kaizian-layout state`
# reports them for saved layouts, and `kaizian-layout titlebar` refuses what Settings would.
# Runs in a scratch HOME through Settings' own backend (apps/settings), with Hyprland and the
# shell stubbed out: touches nothing of the running desktop. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$work"
stubs=$work/stubs; mkdir -p "$stubs"
for s in kaizian-shell hyprctl kaizian-plugin-catalog kaizian-hyprland-workspace-layout-default; do
    printf '#!/bin/sh\nexit 0\n' >"$stubs/$s"
done
chmod +x "$stubs"/*

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_STATE_HOME=$work/home/.local/state
export KAIZIAN_PATH=$work/kaizian KAIZIAN_SETTINGS_DIR=$REPO/apps/settings PATH=$stubs:/usr/bin:/bin
mkdir -p "$HOME/.config/hypr" "$KAIZIAN_PATH/default/kaizian"
printf 'require("default.hypr.kaizian")\n' >"$HOME/.config/hypr/hyprland.lua"
echo '{}' >"$KAIZIAN_PATH/default/kaizian/kaizian-menu.jsonc"
layout=$REPO/bin/kaizian-layout
lua=$HOME/.config/hypr/kaizian-settings.lua

tb() { "$layout" state | jq -c '.titleBar | [.corner, .style, (.buttons | join(","))]'; }
table() { grep -o 'kaizian_titlebars = {.*}' "$lua" 2>/dev/null; }

is "nothing set: right, Kaizian, close, minimize and maximize" '["right","kaizian","close,minimize,maximize"]' "$(tb)"
is "nothing set: circles in the theme's tones" theme "$("$layout" state | jq -r .titleBar.colors)"

declare -A want=(
    [kaizian]='["right","kaizian"' [macos]='["left","circles"' [win11]='["right","kaizian"'
    [ubuntu]='["right","gnome"' [elementary]='["left","gnome"' [chromeos]='["right","kaizian"'
    [compact]='["right","kaizian"' [cinnamon]='["right","kaizian"'
)
presets=$("$layout" state | jq -r '.presets[].id')
is "every preset is covered here" "$(printf '%s\n' "${!want[@]}" | sort | xargs)" "$(sort <<<"$presets" | xargs)"
for p in $presets; do
    "$layout" apply "$p" || { is "apply $p" 0 $?; continue; }
    is "$p: corner and style" "${want[$p]},\"close,minimize,maximize\"]" "$(tb)"
done

"$layout" apply macos
is "macOS writes them where Hyprland reads them" 'kaizian_titlebars = { buttons = "left", style = "circles" }' "$(table)"
"$layout" titlebar style gnome
"$layout" titlebar buttons close,maximize,tile
"$layout" dock enabled false
"$layout" bar icon-size medium
is "set by hand, and kept through other layout changes" '["left","gnome","close,maximize,tile"]' "$(tb)"
"$layout" apply win11
is "until the next preset: corner and style follow it, the buttons shown stay" '["right","kaizian","close,maximize,tile"]' "$(tb)"
is "a preset's defaults go out of kaizian-settings.lua again" 'kaizian_titlebars = { minimize = false, tile = true }' "$(table)"

"$layout" titlebar colors classic
is "circle colors are reported and kept for saved layouts" "classic" "$("$layout" state | jq -r .titleBar.colors)"
is "red, yellow and green are stored, as they are not the default" 'kaizian_titlebars = { circles = "classic", minimize = false, tile = true }' "$(table)"
"$layout" apply macos
is "macOS: circles in the theme's tones again" '["left","circles","theme"]' "$("$layout" state | jq -c '.titleBar | [.corner, .style, .colors]')"
is "macOS: the theme's tones are the default, so not stored" "" "$(grep -o 'circles = "[a-z]*"' "$lua")"
is "macOS: the layout is macOS" macos "$("$layout" current)"
"$layout" titlebar colors classic
is "macOS with red, yellow and green is a layout of one's own" custom "$("$layout" current)"
"$layout" titlebar colors theme
"$layout" apply win11
bad=""
for kv in "corner top" "style windows" "style" "colors purple" "buttons close,shade" "shape round"; do
    # shellcheck disable=SC2086
    "$layout" titlebar $kv >/dev/null 2>&1 && bad+=" [$kv]"
done
is "bad values are refused" "" "$bad"
is "and change nothing" '["right","kaizian","close,maximize,tile"]' "$(tb)"
"$layout" titlebar buttons "" >/dev/null 2>&1
is "no buttons at all is allowed" '["right","kaizian",""]' "$(tb)"
"$layout" titlebar buttons close,minimize,maximize
is "and back: every default, so no table" "" "$(table)"

# Without Settings installed the layout still applies; the title bar is left as it is.
KAIZIAN_SETTINGS_DIR=$work/none "$layout" apply macos && is "no Settings: macOS applies, buttons unchanged" '["right","kaizian","close,minimize,maximize"]' "$(tb)"

# Migration 0014: existing homes get the kaizian-titlebars.lua that reads these settings.
m=$work/m; mkdir -p "$m/skel/.config/hypr" "$m/home/.config/hypr"
cp "$REPO/files/defaults/hypr/kaizian-titlebars.lua" "$m/skel/.config/hypr/"
migrate() { (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" HYPRLAND_INSTANCE_SIGNATURE='' bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/0014.sh | bash' 2>&1); }
home_copy=$m/home/.config/hypr/kaizian-titlebars.lua
same() { cmp -s "$home_copy" "$m/skel/.config/hypr/kaizian-titlebars.lua" && echo same || echo differs; }
for c in dc3b7a4 d481672; do
    git -C "$REPO" show "$c:files/defaults/hypr/kaizian-titlebars.lua" >"$home_copy"
    migrate >/dev/null
    is "0014: the copy shipped at $c is replaced" same "$(same)"
done
git -C "$REPO" show d481672:files/defaults/hypr/kaizian-titlebars.lua >"$home_copy"; echo '-- mine' >>"$home_copy"
out=$(migrate)
is "0014: a copy the account changed is left, with a note" "differs changed by hand" "$(same) $(grep -o 'changed by hand' <<<"$out")"
rm "$home_copy"; migrate >/dev/null
is "0014: a missing copy is installed" same "$(same)"
before=$(stat -c %Y.%i "$home_copy"); sleep 1; migrate >/dev/null
is "0014: and running it again changes nothing" "$before" "$(stat -c %Y.%i "$home_copy")"
rm "$home_copy"; ln -s "$m/skel/.config/hypr/kaizian-titlebars.lua" "$home_copy"; migrate >/dev/null
is "0014: a link is left alone" yes "$([[ -L $home_copy ]] && echo yes)"
rm "$home_copy"

# Migration 0015: copies 0014 installed take the file where Circles default to the theme's tones.
migrate() { (cd "$REPO" && HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" HYPRLAND_INSTANCE_SIGNATURE='' bash -c 'sed "s#^new=/etc/skel/#new='"$m"'/skel/#" base/migrations/0015.sh | bash' 2>&1); }
for c in dc3b7a4 a75ee46 31b1dc9; do
    git -C "$REPO" show "$c:files/defaults/hypr/kaizian-titlebars.lua" >"$home_copy"
    migrate >/dev/null
    is "0015: the copy shipped at $c is replaced" same "$(same)"
done
git -C "$REPO" show 31b1dc9:files/defaults/hypr/kaizian-titlebars.lua >"$home_copy"; echo '-- mine' >>"$home_copy"
out=$(migrate)
is "0015: a copy the account changed is left, with a note" "differs changed by hand" "$(same) $(grep -o 'changed by hand' <<<"$out")"
before=$(stat -c %Y.%i "$home_copy"); sleep 1; migrate >/dev/null
is "0015: and running it again changes nothing" "$before" "$(stat -c %Y.%i "$home_copy")"

echo
((failures == 0)) && echo "layout-titlebar: all passed" || { echo "layout-titlebar: $failures failed" >&2; exit 1; }
