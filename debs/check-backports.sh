#!/usr/bin/env bash
# Answers one question with apt itself, in clean memory-capped Debian 13 containers: once a
# machine has Hyprland's stack from trixie-backports (as the image installs it), can plain apt
# (kaizian-update: "apt-get dist-upgrade", no -t) still install a new dependency whose trixie
# version needs older libraries? And what does an apt pin change?
#
#   debs/check-backports.sh [deb folder]    (default out/debs; PODMAN: debs/lib.sh)
#
# The test package is bluez: in trixie it needs libdw1t64 0.192, which pins libelf1t64 to 0.192,
# while backports' Hyprland stack brings libelf1t64 0.196 (the clash debs/check-system.sh met).
# Cases, each in a fresh container:
#   nopin     Hyprland and Quickshell with -t trixie-backports, then plain "apt-get install bluez"
#   pin       Hyprland and Quickshell with plain apt (from backports by the pin), then bluez,
#             with kaizian-core's pin (Hyprland's stack by source package at 500,
#             debs/recipes/kaizian-core/debian/kaizian-backports, written by backports-stack.sh)
#   pinfull   the pin, then every package of the deb folder with plain apt (no -t at all), how
#             many come from backports, whether the pin covers each, and how many packages a
#             plain dist-upgrade would then move
# Environment: PODMAN, KAIZIAN_CHECK_MEM (default 2g), KAIZIAN_VERSIONS.
set -Eeuo pipefail
die() { echo "check-backports: $*" >&2; exit 1; }

inside() {
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    grep -l '^path-exclude' /etc/dpkg/dpkg.cfg.d/* 2>/dev/null | xargs -r rm -f || true
    [[ $1 == nopin ]] || cp /pin /etc/apt/preferences.d/kaizian-backports
    apt-get -o Acquire::Retries=3 update -qq
    case $1 in
    nopin|pin)
        # Without a pin as the image does (-t); with the pin as an installer does (plain apt).
        local t=(); [[ $1 == nopin ]] && t=(-t trixie-backports)
        apt-get install -y -qq --no-install-recommends "${t[@]}" hyprland quickshell >/dev/null 2>&1 ||
            { echo "$1: Hyprland did not install"; return; }
        [[ $(dpkg-query -W -f '${Version}' hyprland) == *~bpo* ]] || echo "$1: Hyprland is NOT from backports"
        if apt-get install -y -qq --no-install-recommends bluez > /tmp/log 2>&1; then
            echo "$1: plain apt installs bluez next to backports' Hyprland: yes ($(dpkg-query -W -f '${Version}' libdw1t64) libdw1t64)"
        else
            echo "$1: plain apt installs bluez next to backports' Hyprland: NO"; grep -m3 -E '^ +[0-9]\.|^E:' /tmp/log | sed 's/^/    /'
        fi
        ;;
    pinfull)
        local debs=(/debs/*.deb) n
        if apt-get install -y -qq --no-install-recommends "${debs[@]}" > /tmp/log 2>&1; then
            echo "pinfull: plain apt installs every package (no -t): yes"
            n=$(apt-get -s dist-upgrade | grep -c '^Inst ' || true)
            echo "pinfull: a plain dist-upgrade afterwards would move $n packages"
            echo "pinfull: packages from backports: $(dpkg-query -W -f '${Version}\n' | grep -c '~bpo') of $(dpkg-query -W -f '.\n' | wc -l)"
            local miss
            miss=$(dpkg-query -W -f '${source:Package}\t${Version}\n' | awk -F'\t' '$2 ~ /~bpo/ { print $1 }' | sort -u |
                while read -r src; do grep -qw "src:$src" /pin || echo "$src"; done)
            [[ -z $miss ]] && echo "pinfull: the pin covers every package installed from backports" ||
                echo "pinfull: from backports but NOT in the pin: $miss"
        else
            echo "pinfull: plain apt installs every package (no -t): NO"; grep -m5 -E '^ +[0-9]\.|^E:' /tmp/log | sed 's/^/    /'
        fi
        ;;
    esac
}

if [[ ${1:-} == --inside ]]; then inside "$2"; exit; fi

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DEBS=$(realpath "${1:-$REPO/out/debs}")
# shellcheck source=lib.sh
. "$REPO/debs/lib.sh"
# shellcheck source=versions.env
. "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}"
compgen -G "$DEBS/kaizian-desktop_*.deb" >/dev/null || die "no kaizian-desktop package in $DEBS"
for c in nopin pin pinfull; do
    "${podman[@]}" run --rm --network host --memory="${KAIZIAN_CHECK_MEM:-2g}" --memory-swap="${KAIZIAN_CHECK_MEM:-2g}" \
        -v "$REPO/debs/check-backports.sh":/check.sh:ro -v "$DEBS":/debs:ro \
        -v "$REPO/debs/recipes/kaizian-core/debian/kaizian-backports":/pin:ro \
        "$DEBIAN_IMAGE" bash /check.sh --inside "$c"
done
