#!/usr/bin/env bash
# Screen sharing's portal (xdg-desktop-portal-hyprland) asks a picker program which screen or
# window to share. The account's ~/.config/hypr/xdph.conf may name only a picker Kaizian
# installs, or the portal has nothing to ask; migration 0032 takes the line naming a picker
# Kaizian does not ship out of an existing account's file. Runs in a scratch HOME.
# Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-defaults.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"

picker=$(sed -nE 's/^[[:space:]]*custom_picker_binary[[:space:]]*=[[:space:]]*(.*)$/\1/p' "$REPO/base/config/hypr/xdph.conf")
if [[ -n $picker ]]; then
    shipped=$(grep -cE "^$picker( |\$)" "$REPO/packages/kaizian-desktop.list")
    is "the template's picker ($picker) is a package Kaizian installs" 1 "$shipped"
else
    is "the template leaves the picker to the portal (Debian's hyprland-share-picker)" "" "$picker"
fi
is "the template still lets an app keep its share without asking again" 1 \
    "$(grep -cE '^[[:space:]]*allow_token_by_default = true$' "$REPO/base/config/hypr/xdph.conf")"

# The migration, on the file new accounts got until now.
conf=$XDG_CONFIG_HOME/hypr/xdph.conf
mkdir -p "$(dirname "$conf")" "$work/stubs"
printf '#!/bin/sh\nexit 1\n' >"$work/stubs/kaizian-cmd-present" && chmod +x "$work/stubs/kaizian-cmd-present"
migrate() { PATH=$work/stubs:$PATH bash -euo pipefail "$REPO/base/migrations/0032.sh" >/dev/null 2>&1; }
printf 'screencopy {\n    allow_token_by_default = true\n    custom_picker_binary = hyprland-preview-share-picker\n}\n' >"$conf"
migrate; is "migration 0032 runs" 0 "$?"
is "the missing picker's line goes, the rest stays" $'screencopy {\n    allow_token_by_default = true\n}' "$(cat "$conf")"
before=$(stat -c %Y.%i "$conf"); sleep 1; migrate
is "running it again changes nothing" "$before" "$(stat -c %Y.%i "$conf")"

printf 'screencopy {\n    custom_picker_binary = my-picker\n}\n' >"$conf"
migrate; is "a picker the user chose stays" "    custom_picker_binary = my-picker" "$(grep custom_picker "$conf")"

printf '#!/bin/sh\nexit 0\n' >"$work/stubs/kaizian-cmd-present"
printf 'screencopy {\n    custom_picker_binary = hyprland-preview-share-picker\n}\n' >"$conf"
migrate; is "an installed preview picker stays" 1 "$(grep -c hyprland-preview-share-picker "$conf")"

rm -f "$conf"; migrate; is "no xdph.conf: nothing to do" "0 no" "$? $([[ -e $conf ]] && echo yes || echo no)"

echo "defaults-xdph: $failures failure(s)"
(( failures == 0 ))
