#!/usr/bin/env bash
# The hardware fixes the installer runs on the target (chroot/machine.sh): kaizian-apply-gpu-memory
# against fixture PCI trees and memory sizes, writing to a scratch boot-parameter folder, and the
# order of the calls in machine.sh (before the Limine menu is built). Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-hardware-fixes.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

# gpu <name> <vendor> <slot> <driver> <MemTotal kB>: runs the fix on that machine and prints the
# boot parameters it left ("" for none).
gpu() {
  local m=$work/$1 dev
  mkdir -p "$m/pci" "$m/cmdline.d" "$m/drivers/$4"
  dev=$m/pci/$3
  mkdir -p "$dev"
  echo 0x030000 >"$dev/class"
  echo "$2" >"$dev/vendor"
  ln -sfnT "$m/drivers/$4" "$dev/driver"
  echo "MemTotal: $5 kB" >"$m/meminfo"
  PATH="$REPO/base/bin:$PATH" KAIZIAN_PCI_DEVICES_PATH=$m/pci KAIZIAN_MEMINFO=$m/meminfo \
    KAIZIAN_AMD_GPU_MEMORY_CONF=$m/cmdline.d/amd-gpu-memory.conf KAIZIAN_BOOT_CMDLINE_DIR=$m/cmdline.d \
    bash "$REPO/base/bin/kaizian-apply-gpu-memory" >/dev/null || echo "exit $?"
  cat "$m/cmdline.d/amd-gpu-memory.conf" 2>/dev/null
}
page_kib=$(( $(getconf PAGESIZE) / 1024 ))
want=$(( (67108864 - 8388608) / page_kib ))
is "an AMD APU with 64 GiB may map all but 8 GiB" "ttm.pages_limit=$want" "$(gpu amd64g 0x1002 0000:c4:00.0 amdgpu 67108864)"
is "Intel graphics on xe likewise" "ttm.pages_limit=$want" "$(gpu xe64g 0x8086 0000:00:02.0 xe 67108864)"
is "Intel graphics on i915: nothing" "" "$(gpu i915 0x8086 0000:00:02.0 i915 67108864)"
is "16 GiB: half is already as much, nothing" "" "$(gpu amd16g 0x1002 0000:c4:00.0 amdgpu 16777216)"
is "an NVIDIA card: nothing" "" "$(gpu nv 0x10de 0000:01:00.0 nvidia 67108864)"

# machine.sh runs both before the initramfs and the Limine menu are built.
machine=$REPO/chroot/machine.sh
line_of() { grep -n -m1 -F -- "$1" "$machine" | cut -d: -f1; }
gpu_line=$(line_of 'kaizian-apply-gpu-memory ||')
bt_line=$(line_of 'kaizian-apply-bluetooth-privacy --no-restart ||')
menu_line=$(line_of '/usr/sbin/limine-snapper-sync')
[[ -n $gpu_line && -n $menu_line ]] && (( gpu_line < menu_line )) && r=yes || r=no
is "machine.sh applies the GPU limit before building the Limine menu" yes "$r"
[[ -n $bt_line ]] && r=yes || r=no
is "machine.sh turns on Bluetooth privacy without restarting bluetoothd" yes "$r"

(( failures == 0 )) && echo "hardware-fixes: all passed" || { echo "hardware-fixes: $failures failed" >&2; exit 1; }
