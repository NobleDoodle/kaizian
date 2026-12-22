#!/usr/bin/env bash
# Every tracked QML file parses: qmllint's syntax findings alone. --bare leaves out the import
# paths, so Quickshell's and the shell's own types do not resolve; the warnings that follow from
# that are not counted, only the "syntax" ones and anything critical (qmllint --json). Newer
# qmllint calls an id repeated in two Component blocks a duplicate, which QML allows: not counted.
# A syntax error in a plugin or the shell otherwise shows only when Quickshell loads the file.
#
# A file qmllint does not finish within QMLLINT_TIMEOUT seconds (default 30; some Qt releases
# loop on a valid file) is reported and skipped, not failed: the check is for syntax errors.
#
#   tests/qmllint.sh       QMLLINT: the qmllint to use (default /usr/lib/qt6/bin/qmllint)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

qmllint=${QMLLINT:-/usr/lib/qt6/bin/qmllint}
[[ -x $qmllint ]] || { echo "qmllint: $qmllint not found (Debian: qt6-declarative-dev-tools)" >&2; exit 1; }
command -v jq >/dev/null || { echo "qmllint: needs jq" >&2; exit 1; }
limit=${QMLLINT_TIMEOUT:-30}
# Not the shell's broken fixture: it is broken on purpose, so tests/shell-load.sh can fail on it.
mapfile -t files < <(git ls-files -- '*.qml' ':(exclude,glob)tests/fixtures/shell-plugins-broken/**')
((${#files[@]})) || { echo "qmllint: no QML files found" >&2; exit 1; }

out=$(mktemp -d -t kz-qmllint.XXXXXX)
trap 'rm -rf "$out"' EXIT
# shellcheck source=lib.sh
. tests/lib.sh; test_home "$out"
# One qmllint per file, in parallel: "<status> <file>" lines, each file's JSON beside them.
printf '%s\0' "${files[@]}" | xargs -0 -P "$(nproc)" -I{} bash -c '
    log=$1/$(printf %s "$2" | tr / _).log
    timeout "$3" "$4" --bare --json - "$2" >"$log" 2>/dev/null && rc=0 || rc=$?
    echo "$rc $2" >> "$1/status"' _ "$out" {} "$limit" "$qmllint"

failed=0 skipped=0
while read -r rc f; do
    case $rc in
        124) echo "skipped: $f (qmllint did not finish in ${limit}s)"; skipped=$((skipped + 1)) ;;
        *)
            log=$out/$(printf %s "$f" | tr / _).log
            found=$(jq -r '.files[].warnings[] | select((.id == "syntax" or .type == "critical") and .id != "syntax.duplicate-ids")
                | "    \(.line // "?"):\(.column // "?"): \(.message)"' "$log" 2>/dev/null) ||
                found="    qmllint gave no report (exit $rc)"
            [[ -z $found ]] || { echo "FAIL: $f"; echo "$found"; failed=$((failed + 1)); }
            ;;
    esac
done < <(sort -k2 "$out/status")
((failed == 0)) || { echo "qmllint: $failed of ${#files[@]} files have syntax errors" >&2; exit 1; }
echo "ok: ${#files[@]} QML files parse ($skipped skipped)"
