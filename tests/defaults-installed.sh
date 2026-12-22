#!/usr/bin/env bash
# Every system file the desktop tree carries is installed by something: base/etc by the image's
# steps (desktop_system_tuning, run into a scratch root, or a step that copies its folder), and
# base/default/systemd's units and hooks by the image or by the command that sets up the
# hardware they are for. A file nothing installs fails here instead of shipping unused.
# Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
work=$(mktemp -d -t kz-defaults.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"
root=$work/root

(
    log() { :; }
    install() {
        local args=("$@") last=$(( $# - 1 ))
        args[last]=$root${args[last]}
        command install "${args[@]}"
    }
    # shellcheck source=../chroot/desktop.sh
    source "$REPO/chroot/desktop.sh"
    KAIZIAN=$REPO/base
    desktop_system_tuning
) || { echo "FAIL  desktop_system_tuning ran" >&2; failures=$((failures + 1)); }

# What installs files: the image's steps, the commands and their install scripts, migrations.
mapfile -t installers < <(cd "$REPO" && git ls-files chroot base/bin base/install base/migrations lib bin files)
named() { # <text>: whether an installer names it
    (cd "$REPO" && grep -qF -- "$1" "${installers[@]}" 2>/dev/null)
}

while IFS= read -r f; do
    rel=${f#base/etc/}
    [[ -e $root/etc/$rel || -e $root/usr/lib/$rel ]] && continue
    named "etc/$rel" && continue
    # A folder copied whole (sudoers.d, xkb, mise/conf.d, ...): named as $KAIZIAN/etc/<folder>
    # followed by / or /. or a quote.
    found=false dir=$rel
    while [[ $dir == */* ]]; do
        dir=${dir%/*}
        if named "etc/$dir/" || named "etc/$dir\""; then found=true; break; fi
    done
    $found || { echo "FAIL  installed by nothing: $f" >&2; failures=$((failures + 1)); }
done < <(cd "$REPO" && git ls-files base/etc)

while IFS= read -r f; do
    rel=${f#base/default/}
    case $rel in
        systemd/user/*) named '"$D"/systemd/user/*' && continue ;;   # desktop_wire copies them all
    esac
    [[ -e $root/usr/lib/$rel || -e $root/etc/$rel ]] && continue
    named "default/$rel" || {
        echo "FAIL  installed by nothing: $f" >&2; failures=$((failures + 1)); }
done < <(cd "$REPO" && git ls-files base/default/systemd)

echo "defaults-installed: $failures failure(s)"
(( failures == 0 ))
