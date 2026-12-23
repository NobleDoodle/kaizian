#!/usr/bin/env bash
# Sourced by chroot/image.sh (desktop_system, at ISO build) and chroot/machine.sh (desktop_user).
#   desktop_system   in the system image: packages, intact base/ tree, /etc/skel (the desktop_* steps
#                    below, which tests/live-target.sh also runs one by one on an installed machine)
#   desktop_user     at install, after the owner's account exists
# What it installs: packages/kaizian-desktop.list.
# Needs: HERE, SUITE (image); USERNAME, FULL_NAME, EMAIL, LOCALE (machine).

KAIZIAN=/usr/share/kaizian
NF_VER=v3.5.1
NF_SHA=04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf
BG_VER=2026.12.17
BG_SHA=b37a72d57f6c24b146de1ef46f694fe059cc31f3a812411836b7518e286c7869
# mise (not in Debian): jdx's apt repository. The key expires 2028-01-02.
MISE_REPO=https://mise.jdx.dev/deb
MISE_KEY_URL=https://mise.jdx.dev/gpg-key.pub
MISE_KEY_FPR=24853EC9F655CE80B48E6C3A8B81C9D17413A06D
# Firefox: Debian ships only the ESR (firefox-esr); Mozilla's own repository has "firefox".
MOZ_REPO=https://packages.mozilla.org/apt
MOZ_KEY_URL=https://packages.mozilla.org/apt/repo-signing-key.gpg
MOZ_KEY_FPR=35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3
# LocalSend: not in Debian; upstream's release .deb (preinstalled).
LOCALSEND_VER=1.19.0
LOCALSEND_SHA=f2cc2d1f8a2542799576e4c1cc61ed1f35c6a7dba2f375870e8500eab6fbfe66

# desktop_list <apt|backports> -> the packages of packages/kaizian-desktop.list from that suite
desktop_list() {
    awk -v k="$1" '!/^#/ && NF { from = ($2 == "backports") ? "backports" : "apt"; if (from == k) print $1 }' \
        "$HERE/packages/kaizian-desktop.list" | sort -u
}

# fetch_pinned <url> <sha256> <file> [cache_name]
fetch_pinned() {
    local url=$1 sha=$2 dest=$3 name=${4:-}
    local cache_dir=/var/cache/kaizian-build/downloads
    if [[ -n $name && ${REFRESH_CACHE:-0} != 1 && -s $cache_dir/$name ]] &&
        echo "$sha  $cache_dir/$name" | sha256sum -c --quiet - 2>/dev/null; then
        info "cache hit: $name"
        cp "$cache_dir/$name" "$dest"
        return 0
    fi
    curl -fsSL --retry 3 --retry-all-errors -o "$dest" "$url" && echo "$sha  $dest" | sha256sum -c --quiet - || return 1
    if [[ -n $name && -d $cache_dir ]]; then
        install -m 0644 "$dest" "$cache_dir/$name.part" && mv -f "$cache_dir/$name.part" "$cache_dir/$name"
    fi
}

desktop_packages() {
    log "Installing the desktop's Debian packages (packages/kaizian-desktop.list)..."
    local -a bp apt
    mapfile -t bp < <(desktop_list backports)
    mapfile -t apt < <(desktop_list apt)
    # Hyprland's stack first, in one transaction (Hyprland, Quickshell, uwsm, greetd... share
    # libraries); plain apt takes them from backports through kaizian-core's pin.
    install_available "${bp[@]}" || warn "some of Hyprland's stack failed"
    install_available "${apt[@]}" || {
        warn "the package set failed as a whole; installing one by one"
        local p; for p in "${apt[@]}"; do install_available "$p" >/dev/null 2>&1 || warn "could not install $p"; done
    }
    # The desktop's scripts use gawk features (RT); Debian's default awk is mawk.
    update-alternatives --set awk /usr/bin/gawk >/dev/null
    # Debian renames two commands the desktop calls by their usual names.
    # Never over a Debian file (fdclone ships a /usr/bin/fd of its own).
    [[ -e /usr/bin/fd && ! -L /usr/bin/fd ]] || ln -sfn /usr/bin/fdfind /usr/bin/fd
    [[ -e /usr/bin/bat && ! -L /usr/bin/bat ]] || ln -sfn /usr/bin/batcat /usr/bin/bat

}

# The intact, already-patched, rebranded base desktop tree from base/ -> /usr/share/kaizian.
desktop_tree() {
    log "Installing Kaizian base tree into $KAIZIAN..."
    [[ -d $HERE/base/bin && -d $HERE/base/shell ]] || die "no base tree in $HERE/base"
    # $KAIZIAN also holds Kaizian's own pieces beside the tree (pkg/, settings/, welcome/,
    # previews/, compat/, profile/, ...), so only the tree's own entries are synced or replaced.
    local e
    mkdir -p "$KAIZIAN"
    if command -v rsync >/dev/null 2>&1; then
        # Keep downloaded theme wallpapers and installed Kaizian skills when refreshing.
        for e in "$HERE"/base/* "$HERE"/base/.[!.]*; do
            [[ -e $e ]] || continue
            rsync -a --delete --no-owner --no-group \
                --exclude='/themes/*/backgrounds' --exclude='/default/agents/skills/kaizian*' \
                --exclude='/*/backgrounds' \
                "$e" "$KAIZIAN/"
        done
    else
        for e in "$HERE"/base/* "$HERE"/base/.[!.]*; do
            [[ -e $e ]] || continue
            rm -rf "${KAIZIAN:?}/${e##*/}"
            cp -a --no-preserve=ownership "$e" "$KAIZIAN/"
        done
    fi
    chmod 0755 "$KAIZIAN"
    # The checkout's modes come along (a umask 002 checkout makes 0775 files): no group or
    # other write anywhere in the tree.
    chmod -R a+rX,go-w "$KAIZIAN"
}

