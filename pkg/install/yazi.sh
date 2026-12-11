#!/bin/bash
# Yazi, the terminal file manager (not in Debian 13), from the .deb on its newest GitHub
# release, checked against the digest GitHub publishes. The .deb has no launcher entry, and
# without one it could not open folders: Kaizian adds it.
#   yazi.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
ENTRY=/usr/share/applications/yazi.desktop
case ${1:-} in
present) command -v yazi >/dev/null && [[ -f $ENTRY ]] ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    tag=$(kz_gh_asset sxyazi/yazi 'yazi-x86_64-unknown-linux-gnu\.deb' "$tmp/yazi.deb")
    echo "Yazi $tag"
    chmod 0644 "$tmp/yazi.deb"
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$tmp/yazi.deb" >/dev/null
    cat > "$ENTRY" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Yazi
GenericName=File Manager
Comment=File manager in the terminal
Exec=kaizian-launch-tui yazi %f
TryExec=yazi
Icon=system-file-manager
Terminal=false
Categories=System;FileTools;FileManager;
MimeType=inode/directory;
Keywords=files;folder;manager;terminal;
StartupWMClass=org.kaizian.yazi
DESKTOP
    chmod 0644 "$ENTRY"
    ;;
remove) rm -f "$ENTRY"; apt-get purge -y yazi >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
