#!/usr/bin/env bash
# Runs INSIDE the installed test system (chroot), started by tests/omarchy-trial.sh.
# Puts Omarchy 4.6's desktop (config + shell) on Debian's own packages only, so a boot
# shows what works and what breaks. An experiment: not part of the installer.
set -uo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C
U=${TRIAL_USER:-tester}
REF=${UPSTREAM_REF:-v4.6.0}
O=/usr/share/omarchy
step() { echo; echo "=== $*"; }

# install_each [-t suite] pkg...: one apt call per package, so a missing one is named and skipped.
install_each() {
    local t=() p ok=() miss=()
    [[ $1 == -t ]] && { t=(-t "$2"); shift 2; }
    for p in "$@"; do
        if apt-get install -y -qq --no-install-recommends "${t[@]}" "$p" >/dev/null 2>&1; then ok+=("$p"); else miss+=("$p"); fi
    done
    echo "installed: ${ok[*]:-none}"
    echo "MISSING:   ${miss[*]:-none}"
}

step "apt update"
apt-get update -qq

step "Hyprland tools + Quickshell (trixie-backports)"
install_each -t trixie-backports quickshell hypridle hyprlock hyprpaper hyprsunset hyprpicker \
    hyprland-qt-support hyprland-guiutils xdg-desktop-portal-hyprland uwsm wl-clipboard

step "Qt / QML modules the shell imports (trixie)"
install_each qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-templates \
    qml6-module-qtquick-layouts qml6-module-qtquick-shapes qml6-module-qtquick-effects \
    qml6-module-qtquick-window qml6-module-qtqml-models qml6-module-qtqml-workerscript \
    qml6-module-qt5compat-graphicaleffects qml6-module-qtmultimedia qt6-svg-plugins \
    qt6-image-formats-plugins qt6-wayland

step "Tools Omarchy's scripts call (trixie)"
install_each curl gawk jq gum brightnessctl playerctl pamixer grim slurp imagemagick libnotify-bin \
    inotify-tools socat udisks2 gnome-keyring bluez upower fzf eza bat zoxide ripgrep fd-find \
    starship btop fastfetch alacritty foot kitty xdg-terminal-exec xdg-user-dirs lua5.4 \
    fonts-jetbrains-mono fonts-noto-color-emoji fonts-noto-cjk fonts-font-awesome \
    gnome-themes-extra adwaita-icon-theme swayosd mako-notifier tmux git neovim

# Omarchy's scripts use gawk features (RT, ...); Arch's awk is gawk, Debian's default is mawk.
update-alternatives --set awk /usr/bin/gawk >/dev/null 2>&1; readlink -f /usr/bin/awk

step "Omarchy $REF -> $O"
if [[ ! -d $O/.git ]]; then
    rm -rf "$O"
    git clone --quiet --depth 1 --branch "$REF" https://github.com/omacom/omarchy.git "$O" || { echo "CLONE FAILED"; exit 1; }
fi
git -C "$O" log --oneline -1
n=0
# /usr/bin, as on Omarchy: its systemd units call /usr/bin/omarchy-*. Never replace a Debian file.
for f in "$O"/bin/*; do
    [[ -f $f && -x $f ]] || continue
    t=/usr/bin/${f##*/}
    if [[ ! -e $t || -L $t ]]; then ln -sf "$f" "$t"; n=$((n + 1)); else echo "kept Debian's $t"; fi
done
echo "linked $n omarchy-* commands into /usr/bin"
install -D -m 0644 "$O/etc/profile.d/omarchy.sh" /etc/profile.d/omarchy.sh
mkdir -p /etc/environment.d
printf 'OMARCHY_PATH=%s\n' "$O" > /etc/environment.d/90-omarchy.conf

