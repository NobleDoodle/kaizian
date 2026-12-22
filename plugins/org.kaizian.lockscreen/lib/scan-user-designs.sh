#!/bin/bash
# The user's designs, one line each: the path, then "clip" (with the clip's
# file when the design names it inline) for one built on ClipDesign, or
# "designer" for one made in the visual designer, tab-separated.
#   scan-user-designs.sh <designs dir>
for f in "$1"/*.qml; do
  [[ -f $f ]] || continue
  clip=$(grep -o 'clipName: "[^"]*"' "$f" 2>/dev/null | head -1 | cut -d'"' -f2)
  if [[ -n $clip ]]; then printf '%s\tclip\t%s\n' "$f" "$clip"
  elif grep -q ClipDesign "$f" 2>/dev/null; then printf '%s\tclip\n' "$f"
  elif grep -q '// designer:1:' "$f" 2>/dev/null; then printf '%s\tdesigner\n' "$f"
  else printf '%s\n' "$f"
  fi
done
