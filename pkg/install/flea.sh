#!/bin/bash
# Flea, the file manager, from Kaizian's fork (NobleDoodle/kaizian-flea, MIT, of thisisgm/flea):
# the release tarball for the pinned tag, built for Debian 13 by the fork's
# packaging/kaizian-release and checked against the pinned SHA-256. Laid out as its own Makefile
# does, in a Debian package. The renderer, portal and "Show in folder" services are its own; its
# bar shelf stays off until someone turns it on in Flea.
#   flea.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
TAG=v0.4.3-kaizian.1
SHA256=f8db8b141c493080bada8bfd662f2ea063492ffc6697e3f82ee621e95d2e306c
URL=https://github.com/NobleDoodle/kaizian-flea/releases/download/$TAG/kaizian-flea-${TAG#v}-linux-x86_64.tar.gz
DEPENDS="libc6 (>= 2.39), libgcc-s1, libgdk-pixbuf-2.0-0, libglib2.0-0t64, libfontconfig1, libxcb1, libxkbcommon0, libxkbcommon-x11-0, libegl1, libvulkan1, mesa-vulkan-drivers, libwayland-client0, libwayland-egl1, libheif1, libmpv2, libpoppler-glib8t64, bat, bubblewrap, expect, gvfs, gvfs-backends, jq, python3, python3-gi, ripgrep, shared-mime-info, udisks2, util-linux, wl-clipboard, xdg-utils"
case ${1:-} in
present) kz_deb_installed kaizian-flea ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    kz_fetch "$URL" "$SHA256" "$tmp/flea.tar.gz"
    echo "Flea $TAG"
    mkdir "$tmp/src"
    tar -xzf "$tmp/flea.tar.gz" -C "$tmp/src" --strip-components=1 --no-same-owner
    s=$tmp/src r=$tmp/root v=${TAG#v}; v=${v/-kaizian/+kaizian}
    install -D -m 0755 -t "$r/usr/bin" "$s/flea" "$s/flea-gui"
    install -D -m 0755 -t "$r/usr/lib/flea" "$s"/tools/flea-*
    install -D -m 0644 -t "$r/usr/share/xdg-desktop-portal/portals" "$s/packaging/flea.portal"
    install -D -m 0644 -t "$r/usr/share/dbus-1/services" "$s"/packaging/*.service
    install -D -m 0644 -t "$r/usr/share/applications" "$s/packaging/com.thisisgm.flea.desktop"
    install -D -m 0644 -t "$r/usr/share/icons/hicolor/scalable/apps" "$s/packaging/com.thisisgm.flea.svg"
    install -D -m 0644 -t "$r/usr/share/doc/kaizian-flea" "$s/LICENSE" "$s/THIRD-PARTY-LICENSES.txt"
    mkdir -p "$r/usr/share/flea"
    cp -R "$s/ui" "$s/shelf" "$s/i18n" "$r/usr/share/flea/"
    sed -i "s/^  \"version\": \"[^\"]*\",\$/  \"version\": \"$v\",/" "$r/usr/share/flea/shelf/manifest.json"
    # Its UI draws with the shell's own modules.
    for d in ui ui/boot; do
        ln -sfn /usr/share/kaizian/shell/Commons "$r/usr/share/flea/$d/Commons"
        ln -sfn /usr/share/kaizian/shell/Ui "$r/usr/share/flea/$d/Ui"
    done
    kz_deb_from_tree "$r" kaizian-flea "$v" "$DEPENDS" "Flea, a fast, keyboard-first file manager"
    ;;
remove) apt-get purge -y kaizian-flea >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
