#!/usr/bin/env bash
# base/lib: every helper in kaizian.sh, with sudo, pkexec and hyprctl stubbed (nothing reaches a
# session or asks for a password), Lua quoting checked by Lua itself, and the Python module
# kaizian_cli imported under python3 -I. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LIB=$REPO/base/lib/kaizian.sh
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-kaizian-lib.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

# Sourcing defines functions only: no options change, nothing runs.
before=$(set +o; shopt -p)
# shellcheck source=../base/lib/kaizian.sh
source "$LIB"
is "sourcing changes no shell option" "$before" "$(set +o; shopt -p)"

# ---- Stubs: each records its call in $calls and answers from the environment.
stubs=$work/bin
mkdir -p "$stubs"
calls=$work/calls
cat >"$stubs/sudo" <<'SH'
#!/bin/bash
echo "sudo $*" >>"$CALLS"
if [[ $1 == -n && $2 == -l ]]; then
  [[ ${SUDO_LIST:-none} == none ]] && exit 1
  # A long listing, the tag near the top: grep -q in a pipe would stop reading early.
  echo "Matching Defaults entries for tester:"
  [[ $SUDO_LIST == grant ]] && echo "    RunAsUsers: root" && echo "    Options: !authenticate"
  for ((i = 0; i < 20000; i++)); do echo "    Commands: /usr/bin/some-command-$i"; done
  exit 0
