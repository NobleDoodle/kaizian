#!/usr/bin/env bash
# shellcheck shell=bash
# The system steps of the Kaizian image, as functions (sourced, never run): chroot/image.sh
# calls them in order for the ISO; the install on an existing Debian system (ROADMAP 5A)
# and tests/live-target.sh can call the ones they need. None reads the machine the system
# will finally run on.
#
# Needs: HERE, SUITE, DEBIAN_MIRROR, MAPPER, KAIZIAN_VERSION, KAIZIAN_CHANNEL, KAIZIAN_APT_URL
# and BUILD_CACHE (chroot/image.sh sets them), with lib/common.sh and chroot/look.sh sourced.

# The image builds no initramfs: each one would be thrown away, because the machine's
# own (crypttab, keymap, GPU modules) is built at install time. system_seal undoes it.
system_no_initramfs() {
    dpkg-divert --local --rename --add /usr/sbin/update-initramfs >/dev/null
    ln -sf /bin/true /usr/sbin/update-initramfs
}

# APT: trixie + updates + security + backports (backports only where asked for), and the
# default locale (the installer generates the owner's own if it differs).
system_apt() {
    log "Configuring APT..."
    rm -f /etc/apt/sources.list
    cat > /etc/apt/sources.list.d/debian.sources <<EOF
Types: deb
URIs: $DEBIAN_MIRROR
Suites: $SUITE ${SUITE}-updates ${SUITE}-backports
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: http://security.debian.org/debian-security
Suites: ${SUITE}-security
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
    echo 'Acquire::Languages "none";' > /etc/apt/apt.conf.d/90-no-translations
    apt-get update
    apt-get -y full-upgrade

    # The default locale; the installer generates the owner's own if it differs.
    sed -i 's/^# *en_US\.UTF-8 /en_US.UTF-8 /' /etc/locale.gen
    locale-gen
    update-locale LANG=en_US.UTF-8
}

# The kernel command line, from the desktop tree's defaults (default/boot/cmdline-defaults.conf).
# Sets BASE_CMDLINE and CMDLINE.
system_cmdline() {
    [[ -d $HERE/base/bin && -d $HERE/base/shell ]] || die "Missing intact base tree in $HERE/base"
    BASE_CMDLINE=$(grep -v '^[[:space:]]*#' "$HERE/base/default/boot/cmdline-defaults.conf" | tr -s '[:space:]' ' ')
    CMDLINE="rootfstype=btrfs zswap.enabled=0 ${BASE_CMDLINE% }"
}

# Boot tooling first, so the first kernel install already has the Limine hooks (they do
# nothing in the image: no ESP is mounted while it is built). Needs CMDLINE and MAPPER.
system_boot_hooks() {
    log "Installing snapper and the Limine hooks..."
    install_core snapper inotify-tools
    put limine-snapper-sync   /usr/sbin/limine-snapper-sync
    put apt-snapper           /usr/sbin/apt-snapper
    put limine-kernel-hook    /etc/kernel/postinst.d/zz-kaizian-limine
    put limine-kernel-hook    /etc/kernel/postrm.d/zz-kaizian-limine
    # initramfs-tools runs this after every initramfs rebuild (e.g. a Plymouth theme change)
    put limine-kernel-hook    /etc/initramfs/post-update.d/zz-kaizian-limine

    mkdir -p /etc/kaizian
    install -m 0644 "$HERE/files/limine/look.conf" /etc/kaizian/limine-look.conf
    look_art_tools
    cat > /etc/default/kaizian-limine <<EOF
# Read by /usr/sbin/limine-snapper-sync. Run it after editing.
ROOT_DEV=/dev/mapper/$MAPPER
ROOT_SUBVOL=@
ESP=/boot
TIMEOUT=1
CMDLINE="$CMDLINE"
EOF
}

