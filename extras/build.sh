#!/usr/bin/env bash
# Builds the pieces of Kaizian's package set that Debian does not carry, each in a fresh
# Debian 13 container with Debian's own toolchain (trixie, plus trixie-backports where
# a newer one is needed). Every source is pinned: a release tarball checked by sha256
# (the same sum upstream's packaging uses) or a git tag checked against its commit.
#
# Output, per piece, in out/extras/<name>/:
#   root/      the files, laid out from / (debs/pack-extras.sh packs this tree)
#   DEPENDS    Debian runtime packages, found from what the binaries link against
#   VERSION    the pinned version
#
#   extras/build.sh [name...]     (podman + sudo, or PODMAN=podman rootless; memory-capped;
#                                 default: all pieces)
#   extras/build.sh --pieces      the current pieces' names, one per line
#   extras/build.sh --versions    "<piece> <version>" per line ("-" for a piece built from this
#                                 checkout: its version comes from git)
#   extras/build.sh --version <piece>   its version, a piece from this checkout's included
#   extras/build.sh --commit <piece>    the commit its package records (debs/lib.sh piece_commit)
#
# The ISO build does not run this: the image installs the extras from Kaizian's repository
# (debs/pack-extras.sh packs them, debs/publish.sh publishes them).
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
OUT=$REPO/out/extras

# name | version | source (url, git+url#tag, deb+url of a release's own .deb, or repo:<folder>
# of this checkout) | sha256 (tarball or .deb), commit (git), or for repo: the paths under the
# folder that make the program. A repo: piece is Kaizian's own code: its version is the one
# given plus the time and commit of the last change to those paths, so a change to them is a
# new version without anyone raising it.
PIECES=(
  "localsend-controller|2.0.4|repo:plugins/kaizian.localsend|controller LICENSE"
  "kaizian-screensaver|1.3.1+kaizian.1|https://github.com/NobleDoodle/kaizian-screensaver/archive/refs/tags/v1.3.1-kaizian.1.tar.gz|4639eeed2a3570b8aa15437875f1ba094d7340568817347af5a09de33c6d9bc1"
  "ttfx|0.5.1|https://github.com/NobleDoodle/ttfx/archive/refs/tags/v0.5.1.tar.gz|3f10b987b7690aa3caa2fa4f1749d8c7904e177380eff3e000d3422da8eb0134"
  "tzupdate|3.1.0|https://github.com/cdown/tzupdate/archive/refs/tags/3.1.0.tar.gz|aebf678afd261852bd3ebf4689a9a7382c3e4e43a92864b77cbee2d26ec62e22"
  "kaizian-calc|0.4.2+kaizian.1|https://github.com/NobleDoodle/kaizian-calc/archive/refs/tags/v0.4.2-kaizian.1.tar.gz|42eeb1ea70642ff8c9c589aaf075dfcb29e69ca2d2d6b27b8db2717fe1be93ad"
  "kaizian-snap|1.27.0+kaizian.1|https://github.com/NobleDoodle/kaizian-snap/archive/refs/tags/v1.27.0-kaizian.1.tar.gz|f4cc81911fbad1512d85c00d63466ca8b482407621c89d3d27534d19a98f054c"
  "plain|0.4.2+kaizian.2|https://github.com/NobleDoodle/kaizian-plain/archive/refs/tags/v0.4.2-kaizian.2.tar.gz|2d417b9d41a191858a88aede06f6a99002a07a2d9df3e5667a597f7774cac957"
  "capitaine-cursors|4|https://github.com/keeferrourke/capitaine-cursors/archive/r4/capitaine-cursors-4.tar.gz|41f66e9f4d41729dc5e9185aab3bc4a719fdcca939e6f3f590b6b811b28dedd2"
  "ghostty|1.4.0|https://release.files.ghostty.org/1.4.0/ghostty-1.4.0.tar.gz|cb188ac6c3a8278d5fd7bfef15d8c017104c87f638b5560eb38024a71ae0f005"
  "kaizian-zed|2.3.0+kaizian.3|https://github.com/NobleDoodle/kaizian-zed/archive/refs/tags/v2.3.0-kaizian.3.tar.gz|7eb5db8b79de24495df6d28aabb86b75ffc20f2001bf7ec56134fe8851ea05be"
  "kaizian-emacs|1.10.1+kaizian.1|https://github.com/NobleDoodle/kaizian-emacs/archive/refs/tags/v1.10.1-kaizian.1.tar.gz|551566ef6292da783337ff586f9e6cd8b3d802d9193ced579571fa878a2f60b5"
  "kaizian-write|0.7.9+kaizian.1|https://github.com/NobleDoodle/kaizian-write/archive/refs/tags/v0.7.9-kaizian.1.tar.gz|717addf83854922d5591456031f10f5f5240230ff69cf4ebfbebb1c297e32753"
  "kaizian-aether|4.33.0+kaizian.9|https://github.com/NobleDoodle/kaizian-aether/archive/refs/tags/v4.33.0-kaizian.9.tar.gz|3cae9ad0e37a01218fe9937e38ce08b997d88f1aac76774190533921991e02e8"
  "herdr|0.9.5|https://github.com/herdrdev/herdr/archive/refs/tags/v0.9.5.tar.gz|a2486b09a8153630f6a19e72606ba1c961a6194bce13c09cba67ccce5e4252de"
  "qtengine|0.2.4|https://github.com/kossLAN/qtengine/archive/0.2.4/qtengine-0.2.4.tar.gz|8f70dd48c7c2d6d897a1cc023a5436574cfdc288be4f5c0648c6474dd0b4ce87"
  "gpu-screen-recorder|6.2.1|git+https://repo.dec05eba.com/gpu-screen-recorder#6.2.1|663efa8d52ec9c4914d521be82f67769a456fdc7"
  "xdg-terminal-exec|0.14.4|git+https://github.com/Vladimir-csp/xdg-terminal-exec#v0.14.4|80d6ea72054089b59356919e0391a1395460788d"
  "ferricone|1.4.0|deb+https://github.com/NobleDoodle/ferricone/releases/download/v1.4.0/ferricone_1.4.0_amd64.deb|2be3731e023e8f231bb19b4359f959ba43d9f266fa8cce19055bafad9c10e216"
  "kaizian-disktree|0.11.0+kaizian.1|https://github.com/NobleDoodle/kaizian-disktree/archive/refs/tags/v0.11.0-kaizian.1.tar.gz|b12bc729c6fffa9fbdabef31b7f59cf5ac5dc7c6cbd2dd3234de1b6fd670ef5a"
)

