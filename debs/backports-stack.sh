#!/usr/bin/env bash
# Writes kaizian-core's apt pin (debs/recipes/kaizian-core/debian/kaizian-backports): the source
# packages of Hyprland's stack, pinned at 500 from trixie-backports, so plain apt keeps them and
# whatever needs their libraries on backports, while every other package stays on trixie.
#
#   debs/backports-stack.sh [--check]     (PODMAN: debs/lib.sh)
#
# The stack is derived, never typed: in a clean, memory-capped Debian 13 container the packages
# packages/kaizian-desktop.list takes from backports (Hyprland, Quickshell, uwsm, ...; what
# kaizian-hyprbars needs is Hyprland's) are installed with -t trixie-backports, as the image
# does, and every package that came from backports is listed by its source package. By source,
# because binaries built from one source go together: trixie's bluez needs libdw1t64, which
# must match backports' libelf1t64 (both elfutils). --check fails if the file differs.
# Two checks keep the list whole: debs/harvest.sh fails the build when kaizian-desktop depends
# on a backports version whose source is missing, and debs/check-system.sh fails when anything
# installed from backports is not covered.
# Environment: PODMAN, KAIZIAN_CHECK_MEM (default 2g), KAIZIAN_VERSIONS.
set -Eeuo pipefail
die() { echo "backports-stack: $*" >&2; exit 1; }

if [[ ${1:-} == --inside ]]; then
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get -o Acquire::Retries=3 update -qq
    mapfile -t bp < <(awk '!/^#/ && NF && $2 == "backports" { print $1 }' /list | sort -u)
    apt-get install -y -qq --no-install-recommends -t trixie-backports "${bp[@]}" >/tmp/log 2>&1 ||
        { tail -20 /tmp/log; exit 1; }
    dpkg-query -W -f '${source:Package}\t${Version}\n' | awk -F'\t' '$2 ~ /~bpo/ { print $1 }' | sort -u
    exit
fi

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PIN=$REPO/debs/recipes/kaizian-core/debian/kaizian-backports
# shellcheck source=lib.sh
. "$REPO/debs/lib.sh"
# shellcheck source=versions.env
. "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}"
mapfile -t src < <("${podman[@]}" run --rm --network host --memory="${KAIZIAN_CHECK_MEM:-2g}" --memory-swap="${KAIZIAN_CHECK_MEM:-2g}" \
    -v "$REPO/debs/backports-stack.sh":/stack.sh:ro -v "$REPO/packages/kaizian-desktop.list":/list:ro \
    "$DEBIAN_IMAGE" bash /stack.sh --inside)
((${#src[@]} > 5)) || die "no stack found: ${src[*]}"
new=$(
    echo "Explanation: Kaizian (kaizian-core): Hyprland's stack from trixie-backports, at the priority of"
    echo "Explanation: trixie, by source package, so plain apt keeps it and whatever needs its"
    echo "Explanation: libraries on backports; every other package stays on trixie. Written by"
    echo "Explanation: debs/backports-stack.sh from packages/kaizian-desktop.list ($(date -u +%Y-%m-%d))."
    printf 'Package:'; printf ' src:%s' "${src[@]}"; echo
    echo "Pin: release n=trixie-backports"
    echo "Pin-Priority: 500"
)
if [[ ${1:-} == --check ]]; then
    diff <(grep -v '^Explanation' "$PIN") <(grep -v '^Explanation' <<<"$new") || die "the pin differs from the stack: run debs/backports-stack.sh"
    echo "backports-stack: the pin covers the stack (${#src[@]} source packages)"
else
    echo "$new" > "$PIN"
    echo "backports-stack: wrote ${#src[@]} source packages to ${PIN#"$REPO"/}"
fi
