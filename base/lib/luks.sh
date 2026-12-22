# LUKS helpers for kaizian-drive-password and kaizian-setup-security-passwordless-login, which
# run cryptsetup each their own way (one through sudo under a disk lock, one as root) and share
# what reads its answers. Sourced; defines functions only. tests/luks-helpers.sh covers them.

# root_luks_device: prints the LUKS partition beneath /, or nothing when / is not encrypted. Fails
# when it cannot tell, including a crypt layer whose LUKS partition lsblk cannot name.
root_luks_device() {
  local root_source ancestry device
  root_source=$(findmnt -no SOURCE /) && [[ -n $root_source ]] || return 1
  ancestry=$(lsblk -nsrpo NAME,TYPE,FSTYPE "${root_source%%[*}") || return 1
  device=$(awk '$3 == "crypto_LUKS" { print $1; exit }' <<<"$ancestry")
  if [[ -n $device ]]; then
    readlink -f "$device"
  elif awk '$2 == "crypt" { found = 1 } END { exit !found }' <<<"$ancestry"; then
    return 1
  fi
}

# luks_keyslots: reads `cryptsetup luksDump` output and prints each enabled key slot, one per
# line. LUKS2 lists them under "Keyslots:", and a luks2-keyring token under "Tokens:" looks the
# same, so only that section counts; LUKS1 says "Key Slot N: ENABLED".
luks_keyslots() {
  awk '
    /^[^ \t]/ { keyslots = ($0 == "Keyslots:") }
    keyslots && /^ +[0-9]+: luks2/ { sub(":", "", $1); print $1 }
    /^Key Slot [0-9]+: ENABLED/ { sub(":", "", $3); print $3 }'
}

# luks_unlocked_slot: reads `cryptsetup open --test-passphrase --verbose` output (in the C locale)
# and prints the key slot it unlocked, or nothing.
luks_unlocked_slot() {
  awk 'match($0, /Key slot [0-9]+ unlocked/) { split(substr($0, RSTART, RLENGTH), word, " "); print word[3]; exit }'
}

# The re-key journal kaizian-drive-password keeps in REKEY_STATE: key=value lines, one per key.

# rekey_state_get <key>: prints the key's value; fails when there is no journal.
rekey_state_get() {
  [[ -f $REKEY_STATE ]] || return 1
  awk -F= -v k="$1" '$1 == k { print $2; exit }' "$REKEY_STATE"
}

# rekey_state_put <key> <value> [<key> <value>...]: sets them, keeping every other key, written
# whole and synced before it replaces the journal, so a crash leaves the old one or the new one.
rekey_state_put() {
  local line key tmp
  local -A updates=()
  local -a lines=()

  while (( $# >= 2 )); do
    updates[$1]=$2
    shift 2
  done

  if [[ -f $REKEY_STATE ]]; then
    while IFS= read -r line || [[ -n $line ]]; do
      if [[ -n $line && -z ${updates[${line%%=*}]+set} ]]; then
        lines+=("$line")
      fi
    done <"$REKEY_STATE"
  fi
  for key in "${!updates[@]}"; do
    lines+=("$key=${updates[$key]}")
  done

  tmp=$(mktemp "$REKEY_STATE.XXXXXX") || return 1
  if printf '%s\n' "${lines[@]}" >"$tmp" && chmod 600 "$tmp" && sync "$tmp" && mv -f "$tmp" "$REKEY_STATE"; then
    sync "$(dirname "$REKEY_STATE")"
    return
  fi
  rm -f "$tmp"
  return 1
}