die() { echo "extras/build.sh: $*" >&2; exit 1; }
# shellcheck source=../debs/lib.sh
. "$REPO/debs/lib.sh"

piece() {   # piece <name> -> "<version>|<source>|<pin>" of its PIECES line
    local p
    for p in "${PIECES[@]}"; do [[ ${p%%|*} != "$1" ]] || { echo "${p#*|}"; return; }; done
    die "$1 is not a piece"
}
# repo_paths <source> <pin> -> the paths a repo: piece's version follows, from the checkout's top
repo_paths() { local p; for p in $2; do echo "${1#repo:}/$p"; done; }
# piece_version <name> -> the version it is built and packed at. A repo: piece's needs git:
# <version>+kaizian.git<YYYYMMDDhhmmss>.<shortsha>, which sorts above a hand-raised
# <version>+kaizian.<n>.
piece_version() {
    local v src pin s paths
    IFS='|' read -r v src pin <<<"$(piece "$1")"
    if [[ $src == repo:* ]]; then
        mapfile -t paths < <(repo_paths "$src" "$pin")
        read -r s _ < <(stamp "${paths[@]}") || die "no commit touches ${paths[*]}"
        v+=+kaizian.git$s
    fi
    echo "$v"
}

case ${1:-} in
    --pieces) for p in "${PIECES[@]}"; do echo "${p%%|*}"; done; exit 0 ;;
    # The image installs each extra at this version from Kaizian's repository, and a piece built
    # from this checkout at the channel's (chroot/desktop.sh extra_version): no git there.
    --versions)
        for p in "${PIECES[@]}"; do
            IFS='|' read -r n v src _ <<<"$p"
            [[ $src != repo:* ]] || v=-
            echo "$n $v"
        done
        exit 0 ;;
    --version) piece_version "${2:?--version <piece>}"; exit 0 ;;
    --commit)
        IFS='|' read -r _ src pin <<<"$(piece "${2:?--commit <piece>}")"
        if [[ $src == repo:* ]]; then mapfile -t paths < <(repo_paths "$src" "$pin"); else paths=(); fi
        piece_commit "$2" "${paths[@]}"; exit 0 ;;
esac
mkdir -p "$OUT"
PODMAN=${PODMAN:-sudo podman}     # "podman" runs rootless, as for debs/build.sh

