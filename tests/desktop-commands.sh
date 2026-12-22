#!/usr/bin/env bash
# Desktop commands (base/bin, the cmd-desktop area), run against stubs in a scratch HOME: hyprctl
# hands every eval and dispatch to a real Lua with a stub `hl` that logs each call, so a value
# that breaks out of its Lua string shows; sudo and pkexec log and run. Nothing reaches the
# session or asks for a password. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BIN=$REPO/base/bin
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
LUA=$(command -v lua lua5.4 lua5.5 2>/dev/null | head -n1)
[[ -n $LUA ]] || { echo "skip  desktop commands (no lua)"; exit 0; }

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
stubs=$work/bin
mkdir -p "$stubs" "$work/home"
export HOME=$work/home XDG_STATE_HOME=$work/home/.local/state XDG_CONFIG_HOME=$work/home/.config
export KAIZIAN_PATH=$REPO/base CALLS=$work/calls HYPR_LOG=$work/hypr.log LUA PWNED=$work/pwned
export HYPRLAND_INSTANCE_SIGNATURE=test

# The stub hl: every call is logged as path(arg|arg...), strings raw and tables as {k=v,...}.
cat >"$work/hl.lua" <<'LUA'
local log = assert(io.open(os.getenv("HYPR_LOG"), "a"))
local function ser(v)
  if type(v) ~= "table" then return tostring(v) end
  local keys, parts = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. ser(v[k]) end
  return "{" .. table.concat(parts, ",") .. "}"
end
local function proxy(path)
  return setmetatable({}, {
    __index = function(_, k) return proxy(path .. "." .. k) end,
    __call = function(_, ...)
      local args, parts = table.pack(...), {}
      for i = 1, args.n do parts[i] = ser(args[i]) end
      log:write(path, "(", table.concat(parts, "|"), ")\n")
      log:flush()
      return proxy(path .. "()")
    end,
  })
end
hl, o = proxy("hl"), proxy("o")
LUA

# hyprctl: eval runs the chunk, dispatch the expression; Hyprland's answer is "ok" or "error: …",
# and hyprctl exits 0 either way. HYPR_ANSWER overrides the answer. monitors -j prints
# $HYPR_MONITORS.
cat >"$stubs/hyprctl" <<'SH'
#!/bin/bash
printf 'hyprctl %s\n' "$*" >>"$CALLS"
case $1 in
  eval | dispatch)
    chunk=$2
    [[ $1 == dispatch ]] && chunk="local _ = ($2)"
    if [[ -n ${HYPR_ANSWER:-} ]]; then echo "$HYPR_ANSWER"; exit 0; fi
    if err=$("$LUA" -e "dofile('${HYPR_LOG%/*}/hl.lua')" -e "$chunk" 2>&1); then echo ok
    else echo "error: $err"; fi ;;
  monitors) cat "$HYPR_MONITORS" ;;
esac
exit 0
SH
cat >"$stubs/sudo" <<'SH'
#!/bin/bash
echo "sudo $*" >>"$CALLS"
if [[ $1 == -n && $2 == -l ]]; then
  [[ ${SUDO_LIST:-none} == none ]] && exit 1
  # A long listing with the tag near the top: grep -q in a pipe stops reading early.
  echo "Matching Defaults entries for tester:"
  [[ $SUDO_LIST == grant ]] && echo "    Options: !authenticate"
  for ((i = 0; i < 20000; i++)); do echo "    Commands: /usr/bin/some-command-$i"; done
  exit 0
fi
[[ $1 == -n ]] && shift
"$@"
SH
cat >"$stubs/pkexec" <<'SH'
#!/bin/bash
echo "pkexec $*" >>"$CALLS"
"$@"
SH
for quiet in kaizian-restart-shell kaizian-osd notify-send; do
  printf '#!/bin/bash\necho "%s $*" >>"$CALLS"\n' "$quiet" >"$stubs/$quiet"
done
chmod +x "$stubs"/*
export PATH="$stubs:$BIN:$PATH"
reset() { : >"$CALLS"; : >"$HYPR_LOG"; rm -f "$PWNED"; }

# ---- kaizian-locale-session: values reach hl.env as they are, whatever they hold.
reset
(
  set -euo pipefail
  source kaizian-locale-session
  apply_session_env 'LANG=da_DK.UTF-8' 'LC_TIME=a"b\c' \
    'LC_PAPER=x", true) io.open(os.getenv("PWNED"), "w") --' 'LC_NUMERIC='
)
is "locale-session: each value reaches hl.env exactly" \
  "hl.env(LANG|da_DK.UTF-8|true)
hl.env(LC_TIME|a\"b\\c|true)
hl.env(LC_PAPER|x\", true) io.open(os.getenv(\"PWNED\"), \"w\") --|true)
hl.env(LC_NUMERIC||true)" "$(cat "$HYPR_LOG")"
is "locale-session: a value can't run Lua" no "$([[ -e $PWNED ]] && echo yes || echo no)"
is "locale-session: the shell restarts once" 1 "$(grep -c '^kaizian-restart-shell' "$CALLS")"

# generate_locale picks sudo -n under a grant, even with a long listing and pipefail (SC2337).
generate() { # <sudo listing: grant|plain|none>: the privileged call made
  reset
  (
    set -euo pipefail
    export SUDO_LIST=$1
    source kaizian-locale-session
    locale_generated() { return 1; }
    # shellcheck disable=SC2034 # read by generate_locale
    generator=true
    generate_locale da da_DK.UTF-8 </dev/null
  )
  grep -v -e '^sudo -n -l' "$CALLS" | head -n1
}
is "locale-session: a passwordless grant runs sudo -n" "sudo -n true da" "$(generate grant)"
is "locale-session: no grant and no terminal asks polkit" "pkexec true da" "$(generate plain)"
is "locale-session: no sudo rights asks polkit" "pkexec true da" "$(generate none)"

if (( failures )); then echo "$failures failure(s)" >&2; exit 1; fi
echo "all ok"
