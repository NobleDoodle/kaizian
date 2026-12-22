#!/usr/bin/env bash
# The lock screen's failed-password count: the lock checks the password as the signed-in user,
# so pam_faillock must keep its count in a folder that user can write. Every faillock line
# kaizian-apply-lock writes names the lock screen's own folder; tmpfiles declares it sticky
# and writable by all; the image installs that declaration and an upgrade creates the folder.
set -uo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
DIR=/run/kaizian-lock-faillock
fail=0; pass=0
ok() { pass=$((pass + 1)); }
no() { echo "FAIL  $1"; fail=$((fail + 1)); }

lines=$(grep -E '^[-a-z]*auth.*pam_faillock\.so' "$REPO/base/bin/kaizian-apply-lock")
[[ $(grep -c . <<<"$lines") -eq 3 ]] && ok || no "kaizian-apply-lock writes three pam_faillock lines (preauth, authfail, authsucc)"
bad=$(grep -v "dir=$DIR\b" <<<"$lines")
[[ -z $bad ]] && ok || no "pam_faillock without dir=$DIR: $bad"

conf=$REPO/base/etc/tmpfiles.d/kaizian-lock-faillock.conf
grep -qE "^d[[:space:]]+$DIR[[:space:]]+1733[[:space:]]+root[[:space:]]+root" "$conf" 2>/dev/null && ok \
    || no "$conf declares $DIR as 1733 root:root"
grep -q 'etc/tmpfiles.d/kaizian-lock-faillock.conf" /etc/tmpfiles.d/kaizian-lock-faillock.conf' "$REPO/chroot/desktop.sh" && ok \
    || no "chroot/desktop.sh installs the tmpfiles declaration"
grep -q 'systemd-tmpfiles --create kaizian-lock-faillock.conf' "$REPO/debs/recipes/kaizian-desktop/debian/postinst.in" && ok \
    || no "kaizian-desktop's postinst creates the folder on upgrade"

echo "lock-faillock: $pass passed, $fail failed"
((fail == 0))
