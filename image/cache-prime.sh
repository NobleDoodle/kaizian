#!/usr/bin/env bash
# Pre-populate a persistent KAIZIAN_CACHE directory on any build server so image/build.sh
# and iso/build.sh reuse pinned external components locally without re-downloading every run.
#
#   KAIZIAN_CACHE=/path/to/cache ./image/cache-prime.sh
#   ./image/cache-prime.sh /path/to/cache
set -Eeuo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CACHE=${1:-${KAIZIAN_CACHE:-$REPO/out/cache}}
SUITE=${SUITE:-trixie}

# Pin coordinates match chroot/desktop.sh and chroot/system.sh.
NF_VER=$(sed -nE 's/^NF_VER=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
NF_SHA=$(sed -nE 's/^NF_SHA=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
BG_VER=$(sed -nE 's/^BG_VER=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
BG_SHA=$(sed -nE 's/^BG_SHA=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
LOCALSEND_VER=$(sed -nE 's/^LOCALSEND_VER=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
LOCALSEND_SHA=$(sed -nE 's/^LOCALSEND_SHA=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
XTE_TAG=v0.14.4
XTE_SHA=80d6ea72054089b59356919e0391a1395460788d
LIMINE_URL=https://github.com/limine-bootloader/limine.git

mkdir -p "$CACHE"/{apt-image,debootstrap,downloads,limine,live-build/packages.chroot,live-build/packages.binary}

fetch_if_missing() {
    local url=$1 sha=$2 name=$3
    local dst=$CACHE/downloads/$name
    if [[ -s $dst ]] && echo "$sha  $dst" | sha256sum -c --quiet - 2>/dev/null; then
        echo "cached: $name"
        return 0
    fi
    echo "fetching: $name"
    curl -fsSL --retry 3 -o "$dst.part" "$url"
    echo "$sha  $dst.part" | sha256sum -c --quiet -
    chmod 0644 "$dst.part" && mv -f "$dst.part" "$dst"
}

fetch_if_missing "https://github.com/ryanoasis/nerd-fonts/releases/download/$NF_VER/JetBrainsMono.tar.xz" \
    "$NF_SHA" "JetBrainsMono-$NF_VER.tar.xz"
fetch_if_missing "https://github.com/omacom/omarchy-themes-backgrounds/archive/refs/tags/v$BG_VER.tar.gz" \
    "$BG_SHA" "omarchy-themes-backgrounds-$BG_VER.tar.gz"
fetch_if_missing "https://github.com/localsend/localsend/releases/download/v$LOCALSEND_VER/LocalSend-$LOCALSEND_VER-linux-x86-64.deb" \
    "$LOCALSEND_SHA" "LocalSend-$LOCALSEND_VER-linux-x86-64.deb"

if [[ -s $CACHE/downloads/xdg-terminal-exec-$XTE_TAG ]]; then
    echo "cached: xdg-terminal-exec-$XTE_TAG"
else
    echo "fetching: xdg-terminal-exec $XTE_TAG"
    tmp=$(mktemp -d)
    git clone --quiet --depth 1 --branch "$XTE_TAG" https://github.com/Vladimir-csp/xdg-terminal-exec "$tmp/xte"
    [[ $(git -C "$tmp/xte" rev-parse HEAD) == "$XTE_SHA" ]] || { rm -rf "$tmp"; echo "xdg-terminal-exec SHA mismatch" >&2; exit 1; }
    install -m 0755 "$tmp/xte/xdg-terminal-exec" "$CACHE/downloads/xdg-terminal-exec-$XTE_TAG"
    rm -rf "$tmp"
fi

if [[ -s $CACHE/limine/BOOTX64.EFI && -s $CACHE/limine/VERSION ]]; then
    echo "cached: limine $(<"$CACHE/limine/VERSION")"
else
    echo "fetching: Limine binary branch"
    mapfile -t limine_branches < <(git ls-remote --heads "$LIMINE_URL" 'v*.x-binary' 2>/dev/null | sed 's|.*refs/heads/||' | sort -Vr)
    tmp=$(mktemp -d); got=""
    for br in "${limine_branches[@]}"; do
        rm -rf "$tmp/limine"
        if git clone --quiet --depth 1 --branch "$br" "$LIMINE_URL" "$tmp/limine" 2>/dev/null && [[ -f $tmp/limine/BOOTX64.EFI ]]; then
            got=$br; break
        fi
    done
    [[ -n $got ]] || { rm -rf "$tmp"; echo "Failed to fetch Limine" >&2; exit 1; }
    install -D -m 0644 "$tmp/limine/BOOTX64.EFI" "$CACHE/limine/BOOTX64.EFI"
    echo "$got" > "$CACHE/limine/VERSION"
    rm -rf "$tmp"
    echo "cached: limine $got"
fi

engine=${CONTAINER_ENGINE:-}
if [[ -z $engine ]] && ((EUID != 0)) && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    engine=$(command -v docker)
fi
[[ -n $engine ]] || engine=$(command -v podman || command -v docker || true)
if [[ -n $engine ]]; then
    echo "pulling base container image docker.io/library/debian:$SUITE via $(basename "$engine")..."
    "$engine" pull -q "docker.io/library/debian:$SUITE" >/dev/null && echo "cached: debian:$SUITE"
fi

echo "Cache ready at $CACHE"