# Limine's EFI binary: the release pinned in debs/versions.env (LIMINE_TAG, its commit and the
# binary's sha256), from the build cache when that holds the same binary. It goes to
# /usr/lib/kaizian/limine (Debian leaves /usr/local to the administrator), where
# limine-snapper-sync copies it to the ESP. Sets LIMINE_VERSION.
LIMINE_DIR=/usr/lib/kaizian/limine
system_limine() {
    local tmp LIMINE_TAG LIMINE_COMMIT LIMINE_SHA256
    eval "$(grep -E '^LIMINE_(TAG|COMMIT|SHA256)=[A-Za-z0-9._-]+$' "$HERE/debs/versions.env")"
    [[ -n ${LIMINE_TAG:-} && -n ${LIMINE_COMMIT:-} && -n ${LIMINE_SHA256:-} ]] || die "no Limine pin in debs/versions.env"
    LIMINE_VERSION=$LIMINE_TAG
    limine_pinned() { [[ -s $1 && $(sha256sum "$1" | cut -d' ' -f1) == "$LIMINE_SHA256" ]]; }
    if [[ ${REFRESH_CACHE:-0} != 1 ]] && limine_pinned "$BUILD_CACHE/limine/BOOTX64.EFI"; then
        info "Limine $LIMINE_TAG from cache"
        install -D -m 0644 "$BUILD_CACHE/limine/BOOTX64.EFI" "$LIMINE_DIR/BOOTX64.EFI"
    else
        log "Fetching Limine $LIMINE_TAG..."
        tmp=$(mktemp -d)
        git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$LIMINE_TAG" https://github.com/limine-bootloader/limine.git "$tmp/limine" ||
            die "could not download Limine $LIMINE_TAG"
        [[ $(git -C "$tmp/limine" rev-parse HEAD) == "$LIMINE_COMMIT" ]] || die "Limine $LIMINE_TAG is not the pinned commit $LIMINE_COMMIT"
        limine_pinned "$tmp/limine/BOOTX64.EFI" || die "Limine's BOOTX64.EFI is not the pinned $LIMINE_SHA256"
        install -D -m 0644 "$tmp/limine/BOOTX64.EFI" "$LIMINE_DIR/BOOTX64.EFI"
        install -D -m 0644 "$tmp/limine/LICENSE" /usr/share/doc/kaizian-boot-limine/LIMINE-LICENSE
        if [[ -d $BUILD_CACHE ]]; then
            install -D -m 0644 "$tmp/limine/BOOTX64.EFI" "$BUILD_CACHE/limine/BOOTX64.EFI"
            install -D -m 0644 "$tmp/limine/LICENSE" "$BUILD_CACHE/limine/LICENSE"
        fi
        rm -rf "$tmp"
    fi
    [[ -f /usr/share/doc/kaizian-boot-limine/LIMINE-LICENSE || ! -f $BUILD_CACHE/limine/LICENSE ]] ||
        install -D -m 0644 "$BUILD_CACHE/limine/LICENSE" /usr/share/doc/kaizian-boot-limine/LIMINE-LICENSE
    echo "$LIMINE_TAG" > "$LIMINE_DIR/VERSION"
    limine_pinned "$LIMINE_DIR/BOOTX64.EFI" || die "Limine's installed BOOTX64.EFI is not the pinned one"
}

# Firmware, microcode and video drivers for every machine Kaizian may land on.
system_firmware() {
    log "Firmware, microcode and video drivers..."
    install_available amd64-microcode intel-microcode \
        firmware-linux-nonfree firmware-misc-nonfree firmware-amd-graphics firmware-iwlwifi firmware-realtek \
        firmware-atheros firmware-brcm80211 firmware-mediatek firmware-sof-signed \
        mesa-va-drivers intel-media-va-driver-non-free \
        qemu-guest-agent spice-vdagent || warn "some firmware packages failed, continuing"
    # qemu-guest-agent is enabled by the installer in a VM only.
    systemctl disable qemu-guest-agent.service 2>/dev/null || true
}

