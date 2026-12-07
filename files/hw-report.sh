#!/usr/bin/env bash
# Run on a freshly installed Kaizian machine (as the owner, in a terminal):
#   bash /usr/share/kaizian/hw-report.sh
# Writes ~/kaizian-report-<host>-<date>.txt with what a hardware test needs to read:
# image and hardware, GPU driver, failed units, boot errors, installer and desktop logs.
# Holds no secrets: no passwords, keys or home-directory contents. Read it before sending.
set -uo pipefail
out=$HOME/kaizian-report-$(hostname)-$(date +%Y%m%d-%H%M).txt
sec() { printf '\n===== %s\n' "$1"; }
run() { printf '$ %s\n' "$*"; "$@" 2>&1; }
sudo -v || exit 1
{
    sec "image";        cat /etc/kaizian/image; run uname -r
    sec "hardware";     run cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name
                        run lscpu | grep -E 'Model name|^CPU\(s\)'; run free -h
                        run lspci -nnk -d '::0300'; run lspci -nnk -d '::0302'; run lspci -nnk -d '::0380'
                        run lspci -nnk -d '::0280'; run lspci -nnk -d '::0403'
    sec "gpu driver";   run lsmod | grep -E '^(nvidia|nouveau|amdgpu|i915|xe) '
                        command -v nvidia-smi >/dev/null && run nvidia-smi
                        run cat /proc/cmdline
    sec "boot";         run systemd-analyze; run systemctl --failed --no-pager
                        run sudo journalctl -b -p err --no-pager -n 120
    sec "network";      run nmcli -t device; run rfkill list
    sec "audio";        run wpctl status
    sec "power";        run powerprofilesctl get; run cat /sys/power/mem_sleep
    sec "desktop";      run sudo cat /var/log/kaizian-desktop-user.log
                        run ls -1 "${XDG_RUNTIME_DIR:-/run/user/$UID}"/hypr/ 2>/dev/null
                        run journalctl --user -b -p warning --no-pager -n 80
    sec "snapshots";    run sudo snapper -c root list; run sudo grep -c '^/' /boot/limine.conf
    sec "installer";    run sudo cat /var/log/kaizian-install.log
} > "$out" 2>&1
# The installer log has the answers given at install (name, email, hostname): no password.
echo "Wrote $out ($(du -h "$out" | cut -f1)). Read it, then send it over (LocalSend or a USB stick)."
