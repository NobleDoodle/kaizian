#!/usr/bin/env bash
# Runs on an installed Kaizian test machine, as root (tests/live-apply.sh copies the repo over
# and starts it): applies the image's post-install pieces to the running system, with the
# same functions the image build uses (chroot/desktop.sh, chroot/look.sh), so a change can be
# tried on real hardware before an ISO is built. A snapper snapshot comes first: every
# stage can be undone from the Limine menu (or snapper undochange).
#
#   live-target.sh packages   pkexec, gtk-launch, every Recommends, mise/Mozilla/LocalSend
#   live-target.sh desktop    the tree patched and renamed in place, then wired into the system
#   live-target.sh user       each owner account: wheel, ~/.config/kaizian, About/screensaver art
#   live-target.sh defaults   Kaizian's themes, plugins, Buoybar, spacing, font sizes, keybindings
#   live-target.sh boot       artwork for this display, Plymouth, greetd handoff, initramfs, Limine
#   live-target.sh extras [name...]   pieces extras/build.sh built on this machine (out/extras), as the image installs them
#   live-target.sh all        all four, in that order
set -Eeuo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export DEBIAN_FRONTEND=noninteractive
SUITE=$(. /etc/os-release && echo "${VERSION_CODENAME:-trixie}")
KAIZIAN_PLAIN=1
# shellcheck source=../lib/common.sh
source "$HERE/lib/common.sh"
# shellcheck source=../chroot/look.sh
source "$HERE/chroot/look.sh"
# shellcheck source=../chroot/desktop.sh
source "$HERE/chroot/desktop.sh"
# shellcheck source=../chroot/defaults.sh
source "$HERE/chroot/defaults.sh"
[[ $EUID -eq 0 ]] || die "run as root"
[[ -f /etc/kaizian/image ]] || die "not a Kaizian install (no /etc/kaizian/image)"
trap 'die "stopped near line $LINENO"' ERR

snapshot() {
    command -v snapper >/dev/null || return 0
    local n; n=$(snapper --no-dbus -c root create -p -c number -d "kaizian live: $1")
    info "snapshot $n before '$1' (undo: snapper -c root undochange $n..0, or boot it from Limine)"
}

owners() {   # the people's accounts: uid >= 1000 with a home, in the sudo group
    getent group sudo | cut -d: -f4 | tr ',' '\n' | while read -r u; do
        [[ -n $u ]] && (( $(id -u "$u") >= 1000 )) && echo "$u"
    done
}

stage_packages() {
    # Snap goes (the image never has it; an app store brought it in here).
    if dpkg-query -W snapd >/dev/null 2>&1; then
        log "Removing Snap and its store plugin..."
        apt-get purge -y -qq snapd gnome-software-plugin-snap >/dev/null
        rm -rf /snap /var/snap /var/lib/snapd /var/cache/snapd
    fi
    log "Packages: apt update"
    apt-get update -qq
    install_backports pkexec libgtk-3-bin >/dev/null
    look_recommends
    desktop_vendor
}

stage_desktop() {
    log "Desktop: installing base/ into $KAIZIAN"
    # Refreshing a tree in place takes rsync: without it desktop_tree replaces each folder
    # whole, which is right for the image's empty tree and would take the downloaded theme
    # wallpapers with it here. The image itself has no rsync.
    command -v rsync >/dev/null || apt-get install -y -qq rsync >/dev/null || die "could not install rsync"
    desktop_tree
    # desktop_tree's --delete leaves Kaizian's own themes (themes/) with only their
    # wallpapers: put them back, as the image does next (defaults_system).
    defaults_themes
    desktop_wire
    desktop_skills
    desktop_settings_app
    desktop_welcome_app
    desktop_system_config
    desktop_resolved
    # Test machines only: the firewall shuts out SSH as on any Kaizian install, so the
    # machine running these tests may still reach it.
    if [[ -n ${KZ_SSH_FROM:-} ]] && command -v ufw >/dev/null; then
        ufw allow from "$KZ_SSH_FROM" to any port 22 proto tcp comment 'kaizian live tests' >/dev/null
    fi
    fc-cache -f >/dev/null 2>&1 || true
    desktop_skel
}