# Build dependencies per piece: "trixie packages ; trixie-backports packages"
builddeps() {
    case $1 in
        kaizian-screensaver) echo "pkg-config libxkbcommon-dev libfontconfig-dev libwayland-dev ; cargo rustc" ;;
        localsend-controller) echo " ; cargo rustc" ;;
        tzupdate)            echo "pkg-config ; cargo rustc" ;;
        ttfx)                echo "pkg-config ; cargo rustc" ;;
        kaizian-calc|kaizian-write)    echo "cmake g++ make qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-wayland-dev libgl-dev ;" ;;
        kaizian-snap)        echo "cmake ninja-build g++ pkg-config qt6-base-dev liblayershellqtinterface-dev libdeflate-dev libwayland-dev wayland-protocols libgl-dev tesseract-ocr tesseract-ocr-eng fonts-dejavu-core ;" ;;
        plain)               echo "locales cmake g++ make qt6-base-dev qt6-declarative-dev libgl-dev qml6-module-qtcore qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-templates qml6-module-qtquick-window qml6-module-qtqml-workerscript fonts-dejavu-core ;" ;;
        capitaine-cursors)   echo "inkscape x11-apps bc xvfb xauth ;" ;;
        ghostty)             echo "pkg-config xz-utils gettext minisign pandoc libgtk-4-dev libadwaita-1-dev libgtk4-layer-shell-dev libonig-dev libbz2-dev libx11-dev libwayland-dev wayland-protocols libfreetype-dev libharfbuzz-dev libfontconfig-dev libpng-dev zlib1g-dev libpixman-1-dev libglib2.0-dev ;" ;;
        kaizian-zed|kaizian-emacs|xdg-terminal-exec) echo ";" ;;
        kaizian-aether)      echo "build-essential pkg-config libgtk-3-dev libwebkit2gtk-4.1-dev ;" ;;
        herdr)               echo "pkg-config xz-utils ; cargo rustc" ;;
        qtengine)            echo "cmake g++ make extra-cmake-modules qt6-base-dev qt6-base-private-dev qt6-declarative-dev libkf6colorscheme-dev libkf6config-dev libkf6iconthemes-dev ;" ;;
        gpu-screen-recorder) echo "meson ninja-build pkg-config g++ libavcodec-dev libavformat-dev libavutil-dev libavfilter-dev libswresample-dev libx11-dev libxcomposite-dev libxrandr-dev libxfixes-dev libxdamage-dev libpulse-dev libva-dev libdrm-dev libcap-dev libwayland-dev wayland-protocols libpipewire-0.3-dev libspa-0.2-dev libdbus-1-dev libjpeg-dev libegl-dev libgl-dev libglvnd-dev libvulkan-dev libsystemd-dev ;" ;;
        ferricone)           echo ";" ;;
        kaizian-disktree)    echo "pkg-config clang libxkbcommon-dev libxkbcommon-x11-dev libwayland-dev libx11-xcb-dev libxcb1-dev libfontconfig-dev libfreetype-dev libvulkan-dev libasound2-dev libssl-dev libzstd-dev rustc-web cargo-web ;" ;;
    esac
}

# The build itself, run inside the container in the unpacked source (cwd), installing into $R.
recipe() {
    case $1 in
    localsend-controller) cat <<'EOS'
# The LocalSend panel's controller, from the plugin's own controller/ in this repository
# (the plugin's bin/localsend-controller runs it from here; nothing is downloaded).
cd controller
CARGO_BUILD_JOBS=2 cargo build --release --locked
install -D -m 0755 target/release/localsend-controller "$R/usr/lib/kaizian/localsend-controller"
install -D -m 0644 ../LICENSE "$R/usr/share/doc/kaizian-localsend-controller/LICENSE"
# The panel's QML is the plugin's, not this package's: keep it out of the QML scan below.
rm -rf ../widget ../service
EOS
    ;;
    kaizian-screensaver) cat <<'EOS'
CARGO_BUILD_JOBS=2 cargo build --release --locked
install -D -m 0755 target/release/kaizian-screensaver "$R/usr/lib/kaizian-screensaver/kaizian-screensaver"
install -D -m 0644 LICENSE "$R/usr/share/doc/kaizian-screensaver/LICENSE"
echo "libwayland-client0 libfontconfig1" >> /out/DEPENDS.extra   # loaded at runtime, not linked
EOS
    ;;
    xdg-terminal-exec) cat <<'EOS'
# The desktop's terminal launcher at a release newer than Debian 13's 0.12.3, which lacks
# --print-id, --app-id and --dir. Packaged under Debian's own name at a higher version, so
# apt replaces Debian's copy and keeps it replaced.
install -D -m 0755 xdg-terminal-exec "$R/usr/bin/xdg-terminal-exec"
help=$("$R/usr/bin/xdg-terminal-exec" --help 2>&1 || true)
[[ $help == *--print-id* ]] || { echo "xdg-terminal-exec lacks --print-id"; exit 1; }
for f in LICENSE COPYING README.md; do [[ -f $f ]] && install -D -m 0644 "$f" "$R/usr/share/doc/xdg-terminal-exec/$f"; done
true
EOS
    ;;
    ttfx) cat <<'EOS'
# Terminal text effects (Kaizian's ttfx fork; the lock screen's ttfx designs draw with it).
CARGO_BUILD_JOBS=2 cargo build --release --locked
install -D -m 0755 target/release/ttfx "$R/usr/bin/ttfx"
install -D -m 0644 LICENSE "$R/usr/share/doc/ttfx/LICENSE"
EOS
    ;;
    tzupdate) cat <<'EOS'
CARGO_BUILD_JOBS=2 cargo install --no-track --locked --root "$R/usr" --path .
install -D -m 0644 LICENSE "$R/usr/share/doc/tzupdate/LICENSE"
EOS
    ;;
    kaizian-calc|kaizian-write) cat <<'EOS'
# Kaizian's forks build on Debian 13's Qt 6.8 as they are (GuiPrivate is optional there).
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j2
install -D -m 0755 "build/$NAME" "$R/usr/bin/$NAME"
install -D -m 0644 LICENSE "$R/usr/share/doc/$NAME/LICENSE"
install -D -m 0644 fonts/OFL.txt "$R/usr/share/doc/$NAME/OFL.txt"
install -D -m 0644 "pkgbuild/$NAME.svg" "$R/usr/share/icons/hicolor/scalable/apps/$NAME.svg"
install -D -m 0644 "pkgbuild/$NAME.desktop" "$R/usr/share/applications/$NAME.desktop"
echo "qt6-wayland" >> /out/DEPENDS.extra
EOS
    ;;
    kaizian-snap) cat <<'EOS'
