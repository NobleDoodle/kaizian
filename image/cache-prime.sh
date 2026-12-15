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

# Pin coordinates are read from chroot/desktop.sh. Limine is cached by the image build itself
# (system_limine), at the pin in debs/versions.env.
NF_VER=$(sed -nE 's/^NF_VER=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
NF_SHA=$(sed -nE 's/^NF_SHA=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
BG_VER=$(sed -nE 's/^BG_VER=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
BG_SHA=$(sed -nE 's/^BG_SHA=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
LOCALSEND_VER=$(sed -nE 's/^LOCALSEND_VER=(.*)$/\1/p' "$REPO/chroot/desktop.sh")
LOCALSEND_SHA=$(sed -nE 's/^LOCALSEND_SHA=(.*)$/\1/p' "$REPO/chroot/desktop.sh")

mkdir -p "$CACHE"/{apt-image,debootstrap,downloads,live-build/packages.chroot,live-build/packages.binary}

fetch_if_missing() {
    local url=$1 sha=$2 name=$3
    local dst=$CACHE/downloads/$name
    if [[ -s $dst ]] && echo "$sha  $dst" | sha256sum -c --quiet - 2>/dev/null; then
        echo "cached: $name"
        return 0
    fi
    echo "fetching: $name"
    curl -fsSL --retry 3 --retry-all-errors -o "$dst.part" "$url"
    echo "$sha  $dst.part" | sha256sum -c --quiet -
    chmod 0644 "$dst.part" && mv -f "$dst.part" "$dst"
}

fetch_if_missing "https://github.com/ryanoasis/nerd-fonts/releases/download/$NF_VER/JetBrainsMono.tar.xz" \
    "$NF_SHA" "JetBrainsMono-$NF_VER.tar.xz"
fetch_if_missing "https://github.com/NobleDoodle/kaizian-wallpapers/archive/refs/tags/v$BG_VER.tar.gz" \
    "$BG_SHA" "kaizian-wallpapers-$BG_VER.tar.gz"
fetch_if_missing "https://github.com/localsend/localsend/releases/download/v$LOCALSEND_VER/LocalSend-$LOCALSEND_VER-linux-x86-64.deb" \
    "$LOCALSEND_SHA" "LocalSend-$LOCALSEND_VER-linux-x86-64.deb"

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
