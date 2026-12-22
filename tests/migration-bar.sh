#!/bin/bash
# Migration 0024: an account whose bar was Buoybar is on kaizian.bar, which it became.
#   tests/migration-bar.sh       runs in a scratch HOME; needs jq
set -uo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
m=$(mktemp -d -t kz-shell.XXXXXX)
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$m"
trap 'rm -rf "$m"' EXIT
failures=0
is() { if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: expected [$2], got [$3]"; failures=$((failures + 1)); fi; }

cfg=$m/home/.config/kaizian
migrate() {
  (cd "$REPO" && env -i PATH=/usr/bin:/bin HOME="$m/home" XDG_CONFIG_HOME="$m/home/.config" \
    XDG_DATA_HOME="$m/home/.local/share" XDG_STATE_HOME="$m/home/.local/state" XDG_CACHE_HOME="$m/home/.cache" \
    XDG_RUNTIME_DIR="$m/run" bash -euo pipefail base/migrations/0024.sh 2>&1)
}
old=io.github.nobledoodle.buoybar

mkdir -p "$cfg/layouts"
cat >"$cfg/shell.json" <<JSON
{"version": 1,
 "bar": {"id": "$old", "floating": true, "layout": {"left": [{"id": "kaizian.menu"}], "right": [{"id": "kaizian.clock", "format": "HH:mm"}]}},
 "plugins": [{"id": "$old"}, {"id": "org.kaizian.dock"}],
 "disabledPlugins": ["kaizian.camera", "$old"],
 "cloneSourceRestores": ["$old"]}
JSON
printf '{"version":1,"name":"Mine","bar":{"id":"%s","position":"left"}}\n' "$old" >"$cfg/layouts/mine.json"
migrate >/dev/null
is "the bar is kaizian.bar" kaizian.bar "$(jq -r .bar.id "$cfg/shell.json")"
is "the bar's settings and widgets stay" 'true kaizian.menu HH:mm' \
  "$(jq -r '"\(.bar.floating) \(.bar.layout.left[0].id) \(.bar.layout.right[0].format)"' "$cfg/shell.json")"
is "no entry names the old id" 0 "$(grep -c "$old" "$cfg/shell.json")"
is "other entries stay" 'org.kaizian.dock kaizian.camera' "$(jq -r '"\(.plugins[0].id) \(.disabledPlugins[0])"' "$cfg/shell.json")"
is "an emptied list goes" null "$(jq -r .cloneSourceRestores "$cfg/shell.json")"
is "a saved layout's bar is kaizian.bar" 'kaizian.bar left' "$(jq -r '"\(.bar.id) \(.bar.position)"' "$cfg/layouts/mine.json")"

before=$(stat -c %Y.%i "$cfg/shell.json"); sleep 1; migrate >/dev/null
is "running it again changes nothing" "$before" "$(stat -c %Y.%i "$cfg/shell.json")"

printf '{"version":1,"bar":{"position":"top"}}\n' >"$cfg/shell.json"
before=$(stat -c %Y.%i "$cfg/shell.json"); sleep 1; migrate >/dev/null
is "an account without the old id is left alone" "$before" "$(stat -c %Y.%i "$cfg/shell.json")"

rm -f "$cfg/shell.json"
is "an account without shell.json is fine" "The bar's id is kaizian.bar" "$(migrate)"

echo
((failures == 0)) && echo "migration-bar: all passed" || { echo "migration-bar: $failures failed" >&2; exit 1; }
