#!/bin/bash
# tests/shell-load.sh must fail on a plugin that does not load: run it with a
# planted service whose QML does not parse
# (tests/fixtures/shell-plugins-broken/org.kaizian.test-broken).
#   tests/shell-load-selftest.sh     needs sway and quickshell
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
for tool in sway quickshell; do
  command -v "$tool" >/dev/null 2>&1 || { echo "skip: $tool is not installed"; exit 0; }
done

out=$(KAIZIAN_EXTRA_PLUGINS="$repo/tests/fixtures/shell-plugins-broken/org.kaizian.test-broken" "$repo/tests/shell-load.sh" 2>&1)
status=$?
if (( status != 0 )) && grep -q 'not ok - QML errors' <<<"$out" && grep -q 'org.kaizian.test-broken' <<<"$out"; then
  echo "ok - a plugin that does not load fails tests/shell-load.sh, named in its report"
  exit 0
fi
echo "not ok - tests/shell-load.sh with a broken plugin exited $status:"
printf '%s\n' "$out" | head -20
exit 1
