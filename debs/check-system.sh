#!/usr/bin/env bash
# Checks the packages of debs/build.sh system against what the image installs: in a clean,
# memory-capped Debian 13 container it installs them with apt (trixie-backports on, so every
# Depends must resolve: the desktop's whole package set comes in), then
#   1. every path the image's steps made (image.list, written by debs/harvest.sh while the
#      packages were built) is there, with the same type, mode, content and link target;
#   2. what the maintainer scripts do is done (sudo rules parse, the wheel group, umask 022,
#      the units the image enables or masks);
#   3. after apt purge of Kaizian's packages, none of their files or links is left.
#
#   debs/check-system.sh [deb folder]     (default out/debs; podman, "sudo podman" unless PODMAN)
#
# The folder must hold the system packages, image.list and units.list (build.sh copies them
# next to the .debs), kaizian-settings, kaizian-welcome, and the packages they need that are
# not in Debian: kaizian-archive-keyring and xdg-terminal-exec (debs/pack-extras.sh).
# Environment: PODMAN (default "sudo podman"), KAIZIAN_CHECK_MEM (default 2g),
# KAIZIAN_VERSIONS (another versions.env, as for debs/build.sh).
set -Eeuo pipefail
die() { echo "check-system: $*" >&2; exit 1; }

# ---- inside the container ----------------------------------------------------------------

# state <image.list>: "<package> <type> <mode> <sha256 or target> <path>" as installed now
state() {
    local pkg t mode data path
    while IFS=$'\t' read -r pkg t mode data path; do
        if [[ ! -e $path && ! -L $path ]]; then echo "$pkg missing - - $path"; continue; fi
        if [[ -L $path ]]; then echo "$pkg l 777 $(readlink "$path") $path"
        elif [[ -d $path ]]; then echo "$pkg d $(stat -c %a "$path") - $path"
        else echo "$pkg f $(stat -c %a "$path") $(sha256sum < "$path" | cut -d' ' -f1) $path"
        fi
    done < "$1"
}

inside() {
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get -o Acquire::Retries=3 update -qq
    # The backports set first, in one transaction with -t trixie-backports, as the image
    # does (system_desktop_base, desktop_packages): apt does not follow a versioned Depends
    # into backports for the dependencies' own dependencies. Then the packages, also with
    # -t trixie-backports: the image installs bluez, PipeWire and the rest of its base in
    # Hyprland's backports transaction, and trixie's would clash with backports' libraries
    # (bluez's libdw1t64 against Hyprland's libelf1t64). The set is the Depends of
    # kaizian-desktop that name a backports version.
    local debs=(/debs/*.deb) bp
    mapfile -t bp < <(dpkg-deb -f /debs/kaizian-desktop_*.deb Depends | tr ',' '\n' |
        sed -n 's/^ *\([a-z0-9.+-]*\) (>= [^)]*~bpo[^)]*)$/\1/p')
    { apt-get install -y -qq --no-install-recommends -t trixie-backports "${bp[@]}" &&
        apt-get install -y -qq --no-install-recommends -t trixie-backports "${debs[@]}"; } > /out/install.log 2>&1 ||
        { tail -40 /out/install.log; die "the packages do not install"; }
    awk -F'\t' '{ print $1 "\t" $2 "\t" $3 "\t" $4 "\t" $5 }' /debs/image.list > /out/want.raw
    state /debs/image.list > /out/installed.list
    # 2. What the maintainer scripts do.
    {
        visudo -cq && echo "ok sudo rules parse" || echo "FAIL sudo rules"
        getent group wheel >/dev/null && echo "ok wheel group" || echo "FAIL wheel group"
        grep -qE '^UMASK[[:space:]]+022$' /etc/login.defs && echo "ok umask 022 (login.defs)" || echo "FAIL umask in login.defs"
        local pkg cmd scope verb unit dir link
        while IFS=$'\t' read -r pkg cmd; do
            read -r scope verb unit <<<"$cmd"
            [[ $scope == --global ]] && dir=/etc/systemd/user || { unit=$verb; verb=$scope; dir=/etc/systemd/system; }
            if [[ $verb == mask ]]; then
                [[ $(readlink "$dir/$unit") == /dev/null ]] && echo "ok masked $unit" || echo "FAIL not masked: $unit ($pkg)"
            else
                link=$(find "$dir" -name "$unit" -path '*.wants/*' -print -quit 2>/dev/null)
                [[ -n $link ]] && echo "ok enabled $unit" || echo "note not enabled (no unit file here?): $unit ($pkg)"
            fi
        done < /debs/units.list
    } > /out/scripts.list
    # 3. Purge.
    mapfile -t ours < <(dpkg-query -W -f '${Package}\n' 'kaizian*' | grep -v '^kaizian-archive-keyring$')
    apt-get purge -y -qq "${ours[@]}" > /out/purge.log 2>&1 || { tail -20 /out/purge.log; die "purge failed"; }
    state /debs/image.list | awk '$2 == "f" || $2 == "l"' > /out/left.list
    chown -R "$OWNER" /out
}

if [[ ${1:-} == --inside ]]; then
    inside
    exit
fi

# ---- on the host -------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DEBS=$(realpath "${1:-$REPO/out/debs}")
PODMAN=${PODMAN:-sudo podman}
owner="$(id -u):$(id -g)"; [[ $PODMAN == sudo* ]] || owner=0:0
# shellcheck source=versions.env
. "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}"
for f in image.list units.list; do [[ -s $DEBS/$f || $f == units.list ]] || die "no $f in $DEBS: run debs/build.sh system"; done
for p in kaizian kaizian-core kaizian-desktop kaizian-themes kaizian-plugins kaizian-settings kaizian-welcome kaizian-archive-keyring xdg-terminal-exec; do
    compgen -G "$DEBS/${p}_*.deb" >/dev/null || die "no $p package in $DEBS"
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
$PODMAN run --rm --network host --memory="${KAIZIAN_CHECK_MEM:-2g}" --memory-swap="${KAIZIAN_CHECK_MEM:-2g}" \
    -v "$REPO/debs/check-system.sh":/check.sh:ro -v "$DEBS":/debs:ro -v "$work":/out:Z -e OWNER="$owner" \
    "$DEBIAN_IMAGE" bash /check.sh --inside

fail=0
check() {   # check <what> <command...>
    if "${@:2}" > "$work/diff" 2>&1; then echo "ok    $1"; else echo "FAIL  $1"; head -40 "$work/diff"; fail=1; fi
}
tr '\t' ' ' < "$work/want.raw" | LC_ALL=C sort > "$work/want.list"
LC_ALL=C sort "$work/installed.list" > "$work/have.list"
check "the packages install what the image installs ($(wc -l < "$work/want.list") paths: type, mode, content, link)" \
    diff "$work/want.list" "$work/have.list"
grep -q . "$work/scripts.list" && while read -r r rest; do
    case $r in ok) echo "ok    $rest" ;; note) echo "note  $rest" ;; *) echo "FAIL  $rest"; fail=1 ;; esac
done < "$work/scripts.list"
check "purge leaves none of their files or links" bash -c '! grep -v " missing " "$1"' _ "$work/left.list"
exit $fail
