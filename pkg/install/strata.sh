#!/bin/bash
# Strata, the file manager, from the tarball on its newest GitHub release, checked against the
# digest GitHub publishes, in a Debian package with its portal and "Show in folder" services.
#   strata.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
DEPENDS="libc6 (>= 2.39), libgcc-s1, libstdc++6, libcairo2, libgdk-pixbuf-2.0-0, libglib2.0-0t64, libpango-1.0-0, libpoppler-glib8t64, libxkbcommon0, libfontconfig1, libpulse0, libvulkan1, libwayland-client0, bubblewrap, ffmpeg, ffmpegthumbnailer, gvfs, gvfs-daemons, gvfs-backends"
case ${1:-} in
present) kz_deb_installed kaizian-strata ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    tag=$(kz_gh_asset lgse/strata 'strata-[0-9.]+-x86_64-unknown-linux-gnu\.tar\.gz' "$tmp/strata.tar.gz")
    echo "Strata $tag"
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
    kz_deb_from_tree "$r" kaizian-strata "${tag#v}" "$DEPENDS" "Strata, a file manager with columns and previews"
    ;;
remove) apt-get purge -y kaizian-strata >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
