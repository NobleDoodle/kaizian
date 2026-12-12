#!/bin/bash
# Hex dictation (upstream package: hex-bin) from the .deb on its newest GitHub release, checked
# against the digest GitHub publishes.
#   hex.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
case ${1:-} in
present) command -v hex >/dev/null ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    tag=$(kz_gh_asset anomalyco/hex 'hex-[0-9.]+-linux-x64\.deb' "$tmp/hex.deb")
    echo "Hex $tag"
    chmod 0644 "$tmp/hex.deb"
    apt-get install -y --no-install-recommends "$tmp/hex.deb" >/dev/null
    ;;
remove) apt-get purge -y hex >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
