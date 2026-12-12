#!/bin/bash
# Helix (not in Debian 13) from the .deb on its newest GitHub release, checked against the
# digest GitHub publishes. Debian's name for the command is hx; upstream runs "helix".
#   helix.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
case ${1:-} in
present) command -v hx >/dev/null && command -v helix >/dev/null ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    tag=$(kz_gh_asset helix-editor/helix 'helix_[0-9.]+-[0-9]+_amd64\.deb' "$tmp/helix.deb")
    echo "Helix $tag"
    chmod 0644 "$tmp/helix.deb"
    apt-get install -y --no-install-recommends "$tmp/helix.deb" >/dev/null
    ln -sfn "$(command -v hx)" /usr/local/bin/helix
    ;;
remove) rm -f /usr/local/bin/helix; apt-get purge -y helix >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
