#!/usr/bin/env bash
# Checks the MacBook8,1's driver packages (debs/build.sh speakers facetimehd) for real, without a
# MacBook8,1: in a clean, memory-capped Debian 13 container with Debian's own 6.12 kernel, its
# headers and linux-source-6.12, it
#   1. installs kaizian-macbook8-1-speakers-dkms: DKMS must take the Cirrus driver out of
#      linux-source-6.12, patch it and build it for that kernel, into updates/, with the speaker
#      code in it; and, the container being no MacBook8,1, write no options and link no
#      WirePlumber rule;
#   2. unbuilds the module, as a build refused for a lagging linux-source leaves it, and fires the
#      package's linux-source trigger: it builds again;
#   3. installs kaizian-facetimehd-dkms: DKMS builds facetimehd for that kernel;
#   4. purges both: no module, no source, nothing of theirs left;
#   5. builds an initramfs with the keyboard fix's hook (MODULES=most): the guard and its rule are
#      in it beside the keyboard's modules, and the guard works in busybox's and klibc's shells;
#   6. with trixie-backports' newer kernel headers installed too, installs both packages again:
#      apt succeeds and DKMS builds nothing for the newer kernel (it skips it).
#
#   debs/check-macbook8-1.sh [deb folder]     (default out/debs; PODMAN: debs/lib.sh)
#
# Environment: PODMAN (debs/lib.sh), KAIZIAN_VERSIONS like debs/build.sh. Downloads Debian's
# kernel and kernel source (about 250 MB).
set -Eeuo pipefail
die() { echo "check-macbook8-1: $*" >&2; exit 1; }

# ---- inside the container ----------------------------------------------------------------

