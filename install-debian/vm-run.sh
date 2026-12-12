#!/usr/bin/env bash
# One throwaway QEMU/KVM VM for kaizian-install tests (install-debian/DESIGN.md, section 6):
# Debian 13's cloud image (ext4, GRUB, a ~127 MiB ESP, UEFI), memory-capped, reached by SSH on
# a localhost port. Everything lives in $KZ_VM_DIR; `destroy` deletes it. No root needed (the
# user must be able to open /dev/kvm).
#
#   vm-run.sh create          download and check the image, make the disk and the seed, boot
#   vm-run.sh ssh [cmd...]    run a command in the VM (as the test account, sudo works)
#   vm-run.sh push <bundle>   clone a git bundle of this repository into the VM (~/kaizian)
#   vm-run.sh reboot          reboot the VM and wait for SSH
#   vm-run.sh start           boot the VM again after `stop` (same disk)
#   vm-run.sh screenshot <png>  what the VM's screen shows (QEMU monitor screendump)
#   vm-run.sh stop            power the VM off
#   vm-run.sh destroy         stop it and delete $KZ_VM_DIR
#
# Settings: KZ_VM_DIR (default /var/tmp/kz-5a/vm), KZ_VM_MEM (MiB, default 3072), KZ_VM_CPUS (4),
# KZ_VM_DISK (40G), KZ_VM_PORT (2225), KZ_VM_APT_PROXY (an http apt proxy for the guest, e.g.
# http://10.0.2.2:3142 for one on the host; empty: none), KZ_VM_FIRMWARE (uefi or bios).
set -Eeuo pipefail
DIR=${KZ_VM_DIR:-/var/tmp/kz-5a/vm}
MEM=${KZ_VM_MEM:-3072}
CPUS=${KZ_VM_CPUS:-4}
DISK_SIZE=${KZ_VM_DISK:-40G}
PORT=${KZ_VM_PORT:-2225}
PROXY=${KZ_VM_APT_PROXY:-}
FIRMWARE=${KZ_VM_FIRMWARE:-uefi}
IMG_URL=https://cloud.debian.org/images/cloud/trixie/latest
IMG=debian-13-genericcloud-amd64.qcow2
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS=/usr/share/OVMF/OVMF_VARS_4M.fd
ACCOUNT=tester

say() { echo "[vm] $*" >&2; }
die() { echo "[vm] $*" >&2; exit 1; }
# vssh never reads this script's stdin (a caller's heredoc would be swallowed); `vm-run.sh ssh`
# passes stdin through with vssh_in.
vssh() { vssh_in "$@" </dev/null; }
vssh_in() {
    ssh -q -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=5 -i "$DIR/key" -p "$PORT" "$ACCOUNT@127.0.0.1" "$@"
}
running() { [[ -s $DIR/qemu.pid ]] && kill -0 "$(cat "$DIR/qemu.pid")" 2>/dev/null; }
wait_ssh() {
    for _ in $(seq 1 120); do
        vssh true 2>/dev/null && { say "SSH is up"; return 0; }
        running || die "QEMU exited (see $DIR/serial.log)"
        sleep 5
    done
    die "no SSH after 10 minutes (see $DIR/serial.log)"
}

create() {
    [[ -r /dev/kvm && -w /dev/kvm ]] || die "no access to /dev/kvm"
    running && die "a VM already runs from $DIR"
    mkdir -p "$DIR"
    if [[ ! -s $DIR/$IMG ]]; then
        say "downloading $IMG"
        curl -fsSL --retry 3 -o "$DIR/$IMG.part" "$IMG_URL/$IMG"
        curl -fsSL --retry 3 -o "$DIR/SHA512SUMS" "$IMG_URL/SHA512SUMS"
        (cd "$DIR" && grep " $IMG\$" SHA512SUMS | sed "s/ $IMG\$/ $IMG.part/" | sha512sum -c --quiet -) ||
            die "the image does not match Debian's SHA512SUMS"
        mv "$DIR/$IMG.part" "$DIR/$IMG"
    fi
    qemu-img create -q -f qcow2 -b "$DIR/$IMG" -F qcow2 "$DIR/disk.qcow2" "$DISK_SIZE"
    [[ -s $DIR/key ]] || ssh-keygen -q -t ed25519 -N '' -C kz-5a-vm -f "$DIR/key"
    mkdir -p "$DIR/seed"
    printf 'instance-id: kz-5a-%s\nlocal-hostname: kz-5a\n' "$(date +%s)" > "$DIR/seed/meta-data"
    {
        echo "#cloud-config"
        echo "users:"
        echo "  - name: $ACCOUNT"
        echo "    gecos: Test Account"
        echo "    groups: [sudo]"
        echo "    shell: /bin/bash"
        echo "    sudo: ALL=(ALL) NOPASSWD:ALL"
        echo "    lock_passwd: false"
        echo "    plain_text_passwd: kaizian"
        echo "    ssh_authorized_keys: [\"$(cat "$DIR/key.pub")\"]"
        echo "ssh_pwauth: false"
        echo "package_update: false"
        if [[ -n $PROXY ]]; then
            echo "write_files:"
            echo "  - path: /etc/apt/apt.conf.d/01kz-proxy"
            echo "    content: |"
            echo "      Acquire::http::Proxy \"$PROXY\";"
        fi
    } > "$DIR/seed/user-data"
    xorriso -as mkisofs -quiet -o "$DIR/seed.iso" -V cidata -J -r "$DIR/seed/user-data" "$DIR/seed/meta-data"
    boot
}

