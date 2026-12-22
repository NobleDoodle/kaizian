#!/usr/bin/env bash
# debs/promote.sh retires what Kaizian no longer builds, on a scratch archive of stand-in
# packages: a package dropped from the lists leaves dev and test at their next promotion, stays
# in stable (with a warning) until a promotion with --retire, and a manifest that names it is
# refused. Containers through PODMAN (debs/lib.sh), with the network for reprepro.
#
#   tests/promote-retire.sh
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
die() { echo "promote-retire: $*" >&2; exit 1; }
# shellcheck source=../debs/lib.sh
. "$REPO/debs/lib.sh"
# shellcheck source=../debs/versions.env
. "$REPO/debs/versions.env"
T=$(mktemp -d "${TMPDIR:-/var/tmp}/kz-promote-retire.XXXXXX")
trap '"${podman[@]}" run --rm -v "$T":/t "$DEBIAN_IMAGE" rm -rf /t/repo /t/v1 /t/v2 >/dev/null 2>&1; rm -rf "$T"' EXIT

# Two manifests of stand-in packages: v1 kaizian-core 1 and kaizian-gone 1, v2 kaizian-core 2.
"${podman[@]}" run --rm -v "$T":/t -v "$REPO/debs":/debs:ro -e OWNER="$(container_owner)" "$DEBIAN_IMAGE" bash -c '
    set -e
    . /debs/manifest.sh
    deb() {   # deb <dir> <package> <version>
        local s=/tmp/$2-$3; mkdir -p "$s/DEBIAN" "$1"
        printf "Package: %s\nVersion: %s\nArchitecture: all\nSection: misc\nPriority: optional\nMaintainer: Test <test@example.invalid>\nKaizian-Git-Commit: %s\nDescription: stand-in\n stand-in\n" \
            "$2" "$3" "$(printf %040d 0)" > "$s/DEBIAN/control"
        dpkg-deb --root-owner-group --build "$s" "$1/$2_$3_all.deb" >/dev/null
    }
    deb /t/v1 kaizian-core 1; deb /t/v1 kaizian-gone 1; deb /t/v2 kaizian-core 2
    (cd /t/v1 && manifest); (cd /t/v2 && manifest)
    chown -R "$OWNER" /t'

n=0 fails=0
is() { n=$((n + 1)); if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: expected '$2', got '$3'"; fails=$((fails + 1)); fi; }
promote() {   # promote <list of what Kaizian builds> <manifest> <from> <to> [--retire]
    local ours=$1 m=$2; shift 2
    KAIZIAN_REPO=$T/repo KAIZIAN_PACKAGES=$ours "$REPO/debs/promote.sh" "$@" --manifest "$T/$m/ABI.env" > "$T/log" 2>&1
}
holds() {     # holds <suite>: "package=version" in its index, sorted
    awk -v RS= '{ p = v = ""; n = split($0, l, "\n"); for (i = 1; i <= n; i++) { split(l[i], f, ": ");
        if (f[1] == "Package") p = f[2]; if (f[1] == "Version") v = f[2] } if (p != "") print p "=" v }' \
        "$T/repo/dists/trixie-kaizian-$1/main/binary-amd64/Packages" | sort | paste -sd' '
}

promote "kaizian-core kaizian-gone" v1 build dev && promote "kaizian-core kaizian-gone" v1 dev test &&
    promote "kaizian-core kaizian-gone" v1 test stable || { cat "$T/log"; die "the first promotions failed"; }
is "both packages reach stable" "kaizian-core=1 kaizian-gone=1" "$(holds stable)"

promote "kaizian-core" v2 build dev || { cat "$T/log"; die "build -> dev failed"; }
is "dev: the dropped package is retired" "kaizian-core=2" "$(holds dev)"
is "test: untouched until its promotion" "kaizian-core=1 kaizian-gone=1" "$(holds test)"
promote "kaizian-core" v2 dev test || { cat "$T/log"; die "dev -> test failed"; }
is "test: retired at its promotion" "kaizian-core=2" "$(holds test)"
promote "kaizian-core" v2 test stable || { cat "$T/log"; die "test -> stable failed"; }
is "stable: kept without --retire" "kaizian-core=2 kaizian-gone=1" "$(holds stable)"
is "stable: with a warning that names it" "yes" "$(grep -q 'no longer builds: kaizian-gone' "$T/log" && echo yes || echo no)"
promote "kaizian-core" v2 test stable --retire || { cat "$T/log"; die "test -> stable --retire failed"; }
is "stable: retired with --retire" "kaizian-core=2" "$(holds stable)"
if promote "kaizian-core" v1 build dev; then r=accepted; else r=refused; fi
is "a manifest naming a retired package is refused" "refused" "$r"

echo "$n checks, $fails failed"
((fails == 0))