inside() {
    export DEBIAN_FRONTEND=noninteractive
    local k module speakers fthd ok=0 fail=0
    check() {   # check <what> <command...>
        if "${@:2}" >/tmp/check.out 2>&1; then echo "ok    $1"; ok=$((ok + 1)); else echo "FAIL  $1"; sed 's/^/      /' /tmp/check.out; fail=$((fail + 1)); fi
    }
    apt-get -o Acquire::Retries=3 update -qq
    apt-get install -y -qq --no-install-recommends linux-image-amd64 linux-headers-amd64 linux-source-6.12 \
        dkms >/dev/null || die "Debian's kernel, headers and source did not install"
    k=$(find /lib/modules -mindepth 1 -maxdepth 1 -name '6.12.*' -printf '%f\n' | sort -V | tail -n1)
    [[ -n $k && -e /lib/modules/$k/build ]] || die "no 6.12 kernel with headers"
    echo "kernel $k ($(dpkg-query -W -f '${Version}' "linux-image-$k")), linux-source-6.12 $(dpkg-query -W -f '${Version}' linux-source-6.12)"

    apt-get install -y -qq --no-install-recommends /debs/kaizian-macbook8-1-speakers-dkms_*.deb >/tmp/speakers.log 2>&1 ||
        { cat /tmp/speakers.log; die "kaizian-macbook8-1-speakers-dkms did not install"; }
    speakers=$(dpkg-query -W -f '${Version}' kaizian-macbook8-1-speakers-dkms); speakers=${speakers%-*}
    # The postinst builds for the running kernel and the newest; the container runs the host's.
    grep -q installed < <(dkms status -k "$k" kaizian-mb81-speakers) || dkms autoinstall -k "$k" >>/tmp/speakers.log 2>&1 || true
    module=$(modinfo -k "$k" -n snd_hda_codec_cirrus 2>/dev/null || true)
    check "DKMS built the speaker driver for $k, from linux-source-6.12, into updates/" \
        bash -c '[[ $1 == /lib/modules/$2/updates/dkms/* ]] || { echo "resolves to: $1"; cat /tmp/speakers.log; exit 1; }' _ "$module" "$k"
    module_text() { case $1 in *.xz) xz -dc "$1" ;; *.zst) zstd -dcq "$1" ;; *) cat "$1" ;; esac; }
    check "the built driver holds the speaker code" bash -c "$(declare -f module_text); module_text \"\$1\" | grep -aq 'MacBook8,1 speakers: codec clock'" _ "$module"
    check "it still drives the CS4208 (its alias)" bash -c 'modinfo -k "$1" -F alias snd_hda_codec_cirrus | grep -qx "hdaudio:v10134208r\*a01\*"' _ "$k"
    check "on another machine: no controller options" test ! -e /etc/modprobe.d/kaizian-macbook8-1-speakers.conf
    check "on another machine: no WirePlumber rule" test ! -e /etc/wireplumber/wireplumber.conf.d/51-kaizian-macbook8-1-speakers.conf

    # As a refused build leaves it (linux-source behind the kernel): registered, not built.
    dkms unbuild "kaizian-mb81-speakers/$speakers" -k "$k" >/dev/null 2>&1 ||
        dkms uninstall "kaizian-mb81-speakers/$speakers" -k "$k" >/dev/null 2>&1 || true
    check "unbuilt: the stock driver is the one found" bash -c '[[ $(modinfo -k "$1" -n snd_hda_codec_cirrus) == */kernel/sound/* ]]' _ "$k"
    dpkg-trigger --no-await /usr/src/linux-source-6.12.tar.xz
    dpkg --configure --pending >/tmp/trigger.log 2>&1 || true
    check "a new linux-source-6.12 (its trigger) builds the driver again" \
        bash -c '[[ $(modinfo -k "$1" -n snd_hda_codec_cirrus) == */updates/dkms/* ]] || { cat /tmp/trigger.log; exit 1; }' _ "$k"

    apt-get install -y -qq --no-install-recommends /debs/kaizian-facetimehd-dkms_*.deb >/tmp/fthd.log 2>&1 ||
        { cat /tmp/fthd.log; die "kaizian-facetimehd-dkms did not install"; }
    fthd=$(dpkg-query -W -f '${Version}' kaizian-facetimehd-dkms); fthd=${fthd%-*}
    grep -q installed < <(dkms status -k "$k" kaizian-facetimehd) || dkms autoinstall -k "$k" >>/tmp/fthd.log 2>&1 || true
    check "DKMS built facetimehd for $k" \
        bash -c '[[ $(modinfo -k "$1" -n facetimehd 2>/dev/null) == /lib/modules/$1/updates/dkms/* ]] || { cat /tmp/fthd.log; exit 1; }' _ "$k"
    check "facetimehd drives 14e4:1570" bash -c 'modinfo -k "$1" -F alias facetimehd | grep -qi "v000014E4d00001570"' _ "$k"

    apt-get purge -y -qq kaizian-macbook8-1-speakers-dkms kaizian-facetimehd-dkms >/dev/null 2>&1
    check "purged: the stock Cirrus driver is back" bash -c '[[ $(modinfo -k "$1" -n snd_hda_codec_cirrus) == */kernel/sound/* ]]' _ "$k"
    check "purged: no facetimehd" bash -c '! modinfo -k "$1" -n facetimehd' _ "$k"
    check "purged: no source, no DKMS tree" bash -c '! compgen -G "/usr/src/kaizian-*" && ! compgen -G "/var/lib/dkms/kaizian-*"'
    # The keyboard fix's initramfs hook (kaizian-desktop's: chroot/desktop.sh installs these three
    # files), with Debian's initramfs-tools and Kaizian's MODULES=most, and the guard in the two
    # shells an initramfs may have.
    apt-get install -y -qq --no-install-recommends initramfs-tools busybox klibc-utils >/dev/null
    install -D -m 0755 /mb/dw-dmac-pci-guard /usr/lib/kaizian/macbook8-1/dw-dmac-pci-guard
    install -D -m 0644 /mb/modprobe.conf /etc/modprobe.d/kaizian-macbook8-1.conf
    install -D -m 0755 /mb/initramfs-hook /usr/share/initramfs-tools/hooks/kaizian-macbook8-1
    sed -i 's/^MODULES=.*/MODULES=most/' /etc/initramfs-tools/initramfs.conf
    mkinitramfs -o /tmp/initrd.img "$k" >/tmp/mkinitramfs.log 2>&1 || { cat /tmp/mkinitramfs.log; die "mkinitramfs failed"; }
    lsinitramfs /tmp/initrd.img >/tmp/initrd.list
    check "the initramfs holds the guard and the rule" bash -c 'grep -qx "usr/lib/kaizian/macbook8-1/dw-dmac-pci-guard" /tmp/initrd.list && grep -qx "etc/modprobe.d/kaizian-macbook8-1.conf" /tmp/initrd.list'
    check "the hook warned about nothing" bash -c '! grep -q kaizian-macbook8-1 /tmp/mkinitramfs.log'
    for m in dw_dmac_pci applespi spi-pxa2xx-pci intel-lpss-pci; do
        check "the initramfs holds $m (MODULES=most)" bash -c 'grep -qE "/$1\.ko" /tmp/initrd.list || grep -qE "/${1//_/-}\.ko" /tmp/initrd.list' _ "$m"
    done
    check "and no HDA codec driver (the speaker driver is loaded from the root, after the boot)" bash -c '! grep -q "snd-hda" /tmp/initrd.list'
    mkdir -p /tmp/fake-bin; printf '#!/bin/sh\necho "$*" >/tmp/modprobe.call\n' >/tmp/fake-bin/modprobe; chmod +x /tmp/fake-bin/modprobe
    sed "s|^PATH=.*|PATH=/tmp/fake-bin|" /mb/dw-dmac-pci-guard >/tmp/guard
    echo "MacBook8,1" >/tmp/mb81; echo "Other" >/tmp/other
    klibc_sh=$(grep -m1 -E '/klibc/bin/sh(\.shared)?$' < <(dpkg -L klibc-utils) || true)
    check "klibc's shell is there to try" test -x "$klibc_sh"
    for sh in "busybox sh" ${klibc_sh:+"$klibc_sh"}; do
        rm -f /tmp/modprobe.call
        KAIZIAN_DMI_PRODUCT_NAME=/tmp/other KAIZIAN_KMSG=/tmp/kmsg $sh /tmp/guard x=1
        check "guard ($sh): another machine loads it" grep -qx -- "--ignore-install dw_dmac_pci x=1" /tmp/modprobe.call
        rm -f /tmp/modprobe.call
        KAIZIAN_DMI_PRODUCT_NAME=/tmp/mb81 KAIZIAN_KMSG=/tmp/kmsg $sh /tmp/guard x=1
        check "guard ($sh): a MacBook8,1 does not" test ! -e /tmp/modprobe.call
    done
    # A newer kernel's headers, as the archive's install test has them (trixie-backports): both
    # packages must still install, DKMS skipping the kernels they are not built for (once
    # facetimehd failed apt there: "Bad return status for module build").
    echo "deb http://deb.debian.org/debian trixie-backports main" >/etc/apt/sources.list.d/backports.list
    apt-get -o Acquire::Retries=3 update -qq
    apt-get install -y -qq --no-install-recommends -t trixie-backports linux-headers-amd64 >/dev/null 2>&1 ||
        die "trixie-backports' kernel headers did not install"
    local newer
    newer=$(find /lib/modules -mindepth 1 -maxdepth 1 ! -name '6.*' -printf '%f\n' | sort -V | tail -n1)
    if [[ -n $newer ]]; then
        check "with $newer's headers too, both packages install" \
            apt-get install -y -qq --no-install-recommends /debs/kaizian-macbook8-1-speakers-dkms_*.deb /debs/kaizian-facetimehd-dkms_*.deb
        check "DKMS leaves $newer alone" bash -c '! compgen -G "/lib/modules/$1/updates/dkms/*"' _ "$newer"
    else
        echo "note  trixie-backports has no kernel newer than 6.x today: step skipped"
    fi
    echo "check-macbook8-1: $ok passed, $fail failed"
    ((fail == 0))
}

if [[ ${1:-} == --inside ]]; then
    inside
    exit
fi

# ---- on the host -------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DEBS=$(realpath "${1:-$REPO/out/debs}")
VERSIONS=$(realpath "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}")
# shellcheck source=lib.sh
. "$REPO/debs/lib.sh"
# shellcheck source=versions.env
. "$VERSIONS"
for p in kaizian-macbook8-1-speakers-dkms kaizian-facetimehd-dkms; do
    compgen -G "$DEBS/${p}_*.deb" >/dev/null || die "no $p package in $DEBS: run debs/build.sh speakers facetimehd"
done
"${podman[@]}" run --rm --network host --memory=4g --memory-swap=4g \
    -v "$REPO/debs/check-macbook8-1.sh":/check.sh:ro -v "$DEBS":/debs:ro -v "$REPO/base/default/macbook8-1":/mb:ro \
    "$DEBIAN_IMAGE" bash /check.sh --inside
