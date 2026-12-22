#!/usr/bin/env bash
# kaizian-dev-add-migration in scratch trees: it numbers past every file and past the highest number
# ever used (migrations/.last-number), so retiring old migrations never hands out a number an
# installed machine has already marked as run; it records the number it gives, opens $VISUAL or
# $EDITOR, and refuses unknown arguments. Also checks the repository's record covers every
# migration in it. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CMD=$REPO/base/bin/kaizian-dev-add-migration
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-add-migration.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

# tree <name> <record or -> <migration numbers...>: a scratch KAIZIAN_PATH.
tree() {
  local t=$work/$1 record=$2 n
  shift 2
  mkdir -p "$t/migrations"
  [[ $record == - ]] || echo "$record" >"$t/migrations/.last-number"
  for n in "$@"; do : >"$t/migrations/$n.sh"; done
  echo "$t"
}
add() { KAIZIAN_PATH=$1 bash "$CMD" --no-edit 2>&1; }

t=$(tree plain - 0001 0002 0003)
is "with no record: after the highest file" "$t/migrations/0004.sh" "$(add "$t")"
is "and the number is recorded" 0004 "$(cat "$t/migrations/.last-number")"
is "the next one after that" "$t/migrations/0005.sh" "$(add "$t")"

t=$(tree retired 0020)
is "every file retired: after the record, not 0001" "$t/migrations/0021.sh" "$(add "$t")"

t=$(tree reserved 0031 0001 0021 0023)
is "numbers reserved in the record are skipped" "$t/migrations/0032.sh" "$(add "$t")"

t=$(tree behind 0002 0001 0002 0007)
is "a file past the record wins" "$t/migrations/0008.sh" "$(add "$t")"
is "and the record catches up" 0008 "$(cat "$t/migrations/.last-number")"

t=$(tree bad nonsense 0001)
add "$t" >/dev/null; status=$?
is "a broken record is refused" 1 "$status"
[[ ! -e $t/migrations/0002.sh ]] && r=none || r=made
is "and no file is made" none "$r"

t=$(tree editor 0003)
editor=$work/fake-editor
printf '#!/bin/bash\necho "$@" >"%s"\n' "$work/edited" >"$editor"
chmod +x "$editor"
KAIZIAN_PATH=$t VISUAL='' EDITOR="$editor --wait" bash "$CMD" >/dev/null
is "\$EDITOR opens the new file, with its arguments" "--wait $t/migrations/0004.sh" "$(cat "$work/edited" 2>/dev/null)"

KAIZIAN_PATH=$t bash "$CMD" system >/dev/null 2>&1; status=$?
is "an unknown argument is refused" 1 "$status"

# The repository's own record.
record=$(<"$REPO/base/migrations/.last-number")
highest=$(find "$REPO/base/migrations" -maxdepth 1 -name '[0-9][0-9][0-9][0-9].sh' -printf '%f\n' | sort | tail -n1)
(( 10#$record >= 10#${highest%.sh} )) && r=yes || r=no
is "base/migrations/.last-number ($record) covers ${highest%.sh}" yes "$r"

(( failures == 0 )) && echo "add-migration: all passed" || { echo "add-migration: $failures failed" >&2; exit 1; }
