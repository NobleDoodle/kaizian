#!/usr/bin/env bash
# End-to-end test of install.sh without a live ISO:
#   1. install into a qcow2 disk attached through qemu-nbd (TEST_HOST=1)
#   2. boot that disk under QEMU + OVMF, type the disk password at Plymouth
#      through the QEMU monitor, and save screenshots of each stage.
#
# Run as root on a Debian/Ubuntu machine with KVM and enough free memory for a
# 4 GiB VM. NEVER on a machine whose own root is /dev/mapper/kaizian-test.
#
#   sudo tests/vm-test.sh [workdir]        default workdir: /var/tmp/kaizian-test
#   sudo tests/vm-test.sh --boot-only [workdir]
#   sudo tests/vm-test.sh --iso out/kaizian-YYYYMMDD.iso [workdir]
#   sudo tests/vm-test.sh --look out/kaizian-YYYYMMDD.iso [workdir]
#        the installer's look only: GRUB menu and every question screen (plus one
#        error), stopping at "Type YES" without installing anything.
#        boots the ISO on a blank disk, types the answers through the QEMU
#        monitor, waits for the install (serial console), then boots the disk.
#
# Answers are fixed test values; the password is "kaizian".
set -Eeuo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BOOT_ONLY=no ISO=""
[[ ${1:-} == --boot-only ]] && { BOOT_ONLY=yes; shift; }
LOOK=no
if [[ ${1:-} == --iso ]]; then ISO=$(realpath "$2"); shift 2; fi
if [[ ${1:-} == --look ]]; then ISO=$(realpath "$2"); LOOK=yes; shift 2; fi
WORK=${1:-/var/tmp/kaizian-test}
DISK_IMG=$WORK/disk.qcow2
NBD=${NBD:-/dev/nbd0}
VM_MEM=${VM_MEM:-4096}
PASS=kaizian