# initramfs-tools settings: every module, zstd, the console keymap, and always the LUKS unlock.
system_initramfs_config() {
    # initramfs: MODULES=most because 'dep' guesses wrong inside a chroot and would break snapshot boots.
    sed -i 's/^MODULES=.*/MODULES=most/' /etc/initramfs-tools/initramfs.conf
    if grep -q '^COMPRESS=' /etc/initramfs-tools/initramfs.conf; then
        sed -i 's/^COMPRESS=.*/COMPRESS=zstd/' /etc/initramfs-tools/initramfs.conf
    else
        echo 'COMPRESS=zstd' >> /etc/initramfs-tools/initramfs.conf
    fi
    # The console keymap goes into the initramfs, so the disk password types in the chosen layout.
    if grep -q '^KEYMAP=' /etc/initramfs-tools/initramfs.conf; then
        sed -i 's/^KEYMAP=.*/KEYMAP=y/' /etc/initramfs-tools/initramfs.conf
    else
        echo 'KEYMAP=y' >> /etc/initramfs-tools/initramfs.conf
    fi
    # Always include the LUKS unlock, even when the chroot hides which device holds /.
    mkdir -p /etc/cryptsetup-initramfs
    grep -qs '^CRYPTSETUP=y' /etc/cryptsetup-initramfs/conf-hook || echo 'CRYPTSETUP=y' >> /etc/cryptsetup-initramfs/conf-hook
}

# Plymouth (the Kaizian splash asks for the disk password). The theme is kaizian-desktop's: its
# postinst sets it and draws it (1920x1080; the installer redraws it for the display).
system_plymouth() {
    log "Installing Plymouth..."
    install_core plymouth plymouth-themes fonts-cantarell
    install_available plymouth-label || true          # Image.Text in kaizian.script needs the label plugin
}

# Kernel. Trixie's own (6.12 LTS) by default: NVIDIA 550 in trixie-backports does not
# build for the backports kernel yet. KERNEL_FROM=backports takes the newest.
system_kernel() {
    log "Installing the kernel (${KERNEL_FROM:=stable})..."
    if [[ $KERNEL_FROM == backports ]]; then
        install_backports linux-image-amd64 linux-headers-amd64
    else
        install_core linux-image-amd64 linux-headers-amd64
    fi
}

# NVIDIA (proprietary, 550 from trixie-backports), modules compiled for the image's kernel.
# The installer keeps it on NVIDIA machines and purges it elsewhere. Sets KERNEL_VERSION.
# -t stays here (and for KERNEL_FROM=backports): these are not Hyprland's stack, so
# kaizian-core's pin leaves them on trixie unless asked for; once installed, backports'
# own updates reach them.
# The userspace the driver only recommends is named: CUDA, NVENC/NVDEC (the screen
# recorder), Vulkan, GLES, nvidia-smi and libnvidia-cfg1. Left to apt, the pin made
# nvidia-persistenced take trixie's Tesla 535 libnvidia-cfg1 and its driver alternative.
system_nvidia() {
    log "Installing the NVIDIA driver and building its modules..."
    install_backports nvidia-kernel-dkms nvidia-driver nvidia-suspend-common \
        libnvidia-cfg1 nvidia-persistenced nvidia-settings nvidia-smi libcuda1 \
        libnvidia-encode1 libnvcuvid1 nvidia-vulkan-icd libgles-nvidia1 libgles-nvidia2
    if dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' 'nvidia-tesla-*' 'libnvidia-tesla-*' 2>/dev/null | grep -q '^ii'; then
        die "a Tesla driver package came in beside the NVIDIA 550 driver"
    fi
    KERNEL_VERSION=$(find /lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -V | tail -n1)
    if [[ -n $(find "/lib/modules/$KERNEL_VERSION" -name 'nvidia*.ko*' -print -quit) ]]; then
        info "nvidia modules built for $KERNEL_VERSION"
    else
        die "the NVIDIA modules were not built for $KERNEL_VERSION"
    fi
}

