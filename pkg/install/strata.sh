#!/bin/bash
# Strata, the file manager, from Kaizian's fork (NobleDoodle/kaizian-strata, MIT, of lgse/strata):
# the release tarball for the pinned tag, built for Debian 13 without the in-app updater by the
# fork's packaging/kaizian-release and checked against the pinned SHA-256, in a Debian package
# with its portal and "Show in folder" services.
#   strata.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
TAG=v1.3.1-kaizian.1
SHA256=17baabae293b99f4584c36e20d0a3c6556812d1434aa99c5c60e6ebc645c5f3f
URL=https://github.com/NobleDoodle/kaizian-strata/releases/download/$TAG/kaizian-strata-${TAG#v}-x86_64-linux-gnu.tar.gz
DEPENDS="libc6 (>= 2.39), libgcc-s1, libstdc++6, libcairo2, libgdk-pixbuf-2.0-0, libglib2.0-0t64, libpango-1.0-0, libpoppler-glib8t64, libxkbcommon0, libfontconfig1, libpulse0, libvulkan1, libwayland-client0, bubblewrap, ffmpeg, ffmpegthumbnailer, gvfs, gvfs-daemons, gvfs-backends"
case ${1:-} in
present) kz_deb_installed kaizian-strata ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    kz_fetch "$URL" "$SHA256" "$tmp/strata.tar.gz"
    echo "Strata $TAG"
    mkdir "$tmp/src"
    tar -xzf "$tmp/strata.tar.gz" -C "$tmp/src" --strip-components=1 --no-same-owner
    s=$tmp/src r=$tmp/root
    install -D -m 0755 -t "$r/usr/bin" "$s/strata"
    install -D -m 0644 -t "$r/usr/share/applications" "$s/io.github.lgse.Strata.desktop"
    install -D -m 0644 -t "$r/usr/share/icons/hicolor/scalable/apps" "$s/io.github.lgse.Strata.svg"
    install -D -m 0644 -t "$r/usr/share/dbus-1/services" "$s/io.github.lgse.Strata.FileManager1.service"
    install -D -m 0644 -t "$r/usr/share/xdg-desktop-portal/portals" "$s/portal/strata.portal"
    sed 's|@STRATA_EXECUTABLE@|/usr/bin/strata|' "$s/portal/org.freedesktop.impl.portal.desktop.strata.service.in" \
        > "$r/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.strata.service"
    install -D -m 0644 -t "$r/usr/share/doc/kaizian-strata" "$s/LICENSE" "$s/THIRD_PARTY_LICENSES.md" "$s/UnRAR.txt"
    v=${TAG#v}; kz_deb_from_tree "$r" kaizian-strata "${v/-kaizian/+kaizian}" "$DEPENDS" "Strata, a file manager with columns and previews"
    ;;
remove) apt-get purge -y kaizian-strata >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