# Kaizian's own system commands (updates, channel, version, bug reports) and what Debian's boot,
# snapshots and sign-in need for the commands in bin/debian. Also on a machine installed before.
desktop_system_commands() {
    # Real files in /usr/bin, where the tree's links to them were before (rm: install would
    # write through such a link into the tree).
    local c
    for c in channel update version last-update debug; do
        rm -f "/usr/bin/kaizian-$c"
        install -m 0755 "$HERE/bin/kaizian-$c" "/usr/bin/kaizian-$c"
    done
    # A machine installed before they moved out of /usr/local: the old copies would come first
    # in PATH. (Its sbin copies stay: its apt and kernel hooks call them by that path.)
    rm -f /usr/local/bin/kaizian-{channel,update,version,last-update,debug}
    put limine-snapper-sync       /usr/sbin/limine-snapper-sync
    put apt-snapper               /usr/sbin/apt-snapper
    put kaizian-snapshot-restore  /usr/sbin/kaizian-snapshot-restore
    put kaizian-factory-restore   /usr/sbin/kaizian-factory-restore
    put passwordless-unlock       /usr/lib/kaizian/passwordless-unlock
    put kaizian-speedtest         /usr/lib/kaizian/speedtest
    put apt-periodic              /etc/apt/apt.conf.d/20kaizian-periodic 0644
    # Profiles for pam-auth-update, off until a fingerprint or a security key is set up.
    put pam-configs/kaizian-fingerprint /usr/share/pam-configs/kaizian-fingerprint 0644
    put pam-configs/kaizian-fido2       /usr/share/pam-configs/kaizian-fido2 0644
    # Ends passwordless sudo at every boot; kaizian-sudo-passwordless grants none without it.
    install -D -m 0644 "$KAIZIAN/etc/tmpfiles.d/kaizian-nopasswd-sudo.conf" /etc/tmpfiles.d/kaizian-nopasswd-sudo.conf
    # Where the lock screen counts failed passwords (kaizian-apply-lock).
    install -D -m 0644 "$KAIZIAN/etc/tmpfiles.d/kaizian-lock-faillock.conf" /etc/tmpfiles.d/kaizian-lock-faillock.conf
    # An older install's sudo rule for a command that is gone.
    rm -f /etc/sudoers.d/kaizian-theme-splash /usr/lib/systemd/user/kaizian-boot-notify.service
    install -d -m 0755 /var/lib/kaizian
}

