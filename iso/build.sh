#!/usr/bin/env bash
# Build the Kaizian live ISO, which boots straight into the Kaizian installer.
#
#   iso/build.sh [outdir]        default outdir: ./out (relative to the repo)
#
# On a Debian 13 host with root it builds directly; anywhere else it runs itself
# in a privileged debian:trixie container (podman, else docker). live-build
# needs root for its chroot and mounts. The container is capped with
# ISO_MEM (default 3g).
#
# The ISO is UEFI-only, like the installer. It signs root in on tty1 and starts
# kaizian-launch, which runs install.sh. It installs offline:
# it carries the whole system prebuilt (image/build.sh -> kaizian/rootfs.squashfs
# on the medium), so installing is partitioning plus a copy.
#   ROOTFS_REUSE=1 iso/build.sh   reuse out/rootfs.squashfs instead of rebuilding it
#   OWN_DEBS_REUSE=1 iso/build.sh keep Kaizian's own packages in out/debs instead of building
#                                 them from this tree (debs/build.sh settings welcome system)
#   LIVE_SESSION=1 iso/build.sh   also build the live session ("Try Kaizian" in the boot
#                                 menu, iso/LIVE-SESSION.md); the install entry stays the default
set -Eeuo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
OUT=${1:-$REPO/out}
ISO_MEM=${ISO_MEM:-3g}
SUITE=${SUITE:-trixie}
MIRROR=${DEBIAN_MIRROR:-http://deb.debian.org/debian}
KAIZIAN_CACHE=${KAIZIAN_CACHE:-}
[[ -n $KAIZIAN_CACHE || ! -d $REPO/out/cache ]] || KAIZIAN_CACHE=$REPO/out/cache
APT_PROXY=${APT_PROXY:-}

# ---- outside: hand over to a container unless this is a Debian 13 host as root -------
if [[ ${KAIZIAN_ISO_INSIDE:-} != 1 ]]; then
    mkdir -p "$OUT"
    # Only the files git tracks go on the medium: build output git ignores in a working tree
    # (a compiled helper, __pycache__) stays out. Listed here, where git is.
    git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || { echo "Needs a git checkout of Kaizian (the files git tracks are what goes in)." >&2; exit 1; }
    git -C "$REPO" ls-files -z -- . ':(exclude)iso' ':(exclude)base' ':(exclude,glob)branding/*-source.*' |
        while IFS= read -r -d '' f; do [[ -e $REPO/$f || -L $REPO/$f ]] && printf '%s\0' "$f"; done > "$OUT/iso-src.list"
    # (Not on an installed Kaizian, which is trixie too: it builds in the containers.)
    if [[ $EUID -eq 0 && ! -f /etc/kaizian/image ]] && grep -qs 'VERSION_CODENAME=trixie' /etc/os-release; then
        KAIZIAN_ISO_INSIDE=1 exec "$0" "$OUT"
    fi
    engine=${CONTAINER_ENGINE:-}
    if [[ -z $engine ]] && ((EUID != 0)) && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        engine=$(command -v docker)
    fi
    [[ -n $engine ]] || engine=$(command -v podman || command -v docker || true)
    [[ -n $engine ]] || { echo "Needs podman or docker (or run as root on Debian 13)." >&2; exit 1; }
    # The complete system image (the extras come from Kaizian's repository).
    if [[ ${ROOTFS_REUSE:-} == 1 && -s $OUT/rootfs.squashfs ]]; then
        echo "Reusing $OUT/rootfs.squashfs: $(tr '\n' ' ' < "$OUT/rootfs.info" 2>/dev/null)"
    else
        # Kaizian's own packages from this tree: the image copies their files and records
        # them as installed (chroot/system.sh system_own_packages). OWN_DEBS_REUSE=1 keeps the
        # ones in out/debs (the image build checks every file against them).
        if [[ ${OWN_DEBS_REUSE:-} != 1 ]]; then
            KAIZIAN_DEBS_OUT=$OUT/debs PODMAN=${PODMAN:-$engine} "$REPO/debs/build.sh" settings welcome system
        fi
        "$REPO/image/build.sh" "$OUT"
    fi
    # live-build's chroot needs device nodes (/dev/null, /dev/pts). A container's own
    # filesystem is mounted nodev, so the chroot lives on a host directory instead;
    # podman also mounts volumes nodev unless told otherwise.
    work_host=${ISO_WORKDIR:-/var/tmp/kaizian-iso-work}
    mkdir -p "$work_host"
    devopts=""; [[ $(basename "$engine") == podman ]] && devopts=":dev,suid,exec"
    cache_args=()
    if [[ -n $KAIZIAN_CACHE ]]; then
        mkdir -p "$KAIZIAN_CACHE/live-build"/{packages.chroot,packages.binary}
        cache_args+=(-v "$KAIZIAN_CACHE:/cache" -e KAIZIAN_CACHE=/cache)
    fi
    [[ -n $APT_PROXY ]] && cache_args+=(-e APT_PROXY="$APT_PROXY")
    [[ -n ${KAIZIAN_BUILD_PROXY:-} ]] && cache_args+=(-e KAIZIAN_BUILD_PROXY="$KAIZIAN_BUILD_PROXY")
    [[ ${LIVE_SESSION:-} == 1 ]] && cache_args+=(-e LIVE_SESSION=1)
    echo "Building inside debian:$SUITE with $(basename "$engine"), memory cap $ISO_MEM, chroot in $work_host..."
    # Host networking: Kaizian's firewall leaves bridged containers without a network.
    # tests/fenced-build.sh names another network (KAIZIAN_BUILD_NET) and its proxy.
    exec "$engine" run --rm --privileged --network "${KAIZIAN_BUILD_NET:-host}" --memory="$ISO_MEM" \
        -e KAIZIAN_ISO_INSIDE=1 -e DEBIAN_MIRROR="$MIRROR" -e SUITE="$SUITE" \
        "${cache_args[@]}" \
        -v "$REPO":/src:ro -v "$OUT":/out -v "$work_host":/work"$devopts" \
        "docker.io/library/debian:$SUITE" /src/iso/build.sh /out
fi

# ---- inside: live-build ------------------------------------------------------------------
export DEBIAN_FRONTEND=noninteractive
[[ -n ${KAIZIAN_BUILD_PROXY:-} ]] && export {http,https,HTTP,HTTPS}_proxy="$KAIZIAN_BUILD_PROXY" && APT_PROXY=${APT_PROXY:-$KAIZIAN_BUILD_PROXY}
[[ -n ${APT_PROXY:-} ]] && export http_proxy="$APT_PROXY"
command -v lb >/dev/null || { apt-get update -qq && apt-get install -y -qq --no-install-recommends live-build ca-certificates >/dev/null; }
if [[ ${LIVE_SESSION:-} == 1 ]] && ! command -v mksquashfs >/dev/null; then
    apt-get update -qq && apt-get install -y -qq --no-install-recommends squashfs-tools >/dev/null
fi

work_base=/var/tmp; [[ -d /work ]] && work_base=/work
WORK=$(mktemp -d "$work_base/kaizian-iso.XXXXXX")
# live-build's package cache is copied in and back, not bind-mounted: live-build
# hard-links between the cache and the chroot whenever both report the same device, and a
# bind mount of a folder on the work directory's own filesystem does, yet cannot be linked
# across (the first build with a cache under /var/tmp stopped there).
lb_save_cache() {
    local d
    [[ -d ${KAIZIAN_CACHE:-}/live-build ]] || return 0
    for d in packages.chroot packages.binary; do
        find "$WORK/cache/$d" -maxdepth 1 -name '*.deb' -exec cp -n -t "$KAIZIAN_CACHE/live-build/$d" {} + 2>/dev/null || true
    done
    return 0
}
trap 'lb_save_cache; (cd "$WORK" && lb clean --purge >/dev/null 2>&1) || true; rm -rf "$WORK"' EXIT
cd "$WORK"
if [[ -d ${KAIZIAN_CACHE:-}/live-build ]]; then
    for d in packages.chroot packages.binary; do
        mkdir -p "$KAIZIAN_CACHE/live-build/$d" "$WORK/cache/$d"
        cp -a "$KAIZIAN_CACHE/live-build/$d/." "$WORK/cache/$d/"
    done
fi

lb_extra=()
[[ -n ${APT_PROXY:-} ]] && lb_extra+=(--apt-http-proxy "$APT_PROXY")
lb config \
    --distribution "$SUITE" \
    --architectures amd64 \
    --archive-areas "main contrib non-free non-free-firmware" \
    --mirror-bootstrap "$MIRROR" --mirror-binary "$MIRROR" \
    --binary-images iso-hybrid \
    --bootloaders grub-efi \
    --debian-installer none \
    --firmware-binary false --firmware-chroot false \
    --apt-recommends false \
    --memtest none \
    --iso-application "Kaizian Installer" \
    --iso-volume "KAIZIAN" \
    --iso-publisher "NobleDoodle" \
    --bootappend-live "boot=live components quiet live-config.noautologin live-config.hostname=kaizian-live console=tty0 console=ttyS0,115200" \
    "${lb_extra[@]}" \
    >/dev/null

# Packages in the live session: what install.sh needs (it installs offline), plus
# Wi-Fi for a shell user. Firmware is listed here on purpose:
# live-build's automatic firmware pulls every firmware package in the archive.
cat > config/package-lists/kaizian.list.chroot <<'EOF'
live-boot
live-config
live-config-systemd
systemd-sysv
bash-completion
squashfs-tools
btrfs-progs
gdisk
parted
dosfstools
cryptsetup
psmisc
efibootmgr
pciutils
usbutils
openssl
curl
ca-certificates
git
util-linux
network-manager
wpasupplicant
iw
rfkill
wireless-regdb
firmware-linux-nonfree
firmware-misc-nonfree
firmware-iwlwifi
firmware-realtek
firmware-atheros
firmware-brcm80211
firmware-mediatek
console-setup
locales
less
nano
EOF

# Boot menu: live-build's GRUB templates with Kaizian's menu, theme and splash on top.
mkdir -p config/bootloaders
cp -R /usr/share/live/build/bootloaders/grub-pc config/bootloaders/
# Strip Debian live-build's PC-speaker boot beep (`insmod play` / `play 960 440 ...`).
sed -i -e '/^insmod play$/d' -e '/^play /d' config/bootloaders/grub-pc/config.cfg
! grep -qE '^(insmod play|play )' config/bootloaders/grub-pc/config.cfg || { echo "GRUB boot beep not removed" >&2; exit 1; }
cp "$REPO/iso/grub/grub.cfg" "$REPO/iso/grub/splash.png" config/bootloaders/grub-pc/
cp "$REPO/iso/grub/theme.txt" config/bootloaders/grub-pc/live-theme/theme.txt

# Live session identity, applied after the packages so base-files can't put Debian's back.
after=config/includes.chroot_after_packages   # the only includes dir live-build allows alongside packages
mkdir -p "$after/etc" "$after/usr/lib"
printf 'Kaizian live \\n \\l\n\n' > "$after/etc/issue"
printf 'PRETTY_NAME="Kaizian live"\nNAME="Kaizian"\nID=kaizian\nID_LIKE=debian\nVERSION_CODENAME=%s\n' "$SUITE" > "$after/usr/lib/os-release"

# The installer itself, the launcher, and root autologin on tty1.
inc=config/includes.chroot_after_packages
install -d -m 0755 "$inc/etc/modprobe.d"
printf 'blacklist pcspkr\nblacklist snd_pcsp\n' > "$inc/etc/modprobe.d/kaizian-nobeep.conf"
mkdir -p "$inc/opt/kaizian-installer"
# The files git tracks (listed outside, in iso-src.list), without iso/, base/ and the branding sources.
tar -C "$REPO" --null -T "$OUT/iso-src.list" -cf - | tar -C "$inc/opt/kaizian-installer" -xf -
# The system image goes on the medium itself (/run/live/medium/kaizian/), not into the
# live system's squashfs.
[[ -s $OUT/rootfs.squashfs ]] || { echo "No $OUT/rootfs.squashfs (image/build.sh)" >&2; exit 1; }
mkdir -p config/includes.binary/kaizian
cp "$OUT/rootfs.squashfs" "$OUT/rootfs.info" config/includes.binary/kaizian/
# The live session (opt-in): a small layer stacked on the same image, its kernel and initramfs.
if [[ ${LIVE_SESSION:-} == 1 ]]; then
    "$REPO/iso/live/build-layer.sh" "$OUT/rootfs.squashfs" config/includes.binary/kaizian
fi
install -D -m 0755 "$REPO/iso/kaizian-launch" "$inc/usr/local/bin/kaizian-launch"
install -D -m 0644 "$REPO/iso/autologin.conf" "$inc/etc/systemd/system/getty@tty1.service.d/zz-kaizian-autologin.conf"
install -D -m 0644 "$REPO/iso/root-profile" "$inc/root/.bash_profile"

echo "Running live-build (takes 10-20 minutes)..."
lb build 2>&1 | tee "$OUT/build.log" | grep -E '^P: |^E: ' || true
iso=$(ls -1 ./*.iso 2>/dev/null | head -n1)
[[ -n $iso ]] || { echo "No ISO produced, see $OUT/build.log" >&2; exit 1; }

name=kaizian-$(date +%Y%m%d).iso
mv "$iso" "$OUT/$name"
(cd "$OUT" && sha256sum "$name" > "$name.sha256")
echo "Built $OUT/$name ($(du -h "$OUT/$name" | cut -f1))"
