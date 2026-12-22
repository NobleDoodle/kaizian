#!/usr/bin/env bash
# Runs INSIDE a chroot of the system image with an overlay on top (iso/live/build-layer.sh).
# Everything written here lands in live.squashfs only: the live user, autologin, the
# install launcher, the tools the installer needs, and an initramfs with live-boot.
# It mirrors what chroot/machine.sh does per machine, with fixed live answers.
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C

HERE=/opt/kaizian-installer
LIVE=/opt/kaizian-live
# shellcheck source=../../lib/common.sh
source "$HERE/lib/common.sh"
trap 'warn "layer.sh failed near line $LINENO"' ERR

USERNAME=live FULL_NAME="Kaizian Live" EMAIL="" LOCALE=en_US.UTF-8
export USERNAME FULL_NAME EMAIL LOCALE

# ---- Tools the installer needs that the installed system does not carry, and live-boot ----
log "Live layer: packages..."
# The initramfs is built once, below, for the image's own kernel.
sed -i 's/^update_initramfs=.*/update_initramfs=no/' /etc/initramfs-tools/update-initramfs.conf
apt-get update -qq
# kitty: the terminal "Install Kaizian" opens full screen (iso/live/kaizian-live-install). The
# installed system has only the default terminal, Ghostty, so kitty lives here, live only.
apt-get install -y -qq --no-install-recommends live-boot gdisk parted squashfs-tools psmisc kitty >/dev/null
sed -i 's/^update_initramfs=.*/update_initramfs=yes/' /etc/initramfs-tools/update-initramfs.conf
for t in unsquashfs sgdisk partprobe cryptsetup mkfs.btrfs mkfs.vfat efibootmgr lspci openssl fuser; do
    command -v "$t" >/dev/null || die "$t is missing in the live layer"
done

# ---- Identity, locale, keyboard (the installer asks again for the real machine) ----------
log "Live layer: identity..."
echo kaizian-live > /etc/hostname
printf '127.0.0.1 localhost\n127.0.1.1 kaizian-live\n::1       localhost ip6-localhost ip6-loopback\n' > /etc/hosts
if ! grep -qix 'en_US\.utf-\?8' < <(locale -a 2>/dev/null); then
    sed -i 's/^# *en_US\.UTF-8 /en_US.UTF-8 /' /etc/locale.gen
    grep -q '^en_US.UTF-8 ' /etc/locale.gen || echo 'en_US.UTF-8 UTF-8' >> /etc/locale.gen
    locale-gen >/dev/null
fi
update-locale LANG=en_US.UTF-8
echo UTC > /etc/timezone; ln -sf /usr/share/zoneinfo/UTC /etc/localtime
# An empty machine-id: systemd makes a new one in memory at every live boot. (A missing file
# would make every boot a "first boot", which applies the unit presets.)
: > /etc/machine-id
ln -sf /etc/machine-id /var/lib/dbus/machine-id
install -d /etc/kaizian
echo "live session: changes are kept in memory and lost at shutdown" > /etc/kaizian/live

# ---- NVIDIA: the image keeps the driver; its options only apply where the module loads ---
# The image loads nvidia-drm at every boot (modules-load.d), which fails on other GPUs (an
# install removes the driver there). Live, udev loads nvidia for an NVIDIA card only, and
# nvidia-drm comes with it; the persistence daemon starts only when the driver is loaded.
if [[ -e /etc/modules-load.d/nvidia.conf || -L /etc/modules-load.d/nvidia.conf ]]; then
    rm -f /etc/modules-load.d/nvidia.conf
    echo "# Kaizian live session: udev loads the NVIDIA modules for an NVIDIA card (modprobe.d softdep)." > /etc/modules-load.d/nvidia.conf
fi
cat > /etc/modprobe.d/nvidia-kaizian.conf <<'EOF'
options nvidia_drm modeset=1 fbdev=1
options nvidia NVreg_PreserveVideoMemoryAllocations=1
softdep nvidia post: nvidia-drm
EOF
install -d /etc/systemd/system/nvidia-persistenced.service.d
printf '[Unit]\nConditionPathIsDirectory=/proc/driver/nvidia\n' > /etc/systemd/system/nvidia-persistenced.service.d/kaizian-live.conf

# ---- The live user: no password, sudo without one ----------------------------------------
log "Live layer: the live user..."
login_shell=/usr/bin/fish
[[ -x $login_shell ]] && grep -qxF "$login_shell" /etc/shells || login_shell=/bin/bash
useradd -m -U -s "$login_shell" -c "$FULL_NAME" "$USERNAME"
passwd -d "$USERNAME" >/dev/null       # empty: greetd, the lock screen and sudo take Enter
for g in sudo wheel video audio render input netdev plugdev bluetooth lp; do
    getent group "$g" >/dev/null && usermod -aG "$g" "$USERNAME"