# Kaizian's screenshot and annotation tool (kaizian-capture-screenshot runs it), from Kaizian's
# fork, which carries the Debian 13 fixes (Qt 6.8, layer-shell-qt 6.3). It needs Qt >= 6.8,
# layer-shell-qt and the staging ext-image-copy-capture protocols: Debian 13 has all three,
# and Hyprland 0.55 offers the protocols. The tarball unpacks as /src here, not
# kaizian-snap-<version>, so the version is passed in.
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DKAIZIAN_SNAP_VERSION="$VER"
cmake --build build -j3 -- -k 0      # -k 0: every compile error at once, not the first
# Upstream's own smoke suite, offscreen, as the Arch package's check() runs it.
rt=$(mktemp -d); QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 XDG_RUNTIME_DIR=$rt ctest --test-dir build --output-on-failure --no-tests=error
DESTDIR="$R" cmake --install build
install -D -m 0644 README.md "$R/usr/share/doc/kaizian-snap/README.md"
install -D -m 0644 LICENSE "$R/usr/share/doc/kaizian-snap/LICENSE"
# Run, not linked: OCR (tesseract), the clipboard (wl-copy), Open (xdg-open), Wayland Qt.
echo "qt6-wayland tesseract-ocr tesseract-ocr-eng wl-clipboard xdg-utils" >> /out/DEPENDS.extra
EOS
    ;;
    plain) cat <<'EOS'
# Kaizian's default text editor (Kaizian's fork of Plain). Its version comes from the source folder's name
# (plain-<version>), so it builds from a copy named that way: the upstream version, without
# the fork's +kaizian.N (plain's CMake reads digits and dots only).
cp -a . "/tmp/plain-${VER%%+*}" && cd "/tmp/plain-${VER%%+*}"
# Its tests sort names naturally (file9 before file10), which Qt's collator does in a real
# locale but not in the container's C locale, as on any desktop: test in en_US.UTF-8.
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen && locale-gen >/dev/null
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j2
QT_QPA_PLATFORM=offscreen ctest --test-dir build --output-on-failure --no-tests=error
install -D -m 0755 build/plain "$R/usr/bin/plain"
install -D -m 0644 LICENSE "$R/usr/share/doc/plain/LICENSE"
install -D -m 0644 README.md "$R/usr/share/doc/plain/README.md"
install -D -m 0644 pkgbuild/plain.svg "$R/usr/share/icons/hicolor/scalable/apps/plain.svg"
install -D -m 0644 pkgbuild/plain.desktop "$R/usr/share/applications/plain.desktop"
# Wayland Qt, and the portal its Open and Save dialogs go through.
echo "qt6-wayland xdg-desktop-portal" >> /out/DEPENDS.extra
EOS
    ;;
    capitaine-cursors) cat <<'EOS'
# Kaizian's cursor (Debian doesn't package it). Rendered from its SVGs as Arch does: Inkscape
# 1.x's export flag (-o), whole-number sizes for Inkscape, every size up to xxxhd (24-48 px).
sed -i 's#-z -e#-o#' build.sh
sed -i -e 's#^  size=$(echo "$SVG_DIM\*$1" | bc)$#  size=$(echo "$SVG_DIM*$1/1" | bc)#' \
       -e 's#^  dpi=$(echo "$SVG_DPI\*$1" | bc)$#  dpi=$(echo "$SVG_DPI*$1/1" | bc)#' build.sh
[[ $(grep -c '\$1/1" | bc' build.sh) == 2 ]] && grep -q 'inkscape -o ' build.sh || { echo "capitaine build.sh patch did not apply"; exit 1; }
for variant in dark light; do xvfb-run -a ./build.sh --max-dpi xxxhd --type "$variant" >/dev/null; done
[[ -f dist/dark/cursors/left_ptr && -f dist/light/cursors/left_ptr ]] || { echo "no cursors rendered"; exit 1; }
install -d "$R/usr/share/icons"
cp -dr --no-preserve=ownership dist/dark "$R/usr/share/icons/capitaine-cursors"
cp -dr --no-preserve=ownership dist/light "$R/usr/share/icons/capitaine-cursors-light"
install -D -m 0644 COPYING "$R/usr/share/doc/capitaine-cursors/COPYING"
EOS
    ;;
    ghostty) cat <<'EOS'