fi
[[ $1 == -v ]] && exit "${SUDO_V_EXIT:-0}"
[[ $1 == -n ]] && shift
"$@"
SH
cat >"$stubs/pkexec" <<'SH'
#!/bin/bash
echo "pkexec $*" >>"$CALLS"
"$@"
SH
cat >"$stubs/hyprctl" <<'SH'
#!/bin/bash
echo "hyprctl $*" >>"$CALLS"
printf '%s' "$HYPR_ANSWER"
exit "${HYPR_EXIT:-0}"
SH
chmod +x "$stubs"/*
export PATH="$stubs:$PATH" CALLS=$calls

# ---- as_root
: >"$calls"
as_root true
is "as_root goes through sudo when not root" "sudo true" "$(cat "$calls")"

# ---- sudo_grants_passwordless and run_privileged: the SC2337 race, and each way in.
priv() { # <sudo listing: grant|plain|none> <stdin: tty|null>: the first privileged call made
  : >"$calls"
  if [[ $2 == tty ]]; then
    SUDO_LIST=$1 script -qec "bash -c 'source \"$LIB\"; run_privileged true'" /dev/null >/dev/null 2>&1
  else
    SUDO_LIST=$1 bash -c 'set -o pipefail; source "$1"; run_privileged true' _ "$LIB" </dev/null
  fi
  grep -v -- '-n -l -l' "$calls" | head -n1
}
(
  set -o pipefail
  SUDO_LIST=grant sudo_grants_passwordless /usr/bin/kaizian-dns on
) && r=yes || r=no
is "a grant is seen in a long listing under pipefail" yes "$r"
SUDO_LIST=plain sudo_grants_passwordless /usr/bin/kaizian-dns && r=yes || r=no
is "a listing without !authenticate is no grant" no "$r"
SUDO_LIST=none sudo_grants_passwordless /usr/bin/kaizian-dns && r=yes || r=no
is "a refused listing is no grant" no "$r"
is "run_privileged: a grant runs sudo -n" "sudo -n true" "$(priv grant null)"
is "run_privileged: no grant, no terminal: pkexec" "pkexec true" "$(priv plain null)"
if command -v script >/dev/null; then
  is "run_privileged: no grant, a terminal: sudo's prompt" "sudo true" "$(priv plain tty)"
else
  echo "skip  run_privileged on a terminal (no script)"
fi

# ---- sudo_keepalive: a refresher while the script runs, gone after.
# Its own call log: a refresher being stopped may still write one call.
keepalive_calls=$work/keepalive-calls
pid=$(CALLS=$keepalive_calls bash -c 'source "$1"; sudo_keepalive; echo "$_kaizian_sudo_keepalive_pid"
  kill -0 "$_kaizian_sudo_keepalive_pid" && echo alive >&2' _ "$LIB" 2>"$work/keepalive")
is "sudo_keepalive refreshes in the background" alive "$(cat "$work/keepalive")"
sleep 0.2
kill -0 "$pid" 2>/dev/null && r=running || r=stopped
is "and stops when the script exits" stopped "$r"
CALLS=$keepalive_calls SUDO_V_EXIT=1 bash -c 'source "$1"; sudo_keepalive' _ "$LIB" && r=0 || r=1
is "a refused password is a failure" 1 "$r"
grep -q '^sudo -v$' "$keepalive_calls" && r=yes || r=no
is "it asks once with sudo -v" yes "$r"
out=$(CALLS=$keepalive_calls bash -c 'source "$1"; sudo_keepalive; echo finished' _ "$LIB")
is "a caller's command substitution doesn't wait for it" finished "$out"

# ---- hypr_dispatch and hypr_eval go by Hyprland's answer, not hyprctl's exit status.
: >"$calls"
HYPR_ANSWER=ok hypr_dispatch 'hl.dsp.window.pin({ window = "address:0x1" })' && r=0 || r=1
is "hypr_dispatch: ok is success" 0 "$r"
is "hypr_dispatch passes the Lua as one word" 'hyprctl dispatch hl.dsp.window.pin({ window = "address:0x1" })' "$(cat "$calls")"
err=$(HYPR_ANSWER="error: attempt to call a nil value" hypr_dispatch 'hl.dsp.nope()' 2>&1) && r=0 || r=1
is "hypr_dispatch: an error answer is a failure" 1 "$r"
is "and the answer goes to stderr" "error: attempt to call a nil value" "$err"
HYPR_ANSWER="" hypr_eval 'hl.env("A", "b")' && r=0 || r=1
is "hypr_eval: an empty answer is success" 0 "$r"
HYPR_ANSWER="Couldn't connect" HYPR_EXIT=4 hypr_eval 'x' 2>/dev/null && r=0 || r=1
is "hypr_eval: no Hyprland is a failure" 1 "$r"
: >"$calls"
HYPR_ANSWER=ok hypr_eval 'hl.env("A", "b")'
is "hypr_eval runs hyprctl eval" 'hyprctl eval hl.env("A", "b")' "$(cat "$calls")"

# ---- lua_quote: Lua reads back exactly the value.
LUA=$(command -v lua lua5.4 lua5.5 2>/dev/null | head -n1)
values=(
  'plain'
  ''
  'say "hi"'
  'back\slash \" \\n'
  $'two\nlines\r\n'
  $'tab\there'
  $'bell\a esc\e del\x7f'
  $'\x01\x1f9'
  'ends with a backslash\'
  ']] [==[ long brackets'
  'Ünïcödé ✓ 日本'
  '%s $HOME `id` $(id)'
)
if [[ -n $LUA ]]; then
  for v in "${values[@]}"; do
    got=$("$LUA" -e "io.write($(lua_quote "$v"), '.')")
    is "lua_quote round-trips $(printf '%q' "$v")" "$v" "${got%.}"
  done
  quoted=$(lua_quote $'a\nb\rc')
  [[ $quoted == *[$'\n\r']* ]] && r=no || r=yes
  is "lua_quote keeps a value on one line" yes "$r"
else
  echo "skip  lua_quote round trips (no lua)"
fi
is "lua_quote quotes" '"a"' "$(lua_quote a)"

# ---- Chromium-family browsers
roots=$(HOME=/h XDG_CONFIG_HOME='' chromium_profile_roots | head -n1)
is "chromium_profile_roots under ~/.config" /h/.config/chromium "$roots"
roots=$(HOME=/h XDG_CONFIG_HOME=/x chromium_profile_roots | wc -l)
is "twelve browsers" 12 "$roots"
is "XDG_CONFIG_HOME is followed" /x/microsoft-edge-dev "$(HOME=/h XDG_CONFIG_HOME=/x chromium_profile_roots | tail -n1)"
(
  export HOME=$work/browsers XDG_CONFIG_HOME='' KAIZIAN_PATH=$REPO/base
  install_chromium_native_host com.kaizian.copy_url /opt/host
) && r=0 || r=1
is "install_chromium_native_host succeeds" 0 "$r"
manifest=$work/browsers/.config/google-chrome/NativeMessagingHosts/com.kaizian.copy_url.json
is "a manifest per browser" 12 "$(find "$work/browsers" -name com.kaizian.copy_url.json | wc -l | tr -d ' ')"
is "naming the host program" /opt/host "$(jq -r .path "$manifest")"

# ---- desktop_escape and desktop_exec_arg
is "desktop_escape: plain" "Name" "$(desktop_escape Name)"
is "desktop_escape: a newline can't start a key" 'A\nExec=evil' "$(desktop_escape $'A\nExec=evil')"
is "desktop_escape: backslash first" 'a\\nb' "$(desktop_escape 'a\nb')"
is "desktop_escape: tab and CR" 'a\tb\rc' "$(desktop_escape $'a\tb\rc')"
is "desktop_escape: a leading space" '\s lead' "$(desktop_escape '  lead')"
is "desktop_exec_arg: quoted" '"/a b/c"' "$(desktop_exec_arg '/a b/c')"
is "desktop_exec_arg: \" \` \$ \\ escaped" '"\"\`\$\\"' "$(desktop_exec_arg '"`$\')"
is "desktop_exec_arg: % doubled" '"100%%"' "$(desktop_exec_arg '100%')"
is "an Exec line through both" 'retroarch "/g/a\\\\b.rom"' "$(desktop_escape "retroarch $(desktop_exec_arg '/g/a\b.rom')")"

# ---- The copies the library replaces behave the same (until they are gone).
for f in kaizian-webapp-install kaizian-tui-install kaizian-games-retro-install; do
  body=$(sed -n '/^desktop_string_escape() {$/,/^}$/p' "$REPO/base/bin/$f")
  [[ -n $body ]] || continue
  eval "${body/desktop_string_escape/old_escape}"
  for v in $'a\nb' 'a\b' ' x' $'\tq\r'; do
    is "$f's desktop_string_escape matches desktop_escape for $(printf '%q' "$v")" "$(old_escape "$v")" "$(desktop_escape "$v")"
  done
done

# ---- Libraries that build on this one load it from their own place in the tree.
bash -c 'set -e; source "$1"; declare -F as_root >/dev/null' _ "$REPO/base/install/helpers/browser-policy.sh" 2>/dev/null && r=yes || r=no
is "browser-policy.sh sources the library" yes "$r"

# ---- Python: kaizian_cli
# A fresh copy in scratch: whatever an older run left in the tree can't hide what this one writes.
pylib=$work/pylib
cp -R "$REPO/base/lib/python" "$pylib"
rm -rf "$pylib/__pycache__"
if python3 -I - "$pylib" "$work" <<'PY'
import os, subprocess, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import kaizian_cli as k

fails = 0
def eq(what, want, got):
    global fails
    if want == got:
        print(f"ok    {what}")
    else:
        fails += 1
        print(f"FAIL  {what}\n      expected: {want!r}\n      got:      {got!r}", file=sys.stderr)

eq("nm_split_escaped", ["a:b", "c\\d", "", "e"], k.nm_split_escaped(r"a\:b:c\\d::e"))
eq("nm_split_escaped: a trailing backslash stays", ["x\\"], k.nm_split_escaped("x\\"))
eq("nm_parse_kv", {"IP4.ADDRESS[1]": ["10.0.0.2/24"], "IP4.DNS[1]": ["1.1.1.1"]},
   k.nm_parse_kv("IP4.ADDRESS[1]:10.0.0.2/24\nIP4.GATEWAY:--\nIP4.DNS[1]: 1.1.1.1\nnoise\nIP6.ADDRESS[1]:"))
eq("strip_double_dash", ["-x"], k.strip_double_dash(["--", "-x"]))
eq("strip_double_dash: only a leading one", ["a", "--"], k.strip_double_dash(["a", "--"]))
eq("wants_help", (True, True, False, False),
   (k.wants_help(["-h"]), k.wants_help(["list", "--help"]), k.wants_help(["--", "-h"]), k.wants_help(["a", "b", "-h"])))
eq("parse_global_flags: --json anywhere", (True, ["connect", "x"]), k.parse_global_flags(["connect", "--json", "x"]))
eq("parse_global_flags: a value flag keeps a --json value", (False, ["--password", "--json"]),
   k.parse_global_flags(["--password", "--json"], {"--password"}))
eq("parse_global_flags: nothing after --", (False, ["--", "--json"]), k.parse_global_flags(["--", "--json"]))

env = k.c_env()
eq("c_env sets LC_ALL=C and keeps the rest", ("C", os.environ.get("PATH")), (env["LC_ALL"], env.get("PATH")))
eq("run_cmd captures output", "hi\n", k.run_cmd(["echo", "hi"]).stdout)
eq("run_cmd runs in the C locale", "C\n", k.run_cmd(["sh", "-c", "echo $LC_ALL"]).stdout)
eq("run_cmd sends input_text", "abc", k.run_cmd(["cat"], input_text="abc").stdout)
eq("run_cmd: stdin=DEVNULL reads nothing", "", k.run_cmd(["cat"], stdin=subprocess.DEVNULL).stdout)
try:
    k.run_cmd(["sh", "-c", "echo '\x1b[31mboom\x1b[0m' >&2; exit 3"], check=True, clean=lambda s: s.replace("\x1b[31m", "").replace("\x1b[0m", ""))
    eq("run_cmd check raises", "RuntimeError", None)
except RuntimeError as exc:
    eq("run_cmd check raises with the cleaned message", "boom", str(exc))
try:
    k.run_cmd(["false"], check=True)
except RuntimeError as exc:
    eq("run_cmd check names the status when there is no message", "false exited with status 1", str(exc))
try:
    k.run_cmd(["sleep", "5"], timeout=0.2)
except RuntimeError as exc:
    eq("run_cmd timeout", "command timed out: sleep 5", str(exc))

# run(): exit codes and messages, in a child so SystemExit and signals stay there.
prog = f"""
import os, signal, sys, time
sys.dont_write_bytecode = True
sys.path.insert(0, {sys.argv[1]!r})
import kaizian_cli as k
def main(argv):
    what = argv[0]
    if what == "ok": return 0
    if what == "three": return 3
    if what == "usage": raise k.UsageError("bad words")
    if what == "runtime": raise RuntimeError("it broke")
    if what == "os": raise FileNotFoundError("no such file")
    if what == "term":
        try:
            os.kill(os.getpid(), signal.SIGTERM); time.sleep(5)
        except k.CancelledError:
            print("undone"); raise
k.run(main, "kaizian-test", cancel_on_sigterm=True)
"""
for what, code, err, out in [("ok", 0, "", ""), ("three", 3, "", ""), ("usage", 2, "kaizian-test: bad words\n", ""),
                             ("runtime", 1, "kaizian-test: it broke\n", ""), ("os", 1, "kaizian-test: no such file\n", ""),
                             ("term", 143, "", "undone\n")]:
    p = subprocess.run([sys.executable, "-I", "-c", prog, what], capture_output=True, text=True)
    eq(f"run: {what}", (code, err, out), (p.returncode, p.stderr, p.stdout))

sys.exit(1 if fails else 0)
PY
then :; else failures=$((failures + 1)); fi
[[ ! -e $pylib/__pycache__ ]] && r=none || r=written
is "importing kaizian_cli as documented writes no __pycache__" none "$r"

(( failures == 0 )) && echo "kaizian-lib: all passed" || { echo "kaizian-lib: $failures failed" >&2; exit 1; }
