#!/usr/bin/env bash
# Runs ShellCheck at warning severity over every shell script Kaizian ships or builds with: tracked
# files named *.sh or starting with a bash/sh shebang, outside previews/, themes/, docs/ and out/.
# Templates (*.in) are left out: they are shell only after their placeholders are filled in.
# Sourced libraries without a shebang are read as bash (.shellcheckrc). Exits 1 on any finding.
#
#   tests/shellcheck.sh        the local shellcheck if there is one, else koalaman/shellcheck in podman
#                              or docker (the same image CI uses)
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

files=()
while IFS= read -r f; do
    [[ -f $f && $f != *.in ]] || continue
    if [[ $f == *.sh ]] || grep -qE '^#!.*\b(bash|sh)\b' < <(head -n1 -- "$f" 2>/dev/null); then files+=("$f"); fi
done < <(git ls-files | grep -vE '^(previews|themes|docs|out)/')
((${#files[@]})) || { echo "shellcheck.sh: no scripts found" >&2; exit 1; }

if [[ -n ${SHELLCHECK:-} ]]; then read -ra run <<<"$SHELLCHECK"     # a command, split into words
elif command -v shellcheck >/dev/null; then run=(shellcheck)
else
    engine=$(command -v podman || command -v docker) || { echo "shellcheck.sh: needs shellcheck, podman or docker" >&2; exit 1; }
    run=("$engine" run --rm -v "$PWD":/mnt:ro -w /mnt docker.io/koalaman/shellcheck:v0.12.0)
fi
echo "ShellCheck: ${#files[@]} scripts"
"${run[@]}" -S warning -f gcc "${files[@]}"
echo "ok: no warnings"
