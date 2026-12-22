#!/bin/bash
# Deletes a design of the user's, and its clip when no other design uses it.
#   delete-design.sh <design.qml> <lock-videos dir> <clip name or empty> <designs dir>
# Run by Service.qml through Bounded.run.
set -e
file="$1"; videos="$2"; clip="$3"; dir="$4"
rm -f -- "$file"
if [[ -n $clip ]] && ! grep -D skip -qs -- "$clip" "$dir"/*.qml 2>/dev/null; then
  rm -f -- "$videos/$clip"
fi