# Kaizian's default terminal (not in Debian 13), from the official release tarball: it
# carries the compiled UI files, so Debian's older blueprint-compiler isn't needed. Its
# minisign signature is checked too, against the key in Ghostty's PACKAGING.md. Built
# with the Zig its build.zig.zon asks for (0.17.0, pinned); Zig dependencies by checksum.
curl -fsSL -o /tmp/src.tar.gz.minisig "$SRC.minisig"
minisign -Vm /tmp/src.tar.gz -x /tmp/src.tar.gz.minisig -P RWQlAjJC23149WL2sEpT/l0QKy7hMIFhYdQOFy0Z7z7PbneUgvlsnYcV
curl -fsSL -o /tmp/zig.tar.xz https://ziglang.org/download/0.17.0/zig-x86_64-linux-0.17.0.tar.xz
echo "1cbe9df9f27e6b78d14ccbca43b6703a404ef79ef1c463de901d7f088d4e2026  /tmp/zig.tar.xz" | sha256sum -c -
mkdir -p /tmp/zig && tar -xJf /tmp/zig.tar.xz -C /tmp/zig --strip-components=1
export ZIG_GLOBAL_CACHE_DIR=/tmp/zig-cache PATH=/tmp/zig:$PATH
# Every Zig dependency fetched first and unpacked for --system, exactly as Arch's 1.4.0
# package does (Ghostty's build.zig.zon.txt; Zig 0.17 keeps fetched packages as archives).
# One lives on codeberg.org, which can be down: the same commit is on GitHub, and Zig
# names it by the same content hash.
while IFS= read -r url; do
    for try in 1 2 3; do
        zig fetch "$url" >/dev/null 2>&1 && continue 2
        case $url in
        git+https://codeberg.org/ziglang/arocc#*) zig fetch "git+https://github.com/Vexu/arocc#${url##*#}" >/dev/null 2>&1 && continue 2 ;;
        esac
        sleep 15
    done
    echo "could not fetch $url"; exit 1
done < build.zig.zon.txt
for f in "$ZIG_GLOBAL_CACHE_DIR"/p/*.tar.gz; do
    d=${f%.tar.gz}; mkdir -p "$d"
    case ${d##*/} in
    N-V-__8AAIC5lwAVPJJzxnCAahSvZTIlG-HhtOvnM1uh-66x | N-V-__8AAMVLTABmYkLqhZPLXnMl-KyN38R8UVYqGrxqO26s | N-V-__8AANT61wB--nJ95Gj_ctmzAtcjloZ__hRqNw5lC1Kr) n=1 ;;
    aro-* | zigimg-*) n=1 ;;
    *) n=2 ;;
    esac
    tar -C "$d" -xzf "$f" --strip-components=$n
done
# HarfBuzz from Ghostty's own copy: Debian 13's 10.2 lacks HB_BUFFER_CLUSTER_LEVEL_GRAPHEMES.
DESTDIR="$R" zig build --system "$ZIG_GLOBAL_CACHE_DIR/p" -fno-sys=harfbuzz --prefix /usr -j2 -Doptimize=ReleaseFast -Dcpu=baseline -Dpie=true -Dgtk-x11=true \
    -Dversion-string="$VER-kaizian"
[[ -x $R/usr/bin/ghostty ]] || { echo "no ghostty binary"; exit 1; }
install -D -m 0644 LICENSE "$R/usr/share/doc/ghostty/LICENSE"
echo "libgtk4-layer-shell0" >> /out/DEPENDS.extra
EOS
    ;;
    kaizian-zed) cat <<'EOS'
# Zed in Kaizian's theme and font (Kaizian's fork of aps6/omazed; kaizian-install-editor-zed
# runs "kaizian-zed setup"): scripts only, the helpers where kaizian-zed looks for them.
install -D -m 0755 kaizian-zed "$R/usr/bin/kaizian-zed"
d=$R/usr/share/kaizian-zed
install -D -m 0755 kaizian-zed-generator.sh "$d/kaizian-zed-generator.sh"
install -D -m 0644 kaizian-zed-theme.tpl "$d/kaizian-zed-theme.tpl"
install -D -m 0755 kaizian-zed-font.sh "$d/kaizian-zed-font.sh"
install -D -m 0644 LICENSE "$R/usr/share/doc/kaizian-zed/LICENSE"
echo "jq perl" >> /out/DEPENDS.extra
EOS
    ;;
    kaizian-emacs) cat <<'EOS'
# Emacs in Kaizian's theme and font (Kaizian's fork of scottjones/omarchy-emacs;
# kaizian-install-editor-emacs): config, theme hooks and scripts.
d=$R/usr/share/kaizian-emacs
install -d -m 0755 "$d/config/themes"
install -D -m 0644 config/init.el "$d/config/init.el"
install -D -m 0644 config/kaizian.el "$d/config/kaizian.el"
install -D -m 0644 config/shell-bashrc "$d/config/shell-bashrc"
install -D -m 0644 config/themes/kaizian-theme.el "$d/config/themes/kaizian-theme.el"
install -D -m 0644 kaizian-colors.el.tpl "$d/kaizian-colors.el.tpl"
install -D -m 0755 hooks/font-set "$d/hooks/font-set"
install -D -m 0755 hooks/theme-set "$d/hooks/theme-set"
for b in kaizian-emacs-setup kaizian-emacs-sync-hooks kaizian-restart-emacs kaizian-install-emacs; do
    install -D -m 0755 "bin/$b" "$R/usr/bin/$b"
done
install -D -m 0644 LICENSE "$R/usr/share/doc/kaizian-emacs/LICENSE"
EOS
    ;;
    kaizian-aether) cat <<'EOS'
