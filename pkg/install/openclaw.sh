#!/bin/bash
# OpenClaw's seed, as upstream's openclaw package lays it out: the npm release and the installer
# that came with it, pinned by SHA-256, packaged so apt knows its files. kaizian-install-openclaw-cli
# installs the self-updating runtime under ~/.openclaw from it. Not in a new install (the release
# is 110 MB and AI is off by default): picking OpenClaw installs it.
#   openclaw.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
VER=2026.12.3
SHA256=3022f659e396161056adf407fc8c7dea67491dbe804748744fee78b64ca9fcc9
URL=https://registry.npmjs.org/openclaw/-/openclaw-$VER.tgz
SEED=/usr/share/openclaw
case ${1:-} in
present) [[ -r $SEED/install-cli.sh && -r $SEED/openclaw.tgz ]] ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    kz_fetch "$URL" "$SHA256" "$tmp/openclaw.tgz"
    echo "OpenClaw $VER"
    mkdir "$tmp/src"
    tar -xzf "$tmp/openclaw.tgz" -C "$tmp/src" --strip-components=1 --no-same-owner \
        package/scripts package/dist/control-ui/apple-touch-icon.png package/LICENSE
    s=$tmp/src r=$tmp/root
    install -D -m 0644 "$tmp/openclaw.tgz" "$r$SEED/openclaw.tgz"
    install -D -m 0644 -t "$r$SEED" "$s"/scripts/install-*.sh
    install -D -m 0644 "$s/dist/control-ui/apple-touch-icon.png" "$r$SEED/openclaw.png"
    install -D -m 0644 "$s/LICENSE" "$r/usr/share/doc/openclaw/LICENSE"
    kz_deb_from_tree "$r" openclaw "$VER" "bash, curl, ca-certificates, tar" "OpenClaw's seed: its release and installer"
    ;;
remove)
    apt-get purge -y openclaw >/dev/null 2>&1 || true
    # An image from before this script laid the seed down without a package.
    rm -rf "$SEED" /usr/share/doc/openclaw
    ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
