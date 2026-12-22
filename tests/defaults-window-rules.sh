#!/usr/bin/env bash
# Window rules that must match a window another part of Kaizian opens: the captive-portal
# sign-in (default/hypr/apps/captive-portal.lua) matches the web-app window Chromium names
# after the network panel's portal URL, as kaizian-network-captive-portal finds it to close.
# Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}

url=$(sed -nE 's/^var captivePortalUrl = "([^"]+)".*/\1/p' "$REPO/base/shell/plugins/panels/network/Model.js")
is "the network panel names its portal URL" yes "$([[ -n $url ]] && echo yes)"
host=${url#*://}; host=${host%%/*}
# Chromium's web-app class: chrome-<host>__<path>-<profile>.
class="chrome-${host}__nm-Default"
rule=$(sed -nE 's/^local captive_portal = "(.*)"$/\1/p' "$REPO/base/default/hypr/apps/captive-portal.lua")
matches=$(python3 -I -c 'import re, sys; print("yes" if re.search(sys.argv[1].replace("\\\\", "\\"), sys.argv[2]) else "no")' "$rule" "$class")
is "the captive-portal rule ($rule) matches the portal's window ($class)" yes "$matches"

echo "defaults-window-rules: $failures failure(s)"
(( failures == 0 ))
