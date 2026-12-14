#!/usr/bin/env bash
# Runs INSIDE the Kaizian system image while the ISO is built (image/build.sh), never on
# the machine being installed. Everything that is the same on every machine happens
# here: Debian, the kernel, firmware, NVIDIA modules, and Kaizian's packages and extras from
# the channel's repository, exactly as the channel holds them (nothing of Kaizian's is built
# or copied: decided 2026-12-14), then what vendors provide. The installer then only unpacks
# this image and runs chroot/machine.sh.
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=../lib/common.sh
source "$HERE/lib/common.sh"
# shellcheck source=look.sh
source "$HERE/chroot/look.sh"
# shellcheck source=system.sh
source "$HERE/chroot/system.sh"
# shellcheck source=desktop.sh
source "$HERE/chroot/desktop.sh"
# shellcheck source=defaults.sh
source "$HERE/chroot/defaults.sh"
trap 'warn "image.sh failed near line $LINENO"' ERR

SUITE=${SUITE:-trixie}
DEBIAN_MIRROR=${DEBIAN_MIRROR:-http://deb.debian.org/debian}
MAPPER=${MAPPER:-root}
KAIZIAN_VERSION=${KAIZIAN_VERSION:-0.1.1-alpha}     # kaizian-version
KAIZIAN_CHANNEL=${KAIZIAN_CHANNEL:-stable}
KAIZIAN_CHANNEL=${KAIZIAN_CHANNEL/#main/stable}
[[ $KAIZIAN_CHANNEL =~ ^(dev|test|stable)$ ]] || die "KAIZIAN_CHANNEL must be dev, test, or stable (got: $KAIZIAN_CHANNEL)"
KAIZIAN_APT_URL=${KAIZIAN_APT_URL:-https://nobledoodle.github.io/kaizian-pkg/apt}
BUILD_CACHE=/var/cache/kaizian-build

# The steps, in order (chroot/system.sh, desktop.sh, defaults.sh, look.sh). Kaizian's boot
# package comes before the kernel, so the first kernel install already has the Limine hooks.
system_no_initramfs
system_apt
system_kaizian_repo      # Kaizian's repository and the channel the image is built from
system_kaizian_boot      # kaizian-boot-limine (with kaizian-core and its backports pin)
system_firmware
system_initramfs_config
system_plymouth
system_kernel
system_nvidia
system_desktop_base
system_kaizian_packages  # every package of Kaizian's, at the channel's version
system_desktop_extras
desktop_extras           # the extras, from Kaizian's repository
desktop_vendor           # mise, Mozilla, LocalSend
defaults_image           # Yaru's icons, Brave Origin and its first run, dictation
system_identity
# Recommends: everything Debian recommends for what is installed. Installs above skip
# Recommends to keep each step's set exact; a desktop missing them shows it (SVG icons,
# sound profiles, firmware, video playback). Two rounds: Recommends of Recommends.
look_recommends
desktop_resolved         # last thing that needs the network: it takes over resolv.conf
system_services
system_check
system_seal