# Desktop base: Hyprland + uwsm (trixie-backports, through the pin), audio, network.
system_desktop_base() {
    log "Installing Hyprland, audio, network and power..."
    # Plain apt, as on every Kaizian machine: kaizian-core's pin (system_kaizian_boot) brings
    # Hyprland's stack (newer libpipewire, Mesa, xkbcommon...) from backports, the rest from trixie.
    [[ -f /etc/apt/preferences.d/kaizian-backports ]] || die "no kaizian-core backports pin"
    install_core hyprland uwsm xdg-desktop-portal-hyprland \
        pipewire-audio pipewire-alsa pipewire-pulse pulseaudio-utils wireplumber \
        greetd network-manager bluez power-profiles-daemon upower polkitd pkexec qt6-wayland \
        systemd-zram-generator xdg-user-dirs fonts-noto-core fonts-noto-color-emoji \
        nautilus tracker-miner-fs libgtk-3-bin \
        wpasupplicant wireless-regdb iw rfkill dnsmasq-base xwayland systemd-timesyncd \
        libpam-gnome-keyring ntfs-3g at-spi2-core
    # pulseaudio-utils is pactl, which Settings' Audio page, the output switch, the volume and
    # tuning helpers and the screen recorder's audio all call (PipeWire answers it through
    # pipewire-pulse): without it every audio write in Settings failed on real hardware.
    # Installs skip Recommends, so the ones the desktop needs are named above: wpasupplicant
    # (Wi-Fi), dnsmasq-base (hotspot), xwayland (X11 apps), timesyncd (clock), the keyring's
    # PAM module (unlocked at sign-in), ntfs-3g (USB drives), pkexec (Debian splits it from
    # polkitd; the menu's actions ask through it), libgtk-3-bin (gtk-launch: the
    # launcher and dock start apps with it). Nautilus is the preinstalled default file
    # manager (Folio is not coming to Kaizian; `kaizian default files` switches to others).
    # Only the default of each kind is installed (Ghostty, from the extras): foot, kitty
    # and the others install from the repository when someone picks one (Welcome,
    # Settings > Defaults, `kaizian default terminal`). The live installer's kitty comes
    # with the live layer (iso/live/layer.sh), so it never reaches an installed system.
}

# Kaizian's APT repository (key checked against debs/versions.env) and the channel the image is
# built from. Needs KAIZIAN_CHANNEL and KAIZIAN_APT_URL.
system_kaizian_repo() {
    local key_asc key_tmp got_fpr want_fpr
    log "Configuring Kaizian's APT repository ($KAIZIAN_CHANNEL)..."
    mkdir -p /etc/kaizian /etc/apt/sources.list.d /etc/apt/preferences.d /usr/share/keyrings
    # shellcheck source=../debs/versions.env
    source "$HERE/debs/versions.env"
    key_asc=$HERE/debs/recipes/kaizian-archive-keyring/kaizian-archive-keyring.asc
    [[ -r $key_asc ]] || die "missing Kaizian archive key: $key_asc"
    key_tmp=$(mktemp -d)
    got_fpr=$(gpg --batch --quiet --homedir "$key_tmp" --show-keys --with-colons "$key_asc" 2>/dev/null |
        awk -F: '$1 == "pub" { pub = 1; next } pub && $1 == "fpr" { print $10; pub = 0 }' | sort)
    want_fpr=$(printf '%s\n' $KAIZIAN_KEY_FPR | sort)
    [[ -n $got_fpr && $got_fpr == "$want_fpr" ]] || {
        rm -rf "$key_tmp"
        die "Kaizian archive key fingerprint mismatch: got '$got_fpr', expected '$want_fpr'"
    }
    gpg --batch --dearmor < "$key_asc" > /usr/share/keyrings/kaizian-archive-keyring.gpg
    chmod 0644 /usr/share/keyrings/kaizian-archive-keyring.gpg
    rm -rf "$key_tmp"

    # /etc/kaizian/channel, the apt source and its pin, as kaizian-channel set writes them later.
    SUITE=$SUITE KAIZIAN_APT_URL=$KAIZIAN_APT_URL bash "$HERE/bin/kaizian-channel" write "$KAIZIAN_CHANNEL"
    [[ $(bash "$HERE/bin/kaizian-channel" current) == "$KAIZIAN_CHANNEL" ]] || die "the $KAIZIAN_CHANNEL channel was not set"

    apt-get update -o APT::Update::Error-Mode=any
}

