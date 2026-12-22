#!/usr/bin/env bash
# kaizian-device-keyboard-toprow on fixture module trees and a scratch modprobe folder, with sudo
# stubbed to run unprivileged and kaizian-boot-rebuild stubbed: what it reports, the file it writes,
# the live hid_apple mode, and an owed boot-image rebuild. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CMD=$REPO/base/bin/kaizian-device-keyboard-toprow
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-keyboard-toprow.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

mkdir -p "$work/bin"
printf '#!/bin/bash\nexec "$@"\n' >"$work/bin/sudo"
printf '#!/bin/bash\necho rebuilt >>"%s"\n' "$work/rebuilds" >"$work/bin/kaizian-boot-rebuild"
chmod +x "$work/bin"/*

# machine <name> <module...>: a fixture with those keyboard modules loaded (hid_apple at fnmode 1).
machine() {
  local m=$work/$1 mod
  shift
  mkdir -p "$m/sys" "$m/modprobe.d"
  for mod in "$@"; do
    mkdir -p "$m/sys/$mod/parameters"
    [[ $mod == hid_apple ]] && echo 1 >"$m/sys/$mod/parameters/fnmode"
  done
  echo "$m"
}
run() { # <machine> <args...>
  local m=$1
  shift
  PATH="$work/bin:$PATH" KAIZIAN_SYS_MODULE=$m/sys KAIZIAN_MODPROBE_DIR=$m/modprobe.d \
    KAIZIAN_TOPROW_REBUILD_PENDING=$m/rebuild-pending bash "$CMD" "$@"
}

m=$(machine plain)
is "no host Fn-lock driver: unsupported" unsupported "$(run "$m")"
run "$m" fnkeys >/dev/null
grep -qx 'options hid_asus fnlock_default=1' "$m/modprobe.d/kaizian-toprow.conf" && r=yes || r=no
is "fnkeys still writes the file, for keyboards plugged in later" yes "$r"

m=$(machine apple hid_apple)
is "hid_apple at fnmode 1: media keys" mediakeys "$(run "$m")"
: >"$work/rebuilds"
run "$m" fnkeys >/dev/null
is "fnkeys sets hid_apple's live mode" 2 "$(cat "$m/sys/hid_apple/parameters/fnmode")"
grep -qx 'options hid_apple fnmode=2' "$m/modprobe.d/kaizian-toprow.conf" && r=yes || r=no
is "and the boot option" yes "$r"
is "a loaded HID driver rebuilds the boot image" rebuilt "$(cat "$work/rebuilds")"
[[ -e $m/rebuild-pending ]] && r=owed || r=cleared
is "and the rebuild is no longer owed" cleared "$r"
is "now it reads fnkeys" fnkeys "$(run "$m")"
is "asking again changes nothing" "The top row already sends F1-F12 by default." "$(run "$m" fnkeys)"

m=$(machine asus asus_wmi)
run "$m" mediakeys >/dev/null
grep -qx 'options asus_wmi fnlock_default=0' "$m/modprobe.d/kaizian-toprow.conf" && r=yes || r=no
is "asus_wmi: mediakeys writes fnlock_default=0" yes "$r"
is "and reads back" mediakeys "$(run "$m")"

run "$m" bogus >/dev/null 2>&1 && r=0 || r=$?
is "an unknown argument is refused" 1 "$r"

(( failures == 0 )) && echo "keyboard-toprow: all passed" || { echo "keyboard-toprow: $failures failed" >&2; exit 1; }
