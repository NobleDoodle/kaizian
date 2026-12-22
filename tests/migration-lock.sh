#!/bin/bash
# Migration 0030: the built-in lock (kaizian.lock) is gone; the lock screen is
# org.kaizian.lockscreen, no longer a clone of it.
#   tests/migration-lock.sh       runs in a scratch HOME; needs jq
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
  (cd "$REPO" && env -i PATH=/usr/bin:/bin HOME="$HOME" XDG_CONFIG_HOME="$XDG_CONFIG_HOME" XDG_DATA_HOME="$XDG_DATA_HOME" \
    XDG_STATE_HOME="$XDG_STATE_HOME" XDG_CACHE_HOME="$XDG_CACHE_HOME" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
    bash -euo pipefail base/migrations/0030.sh 2>&1)
}

mkdir -p "$cfg"
cat >"$cfg/shell.json" <<'JSON'
{"version": 1,
 "bar": {"id": "kaizian.bar"},
 "plugins": [{"id": "org.kaizian.lockscreen", "design": "poster"}, {"id": "kaizian.lock"}],
 "disabledPlugins": ["kaizian.lock", "kaizian.camera"],
 "cloneSourceRestores": ["org.kaizian.lockscreen"]}
JSON
migrate >/dev/null
is "kaizian.lock leaves disabledPlugins and plugins[]" '["kaizian.camera"] ["org.kaizian.lockscreen"]' \
  "$(jq -c '.disabledPlugins' "$cfg/shell.json") $(jq -c '[.plugins[].id]' "$cfg/shell.json")"
is "the lock screen's settings stay" poster "$(jq -r '.plugins[0].design' "$cfg/shell.json")"
is "the lock screen is no clone to restore" null "$(jq -r .cloneSourceRestores "$cfg/shell.json")"

before=$(stat -c %Y.%i "$cfg/shell.json"); sleep 1; migrate >/dev/null
is "running it again changes nothing" "$before" "$(stat -c %Y.%i "$cfg/shell.json")"

printf '{"version":1,"disabledPlugins":["kaizian.lock"]}\n' >"$cfg/shell.json"
migrate >/dev/null
is "an emptied list goes" null "$(jq -r .disabledPlugins "$cfg/shell.json")"

rm -f "$cfg/shell.json"
is "an account without shell.json is fine" "The lock screen is no longer a clone of a built-in lock" "$(migrate)"

echo
((failures == 0)) && echo "migration-lock: all passed" || { echo "migration-lock: $failures failed" >&2; exit 1; }
