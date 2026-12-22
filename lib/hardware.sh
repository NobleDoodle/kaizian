#!/usr/bin/env bash
# shellcheck shell=bash
# Hardware detection, run on the live system before the disk is touched.
# Sets HW_CPU_VENDOR, HW_GPU_AMD, HW_GPU_INTEL, HW_GPU_NVIDIA and HW_VM.

detect_hardware() {
    HW_CPU_VENDOR=other HW_GPU_AMD=no HW_GPU_INTEL=no HW_GPU_NVIDIA=no HW_VM=no
    local gpus
    case $(awk -F': ' '/^vendor_id/ {print $2; exit}' /proc/cpuinfo) in
        AuthenticAMD) HW_CPU_VENDOR=amd ;;
        GenuineIntel) HW_CPU_VENDOR=intel ;;
    esac

    # Display controllers only (PCI class 03xx): VGA, 3D and display.
    gpus=$({ lspci -nn -d '::0300'; lspci -nn -d '::0302'; lspci -nn -d '::0380'; } 2>/dev/null) || gpus=""
    grep -q '\[1002:' <<<"$gpus" && HW_GPU_AMD=yes
    grep -q '\[8086:' <<<"$gpus" && HW_GPU_INTEL=yes
    grep -q '\[10de:' <<<"$gpus" && HW_GPU_NVIDIA=yes

    if systemd-detect-virt -q 2>/dev/null; then HW_VM=yes; fi
}

print_hardware() {
    info "CPU: $HW_CPU_VENDOR   GPU: amd=$HW_GPU_AMD intel=$HW_GPU_INTEL nvidia=$HW_GPU_NVIDIA   VM: $HW_VM"
}
