#!/usr/bin/env bash
# Checks Kaizian's own app packages (debs/build.sh settings welcome) against the image: in
# clean, memory-capped Debian 13 containers it
#   1. installs the .debs with apt (trixie-backports on, so Depends must resolve) and lists
#      every file they put down (type, mode, link target);
#   2. runs chroot/desktop.sh's desktop_settings_app and desktop_welcome_app instead, in
#      another container, and lists the same paths: the two lists must be equal;
#   3. an alpha install: desktop.sh first, a stale file left in each app folder, then the
#      packages: the stale files must be gone and the list equal again;
#   4. removes (purge) the packages: nothing of theirs may be left.
#
#   debs/check-apps.sh [deb folder]     (default out/debs; podman, "sudo podman" unless PODMAN)
#
# Environment: PODMAN (default "sudo podman"), KAIZIAN_VERSIONS like debs/build.sh.
set -Eeuo pipefail
die() { echo "check-apps: $*" >&2; exit 1; }

# ---- inside the container ----------------------------------------------------------------

apt_ready() {
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get -o Acquire::Retries=3 update -qq
}

# listing: what the app packages and desktop.sh install, one line per path. Links by where
# they lead (debhelper makes absolute links relative), modes without group and other write:
# desktop.sh's cp -a keeps the checkout's modes, so a checkout made with umask 002 gives the
# image group-writable files (the packages never do; listing --raw shows them).
listing() {
    local p y m o path target
    for p in "$KAIZIAN_SETTINGS_DIR" "$KAIZIAN_WELCOME_DIR" /usr/bin/kaizian-settings /usr/bin/kaizian-welcome \
        /usr/share/applications/kaizian-settings.desktop /usr/share/applications/kaizian-welcome.desktop \
        /usr/share/icons/hicolor/256x256/apps/kaizian-settings.png; do
        [[ -e $p || -L $p ]] || { echo "missing $p"; continue; }
        find "$p" -printf '%y %m %u:%g %p\n'
    done | while read -r y m o path; do
        if [[ $y == missing ]]; then echo "missing $m"; continue
        elif [[ $y == l ]]; then m=-; target=" -> $(readlink -m "$path")"; else target=""
            [[ ${1:-} == --raw ]] || m=$(printf '%o' $((8#$m & ~8#022)))
        fi
        echo "$y $m $o $path$target"
    done | LC_ALL=C sort
}

# The image's way: desktop.sh's two functions, with the desktop tree's shell modules in place.
image_way() {
    HERE=/repo
    log() { :; }; info() { :; }; warn() { echo "warn: $*" >&2; }
    # shellcheck source=../chroot/desktop.sh
    . /repo/chroot/desktop.sh
    mkdir -p "$KAIZIAN_SHELL_DIR/Commons" "$KAIZIAN_SHELL_DIR/Ui"
    [[ $KAIZIAN_SHELL_DIR == "$(awk -F= '/^[A-Z]+=\/usr\/share\/[a-z]+$/ { print $2; exit }' /repo/chroot/desktop.sh)/shell" ]] ||
        die "KAIZIAN_SHELL_DIR is not desktop.sh's tree"
    desktop_settings_app
    desktop_welcome_app
}

# Hyprland and Quickshell from trixie-backports first, as the image installs them
# (desktop_packages); the packages then pull the rest of their Depends from trixie.
pkgs() {
    apt-get install -y -qq --no-install-recommends -t trixie-backports hyprland quickshell >/dev/null &&
        apt-get install -y -qq --no-install-recommends /debs/kaizian-settings_*.deb /debs/kaizian-welcome_*.deb >/dev/null
}

inside() {
    case $1 in
    image)
        image_way
        listing > /out/image.list
        listing --raw | while read -r y m o path; do
            [[ $y == l || $y == missing ]] || (( (8#$m & 8#022) == 0 )) || echo "$path"
        done > /out/image-writable.list
        ;;
    package)
        apt_ready
        pkgs || die "the packages do not install"
        listing > /out/package.list
        dpkg -L kaizian-settings kaizian-welcome | LC_ALL=C sort > /out/owned.list
        apt-get purge -y -qq kaizian-settings kaizian-welcome >/dev/null
        listing > /out/purged.list
        ;;
    alpha)
        apt_ready
        image_way
        touch "$KAIZIAN_SETTINGS_DIR/stale-file" "$KAIZIAN_WELCOME_DIR/stale-file"
        pkgs || die "the packages do not install over an alpha copy"
        listing > /out/alpha.list
        apt-get purge -y -qq kaizian-settings kaizian-welcome >/dev/null
        listing > /out/alpha-purged.list
        ;;
    esac
    chown -R "$OWNER" /out
}

if [[ ${1:-} == --inside ]]; then
    set -a; . /versions.env; set +a
    inside "$2"
    exit
fi

# ---- on the host -------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DEBS=$(realpath "${1:-$REPO/out/debs}")
VERSIONS=$(realpath "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}")
PODMAN=${PODMAN:-sudo podman}
# Rootless podman maps the container's root to the caller.
owner="$(id -u):$(id -g)"; [[ $PODMAN == sudo* ]] || owner=0:0
# shellcheck source=versions.env
. "$VERSIONS"
# shellcheck source=paths.env
. "$REPO/debs/paths.env"
[[ -n $KAIZIAN_TREE ]] || KAIZIAN_TREE=$(awk -F= '/^[A-Z]+=\/usr\/share\/[a-z]+$/ { print $2; exit }' "$REPO/chroot/desktop.sh")
compgen -G "$DEBS/kaizian-settings_*.deb" >/dev/null && compgen -G "$DEBS/kaizian-welcome_*.deb" >/dev/null ||
    die "no kaizian-settings or kaizian-welcome package in $DEBS: run debs/build.sh settings welcome"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for step in image package alpha; do
    echo "== $step"
    $PODMAN run --rm --network host --memory=2g --memory-swap=2g \
        -v "$REPO":/repo:ro -v "$DEBS":/debs:ro -v "$VERSIONS":/versions.env:ro -v "$work":/out:Z \
        -e OWNER="$owner" -e KAIZIAN_SHELL_DIR="$KAIZIAN_TREE/shell" \
        -e KAIZIAN_SETTINGS_DIR="$KAIZIAN_SETTINGS_DIR" -e KAIZIAN_WELCOME_DIR="$KAIZIAN_WELCOME_DIR" \
        "$DEBIAN_IMAGE" bash /repo/debs/check-apps.sh --inside "$step"
done

fail=0
check() {   # check <what> <command...>: prints the difference when the command fails
    if "${@:2}" > "$work/diff" 2>&1; then echo "ok    $1"; else echo "FAIL  $1"; cat "$work/diff"; fail=1; fi
}
check "the packages install what desktop.sh installs ($(wc -l < "$work/image.list") paths)" diff "$work/image.list" "$work/package.list"
check "every path is owned by a package" \
    bash -c '! awk "{ print \$4 }" "$1" | LC_ALL=C sort -u | LC_ALL=C comm -23 - "$2" | grep .' _ "$work/package.list" "$work/owned.list"
check "an alpha install moves onto the packages (stale files gone)" diff "$work/image.list" "$work/alpha.list"
check "removal leaves nothing" bash -c '! grep -v "^missing " "$1"' _ "$work/purged.list"
check "removal after an alpha install leaves nothing" bash -c '! grep -v "^missing " "$1"' _ "$work/alpha-purged.list"
if [[ -s $work/image-writable.list ]]; then
    echo "note  the image's copy has $(wc -l < "$work/image-writable.list") group/other-writable paths (checkout umask); the packages have none"
fi
exit $fail
