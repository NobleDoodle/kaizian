#!/usr/bin/env bash
# Build Kaizian's system image: the complete installed system (packages, kernel, NVIDIA
# modules, the Kaizian desktop, the extras), packed as one squashfs that
# the ISO carries and install.sh unpacks. Built once per ISO, so installing is a copy.
#
#   image/build.sh [outdir]      default ./out -> out/rootfs.squashfs (+ .info)
#
# Runs itself in a privileged debian:trixie container (podman, else docker), capped
# at IMAGE_MEM (default 4g: the NVIDIA modules compile here). Needs out/extras from
# extras/build.sh. Network is needed here, and only here.
set -Eeuo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
OUT=${1:-$REPO/out}
IMAGE_MEM=${IMAGE_MEM:-4g}
SUITE=${SUITE:-trixie}
MIRROR=${DEBIAN_MIRROR:-http://deb.debian.org/debian}
KAIZIAN_CACHE=${KAIZIAN_CACHE:-}
[[ -n $KAIZIAN_CACHE || ! -d $REPO/out/cache ]] || KAIZIAN_CACHE=$REPO/out/cache
APT_PROXY=${APT_PROXY:-}

# ---- outside: hand over to a container ---------------------------------------------------
if [[ ${KAIZIAN_IMAGE_INSIDE:-} != 1 ]]; then
    [[ -d $OUT/extras ]] || { echo "No $OUT/extras: run extras/build.sh first." >&2; exit 1; }
    while read -r p; do
        compgen -G "$OUT/debs/${p}_*.deb" >/dev/null ||
            { echo "No $p package in $OUT/debs: run debs/build.sh settings welcome system first (KAIZIAN_DEBS_OUT=$OUT/debs)." >&2; exit 1; }
    done < <(sed 's/#.*//; /^[[:space:]]*$/d' "$REPO/debs/own.list")
    engine=${CONTAINER_ENGINE:-}
    if [[ -z $engine ]] && ((EUID != 0)) && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        engine=$(command -v docker)
    fi
    [[ -n $engine ]] || engine=$(command -v podman || command -v docker || true)
    [[ -n $engine ]] || { echo "Needs podman or docker." >&2; exit 1; }
    # The chroot needs device nodes, so it lives on a host directory mounted dev,suid,exec.
    work_host=${IMAGE_WORKDIR:-/var/tmp/kaizian-image-work}
    mkdir -p "$work_host"
    devopts=""; [[ $(basename "$engine") == podman ]] && devopts=":dev,suid,exec"
    cache_args=()
    if [[ -n $KAIZIAN_CACHE ]]; then
        mkdir -p "$KAIZIAN_CACHE"/{apt-image,debootstrap,downloads,limine,live-build}
        cache_args+=(-v "$KAIZIAN_CACHE:/cache" -e KAIZIAN_CACHE=/cache)
        echo "Using persistent build cache: $KAIZIAN_CACHE"
    fi
    [[ -n $APT_PROXY ]] && cache_args+=(-e APT_PROXY="$APT_PROXY")
    [[ -n ${KAIZIAN_BUILD_PROXY:-} ]] && cache_args+=(-e KAIZIAN_BUILD_PROXY="$KAIZIAN_BUILD_PROXY")
    [[ -n ${REFRESH_CACHE:-} ]] && cache_args+=(-e REFRESH_CACHE="$REFRESH_CACHE")
    echo "Building the system image in debian:$SUITE ($(basename "$engine"), memory cap $IMAGE_MEM)..."
    # Host networking: Kaizian's firewall leaves bridged containers without a network.
    # tests/fenced-build.sh names another network (KAIZIAN_BUILD_NET) and its proxy.
    exec "$engine" run --rm --privileged --network "${KAIZIAN_BUILD_NET:-host}" --memory="$IMAGE_MEM" \
        -e KAIZIAN_IMAGE_INSIDE=1 -e DEBIAN_MIRROR="$MIRROR" -e SUITE="$SUITE" -e KERNEL_FROM="${KERNEL_FROM:-stable}" \
        -e KAIZIAN_CHANNEL="${KAIZIAN_CHANNEL:-stable}" \
        -e KAIZIAN_APT_URL="${KAIZIAN_APT_URL:-https://nobledoodle.github.io/kaizian-pkg/apt}" \
        "${cache_args[@]}" \
        -v "$REPO":/src:ro -v "$OUT":/out -v "$work_host":/work"$devopts" \
        "docker.io/library/debian:$SUITE" /src/image/build.sh /out
fi

# ---- inside ----------------------------------------------------------------------------------
export DEBIAN_FRONTEND=noninteractive
[[ -n ${KAIZIAN_BUILD_PROXY:-} ]] && export {http,https,HTTP,HTTPS}_proxy="$KAIZIAN_BUILD_PROXY" && APT_PROXY=${APT_PROXY:-$KAIZIAN_BUILD_PROXY}
[[ -n ${APT_PROXY:-} ]] && export http_proxy="$APT_PROXY"
apt-get update -qq && apt-get install -y -qq --no-install-recommends debootstrap squashfs-tools ca-certificates rsync >/dev/null
started=$SECONDS
R=/work/rootfs
# Every mount at or under $R ($R itself is not a mount point, so findmnt -R would list nothing).
mounts_under() { awk -v r="$R" '$5 == r || index($5, r "/") == 1 { print $5 }' /proc/self/mountinfo | sort -r; }
unmount_all() { local m; for m in $(mounts_under); do umount -l "$m"; done; }
trap 's=$?; unmount_all; ((s == 0)) || echo "image build FAILED (exit $s)"' EXIT
unmount_all; rm -rf "${R:?}"; mkdir -p "$R"

echo "== debootstrap $SUITE"
debootstrap_args=()
[[ -d ${KAIZIAN_CACHE:-}/debootstrap ]] && debootstrap_args+=(--cache-dir="$KAIZIAN_CACHE/debootstrap")
debootstrap --arch=amd64 --components=main,contrib,non-free,non-free-firmware \
    "${debootstrap_args[@]}" \
    --include=locales,sudo,curl,wget,ca-certificates,git,gnupg,initramfs-tools,btrfs-progs,dosfstools,efibootmgr,cryptsetup,cryptsetup-initramfs,console-setup,keyboard-configuration,kmod,linux-base,dbus,systemd-sysv,python3,openssl,xz-utils,zstd,cpio,rsync,nano,less,iproute2,iputils-ping,pciutils \
    "$SUITE" "$R" "$MIRROR" >/dev/null

mkdir -p "$R/opt/kaizian-installer"
tar -C /src --exclude=.git --exclude=out --exclude=iso --exclude=tests --exclude='branding/*-source.*' -cf - . |
    tar -C "$R/opt/kaizian-installer" -xf -
# Only the current pieces: out/extras keeps the folders of retired ones (omacalc, omasnap,
# omawrite, upstream aether...), and every unpackaged piece here is laid over the system,
# so a stale one shadowed its packaged successor (/usr/bin/aether) and doubled launchers.
mkdir -p "$R/opt/kaizian-installer/extras-bin"
while read -r piece; do
    if [[ -d /out/extras/$piece ]]; then cp -R "/out/extras/$piece" "$R/opt/kaizian-installer/extras-bin/"; fi
done < <(bash /src/extras/build.sh --pieces)
# Kaizian's own packages (debs/build.sh settings welcome system, from this tree): the image
# copies their files and records these as installed (system_own_packages), so updates reach
# the copied files.
mkdir -p "$R/opt/kaizian-installer/own-debs"
while read -r p; do
    f=(/out/debs/"${p}"_*.deb)
    [[ ${#f[@]} == 1 && -f ${f[0]} ]] || { echo "No single $p package in out/debs: run debs/build.sh settings welcome system first." >&2; exit 1; }
    cp "${f[0]}" "$R/opt/kaizian-installer/own-debs/"
done < <(sed 's/#.*//; /^[[:space:]]*$/d' /src/debs/own.list)
# The extras packed as Debian packages (debs/pack-extras.sh): the image installs these, so
# dpkg owns their files and updates reach them from Kaizian's repository.
mkdir -p "$R/opt/kaizian-installer/extras-debs"
for deb in /out/debs/*.deb; do
    [[ -f $deb && -n $(dpkg-deb -f "$deb" Kaizian-Extras-Piece 2>/dev/null) ]] && cp "$deb" "$R/opt/kaizian-installer/extras-debs/"
done

mount --rbind /dev "$R/dev"; mount --make-rslave "$R/dev"
mount -t proc proc "$R/proc"
mount --rbind /sys "$R/sys"; mount --make-rslave "$R/sys"
mount -t tmpfs tmpfs "$R/run"
if [[ -d ${KAIZIAN_CACHE:-} ]]; then
    mkdir -p "$R/var/cache/apt/archives" "$R/var/cache/kaizian-build"
    mount --bind "$KAIZIAN_CACHE/apt-image" "$R/var/cache/apt/archives"
    mount --bind "$KAIZIAN_CACHE" "$R/var/cache/kaizian-build"
    printf 'APT::Keep-Downloaded-Packages "true";\n' > "$R/etc/apt/apt.conf.d/99-kaizian-keep-cache"
fi
if [[ -n ${APT_PROXY:-} ]]; then
    printf 'Acquire::http::Proxy "%s";\n' "$APT_PROXY" > "$R/etc/apt/apt.conf.d/99-kaizian-proxy"
fi
# Fenced: HTTPS goes through the fence's proxy too (apt's sources, curl and git in the stages).
proxy_env=()
if [[ -n ${KAIZIAN_BUILD_PROXY:-} ]]; then
    printf 'Acquire::https::Proxy "%s";\n' "$KAIZIAN_BUILD_PROXY" >> "$R/etc/apt/apt.conf.d/99-kaizian-proxy"
    proxy_env=({http,https,HTTP,HTTPS}_proxy="$KAIZIAN_BUILD_PROXY" no_proxy=localhost,127.0.0.1)
fi
cp -L /etc/resolv.conf "$R/etc/resolv.conf"
# No daemon may start while packages install into the image.
printf '#!/bin/sh\nexit 101\n' > "$R/usr/sbin/policy-rc.d"; chmod 0755 "$R/usr/sbin/policy-rc.d"

echo "== image stage (chroot/image.sh)"
chroot "$R" /usr/bin/env -i HOME=/root TERM=dumb SUITE="$SUITE" DEBIAN_MIRROR="$MIRROR" KERNEL_FROM="${KERNEL_FROM:-stable}" \
    KAIZIAN_CHANNEL="${KAIZIAN_CHANNEL:-stable}" \
    KAIZIAN_APT_URL="${KAIZIAN_APT_URL:-https://nobledoodle.github.io/kaizian-pkg/apt}" \
    REFRESH_CACHE="${REFRESH_CACHE:-0}" "${proxy_env[@]}" \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    /opt/kaizian-installer/chroot/image.sh

unmount_all
rm -f "$R/usr/sbin/policy-rc.d" "$R/etc/resolv.conf" \
    "$R/etc/apt/apt.conf.d/99-kaizian-keep-cache" "$R/etc/apt/apt.conf.d/99-kaizian-proxy"
rmdir "$R/var/cache/kaizian-build" 2>/dev/null || true
rm -rf "${R:?}/opt/kaizian-installer"

echo "== squashfs"
left=$(mounts_under)
[[ -z $left ]] || { echo "still mounted in the image: $left" >&2; exit 1; }
rm -f /out/rootfs.squashfs.tmp
# The empty mount points stay; anything inside the virtual filesystems never goes in.
mksquashfs "$R" /out/rootfs.squashfs.tmp -comp zstd -Xcompression-level 15 -b 1M -mem 1G -noappend -quiet -no-progress \
    -wildcards -e 'proc/*' 'sys/*' 'dev/*' 'run/*' 'tmp/*'
mv /out/rootfs.squashfs.tmp /out/rootfs.squashfs
{
    cat "$R/etc/kaizian/image"
    echo "size=$(du -h /out/rootfs.squashfs | cut -f1)"
    echo "unpacked=$(du -sh "$R" | cut -f1)"
    echo "packages=$(chroot "$R" dpkg-query -W -f '.\n' | wc -l)"
    echo "sha256=$(sha256sum /out/rootfs.squashfs | cut -d' ' -f1)"
} > /out/rootfs.info
rm -rf "${R:?}"
cat /out/rootfs.info
echo "== image built in $(( (SECONDS - started) / 60 )) min"
