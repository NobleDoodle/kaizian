#!/usr/bin/env bash
# Shadows are the Shadows switch's (Settings > Effects) and the theme's: a floating workspace
# once turned them on whenever they were off, so the switch could not turn them off while
# anything floated. No default Hyprland Lua but looknfeel.lua (and its CPU-session lighter
# copy) sets them, and nothing turns them on.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail=0
on=$(grep -rnE 'shadow *= *\{[^}]*enabled *= *true' "$REPO/base/default/hypr" | grep -vE '/looknfeel\.lua:' || true)
[[ -z $on ]] || { echo "FAIL  shadows turned on outside looknfeel.lua:"; echo "$on"; fail=1; }
forced=$(grep -rnE 'shadow.*enabled.*true|no_shadow' "$REPO/base/default/hypr/workspace-modes.lua" || true)
[[ -z $forced ]] || { echo "FAIL  workspace-modes.lua still sets shadows:"; echo "$forced"; fail=1; }
echo "floating-shadows: $([[ $fail == 0 ]] && echo ok || echo failed)"
exit $fail
