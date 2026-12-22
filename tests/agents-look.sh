#!/usr/bin/env bash
# kaizian-agent-look-app on screen: the window it asks Hyprland to open runs exactly the program
# and arguments it was given, however they are quoted. hyprctl, grim and sleep are stubs; Lua
# itself reads the dispatched code back. Nothing opens. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LUA=$(type -P lua5.4 || type -P lua) || { echo "skip: no Lua interpreter"; exit 0; }
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-cmd-agents.XXXXXX); trap 'rm -rf "$work"' EXIT
stubs=$work/bin
mkdir -p "$stubs" "$work/home" "$work/app" "$work/run"
cat >"$stubs/hyprctl" <<'SH'
#!/bin/bash
case $1 in
monitors) echo '[{"dpmsStatus": true}]' ;;
clients) echo '[]' ;;
dispatch) printf '%s' "$2" >"$DISPATCHED"; echo ok ;;
esac
SH
printf '#!/bin/sh\nexit 0\n' >"$stubs/sleep"
chmod +x "$stubs"/*
cat >"$work/app/my app" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$ARGS_SEEN"
SH
chmod +x "$work/app/my app"
export TMPDIR=$work HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run PATH=$stubs:$REPO/base/bin:/usr/bin:/bin KAIZIAN_PATH=$REPO/base DISPATCHED=$work/dispatched ARGS_SEEN=$work/args

# What the dispatched Lua hands to exec_cmd, and the window's size.
read_back() {
  "$LUA" -e 'hl = { dsp = { exec_cmd = function(cmd, opts) io.write(cmd, "\0", opts.size[1], "x", opts.size[2]) end } }' \
    -e "$(cat "$DISPATCHED")"
}

arg=$'tab\there "quote" \\ $HOME `x` \'single\' é'
(cd "$work/app" && kaizian-agent-look-app --size 640x480 -- "./my app" "$arg" >/dev/null 2>&1)
IFS= read -r -d '' command < <(read_back)
is "the window is the size asked for" "640x480" "$(read_back | tr '\0' '\n' | tail -1)"
# Hyprland would run the command; run it here, and the program records what it was given.
is "it starts the program in a session of its own" "setsid bash -c " "${command:0:15}"
(cd / && bash -c "$command")
for _ in {1..50}; do [[ -s $work/args ]] && break; /usr/bin/sleep 0.1; done
mapfile -d '' seen <"$work/args"
is "the program gets its argument unchanged" "$arg" "${seen[0]:-}"
is "and only that" "1" "${#seen[@]}"

((failures == 0)) && echo "all passed" || { echo "$failures failed" >&2; exit 1; }
