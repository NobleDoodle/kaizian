#!/usr/bin/env bash
# shellcheck shell=bash
# Kaizian's look and system pieces, shared by the image build (chroot/image.sh) and live
# tests on an installed machine (tests/live-target.sh), so both run the same code.
# Needs: HERE (the repo), lib/common.sh sourced, SUITE.
#   look_art_tools        kaizian-art, kaizian-art-sync and its boot unit
#   look_plymouth [WxH]   the Plymouth theme drawn for the display (or WxH), device scale 1,
#                         kernel messages off the console
#   look_greetd           Kaizian's greetd.service: ends the splash with --retain-splash
#   look_recommends       everything Debian recommends for what is installed

put() { install -D -m "${3:-0755}" "$HERE/files/$1" "$2"; }   # put <file in files/> <destination> [mode]

look_art_tools() {
    # The Limine background and the splash pictures are drawn from code for each machine's
    # display (kaizian-art-sync, at install and when the display changes).
    install_core librsvg2-bin python3
    install -D -m 0755 "$HERE/branding/kaizian-art" /usr/lib/kaizian/kaizian-art
    put kaizian-art-sync      /usr/sbin/kaizian-art-sync
    put kaizian-art.service   /etc/systemd/system/kaizian-art.service 0644
}

look_plymouth() {
    install -d /usr/share/plymouth/themes/kaizian
    install -m 0644 "$HERE"/files/plymouth/kaizian/* /usr/share/plymouth/themes/kaizian/
    /usr/sbin/kaizian-art-sync ${1:+--size "$1"}
    # Device scale 1: the pictures are drawn for the display's own pixels, so plymouthd must
    # not double them on a HiDPI panel. It goes AFTER Theme=: plymouth-set-default-theme (and
    # so the initramfs hook) reads the theme only from the first line of [Daemon].
    sed -i '/^DeviceScale=/d' /etc/plymouth/plymouthd.conf
    plymouth-set-default-theme kaizian
    echo 'DeviceScale=1' >> /etc/plymouth/plymouthd.conf
    [[ $(/usr/sbin/plymouth-set-default-theme) == kaizian ]] || die "plymouthd.conf: the theme does not read as kaizian"
    grep -qx 'DeviceScale=1' /etc/plymouth/plymouthd.conf || die "plymouthd.conf: DeviceScale not set"
    # Kernel messages stay off the screen: only critical ones reach the console (the splash
    # and the desktop own the display; everything is in the journal).
    printf '# Kaizian: keep the console clear between the splash and the desktop\nkernel.printk = 3 3 3 3\n' \
        > /etc/sysctl.d/10-kaizian-console.conf
}

# look_check_initramfs: the Kaizian splash (theme + script plugin) is in every initramfs.
look_check_initramfs() {
    local img list
    for img in /boot/initrd.img-*; do
        [[ -e $img ]] || continue
        list=$(lsinitramfs "$img" 2>/dev/null || true)
        [[ $list == *plymouth/themes/kaizian/kaizian.script* && $list == *plymouth/script.so* ]] ||
            die "${img##*/} has no Kaizian splash: the unlock prompt would be plain text"
    done
}

look_greetd() {
    # Kaizian's own greetd.service replaces the packaged one, which is written for VT 7 and
    # waits for Plymouth to quit (plymouth-quit-wait): a plain quit hands the screen back to
    # the text console, which then shows until Hyprland draws. This one takes tty1 from the
    # text login, deactivates the splash as GDM does, and ends it (kaizian-splash-handoff) once
    # the compositor has the display, so the splash's last frame (the mark and the full bar,
    # see kaizian.script) stays until the desktop's first, which is the same picture.
    put greetd.service /etc/systemd/system/greetd.service 0644
    [[ -x /usr/sbin/greetd ]] || die "greetd is not at /usr/sbin/greetd"
    # The package's postinst already pointed display-manager.service at its own unit.
    rm -f /etc/systemd/system/display-manager.service
    systemctl enable greetd.service
    [[ $(readlink /etc/systemd/system/display-manager.service) == /etc/systemd/system/greetd.service ]] ||
        die "display-manager.service does not point at Kaizian's greetd.service"
}

# Never: the desktop shell does what these do (notifications, OSD, idle, lock, wallpaper,
# polkit, the launcher: wmenu), needrestart would stop apt upgrades with questions,
# default-mta is a mail server, and Kaizian has no Snap. foot is a terminal sway recommends;
# like every app with a choice in Welcome and Settings, it installs only when picked.
RECS_SKIP='snapd|gnome-software-plugin-snap|default-mta|mail-transport-agent|mako-notifier|dunst|notification-daemon|xfce4-notifyd|swaync|swayosd|hypridle|hyprpaper|hyprlock|hyprpolkitagent|needrestart|x-terminal-emulator|ssh-client|foot|wmenu'

look_recommends() {
    missing_recommends() {
        local inst
        inst=$(dpkg-query -W -f '${Package}\n' | sort -u)
        dpkg-query -W -f '${db:Status-Abbrev}\t${Recommends}\n' | awk -F'\t' '$1 ~ /^ii/ && $2 != "" { print $2 }' |
            tr ',' '\n' | while IFS= read -r alt; do
                # "a | b": nothing to do if any is installed, else the first one
                local first="" any=0 x
                IFS='|' read -ra xs <<< "$alt"
                for x in "${xs[@]}"; do
                    x=$(sed -E 's/\(.*\)//; s/:any//; s/^ +//; s/ +$//' <<< "$x")
                    [[ -n $x ]] || continue
                    [[ -z $first ]] && first=$x
                    grep -qxF "$x" <<< "$inst" && any=1
                done
                ((any)) || [[ -z $first ]] || echo "$first"
            done | sort -u | grep -vxE "$RECS_SKIP" || true
    }
    for round in 1 2; do
        mapfile -t recs < <(missing_recommends)
        ((${#recs[@]})) || break
        log "Recommends, round $round: ${#recs[@]} packages..."
        if ! install_available "${recs[@]}"; then
            for r in "${recs[@]}"; do
                install_available "$r" >/dev/null 2>&1 || info "recommended, not installable: $r"
            done
        fi
    done
    loaders=$(cat /usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/2.10.0/loaders.cache 2>/dev/null || true)
    [[ $loaders == *svg* ]] || die "GTK has no SVG loader after the Recommends"
}
