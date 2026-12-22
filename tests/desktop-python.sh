#!/usr/bin/env bash
# The Python desktop commands (network wifi, network ethernet, bluetooth) against stub nmcli and
# bluetoothctl: help, usage errors and their exit codes, and what they read from recorded
# output. Nothing reaches NetworkManager or BlueZ. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BIN=$REPO/base/bin
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-cmd-desktop.XXXXXX); trap 'rm -rf "$work"' EXIT
stubs=$work/bin
mkdir -p "$stubs" "$work/home" "$work/run"
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
export PATH="$stubs:$PATH" PYTHONDONTWRITEBYTECODE=1

cat >"$stubs/nmcli" <<'SH'
#!/bin/bash
case "$*" in
  "-t -f NAME,UUID,TYPE,DEVICE,AUTOCONNECT connection show")
    printf '%s\n' 'Home\:5G:u1:802-11-wireless:wlan0:yes' 'Office:u2:802-3-ethernet:--:no' \
      'Wired 1:u3:802-3-ethernet:eth0:yes' 'Cafe:u4:802-11-wireless::no' ;;
  "-e no -g 802-11-wireless.ssid,connection.interface-name connection show uuid u1") printf 'Home:5G\n--\n' ;;
  "-e no -g 802-11-wireless.ssid,connection.interface-name connection show uuid u4") printf 'Cafe\nwlan1\n' ;;
  "-e no -g ipv4.method,connection.interface-name connection show uuid u2") printf 'manual\neth1\n' ;;
  "-e no -g ipv4.method,connection.interface-name connection show uuid u3") printf 'auto\n--\n' ;;
  *) exit 0 ;;
esac
SH
cat >"$stubs/bluetoothctl" <<'SH'
#!/bin/bash
case "$*" in
  list) printf 'Controller AA:BB:CC:DD:EE:FF laptop [default]\n' ;;
  "show AA:BB:CC:DD:EE:FF") printf '\e[0;94mController AA:BB:CC:DD:EE:FF\e[0m\n\tName: laptop\n\tAlias: laptop\n\tPowered: no\n\tDiscoverable: no\n\tPairable: yes\n\tDiscovering: no\n' ;;
esac
SH
chmod +x "$stubs"/*

json() { python3 -I -c 'import json, sys; print(json.dumps(json.load(sys.stdin), sort_keys=True))'; }
run() { # <command> <args...>: exit status, then stdout and stderr
  local out err status
  out=$("$BIN/$1" "${@:2}" 2>"$work/err"); status=$?
  err=$(<"$work/err")
  printf 'exit %s\n%s%s' "$status" "${out:+$out$'\n'}" "$err"
}

for command in kaizian-network-wifi kaizian-network-ethernet kaizian-bluetooth; do
  is "$command --help: usage, exit 0" "exit 0" "$(run "$command" --help | head -n1)"
  is "$command --help: the usage text" yes "$(grep -q '^Usage: kaizian ' <<<"$(run "$command" --help)" && echo yes || echo no)"
  is "$command: an unknown command exits 2" "exit 2
$command: unknown command 'frobnicate'" "$(run "$command" frobnicate | head -n2)"
done
is "wifi: a stray argument exits 2" "exit 2
kaizian-network-wifi: Usage: kaizian network wifi on" "$(run kaizian-network-wifi on extra)"
is "ethernet: --gateway takes the next word, even --json" "exit 2" "$(run kaizian-network-ethernet static --gateway --json | head -n1)"
is "bluetooth: a stray argument exits 2" "exit 2" "$(run kaizian-bluetooth status extra | head -n1)"

is "ethernet list: saved Ethernet profiles" \
  '[{"active": false, "autoconnect": false, "device": "", "interface": "eth1", "method": "manual", "name": "Office", "uuid": "u2"}, {"active": true, "autoconnect": true, "device": "eth0", "interface": "", "method": "auto", "name": "Wired 1", "uuid": "u3"}]' \
  "$("$BIN/kaizian-network-ethernet" list --json | json)"
is "ethernet: --json anywhere before --" "$("$BIN/kaizian-network-ethernet" list --json | json)" \
  "$("$BIN/kaizian-network-ethernet" --json list | json)"
is "wifi list --known: saved Wi-Fi profiles, the escaped colon read back" \
  '[{"active": true, "autoconnect": true, "device": "wlan0", "interface": "", "name": "Home:5G", "ssid": "Home:5G", "uuid": "u1"}, {"active": false, "autoconnect": false, "device": "", "interface": "wlan1", "name": "Cafe", "ssid": "Cafe", "uuid": "u4"}]' \
  "$("$BIN/kaizian-network-wifi" list --known --json | json)"
is "bluetooth status: the controller, powered off" \
  '{"available": true, "connected": [], "controller": {"address": "AA:BB:CC:DD:EE:FF", "alias": "laptop", "default": true, "discoverable": false, "discovering": false, "name": "laptop", "pairable": true, "powered": false}, "controllers": [{"address": "AA:BB:CC:DD:EE:FF", "alias": "laptop", "default": true, "discoverable": false, "discovering": false, "name": "laptop", "pairable": true, "powered": false}], "power": "off", "powered": false}' \
  "$("$BIN/kaizian-bluetooth" status --json | json)"

# A tool's failure is exit 1 with its message.
printf '#!/bin/bash\necho "Error: NetworkManager is not running." >&2\nexit 8\n' >"$stubs/nmcli"
is "ethernet: a failing nmcli exits 1 with its message" "exit 1
kaizian-network-ethernet: Error: NetworkManager is not running." "$(run kaizian-network-ethernet list)"
is "wifi: a failing nmcli exits 1 with its message" "exit 1
kaizian-network-wifi: Error: NetworkManager is not running." "$(run kaizian-network-wifi list --known)"

if (( failures )); then echo "$failures failure(s)" >&2; exit 1; fi
echo "all ok"