# What the tree puts into the system: commands, kaizian-* names, fonts, units, sudo rules.
# Idempotent: live tests run it again after changing the tree in place.
desktop_wire() {
    local D=$KAIZIAN/default
    # The package commands (pkg/): the menu's installers and the desktop's commands ask the
    # catalog for a name, and it says apt, a vendor repository, mise or "not yet".
    install -D -m 0644 "$HERE/pkg/lib.sh" /usr/share/kaizian/pkg/lib.sh
    rm -f /usr/share/kaizian/pkg/*.map
    install -m 0644 "$HERE"/packages/{kaizian-catalog,upstream-names,kaizian-desktop}.list /usr/share/kaizian/pkg/
    install -m 0755 "$HERE"/pkg/bin/kaizian-pkg-* "$KAIZIAN/bin/"
    install -m 0644 "$HERE/files/menu-guards.sh" /usr/share/kaizian/menu-guards.sh
    # Vendor apt repositories added on demand (key fingerprints pinned) and installers for
    # apps published only as release files (pkg/repos, pkg/install).
    rm -rf /usr/share/kaizian/pkg/repos /usr/share/kaizian/pkg/install
    install -D -m 0644 -t /usr/share/kaizian/pkg/repos "$HERE"/pkg/repos/*.repo "$HERE/pkg/repos/README"
    install -D -m 0755 -t /usr/share/kaizian/pkg/install "$HERE"/pkg/install/*.sh
    install -D -m 0755 "$HERE/bin/yazi-filemanager1" /usr/share/kaizian/yazi-filemanager1
    # What kaizian theme preview runs in its sandbox.
    rm -rf /usr/share/kaizian/previews
    install -D -m 0644 -t /usr/share/kaizian/previews "$HERE"/previews/{session.sh,hyprland.lua,shim.c}
    cp -R --no-preserve=ownership "$HERE/previews/home" /usr/share/kaizian/previews/
    chmod -R a+rX,go-w /usr/share/kaizian/previews
    install -m 0755 "$HERE"/bin/kaizian-layout "$HERE"/bin/kaizian-window "$HERE"/bin/kaizian-zones /usr/bin/
    desktop_system_commands
    rm -f /usr/bin/kaizian-dock /usr/bin/kaizian-refresh-dock /usr/bin/kaizian-dock /usr/bin/kaizian-refresh-dock
    install -D -m 0644 "$HERE/files/defaults/ai-off.lua" /usr/share/kaizian/ai-off.lua
    install -D -m 0644 -t /usr/share/kaizian/profile "$HERE"/files/shell/kaizian.fish "$HERE"/files/shell/kaizian.zsh
    # Chromium browsers read ~/.config/<browser>-flags.conf, after every apt run.
    install -D -m 0755 "$HERE/bin/kaizian-browser-wrap" /usr/sbin/kaizian-browser-wrap
    printf '// Kaizian: Chromium browsers read ~/.config/<browser>-flags.conf (kaizian-browser-wrap).\nDPkg::Post-Invoke { "if [ -x /usr/sbin/kaizian-browser-wrap ]; then /usr/sbin/kaizian-browser-wrap --all || true; fi"; };\n' \
        > /etc/apt/apt.conf.d/80kaizian-browser-wrap
    /usr/sbin/kaizian-browser-wrap --all || warn "kaizian-browser-wrap failed"
    install -D -m 0644 -t /usr/share/polkit-1/actions "$KAIZIAN"/default/polkit/*.policy

    # Commands in /usr/bin (units and sudo rules call /usr/bin/kaizian-*). Never over a Debian file.
    local f t n=0 old
    # Broken links left from commands an older tree had go first (-e follows a compatibility
    # link through its kaizian-* one, so a link to a removed command is broken too).
    for t in /usr/bin/kaizian /usr/bin/kaizian-* /usr/bin/omarchy /usr/bin/omarchy-*; do
        [[ -L $t && ! -e $t ]] && rm -f "$t"
    done
    for f in "$KAIZIAN"/bin/*; do
        [[ -f $f && -x $f ]] || continue
        t=/usr/bin/${f##*/}
        if [[ ! -e $t || -L $t ]]; then ln -sf "$f" "$t"; n=$((n + 1)); else warn "kept Debian's $t"; fi
    done
    [[ -x /usr/bin/kaizian ]] || die "no kaizian command"
    info "$n kaizian commands linked into /usr/bin"
    # The compatibility shim: the old omarchy-* names, as links to Kaizian's, for
    # third-party plugins and configs written before the rename. compat/commands.list names them.
    install -D -m 0644 "$HERE/compat/commands.list" /usr/share/kaizian/compat/commands.list
    n=0
    while read -r old; do
        [[ -z $old || $old == \#* ]] && continue
        f=kaizian-${old#omarchy-}; t=/usr/bin/$old
        [[ -e /usr/bin/$f ]] || continue
        if [[ ! -e $t || -L $t ]]; then ln -sfn "$f" "$t"; n=$((n + 1)); fi
    done < "$HERE/compat/commands.list"
    [[ ! -e /usr/bin/omarchy || -L /usr/bin/omarchy ]] && ln -sfn kaizian /usr/bin/omarchy
    # The old tree path, for plugins and configs written for upstream.
    [[ -L /usr/share/omarchy || ! -e /usr/share/omarchy ]] && ln -sfn kaizian /usr/share/omarchy
    info "$n omarchy-* compatibility links"
    # pkexec matches the polkit policy against this path: a real file, not a link.
    rm -f /usr/bin/kaizian-pkg-add-curated
    install -m 0755 "$KAIZIAN/bin/kaizian-pkg-add-curated" /usr/bin/kaizian-pkg-add-curated
    install -D -m 0644 "$KAIZIAN/etc/profile.d/kaizian.sh" /etc/profile.d/kaizian.sh
    mkdir -p /etc/environment.d
    # OMARCHY_PATH too, for plugins written for upstream (the compatibility shim).
    printf 'KAIZIAN_PATH=%s\nOMARCHY_PATH=%s\n' "$KAIZIAN" "$KAIZIAN" > /etc/environment.d/90-kaizian.conf
    rm -f /etc/environment.d/90-omarchy.conf
    printf 'case ":$PATH:" in *:/usr/sbin:*) ;; *) PATH=$PATH:/usr/local/sbin:/usr/sbin:/sbin ;; esac\n' > /etc/profile.d/kaizian-sbin.sh

    # default/ -> system paths (base/docs/file-layout.md).
    install -D -m 0644 "$D/fonts/kaizian/kaizian.ttf" /usr/share/fonts/kaizian/kaizian.ttf
    install -D -m 0644 "$D/fontconfig/conf.avail/50-kaizian.conf" /usr/share/fontconfig/conf.avail/50-kaizian.conf
    ln -sf /usr/share/fontconfig/conf.avail/50-kaizian.conf /etc/fonts/conf.d/50-kaizian.conf
    # Bar Marks: the bar's icons as Material Symbols Rounded (default/fonts/bar-marks/README.md).
    install -D -m 0644 "$D/fonts/bar-marks/bar-marks.ttf" /usr/share/fonts/kaizian/bar-marks.ttf
    install -D -m 0644 "$D/fontconfig/conf.avail/51-bar-marks.conf" /usr/share/fontconfig/conf.avail/51-bar-marks.conf
    ln -sf /usr/share/fontconfig/conf.avail/51-bar-marks.conf /etc/fonts/conf.d/51-bar-marks.conf
    install -D -m 0644 "$D/uwsm/env.d/10-kaizian" /usr/share/uwsm/env.d/10-kaizian
    install -D -m 0644 -t /usr/share/xdg-terminal-exec "$D"/xdg-terminal-exec/*.list
    # Kaizian's default apps by file type (folders in Nautilus, PDFs in Papers, text in the
    # editor). Without it nothing named a folder handler, and xdg-mime fell back to the first
    # desktop entry claiming inode/directory: disktree, which Welcome then showed as the default.
    install -D -m 0644 "$D/applications/mimeapps.list" /usr/share/applications/mimeapps.list
    # Debian starts foot's server in every graphical session; the desktop never uses it.
    systemctl --global disable foot-server.service foot-server.socket 2>/dev/null || true
    install -D -m 0644 -t /usr/lib/environment.d "$D"/environment.d/*.conf
    # The camera relay and guard units are templates (@RELAY_BIN@, @GUARD_BIN@) that
    # kaizian-camera-tuning renders into the account from $KAIZIAN_PATH; installed here as
    # they are, systemd logged "Empty executable name" for each at every daemon-reload.
    local su
    for su in "$D"/systemd/user/* "$D"/systemd/user/.[!.]*; do
        [[ -e $su ]] || continue
        [[ -f $su ]] && grep -qE '@[A-Z_]+@' "$su" && continue
        cp -R "$su" /usr/lib/systemd/user/
    done
    mkdir -p /etc/xkb && cp -R "$KAIZIAN/etc/xkb/." /etc/xkb/
    # The desktop's sudo rules: menu actions with no terminal to ask in (DNS, timezone, language,
    # theme colors for the browser) run without a password, for the wheel group, as on Arch.
    # Debian has no wheel group: it is created here and the owner joins it (machine.sh).
    getent group wheel >/dev/null || groupadd --system wheel
    local sf
    for sf in "$KAIZIAN"/etc/sudoers.d/*; do
        [[ -f $sf ]] || continue
        visudo -cqf "$sf" || die "sudoers rule ${sf##*/} does not parse"
        install -m 0440 "$sf" "/etc/sudoers.d/${sf##*/}"
    done
    visudo -cq || die "sudoers no longer parses"
    # About (Super + Alt + Space > About) reads its layout from here.
    install -D -m 0644 "$KAIZIAN/etc/fastfetch/config.jsonc" /etc/fastfetch/config.jsonc
    # The desktop shell idles and draws the wallpaper: Debian's units would fight it.
    systemctl --global mask hypridle.service hyprpaper.service
    # No mako, swayosd or hyprpolkitagent: the desktop shell draws notifications,
    # OSDs and password prompts in the theme. Not installed; masked in case one is added
    # later, since they would claim those D-Bus names before the shell.
    systemctl --global mask mako.service hyprpolkitagent.service swayosd-server.service

}

# System-wide configuration beyond packages (base/install/config and here)
# beyond packages. Idempotent (live tests run it again).
desktop_system_config() {
    log "System configuration: lock screen, firewall, services, SSH, browsers..."
    local cfg=$KAIZIAN/install/config
    # The lock screen's password check (/etc/pam.d/kaizian-lock-password).
    KAIZIAN_PATH=$KAIZIAN KAIZIAN_INSTALL_USER=root PATH=$KAIZIAN/bin:$PATH \
        bash "$KAIZIAN/bin/kaizian-apply-lock" >/dev/null 2>&1 || true
    [[ -f /etc/pam.d/kaizian-lock-password ]] || die "the lock screen has no PAM service"
    grep -q 'common-account' /etc/pam.d/kaizian-lock-password || die "kaizian-lock-password: not Debian's account stack"
    # Firewall: nothing in, everything out, LocalSend's port open,
    # Docker's containers allowed to reach its DNS.
    if command -v ufw >/dev/null; then
        ufw --force default deny incoming >/dev/null
        ufw --force default allow outgoing >/dev/null
        ufw allow 53317/udp >/dev/null
        ufw allow 53317/tcp >/dev/null
        ufw allow in proto udp from 172.16.0.0/12 to 172.17.0.1 port 53 comment 'allow-docker-dns' >/dev/null
        ufw allow in proto udp from 192.168.0.0/16 to 172.17.0.1 port 53 comment 'allow-docker-dns' >/dev/null
        ufw route allow in on podman0 comment 'allow-podman-bridge' >/dev/null
        ufw allow in on podman0 proto udp from 10.88.0.0/16 to 10.88.0.1 port 53 comment 'allow-podman-dns' >/dev/null
        sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf
        systemctl enable ufw >/dev/null 2>&1
    else
        warn "ufw is not installed: no firewall"
    fi
    # The desktop's services, and boot without waiting for
    # the network.
    install_available systemd-oomd >/dev/null || true
    local s
    for s in cups.socket cups.path avahi-daemon.service docker.socket NetworkManager.service \
             power-profiles-daemon.service systemd-oomd.service; do
        systemctl enable "$s" >/dev/null 2>&1 || info "not enabled: $s"
    done
    systemctl mask NetworkManager-wait-online.service >/dev/null 2>&1
    # SSH: keepalive for outgoing connections, and the same PATH as the desktop for
    # incoming logins (agents, mise shims).
    KAIZIAN_PATH=$KAIZIAN bash "$cfg/ssh-keepalive.sh"
    KAIZIAN_PATH=$KAIZIAN bash "$cfg/ssh-command-path.sh"
    # Chromium-family browsers: the policy folders the theming writes into, and
    # dark by default.
    KAIZIAN_PATH=$KAIZIAN bash "$cfg/browser-policy.sh"
    KAIZIAN_PATH=$KAIZIAN bash "$cfg/theme-system.sh"
}

# DNS through systemd-resolved (the network panel's DNS switch talks to
# it). Installed last in the image build: it takes over /etc/resolv.conf, and the build
# needs the network until then.
# The system tuning the desktop tree carries in etc/, each with its reason here.
desktop_system_tuning() {
    log "System tuning from the desktop tree's etc/ (logind, shutdown, memory, DNS, printing)..."
    local e=$KAIZIAN/etc f
    tune() { install -D -m 0644 "$e/$1" "/etc/$1"; }           # tune <path under etc/>
    # logind: the shell's system menu takes the power key (XF86PowerOff); a closed lid on
    # external power is a docked laptop, which kaizian-system-lid-close locks; the sleep lock
    # (kaizian-system-sleep-lock) needs more than logind's five seconds of inhibit delay
    # while a lid close also reconfigures the displays.
    for f in 10-ignore-power-button 20-inhibit-delay 30-lid-external-power; do
        tune "systemd/logind.conf.d/$f.conf"
    done
    # A shutdown or logout waits five seconds on a service, two on a user's, not ninety (a
    # logout hung on one); the file-descriptor limit for desktop apps;
    # mount events at thirty a second so local filesystems are not deferred at boot.
    for f in 10-faster-shutdown 20-kaizian-nofile 20-mount-events; do
        tune "systemd/system.conf.d/$f.conf"
    done
    tune systemd/user.conf.d/10-faster-shutdown.conf
    tune systemd/user.conf.d/20-kaizian-nofile.conf
    tune systemd/system/user@.service.d/10-faster-shutdown.conf
    # The session (compositor, shell, audio) keeps its memory and CPU share under app load:
    # memory.low delegated from user.slice down to session.slice, which is a user unit.
    tune systemd/system/user@.service.d/20-kaizian-memory.conf
    tune systemd/system/user-.slice.d/10-kaizian-memory.conf
    tune systemd/system/user.slice.d/10-kaizian-memory.conf
    install -D -m 0644 "$e/systemd/user/session.slice.d/10-kaizian.conf" /usr/lib/systemd/user/session.slice.d/10-kaizian.conf
    # The compositor's unit: start-hyprland stops Hyprland before its shell clients are killed,
    # so the wallpaper does not go first.
    install -D -m 0644 "$e/systemd/user/wayland-wm@hyprland.desktop.service.d/10-keep-shell.conf" \
        /usr/lib/systemd/user/wayland-wm@hyprland.desktop.service.d/10-keep-shell.conf
    # After sleep, a login screen or autologin that could not start while user.slice was frozen
    # is started again (kaizian-system-login-recover).
    for f in systemd-suspend systemd-hibernate systemd-hybrid-sleep systemd-suspend-then-hibernate; do
        tune "systemd/system/$f.service.d/10-kaizian-login-recover.conf"
    done
    # systemd-oomd acts on memory pressure before the kernel's killer has to; the journal is
    # bounded so its watchers (kaizian-crash-watch) map little of it.
    tune systemd/oomd.conf.d/10-kaizian.conf
    tune systemd/journald.conf.d/10-kaizian.conf
    # resolved: no LLMNR or mDNS (the shell's own discovery does not use them, and they leak
    # names on untrusted networks); a stub listener on the Docker bridge for containers.
    tune systemd/resolved.conf.d/10-disable-multicast.conf
    tune systemd/resolved.conf.d/20-docker-dns.conf
    tune docker/daemon.json
    # PipeWire clients ask rtkit for realtime directly: a portal started before rtkit was
    # there answered a budget of zero, which the kernel enforces with SIGKILL.
    tune pipewire/client.conf.d/50-kaizian-rtkit.conf
    tune pipewire/jack.conf.d/50-kaizian-rtkit.conf
    # cups-browsed as its own account, with a cache of its own, making queues only for
    # driverless IPP printers; its settings in a file of Kaizian's (the unit's drop-in names it),
    # so the package's conffile stays the package's.
    install -D -m 0644 "$e/cups/cups-browsed.conf" /etc/cups/kaizian-cups-browsed.conf
    tune systemd/system/cups-browsed.service.d/10-kaizian.conf
    tune sysusers.d/kaizian-cups-browsed.conf
    # snapper's cleanup gets the minute its Limine sync can take; binfmt registration mounts
    # its filesystem instead of waiting on the automount.
    tune systemd/system/snapper-cleanup.service.d/10-kaizian.conf
    tune systemd/system/systemd-binfmt.service.d/10-eager-mount.conf
    tune systemd/system/proc-sys-fs-binfmt_misc.mount.d/10-kaizian-conditions.conf
    # gpg's key servers, with a short connect timeout.
    tune gnupg/dirmngr.conf
    # Compressed swap in RAM, capped at 8 GiB; plocate indexes the homes but not the snapshots;
    # the battery's drain across each sleep, which the power panel shows (kaizian-battery-status).
    tune systemd/zram-generator.conf.d/90-kaizian.conf
    tune systemd/system/plocate-updatedb.service.d/10-kaizian.conf
    install -D -m 0755 "$KAIZIAN/default/systemd/system-sleep/kaizian-sleep-stats" \
        /usr/lib/systemd/system-sleep/kaizian-sleep-stats
    # The MacBook8,1 (each piece does nothing on another machine): dw_dmac_pci declined, in the
    # initramfs too, so its keyboard and trackpad work from the first boot and at the disk password
    # prompt; and the sleep hook that brings them back after a wake.
    local mb=$KAIZIAN/default/macbook8-1
    install -D -m 0755 "$mb/dw-dmac-pci-guard" /usr/lib/kaizian/macbook8-1/dw-dmac-pci-guard
    install -D -m 0644 "$mb/modprobe.conf" /etc/modprobe.d/kaizian-macbook8-1.conf
    install -D -m 0755 "$mb/initramfs-hook" /usr/share/initramfs-tools/hooks/kaizian-macbook8-1
    install -D -m 0755 "$KAIZIAN/default/systemd/system-sleep/kaizian-macbook8-1" \
        /usr/lib/systemd/system-sleep/kaizian-macbook8-1
    # Its speaker driver's installer (kaizian-apply-macbook8-1 enables it on that model alone).
    install -D -m 0644 -t /usr/lib/systemd/system \
        "$KAIZIAN/default/systemd/system/kaizian-macbook8-1-speakers.service" \
        "$KAIZIAN/default/systemd/system/kaizian-macbook8-1-speakers.timer"
    # The Shure MV7+ microphone's settings (kaizian-audio-mv7plus) for the session's user.
    tune udev/rules.d/62-shure-mv7plus.rules
    # Nautilus' "Send via LocalSend" (kaizian-menu-share), where nautilus-python loads it.
    install -D -m 0644 "$KAIZIAN/default/nautilus-python/extensions/localsend.py" \
        /usr/share/nautilus-python/extensions/kaizian-localsend.py
    # inotify: 1024 watchers per user instead of 128, which a desktop with a browser, an
    # editor and the shell's own watchers ran out of (Settings' live refresh could not start).
    tune sysctl.d/90-kaizian-file-watchers.conf
    # Login sessions need not wait for the network (systemd-user-sessions), and the firewall
    # loads before any interface comes up without holding sysinit (ufw): both full units,
    # since a drop-in cannot clear After= or Before=.
    tune systemd/system/systemd-user-sessions.service
    tune systemd/system/ufw.service
    # The console draws again for a text login or a rescue shell (kaizian-splash-handoff
    # unbinds fbcon while the boot splash is up).
    tune systemd/system/getty@.service.d/10-kaizian-console.conf
    tune systemd/system/rescue.service.d/10-kaizian-console.conf
    tune systemd/system/emergency.service.d/10-kaizian-console.conf
    # The sessions greetd starts run under the kaizian-login PAM service, which records them
    # with logind as Wayland sessions of Hyprland (greetd sets neither, and logind would
    # record a tty session); the installer names it in greetd's config.
    tune pam.d/kaizian-login
}

desktop_resolved() {
    log "DNS: systemd-resolved..."
    install_core systemd-resolved >/dev/null
    systemctl enable systemd-resolved.service >/dev/null 2>&1
    # On a running system (live tests), D-Bus must read resolved's bus policy before it can
    # take its name; in the image build there is no D-Bus to tell.
    if systemctl is-active --quiet dbus 2>/dev/null; then
        systemctl reload dbus 2>/dev/null; systemctl restart systemd-resolved NetworkManager 2>/dev/null
    fi
}

desktop_fetched() {
    log "Fonts and wallpapers Debian does not package (pinned releases)..."
    local tmp; tmp=$(mktemp -d)
    if fetch_pinned "https://github.com/ryanoasis/nerd-fonts/releases/download/$NF_VER/JetBrainsMono.tar.xz" "$NF_SHA" "$tmp/nf.tar.xz" "JetBrainsMono-$NF_VER.tar.xz"; then
        mkdir -p /usr/share/fonts/truetype/jetbrains-mono-nerd
        tar --no-same-owner -xJf "$tmp/nf.tar.xz" -C /usr/share/fonts/truetype/jetbrains-mono-nerd --wildcards 'JetBrainsMonoNerdFont-*.ttf'
    else
        warn "JetBrainsMono Nerd Font download failed: bar icons will be missing"
    fi
    if fetch_pinned "https://github.com/NobleDoodle/kaizian-wallpapers/archive/refs/tags/v$BG_VER.tar.gz" "$BG_SHA" "$tmp/bg.tar.gz" "kaizian-wallpapers-$BG_VER.tar.gz"; then
        mkdir "$tmp/bg" && tar -xzf "$tmp/bg.tar.gz" -C "$tmp/bg" --strip-components=1
        local still
        for still in "$tmp"/bg/*/*; do
            [[ -f $still ]] || continue
            still=${still#"$tmp"/bg/}
            # A release may still carry a theme Kaizian has since removed.
            [[ -d $KAIZIAN/themes/${still%%/*} ]] || continue
            install -D -m 0644 "$tmp/bg/$still" "$KAIZIAN/themes/${still%%/*}/backgrounds/${still#*/}"
        done
        install -D -m 0644 "$tmp/bg/LICENSE" /usr/share/doc/kaizian-wallpapers/LICENSE
        # Kaizian's set has no Omarchy branding; the check stops a release that brings it back.
        bash "$HERE/chroot/clean-themes.sh" "$KAIZIAN" --fetched || die "Omarchy's wallpapers are in the themes"
    else
        warn "theme wallpapers download failed"
    fi
    rm -rf "$tmp"
    fc-cache -f >/dev/null 2>&1 || true

}

