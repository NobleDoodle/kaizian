#!/bin/bash
# base/shell/services/icon-index.sh: which file the shell draws for an icon name.
#   tests/icon-index.sh       runs in a scratch HOME
set -uo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
m=$(mktemp -d -t kz-shell.XXXXXX)
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$m"
trap 'rm -rf "$m"' EXIT
failures=0
is() { if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: expected [$2], got [$3]"; failures=$((failures + 1)); fi; }

share=$m/share
fallback=$m/kaizian/applications/icons
mkdir -p "$share/icons/hicolor/256x256/apps" "$share/icons/hicolor/scalable/apps" "$fallback" \
  "$XDG_DATA_HOME/icons/hicolor/scalable/apps"
touch "$fallback/kaizian-agent-pi.png" "$fallback/kaizian-browser.png" "$fallback/Docker.png"
touch "$share/icons/hicolor/256x256/apps/Docker.png" "$share/icons/hicolor/scalable/apps/firefox.svg"
touch "$XDG_DATA_HOME/icons/hicolor/scalable/apps/kaizian-browser.svg"
index() { XDG_DATA_DIRS=$share bash "$REPO/base/shell/services/icon-index.sh" "$fallback"; }
pick() { index | grep -E "/$1\.(svg|png)\$"; }

is "an icon only Kaizian ships comes from its own folder" "$fallback/kaizian-agent-pi.png" "$(pick kaizian-agent-pi)"
is "an icon set's drawn icon wins over Kaizian's own" "$XDG_DATA_HOME/icons/hicolor/scalable/apps/kaizian-browser.svg" "$(pick kaizian-browser)"
is "a theme's icon wins over Kaizian's own" "$share/icons/hicolor/256x256/apps/Docker.png" "$(pick Docker)"
is "an ordinary theme icon is still found" "$share/icons/hicolor/scalable/apps/firefox.svg" "$(pick firefox)"
is "without a fallback folder nothing breaks" "" "$(XDG_DATA_DIRS=$share bash "$REPO/base/shell/services/icon-index.sh" | grep kaizian-agent-pi)"

echo
((failures == 0)) && echo "icon-index: all passed" || { echo "icon-index: $failures failed" >&2; exit 1; }
