#!/usr/bin/env bash
# The terminal logos: only characters their consumers can draw, sizes that fit, and the two
# checked-in copies (the installer's header, the lock screen's fallback) match the generator.
# Needs no root, display or network.
set -euo pipefail
export LC_ALL=C.UTF-8
cd "$(dirname "${BASH_SOURCE[0]}")/.."
ART=branding/kaizian-art
T=$(mktemp -d -t kz-term-art.XXXXXX)
trap 'rm -rf "$T"' EXIT
# shellcheck source=lib.sh
. tests/lib.sh; test_home "$T"
fail() { echo "FAIL: $*" >&2; exit 1; }
check() {   # check NAME ALLOWED-CHARACTERS MAX-COLUMNS MAX-ROWS
    local art w h
    art=$("$ART" ascii "$1")
    [[ -z ${art//[$2$'\n']/} ]] || fail "$1: characters other than '$2'"
    w=$(wc -L <<<"$art") h=$(wc -l <<<"$art")
    ((w <= $3 && h <= $4)) || fail "$1 is ${w}x$h, over $3x$4"
    if grep -q ' $' <<<"$art"; then fail "$1: trailing spaces"; fi
    echo "ok: $1 ${w}x$h"
}
check mark ' █▀▄' 54 26            # About's logo box
check lockup ' █▀▄' 81 12
check installer ' █INSTALER' 80 8  # an 80-column console; ui.sh puts text from row 9 on
"$ART" ascii installer | cmp - lib/wordmark.txt || fail "lib/wordmark.txt: regenerate it"
diff <("$ART" ascii mark) \
    <(sed -n '/^var ICON = \[/,/^\]/{s/^  "\(.*\)",\{0,1\}$/\1/p}' plugins/org.kaizian.lockscreen/designs/Ttfx.js) ||
    fail "Ttfx.js: ICON is not kaizian-art's mark"
echo "ok: checked-in copies match"
