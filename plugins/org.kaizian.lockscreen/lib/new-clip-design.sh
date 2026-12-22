#!/bin/bash
# A video of the user's as a clip design: the video copied to lock-videos and
# a one-line ClipDesign beside the other designs. Prints the design's path and
# the video's name, tab-separated.
#   new-clip-design.sh <video> <lock-videos dir> <designs dir> <import line>
# Run by Service.qml through Bounded.run; writes go through safe-paths.sh.
set -e
# shellcheck source=extras/safe-paths.sh
source "$(dirname "$0")/../extras/safe-paths.sh"
src="$1"; videos="$2"; dir="$3"; imp="$4"
safe_dir "$videos"; safe_dir "$dir"
base=$(basename "$src")
# The copied name is embedded in QML, comments and tab-separated metadata.
# Keep it inert in all three, and compatible with the clipName scanner.
# Only the imported copy is renamed; the source file is left untouched.
base=$(printf %s "$base" | LC_ALL=C tr -c "a-zA-Z0-9._-" "_")
if [[ -e "$videos/$base" ]] && ! cmp -s "$src" "$videos/$base"; then
  stem="${base%.*}"; ext="${base##*.}"; n=2
  while [[ -e "$videos/$stem-$n.$ext" ]]; do n=$((n+1)); done
  base="$stem-$n.$ext"
fi
[[ -e "$videos/$base" ]] || put_file "$videos" "$base" < "$src"
stem="${base%.*}"
name=$(printf %s "$stem" | tr -cd "[:alnum:]_-")
[[ -n "$name" ]] || name=Clip
target="$dir/$name.qml"; n=2
while [[ -e "$target" ]]; do target="$dir/$name$n.qml"; n=$((n+1)); done
q='"'
{
  echo "// Clip design: $base holds its first frame while locked and plays"
  echo "// through as the unlock. The video lives in ~/.config/kaizian/lock-videos."
  echo "$imp"
  echo ""
  echo "ClipDesign { clipName: $q$base$q }"
} | put_file "$dir" "$(basename "$target")"
printf "%s\t%s\n" "$target" "$base"