step "Omarchy's default/ system files (per docs/file-layout.md)"
D=$O/default
install -D -m 0644 "$D/fonts/omarchy/omarchy.ttf" /usr/share/fonts/omarchy/omarchy.ttf
install -D -m 0644 "$D/fontconfig/conf.avail/50-omarchy.conf" /usr/share/fontconfig/conf.avail/50-omarchy.conf
ln -sf /usr/share/fontconfig/conf.avail/50-omarchy.conf /etc/fonts/conf.d/50-omarchy.conf
fc-cache -f >/dev/null 2>&1; fc-list | grep -ci omarchy | sed 's/^/omarchy font faces: /'
install -D -m 0644 "$D/uwsm/env.d/10-omarchy" /usr/share/uwsm/env.d/10-omarchy
install -D -m 0644 -t /usr/share/xdg-terminal-exec "$D"/xdg-terminal-exec/*.list
install -D -m 0644 -t /usr/lib/environment.d "$D"/environment.d/*.conf
cp -R "$D"/systemd/user/. /usr/lib/systemd/user/
# Omarchy 4.6 idles and draws the wallpaper from its shell; Debian's hypridle/hyprpaper
# user units would only fight it (hypridle has no hypridle.conf to read at all).
systemctl --global mask hypridle.service hyprpaper.service 2>&1
# Shift+Caps compose option: libxkbcommon reads /etc/xkb before the system rules.
cp -R "$O/etc/xkb/." /etc/xkb/ 2>/dev/null || { mkdir -p /etc/xkb && cp -R "$O/etc/xkb/." /etc/xkb/; }
ls -R /etc/xkb | tr '\n' ' '; echo
# Arch merged sbin into bin; Omarchy's scripts call swapon, rfkill... by bare name.
cat > /etc/profile.d/kaizian-sbin.sh <<'SBIN'
case ":$PATH:" in *:/usr/sbin:*) ;; *) PATH=$PATH:/usr/local/sbin:/usr/sbin:/sbin ;; esac
SBIN
printf '\n# Kaizian: Arch has no separate sbin\ncase ":$PATH:" in *:/usr/sbin:*) ;; *) export PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin" ;; esac\n' >> /usr/share/uwsm/env.d/10-omarchy

step "Compiled Omarchy pieces (extras/build.sh)"
for d in /root/extras/*/; do
    [[ -d $d ]] || continue
    n=$(basename "$d")
    install -D -m 0755 "$d/$n" "/usr/lib/$n/$n"
    install -D -m 0644 "$d/LICENSE" "/usr/share/doc/$n/LICENSE"
    echo "$n $(cat "$d/VERSION") -> /usr/lib/$n/$n"
done

step "Theme wallpapers (omarchy-themes-backgrounds, pinned like its PKGBUILD)"
BG_VER=2026.12.01 BG_SHA=b2b779c26ccc2049a93540afd27fee88899ac1d2163e304a812fadb695f15ca4
if [[ ! -f /usr/share/doc/omarchy-themes-backgrounds/VERSION ]] || [[ $(cat /usr/share/doc/omarchy-themes-backgrounds/VERSION) != "$BG_VER" ]]; then
    curl -fsSL -o /tmp/bg.tar.gz "https://github.com/omacom/omarchy-themes-backgrounds/archive/refs/tags/v$BG_VER.tar.gz" &&
        echo "$BG_SHA  /tmp/bg.tar.gz" | sha256sum -c - && rm -rf /tmp/bg && mkdir /tmp/bg &&
        tar -xzf /tmp/bg.tar.gz -C /tmp/bg --strip-components=1 && (
            cd /tmp/bg
            for still in */*; do
                [[ -f $still ]] || continue
                install -D -m 0644 "$still" "$O/themes/${still%%/*}/backgrounds/${still#*/}"
            done
            install -D -m 0644 LICENSE /usr/share/doc/omarchy-themes-backgrounds/LICENSE
        ) && echo "$BG_VER" > /usr/share/doc/omarchy-themes-backgrounds/VERSION
    rm -rf /tmp/bg /tmp/bg.tar.gz
fi
ls "$O"/themes/*/backgrounds/* 2>/dev/null | wc -l | sed 's/^/wallpapers: /'
ls "$O/themes/tokyo-night/backgrounds" 2>/dev/null | head -3

step "Debian patches (Qt 6.8 parser, Hyprland 0.55 events)"
# 'native' is a reserved word to Qt 6.8's QML parser (2 of 154 files; qmlformat check).
for f in "$O/shell/plugins/background/Background.qml" "$O/shell/services/BackgroundIntro.qml"; do
    perl -pi -e 's/\bnative\b(?=\.|\s*(?:===|&&|=\s))/nativeSz/g' "$f"
    grep -c nativeSz "$f" | sed "s|^|${f##*/}: nativeSz x|"
done
# DelegateChooser/DelegateChoice moved into QtQml.Models in Qt 6.9; Qt 6.8 has them in Qt.labs.qmlmodels.
install_each qml6-module-qt-labs-qmlmodels
grep -q '^import Qt.labs.qmlmodels' "$O/shell/plugins/bar/Bar.qml" ||
    sed -i 's/^import QtQml.Models$/import QtQml.Models\nimport Qt.labs.qmlmodels/' "$O/shell/plugins/bar/Bar.qml"
