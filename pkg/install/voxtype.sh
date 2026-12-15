#!/bin/bash
# Voxtype dictation (MIT, peteonrails/voxtype) from its release .deb, and the Parakeet Ultra
# speech model it runs on (CC BY 4.0), both pinned by SHA-256. The image installs them the same
# way (chroot/defaults.sh runs this script), so removing them here and picking Voxtype
# again later puts back exactly what a new install has. About 1.7 GB together.
#   voxtype.sh present|install|remove|model        (install and remove as root)
set -euo pipefail
VOXTYPE_VER=1.3.2
VOXTYPE_SHA=84b7256f9399d68ed51608b241cc5f632725cfcc8049206046f2baa31a7c0b0f
VOXTYPE_URL=https://github.com/peteonrails/voxtype/releases/download/v$VOXTYPE_VER/voxtype_$VOXTYPE_VER-1_amd64.deb
# The checksum is the one Voxtype itself pins for this model.
ULTRA_URL=https://huggingface.co/handy-computer/parakeet-ultra-gguf/resolve/a1539be1b849ea7463b88343e5277b373d0c4ea9/parakeet-ultra-Q8_0.gguf
ULTRA_SHA=007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59
ULTRA_MODEL=/usr/share/voxtype/models/parakeet-ultra-Q8_0.gguf
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"

model_ok() { [[ -f $ULTRA_MODEL ]] && echo "$ULTRA_SHA  $ULTRA_MODEL" | sha256sum -c --quiet - 2>/dev/null; }

case ${1:-} in
present) kz_deb_installed voxtype && [[ -s $ULTRA_MODEL ]] ;;
model) echo "$ULTRA_MODEL" ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    if ! kz_deb_installed voxtype; then
        echo "Voxtype $VOXTYPE_VER"
        kz_fetch "$VOXTYPE_URL" "$VOXTYPE_SHA" "$tmp/voxtype.deb"
        chmod 0644 "$tmp/voxtype.deb"
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$tmp/voxtype.deb" >/dev/null
    fi
    if ! model_ok; then
        echo "Parakeet Ultra, the speech model (about 740 MB)"
        kz_fetch "$ULTRA_URL" "$ULTRA_SHA" "$tmp/ultra.gguf"
        install -D -m 0644 "$tmp/ultra.gguf" "$ULTRA_MODEL"
    fi
    ;;
remove)
    apt-get purge -y voxtype >/dev/null 2>&1 || true
    rm -f "$ULTRA_MODEL"
    rmdir --ignore-fail-on-non-empty "${ULTRA_MODEL%/*}" /usr/share/voxtype 2>/dev/null || true
    ;;
*) echo "usage: $0 present|install|remove|model" >&2; exit 2 ;;
esac