# The version of an extra in Kaizian's repository, as debs/pack-extras.sh names it: the
# piece's pinned version (extras/build.sh) and the package revision (debs/extras.list). Empty
# for a piece built from Kaizian's own code, whose version comes from git: the channel's.
extra_version() {   # extra_version <package>
    local piece rev v
    read -r piece _ rev _ < <(awk -v p="$1" '!/^#/ && $2 == p' "$HERE/debs/extras.list")
    [[ -n $piece ]] || die "$1 is not in debs/extras.list"
    v=$(bash "$HERE/extras/build.sh" --versions | awk -v n="$piece" '$1 == n { print $2 }')
    [[ -n $v ]] || die "$piece is not a piece of extras/build.sh"
    [[ $v == - ]] || echo "$v-0kaizian$rev"
}

# Pieces Debian lacks (debs/extras.list), installed from Kaizian's repository at the versions
# this tree pins, so dpkg owns their files and the repository updates them. The image build
# compiles nothing: extras/build.sh and debs/pack-extras.sh made them, debs/publish.sh
# published them (system_kaizian_repo set up the source before this).
desktop_extras() {
    local p v want=()
    while read -r _ p _; do
        # A package the catalog lists as `deb` is in Kaizian's repository for installing on
        # demand (Ferricone; Herdr, which comes with AI through kaizian-ai), not part of the image.
        awk -v p="$p" '!/^#/ && $1 == p && $2 == "deb" { f = 1 } END { exit !f }' \
            "$HERE/packages/kaizian-catalog.list" && continue
        v=$(extra_version "$p")
        want+=("$p${v:+=$v}")
    done < <(awk '!/^#/ && NF' "$HERE/debs/extras.list")
    # Debian 13's xdg-terminal-exec 0.12.3 has no --print-id, --app-id or --dir, which the
    # desktop uses (given --print-id it opened a terminal at every sign-in); Kaizian's package
    # has Debian's name at a higher version, so apt keeps it.
    log "Kaizian's extras from its repository: ${want[*]}"
    apt-get install -y --no-install-recommends "${want[@]}" ||
        die "the extras did not install from Kaizian's repository (published at these versions? debs/publish.sh)"
    local xte_help; xte_help=$(/usr/bin/xdg-terminal-exec --help 2>&1 || true)
    [[ $xte_help == *--print-id* ]] || die "xdg-terminal-exec lacks --print-id"
}