[[ $EUID -eq 0 ]] || exec sudo -E "$0" "$@"
mkdir -p "$WORK/shots"
rm -f "$WORK"/shots/*.ppm   # never mistake an older run's screenshot for this one

need() { command -v "$1" >/dev/null || { echo "missing: $1 (apt install $2)" >&2; exit 1; }; }
need qemu-system-x86_64 qemu-system-x86
need qemu-nbd qemu-utils
first_file() { local f; for f in "$@"; do [[ -f $f ]] && { echo "$f"; return 0; }; done; return 0; }
OVMF_CODE=$(first_file /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/edk2/x64/OVMF_CODE.4m.fd)
OVMF_VARS=$(first_file /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd /usr/share/edk2/x64/OVMF_VARS.4m.fd)
[[ -n $OVMF_CODE && -n $OVMF_VARS ]] || { echo "missing OVMF (apt install ovmf)" >&2; exit 1; }

need socat socat
MON=$WORK/monitor.sock
mon() { printf '%s\n' "$1" | socat - "UNIX-CONNECT:$MON" >/dev/null; }
shot() { mon "screendump $WORK/shots/$1.ppm"; echo "  screenshot $1"; }
# type <text>: one sendkey per character (lowercase, digits, a few symbols, uppercase via shift)
type_text() {
    local t=$1 c i
    for ((i = 0; i < ${#t}; i++)); do
        c=${t:i:1}
        case $c in
            [a-z0-9]) mon "sendkey $c" ;;
            [A-Z])    mon "sendkey shift-${c,,}" ;;
            ' ') mon "sendkey spc" ;;   '-') mon "sendkey minus" ;;  '_') mon "sendkey shift-minus" ;;
            '.') mon "sendkey dot" ;;   '/') mon "sendkey slash" ;;  '@') mon "sendkey shift-2" ;;
            *) echo "type_text: no key for '$c'" >&2; return 1 ;;
        esac
        sleep 0.08
    done
}
enter() { mon "sendkey ret"; sleep "${1:-2}"; }
# wait_monitor: QEMU creates the monitor socket a moment after it starts
wait_monitor() {
    local t
    for ((t = 0; t < 60; t++)); do [[ -S $MON ]] && return 0; sleep 0.5; done
    echo "QEMU monitor socket never appeared ($MON)" >&2; exit 1
}

# ---- 1a. install from the ISO -------------------------------------------------------------
if [[ -n $ISO ]]; then
    rm -f "$DISK_IMG" "$MON" "$WORK/serial-iso.log"
    qemu-img create -f qcow2 "$DISK_IMG" 40G >/dev/null
    cp "$OVMF_VARS" "$WORK/vars.fd"
    qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp 4 -m "$VM_MEM" \
        -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
        -drive if=pflash,format=raw,file="$WORK/vars.fd" \
        -drive file="$DISK_IMG",if=virtio,format=qcow2 \
        -drive file="$ISO",media=cdrom,readonly=on \
        -device virtio-vga -display none -nic none \
        -serial file:"$WORK/serial-iso.log" \
        -monitor unix:"$MON",server,nowait &
    QEMU_PID=$!
    trap 'kill $QEMU_PID 2>/dev/null || true' EXIT
    wait_monitor
    SERIAL=$WORK/serial-iso.log; OFF=0
    # wait_for <text> [seconds]: until <text> appears in the serial log after the last
    # match, then move past it. The live installer copies its prompts to the serial console.
    wait_for() {
        local text=$1 limit=${2:-300} t pos
        for ((t = 0; t < limit; t += 2)); do
            # -m1 limits lines, not matches: a prompt can appear twice on one line, so keep the first.
            pos=$(grep -a -b -o -F -- "$text" < <(tail -c +$((OFF + 1)) "$SERIAL" 2>/dev/null) | head -n1 | cut -d: -f1) || true
            if [[ $pos =~ ^[0-9]+$ ]]; then OFF=$((OFF + pos + ${#text})); sleep 0.5; return 0; fi
            sleep 2
        done
        shot "00-iso-stuck"; echo "timed out waiting for: $text" >&2; exit 1
    }
    # The ISO's GRUB menu starts "Install Kaizian" by itself after 5 seconds; no keys needed.
    echo "Booting the ISO..."
    sleep 5; shot 00-grub-menu; sleep 3; shot 00-grub-menu-later
    wait_for "Keyboard layout" 300; sleep 1; shot 00-iso-first-question
    if [[ $LOOK == yes ]]; then
        shot 10-keyboard
        type_text ger; sleep 1; shot 10-keyboard-search
        mon "sendkey esc"; sleep 1                  # clear the search: English (US) is selected again
    fi
    enter 1                                         # keyboard: English (US)
    if [[ $LOOK == yes ]]; then
        wait_for "Username:";            type_text Bad; enter 1
        wait_for "lowercase letters";    shot 11-username-error
    fi
    wait_for "Username:";                type_text tester
    [[ $LOOK == yes ]] && shot 12-username
    enter 1
    wait_for "Password (also unlocks";   type_text "$PASS"; enter 1
    wait_for "Repeat it:";               type_text "$PASS"
    [[ $LOOK == yes ]] && shot 13-password
    enter 1
    wait_for "Full name";                enter 1
    wait_for "Email address";            type_text tester@example.invalid
    [[ $LOOK == yes ]] && shot 14-about-you
    enter 1
    wait_for "Hostname"
    [[ $LOOK == yes ]] && shot 15-hostname
    enter 1
    wait_for "Timezone:";                sleep 1; type_text chicago; sleep 1
    [[ $LOOK == yes ]] && shot 16-timezone
    enter 1                                         # the only match: America/Chicago
    wait_for "Install to which disk";    sleep 1
    [[ $LOOK == yes ]] && shot 17-disk
    enter 1                                         # the first (only) disk
    wait_for "Type YES";                 shot 00-iso-confirm
    if [[ $LOOK == yes ]]; then
        type_text YES; shot 18-confirm      # typed, never submitted: nothing is installed
        echo "Look test done: screenshots in $WORK/shots"
        exit 0
    fi
    type_text YES; enter 1
    echo "Installing (up to 20 minutes)..."
    for ((t = 0; t < 1200; t += 2)); do
        grep -aqE ' Installed( in|\.)' "$SERIAL" 2>/dev/null && break
        grep -aq 'KAIZIAN-INSTALL-FAILED' "$SERIAL" 2>/dev/null && { shot 00-iso-failed; echo "install failed, see $WORK/serial-iso.log" >&2; exit 1; }
        ((t == 10)) && shot 00-iso-installing
        ((t == 40)) && shot 00-iso-installing-later
        sleep 2
    done
    grep -aqE ' Installed( in|\.)' "$SERIAL" || { shot 00-iso-timeout; echo "install timed out" >&2; exit 1; }
    sleep 3; shot 00-iso-done
    enter                                   # "Reboot now?" -> y (default); then stop the VM ourselves
    sleep 5; kill "$QEMU_PID" 2>/dev/null || true; wait "$QEMU_PID" 2>/dev/null || true
    trap - EXIT
    BOOT_ONLY=yes
fi

# ---- 1b. install through qemu-nbd (never after an ISO run, even one that broke) -----------
if [[ -z $ISO && $BOOT_ONLY == no ]]; then
    rm -f "$DISK_IMG"
    qemu-img create -f qcow2 "$DISK_IMG" 40G >/dev/null
    modprobe nbd max_part=8
    qemu-nbd --disconnect "$NBD" >/dev/null 2>&1 || true
    qemu-nbd --connect="$NBD" "$DISK_IMG"
    trap 'qemu-nbd --disconnect "$NBD" >/dev/null 2>&1 || true' EXIT
    udevadm settle

    TEST_HOST=1 ASSUME_YES=1 DISK=$NBD MAPPER=kaizian-test TARGET=$WORK/target \
    ROOTFS_IMAGE=${ROOTFS_IMAGE:-$HERE/out/rootfs.squashfs} \
    USERNAME=tester USERPASS=$PASS FULL_NAME="Test Owner" EMAIL=tester@example.invalid \
    TARGET_HOSTNAME=kaizian-vm TIMEZONE=America/Chicago KB_LAYOUT=us \
        unshare --mount --propagation private "$HERE/install.sh" 2>&1 | tee "$WORK/install.log"
    # (private mount namespace: the target's mounts must never propagate into
    #  system services' namespaces, where PrivateTmp would hide them from cleanup)
    [[ ${PIPESTATUS[0]} -eq 0 ]] || { echo "install.sh failed, see $WORK/install.log" >&2; exit 1; }

    qemu-nbd --disconnect "$NBD"; trap - EXIT
fi

# ---- 2. boot -----------------------------------------------------------------------------
[[ -n $ISO ]] || cp "$OVMF_VARS" "$WORK/vars.fd"   # after an ISO install, keep its NVRAM entry
rm -f "$MON"
qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp 4 -m "$VM_MEM" \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
    -drive if=pflash,format=raw,file="$WORK/vars.fd" \
    -drive file="$DISK_IMG",if=virtio,format=qcow2 \
    -device virtio-vga -display none \
    -nic user,model=virtio-net-pci \
    -serial file:"$WORK/serial.log" \
    -monitor unix:"$MON",server,nowait &
QEMU_PID=$!
trap 'kill $QEMU_PID 2>/dev/null || true' EXIT
wait_monitor

echo "Waiting for the Plymouth password prompt..."
# Boot time varies with the initramfs and the host's load: type only once the Kaizian
# splash is up (its background color in the corner), then give the prompt a moment.
splash_up() {   # splash_up <ppm>: corner pixel is the splash background (#150a1a, +-6)
    python3 - "$1" <<'PY'
import sys
d = open(sys.argv[1], "rb").read()
parts, pos = [], 0
while len(parts) < 4:                      # P6 header: magic, width, height, maxval
    while d[pos:pos+1].isspace(): pos += 1
    if d[pos:pos+1] == b"#":
        pos = d.index(b"\n", pos) + 1; continue
    end = pos
    while not d[end:end+1].isspace(): end += 1
    parts.append(d[pos:end]); pos = end
pos += 1
w = int(parts[1]); off = pos + (10 * w + 10) * 3
r, g, b = d[off], d[off + 1], d[off + 2]
sys.exit(0 if abs(r - 21) <= 6 and abs(g - 10) <= 6 and abs(b - 26) <= 6 else 1)
PY
}
for ((t = 0; t < 180; t += 3)); do
    mon "screendump $WORK/shots/.probe.ppm"; sleep 1
    [[ -s $WORK/shots/.probe.ppm ]] && splash_up "$WORK/shots/.probe.ppm" && break
    sleep 2
done
echo "  splash after ~${t}s"
sleep 4; shot 01-unlock-prompt
type_text "$PASS"; mon "sendkey ret"
# The handoff from the splash to the desktop, a frame about every half second: nothing of the
# text console may show in between (contact sheet: shots/handoff.png).
for ((i = 0; i < 70; i++)); do
    mon "screendump $WORK/shots/h-$(printf %03d "$i").ppm"; sleep 0.5
    ((i == 8)) && shot 02-after-unlock
done
if command -v magick >/dev/null; then
    magick montage "$WORK"/shots/h-*.ppm -tile 10x -geometry 320x200+2+2 -background '#444' "$WORK/shots/handoff.png" 2>/dev/null &&
        echo "  screenshot handoff (contact sheet)"
fi
sleep 5; shot 03-session
# The idle screensaver needs minutes of quiet: only checked when asked (VM_LONG=1).
if [[ ${VM_LONG:-0} == 1 ]]; then
    sleep 20; shot 04-session-later
    sleep 60; shot 05-session-2min
    sleep 60; shot 06-session-3min
fi

echo "Screenshots: $WORK/shots (PPM; convert with: magick X.ppm X.png)"
echo "Serial log:  $WORK/serial.log"
