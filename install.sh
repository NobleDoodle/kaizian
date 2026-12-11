#!/usr/bin/env bash
# Kaizian installer, started by the Kaizian ISO. It installs
# offline: the whole system was built when the ISO was (image/build.sh) and is
# unpacked onto the disk; only per-machine steps run here (chroot/machine.sh).
# From another live system: ROOTFS_IMAGE=/path/rootfs.squashfs sudo ./install.sh
#
# Asks for keyboard, account, password, name, email, hostname, timezone and
# disk, then installs without further questions. The password is also the disk
# encryption passphrase; after unlocking the disk at boot the owner is signed
# in without a second prompt.
#
# Unattended (VM tests): every answer can come from the environment, e.g.
#   DISK=/dev/vda USERNAME=test USERPASS=test FULL_NAME=Test EMAIL=t@example.invalid \
#   TARGET_HOSTNAME=kaizian TIMEZONE=UTC KB_LAYOUT=us ASSUME_YES=1 ./install.sh
#
# Partitioning and boot layout follow KiziCat/debian_gaming.
set -Eeuo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=lib/hardware.sh
source "$SCRIPT_DIR/lib/hardware.sh"

ROOTFS_IMAGE=${ROOTFS_IMAGE:-/run/live/medium/kaizian/rootfs.squashfs}
TARGET=${TARGET:-/target}
ESP_SIZE_MIB=${ESP_SIZE_MIB:-3072}        # kernels + one kernel copy per snapshot (Limine reads FAT only)
MAPPER=${MAPPER:-root}                    # /dev/mapper/root
BTRFS_OPTS="noatime,compress=zstd:1"
LOCALE=${LOCALE:-en_US.UTF-8}

[[ $EUID -eq 0 ]] || exec sudo -E "$0" "$@"

# Started by the ISO launcher with the screen to ourselves (KAIZIAN_QUIET=1, its own output
# goes to the log and serial port only): the questions show on screen and go to the log;
# the install itself goes to the log only, while the screen shows the wordmark filling.
QUIET=0 INSTALL_LOG=/var/log/kaizian-install.log STARTED=0
if [[ -n ${KAIZIAN_QUIET:-} ]] && ((UI)); then
    QUIET=1
    exec 4>&1
    exec 1> >(tee /dev/tty >&4) 2>&1
    die() {
        echo "${C_RED}[x]${C_RST} $*" >&2
        if ((STARTED)); then ui_fail "$*" "$INSTALL_LOG"; else ui_fail "$*"; fi
        exit 1
    }
fi
# prog PCT NEXT "status": the install screen's progress (nothing without it).
prog() { if ((QUIET)); then ui_install_step "$@"; fi; return 0; }