# Vendors' own repositories and releases: mise, Mozilla (firefox), LocalSend.
desktop_vendor() {
    local tmp
    # mise: from its vendor's apt repository, with the desktop's global settings.
    log "mise from $MISE_REPO..."
    tmp=$(mktemp -d)
    if curl -fsSL --retry 3 --retry-all-errors -o "$tmp/mise.pub" "$MISE_KEY_URL" &&
        gpg --batch --quiet --homedir "$tmp" --show-keys --with-colons "$tmp/mise.pub" |
            awk -F: '$1 == "fpr" { print $10; exit }' | grep -qx "$MISE_KEY_FPR"; then
        mkdir -p /etc/apt/keyrings
        gpg --batch --quiet --homedir "$tmp" --dearmor < "$tmp/mise.pub" > /etc/apt/keyrings/mise.gpg
        printf 'Types: deb\nURIs: %s\nSuites: stable\nComponents: main\nArchitectures: amd64\nSigned-By: /etc/apt/keyrings/mise.gpg\n' \
            "$MISE_REPO" > /etc/apt/sources.list.d/mise.sources
        apt-get update -qq && install_core mise || warn "mise did not install"
    else
        warn "mise's signing key did not match $MISE_KEY_FPR: mise left out"
    fi
    rm -rf "$tmp"
    mkdir -p /etc/mise/conf.d && cp -R "$KAIZIAN/etc/mise/conf.d/." /etc/mise/conf.d/

    # Mozilla's repository, so "apt install firefox" (and the browser installer) works.
    # Nothing from it is installed now; its packages win over Debian's of the same name.
    log "Adding Mozilla's apt repository (firefox)..."
    tmp=$(mktemp -d)
    if curl -fsSL --retry 3 --retry-all-errors -o "$tmp/moz.gpg" "$MOZ_KEY_URL" &&
        gpg --batch --quiet --homedir "$tmp" --show-keys --with-colons "$tmp/moz.gpg" |
            awk -F: '$1 == "fpr" { print $10; exit }' | grep -qx "$MOZ_KEY_FPR"; then
        mkdir -p /etc/apt/keyrings
        gpg --batch --quiet --homedir "$tmp" --dearmor < "$tmp/moz.gpg" > /etc/apt/keyrings/mozilla.gpg
        printf 'Types: deb\nURIs: %s\nSuites: mozilla\nComponents: main\nArchitectures: amd64\nSigned-By: /etc/apt/keyrings/mozilla.gpg\n' \
            "$MOZ_REPO" > /etc/apt/sources.list.d/mozilla.sources
        printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > /etc/apt/preferences.d/mozilla
        apt-get update -qq || warn "apt update failed after adding Mozilla's repository"
        local ff_policy; ff_policy=$(apt-cache policy firefox 2>&1 || true)   # no grep -q pipe: pipefail + SIGPIPE
        [[ $ff_policy == *packages.mozilla.org* ]] || die "firefox has no candidate from Mozilla's repository"
    else
        warn "Mozilla's signing key did not match $MOZ_KEY_FPR: firefox stays unavailable"
    fi
    rm -rf "$tmp"

    # Flatpak with Flathub for apps Debian lacks (GNOME Software shows them when installed);
    # no Snap: snapd is pinned away so no Recommends or app store brings it in.
    log "Flatpak with Flathub; no Snap..."
    printf '# Kaizian: Flatpak (Flathub) instead of Snap.\nPackage: snapd\nPin: release *\nPin-Priority: -10\n' \
        > /etc/apt/preferences.d/no-snap
    install_core flatpak >/dev/null
    flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo ||
        warn "could not add Flathub (offline?): flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo"
    # GNOME Software, when present, gets its Flatpak plugin instead of Snap's.
    local gs; gs=$(dpkg-query -W -f '${db:Status-Abbrev}' gnome-software 2>/dev/null || true)
    if [[ $gs == ii* ]]; then
        install_core gnome-software-plugin-flatpak >/dev/null || warn "gnome-software-plugin-flatpak did not install"
    fi

    log "Installing LocalSend $LOCALSEND_VER..."
    tmp=$(mktemp -d)
    if fetch_pinned "https://github.com/localsend/localsend/releases/download/v$LOCALSEND_VER/LocalSend-$LOCALSEND_VER-linux-x86-64.deb" \
        "$LOCALSEND_SHA" "$tmp/localsend.deb" "LocalSend-$LOCALSEND_VER-linux-x86-64.deb"; then
        apt-get install -y --no-install-recommends "$tmp/localsend.deb" >/dev/null || die "LocalSend did not install"
        # Upstream's package names its command localsend_app; the desktop (Share, Nautilus) runs "localsend".
        ln -sfn /opt/localsend_app/localsend_app /usr/local/bin/localsend
    else
        die "LocalSend $LOCALSEND_VER: download failed or checksum mismatch"
    fi
    rm -rf "$tmp"

}

