#!/bin/bash
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
cli=bin/kaizian-runner
fail=0
pass() { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n' "$1"; fail=1; }

echo "doctor"
$cli doctor | sed 's/^/  /' || fail=1

echo "toggle latency (show -> layer mapped, hide -> unmapped; budget 100 ms)"
sock="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
events=$(mktemp)
socat -u "UNIX-CONNECT:$sock" - 2>/dev/null | while IFS= read -r line; do
  case $line in *layer\>\>kaizian-runner*) echo "$(date +%s%N) ${line%%>>*}" >>"$events" ;; esac
done &
watcher=$!
sleep 0.3
$cli hide
worst=0
for i in 1 2 3 4 5; do
  t0=$(date +%s%N); $cli show; sleep 0.3
  t1=$(date +%s%N); $cli hide; sleep 0.3
  open=$(grep openlayer "$events" | sed -n "${i}p" | cut -d' ' -f1)
  close=$(grep closelayer "$events" | sed -n "${i}p" | cut -d' ' -f1)
  if [[ -z $open || -z $close ]]; then bad "run $i: no layer event seen"; continue; fi
  show_ms=$(( (open - t0) / 1000000 )); hide_ms=$(( (close - t1) / 1000000 ))
  printf '        run %d: show %3d ms, hide %3d ms\n' "$i" "$show_ms" "$hide_ms"
  (( show_ms > worst )) && worst=$show_ms
  (( hide_ms > worst )) && worst=$hide_ms
done
kill "$watcher" 2>/dev/null; pkill -f "socat -u UNIX-CONNECT:$sock" 2>/dev/null; rm -f "$events"
(( worst > 0 && worst < 100 )) && pass "worst toggle ${worst} ms" || bad "worst toggle ${worst} ms"

exit $fail
