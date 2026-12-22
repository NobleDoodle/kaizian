#!/usr/bin/env bash
# Moves built packages between the archive's suites without rebuilding them: the suite's
# index changes, the .deb in the shared pool stays the same file.
#
#   debs/promote.sh build dev            out/debs into trixie-kaizian-dev
#   debs/promote.sh dev test             trixie-kaizian-dev  -> trixie-kaizian-test
#   debs/promote.sh test stable          trixie-kaizian-test -> trixie-kaizian-stable ("main" works too)
#       --manifest FILE   which package=version set moves (default out/debs/ABI.env, with the
#                         SHA256SUMS beside it)
#       --retire          into stable: also remove what Kaizian no longer builds
#
# A package Kaizian no longer builds (in none of debs/own.list, debs/extras.list and the pinned
# ones of debs/build.sh) leaves dev and test at their next promotion, so apt stops offering it;
# stable keeps it, with a warning, until a promotion with --retire.
#
# The archive is a local reprepro tree in out/repo (KAIZIAN_REPO changes it). The change is
# made on a copy, every package must install from the target suite, and only then does the
# copy take the archive's place. A file out/repo/conf/stable.frozen closes stable for good
# (the 1.0 freeze). Nothing is signed or uploaded here: debs/publish.sh does that, around this.
set -Eeuo pipefail
die() { echo "promote.sh: $*" >&2; exit 1; }
SUITES=(dev test stable security)

# ---- inside the container ----------------------------------------------------------------

sums() {    # sums <suite>: "sha256 package version" of everything in its index
    awk -v RS= '{ p = v = s = ""; n = split($0, l, "\n")
        for (i = 1; i <= n; i++) { split(l[i], f, ": "); if (f[1] == "Package") p = f[2]; if (f[1] == "Version") v = f[2]; if (f[1] == "SHA256") s = f[2] }
        print s, p, v }' "/repo/dists/trixie-kaizian-$1/main/binary-amd64/Packages" | sort
}

if [[ ${1:-} == --inside ]]; then
    from=$2 to=$3
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends reprepro >/dev/null 2>&1
    rp() { reprepro -b /repo "$@"; }
    mkdir -p /repo/conf
    for s in "${SUITES[@]}"; do
        printf 'Origin: Kaizian\nLabel: Kaizian %s\nSuite: trixie-kaizian-%s\nCodename: trixie-kaizian-%s\nArchitectures: amd64\nComponents: main\nDescription: Kaizian packages for Debian 13 (%s)\n\n' "${s^}" "$s" "$s" "$s"
    done > /repo/conf/distributions
    rp export

    . /manifest/ABI.env
    read -ra pkgs <<<"$PACKAGES"
    ((${#pkgs[@]})) || die "the manifest names no packages"
    (cd /manifest && sha256sum --quiet -c SHA256SUMS) || die "the packages differ from SHA256SUMS"
    want=$(for d in /manifest/*.deb; do
        [[ $(dpkg-deb -f "$d" Kaizian-Git-Commit) =~ ^[0-9a-f]{40}$ ]] || die "${d##*/} was not built from a commit"
        echo "$(sha256sum < "$d" | cut -d' ' -f1) $(dpkg-deb -f "$d" Package) $(dpkg-deb -f "$d" Version)"
    done | sort)
    [[ $(cut -d' ' -f2,3 <<<"$want" | tr ' ' = | sort) == $(printf '%s\n' "${pkgs[@]}" | sort) ]] || die "ABI.env and the packages beside it disagree"
    holds() { [[ -z $(comm -23 <(echo "$want") <(sums "$1")) ]]; }
    ours=$(tr ' ' '\n' <<<"$KAIZIAN_PACKAGES" | sed '/^$/d' | sort -u)
    [[ -n $ours ]] || die "no list of the packages Kaizian builds"
    unknown=$(printf '%s\n' "${pkgs[@]%%=*}" | sort -u | comm -23 - <(echo "$ours"))
    [[ -z $unknown ]] || die "the manifest names packages Kaizian no longer builds: $(echo $unknown)"

    if [[ $from == build ]]; then
        rp includedeb "trixie-kaizian-$to" /manifest/*.deb
    else
        holds "$from" || die "trixie-kaizian-$from does not hold exactly these builds"
        rp copy "trixie-kaizian-$to" "trixie-kaizian-$from" "${pkgs[@]%%=*}"
    fi
    # Packages Kaizian no longer builds: retired from dev and test, from stable on --retire.
    mapfile -t strays < <(rp list "trixie-kaizian-$to" | awk '{ print $2 }' | sort -u | comm -23 - <(echo "$ours"))
    if ((${#strays[@]})); then
        if [[ $to != stable || $RETIRE == 1 ]]; then
            rp remove "trixie-kaizian-$to" "${strays[@]}"
            echo "== retired from trixie-kaizian-$to: ${strays[*]}"
        else
            echo "promote.sh: trixie-kaizian-stable still holds what Kaizian no longer builds: ${strays[*]} (promote with --retire to remove them)" >&2
        fi
    fi
    # The same bytes: what the target index promises, and what is in the pool.
    holds "$to" || die "trixie-kaizian-$to does not hold exactly these builds afterwards"
    rp checkpool

    # Signatures from before no longer fit. By-hash copies of the indexes let apt fetch the
    # ones its Release names even while a web cache still holds the previous ones.
    rm -f /repo/dists/*/InRelease /repo/dists/*/Release.gpg
    for rel in /repo/dists/*/Release; do
        sed -i '/^Acquire-By-Hash:/d; s/^Codename: .*/&\nAcquire-By-Hash: yes/' "$rel"
        while read -r sum _ f; do
            i=${rel%/*}/$f
            [[ $f == */Packages* && -f $i ]] || continue
            install -D -m 0644 "$i" "${i%/*}/by-hash/SHA256/$sum"
        done < <(awk '/^[^ ]/ {on = ($1 == "SHA256:")} on && /^ /' "$rel")
    done

    # Can a Debian 13 machine install them from the target suite?
    echo "deb [trusted=yes] file:/repo trixie-kaizian-$to main" > /etc/apt/sources.list.d/kaizian.list
    printf 'Package: *\nPin: release o=Kaizian\nPin-Priority: 990\n' > /etc/apt/preferences.d/kaizian
    apt-get update -qq
    hypr=(); [[ -z ${HYPRLAND_BP_VERSION:-} ]] || hypr=("hyprland/trixie-backports")
    apt-get install --simulate -qq --no-install-recommends -t trixie-backports "${pkgs[@]}" "${hypr[@]}" > /tmp/sim 2>&1 ||
        { cat /tmp/sim; die "the packages do not install from trixie-kaizian-$to"; }
    echo "== trixie-kaizian-$to"; sums "$to"
    chown -R "$OWNER" /repo
    exit
fi

# ---- on the host -------------------------------------------------------------------------

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$ROOT/debs/versions.env"
REPO=$ROOT
# shellcheck source=lib.sh
. "$ROOT/debs/lib.sh"
ARCHIVE=${KAIZIAN_REPO:-$ROOT/out/repo}
manifest=$ROOT/out/debs/ABI.env
args=() retire=0
while (($#)); do
    case $1 in
        --manifest) manifest=${2:?--manifest needs a file}; shift 2 ;;
        --retire) retire=1; shift ;;
        -*) die "unknown option $1" ;;
        *) args+=("$1"); shift ;;
    esac