desktop_skel() {
    local D=$KAIZIAN/default
    # New-user skeleton (config/ -> /etc/skel/.config, bashrc, Hyprland toggles).
    mkdir -p /etc/skel/.config /etc/skel/.local/state/kaizian/toggles/hypr
    cp -R "$KAIZIAN/config/." /etc/skel/.config/
    # The compatibility shim: ~/.config/omarchy, where plugins written for upstream look.
    ln -sfn kaizian /etc/skel/.config/omarchy
    # The neon mark in About and fastfetch, the mark with the wordmark in the screensaver.
    install -D -m 0644 "$KAIZIAN/icon.txt" /etc/skel/.config/kaizian/branding/about.txt
    install -D -m 0644 "$KAIZIAN/logo.txt" /etc/skel/.config/kaizian/branding/screensaver.txt
    [[ -f $D/bashrc ]] && install -m 0644 "$D/bashrc" /etc/skel/.bashrc
    # Layout toggles stay off until the user turns them on.
    [[ ! -f $D/hypr/toggles/flags.lua ]] || install -m 0644 "$D/hypr/toggles/flags.lua" /etc/skel/.local/state/kaizian/toggles/hypr/
}

# Settings is an application of its own (apps/settings), run with `qs -p` by
# kaizian-settings. Commons and Ui link to the desktop shell's modules, so it takes
# the shell's theme, fonts and text size without being a part of the shell.
# The agent skills: Kaizian's own (skills/kaizian-*), in the directory
# kaizian-agent-skills-link links into every agent's
# skills folder (at first login, and again by its migrations).
desktop_skills() {
    local d=$KAIZIAN/default/agents/skills s
    install -d -m 0755 "$d"
    for s in "$HERE"/skills/kaizian*/; do cp -a --no-preserve=ownership "$s" "$d/"; done
    chown -R root:root "$d"
    chmod -R a+rX,go-w "$d"
    [[ -f $d/kaizian/SKILL.md && -x $d/kaizian-convert-plugin/scan.sh ]] || die "Kaizian skills did not install"
    # Game Vibes points a game's agent at the game skill by path (already updated in base/).
    local f=$KAIZIAN/default/games/vibes-server.mjs
    if [[ -f $f ]] && ! grep -q "'kaizian-make-game', 'SKILL.md'" "$f"; then
        sed -i "s/'kaizian-make-game', 'SKILL.md'/'kaizian-make-game', 'SKILL.md'/; s/Follow the kaizian-make-game conventions/Follow the kaizian-make-game conventions/" "$f"
        grep -q "'kaizian-make-game', 'SKILL.md'" "$f" || die "vibes-server.mjs: game skill path changed"
    fi
}

