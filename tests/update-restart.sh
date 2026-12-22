#!/usr/bin/env bash
# kaizian-update-restart --services-only, the step `kaizian update` ends with: Hyprland reloads
# its config (new default bindings; binds the removed code made at run time go) before the
# shell restarts, and a compositor whose binary was replaced is left to the reboot prompt.
# Every command it calls is a stub that records the call; nothing reaches the session.
set -uo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
scratch=$(mktemp -d -t kz-update-restart.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
test_home "$scratch"
log=$scratch/calls; stubs=$scratch/bin; mkdir -p "$stubs"
for name in kaizian-restart-hyprctl kaizian-restart-shell kaizian-restart-wifi; do
    printf '#!/bin/bash\necho "%s skip=${KAIZIAN_RELOAD_SKIP_REPLACED:-}" >>"%s"\n' "$name" "$log" >"$stubs/$name"
done
printf '#!/bin/bash\necho "$1"\n' >"$stubs/kaizian-i18n"
printf '#!/bin/bash\n[[ $1 == clear ]] && rm -f "$HOME/.local/state/kaizian/$2"\n' >"$stubs/kaizian-state"
chmod +x "$stubs"/*

fail=0; pass=0
check() { if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else echo "FAIL  $1: got [$2], want [$3]"; fail=$((fail + 1)); fi; }

PATH=$stubs:$PATH bash "$REPO/base/bin/kaizian-update-restart" --services-only >/dev/null 2>&1
check "services: Hyprland reloads, guarded, then the shell restarts" \
    "$(paste -sd'|' "$log")" "kaizian-restart-hyprctl skip=1|kaizian-restart-shell skip="

: >"$log"; mkdir -p "$HOME/.local/state/kaizian"; touch "$HOME/.local/state/kaizian/restart-wifi-required"
PATH=$stubs:$PATH bash "$REPO/base/bin/kaizian-update-restart" --services-only >/dev/null 2>&1
check "a service asked for restarts first, then the reload and the shell" \
    "$(paste -sd'|' "$log")" "kaizian-restart-wifi skip=|kaizian-restart-hyprctl skip=1|kaizian-restart-shell skip="

echo "update-restart: $pass passed, $fail failed"
((fail == 0))
