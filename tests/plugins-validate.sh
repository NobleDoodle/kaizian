#!/usr/bin/env bash
# Every plugin Kaizian ships passes kaizian-plugin-validate, as packaged first-party plugins
# (--first-party: their reserved kaizian.* and org.kaizian.* ids are theirs to use).
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d -t kz-plugins-validate.XXXXXX)
trap 'rm -rf "$T"' EXIT
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"

# The plugin folders git tracks: a stale folder left on a developer's disk is no plugin of Kaizian's.
mapfile -t plugins < <(git -C "$REPO" ls-files -- 'plugins/*/*' | cut -d/ -f1-2 | sort -u)
n=0 fails=0
for p in "${plugins[@]}"; do
    d=$REPO/$p/
    n=$((n + 1))
    if out=$("$REPO/base/bin/kaizian-plugin-validate" --first-party "$d" 2>&1); then echo "ok    ${d%/}"
    else echo "FAIL  ${d%/}: $out"; fails=$((fails + 1)); fi
done
((n)) || { echo "plugins-validate: no plugins found" >&2; exit 1; }
echo "$n plugins, $fails failed"
((fails == 0))
