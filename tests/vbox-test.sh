#!/usr/bin/env bash
# Install a Kaizian ISO in VirtualBox and drive the VM, headless, as an ordinary user
# (no sudo: VirtualBox runs its VMs as the user who starts them).
#
#   tests/vbox-test.sh install out/kaizian-YYYYMMDD.iso   new VM, install with the test answers,
#                                                         power off and take the ISO out
#   tests/vbox-test.sh reset                back to the fresh install (snapshot "fresh-install")
#   tests/vbox-test.sh boot                 start the installed VM
#   tests/vbox-test.sh unlock               type the disk password at Plymouth (and Enter)
#   tests/vbox-test.sh shot <name>          screenshot to $WORK/shots/<name>.png
#   tests/vbox-test.sh type <text>          type text;   key enter|esc|tab|ctrl-alt-f2|...
#   tests/vbox-test.sh stop                 power off;   destroy   remove the VM and its disk
#
# The VM lives where VirtualBox keeps its own, ~/VirtualBox VMs/kaizian-vbox, and stays
# registered, so the VirtualBox window of the same user always lists the latest one (Show
# opens the screen of a VM this started headless). Each install replaces it. The serial
# log and screenshots are kept beside it.
#
# The VM is what VirtualBox gives a new "Debian (64-bit)" machine: VMSVGA graphics without
# 3D acceleration, a SATA disk, NAT networking (the host's localhost reachable as 10.0.2.2). EFI, 4 GiB, 4 CPUs (VBOX_MEM, VBOX_CPUS).
# VBOX_FIRMWARE=bios tries legacy boot instead. Answers are the VM test's: user "tester",
# password "kaizian".
set -Eeuo pipefail

VM=${VBOX_VM:-kaizian-vbox}
BASE=${VBOX_BASE:-$HOME/VirtualBox VMs}
WORK=$BASE/$VM
PASS=kaizian
SERIAL=$WORK/serial.log
mkdir -p "$WORK/shots"

vbox() { VBoxManage "$@"; }
running() { vbox list runningvms | grep -qF "\"$VM\""; }
shot() { vbox controlvm "$VM" screenshotpng "$WORK/shots/$1.png" >/dev/null && echo "  shot $1"; }

# Scancodes (set 1) for the keys the installer and a console need.
declare -A KEYS=(
    [enter]="1c 9c" [esc]="01 81" [tab]="0f 8f" [backspace]="0e 8e" [up]="e0 48 e0 c8" [down]="e0 50 e0 d0"
    [ctrl-alt-f1]="1d 38 3b bb b8 9d" [ctrl-alt-f2]="1d 38 3c bc b8 9d" [ctrl-alt-f3]="1d 38 3d bd b8 9d"
)
key() { local k; for k; do vbox controlvm "$VM" keyboardputscancode ${KEYS[$k]:?no key named $k}; sleep 0.3; done; }
typetext() { vbox controlvm "$VM" keyboardputstring "$1"; sleep 0.5; }

# wait_for <text> [seconds]: until <text> shows on the serial console past the last match.
OFF=0
wait_for() {
    local text=$1 limit=${2:-300} t pos
    for ((t = 0; t < limit; t += 2)); do
        pos=$(grep -a -b -o -F -- "$text" < <(tail -c +$((OFF + 1)) "$SERIAL" 2>/dev/null) | head -n1 | cut -d: -f1) || true
        if [[ $pos =~ ^[0-9]+$ ]]; then OFF=$((OFF + pos + ${#text})); sleep 0.5; return 0; fi
        sleep 2
    done
    shot stuck; echo "timed out waiting for: $text" >&2; return 1
}

poweroff() {
    running || return 0
    vbox controlvm "$VM" poweroff >/dev/null 2>&1 || true
    for ((t = 0; t < 30; t++)); do running || return 0; sleep 1; done
}

destroy() {
    poweroff
    vbox unregistervm "$VM" --delete >/dev/null 2>&1 || true
    rm -rf "$WORK"
}

install() {
    local iso=${1:?install needs the ISO}
    iso=$(realpath "$iso")
    destroy
    vbox createvm --name "$VM" --ostype Debian_64 --basefolder "$BASE" --register >/dev/null
    mkdir -p "$WORK/shots"
    vbox modifyvm "$VM" --firmware "${VBOX_FIRMWARE:-efi}" --memory "${VBOX_MEM:-4096}" --cpus "${VBOX_CPUS:-4}" \
        --graphicscontroller vmsvga --vram 128 --accelerate-3d off --audio-enabled off \
        --nic1 nat --nat-localhostreachable1 on --uart1 0x3F8 4 --uart-mode1 file "$SERIAL" --boot1 disk --boot2 dvd
    vbox storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 2
    vbox createmedium disk --filename "$WORK/disk.vdi" --size 40960 >/dev/null
    vbox storageattach "$VM" --storagectl SATA --port 0 --type hdd --medium "$WORK/disk.vdi"
    vbox storageattach "$VM" --storagectl SATA --port 1 --type dvddrive --medium "$iso"
    vbox startvm "$VM" --type headless >/dev/null
    echo "Booting the ISO..."
    sleep 10; shot 00-grub
    wait_for "Keyboard layout" 300; sleep 1; shot 01-installer
    key enter
    wait_for "Username:";               typetext tester; key enter
    wait_for "Password (also unlocks";  typetext "$PASS"; key enter
    wait_for "Repeat it:";              typetext "$PASS"; key enter
    wait_for "Full name";               key enter
    wait_for "Email address";           typetext tester@example.invalid; key enter
    wait_for "Hostname";                key enter
    wait_for "Timezone:";               sleep 1; typetext chicago; sleep 1; key enter
    wait_for "Install to which disk";   sleep 1; key enter
    wait_for "Type YES";                shot 02-confirm; typetext YES; key enter
    echo "Installing (up to 30 minutes)..."
    for ((t = 0; t < 1800; t += 5)); do
        grep -aqE ' Installed( in|\.)' "$SERIAL" 2>/dev/null && break
        grep -aq 'KAIZIAN-INSTALL-FAILED' "$SERIAL" 2>/dev/null && { shot 03-failed; echo "install failed: $SERIAL" >&2; return 1; }
        running || { echo "the VM stopped during the install" >&2; return 1; }
        sleep 5
    done
    grep -aqE ' Installed( in|\.)' "$SERIAL" || { shot 03-timeout; echo "install timed out" >&2; return 1; }
    sleep 3; shot 03-installed
    poweroff
    vbox storageattach "$VM" --storagectl SATA --port 1 --type dvddrive --medium emptydrive
    vbox snapshot "$VM" take fresh-install --description "Fresh install of ${iso##*/}, never booted" >/dev/null
    echo "Installed (snapshot fresh-install). Next: $0 boot"
}

case ${1:-} in
    install) install "${2:-}" ;;
    reset) poweroff; vbox snapshot "$VM" restore fresh-install >/dev/null && echo "back to the fresh install" ;;
    boot) vbox startvm "$VM" --type headless >/dev/null && echo "started $VM" ;;
    unlock) typetext "$PASS"; key enter ;;
    shot) shot "${2:?shot needs a name}" ;;
    type) typetext "${2:?type needs text}" ;;
    key) shift; key "$@" ;;
    stop) poweroff ;;
    destroy) destroy ;;
    *) sed -n '2,16p' "$0" >&2; exit 2 ;;
esac