cleanup() {
    set +e
    # Daemons started inside the chroot (gpg-agent from apt, dbus from the desktop's user
    # steps...) keep the new system busy: stop them so it unmounts and closes cleanly.
    local pid root left
    for sig in TERM KILL; do
        left=0
        for pid in /proc/[0-9]*; do
            root=$(readlink "$pid/root" 2>/dev/null) || continue
            [[ $root == "$TARGET" || $root == "$TARGET"/* ]] || continue
            [[ $sig == TERM ]] && echo "stopping $(cat "$pid/comm" 2>/dev/null) (${pid#/proc/}), still running in the new system"
            kill -s "$sig" "${pid#/proc/}" 2>/dev/null && left=1
        done
        ((left)) || break
        sleep 2
    done
    if mountpoint -q "$TARGET"; then
        if ! umount -R "$TARGET" 2>/dev/null; then
            # Say what still holds it before falling back to a lazy unmount.
            echo "the new system is still busy; still mounted under $TARGET:"
            findmnt -R -n -o TARGET "$TARGET" 2>/dev/null | sed 's/^/  /'
            echo "open by:"
            fuser -vm "$TARGET" 2>&1 | sed 's/^/  /' | head -20
            umount -R -l "$TARGET" 2>/dev/null
        fi
    fi
    mountpoint -q /mnt/btrfs-top && umount /mnt/btrfs-top
    if [[ -e /dev/mapper/$MAPPER && ${OPENED_LUKS:-} == yes ]]; then
        # Right after an unmount the kernel may still hold the device for a moment.
        local try
        for try in 1 2 3 4 5 6 7 8 9 10; do
            sync; udevadm settle 2>/dev/null
            cryptsetup close "$MAPPER" 2>/dev/null && break
            sleep 1
        done
        [[ -e /dev/mapper/$MAPPER ]] && echo "The encrypted disk is still open; it closes when this computer restarts."
    fi
    return 0   # never non-zero: the ERR trap would turn a clean exit into a failure
}
trap cleanup EXIT
trap 'die "Install failed near line $LINENO (see above). Re-running wipes the disk again, which is safe."' ERR

part_of() { [[ $1 =~ [0-9]$ ]] && echo "${1}p$2" || echo "${1}$2"; }

# --------------------------------------------------------------------------------------
# 0. Checks + tools on the live system
# --------------------------------------------------------------------------------------
# TEST_HOST=1 (tests/vm-test.sh): installing into a VM disk from another machine; skips the UEFI
# check and never writes that machine's firmware boot menu.
if [[ -z ${TEST_HOST:-} ]]; then
    [[ -d /sys/firmware/efi ]] || die "Booted in legacy BIOS mode. Boot the live ISO in UEFI mode."
fi
[[ -r $ROOTFS_IMAGE ]] || die "No system image at $ROOTFS_IMAGE (set ROOTFS_IMAGE, or boot the Kaizian ISO)."
for t in unsquashfs sgdisk partprobe cryptsetup mkfs.btrfs mkfs.vfat efibootmgr lspci openssl; do
    command -v "$t" >/dev/null || die "$t is missing on this live system"
done

detect_hardware
print_hardware

# --------------------------------------------------------------------------------------
# 1. Questions — few, in a fixed order
# --------------------------------------------------------------------------------------
find_live_disk() {
    local mnt src parent
    for mnt in /run/live/medium /usr/lib/live/mount/medium /lib/live/mount/medium; do
        src=$(findmnt -no SOURCE "$mnt" 2>/dev/null) || continue
        src=${src%%[*}
        [[ -b $src ]] || continue
        parent=$(lsblk -ndo PKNAME "$src" 2>/dev/null | head -n1) || true
        if [[ -n $parent ]]; then echo "/dev/$parent"; else echo "$src"; fi
        return 0
    done
    return 0
}
LIVE_DISK=$(find_live_disk) || LIVE_DISK=""

KB_VARIANT=${KB_VARIANT:-}
if [[ -z ${KB_LAYOUT:-} ]]; then
    ui_screen 1 "Keyboard" "The layout for the disk password and the desktop."
    pick_keyboard
    # Type the rest of the answers (the password!) in that layout already.
    if [[ -z ${TEST_HOST:-} && -w /etc/default/keyboard ]] && command -v setupcon >/dev/null; then
        sed -i -e "s/^XKBLAYOUT=.*/XKBLAYOUT=\"$KB_LAYOUT\"/" -e "s/^XKBVARIANT=.*/XKBVARIANT=\"$KB_VARIANT\"/" /etc/default/keyboard
        setupcon -k --force </dev/tty >/dev/null 2>&1 || true
    fi
fi
# A wrong value from the environment stops the install; a wrong typed answer is asked again.
if [[ -n ${USERNAME:-} ]]; then
    [[ $USERNAME =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "USERNAME: lowercase letters, digits, _ and - only."
else
    ui_screen 2 "Your account" "Lowercase letters, digits, - and _."
    until [[ ${USERNAME:-} =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; do
        [[ -n ${USERNAME+x} ]] && warn "Username: lowercase letters, digits, _ and - only."
        ask_into USERNAME "Username"
    done
fi
if [[ -z ${USERPASS:-} ]]; then
    ui_screen 3 "Password" "It unlocks the disk at boot and signs you in."
    prompt_secret USERPASS "Password (also unlocks the disk)"
fi
if [[ -z ${FULL_NAME:-} || ! -v EMAIL ]]; then
    ui_screen 4 "About you" "Used for your git commits. Email is optional."
    ((UI)) && ui_box 2
    prompt_var FULL_NAME "Full name" "$USERNAME"
    [[ -v EMAIL ]] || ask_into EMAIL "Email address"
fi
if [[ -n ${TARGET_HOSTNAME:-} ]]; then
    [[ $TARGET_HOSTNAME =~ ^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$ ]] || die "TARGET_HOSTNAME: letters, digits and - only."
else
    ui_screen 5 "Computer name" "How this machine shows up on your network."
    until [[ ${TARGET_HOSTNAME:-} =~ ^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$ ]]; do
        [[ -n ${TARGET_HOSTNAME+x} ]] && warn "Hostname: letters, digits and - only."
        ask_into TARGET_HOSTNAME "Hostname" "kaizian"
    done
fi
if [[ -n ${TIMEZONE:-} ]]; then
    [[ -e /usr/share/zoneinfo/$TIMEZONE ]] || die "Unknown timezone $TIMEZONE"
else
    ui_screen 6 "Timezone" "Search for your city or region."
    pick_timezone "$(cat /etc/timezone 2>/dev/null || echo UTC)"
fi

if [[ -z ${DISK:-} ]]; then
    ui_screen 7 "Disk" "Kaizian takes the whole disk. It is erased and encrypted."
    pick_disk "$LIVE_DISK"
fi
[[ -b $DISK ]] || die "$DISK is not a block device"
[[ -z $LIVE_DISK || $DISK != "$LIVE_DISK" ]] || die "$DISK is the live medium"
[[ ! -e /dev/mapper/$MAPPER ]] || die "/dev/mapper/$MAPPER is already open on the live system"

if [[ -z ${ASSUME_YES:-} ]]; then
    disk_desc=$(lsblk -dno SIZE,MODEL "$DISK" 2>/dev/null | sed 's/  */ /g;s/^ //')
    if ((UI)); then
        ui_screen 8 "Ready to install"
        summary=("keyboard|$KB_LAYOUT${KB_VARIANT:+ ($KB_VARIANT)}" "account|$USERNAME ($FULL_NAME)" "email|${EMAIL:-none}"
                 "hostname|$TARGET_HOSTNAME" "timezone|$TIMEZONE" "disk|$DISK  $disk_desc")
        w=0; for kv in "${summary[@]}"; do v=${kv#*|}; ((${#v} > w)) && w=${#v}; done
        for kv in "${summary[@]}"; do
            ui_line "${U_DIM}$(printf '%-10s ' "${kv%%|*}")${U_TXT}$(printf '%-*s' "$w" "${kv#*|}")"
        done
        UI_ROW=$((UI_ROW + 1))
        ui_line "${U_ERR}Everything on $DISK will be erased."
    else
        echo
        info "Keyboard $KB_LAYOUT · user $USERNAME ($FULL_NAME${EMAIL:+ <$EMAIL>}) · host $TARGET_HOSTNAME · $TIMEZONE"
        warn "EVERYTHING ON $DISK WILL BE ERASED:"
        lsblk "$DISK"
    fi
    confirm=""
    ask_into confirm "Type YES to install"
    confirm=${confirm//[[:space:]]/}
    [[ ${confirm,,} == yes ]] || die "Stopped, nothing was changed."
fi
if ((QUIET)); then
    exec 1>&4 2>&4 4>&-   # from here on the screen is the install screen's alone
    sleep 0.2
    STARTED=1
    ui_install_start "Installing Kaizian"
else
    ui_done
fi
prog 1 4 "Preparing the disk"

# --------------------------------------------------------------------------------------
# 2. Partitions: ESP (/boot) + LUKS2 -> Btrfs
# --------------------------------------------------------------------------------------
log "Partitioning $DISK (${ESP_SIZE_MIB} MiB ESP + encrypted Btrfs)..."
for p in $(lsblk -lnpo NAME "$DISK" | tail -n +2); do swapoff "$p" 2>/dev/null || true; done
umount -R "$TARGET" 2>/dev/null || true
wipefs -af "$DISK" >/dev/null
sgdisk --zap-all "$DISK" >/dev/null
sgdisk -n "1:0:+${ESP_SIZE_MIB}MiB" -t 1:ef00 -c 1:ESP \
       -n "2:0:0"                   -t 2:8309 -c 2:kaizian-root "$DISK" >/dev/null
partprobe "$DISK"; udevadm settle; sleep 1
ESP_PART=$(part_of "$DISK" 1)
LUKS_PART=$(part_of "$DISK" 2)

prog 4 9 "Encrypting the disk"
log "Encrypting the root partition (LUKS2, argon2id)..."
# The key goes through stdin, never argv. No trailing newline: what is typed at boot must match exactly.
printf '%s' "$USERPASS" | cryptsetup luksFormat --batch-mode --type luks2 --pbkdf argon2id \
    --label kaizian-root --key-file=- "$LUKS_PART"
printf '%s' "$USERPASS" | cryptsetup open --key-file=- --allow-discards "$LUKS_PART" "$MAPPER"
OPENED_LUKS=yes
ROOT_DEV=/dev/mapper/$MAPPER

prog 9 11 "Creating filesystems"
log "Creating filesystems..."
mkfs.vfat -F32 -n ESP "$ESP_PART" >/dev/null
mkfs.btrfs -f -L kaizian "$ROOT_DEV" >/dev/null
LUKS_UUID=$(blkid -s UUID -o value "$LUKS_PART")
ROOT_UUID=$(blkid -s UUID -o value "$ROOT_DEV")
ESP_UUID=$(blkid -s UUID -o value "$ESP_PART")

# Subvolumes @ @home @log @pkg, plus @snapshots/@rescue for bootable snapper snapshots.
log "Creating subvolumes..."
mkdir -p /mnt/btrfs-top "$TARGET"
mount "$ROOT_DEV" /mnt/btrfs-top
for sv in @ @home @log @pkg @snapshots @rescue; do
    btrfs subvolume create "/mnt/btrfs-top/$sv" >/dev/null
done
umount /mnt/btrfs-top

mount -o "$BTRFS_OPTS,subvol=@" "$ROOT_DEV" "$TARGET"
mkdir -p "$TARGET"/{home,.snapshots,.rescue,var/log,var/cache/apt,boot}
mount -o "$BTRFS_OPTS,subvol=@home"      "$ROOT_DEV" "$TARGET/home"
mount -o "$BTRFS_OPTS,subvol=@snapshots" "$ROOT_DEV" "$TARGET/.snapshots"
mount -o "$BTRFS_OPTS,subvol=@rescue"    "$ROOT_DEV" "$TARGET/.rescue"
mount -o "$BTRFS_OPTS,subvol=@log"       "$ROOT_DEV" "$TARGET/var/log"
mount -o "$BTRFS_OPTS,subvol=@pkg"       "$ROOT_DEV" "$TARGET/var/cache/apt"
chmod 750 "$TARGET/.snapshots"

# --------------------------------------------------------------------------------------
# 3. The system: unpack the prebuilt image
# --------------------------------------------------------------------------------------
log "Copying Kaizian onto the disk..."
# /boot is the FAT ESP: unpack while it is still a plain directory, then move the kernels
# onto the ESP (FAT keeps no owners, modes or links, so they are copied as plain files).
prog 11 20 "Copying Kaizian onto the disk"
# -percentage (squashfs-tools 4.6) prints how far it is, one number a line: 11% -> 60%.
us_help=$(unsquashfs -help 2>&1 || true)   # captured: grep -q in a pipe trips pipefail
if [[ $us_help == *-percentage* ]]; then
    prog 11 58 "Copying Kaizian onto the disk"
    # (no -n here: it silences the percentages too; the summary lines after them are skipped)
    unsquashfs -percentage -f -d "$TARGET" "$ROOTFS_IMAGE" 2>/dev/null |
        while read -r p; do
            if [[ $p =~ ^[0-9]+$ ]]; then prog $((11 + p * 49 / 100)) 58 "Copying Kaizian onto the disk"; fi
        done
    [[ ${PIPESTATUS[0]} -eq 0 ]] || die "Could not unpack $ROOTFS_IMAGE (damaged medium?)"
else
    prog 11 58 "Copying Kaizian onto the disk"
    unsquashfs -q -f -n -d "$TARGET" "$ROOTFS_IMAGE" >/dev/null || die "Could not unpack $ROOTFS_IMAGE (damaged medium?)"
fi
mkdir -p /run/kaizian-boot && mv "$TARGET"/boot/* /run/kaizian-boot/ 2>/dev/null || true
mount -o umask=0077,noatime "$ESP_PART" "$TARGET/boot"
cp -rL --no-preserve=mode,ownership /run/kaizian-boot/. "$TARGET/boot/" && rm -rf /run/kaizian-boot
info "$(tr '\n' ' ' < "$TARGET/etc/kaizian/image")"

prog 60 62 "Writing this computer's settings"
log "Writing fstab, crypttab, hostname..."
# No subvol= on "/": the kernel command line (rootflags=subvol=...) picks the root, so the same
# fstab boots the normal entries and the snapshot entries.
cat > "$TARGET/etc/fstab" <<EOF
# <device>         <mountpoint>     <type> <options>
UUID=$ROOT_UUID  /                btrfs  $BTRFS_OPTS 0 0
UUID=$ROOT_UUID  /home            btrfs  $BTRFS_OPTS,subvol=@home 0 0
UUID=$ROOT_UUID  /.snapshots      btrfs  $BTRFS_OPTS,subvol=@snapshots 0 0
UUID=$ROOT_UUID  /.rescue         btrfs  $BTRFS_OPTS,subvol=@rescue 0 0
UUID=$ROOT_UUID  /var/log         btrfs  $BTRFS_OPTS,subvol=@log 0 0
UUID=$ROOT_UUID  /var/cache/apt   btrfs  $BTRFS_OPTS,subvol=@pkg 0 0
UUID=$ESP_UUID   /boot            vfat   umask=0077,noatime 0 2
EOF
# initramfs-tools' cryptroot hook copies this into the initramfs; Plymouth asks for the passphrase.
cat > "$TARGET/etc/crypttab" <<EOF
# <name> <device>          <key> <options>
$MAPPER  UUID=$LUKS_UUID  none   luks,discard,initramfs
EOF
echo "$TARGET_HOSTNAME" > "$TARGET/etc/hostname"
cat > "$TARGET/etc/hosts" <<EOF
127.0.0.1 localhost
127.0.1.1 $TARGET_HOSTNAME
::1       localhost ip6-localhost ip6-loopback
EOF

# --------------------------------------------------------------------------------------
# 4. Chroot stage
# --------------------------------------------------------------------------------------
log "Preparing the chroot..."
mkdir -p "$TARGET/opt/kaizian-installer"
tar -C "$SCRIPT_DIR" --exclude=.git --exclude=tests --exclude=extras-bin --exclude=extras-debs -cf - . | tar -C "$TARGET/opt/kaizian-installer" -xf -

USER_HASH=$(printf '%s' "$USERPASS" | openssl passwd -6 -stdin)
unset USERPASS
ESP_PARTNUM=1
TEST_HOST=${TEST_HOST:-}
umask 077
for v in TARGET_HOSTNAME USERNAME USER_HASH FULL_NAME EMAIL TIMEZONE LOCALE KB_LAYOUT KB_VARIANT \
         MAPPER LUKS_UUID ROOT_UUID ESP_UUID DISK ESP_PARTNUM TEST_HOST \
         HW_CPU_VENDOR HW_GPU_AMD HW_GPU_INTEL HW_GPU_NVIDIA HW_VM; do
    printf '%s=%q\n' "$v" "${!v}"
done > "$TARGET/etc/kaizian-install.env"
umask 022

mount --rbind /dev "$TARGET/dev"; mount --make-rslave "$TARGET/dev"
mount -t proc proc "$TARGET/proc"
mount --rbind /sys "$TARGET/sys"; mount --make-rslave "$TARGET/sys"
mount -t tmpfs tmpfs "$TARGET/run"

log "Setting up this machine (account, drivers, boot)..."
prog 62 66 "Setting up your account"
# Each step machine.sh announces ("[+] ...") moves the screen's progress on.
steps=0
chroot "$TARGET" /usr/bin/env -i HOME=/root TERM="${TERM:-linux}" \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    /opt/kaizian-installer/chroot/machine.sh 2>&1 |
    while IFS= read -r line; do
        printf '%s\n' "$line"
        if [[ $line == *'[+]'* ]]; then
            steps=$((steps + 1)); t=$((62 + steps * 3)); ((t > 94)) && t=94
            msg=$(printf '%s' "${line#*\[+\]}" | sed -E 's/\x1b\[[0-9;]*m//g; s/^ +//; s/\.\.\.$//')
            prog "$t" $((t + 3)) "$msg"
        fi
    done
[[ ${PIPESTATUS[0]} -eq 0 ]] || die "Setting up this machine failed"
prog 96 99 "Finishing"

# --------------------------------------------------------------------------------------
# 5. Finish
# --------------------------------------------------------------------------------------
rm -rf "$TARGET/opt/kaizian-installer" "$TARGET/etc/kaizian-install.env"
# Keep the installer's log on the new system (the live session forgets it at reboot).
# The installed copy keeps the hardware line and the install steps, without the
# installer screens and terminal escape codes.
if [[ -f /var/log/kaizian-install.log ]]; then
    sed -E 's/\x1b\][Pp][0-9A-Fa-f]{7}//g; s/\x1b\[[0-9;?]*[A-Za-z]//g; s/\x1b[()][A-Za-z0-9]//g; s/\r//g' /var/log/kaizian-install.log |
        awk 'NR > 1 && !on && /\[\+\] Partitioning / { sub(/^.*\[\+\] Partitioning /, "[+] Partitioning "); on = 1 } NR == 1 || on' |
        install -m 0600 /dev/stdin "$TARGET/var/log/kaizian-install.log"
fi
# Factory Restore's copies (files/kaizian-factory-restore): the system and home exactly as
# installed, read-only and outside snapper, whose cleanup could drop its own "Fresh install",
# with the kernel they boot on. Taken last, when nothing more is written to either.
log "Keeping a copy of the fresh install for Factory Restore..."
mkdir -p "$TARGET/var/lib/kaizian" && : > "$TARGET/var/lib/kaizian/factory-restore"
mkdir -p "$TARGET/boot/factory"
cp "$TARGET"/boot/vmlinuz-* "$TARGET"/boot/initrd.img-* "$TARGET/boot/factory/"
sync
mount "$ROOT_DEV" /mnt/btrfs-top
btrfs subvolume snapshot -r /mnt/btrfs-top/@ /mnt/btrfs-top/@factory-root >/dev/null
btrfs subvolume snapshot -r /mnt/btrfs-top/@home /mnt/btrfs-top/@factory-home >/dev/null
umount /mnt/btrfs-top
sync
log "Installed in $(( SECONDS / 60 )) min $(( SECONDS % 60 )) s."
info "Remove the live medium and reboot. Unlock the disk with your password; you are signed in after that."
if ((QUIET)); then
    ui_install_finish "Kaizian is installed"
    {
        ui_center $((UI_TOP + 15)) "${U_TXT}Remove the USB stick, then press Enter to restart."
        ui_center $((UI_TOP + 16)) "${U_DIM}At start-up, unlock the disk with your password: that also signs you in."
    } >/dev/tty
    IFS= read -r again </dev/tty || again=n
    again=${again:-y}
    ui_done >/dev/tty
else
    ui_done
    if [[ -z ${ASSUME_YES:-} ]]; then ask_into again "Reboot now? (y/n)" y; else again=n; fi
fi
if [[ $again == [Yy]* ]]; then
    trap - ERR EXIT
    cleanup
    systemctl reboot || reboot -f
fi