# Welcome (apps/welcome): the first-login walk through the default apps, an application
# like Settings, opened once by the first-run welcome step.
desktop_welcome_app() {
    local d=/usr/share/kaizian/welcome
    rm -rf "$d"; install -d "$d"
    cp -a --no-preserve=ownership "$HERE/apps/welcome/." "$d/"
    rm -f "$d/kaizian-welcome" "$d/kaizian-welcome.desktop"
    [[ -d $KAIZIAN/shell/Commons && -d $KAIZIAN/shell/Ui ]] || die "no shell modules in $KAIZIAN/shell"
    ln -sfn "$KAIZIAN/shell/Commons" "$d/Commons"
    # Ui for the application palette Welcome shares with Settings.
    ln -sfn "$KAIZIAN/shell/Ui" "$d/Ui"
    chmod -R a+rX,go-w "$d"
    install -m 0755 "$HERE/apps/welcome/kaizian-welcome" /usr/bin/kaizian-welcome
    install -D -m 0644 "$HERE/apps/welcome/kaizian-welcome.desktop" /usr/share/applications/kaizian-welcome.desktop
}

desktop_settings_app() {
    local d=/usr/share/kaizian/settings
    [[ -d $KAIZIAN/shell/Commons && -d $KAIZIAN/shell/Ui ]] || die "no shell modules in $KAIZIAN/shell"
    rm -rf "$d"
    install -d "$d"
    cp -a --no-preserve=ownership "$HERE/apps/settings/." "$d/"
    rm -f "$d/kaizian-settings" "$d/kaizian-settings.desktop"
    ln -sfn "$KAIZIAN/shell/Commons" "$d/Commons"
    ln -sfn "$KAIZIAN/shell/Ui" "$d/Ui"
    chmod -R a+rX,go-w "$d"
    install -m 0755 "$HERE/apps/settings/kaizian-settings" /usr/bin/kaizian-settings
    install -D -m 0644 "$HERE/apps/settings/kaizian-settings.desktop" /usr/share/applications/kaizian-settings.desktop
    # By name, not by path: Theme Sync's version of an icon is found under its name.
    install -D -m 0644 "$HERE/apps/settings/icon.png" /usr/share/icons/hicolor/256x256/apps/kaizian-settings.png
}

