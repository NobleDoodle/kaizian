#!/usr/bin/env bash
# base/lib/luks.sh against canned findmnt, lsblk and cryptsetup output (no disk is read): which
# LUKS partition holds /, the key slots in LUKS1 and LUKS2 dumps (a keyring token is no slot), the
# slot an open unlocked, and the re-key journal. Also that both commands that use them load the
# library from their own tree. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-luks-helpers.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
# shellcheck source=../base/lib/luks.sh
source "$REPO/base/lib/luks.sh"

# findmnt and lsblk answer from FINDMNT and LSBLK.
mkdir -p "$work/bin"
printf '#!/bin/bash\n[[ -n ${FINDMNT-} ]] || exit 1\nprintf "%%s\\n" "$FINDMNT"\n' >"$work/bin/findmnt"
printf '#!/bin/bash\necho "$*" >"%s"\nprintf "%%s\\n" "$LSBLK"\n' "$work/lsblk-args" >"$work/bin/lsblk"
chmod +x "$work/bin"/*
PATH="$work/bin:$PATH"

root() { FINDMNT=$1 LSBLK=$2 root_luks_device; echo "status $?"; }
is "/ on LUKS: the LUKS partition" $'/dev/nvme0n1p2\nstatus 0' \
  "$(root /dev/mapper/root $'/dev/mapper/root crypt \n/dev/nvme0n1p2 part crypto_LUKS\n/dev/nvme0n1 disk ')"
is "a btrfs subvolume's source is the device" "-nsrpo NAME,TYPE,FSTYPE /dev/mapper/root" \
  "$(root '/dev/mapper/root[/@]' '/dev/mapper/root crypt ' >/dev/null; cat "$work/lsblk-args")"
is "/ on LVM on LUKS" $'/dev/sda3\nstatus 0' \
  "$(root /dev/mapper/vg-root $'/dev/mapper/vg-root lvm btrfs\n/dev/mapper/crypt crypt LVM2_member\n/dev/sda3 part crypto_LUKS\n/dev/sda disk ')"
is "/ not encrypted: nothing" "status 0" "$(root /dev/nvme0n1p2 $'/dev/nvme0n1p2 part btrfs\n/dev/nvme0n1 disk ')"
is "a crypt layer without its LUKS partition: can't tell" "status 1" "$(root /dev/mapper/x '/dev/mapper/x crypt ')"
is "findmnt failing: can't tell" "status 1" "$(FINDMNT='' LSBLK='' root_luks_device; echo "status $?")"

luks2=$'LUKS header information\nVersion:       \t2\n\nData segments:\n  0: crypt\n\nKeyslots:\n  0: luks2\n\tKey:        512 bits\n  2: luks2\n\tKey:        512 bits\nTokens:\n  0: luks2-keyring\n\tKeyslot:    2\nDigests:\n  0: pbkdf2'
is "LUKS2: the keyslots, not the keyring token" $'0\n2' "$(luks_keyslots <<<"$luks2")"
luks1=$'LUKS header information for /dev/sda3\n\nVersion:       \t1\nKey Slot 0: ENABLED\n\tIterations:\t1\nKey Slot 1: DISABLED\nKey Slot 2: ENABLED\nKey Slot 3: DISABLED'
is "LUKS1: the enabled slots" $'0\n2' "$(luks_keyslots <<<"$luks1")"
is "no dump: no slots" "" "$(luks_keyslots </dev/null)"

is "the slot an open unlocked" 3 "$(luks_unlocked_slot <<<$'No usable token is available.\nKey slot 3 unlocked.\nCommand successful.')"
is "two-digit slots" 12 "$(luks_unlocked_slot <<<'Key slot 12 unlocked.')"
is "no slot line: nothing" "" "$(luks_unlocked_slot <<<'No key available with this passphrase.')"

export REKEY_STATE=$work/state/journal
mkdir -p "$work/state"
rekey_state_get phase && r=found || r=none
is "no journal: get fails" none "$r"
rekey_state_put phase luks uuid abc old_slot 0
rekey_state_put phase record slot 1
is "put keeps other keys" "abc 0 1 record" "$(rekey_state_get uuid) $(rekey_state_get old_slot) $(rekey_state_get slot) $(rekey_state_get phase)"
is "one line per key" 4 "$(wc -l <"$REKEY_STATE" | tr -d ' ')"
is "private" 600 "$(stat -c %a "$REKEY_STATE")"
is "no staging files left" 1 "$(find "$work/state" -type f | wc -l | tr -d ' ')"

for cmd in kaizian-drive-password kaizian-setup-security-passwordless-login; do
  grep -q 'lib/luks\.sh"' "$REPO/base/bin/$cmd" && r=yes || r=no
  is "$cmd loads base/lib/luks.sh" yes "$r"
  grep -qE '^root_luks_device\(\)|keyslots = |Key slot \[0-9\]' "$REPO/base/bin/$cmd" && r=copy || r=none
  is "$cmd keeps no copy of the readers" none "$r"
done

(( failures == 0 )) && echo "luks-helpers: all passed" || { echo "luks-helpers: $failures failed" >&2; exit 1; }