done
((${#args[@]} == 2)) || die "usage: promote.sh <build|dev|test> <dev|test|stable> [--manifest out/debs/ABI.env] [--retire]"
from=${args[0]} to=${args[1]/#main/stable}
case "$from $to" in
    "build dev"|"dev test"|"test stable") ;;
    *) die "only build -> dev, dev -> test and test -> stable are allowed" ;;
esac
[[ $to != stable || ! -e $ARCHIVE/conf/stable.frozen ]] || die "stable is frozen: fixes go to trixie-kaizian-security"
[[ -f $manifest && ${manifest##*/} == ABI.env ]] || die "no manifest $manifest: run debs/build.sh"

mkdir -p "${ARCHIVE%/*}"
exec 9> "$ARCHIVE.lock"; flock -n 9 || die "another promotion is running"
next=$ARCHIVE.next old=$ARCHIVE.old
[[ -d $ARCHIVE || ! -d $old ]] || mv "$old" "$ARCHIVE"     # a run cut off between the two renames
rm -rf "$next" "$old"
mkdir "$next"
if [[ -d $ARCHIVE ]]; then
    # Pool files never change once written, so they are linked; the indexes and database are copied.
    for d in conf db dists; do [[ ! -d $ARCHIVE/$d ]] || cp -a "$ARCHIVE/$d" "$next/"; done
    [[ ! -d $ARCHIVE/pool ]] || cp -al "$ARCHIVE/pool" "$next/"
fi
# reprepro runs in a container (PODMAN, debs/lib.sh).
trap '"${podman[@]}" run --rm -v "${next%/*}":/w "$DEBIAN_IMAGE" rm -rf "/w/${next##*/}" >/dev/null 2>&1 || rm -rf "$next"' EXIT
"${podman[@]}" run --rm --network host --memory=2g --memory-swap=2g \
    -v "$next":/repo:Z -v "$(realpath "$(dirname "$manifest")")":/manifest:ro -v "$ROOT/debs":/debs:ro \
    -e OWNER="$(container_owner)" -e RETIRE="$retire" -e KAIZIAN_PACKAGES="${KAIZIAN_PACKAGES:-$(built_packages | paste -sd' ')}" \
    "$DEBIAN_IMAGE" bash /debs/promote.sh --inside "$from" "$to"
[[ ! -d $ARCHIVE ]] || mv "$ARCHIVE" "$old"
mv "$next" "$ARCHIVE"
rm -rf "$old"
echo "== $from -> $to done in $ARCHIVE"
