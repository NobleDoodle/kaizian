#!/bin/bash
# A new design from the visual designer: prints its path.
#   new-designer-design.sh <designs dir> <content>
# Run by Service.qml through Bounded.run; writes go through safe-paths.sh.
set -e
# shellcheck source=extras/safe-paths.sh
source "$(dirname "$0")/../extras/safe-paths.sh"
dir="$1"; content="$2"
safe_dir "$dir"
target="$dir/MyLayout.qml"; n=2
while [[ -e $target ]]; do target="$dir/MyLayout$n.qml"; n=$((n+1)); done
printf %s "$content" | put_file "$dir" "$(basename "$target")"
echo "$target"
