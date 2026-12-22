#!/usr/bin/env bash
# Checks that every Debian package the image installs (packages/kaizian-desktop.list) and
# every one the install catalog names (packages/kaizian-catalog.list) exists in its suite
# (trixie, or trixie-backports), in a Debian 13 container.
#   tests/check-packages.sh      (PODMAN: debs/lib.sh; prints MISSING lines, exit 1 if any)
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
die() { echo "check-packages: $*" >&2; exit 1; }
# shellcheck source=../debs/lib.sh
. "$REPO/debs/lib.sh"
MAP=("$REPO"/packages/kaizian-catalog.list)
LIST=$REPO/packages/kaizian-desktop.list
apt_pkgs=$({ awk '!/^#/ && $2 == "apt" { for (i = 3; i <= NF && $i !~ /^#/; i++) print $i }' "${MAP[@]}"
    awk '!/^#/ && NF && $2 != "backports" { print $1 }' "$LIST"; } | sort -u | tr '\n' ' ')
bp_pkgs=$({ awk '!/^#/ && $2 == "bp" { for (i = 3; i <= NF && $i !~ /^#/; i++) print $i }' "${MAP[@]}"
    awk '!/^#/ && NF && $2 == "backports" { print $1 }' "$LIST"; } | sort -u | tr '\n' ' ')
# Mozilla's repository too, as the image adds it (chroot/desktop.sh): "firefox" comes from there.
moz_repo=$(sed -n 's/^MOZ_REPO=//p' "$REPO/chroot/desktop.sh") moz_key=$(sed -n 's/^MOZ_KEY_URL=//p' "$REPO/chroot/desktop.sh")
[[ -n $moz_repo && -n $moz_key ]] || { echo "check-packages: no MOZ_REPO/MOZ_KEY_URL in chroot/desktop.sh" >&2; exit 1; }
"${podman[@]}" run --rm --memory=1g -e APT_PKGS="$apt_pkgs" -e BP_PKGS="$bp_pkgs" -e MOZ_REPO="$moz_repo" -e MOZ_KEY_URL="$moz_key" \
    docker.io/library/debian:trixie bash -c '
    sed -i "s/^Components: main$/Components: main contrib non-free non-free-firmware/" /etc/apt/sources.list.d/debian.sources
    echo "deb http://deb.debian.org/debian trixie-backports main contrib non-free non-free-firmware" > /etc/apt/sources.list.d/backports.list
    apt-get update -qq >/dev/null
    apt-get install -y -qq --no-install-recommends ca-certificates curl gpg >/dev/null
    install -d -m 0755 /etc/apt/keyrings
    curl -fsSL "$MOZ_KEY_URL" | gpg --batch --quiet --dearmor > /etc/apt/keyrings/mozilla.gpg
    echo "deb [signed-by=/etc/apt/keyrings/mozilla.gpg] $MOZ_REPO mozilla main" > /etc/apt/sources.list.d/mozilla.list
    apt-get update -qq >/dev/null
    bad=0 n=0
    for p in $APT_PKGS; do
        n=$((n + 1))
        v=$(apt-cache madison "$p" 2>/dev/null | awk -F"|" "\$3 ~ /trixie\\/|trixie-security|trixie-updates|mozilla/ {gsub(/ /,\"\",\$2); print \$2; exit}")
        [[ -n $v ]] || { echo "MISSING apt: $p"; bad=$((bad + 1)); }
    done
    for p in $BP_PKGS; do
        n=$((n + 1))
        v=$(apt-cache madison "$p" 2>/dev/null | awk -F"|" "\$3 ~ /trixie-backports/ {gsub(/ /,\"\",\$2); print \$2; exit}")
        [[ -n $v ]] || { echo "MISSING bp:  $p"; bad=$((bad + 1)); }
    done
    echo "checked $n Debian packages, $bad missing"
    ((bad == 0))'
