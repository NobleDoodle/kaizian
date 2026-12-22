#!/bin/bash
# The last frame of an unlock clip as a picture for the wallpaper, made once
# per clip: prints its path.
#   clip-wallpaper.sh <video> <output dir>
# Run by Service.qml through Bounded.run; writes go through safe-paths.sh.
set -e
# shellcheck source=extras/safe-paths.sh
source "$(dirname "$0")/../extras/safe-paths.sh"
src="$1"; dir="$2"
safe_dir "$dir"
stem=$(basename "$src"); stem="${stem%.*}"
out="$dir/$stem.png"
if [[ ! -s "$out" || "$src" -nt "$out" ]]; then
  tmp=$(mktemp --suffix=.png)
  trap 'rm -f -- "$tmp"' EXIT
  # A local video container from a file only, as in plymouth/cliptwin.sh.
  # shellcheck disable=SC2054 # ffmpeg takes the formats as one comma-separated argument
  clip_in=(-protocol_whitelist file -format_whitelist mov,mp4,m4a,3gp,3g2,mj2,matroska,webm)
  ffmpeg -y -loglevel error -sseof -1 "${clip_in[@]}" -i "$src" -update 1 "$tmp" || true
  [[ -s "$tmp" ]] || ffmpeg -y -loglevel error "${clip_in[@]}" -i "$src" -update 1 "$tmp"
  put_file "$dir" "$stem.png" < "$tmp"
fi
echo "$out"
