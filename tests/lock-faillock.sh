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

lines=$(grep -E '^(auth|account) .*pam_faillock\.so' "$REPO/base/bin/kaizian-apply-lock")
[[ $(grep -c . <<<"$lines") -eq 2 ]] && ok || no "kaizian-apply-lock writes two pam_faillock lines (preauth, authfail)"
bad=$(grep -v "dir=${DIR}\b" <<<"$lines")
[[ -z $bad ]] && ok || no "pam_faillock without dir=$DIR: $bad"
# authsucc checks the count again after a timed unlock and, as a normal user, fails sending its
# audit record, so the lock never lifts.
grep -q 'authsucc' <<<"$lines" && no "pam_faillock authsucc: as a normal user it keeps the lock after unlock_time" || ok
# Quickshell runs only the auth phase, so the lock screen starts the count over on a success.
grep -qF '"/usr/sbin/faillock", "--dir", "'"$DIR"'"' "$REPO/plugins/org.kaizian.lockscreen/Service.qml" \
    && grep -qF '"--reset"' "$REPO/plugins/org.kaizian.lockscreen/Service.qml" && ok \
    || no "the lock screen resets its count after a successful password"

conf=$REPO/base/etc/tmpfiles.d/kaizian-lock-faillock.conf
grep -qE "^d[[:space:]]+${DIR}[[:space:]]+1733[[:space:]]+root[[:space:]]+root" "$conf" 2>/dev/null && ok \
    || no "$conf declares $DIR as 1733 root:root"
grep -q 'etc/tmpfiles.d/kaizian-lock-faillock.conf" /etc/tmpfiles.d/kaizian-lock-faillock.conf' "$REPO/chroot/desktop.sh" && ok \
    || no "chroot/desktop.sh installs the tmpfiles declaration"
grep -q 'systemd-tmpfiles --create kaizian-lock-faillock.conf' "$REPO/debs/recipes/kaizian-desktop/debian/postinst.in" && ok \
    || no "kaizian-desktop's postinst creates the folder on upgrade"

echo "lock-faillock: $pass passed, $fail failed"
((fail == 0))
