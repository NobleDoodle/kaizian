#!/usr/bin/env bash
# Puts Omarchy 4.6's desktop onto the installed VM disk (from tests/vm-test.sh), using
# only Debian packages, so the next boot shows what works on Debian's Hyprland 0.55 /
# Qt 6.8 / Quickshell 0.3.0. Runs as root on the test host, in a private mount
# namespace: none of the disk's mounts can reach the host's services.
#
#   sudo tests/kaizian-trial.sh [workdir]      default: /var/tmp/kaizian-test
set -Eeuo pipefail

if [[ -z ${KZ_PRIVATE_NS:-} ]]; then
    [[ $EUID -eq 0 ]] || exec sudo -E "$0" "$@"
    exec env KZ_PRIVATE_NS=1 unshare --mount --propagation private "$0" "$@"
fi

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
W=${1:-/var/tmp/kaizian-test}
IMG=$W/disk.qcow2
NBD=${TRIAL_NBD:-/dev/nbd2}
MAP=kz-trial
M=/mnt/kz-trial
PASS=${TRIAL_PASS:-kaizian}
[[ -f $IMG ]] || { echo "no installed disk at $IMG (run tests/vm-test.sh first)" >&2; exit 1; }

cleanup() {
    set +e
    mountpoint -q "$M" && umount -R "$M"
    [[ -e /dev/mapper/$MAP ]] && cryptsetup close "$MAP"
    qemu-nbd --disconnect "$NBD" >/dev/null 2>&1
}
trap cleanup EXIT

modprobe nbd max_part=8
qemu-nbd --disconnect "$NBD" >/dev/null 2>&1 || true
qemu-nbd --connect="$NBD" "$IMG"; udevadm settle; sleep 1
printf '%s' "$PASS" | cryptsetup open --key-file=- "${NBD}p2" "$MAP"
mkdir -p "$M"
O="noatime,compress=zstd:1"
mount -o "$O,subvol=@" /dev/mapper/$MAP "$M"
mount -o "$O,subvol=@home" /dev/mapper/$MAP "$M/home"
mount -o "$O,subvol=@log" /dev/mapper/$MAP "$M/var/log"
mount -o "$O,subvol=@pkg" /dev/mapper/$MAP "$M/var/cache/apt"
mount "${NBD}p1" "$M/boot"
mount --rbind /dev "$M/dev"; mount --make-rslave "$M/dev"
mount -t proc proc "$M/proc"
mount --rbind /sys "$M/sys"; mount --make-rslave "$M/sys"
mount -t tmpfs tmpfs "$M/run"
mv "$M/etc/resolv.conf" "$M/etc/resolv.conf.trial-bak" 2>/dev/null || true
cp -L /etc/resolv.conf "$M/etc/resolv.conf"
install -m 0755 "$HERE/kaizian-trial-stage.sh" "$M/root/kaizian-trial-stage.sh"
# Compiled Omarchy pieces Debian lacks (extras/build.sh), installed by the stage script.
rm -rf "$M/root/extras"; [[ -d $HERE/../out/extras ]] && cp -R "$HERE/../out/extras" "$M/root/extras"

echo "== staging Omarchy 4.6 on Debian packages (log: $W/trial-stage.log)"
chroot "$M" /usr/bin/env -i HOME=/root TERM=dumb PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    /root/kaizian-trial-stage.sh 2>&1 | tee "$W/trial-stage.log"
rm -rf "$M/root/kaizian-trial-stage.sh" "$M/root/extras" "$M/etc/resolv.conf"
mv "$M/etc/resolv.conf.trial-bak" "$M/etc/resolv.conf" 2>/dev/null || true
echo "== staged"
