#!/usr/bin/env bash
# No AI and the bar: with AI off (`kaizian-ai off`), applying any System Layout or restoring the
# default bar leaves the Agents widget off the bar and records where it belongs, so `kaizian-ai on`
# puts it back; with AI on, every layout that has the widget keeps it. Runs in a scratch HOME with
# the shell and Hyprland stubbed out: touches nothing of the running desktop. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
pass() { echo "ok    $*"; }
flunk() { echo "FAIL  $*" >&2; failures=$((failures + 1)); }

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$work"
stubs=$work/stubs; mkdir -p "$stubs"
for s in kaizian-shell hyprctl kaizian-plugin-catalog kaizian-hyprland-workspace-layout-default; do
    printf '#!/bin/sh\nexit 0\n' >"$stubs/$s"
done
for s in kaizian-runs-dropbox kaizian-runs-tailscale; do printf '#!/bin/sh\nexit 1\n' >"$stubs/$s"; done
chmod +x "$stubs"/*

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_STATE_HOME=$work/home/.local/state
export KAIZIAN_PATH=$REPO/base PATH=$stubs:$REPO/base/bin:$PATH
marker=$HOME/.local/state/kaizian/toggles/ai-off
shell_json=$XDG_CONFIG_HOME/kaizian/shell.json
layout=$REPO/bin/kaizian-layout
mkdir -p "$(dirname "$marker")" "$(dirname "$shell_json")"

# The widget's place, as kaizian-ai records it when AI is turned off.
widget_place() {
    jq -c '[.bar.layout // {} | to_entries[] | .key as $s | .value | to_entries[]
            | select(.value.id == "kaizian.agents") | {section: $s, index: .key}][0] // {}' "$shell_json"
}
declare -A places
agents_on_bar() { jq -e '[.bar.layout[]? | arrays[] | objects | .id] | index("kaizian.agents") != null' "$shell_json" >/dev/null; }
preset_has_agents() { grep -q . <<<"$(sed -n "/\"id\": \"$1\"/,/\"dock\":/p" "$layout" | grep -F '"kaizian.agents"')"; }
presets=$(python3 -c 'import json,sys; print(" ".join(p["id"] for p in json.load(sys.stdin)["presets"]))' \
    < <(HOME=$HOME "$layout" state))
[[ -n $presets ]] || { echo "no presets from kaizian-layout state" >&2; exit 1; }

# AI on: a layout that has the widget shows it.
rm -f "$marker"
for p in $presets; do
    "$layout" apply "$p" || { flunk "apply $p (AI on) failed"; continue; }
    if preset_has_agents "$p"; then
        agents_on_bar && pass "AI on: $p shows Agents" || flunk "AI on: $p lost Agents"
        places[$p]=$(widget_place)
    else
        agents_on_bar && flunk "AI on: $p shows Agents it does not have" || pass "AI on: $p has no Agents"
    fi
done

# AI off: no layout shows it, and the marker holds this layout's place for it.
echo '{"section":"right","index":0}' >"$marker"
for p in $presets; do
    "$layout" apply "$p" || { flunk "apply $p (AI off) failed"; continue; }
    agents_on_bar && flunk "AI off: $p put Agents back on the bar" || pass "AI off: $p leaves Agents off"
    place=$(jq -c . "$marker" 2>/dev/null)
    if preset_has_agents "$p"; then
        want=${places[$p]}
        [[ $place == "$want" ]] && pass "AI off: $p keeps Agents' place $place" || flunk "AI off: $p marker $place, want $want"
    else
        [[ $place == "{}" ]] && pass "AI off: $p has no place for Agents" || flunk "AI off: $p marker $place, want {}"
    fi
    [[ $("$REPO/base/bin/kaizian-toggle-enabled" ai-off && echo off) == off ]] || flunk "AI off: marker gone after $p"
done

# The default bar (Update > Config > Shell, `kaizian-bar defaults`) honors No AI too.
kaizian-bar defaults >/dev/null || flunk "kaizian-bar defaults (AI off) failed"
agents_on_bar && flunk "AI off: default bar put Agents back" || pass "AI off: default bar leaves Agents off"
[[ $(jq -r '.section // empty' "$marker") == right ]] && pass "AI off: default bar records Agents' place $(jq -c . "$marker")" \
    || flunk "AI off: default bar marker $(jq -c . "$marker")"
rm -f "$marker"
kaizian-bar defaults >/dev/null || flunk "kaizian-bar defaults (AI on) failed"
agents_on_bar && pass "AI on: default bar shows Agents" || flunk "AI on: default bar lost Agents"

((failures == 0)) && echo "all passed" || { echo "$failures failed" >&2; exit 1; }
