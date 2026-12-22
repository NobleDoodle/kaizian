#!/usr/bin/env bash
# Runs INSIDE the new system (chroot) at install time, started by install.sh after it
# unpacked the prebuilt image. Only what differs per machine and per owner happens here,
# offline: locale, keyboard, GPU driver, the account, sign-in, initramfs, boot menu.
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=../lib/common.sh
source "$HERE/lib/common.sh"
# shellcheck source=look.sh
source "$HERE/chroot/look.sh"
# shellcheck disable=SC1091
source /etc/kaizian-install.env
trap 'warn "machine.sh failed near line $LINENO"' ERR

# =====================================================================================
# 1. Identity of this machine
# =====================================================================================
log "Machine identity..."
systemd-machine-id-setup >/dev/null
ln -sf /etc/machine-id /var/lib/dbus/machine-id
if command -v ssh-keygen >/dev/null; then ssh-keygen -A >/dev/null; fi   # only if an SSH server/client is installed

# =====================================================================================
# 2. Locale, time, keyboard (console + the LUKS prompt use the same layout)
# =====================================================================================
log "Locale, timezone, keyboard..."
if ! locale -a 2>/dev/null | grep -qix "${LOCALE%%.*}\.utf-\?8"; then
    sed -i "s/^# *${LOCALE//./\\.} /${LOCALE} /" /etc/locale.gen
    grep -q "^${LOCALE} " /etc/locale.gen || echo "${LOCALE} UTF-8" >> /etc/locale.gen
    locale-gen >/dev/null
fi
update-locale LANG="$LOCALE"
echo "$TIMEZONE" > /etc/timezone
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
cat > /etc/default/keyboard <<EOF
XKBMODEL="pc105"
XKBLAYOUT="$KB_LAYOUT"
XKBVARIANT="${KB_VARIANT:-}"
XKBOPTIONS=""
BACKSPACE="guess"
EOF
setupcon --save-only 2>/dev/null || true
[[ $MAPPER == root ]] || sed -i "s|^ROOT_DEV=.*|ROOT_DEV=/dev/mapper/$MAPPER|" /etc/default/kaizian-limine

# =====================================================================================
# 3. GPU: the image carries NVIDIA 550 with its modules already built
# =====================================================================================
if [[ $HW_GPU_NVIDIA == yes ]]; then
    log "NVIDIA GPU found: enabling the proprietary driver..."
    # Early KMS through nvidia_drm, as the upstream desktop does.
    cat > /etc/modprobe.d/nvidia-kaizian.conf <<'EOF'
options nvidia_drm modeset=1 fbdev=1
options nvidia NVreg_PreserveVideoMemoryAllocations=1
EOF
    for m in nvidia nvidia_modeset nvidia_uvm nvidia_drm; do
        grep -qx "$m" /etc/initramfs-tools/modules || echo "$m" >> /etc/initramfs-tools/modules
    done
    systemctl enable nvidia-suspend.service nvidia-resume.service nvidia-hibernate.service 2>/dev/null || true