# kaizian_install <package...>: Kaizian's packages from the channel, each at the version the
# channel holds; the build stops if the channel lacks one. The image is exactly what the channel
# holds: nothing of Kaizian's is built or copied here (decided 2026-12-14).
kaizian_install() {
    local p v want=()
    for p; do
        v=$(apt-cache policy "$p" 2>/dev/null | awk '/Candidate:/ && v == "" { v = $2 } END { print v }')
        [[ -n $v && $v != "(none)" ]] ||
            die "$p is not in ${SUITE}-kaizian-$KAIZIAN_CHANNEL: publish it to $KAIZIAN_CHANNEL first (debs/publish.sh)"
        want+=("$p=$v")
    done
    apt-get install -y --no-install-recommends "${want[@]}" ||
        die "Kaizian's packages did not install from ${SUITE}-kaizian-$KAIZIAN_CHANNEL: ${want[*]}"
}

# Limine and its kernel and initramfs hooks (kaizian-boot-limine, with kaizian-core and its
# backports pin), before the kernel, so the first kernel install already has the hooks (they do
# nothing in the image: no ESP is mounted while it is built).
system_kaizian_boot() {
    log "Kaizian's boot packages from $KAIZIAN_CHANNEL..."
    kaizian_install kaizian-boot-limine
    [[ -s /usr/lib/kaizian/limine/BOOTX64.EFI && -f /etc/apt/preferences.d/kaizian-backports ]] ||
        die "kaizian-boot-limine and kaizian-core did not bring Limine and the backports pin"
    apt-get update -o APT::Update::Error-Mode=any
}

# Every package of Kaizian's (debs/own.list) and the ABI-locked kaizian-hyprbars, from the
# channel. kaizian-desktop's Depends bring the desktop's Debian package set and everything the
# steps that built the packages installed; their maintainer scripts do what those steps did
# (units, the splash theme, the login manager, alternatives).
system_kaizian_packages() {
    local own=() p want got
    mapfile -t own < <(sed 's/#.*//; /^[[:space:]]*$/d' "$HERE/debs/own.list")
    log "Kaizian's packages from $KAIZIAN_CHANNEL: ${#own[@]}, and kaizian-hyprbars..."
    kaizian_install "${own[@]}" kaizian-hyprbars
    for p in "${own[@]}" kaizian-hyprbars; do
        want=$(apt-cache policy "$p" | awk '/Candidate:/ && v == "" { v = $2 } END { print v }')
        got=$(dpkg-query -W -f '${Version}' "$p" 2>/dev/null || true)
        [[ $got == "$want" ]] || die "$p is $got, the channel holds $want"
    done
}

# Portals, firmware updates, the Recommends a desktop needs, PipeWire's user units, zram.
system_desktop_extras() {
    local loaders
    install_available xdg-desktop-portal-gtk || true
    # Hardware support keeps -t: firmware updates, sound profiles and Intel firmware are worth
    # backports' newer releases, and none of them is Hyprland's stack (the pin leaves them out).
    APT_TARGET="${SUITE}-backports" install_available fwupd || true
    # More Recommends a desktop needs (the ones Debian's own desktop installs pull in):
    # librsvg2-common draws SVG icons in GTK (without it every scalable/symbolic icon is the
    # missing-image placeholder), the full-color Adwaita set, UCM sound profiles for laptop
    # codecs, Intel GPU/media firmware, GTK video playback, Nautilus search and preview.
    install_core librsvg2-common adwaita-icon-theme-legacy
    install_backports alsa-ucm-conf alsa-topology-conf firmware-intel-graphics firmware-intel-misc
    # Plain apt: the pin keeps Mesa and xkbcommon on the backports builds Hyprland needs, so
    # these resolve against them. One by one if the set as a whole fails, so a single bad
    # package costs only itself, said aloud.
    # localsearch is left out: trixie has no package by that name (Nautilus search comes
    # from tracker-miner-fs, installed with the desktop base).
    local extras=(gstreamer1.0-libav gstreamer1.0-plugins-bad libgtk-4-media-gstreamer
        gnome-sushi lm-sensors libnss-systemd qt6-gtk-platformtheme) p
    if ! install_available "${extras[@]}"; then
        for p in "${extras[@]}"; do
            install_available "$p" >/dev/null 2>&1 || warn "desktop extra not installed: $p"
        done
    fi
    loaders=$(cat /usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/2.10.0/loaders.cache 2>/dev/null || true)
    [[ $loaders == *svg* ]] || die "GTK has no SVG loader: icons would be placeholders"
    systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service 2>/dev/null || true

    cat > /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100
EOF
}

