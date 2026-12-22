#!/usr/bin/env bash
# The lock screen's security-key PAM service, as kaizian-setup-security-fido2 writes it and
# kaizian-remove-security-fido2 removes it: write_lock_pam and remove_lock_pam taken from the two
# commands and run on a scratch path, with sudo stubbed to run unprivileged (install without its
# owner flags). Checks the file the lockscreen plugin reads (pam_u2f with the authfile, account
# stack), that a hand-written file or a link is left alone, and that removal takes only Kaizian's.
# Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-security-fido2.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

mkdir -p "$work/bin"
cat >"$work/bin/sudo" <<'SH'
#!/bin/bash
if [[ $1 == install ]]; then
  shift
  args=()
  while (($#)); do
    case $1 in -o | -g) shift 2 ;; *) args+=("$1"); shift ;; esac
  done
  exec install "${args[@]}"
fi
exec "$@"
SH
chmod +x "$work/bin/sudo"
export PATH="$work/bin:$PATH"

setup=$REPO/base/bin/kaizian-setup-security-fido2
remove=$REPO/base/bin/kaizian-remove-security-fido2
functions=$(sed -n '/^lock_pam_marker=/p; /^write_lock_pam() {$/,/^}$/p' "$setup"; sed -n '/^remove_lock_pam() {$/,/^}$/p' "$remove")
[[ $functions == *write_lock_pam* && $functions == *remove_lock_pam* ]] && r=yes || r=no
is "both functions are found in the commands" yes "$r"
eval "$functions"

pam=$work/kaizian-lock-fido2
write_lock_pam "$pam" /etc/fido2/fido2 && r=0 || r=1
is "write_lock_pam succeeds" 0 "$r"
is "it is a PAM file" "#%PAM-1.0" "$(head -n1 "$pam")"
grep -qx 'auth       required    pam_u2f.so authfile=/etc/fido2/fido2 cue \[cue_prompt=Touch your security key\]' "$pam" && r=yes || r=no
is "auth: pam_u2f, required, with the authfile and a cue" yes "$r"
grep -qx 'account    include     common-account' "$pam" && r=yes || r=no
is "account: common-account" yes "$r"
is "mode 644" 644 "$(stat -c %a "$pam")"

# The lockscreen plugin's own check reads it as configured (it reads the authfile named in it).
authfile=$work/fido2
echo "${USER:-$(id -un)}:cred" >"$authfile"
write_lock_pam "$pam" "$authfile"
: >"$work/pam_u2f.so"
check=$(sed -e "s|^FIDO2_PAM=.*|FIDO2_PAM=\"$pam\"|" \
  -e "s|^\[\[ -n \$PAM_MODULE \]\] .*|PAM_MODULE=\"$work/pam_u2f.so\"|" \
  "$REPO/plugins/org.kaizian.lockscreen/check-fido2-auth.sh")
[[ $check == *"PAM_MODULE=\"$work/pam_u2f.so\""* ]] && r=yes || r=no
is "the lock screen's check is pointed at the scratch files" yes "$r"
is "the lock screen sees it configured" yes "$(bash -c "$check" | cut -d' ' -f1)"

write_lock_pam "$pam" /etc/fido2/fido2
grep -q 'authfile=/etc/fido2/fido2 ' "$pam" && r=yes || r=no
is "its own file is rewritten" yes "$r"

printf '#%%PAM-1.0\nauth required pam_u2f.so authfile=/srv/keys\n' >"$pam"
write_lock_pam "$pam" /etc/fido2/fido2 2>/dev/null && r=0 || r=1
is "a hand-written file: no error" 0 "$r"
grep -q '/srv/keys' "$pam" && r=kept || r=replaced
is "and it is kept" kept "$r"
remove_lock_pam "$pam" 2>/dev/null
[[ -f $pam ]] && r=kept || r=removed
is "removal leaves a hand-written file" kept "$r"

rm -f "$pam"
ln -s "$work/elsewhere" "$pam"
write_lock_pam "$pam" /etc/fido2/fido2 2>/dev/null && r=0 || r=1
is "a link is refused" 1 "$r"
[[ -e $work/elsewhere ]] && r=written || r=untouched
is "and nothing is written through it" untouched "$r"
rm -f "$pam"

write_lock_pam "$pam" /etc/fido2/fido2
remove_lock_pam "$pam"
[[ -e $pam ]] && r=kept || r=removed
is "removal takes Kaizian's file" removed "$r"
remove_lock_pam "$pam" && r=0 || r=1
is "removing nothing is no error" 0 "$r"

grep -q '^write_lock_pam /etc/pam.d/kaizian-lock-fido2 "\$authfile"$' "$setup" && r=yes || r=no
is "setup writes /etc/pam.d/kaizian-lock-fido2" yes "$r"
grep -q '^remove_lock_pam /etc/pam.d/kaizian-lock-fido2$' "$remove" && r=yes || r=no
is "remove removes it" yes "$r"
grep -q 'config: "kaizian-lock-fido2"' "$REPO/plugins/org.kaizian.lockscreen/Service.qml" && r=yes || r=no
is "the lockscreen plugin's PAM service has that name" yes "$r"

(( failures == 0 )) && echo "security-fido2: all passed" || { echo "security-fido2: $failures failed" >&2; exit 1; }