grep -n '^import Qt' "$O/shell/plugins/bar/Bar.qml"
# Hyprland 0.55's monitor object has no .reserved yet.
sed -i 's/^  local reserved = monitor\.reserved$/  local reserved = monitor.reserved or { top = 0, bottom = 0, left = 0, right = 0 }/' "$O/default/hypr/qconsole.lua"
grep -n 'local reserved' "$O/default/hypr/qconsole.lua"
# foot 1.21 (trixie): [colors] not [colors-dark], no blur=, and the cursor color lives in [cursor].
T=$O/default/themed/foot.ini.tpl
if grep -q '^\[colors-dark\]$\|^blur=\|^cursor=' "$T"; then
    cur=$(sed -n 's/^cursor=//p' "$T")
    sed -i -e 's/^\[colors-dark\]$/[colors]/' -e '/^blur=/d' -e '/^# Blur only applies/d' -e '/^# and foot reads it only at launch/d' -e '/^cursor=/d' "$T"
    [[ -n $cur ]] && printf '\n[cursor]\ncolor=%s\n' "$cur" >> "$T"
fi
grep -n '^\[' "$T"
# workspace.special_active is newer than Hyprland 0.55: register it only where it exists.
# Hyprland reports an unknown event even inside pcall, so the hook becomes a call to a no-op.
sed -i -e 's/^hl\.on("workspace\.special_active", /;(function() end)("workspace.special_active", /' \
       -e 's/^pcall(hl\.on, "workspace\.special_active", /;(function() end)("workspace.special_active", /' "$O/default/hypr/qconsole.lua"
grep -n 'special_active' "$O/default/hypr/qconsole.lua" | head -1

step "JetBrainsMono Nerd Font (not in Debian; upstream release, pinned)"
NF_VER=v3.5.1 NF_SHA=04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf
if ! fc-list | grep -q "JetBrainsMono Nerd Font"; then
    curl -fsSL -o /tmp/nf.tar.xz "https://github.com/ryanoasis/nerd-fonts/releases/download/$NF_VER/JetBrainsMono.tar.xz" &&
        echo "$NF_SHA  /tmp/nf.tar.xz" | sha256sum -c - &&
        mkdir -p /usr/share/fonts/truetype/jetbrains-mono-nerd &&
        tar -xJf /tmp/nf.tar.xz -C /usr/share/fonts/truetype/jetbrains-mono-nerd --wildcards 'JetBrainsMonoNerdFont-*.ttf'
    rm -f /tmp/nf.tar.xz
    fc-cache -f >/dev/null 2>&1
fi
fc-match -f '%{family[0]}\n' monospace

step "User config for $U (Omarchy's new-user skeleton)"
H=$(getent passwd "$U" | cut -d: -f6)
mkdir -p "$H/.config"
cp -Rn "$O/config/." "$H/.config/"
mkdir -p "$H/.config/uwsm"
printf 'export OMARCHY_PATH=%s\n' "$O" >> "$H/.config/uwsm/env"
chown -R "$U:$U" "$H/.config"
ls "$H/.config/hypr"

step "Migrations: a fresh install has none pending (marker per migration, as omarchy-migrate reads them)"
su - "$U" -c "mkdir -p ~/.local/state/omarchy/migrations && for m in $O/migrations/*.sh; do touch ~/.local/state/omarchy/migrations/\${m##*/}; done; ls ~/.local/state/omarchy/migrations | wc -l"

step "Default theme (as Omarchy's installer sets it, headless)"
su - "$U" -c "export OMARCHY_PATH=$O OMARCHY_THEME_HEADLESS=1 OMARCHY_SETUP_CONTEXT=install
  t=\$(omarchy-theme-default 2>&1); echo \"default theme: \$t\"
  omarchy-theme-set \"\$t\" 2>&1 | tail -n 25
  ls -l \$HOME/.local/state/omarchy/current/ 2>&1 | head" 2>&1

step "Generated foot theme (foot 1.21 check)"
head -4 "$H/.local/state/omarchy/current/theme/foot.ini" | od -c | head -6
grep -n "include\|^\[" "$H/.config/foot/foot.ini" 2>/dev/null | head

step "Check: does Debian's quickshell load the shell's QML imports?"
command -v quickshell qs 2>&1
quickshell --version 2>&1 | head -2

echo; echo "=== trial stage done"