# Kaizian's fork of Aether (the theme designer), built from source with Wails: Go 1.25 and
# Node 22 as Aether asks (Debian 13 has 1.24 and 20), both pinned by sha256. Updates come
# with Kaizian's packages (packageUpdateCommand), so Aether never replaces itself.
curl -fsSL -o /tmp/go.tgz https://go.dev/dl/go1.25.14.linux-amd64.tar.gz
echo "a21ae5633a269bcd7e90cf767e48225633795e99d831742cbf3397064fee7712  /tmp/go.tgz" | sha256sum -c -
tar -C /usr/local -xzf /tmp/go.tgz
curl -fsSL -o /tmp/node.txz https://nodejs.org/dist/v22.24.0/node-v22.24.0-linux-x64.tar.xz
echo "d97f6cf3dcda8aac8401ffc168b0e6b6debb387a10816752e40e4bc88de33fa2  /tmp/node.txz" | sha256sum -c -
mkdir -p /opt/node && tar -C /opt/node --strip-components=1 -xJf /tmp/node.txz
export PATH=/usr/local/go/bin:/opt/node/bin:/root/go/bin:$PATH GOFLAGS=-mod=readonly
go install github.com/wailsapp/wails/v2/cmd/wails@v2.16.0
wails build -tags webkit2_41 -ldflags "-X aether/internal/update.packageUpdateCommand=kaizian-update -X aether/cli.Version=${VER/+/-}"
install -D -m 0755 build/bin/aether "$R/usr/bin/aether"
install -D -m 0644 build/linux/aether.desktop "$R/usr/share/applications/aether.desktop"
install -D -m 0644 li.oever.aether.url-handler.desktop "$R/usr/share/applications/li.oever.aether.url-handler.desktop"
install -D -m 0644 icon.png "$R/usr/share/pixmaps/aether.png"
install -D -m 0644 assets/aether-icon-512.png "$R/usr/share/icons/hicolor/512x512/apps/aether.png"
install -D -m 0644 LICENSE "$R/usr/share/doc/kaizian-aether/LICENSE"
# The build tree's own node_modules hold QML-free web code; the QML scan below must not
# read the frontend, and Wails links WebKitGTK and GTK 3, found by ldd.
rm -rf frontend/node_modules
EOS
    ;;
    herdr) cat <<'EOS'
# Zig is a build tool here only (herdr links a Zig-built library); pinned like upstream's PKGBUILD.
curl -fsSL -o /tmp/zig.tar.xz https://ziglang.org/download/0.16.0/zig-x86_64-linux-0.16.0.tar.xz
echo "70e49664a74374b48b51e6f3fdfbf437f6395d42509050588bd49abe52ba3d00  /tmp/zig.tar.xz" | sha256sum -c -
mkdir -p /tmp/zig && tar -xJf /tmp/zig.tar.xz -C /tmp/zig --strip-components=1
export ZIG=/tmp/zig/zig ZIG_GLOBAL_CACHE_DIR=/tmp/zig-cache PATH=/tmp/zig:$PATH
CARGO_BUILD_JOBS=2 cargo build --release --locked
install -D -m 0755 target/release/herdr "$R/usr/bin/herdr"
install -D -m 0644 LICENSE "$R/usr/share/doc/herdr/LICENSE"
EOS
    ;;
    qtengine) cat <<'EOS'
# Upstream asks for Qt >= 6.9 and KDE Frameworks >= 6.20; Debian 13 has Qt 6.8.2 and
# Frameworks 6.13. Lowered to Debian's versions: the build itself proves the APIs exist.
sed -i -e 's/^set(QT6_MIN_VERSION 6.9)$/set(QT6_MIN_VERSION 6.8)/' -e 's/^set(KF6_MIN_VERSION "6.20.0")$/set(KF6_MIN_VERSION "6.13.0")/' CMakeLists.txt
grep -q '^set(QT6_MIN_VERSION 6.8)$' CMakeLists.txt && grep -q '^set(KF6_MIN_VERSION "6.13.0")$' CMakeLists.txt || { echo "qtengine version patch did not apply"; exit 1; }
echo "patched: CMakeLists.txt (Qt 6.8 / KF6 6.13 minimums)"
# Qt 6.9 split QJsonParseError into its own header; in 6.8 it is declared in qjsondocument.h.
grep -rl "#include <qjsonparseerror.h>" src | xargs -r sed -i "s/#include <qjsonparseerror.h>/#include <qjsondocument.h>/"
echo "patched: qjsonparseerror.h -> qjsondocument.h"
plugdir=$(qtpaths6 --query QT_INSTALL_PLUGINS)
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_SKIP_INSTALL_RPATH=ON \
    -DCMAKE_REQUIRE_FIND_PACKAGE_Qt6QuickControls2=ON -DBUILD_QT5=OFF -DQT6_PLUGINDIR="${plugdir#/usr/}"
cmake --build build -j2
DESTDIR="$R" cmake --install build
install -D -m 0644 LICENSE "$R/usr/share/doc/qtengine/LICENSE"
EOS
    ;;
    gpu-screen-recorder) cat <<'EOS'
