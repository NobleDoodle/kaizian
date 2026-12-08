# Kaizian

Kaizian is a desktop OS installed from its own live ISO: encrypted Btrfs,
Limine with bootable snapshots, a Plymouth unlock screen, and sign-in straight
into Hyprland after the disk is unlocked. The desktop is Omarchy 4.6 on Debian 13
(trixie), renamed and restyled as Kaizian, with its own defaults: the Kaizian
theme (plus joyful, verdant and scotch), Buoybar as the bar, msn-ctrl,
kaizian-runner, Theme Sync and LocalSend, Voxtype for dictation, and its
window spacing, font sizes and keybindings. Everything is in this repository.

## Build the ISO

    iso/build.sh            # -> out/kaizian-YYYYMMDD.iso (in a container unless on a trixie host as root)

## Install

Boot the ISO in UEFI mode. It signs in on its own, helps connect to Wi-Fi if
needed, and asks: keyboard, username, password (also the disk passphrase),
full name, email, hostname, timezone, disk, then `YES`.

## Test

On a host with KVM (`qemu-system-x86`, `qemu-utils`, `ovmf`, `socat`, about
5 GB free memory):

    tests/vm-test.sh --iso out/kaizian-YYYYMMDD.iso   # boot the ISO, answer, install, unlock, screenshots
    tests/vm-test.sh                                  # install from this checkout through qemu-nbd
    tests/server-run.sh [--test-only|--iso-only]      # build image + ISO, offline install test, as a background unit
    tests/check-packages.sh                           # every mapped Debian name exists
    tests/extras-smoke.sh                             # the extras start on a clean Debian 13
    tests/pkg-layer.sh                                # omarchy-pkg-* on apt, mise agents
    tests/term-art.sh                                 # the terminal logos fit every screen that shows them

## Layout

    install.sh          live side, offline: questions, LUKS2 + Btrfs, unpack the system image
    image/build.sh      ISO build time: debootstrap + chroot/image.sh -> out/rootfs.squashfs
    chroot/image.sh     the whole system: apt, kernel, firmware, NVIDIA modules, Plymouth, Limine, desktop, snapper, OS identity
    chroot/desktop.sh   Omarchy 4.6 on Debian packages (packages/omarchy-4.6.map, patches/apply.sh)
    chroot/defaults.sh  Kaizian's defaults: themes, plugins, Theme Sync's engine and icon sets, Voxtype, spacing, fonts, keys
    chroot/look.sh      boot look shared by the image and live tests: artwork, Plymouth, greetd handoff, Recommends
    chroot/machine.sh   install time: locale, keyboard, GPU driver kept or removed, account, greetd, initramfs, boot menu
    extras/build.sh     pieces Debian lacks (screensaver, recorder, Omarchy apps...), built for Debian 13
    pkg/                Omarchy's omarchy-pkg-* commands on apt: Arch names -> Debian (packages/*.map), agent CLIs via mise
    lib/                prompts, apt and hardware helpers
    themes/             Kaizian (the default), joyful, verdant, scotch
    previews/           shoot.sh takes every theme's preview.png on a real Kaizian desktop in a sandbox; the pictures for Omarchy's themes
    plugins/            Buoybar, msn-ctrl, kaizian-runner, Theme Sync, LocalSend (installed for every new account)
    files/defaults/     default Hyprland keybindings and window spacing for new accounts
    files/              Plymouth theme script, Limine look, kaizian-art-sync (+ boot unit), limine-snapper-sync, apt-snapper, kernel hook, migrations (for accounts made before a change)
    iso/                live-build config, launcher, tty1 autologin
    branding/           kaizian-art: the mark, wordmark and title card drawn from code at any resolution
    tests/              VM tests; live-apply.sh applies a stage to an installed test machine

## Licenses

GPL-3.0 (see LICENSE). Kaizian includes adapted work from other projects; their
notices are in NOTICE.
