#!/usr/bin/env bash
# First login in a scratch home: kaizian-provision-user and kaizian-provision-first-run run for
# real, every other command is a stub that records its call (the hardware detectors answer "not
# this machine"), and the PATH holds only a few core tools, so nothing reaches this computer's
# session, units or files. Checks that finalization completes and is marked, that a failing leaf
# is logged with its output and leaves both markers unset while the rest still runs, and that the
# user units first-run enables are units the tree ships. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
ok() { echo "ok    $1"; }
fail() { echo "FAIL  $1" >&2; [[ -z ${2:-} ]] || printf '      %s\n' "$2" >&2; failures=$((failures + 1)); }
check() { if eval "$2"; then ok "$1"; else fail "$1" "${3:-}"; fi; } # <what> <test> [detail]
work=$(mktemp -d -t kz-first-run.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

tools=$work/tools
mkdir -p "$tools"
for t in bash sh env cat cp mv rm rmdir mkdir touch ln chmod date dirname basename head tail grep \
    sed awk tee sort tr cut wc mktemp readlink find id true false sleep; do
  p=$(type -P "$t") && ln -s "$p" "$tools/$t"
done

# A user unit "exists" when the tree ships it.
stubs=$work/stubs
mkdir -p "$stubs"
cat >"$stubs/systemctl" <<'SH'
#!/bin/bash
echo "systemctl $*" >>"$STUB_LOG"
[[ $1 == --user ]] && shift
if [[ $1 == enable && ! -e $UNIT_DIR/${!#} ]]; then
  echo "Failed to enable unit: Unit file ${!#} does not exist." >&2
  exit 1
fi
exit 0
SH
cat >"$stubs/stub" <<'SH'
#!/bin/bash
echo "${0##*/} $*" >>"$STUB_LOG"
case ${0##*/} in
  kaizian-hw-*|kaizian-toggle-enabled|kaizian-pkg-present) exit 1 ;;
  kaizian-i18n) echo "$*" ;;
esac
exit 0
SH
chmod +x "$stubs/systemctl" "$stubs/stub"

real_commands=(kaizian-provision-user kaizian-provision-first-run kaizian-done kaizian-hook-install)
# make_kaizian <dir>: a KAIZIAN_PATH with the tree's install leaves and every command stubbed
# except the ones under test.
make_kaizian() {
  local kp=$1 f name
  mkdir -p "$kp/bin" "$kp/applications"
  cp -R "$REPO/base/install" "$kp/install"
  ln -s "$REPO/base/migrations" "$kp/migrations"
  ln -s "$REPO/base/default" "$kp/default"
  for f in "$REPO"/base/bin/kaizian-*; do
    name=${f##*/}
    ln -s "$stubs/stub" "$kp/bin/$name"
  done
  for name in "${real_commands[@]}"; do
    rm -f "$kp/bin/$name"
    cp "$REPO/base/bin/$name" "$kp/bin/$name"
  done
}

# in_home <home> <kaizian path> <command...>: an empty environment, anything not on the sealed
# PATH answering 0.
in_home() {
  local home=$1 kp=$2
  shift 2
  mkdir -p "$home"
  env -i HOME="$home" USER=tester PATH="$stubs:$kp/bin:$tools" KAIZIAN_PATH="$kp" \
    STUB_LOG="$home/stub.log" UNIT_DIR="$REPO/base/default/systemd/user" \
    'BASH_FUNC_command_not_found_handle%%=() { echo "$*" >>"$STUB_LOG"; return 0; }' \
    "$@"
}

good=$work/kaizian-good
make_kaizian "$good"
bad=$work/kaizian-bad
make_kaizian "$bad"
# A leaf in the middle of all.sh fails, with something to say.
printf '%s\n' 'echo "vm leaf went wrong" >&2' 'false' >"$bad/install/user/hardware/vm-no-animations.sh"

# enable-user-units.sh: every unit it enables ships, and it exits 0 when they all enable.
h=$work/units
in_home "$h" "$good" bash "$good/install/user/first-run/enable-user-units.sh" >"$work/units.out" 2>&1
status=$?
check "enable-user-units.sh exits 0" "(( status == 0 ))" "exit $status: $(tr '\n' ' ' <"$work/units.out")"
missing=$(grep -o '^systemctl --user enable --no-reload .*' "$h/stub.log" | awk '{print $NF}' |
  while read -r unit; do [[ -e $REPO/base/default/systemd/user/$unit ]] || echo "$unit"; done)
check "every unit it enables ships in base/default/systemd/user" '[[ -z $missing ]]' "$missing"
check "it enables the units it lists" 'grep -q "enable --no-reload kaizian-sleep-lock.service" "$h/stub.log"'

# kaizian-provision-user on its own: no log file, so its leaves report to the terminal.
h=$work/finalize
in_home "$h" "$good" kaizian-provision-user >"$work/finalize.out" 2>&1
status=$?
check "kaizian-provision-user exits 0" "(( status == 0 ))" "exit $status: $(tail -3 "$work/finalize.out" | tr '\n' ' ')"
check "it marks finalize-user" '[[ -f $h/.local/state/kaizian/done/finalize-user ]]'
check "it runs the leaves after all.sh" 'grep -q "^kaizian-refresh-applications" "$h/stub.log"'
check "it reports each leaf" 'grep -q "Completed: user/default-keyring.sh" "$work/finalize.out"' "$(head -3 "$work/finalize.out")"

# A failing leaf.
h=$work/finalize-bad
in_home "$h" "$bad" kaizian-provision-user >"$work/finalize-bad.out" 2>&1
status=$?
check "a failing leaf makes kaizian-provision-user fail" "(( status != 0 ))"
check "and leaves finalize-user unmarked" '[[ ! -f $h/.local/state/kaizian/done/finalize-user ]]'
check "the failure is reported with the leaf's name" 'grep -q "Failed: user/hardware/vm-no-animations.sh (exit code: 1)" "$work/finalize-bad.out"' "$(cat "$work/finalize-bad.out")"
check "and with its output" 'grep -q "vm leaf went wrong" "$work/finalize-bad.out"'
check "the leaves after it still run" '[[ -f $h/.local/share/keyrings/default ]]'
check "and so does the rest of finalization" 'grep -q "^kaizian-refresh-applications" "$h/stub.log"'

# kaizian-provision-first-run.
h=$work/first-run
in_home "$h" "$good" kaizian-provision-first-run >"$work/first-run.out" 2>&1
status=$?
log=$h/.local/state/kaizian/first-run.log
check "first-run exits 0" "(( status == 0 ))" "exit $status"
check "first-run marks first-run-user" '[[ -f $h/.local/state/kaizian/done/first-run-user ]]' "$(grep Failed "$log" 2>/dev/null | tr '\n' ' ')"
check "first-run marks finalize-user" '[[ -f $h/.local/state/kaizian/done/finalize-user ]]'
check "no failure notice" '! grep -q "^kaizian-notification-send" "$h/stub.log"'
check "finalization's leaves are in the first-run log" 'grep -q "Completed: user/default-keyring.sh" "$log"'
check "a step's output goes to the log, not the session" '[[ ! -s $work/first-run.out ]]' "$(head -3 "$work/first-run.out")"

h=$work/first-run-bad
in_home "$h" "$bad" kaizian-provision-first-run >"$work/first-run-bad.out" 2>&1
log=$h/.local/state/kaizian/first-run.log
check "the failed leaf is in the first-run log, with its output" 'grep -q "Failed: user/hardware/vm-no-animations.sh" "$log" && grep -q "vm leaf went wrong" "$log"'
check "a failed finalization is a failed first-run step" 'grep -q "Failed: finalize user setup" "$log"' "$(grep -E "Starting|Failed" "$log" 2>/dev/null | head -5 | tr '\n' ' ')"
check "first-run-user stays unmarked, so the next sign-in retries" '[[ ! -f $h/.local/state/kaizian/done/first-run-user ]]'
check "the other steps still run" 'grep -q "Completed: open Welcome" "$log"'
check "the user is told, with the log's path" 'grep -q "^kaizian-notification-send .*first-run.log" "$h/stub.log"' "$(grep notification "$h/stub.log")"

(( failures == 0 )) && echo "first-run: all passed" || { echo "first-run: $failures failed" >&2; exit 1; }