meson setup build --prefix=/usr --buildtype=release -Dstrip=true -Dsystemd=true -Dffmpeg_static=false
meson compile -C build -j 2
meson install -C build --destdir "$R"
install -D -m 0644 LICENSE "$R/usr/share/doc/gpu-screen-recorder/LICENSE" 2>/dev/null || true
# The KMS capture helper needs CAP_SYS_ADMIN (Arch's post_install); the installer sets it.
echo "usr/bin/gsr-kms-server cap_sys_admin=ep" > /out/SETCAP
EOS
    ;;
    ferricone) cat <<'EOS'
# Ferricone Player (NobleDoodle/ferricone, GPL-3.0-or-later), a media player on libVLC 4, which
# it bundles under /opt/ferricone (Debian 13 has VLC 3, and building libVLC 4 here would take an
# hour). Its own release workflow builds it on Ubuntu 22.04 and signs its checksums; this takes
# that release's .deb as it is, files and all, and only the dependencies become Debian 13's.
# The release names 22.04's packages, which Debian 13's t64 libraries provide: installing it
# here proves it installs, and each name becomes the package that provides it on Debian 13.
# Recommends count too (the player dlopens ALSA, GBM, libsecret and the XCB extras), and
# xdg-desktop-portal is the desktop's own. Ferricone knows a copy from Kaizian's archive by its
# -0kaizian revision and leaves its updates to kaizian-update.
recommends=$(dpkg-deb -f /tmp/src.deb Recommends | tr ',' '\n' | sed 's/(.*//; s/|.*//; s/[[:space:]]//g' | sed '/^$/d')
# shellcheck disable=SC2086
apt-get install -y -qq --no-install-recommends /tmp/src.deb $recommends >/dev/null
cp -a /src/deb/. "$R/"
dpkg-query -W -f='${Package}\t${Provides}\n' > /tmp/provides
for dep in $(dpkg-deb -f /tmp/src.deb Depends Recommends | sed 's/^[A-Za-z]*: //' | tr ',' '\n' | sed 's/(.*//; s/|.*//; s/[[:space:]]//g' | sed '/^$/d'); do
    real=$(awk -F'\t' -v d="$dep" '$1 == d { print $1; exit }' /tmp/provides)
    [[ -n $real ]] || real=$(awk -F'\t' -v d="$dep" '{ n = split($2, a, /, */); for (i = 1; i <= n; i++) { sub(/ .*/, "", a[i]); if (a[i] == d) { print $1; exit } } }' /tmp/provides)
    [[ -n $real ]] || { echo "ferricone: nothing provides $dep on Debian 13"; exit 1; }
    echo "$real" >> /out/DEPENDS.extra
done
[[ -x $R/opt/ferricone/bin/ferricone ]] || { echo "ferricone: the release has no /opt/ferricone/bin/ferricone"; exit 1; }
EOS
    ;;
    kaizian-disktree) cat <<'EOS'
# disktree from Kaizian's fork. Its colors come from gpui-kaizian, Kaizian's fork of the
# GPUI component crate it is drawn with (a git dependency its Cargo.lock pins by commit),
# which reads and follows ~/.local/state/kaizian/current. Debian 13's newest Rust is rustc-web.
CARGO_BUILD_JOBS=2 cargo build --release --locked -p disktree-app
install -D -m 0755 target/release/disktree "$R/usr/bin/disktree"
install -D -m 0644 assets/disktree.svg "$R/usr/share/icons/hicolor/scalable/apps/disktree.svg"
install -d -m 0755 "$R/usr/share/applications"
sed -e "s|@BINDIR@|/usr/bin|" -e "s|@VERSION@|${VER%%+*}|" packaging/disktree.desktop.in > "$R/usr/share/applications/disktree.desktop"
chmod 0644 "$R/usr/share/applications/disktree.desktop"
install -D -m 0644 LICENSE "$R/usr/share/doc/kaizian-disktree/LICENSE"
install -D -m 0644 README.md "$R/usr/share/doc/kaizian-disktree/README.md"
echo "libwayland-client0 libxkbcommon0 libxkbcommon-x11-0 libxcb1 libglvnd0 libvulkan1" >> /out/DEPENDS.extra   # loaded at runtime, not linked
EOS
    ;;
    esac
}

