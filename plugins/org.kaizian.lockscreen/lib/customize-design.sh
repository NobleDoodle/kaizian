#!/bin/bash
# A copy of a built-in design (or the template) in the user's designs, or the
# copy made before: prints its path.
#   customize-design.sh <source.qml> <designs dir> <base name> <import line> <design name> [fresh]
# Run by Service.qml through Bounded.run; writes go through safe-paths.sh.
set -e
# shellcheck source=extras/safe-paths.sh
source "$(dirname "$0")/../extras/safe-paths.sh"
src="$1"; dir="$2"; base="$3"; imp="$4"; name="$5"; fresh="$6"
safe_dir "$dir"
if [[ $fresh != fresh ]]; then
  copy=""
  for f in "$dir"/*.qml; do
    [[ -f $f && ! -L $f ]] || continue
    [[ $(head -c 200 -- "$f" | head -n 1) == "// Customized copy of the $name design."* ]] || continue
    if [[ -z $copy || $f -nt $copy ]]; then copy=$f; fi
  done
  if [[ -n $copy ]]; then echo "$copy"; exit 0; fi
fi
target="$dir/$base.qml"; n=2
while [[ -e "$target" ]]; do target="$dir/$base$n.qml"; n=$((n+1)); done
{
  if [[ $name == new ]]; then echo "// New design. Edit it in Lockscreen Settings (E) or with:"; else echo "// Customized copy of the $name design. Edit it here or with:"; fi
  echo "//   kaizian-shell lock editDesign my-$(basename "$target" .qml | tr "[:upper:]" "[:lower:]")"
  awk -v imp="$imp" '
    /^import / { last = NR }
    { lines[NR] = $0 }
    END { for (i = 1; i <= NR; i++) { print lines[i]; if (i == last && imp != "") print imp } }
  ' "$src"
} | put_file "$dir" "$(basename "$target")"
echo "$target"
