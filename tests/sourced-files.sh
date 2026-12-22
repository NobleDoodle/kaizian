#!/usr/bin/env bash
# Files that other scripts source: every `source`/`.` of a path in the Kaizian tree
# ("$KAIZIAN_PATH/…", "${KAIZIAN_PATH:-/usr/share/kaizian}/…", "$KAIZIAN_INSTALL/…") names a file
# that exists in base/, and every shared library (base/lib, base/install/helpers,
# base/install/provisioning) sources cleanly on its own under `set -euo pipefail`, printing
# nothing, so a helper removed or moved fails here. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$REPO" || exit 1
work=$(mktemp -d -t kz-sourced-files.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
failures=0
ok() { echo "ok    $1"; }
fail() { echo "FAIL  $1" >&2; [[ -z ${2:-} ]] || printf '      %s\n' "$2" >&2; failures=$((failures + 1)); }

# Every source line that loads a file of the tree.
checked=0
while IFS= read -r hit; do
  file=${hit%%:*}
  rest=${hit#*:}
  line=${rest%%:*}
  text=${rest#*:}
  rel=$(sed -nE 's/.*(\$\{?KAIZIAN_PATH(:-\/usr\/share\/kaizian|%\/)?\}?\/|\$\{?KAIZIAN_INSTALL\}?\/)([^"$ ]+).*/\1|\3/p' <<<"$text")
  [[ -n $rel ]] || continue
  prefix=${rel%%|*}
  path=${rel#*|}
  path=${path#/}
  [[ $prefix == *KAIZIAN_INSTALL* ]] && path=install/$path
  checked=$((checked + 1))
  if [[ -f base/$path ]]; then
    ok "$file:$line sources base/$path"
  else
    fail "$file:$line sources base/$path, which doesn't exist" "$text"
  fi
done < <(git grep -n -E '^[[:space:]]*(source|\.)[[:space:]]+"?\$\{?KAIZIAN_(PATH|INSTALL)' -- \
  'base/*' 'bin/*' 'lib/*' 'pkg/*' 'chroot/*' 'apps/*' 'plugins/*' 'files/*' 'install.sh')
(( checked > 0 )) || fail "no source lines found: the pattern is broken"

# Commands load base/lib from beside their own real path, which is base/bin in the tree (pkg/bin's
# commands are installed there too).
relative=0
while IFS= read -r hit; do
  file=${hit%%:*}
  rest=${hit#*:}
  line=${rest%%:*}
  lib=$(sed -nE 's/.*\/\.\.\/lib\/([A-Za-z0-9_.-]+)".*/\1/p' <<<"${rest#*:}")
  [[ -n $lib ]] || continue
  relative=$((relative + 1))
  if [[ -f base/lib/$lib ]]; then
    ok "$file:$line loads base/lib/$lib"
  else
    fail "$file:$line loads base/lib/$lib, which doesn't exist"
  fi
done < <(git grep -n -E '^[[:space:]]*(source|\.)[[:space:]].*/\.\./lib/' -- 'base/bin/*' 'pkg/bin/*')
(( relative > 0 )) || fail "no commands load base/lib: the pattern is broken"
grep -rn --include='*' -E '^[[:space:]]*(source|\.)[[:space:]]+"\$\{?KAIZIAN_PATH[^"]*/lib/' base/bin pkg/bin && fail "a command loads base/lib through KAIZIAN_PATH, not its own path"

# Each shared library alone.
for lib in base/lib/*.sh base/install/helpers/*.sh base/install/provisioning/*.sh; do
  [[ -f $lib ]] || continue
  out=$(cd / && env -i PATH=/usr/bin:/bin HOME=/nonexistent KAIZIAN_PATH="$REPO/base" \
    bash -c 'set -euo pipefail; source "$1"' _ "$REPO/$lib" 2>&1)
  status=$?
  if (( status == 0 )) && [[ -z $out ]]; then
    ok "$lib sources cleanly"
  else
    fail "$lib does not source cleanly (exit $status)" "$out"
  fi
done

(( failures == 0 )) && echo "sourced-files: all passed" || { echo "sourced-files: $failures failed" >&2; exit 1; }