stage_user() {
    local u h
    for u in $(owners); do
        h=$(getent passwd "$u" | cut -d: -f6)
        log "User $u"
        getent group wheel >/dev/null || groupadd --system wheel
        usermod -aG wheel "$u"
        [[ -e $h/.config/kaizian ]] || runuser -u "$u" -- ln -s kaizian "$h/.config/kaizian"
        runuser -u "$u" -- mkdir -p "$h/.config/kaizian/branding"
        local f src
        for f in about:icon screensaver:logo; do
            src=$KAIZIAN/${f#*:}.txt
            dst=$h/.config/kaizian/branding/${f%%:*}.txt
            if [[ -f $dst ]] && ! cmp -s "$src" "$dst"; then cp -p "$dst" "$dst.pre-kaizian"; fi
            install -o "$u" -g "$u" -m 0644 "$src" "$dst"
        done
    done
}

# Kaizian's defaults into the system and /etc/skel, then into each owner's home (plugins,
# Buoybar and the layout, spacing, font sizes, keybindings), keeping a copy of what it replaces.
stage_defaults() {
    defaults_system
    local u h stamp f
    stamp=$(date +%Y%m%d%H%M%S)
    for u in $(owners); do
        h=$(getent passwd "$u" | cut -d: -f6)
        log "Defaults for $u"
        for f in .config/kaizian/shell.json .config/hypr/bindings.lua .config/hypr/hyprland.lua \
                 .config/ghostty/config .config/alacritty/alacritty.toml .config/kitty/kitty.conf; do
            [[ -f $h/$f ]] && cp -p "$h/$f" "$h/$f.pre-defaults-$stamp"
        done
        # Earlier live runs: OmaControl, then the Settings bar plugin, now the
        # kaizian-settings app. Their launcher entries would hide the system one.
        rm -rf "$h/.config/kaizian/plugins/io.github.twiking.omacontrol" "$h/.config/kaizian/plugins/org.kaizian.settings"
        grep -qs '^X-OmaControl-Managed=true$' "$h/.local/share/applications/omacontrol.desktop" &&
            rm -f "$h/.local/share/applications/omacontrol.desktop"
        grep -qs '^X-Kaizian-Settings-Managed=true$' "$h/.local/share/applications/kaizian-settings.desktop" &&
            rm -f "$h/.local/share/applications/kaizian-settings.desktop"
        defaults_home "$h"
        # Agent skills: link Kaizian's into every agent's folder (drops the links to upstream's).
        runuser -u "$u" -- env HOME="$h" KAIZIAN_PATH="$KAIZIAN" "$KAIZIAN/bin/kaizian-agent-skills-link" >/dev/null || warn "agent skills not linked for $u"
        chown -R "$u:$u" "$h/.config/kaizian" "$h/.config/hypr" "$h/.config/voxtype"
        for f in .config/ghostty .config/alacritty .config/kitty .config/foot .config/fontconfig .config/BraveSoftware .local/share/icons .local/state/hyprchroma .local/state/kaizian; do [[ -e $h/$f ]] && chown -R "$u:$u" "$h/$f"; done
    done
    return 0
}

stage_boot() {
    log "Boot: artwork for this display, Plymouth, greetd handoff"
    look_art_tools >/dev/null
    install -m 0644 "$HERE/files/limine/look.conf" /etc/kaizian/limine-look.conf
    put limine-snapper-sync /usr/local/sbin/limine-snapper-sync
    look_plymouth
    look_greetd
    # The session's output to the journal (machine.sh writes these commands at install).
    sed -i -E 's/^command = "uwsm start hyprland.desktop"$/command = "systemd-cat --identifier=kaizian-session uwsm start hyprland.desktop"/;
               s/--cmd '\''uwsm start hyprland.desktop'\''/--cmd '\''systemd-cat --identifier=kaizian-session uwsm start hyprland.desktop'\''/' /etc/greetd/config.toml
    grep -q 'systemd-cat --identifier=kaizian-session' /etc/greetd/config.toml || warn "greetd config.toml: session not wrapped"
    systemctl enable kaizian-art.service >/dev/null 2>&1
    sysctl -q --system >/dev/null 2>&1 || true
    log "Rebuilding the initramfs (the splash lives there) and the Limine menu..."
    update-initramfs -u -k all >/dev/null
    look_check_initramfs
    /usr/local/sbin/limine-snapper-sync
    info "reboot to see the new unlock screen and the handoff"
}

# Built here with extras/build.sh (out/extras), installed by the image's own function.
stage_extras() {
    local src=$HERE/out/extras tmp n
    [[ -d $src ]] || die "no $src: run extras/build.sh on this machine first"
    tmp=$(mktemp -d); mkdir "$tmp/extras-bin"
    if (($#)); then
        for n in "$@"; do [[ -d $src/$n/root ]] || die "$n is not built in $src"; ln -s "$src/$n" "$tmp/extras-bin/$n"; done
    else
        # Only the pieces extras/build.sh still lists, as the image takes them.
        while read -r n; do
            if [[ -d $src/$n/root ]]; then ln -s "$src/$n" "$tmp/extras-bin/$n"; fi
        done < <(bash "$HERE/extras/build.sh" --names)
    fi
    HERE=$tmp desktop_extras
    rm -rf "$tmp"
    update-desktop-database -q /usr/share/applications 2>/dev/null || true
    gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true
}

stage=${1:-}
case $stage in
    packages|desktop|user|defaults|boot) snapshot "$stage"; "stage_$stage" ;;
    extras) snapshot extras; shift; stage_extras "$@" ;;
    all) snapshot all; stage_packages; stage_desktop; stage_user; stage_defaults; stage_boot ;;
    *) sed -n '2,15p' "$0" >&2; exit 2 ;;
esac
log "live $stage: done"