# Host networking: a build only reaches out (apt, the pinned sources), and Kaizian's
# firewall denies routed traffic, which leaves a bridged container without a network.
want=("$@")
for p in "${PIECES[@]}"; do
    IFS='|' read -r name _ src pin <<<"$p"
    if ((${#want[@]})) && [[ " ${want[*]} " != *" $name "* ]]; then continue; fi
    ver=$(piece_version "$name")
    if [[ -d $OUT/$name/root && $(cat "$OUT/$name/VERSION" 2>/dev/null) == "$ver" ]]; then
        echo "== $name $ver already built"; continue
    fi
    echo "== $name $ver"
    # A failed build leaves root-owned files (a rootless one: files of the container's users).
    if [[ $PODMAN == sudo* ]]; then sudo rm -rf "${OUT:?}/$name"; else podman unshare rm -rf "${OUT:?}/$name"; fi
    mkdir -p "$OUT/$name"
    IFS=';' read -r bd_main bd_bp <<<"$(builddeps "$name")"
    mem=3g; [[ $name == ghostty ]] && mem=16g    # Zig compiles Ghostty (and glslang) in one process
    [[ $name == kaizian-aether ]] && mem=6g       # Go, Vite and the Wails build
    [[ $name == kaizian-disktree ]] && mem=6g     # GPUI, linked with thin LTO in one codegen unit
    repo_mount=(); [[ $src == repo:* ]] && repo_mount=(-v "$REPO/${src#repo:}":/repo-src:ro)
    proxy_env=(); [[ -n ${KAIZIAN_BUILD_PROXY:-} ]] && for v in http_proxy https_proxy HTTP_PROXY HTTPS_PROXY; do proxy_env+=(-e "$v=$KAIZIAN_BUILD_PROXY"); done
    $PODMAN run --rm --network "${KAIZIAN_BUILD_NET:-host}" "${proxy_env[@]}" --memory=$mem --memory-swap=$mem -v "$OUT/$name":/out:Z "${repo_mount[@]}" \
        -e NAME="$name" -e VER="$ver" -e SRC="$src" -e PIN="$pin" -e BD_MAIN="$bd_main" -e BD_BP="$bd_bp" \
        -e RECIPE="$(recipe "$name")" docker.io/library/debian:trixie bash -c '
        set -euo pipefail
        export DEBIAN_FRONTEND=noninteractive R=/out/root
        echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
        apt-get update -qq
        # shellcheck disable=SC2086
        apt-get install -y -qq --no-install-recommends ca-certificates curl git xz-utils file $BD_MAIN >/dev/null
        # shellcheck disable=SC2086
        [[ -z ${BD_BP// } ]] || apt-get install -y -qq --no-install-recommends -t trixie-backports $BD_BP >/dev/null
        mkdir /src && cd /src
        if [[ $SRC == repo:* ]]; then
            cp -a /repo-src/. .
        elif [[ $SRC == deb+* ]]; then
            # A release .deb, laid out under /src/deb for the recipe; the file stays at /tmp/src.deb.
            curl -fsSL -o /tmp/src.deb "${SRC#deb+}"; echo "$PIN  /tmp/src.deb" | sha256sum -c -
            dpkg-deb -x /tmp/src.deb /src/deb
        elif [[ $SRC == git+* ]]; then
            url=${SRC#git+}; tag=${url##*#}; url=${url%#*}
            git clone -q --depth 1 --branch "$tag" "$url" . 2>/dev/null
            got=$(git rev-parse HEAD); [[ $got == "$PIN" ]] || { echo "commit $got is not the pinned $PIN"; exit 1; }
        else
            curl -fsSL -o /tmp/src.tar.gz "$SRC"; echo "$PIN  /tmp/src.tar.gz" | sha256sum -c -
            tar -xzf /tmp/src.tar.gz --strip-components=1
        fi
        mkdir -p "$R"
        eval "$RECIPE"
        # Runtime packages: whatever owns the libraries the installed ELF files link against.
        find "$R" -type f -exec sh -c "file -b \"\$1\" 2>/dev/null | grep -q ^ELF" _ {} \; -print 2>/dev/null |
            xargs -r ldd 2>/dev/null | awk "/=> \\// {print \$3}" | sort -u |
            xargs -r -n1 sh -c "dpkg -S \"\$(readlink -f \"\$1\")\" 2>/dev/null || dpkg -S \"\$1\" 2>/dev/null" _ |
            cut -d: -f1 | sort -u | grep -vx "libc6\|libgcc-s1\|libstdc++6" > /out/DEPENDS || true
        # QML modules load at runtime, not through ldd: map each import to its qml6-module-* package.
        find /src -name "*.qml" -exec grep -hoE "^import +Q[A-Za-z0-9.]+" {} + 2>/dev/null |
            awk "{print \$2}" | sort -u | while read -r m; do
                # A style or submodule (QtQuick.Controls.Material) ships in its parent module package.
                t=$m; pkg=""
                while [[ -n $t ]]; do
                    c=qml6-module-$(echo "$t" | tr "A-Z." "a-z-")
                    apt-cache show "$c" >/dev/null 2>&1 && { pkg=$c; break; }
                    [[ $t == *.* ]] && t=${t%.*} || t=""
                done
                [[ -n $pkg ]] && echo "$pkg" || echo "  (no Debian package for QML import $m)" >&2
            done >> /out/DEPENDS
        [[ -f /out/DEPENDS.extra ]] && { tr " " "\n" < /out/DEPENDS.extra >> /out/DEPENDS; rm /out/DEPENDS.extra; }
        sort -u -o /out/DEPENDS /out/DEPENDS
        echo "depends: $(tr "\n" " " < /out/DEPENDS)"'
    echo "$ver" > "$OUT/$name/VERSION"
    [[ $PODMAN != sudo* ]] || sudo chown -R "$(id -u):$(id -g)" "$OUT/$name"
    (cd "$OUT/$name/root" && find . -type f | sed 's|^\.||' | head -12) || true   # head closes the pipe early
done
