#!/usr/bin/env bash
# Runs a read-only shell command against the installed VM disk (from tests/vm-test.sh),
# with its root at $M: e.g.  sudo tests/disk-peek.sh 'cat $M/var/log/kaizian-desktop-user.log'
# Private mount namespace, read-only mounts; the VM must not be running.
set -Eeuo pipefail
if [[ -z ${KZ_PRIVATE_NS:-} ]]; then
    [[ $EUID -eq 0 ]] || exec sudo -E "$0" "$@"
    exec env KZ_PRIVATE_NS=1 unshare --mount --propagation private "$0" "$@"
fi
W=${PEEK_WORK:-/var/tmp/kaizian-test}
NBD=${PEEK_NBD:-/dev/nbd3}
MAP=kz-peek
export M=/mnt/kz-peek
cleanup() {
    set +e
    mountpoint -q "$M" && umount -R "$M"
    [[ -e /dev/mapper/$MAP ]] && cryptsetup close "$MAP"
    qemu-nbd --disconnect "$NBD" >/dev/null 2>&1
}
trap cleanup EXIT
modprobe nbd max_part=8
qemu-nbd --read-only --connect="$NBD" "$W/disk.qcow2"; udevadm settle; sleep 1
printf '%s' "${PEEK_PASS:-kaizian}" | cryptsetup open --readonly --key-file=- "${NBD}p2" "$MAP"
mkdir -p "$M"
mount -o ro,subvol=@ /dev/mapper/$MAP "$M"
mount -o ro,subvol=@home /dev/mapper/$MAP "$M/home"
mount -o ro,subvol=@log /dev/mapper/$MAP "$M/var/log"
bash -c "$1"
