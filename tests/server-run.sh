#!/usr/bin/env bash
# Build the ISO and run the ISO VM test on a test server, in the background.
# Asks for the sudo password once, installs QEMU/OVMF, then starts a transient
# systemd unit (survives the SSH session ending), capped at MemoryMax=5G.
#
#   bash ~/kaizian/tests/server-run.sh              build extras + system image + ISO, then test it
#   bash ~/kaizian/tests/server-run.sh --iso-only   rebuild the ISO around the existing image, then test it
#   bash ~/kaizian/tests/server-run.sh --test-only  test the newest ISO in out/
#   bash ~/kaizian/tests/server-run.sh --look       build the ISO, then screenshot the installer only
#   bash ~/kaizian/tests/server-run.sh --trial      install from the newest ISO, stage Omarchy 4.6 on
#                                                     Debian packages (tests/omarchy-trial.sh), boot it
#   bash ~/kaizian/tests/server-run.sh --trial-again  re-stage the disk already installed, boot it
#   bash ~/kaizian/tests/server-run.sh --boot         boot the disk already installed (screenshots only)
#
# Watch:  journalctl -u kaizian-test -f     (or tail -f /var/tmp/kaizian-run.log)
# Stop:   sudo systemctl stop kaizian-test
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LOG=/var/tmp/kaizian-run.log
BUILD=1 MODE=--iso TRIAL=0
[[ ${1:-} == --test-only ]] && BUILD=0
[[ ${1:-} == --look ]] && MODE=--look
REUSE=0; [[ ${1:-} == --iso-only ]] && REUSE=1
[[ ${1:-} == --trial ]] && { BUILD=0; TRIAL=1; }
[[ ${1:-} == --trial-again ]] && { BUILD=0; TRIAL=1; MODE=skip; }
[[ ${1:-} == --boot ]] && { BUILD=0; TRIAL=2; MODE=skip; }

sudo -v
sudo apt-get install -y qemu-system-x86 qemu-utils ovmf socat
if systemctl is-active --quiet kaizian-test; then
    echo "kaizian-test is already running." >&2
    exit 1
fi
sudo rm -f "$LOG"
sudo systemd-run --unit=kaizian-test --collect \
    -p MemoryMax=5G -p MemorySwapMax=1G -p Nice=5 \
    -p StandardOutput=append:"$LOG" -p StandardError=append:"$LOG" \
    --working-directory="$REPO" \
    -p ExecStopPost="-/bin/chmod -R a+rX /var/tmp/kaizian-test $REPO/out" \
    -E BUILD="$BUILD" -E REUSE="$REUSE" -E MODE="$MODE" -E TRIAL="$TRIAL" \
    /bin/bash -c 'set -euo pipefail
        if [[ $BUILD == 1 ]]; then echo "== build $(date -Is)"; ROOTFS_REUSE=$REUSE ISO_MEM=3g iso/build.sh; fi
        iso=$(ls -1t out/kaizian-*.iso | head -n1)
        echo "== vm test $(date -Is) $iso"
        [[ $MODE == skip ]] || VM_MEM=3072 tests/vm-test.sh "$MODE" "$iso"
        if [[ $TRIAL == 2 ]]; then
            echo "== boot $(date -Is)"; VM_MEM=3072 tests/vm-test.sh --boot-only
        elif [[ $TRIAL == 1 ]]; then
            echo "== omarchy trial stage $(date -Is)"; tests/omarchy-trial.sh
            echo "== omarchy trial boot $(date -Is)"; VM_MEM=3072 tests/vm-test.sh --boot-only
        fi
        echo "== done $(date -Is)"'
echo "Started. Log: $LOG"