boot() {
    local fw=()
    # One hypervisor at a time: a VirtualBox guest on the same AMD host crashed (triple fault)
    # while this KVM guest ran beside it.
    if pgrep -x VBoxHeadless >/dev/null || pgrep -x VirtualBoxVM >/dev/null; then
        die "VirtualBox runs on this host: no KVM guest beside it (one hypervisor at a time)"
    fi
    if [[ $FIRMWARE == uefi ]]; then
        [[ -s $DIR/OVMF_VARS.fd ]] || cp "$OVMF_VARS" "$DIR/OVMF_VARS.fd"
        fw=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" -drive "if=pflash,format=raw,file=$DIR/OVMF_VARS.fd")
    fi
    say "booting ($FIRMWARE, ${MEM} MiB, $CPUS CPUs, SSH on 127.0.0.1:$PORT)"
    qemu-system-x86_64 -name kz-5a -machine q35,accel=kvm -cpu host -smp "$CPUS" -m "$MEM" \
        "${fw[@]}" \
        -drive "file=$DIR/disk.qcow2,if=virtio,format=qcow2" \
        -drive "file=$DIR/seed.iso,if=virtio,media=cdrom,readonly=on" \
        -netdev "user,id=n0,hostfwd=tcp:127.0.0.1:$PORT-:22" -device virtio-net-pci,netdev=n0 \
        -device virtio-vga -display none -serial "file:$DIR/serial.log" \
        -monitor "unix:$DIR/monitor.sock,server,nowait" \
        -daemonize -pidfile "$DIR/qemu.pid"
    wait_ssh
}

stop() {
    running || { say "not running"; return 0; }
    vssh sudo systemctl poweroff 2>/dev/null || true
    for _ in $(seq 1 30); do running || { say "stopped"; return 0; }; sleep 2; done
    kill "$(cat "$DIR/qemu.pid")" 2>/dev/null || true
    for _ in $(seq 1 10); do running || { say "stopped (SIGTERM)"; return 0; }; sleep 1; done
    kill -9 "$(cat "$DIR/qemu.pid")" 2>/dev/null || true
    say "stopped (SIGKILL)"
}

# screenshot <png>: the monitor's screendump (PPM), turned into a PNG with Python's standard library.
screenshot() {
    local out=${1:?screenshot needs a .png path}
    running || die "not running"
    python3 - "$DIR/monitor.sock" "$DIR/screen.ppm" "$out" <<'PYEOF'
import socket, sys, time, zlib, struct
sock, ppm, png = sys.argv[1:4]
s = socket.socket(socket.AF_UNIX); s.connect(sock); time.sleep(0.3); s.recv(4096)
s.sendall(f"screendump {ppm}\n".encode()); time.sleep(1.5); s.close()
data = open(ppm, "rb").read()
magic, dims, maxval, raw = data.split(b"\n", 3)
w, h = map(int, dims.split())
rows = b"".join(b"\x00" + raw[y * w * 3:(y + 1) * w * 3] for y in range(h))
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
open(png, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                      + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))
print(f"{png}: {w}x{h}")
PYEOF
}

case ${1:-} in
    create) create ;;
    ssh) shift; vssh_in "$@" ;;
    push)
        [[ -s ${2:-} ]] || die "push needs a git bundle"
        scp -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "$DIR/key" -P "$PORT" \
            "$2" "$ACCOUNT@127.0.0.1:/tmp/kaizian.bundle"
        vssh 'command -v git >/dev/null || { sudo apt-get update -qq && sudo apt-get install -y -qq git >/dev/null; }
              rm -rf ~/kaizian && git clone -q /tmp/kaizian.bundle ~/kaizian && git -C ~/kaizian log --oneline -1'
        ;;
    reboot) vssh sudo systemctl reboot || true; sleep 10; wait_ssh ;;
    stop) stop ;;
    start) running && die "already running"; boot ;;
    screenshot) shift; screenshot "$@" ;;
    destroy) stop; rm -rf "$DIR"; say "deleted $DIR" ;;
    *) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
