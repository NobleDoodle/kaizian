#!/bin/bash
# tests/run.sh: checks Welcome's reader (bin/welcome-state) in a scratch HOME with a PATH of
# stand-ins, so nothing on this machine is read, launched or changed.
set -u
APP=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TREE=$(cd "$APP/../.." && pwd)
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T"/{bin,home}
fails=0 count=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}
ws() {
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" USER=tester LANG=C.UTF-8 \
    KAIZIAN_PATH="$TREE/base" KAIZIAN_SETTINGS_DIR="$TREE/apps/settings" bash "$APP/bin/welcome-state" "$@"
}

for c in kaizian-live-session kaizian-install-ai-cli kaizian-install-openclaw-cli kaizian-ai kaizian-hw-fingerprint \
         kaizian-default-agent kaizian-hyprland-workspace-layout-default nm-online hyprctl kaizian-shell; do
  stub "$c" 'exit 1'
done
stub kaizian-layout 'echo "{}"'
for c in browser files terminal shell editor media image dictation; do stub "kaizian-default-$c" 'exit 1'; done
stub kaizian-setup-tailscale 'exit 1'

echo "== The whole state is one JSON document"
is "parses" object "$(ws | jq -r type)"
is "steps alone" '{"live":false}' "$(ws steps | jq -c .)"

echo "== Answers that are not plain words stay inside their strings"
stub kaizian-default-browser $'printf \'fire"fox\\\\\\\\x\\tq\\n\''
stub kaizian-default-terminal 'printf "a\\\\b\\n"'
printf '%s\n' 'tester:x:1000:1000:Ann "The" O\Brien,,,:/home/tester:/bin/bash' >"$T/passwd"
stub getent "cat '$T/passwd'"
out=$(ws)
is "still parses" object "$(jq -r type <<<"$out" 2>/dev/null)"
is "the user's name, whole" 'Ann "The" O\Brien' "$(jq -r .user <<<"$out" 2>/dev/null)"

echo
echo "$((count - fails)) of $count passed"
((fails == 0))
