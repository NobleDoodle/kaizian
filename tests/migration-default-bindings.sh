#!/usr/bin/env bash
# Migration 0029: Kaizian's default bindings left the block the image wrote into the user's
# ~/.config/hypr/bindings.lua (tests/fixtures/hypr-bindings-image.lua is that file as shipped),
# so the block goes from existing accounts; a block the user changed is kept in a copy beside
# it. Runs in a scratch HOME. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-defaults.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"
mkdir -p "$work/stubs" && printf '#!/bin/sh\nexit 0\n' >"$work/stubs/hyprctl" && chmod +x "$work/stubs/hyprctl"
hypr=$XDG_CONFIG_HOME/hypr file=$hypr/bindings.lua kept=$hypr/bindings.lua.kaizian-defaults.bak
fixture=$REPO/tests/fixtures/hypr-bindings-image.lua
migrate() { PATH=$work/stubs:$PATH KAIZIAN_PATH=$REPO/base bash -euo pipefail "$REPO/base/migrations/0029.sh" >/dev/null 2>&1; }
markers() { grep -c "Kaizian's default bindings" "$1"; }
binds() { grep -cE '^[[:space:]]*(hl|o)\.' "$1"; }
reset() { rm -rf "$hypr"; mkdir -p "$hypr"; }

# The file as the image wrote it: the block goes, the rest stays, nothing is kept aside.
reset; cp "$fixture" "$file"
migrate; is "the migration runs" 0 "$?"
is "the shipped block is gone" "0 0" "$(markers "$file") $(binds "$file")"
is "the user's part stays" "$(sed -n '1,29p' "$fixture")" "$(sed -n '1,29p' "$file")"
is "the file ends with its own last line" "-- o.bind(\"SUPER + PERIOD\", nil, \"kaizian-shell shell toggle kaizian.emojis\")" "$(tail -n1 "$file")"
is "an unchanged block is not kept" no "$([[ -e $kept ]] && echo yes || echo no)"

before=$(stat -c %Y.%i "$file"); sleep 1; migrate
is "running it again changes nothing" "$before" "$(stat -c %Y.%i "$file")"

# A block the user changed (another key for Claude) still goes, as it would now bind twice,
# but its lines are kept beside the file.
reset; sed 's/"SUPER + SHIFT + A", "Claude"/"SUPER + SHIFT + C", "Claude"/' "$fixture" >"$file"
printf 'o.bind("SUPER + SHIFT + R", "SSH", "ssh box")\n' >>"$file"
migrate
is "a changed block goes too" 0 "$(markers "$file")"
is "the user's own bind after it stays" 'o.bind("SUPER + SHIFT + R", "SSH", "ssh box")' "$(grep -E '^o\.' "$file")"
is "the changed block is kept beside the file" "yes 2" \
    "$([[ -f $kept ]] && echo yes) $(markers "$kept")"
grep -q '"SUPER + SHIFT + C", "Claude"' "$kept"; is "the copy holds the user's change" 0 "$?"

# A file with no block, or an unfinished one, is left as it is.
reset; cp "$REPO/base/config/hypr/bindings.lua" "$file"
before=$(stat -c %Y.%i "$file"); sleep 1; migrate
is "a file with no block is untouched" "$before" "$(stat -c %Y.%i "$file")"
reset; sed "/<<< Kaizian's default bindings <<</d" "$fixture" >"$file"
before=$(sha256sum <"$file"); migrate
is "a block with no end is untouched" "$before" "$(sha256sum <"$file")"

# A bindings.lua linked into a dotfiles folder is changed where the link points.
reset; mkdir -p "$work/dotfiles"; cp "$fixture" "$work/dotfiles/bindings.lua"; ln -s "$work/dotfiles/bindings.lua" "$file"
migrate
is "a linked file stays a link" yes "$([[ -L $file ]] && echo yes)"
is "the file it points to loses the block" 0 "$(markers "$work/dotfiles/bindings.lua")"

# No bindings.lua at all.
reset; migrate; is "no file: nothing to do" "0 no" "$? $([[ -e $file ]] && echo yes || echo no)"

echo "migration-default-bindings: $failures failure(s)"
(( failures == 0 ))