else
    log "No NVIDIA GPU: removing the NVIDIA driver from this install..."
    # It blacklists nouveau and takes over GLX, so it must not stay on other machines.
    mapfile -t nv < <(dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' 'nvidia-*' 'libnvidia-*' \
        'libcuda1' 'libnvcuvid1' 'libgles-nvidia*' 'glx-alternative-nvidia' 'xserver-xorg-video-nvidia' 'firmware-nvidia-gsp' 2>/dev/null | awk '$1 == "ii" { print $2 }')
    if ((${#nv[@]})); then
        # Maintainer scripts print D-Bus "Failure" lines in a chroot: show output only on error.
        if ! out=$(apt-get purge -y -qq "${nv[@]}" 2>&1); then
            warn "could not remove every NVIDIA package"; printf '%s\n' "$out" | tail -8
        fi
        apt-get autoremove --purge -y -qq >/dev/null 2>&1 || true
    fi
fi
[[ $HW_VM == yes ]] && {
    systemctl enable qemu-guest-agent 2>/dev/null || true
    # In a VM, copy the journal to the serial port: test runs (and anyone debugging a VM)
    # keep the log even when the VM is stopped before journald writes it to disk.
    mkdir -p /etc/systemd/journald.conf.d
    printf '[Journal]\nForwardToConsole=yes\nTTYPath=/dev/ttyS0\nMaxLevelConsole=info\n' > /etc/systemd/journald.conf.d/50-vm-serial.conf
}

# =====================================================================================
# 4. The owner's account
# =====================================================================================
log "Creating $USERNAME..."
# Fish is Kaizian's shell (the image has it, with Kaizian's setup in /etc/skel); zsh and
# bash are a choice away in Welcome or with `kaizian default shell`.
login_shell=/usr/bin/fish
[[ -x $login_shell ]] && grep -qxF "$login_shell" /etc/shells || login_shell=/bin/bash
useradd -m -U -s "$login_shell" -c "$FULL_NAME" "$USERNAME"
usermod -p "$USER_HASH" "$USERNAME"
# wheel as well as Debian's sudo: the desktop's sudo rules and scripts name wheel.
for g in sudo wheel video audio render input netdev plugdev bluetooth lp; do
    getent group "$g" >/dev/null && usermod -aG "$g" "$USERNAME"
done
passwd -l root >/dev/null
sed -i '/^USER_HASH=/d' /etc/kaizian-install.env

u_home=$(getent passwd "$USERNAME" | cut -d: -f6)
install -d -o "$USERNAME" -g "$USERNAME" "$u_home/.config" "$u_home/.config/git"
{
    echo '[user]'
    printf '\tname = %s\n' "$FULL_NAME"
    [[ -n $EMAIL ]] && printf '\temail = %s\n' "$EMAIL"
    echo '[init]'
    printf '\tdefaultBranch = main\n'
} > "$u_home/.config/git/config"
chown "$USERNAME:$USERNAME" "$u_home/.config/git/config"

# shellcheck source=desktop.sh
source "$HERE/chroot/desktop.sh"
desktop_user

# =====================================================================================
# 5. Sign-in: greetd. The disk password is the only prompt at boot; greetd's
#    initial_session signs the owner in once, later logins ask.
# =====================================================================================
log "Configuring greetd autologin..."
mkdir -p /etc/greetd
cat > /etc/greetd/config.toml <<EOF
# Written by the Kaizian installer. kaizian-greeter is the login screen: the boot splash
# asks for the password (after a logout, and at a boot that does not sign in by itself).

[terminal]
vt = 1

# The sessions' PAM service: logind records them as Wayland sessions (/etc/pam.d/kaizian-login).
[general]
service = "kaizian-login"

# Root: plymouthd, which draws the login screen, answers root alone.
[default_session]
command = "kaizian-greeter"
user = "root"

# The session's output goes to the journal, not onto the console under the desktop.
[initial_session]
command = "systemd-cat --identifier=kaizian-session uwsm start -D Kaizian:Hyprland hyprland.desktop"
user = "$USERNAME"
EOF

# =====================================================================================
# 6. UEFI entry, initramfs, Limine menu, baseline snapshot, then the apt hook
#    (installed last so the install itself doesn't fill the snapshot list)
# =====================================================================================
log "Registering Kaizian in the UEFI boot menu..."
[[ -n ${TEST_HOST:-} ]] && info "test host: firmware boot menu left alone (the VM uses EFI/BOOT/BOOTX64.EFI)" ||
efibootmgr --create --disk "$DISK" --part "$ESP_PARTNUM" --label "Kaizian" \
    --loader '\EFI\limine\BOOTX64.EFI' >/dev/null 2>&1 \
    || warn "efibootmgr failed; the firmware still finds the fallback EFI/BOOT/BOOTX64.EFI"

log "Drawing the boot artwork for this display..."
/usr/sbin/kaizian-art-sync || warn "could not draw the boot artwork; the image's 1920x1080 set stays"

# Fixes that look at this machine's hardware and do nothing elsewhere. The GPU limit is a boot
# parameter, so it comes before the Limine menu; bluetoothd reads its setting at the first boot.
log "Applying this machine's hardware fixes..."
kaizian-apply-gpu-memory || warn "could not raise the integrated GPU's memory limit"
kaizian-apply-bluetooth-privacy --no-restart || warn "could not turn on Bluetooth device privacy"

log "Building the initramfs and the Limine menu..."
update-initramfs -c -k all
look_check_initramfs
/usr/sbin/limine-snapper-sync
chmod 750 /.snapshots
snapper --no-dbus -c root create -c number -d "Fresh install" || warn "could not take the baseline snapshot"
/usr/sbin/limine-snapper-sync
cat > /etc/apt/apt.conf.d/80-kaizian-snapper <<'EOF'
// Snapshot before and after every dpkg run and refresh the Limine menu (/usr/sbin/apt-snapper)
DPkg::Pre-Invoke  { "[ -x /usr/sbin/apt-snapper ] && /usr/sbin/apt-snapper pre  || true"; };
DPkg::Post-Invoke { "[ -x /usr/sbin/apt-snapper ] && /usr/sbin/apt-snapper post || true"; };
EOF
log "Machine stage done."
