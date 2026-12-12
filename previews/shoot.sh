#!/usr/bin/env bash
# The themes' preview pictures: one real Kaizian desktop, the same four windows in the same
# places with the same content, once in every theme. Run it after adding or changing a theme.
#
#   previews/shoot.sh [theme...]       default: every theme
#
#   themes/<theme>/preview.png         Kaizian's own themes
#   previews/themes/<theme>.png        the built-in themes'; defaults_themes (chroot/defaults.sh) puts
#                                      them over the previews that come with those
#
# The desktop is the system image's: out/rootfs.squashfs, or the one on the newest
# out/*.iso (PREVIEW_IMAGE=file for another). It is unpacked once into PREVIEW_WORK
# (/var/tmp/kaizian-previews, 11 GB; delete it with `podman unshare rm -rf`), then patched
# from this repo as it is now (refresh.sh). The pictures are taken in a sandbox by
# bin/kaizian-theme-preview, which is also `kaizian theme preview` on an installed Kaizian.
#
# btop shows the processor it really runs on. Its numbers are the same for every theme of
# one run, not from one run to the next: for pictures that match to the digit, make all.
#
# Needs podman, bwrap, gcc, jq, ImageMagick, bsdtar (for an ISO) and a GPU with Mesa drivers.
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=${PREVIEW_WORK:-/var/tmp/kaizian-previews}
ROOT=$WORK/rootfs
die() { echo "previews: $*" >&2; exit 1; }
for c in podman bwrap gcc jq magick; do command -v "$c" >/dev/null || die "needs $c"; done
mkdir -p "$WORK"
exec 9> "$WORK/lock"
flock -n 9 || die "already running"

# ---- the system image ------------------------------------------------------------------
image=${PREVIEW_IMAGE:-}
[[ -n $image ]] || { [[ -s $REPO/out/rootfs.squashfs ]] && image=$REPO/out/rootfs.squashfs; } ||
    image=$(find "$REPO/out" -maxdepth 1 -name '*.iso' -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)
[[ -s $image ]] || die "no system image in out/: build one (image/build.sh, iso/build.sh) or set PREVIEW_IMAGE"
stamp="$(basename "$image") $(stat -c '%s %Y' "$image")"
if [[ $(cat "$WORK/image" 2>/dev/null) != "$stamp" ]]; then
    echo "== unpacking $(basename "$image")"
    rm -f "$WORK/image"
    podman unshare rm -rf "$ROOT"
    if [[ $image == *.iso ]]; then
        bsdtar -xOf "$image" kaizian/rootfs.squashfs > "$WORK/rootfs.squashfs"
    else
        cp --reflink=auto "$image" "$WORK/rootfs.squashfs"
    fi
    # The kernel, its modules and the firmware are not in a picture.
    podman run --rm --network host --memory=2g --arch amd64 --security-opt label=disable -v "$WORK":/w \
        docker.io/library/debian:trixie-slim bash -ec '
            apt-get update -qq; apt-get install -y -qq --no-install-recommends squashfs-tools >/dev/null 2>&1
            unsquashfs -quiet -no-progress -no-xattrs -data-queue 64 -frag-queue 64 -d /w/rootfs \
                -excludes /w/rootfs.squashfs usr/lib/modules usr/lib/firmware usr/src boot'
    rm -f "$WORK/rootfs.squashfs"
    [[ -f $ROOT/etc/kaizian/image ]] || die "$(basename "$image") did not unpack to a Kaizian system"
    echo "$stamp" > "$WORK/image"
fi
echo "== the repo's themes, plugins and patches"
podman run --rm --network none --memory=2g --security-opt label=disable \
    -v "$REPO":/src:ro --rootfs "$ROOT" bash /src/previews/refresh.sh > "$WORK/refresh.log" 2>&1 ||
    { tail -20 "$WORK/refresh.log"; die "refresh.sh failed"; }

themes=("$@")
((${#themes[@]})) || mapfile -t themes < <(cd "$ROOT/usr/share/kaizian/themes" && ls -d -- */ | tr -d /)
for t in "${themes[@]}"; do
    [[ -f $ROOT/usr/share/kaizian/themes/$t/colors.toml ]] || die "no theme $t in the image or the repo"
done

# ---- the pictures, with the same command people have (kaizian theme preview) --------------
echo "== ${#themes[@]} pictures"
out=$WORK/out
rm -rf "$out"; mkdir -p "$out" "$REPO/previews/themes"
KAIZIAN_PREVIEW_ROOT=$ROOT KAIZIAN_PREVIEW_FILES=$REPO/previews XDG_CACHE_HOME=$WORK \
    "$REPO/bin/kaizian-theme-preview" --into "$out" "${themes[@]}"
for t in "${themes[@]}"; do
    if [[ -d $REPO/themes/$t ]]; then to=$REPO/themes/$t/preview.png; else to=$REPO/previews/themes/$t.png; fi
    install -m 0644 "$out/$t.png" "$to"
done
echo "== done: $(du -ch "$REPO"/themes/*/preview.png "$REPO"/previews/themes/*.png 2>/dev/null | tail -1 | cut -f1) of pictures in the repo"