# Lockscreen Settings (apps/lockscreen): the lock screen plugin's explorer, designer and settings as an
# application of its own, run with `qs -p` by kaizian-lockscreen. Its QML is the plugin's
# (ExplorerApp.qml, from the plugin folder the shell runs); this folder is the window's entry
# and, as for Settings, Commons and Ui linked to the desktop shell's modules.
desktop_lockscreen_app() {
    local d=$KAIZIAN/lockscreen
    [[ -d $KAIZIAN/shell/Commons && -d $KAIZIAN/shell/Ui ]] || die "no shell modules in $KAIZIAN/shell"
    rm -rf "$d"
    install -d "$d"
    cp -a --no-preserve=ownership "$HERE/apps/lockscreen/." "$d/"
    rm -f "$d/kaizian-lockscreen" "$d/kaizian-lockscreen.desktop"
    ln -sfn "$KAIZIAN/shell/Commons" "$d/Commons"
    ln -sfn "$KAIZIAN/shell/Ui" "$d/Ui"
    chmod -R a+rX,go-w "$d"
    install -m 0755 "$HERE/apps/lockscreen/kaizian-lockscreen" /usr/bin/kaizian-lockscreen
    install -D -m 0644 "$HERE/apps/lockscreen/kaizian-lockscreen.desktop" /usr/share/applications/kaizian-lockscreen.desktop
    # By name, as Settings' icon: the plugin's own picture of a lock screen.
    install -D -m 0644 "$HERE/plugins/org.kaizian.lockscreen/extras/lock-screen-explorer.svg" \
        /usr/share/icons/hicolor/scalable/apps/kaizian-lockscreen.svg
}

desktop_system() {
    desktop_packages
    desktop_tree
    desktop_wire
    desktop_skills
    desktop_settings_app
    desktop_welcome_app
    desktop_lockscreen_app
    desktop_system_config
    desktop_system_tuning
    desktop_fetched
    desktop_extras
    desktop_vendor
    desktop_skel
}

desktop_user() {
    log "Running the desktop's per-user setup as $USERNAME..."
    local u_home step
    u_home=$(getent passwd "$USERNAME" | cut -d: -f6)
    # A fresh install has no pending migrations: one marker per migration, as kaizian-migrate reads them.
    install -d -o "$USERNAME" -g "$USERNAME" "$u_home/.local/state/kaizian/migrations"
    for step in "$KAIZIAN"/migrations/*.sh; do
        [[ -f $step ]] && touch "$u_home/.local/state/kaizian/migrations/${step##*/}"
    done
    chown -R "$USERNAME:$USERNAME" "$u_home/.local"
    for step in theme.sh xcompose.sh region.sh input-method.sh default-keyring.sh hardware/vm-no-animations.sh; do
        [[ -f $KAIZIAN/install/user/$step ]] || { warn "the tree has no install/user/$step any more"; continue; }
        runuser -u "$USERNAME" -- env -i HOME="$u_home" USER="$USERNAME" LOGNAME="$USERNAME" \
            PATH=/usr/local/bin:/usr/bin:/bin:/usr/local/sbin:/usr/sbin:/sbin LANG="${LOCALE:-C.UTF-8}" \
            KAIZIAN_PATH="$KAIZIAN" KAIZIAN_INSTALL="$KAIZIAN/install" KAIZIAN_SETUP_CONTEXT=install \
            KAIZIAN_USER_NAME="$FULL_NAME" KAIZIAN_USER_EMAIL="$EMAIL" \
            bash "$KAIZIAN/install/user/$step" </dev/null >>/var/log/kaizian-desktop-user.log 2>&1 ||
            warn "the desktop's user step $step failed (see /var/log/kaizian-desktop-user.log)"
    done
    [[ -s $u_home/.local/state/kaizian/current/theme.name ]] && info "theme: $(cat "$u_home/.local/state/kaizian/current/theme.name")" ||
        warn "no theme was set for $USERNAME"
    # The theme above is set headless, which skips the browser policy (it needs root), so
    # Brave would start unthemed until the first theme switch. Write it here, as root, from
    # the theme's chromium.theme, the way kaizian-theme-set-browser does.
    local color
    color=$(bash -c 'source "$1/install/helpers/browser-policy.sh"
        f=$2/.local/state/kaizian/current/theme/chromium.theme
        [[ -f $f ]] && browser_policy_theme_hex "$(<"$f")" || printf %s "$BROWSER_POLICY_DEFAULT_COLOR"' \
        _ "$KAIZIAN" "$u_home")
    if [[ $color =~ ^#[0-9a-f]{6}$ ]]; then
        "$KAIZIAN/bin/kaizian-theme-set-browser-policy" "${color#\#}" ||
            warn "the browser theme color was not written"
        info "browser theme color: $color"
    else
        warn "no browser theme color for $USERNAME's theme"
    fi
}
