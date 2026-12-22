#!/usr/bin/env bash
# Build the live session's layer (5B spike), INSIDE the ISO build container (iso/build.sh,
# LIVE_SESSION=1). The system image (rootfs.squashfs) is mounted read-only with an overlay
# on top; iso/live/layer.sh makes the live-only changes in a chroot of that overlay, and
# only the overlay's upper directory is packed, as live.squashfs. At boot live-boot stacks
# live.squashfs over rootfs.squashfs; the installer still unpacks rootfs.squashfs alone,
# so nothing live-only is ever installed.
#
#   iso/live/build-layer.sh <rootfs.squashfs> <outdir>
#
# Writes into <outdir>: live.squashfs, filesystem.module (the stacking order),
# live/vmlinuz and live/initrd.img (the image's own kernel, with an initramfs that has
# live-boot). Needs root, squashfs-tools, a loop device and overlayfs.
set -Eeuo pipefail

ROOTFS=${1:?rootfs.squashfs}
DEST=${2:?outdir}
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
work_base=/var/tmp; [[ -d /work ]] && work_base=/work
L=$(mktemp -d "$work_base/kaizian-live-layer.XXXXXX")
R=$L/root

mounts_under() { awk -v r="$L" 'index($5, r "/") == 1 { print $5 }' /proc/self/mountinfo | sort -r; }
unmount_all() { local m; for m in $(mounts_under); do umount -l "$m" 2>/dev/null || true; done; }
# The work folder is removed only once nothing is mounted under it (/dev and /sys are bound in).
# shellcheck disable=SC2154  # s is set inside the trap
trap 's=$?; unmount_all; [[ -z $(mounts_under) ]] && rm -rf "${L:?}"; ((s == 0)) || echo "live layer build FAILED (exit $s)" >&2' EXIT

echo "== live layer: mounting the system image with an overlay"
mkdir -p "$L/lower" "$L/upper" "$L/ovlwork" "$R"
mount -t squashfs -o loop,ro "$ROOTFS" "$L/lower"
# No redirects, index or metacopy: the upper directory must be a plain layer that squashfs
# keeps as it is (whiteouts are 0/0 character devices, opaque folders an xattr).
mount -t overlay overlay \
    -o "lowerdir=$L/lower,upperdir=$L/upper,workdir=$L/ovlwork,redirect_dir=off,index=off,metacopy=off,xino=off" "$R"

# The installer, as the ISO carries it, without the themes and previews only the image build reads.
mkdir -p "$R/opt/kaizian-installer"
tar -C "$SRC" --exclude=.git --exclude=out --exclude=iso --exclude=base --exclude=themes --exclude=previews \
    --exclude='branding/*-source.*' -cf - . | tar -C "$R/opt/kaizian-installer" -xf -
install -d "$R/opt/kaizian-live"
cp -R "$SRC/iso/live/." "$R/opt/kaizian-live/"

mount --rbind /dev "$R/dev"; mount --make-rslave "$R/dev"
mount -t proc proc "$R/proc"
mount --rbind /sys "$R/sys"; mount --make-rslave "$R/sys"
mount -t tmpfs tmpfs "$R/run"
# Name resolution for apt. The image's resolv.conf is usually a link into /run (resolved),
# which is the tmpfs above; a plain file is put back as it was.
saved_resolv=""
if [[ -L $R/etc/resolv.conf ]]; then
    t=$(chroot "$R" readlink -m /etc/resolv.conf)
    [[ $t == /run/* ]] || { echo "resolv.conf points outside /run ($t)" >&2; exit 1; }
    mkdir -p "$R${t%/*}"; cp -L /etc/resolv.conf "$R$t"
else
    saved_resolv=$L/resolv.conf.image
    cp -a "$R/etc/resolv.conf" "$saved_resolv" 2>/dev/null || saved_resolv=none
    cp -L /etc/resolv.conf "$R/etc/resolv.conf"
fi
printf '#!/bin/sh\nexit 101\n' > "$R/usr/sbin/policy-rc.d"; chmod 0755 "$R/usr/sbin/policy-rc.d"

# Fenced (tests/fenced-build.sh): apt in the layer goes through the fence's proxy; the
# line is gone again before the layer is packed.
proxy_conf=$R/etc/apt/apt.conf.d/99-kaizian-live-proxy
if [[ -n ${KAIZIAN_BUILD_PROXY:-} ]]; then
    printf 'Acquire::http::Proxy "%s";\nAcquire::https::Proxy "%s";\n' "$KAIZIAN_BUILD_PROXY" "$KAIZIAN_BUILD_PROXY" > "$proxy_conf"
fi

echo "== live layer: chroot (iso/live/layer.sh)"
chroot "$R" /usr/bin/env -i HOME=/root TERM=dumb LC_ALL=C DEBIAN_FRONTEND=noninteractive \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    bash /opt/kaizian-live/layer.sh
rm -f "$proxy_conf"

kver=$(cat "$R/run/kaizian-live-kver")
mkdir -p "$DEST/live"
cp -L "$R/boot/vmlinuz-$kver" "$DEST/live/vmlinuz"
cp "$R/run/kaizian-live-initrd.img" "$DEST/live/initrd.img"

rm -f "$R/usr/sbin/policy-rc.d"
case $saved_resolv in
    "") ;;
    none) rm -f "$R/etc/resolv.conf" ;;
    *) cp -a "$saved_resolv" "$R/etc/resolv.conf" ;;
esac
rm -rf "$R/opt/kaizian-live"
unmount_all

echo "== live layer: squashfs"
rm -f "$DEST/live.squashfs"
mksquashfs "$L/upper" "$DEST/live.squashfs" -comp zstd -Xcompression-level 15 -b 1M -mem 512M -noappend -quiet -no-progress \
    -wildcards -e 'boot/*' 'tmp/*' 'run/*' 'var/cache/apt/*' 'var/lib/apt/lists/*' 'root/.cache'
# live-boot stacks the images in this order, the last one on top (without the file it
# would sort them by name and put rootfs over live).
printf 'rootfs.squashfs\nlive.squashfs\n' > "$DEST/filesystem.module"
echo "live layer: $(du -h "$DEST/live.squashfs" | cut -f1), kernel $kver, initrd $(du -h "$DEST/live/initrd.img" | cut -f1)"
