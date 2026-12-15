#!/bin/bash
# Zen browser (upstream package: zen-browser-bin) from its newest GitHub release, checked against the
# digest GitHub publishes, into /opt/zen-browser (where Kaizian's Firefox policy goes).
#   zen-browser.sh present|install|remove        (install and remove as root)
set -euo pipefail
source "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}/lib.sh"
dir=/opt/zen-browser
case ${1:-} in
present) [[ -x $dir/zen && -x /usr/bin/zen-browser ]] ;;
install)
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    tag=$(kz_gh_asset zen-browser/desktop 'zen\.linux-x86_64\.tar\.xz' "$tmp/zen.tar.xz")
    echo "Zen $tag"
    apt-get install -y --no-install-recommends libgtk-3-0t64 libdbus-glib-1-2 libxt6t64 libasound2t64 libx11-xcb1 >/dev/null
    rm -rf "$dir.new"; mkdir -p "$dir.new"
    tar -xJf "$tmp/zen.tar.xz" -C "$dir.new" --strip-components=1
    [[ -x $dir.new/zen ]] || { echo "the Zen archive has no zen binary" >&2; exit 1; }
    # Keep Kaizian's policies (distribution/) across an update.
    [[ -d $dir/distribution ]] && cp -a "$dir/distribution" "$dir.new/"
    rm -rf "$dir"; mv "$dir.new" "$dir"
    ln -sfn "$dir/zen" /usr/bin/zen-browser
    install -D -m 0644 "$dir/browser/chrome/icons/default/default128.png" /usr/share/icons/hicolor/128x128/apps/zen-browser.png
    cat > /usr/share/applications/zen.desktop <<'DESKTOP'
[Desktop Entry]
Name=Zen Browser
Comment=Experience tranquillity while browsing the web without people tracking you!
Exec=zen-browser %u
Icon=zen-browser
Type=Application
MimeType=text/html;text/xml;application/xhtml+xml;x-scheme-handler/http;x-scheme-handler/https;application/x-xpinstall;application/pdf;application/json;
StartupWMClass=zen
Categories=Network;WebBrowser;
StartupNotify=true
Terminal=false
Actions=new-window;new-private-window;

[Desktop Action new-window]
Name=Open a New Window
Exec=zen-browser --new-window %u

[Desktop Action new-private-window]
Name=Open a New Private Window
Exec=zen-browser --private-window %u
DESKTOP
    update-desktop-database -q /usr/share/applications 2>/dev/null || true
    ;;
remove) rm -rf "$dir" /usr/bin/zen-browser /usr/share/applications/zen.desktop /usr/share/icons/hicolor/128x128/apps/zen-browser.png ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