done
printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$USERNAME" > /etc/sudoers.d/kaizian-live
chmod 0440 /etc/sudoers.d/kaizian-live
visudo -cqf /etc/sudoers.d/kaizian-live

# The desktop's per-user setup, as at install (theme, keyring, input...).
# shellcheck source=../../chroot/desktop.sh
source "$HERE/chroot/desktop.sh"
desktop_user

# ---- Sign-in: greetd signs the live user straight in ---------------------------------------
log "Live layer: autologin..."
greeter_user=_greetd; getent passwd "$greeter_user" >/dev/null || greeter_user=greeter
mkdir -p /etc/greetd
cat > /etc/greetd/config.toml <<EOF
# Kaizian live session (iso/live/layer.sh): the live user is signed in at boot.

[terminal]
vt = 1

[default_session]
command = "agreety --cmd 'systemd-cat --identifier=kaizian-session uwsm start hyprland.desktop'"
user = "$greeter_user"

[initial_session]
command = "systemd-cat --identifier=kaizian-session uwsm start hyprland.desktop"
user = "$USERNAME"
EOF

# ---- What must not run live ----------------------------------------------------------------
# The boot artwork is drawn onto the ESP, snapshots need the Btrfs root: neither exists here.
# Masked by hand: kaizian-art.service is a file in /etc/systemd/system, which systemctl mask
# refuses to replace (here it is replaced in the layer only).
for u in kaizian-art.service snapper-cleanup.timer snapper-timeline.timer snapper-boot.timer; do
    ln -sfn /dev/null "/etc/systemd/system/$u"
done
# The installer's own partitions and the disk it opens are never automounted by the session
# while it works on them.
cat > /etc/udev/rules.d/90-kaizian-live-installer.rules <<'EOF'
# Kaizian live session: hide the installer's partitions from udisks (and so from automounting).
ENV{ID_PART_ENTRY_NAME}=="ESP|kaizian-root", ENV{UDISKS_IGNORE}="1"
ENV{ID_FS_LABEL}=="kaizian|ESP|kaizian-root", ENV{UDISKS_IGNORE}="1"
ENV{DM_NAME}=="root", ENV{UDISKS_IGNORE}="1"
EOF

# ---- The switch to the installer ------------------------------------------------------------
log "Live layer: the install launcher..."
install -m 0755 "$LIVE/kaizian-live-install" /usr/local/bin/kaizian-live-install
install -m 0755 "$LIVE/kaizian-live-hello" /usr/local/bin/kaizian-live-hello
install -D -m 0644 "$LIVE/kaizian-install.desktop" /usr/share/applications/kaizian-install.desktop
install -D -m 0644 "$LIVE/kaizian-live-hello.service" /etc/systemd/user/kaizian-live-hello.service
install -d /etc/systemd/user/graphical-session.target.wants
ln -sf ../kaizian-live-hello.service /etc/systemd/user/graphical-session.target.wants/kaizian-live-hello.service
install -m 0755 "$LIVE/kaizian-live-vm" /usr/local/sbin/kaizian-live-vm
install -D -m 0644 "$LIVE/kaizian-live-vm.service" /etc/systemd/system/kaizian-live-vm.service
install -d /etc/systemd/system/multi-user.target.wants
ln -sfn ../kaizian-live-vm.service /etc/systemd/system/multi-user.target.wants/kaizian-live-vm.service

# ---- The live initramfs: the image's kernel with live-boot ------------------------------------
log "Live layer: initramfs with live-boot..."
kver=$(find /lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -V | tail -n1)
[[ -n $kver && -e /boot/vmlinuz-$kver ]] || die "no kernel in the image (/lib/modules: ${kver:-none})"
# (cryptsetup's hook says it cannot resolve the overlay root: true, and nothing to unlock live.)
out=$(mkinitramfs -o /run/kaizian-live-initrd.img "$kver" 2>&1) || { printf '%s\n' "$out"; die "mkinitramfs failed"; }
printf '%s\n' "$out" | grep -v '^cryptsetup: ' || true
# live-boot's hook names what it adds; without that line the initramfs cannot boot the layers.
[[ $out == *"live-boot: "* ]] || die "the live initramfs has no live-boot"
echo "$kver" > /run/kaizian-live-kver
apt-get clean
log "Live layer done (kernel $kver)."