# greetd on VT 1 (the installer writes config.toml with the owner's name), graphical boot.
system_greetd() {
    look_greetd
    systemctl set-default graphical.target
}

# Snapper (upstream retention settings), configured by hand so it works in a chroot.
system_snapper() {
    log "Configuring snapper..."
    mkdir -p /etc/snapper/configs
    install -m 0644 "$HERE/base/default/snapper/root" /etc/snapper/configs/root
    if [[ -f /etc/default/snapper ]]; then
        sed -i 's/^SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS="root"/' /etc/default/snapper
    else
        echo 'SNAPPER_CONFIGS="root"' > /etc/default/snapper
    fi
    # Debian's snapper package brings its own apt hook (80snapper), through snapperd. Kaizian's
    # (80-kaizian-snapper, apt-snapper) also refreshes the boot menu; with both, every install was
    # snapshotted twice, half the kept snapshots were duplicates, and each one's cleanup pulled
    # snapshots from under the other ("IO Error (open failed path://.snapshots/N)").
    sed -i '/^DISABLE_APT_SNAPSHOT=/d' /etc/default/snapper
    echo 'DISABLE_APT_SNAPSHOT="yes"' >> /etc/default/snapper
}

# OS identity: Kaizian. os-release and issue belong to base-files, so they are diverted:
# a base-files upgrade then writes its copies aside instead of over ours. ID_LIKE and
# VERSION_CODENAME stay, because apt-based tools and third-party repositories read them.
system_identity() {
    local f codename
    log "Setting the OS identity..."
    for f in /usr/lib/os-release /etc/issue /etc/issue.net; do
        dpkg-divert --local --rename --divert "$f.base-files" --add "$f" >/dev/null
    done
    codename=$(. /usr/lib/os-release.base-files && echo "${VERSION_CODENAME:-$SUITE}")
    cat > /usr/lib/os-release <<OSREL
PRETTY_NAME="Kaizian"
NAME="Kaizian"
ID=kaizian
ID_LIKE=debian
VERSION="0.1"
VERSION_ID="0.1"
VERSION_CODENAME=$codename
ANSI_COLOR="38;2;250;73;225"
LOGO=kaizian
OSREL
    ln -sf ../usr/lib/os-release /etc/os-release
    echo "$KAIZIAN_VERSION" > /etc/kaizian/version
    printf 'Kaizian \\n \\l\n\n' > /etc/issue
    echo 'Kaizian' > /etc/issue.net
}

# Services enabled on every machine.
system_services() {
    log "Enabling services..."
    systemctl enable NetworkManager bluetooth power-profiles-daemon fstrim.timer snapper-cleanup.timer kaizian-art.service
    systemctl disable snapper-timeline.timer 2>/dev/null || true
    systemctl enable systemd-timesyncd 2>/dev/null || true
}

