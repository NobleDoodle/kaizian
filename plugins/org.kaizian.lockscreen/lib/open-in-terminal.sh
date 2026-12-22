#!/bin/bash
# Runs a command in a floating terminal the user sees, and answers whether a
# terminal window came up: exit 1 when none did within six seconds, so the
# service can say what to run by hand instead.
#   open-in-terminal.sh <command>
count() {
  hyprctl clients -j 2>/dev/null | jq '[.[] | select(.class == "org.kaizian.terminal")] | length' 2>/dev/null
}
launch() { setsid -f kaizian-launch-floating-terminal-with-presentation "$1" >/dev/null 2>&1; }

if ! command -v hyprctl >/dev/null || ! command -v jq >/dev/null; then
  launch "$1"
  exit 0
fi
before=$(count)
before=${before:-0}
launch "$1"
for _ in $(seq 24); do
  sleep 0.25
  now=$(count)
  (( ${now:-0} > before )) && exit 0
done
exit 1
