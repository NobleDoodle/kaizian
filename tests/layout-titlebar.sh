#!/usr/bin/env bash
# Title bar buttons and System Layout presets: each preset sets the buttons' corner and style
# (macOS: left, circles), a change by hand stays until the next preset, `kaizian-layout state`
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
lua=$HOME/.config/hypr/omacontrol.lua

tb() { "$layout" state | jq -c '.titleBar | [.corner, .style, (.buttons | join(","))]'; }
table() { grep -o 'kaizian_titlebars = {.*}' "$lua" 2>/dev/null; }

is "nothing set: right, Kaizian, close, minimize and maximize" '["right","kaizian","close,minimize,maximize"]' "$(tb)"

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
is "a preset's defaults go out of omacontrol.lua again" 'kaizian_titlebars = { minimize = false, tile = true }' "$(table)"

bad=""
for kv in "corner top" "style windows" "style" "buttons close,shade" "shape round"; do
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

echo
((failures == 0)) && echo "layout-titlebar: all passed" || { echo "layout-titlebar: $failures failed" >&2; exit 1; }
