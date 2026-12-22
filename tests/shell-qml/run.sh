#!/bin/bash
# QML tests of the shell's services, each run headless by Quickshell.
#   tests/shell-qml/run.sh [shell dir] [test.qml ...]
# Each test is a ShellRoot (it imports qs.Commons, qs.Ui, qs.services as the
# shell does) that logs "ok - <what>" or "not ok - <what>" per check and
# "done" at the end. It runs offscreen with a scratch HOME and runtime folder,
# so it reaches no running shell or desktop. Quickshell cannot quit from QML,
# so the runner stops it once "done" is logged.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
shell_dir=$(cd "${1:-$here/../../base/shell}" && pwd)
shift || true
tests=("$@")
(( ${#tests[@]} )) || tests=("$here"/*.test.qml)

if ! command -v quickshell >/dev/null 2>&1; then
  echo "skip: quickshell is not installed"
  exit 0
fi

scratch=$(mktemp -d -t kz-shell.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
mkdir -m 700 "$scratch/run" "$scratch/home"

failed=0
for test in "${tests[@]}"; do
  name=$(basename "$test" .test.qml)
  root="$scratch/$name"
  mkdir -p "$root"
  for part in Commons Ui services plugins; do ln -s "$shell_dir/$part" "$root/$part"; done
  cp "$test" "$root/shell.qml"
  log="$scratch/$name.log"
  env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$scratch/home" XDG_RUNTIME_DIR="$scratch/run" \
    XDG_CONFIG_HOME="$scratch/home/.config" XDG_DATA_HOME="$scratch/home/.local/share" \
    XDG_STATE_HOME="$scratch/home/.local/state" XDG_CACHE_HOME="$scratch/home/.cache" \
    QT_QPA_PLATFORM=offscreen quickshell --no-duplicate -p "$root/shell.qml" >"$log" 2>&1 &
  pid=$!
  for _ in $(seq 1 200); do
    grep -q 'qml.*: done$' "$log" && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  # Quickshell colors its log; keep the message after "qml: ".
  results=$(sed -n 's/\x1b\[[0-9;]*m//g; s/^.* qml: //p' "$log")
  printf '%s\n' "$results" | grep -E '^(not )?ok' | sed "s/^/$name: /"
  if ! grep -q '^done$' <<<"$results"; then
    echo "$name: not ok - did not finish:"
    sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E 'WARN|ERROR|qml' | head -20
    failed=1
  elif grep -q '^not ok' <<<"$results"; then
    failed=1
  fi
done
exit "$failed"