# Commands the desktop cannot work without (a missing Recommends once cost Wi-Fi), and no
# rival notification server.
system_check() {
    local missing c rival
    # Commands the desktop cannot work without (a missing Recommends once cost Wi-Fi).
    missing=()
    for c in wpa_supplicant NetworkManager Xwayland nautilus Hyprland quickshell uwsm greetd \
        pipewire wireplumber bluetoothctl udisksctl upower powerprofilesctl rfkill iw \
        gnome-keyring-daemon mise snapper cryptsetup gpu-screen-recorder gtk-launch localsend pkexec \
        kaizian-channel kaizian-update kaizian-version kaizian-last-update kaizian-debug; do
        command -v "$c" >/dev/null || missing+=("$c")
    done
    [[ -f /usr/lib/x86_64-linux-gnu/security/pam_gnome_keyring.so ]] || missing+=(pam_gnome_keyring.so)
    [[ -f /usr/lib/x86_64-linux-gnu/hyprland/plugins/hyprbars.so ]] || missing+=(hyprbars.so)
    [[ -f /usr/share/keyrings/kaizian-archive-keyring.gpg ]] || missing+=(kaizian-archive-keyring.gpg)
    ((${#missing[@]} == 0)) || die "the image is missing: ${missing[*]}"
    # The desktop shell is the notification server: another one would claim the name first.
    rival=$(grep -lx 'Name=org.freedesktop.Notifications' /usr/share/dbus-1/services/*.service 2>/dev/null || true)
    [[ -z $rival ]] || die "another notification server is installed: $rival"
    info "all required desktop commands are present"
    # Kaizian's own packages: installed, and every file still as packaged (but the ones a
    # machine redraws for its display, debs/redrawn.list, and conffiles, which are the
    # owner's once changed: Brave rewrites its profile in /etc/skel).
    local own changed p
    mapfile -t own < <(sed 's/#.*//; /^[[:space:]]*$/d' "$HERE/debs/own.list")
    for p in "${own[@]}"; do
        [[ $(dpkg-query -W -f '${db:Status-Abbrev}' "$p" 2>/dev/null) == "ii " ]] || die "$p is not installed"
    done
    changed=$(dpkg --verify "${own[@]}" 2>&1 | grep -v '^[^ ]* c /' |
        grep -vFf <(sed 's/#.*//; /^[[:space:]]*$/d' "$HERE/debs/redrawn.list") || true)
    [[ -z $changed ]] || die "files of Kaizian's packages changed after they were installed: $changed"
    info "Kaizian's own packages are installed, and their files are as packaged"
}

# Seal: the image must not carry anything one machine would share with another, and it
# records what it was built from in /etc/kaizian/image.
system_seal() {
    log "Sealing the image..."
    rm -f /usr/sbin/update-initramfs
    dpkg-divert --local --rename --remove /usr/sbin/update-initramfs >/dev/null
    rm -f /boot/initrd.img-*                   # none should exist; the installer builds the real one
    # Keep the host's bind-mounted apt cache intact; unmounted images keep an empty /var/cache/apt/archives.
    mountpoint -q /var/cache/apt/archives 2>/dev/null || apt-get clean
    # machine-id is written by the installer (an empty one would make systemd's first boot
    # apply presets over the units enabled above); host keys and the random seed likewise.
    rm -f /etc/machine-id /var/lib/dbus/machine-id /var/lib/systemd/random-seed /etc/ssh/ssh_host_*
    : > /etc/hostname
    rm -f /etc/resolv.conf
    find /var/log -type f -delete
    rm -rf /tmp/* /var/tmp/* /root/.cache
    {
        echo "version=$KAIZIAN_VERSION"
        echo "built=$(date -u +%Y-%m-%dT%H:%MZ)"
        echo "suite=$SUITE"
        echo "channel=$KAIZIAN_CHANNEL"
        echo "base=in-tree"
        echo "kernel=$KERNEL_VERSION"
        echo "limine=$(cat /usr/lib/kaizian/limine/VERSION 2>/dev/null)"
        # Kaizian's packages as the channel held them when the image was built.
        dpkg-query -W -f 'package=${Package} ${Version}\n' $(sed 's/#.*//' "$HERE/debs/own.list") kaizian-hyprbars
    } > /etc/kaizian/image
    log "Image stage done."
}
