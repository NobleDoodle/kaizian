#!/usr/bin/env bash
# `kaizian commands --check` as on an installed system: the tree's commands (base/bin, and the
# package commands desktop_wire adds to it) plus the real files the image puts in /usr/bin
# (bin/, the apps' launchers, the kaizian-runner wrapper). Every one needs a summary. An app
# named kaizian-* with no header (Calculator, Snap, Zed, ...) is not a command at all.
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$tmp"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/tree" "$tmp/usr-bin"

cp -p "$REPO"/base/bin/* "$REPO"/pkg/bin/kaizian-pkg-* "$tmp/tree/"
# What the image installs into /usr/bin as real files (desktop_system_commands, desktop_wire,
# the apps' recipes).
cp -p "$REPO"/bin/kaizian-{channel,update,version,last-update,debug,layout,window,zones} \
    "$REPO"/apps/settings/kaizian-settings "$REPO"/apps/welcome/kaizian-welcome \
    "$REPO"/apps/lockscreen/kaizian-lockscreen "$tmp/usr-bin/"
# The wrapper chroot/defaults.sh writes (defaults_runner).
sed -n "/cat > \/usr\/bin\/kaizian-runner <<'SH'/,/^SH\$/p" "$REPO/chroot/defaults.sh" | sed '1d;$d' > "$tmp/usr-bin/kaizian-runner"
grep -q 'kaizian:summary=' "$tmp/usr-bin/kaizian-runner" || { echo "commands-metadata: kaizian-runner's wrapper not found in chroot/defaults.sh"; exit 1; }
# An app's binary under a kaizian-* name, and an app's shell launcher.
printf '\177ELF\2\1\1\0binary\n' > "$tmp/usr-bin/kaizian-calc"
printf '#!/bin/sh\n# Launches Zed with the theme.\nexec zed "$@"\n' > "$tmp/usr-bin/kaizian-zed"
chmod +x "$tmp"/usr-bin/*
# desktop_wire: the tree's commands linked into /usr/bin, never over a real file.
for f in "$tmp"/tree/*; do [[ -e $tmp/usr-bin/${f##*/} ]] || ln -s "$f" "$tmp/usr-bin/${f##*/}"; done

# As on an installed system: run through the /usr/bin link.
run() { KAIZIAN_SYSTEM_BIN_DIR=$tmp/usr-bin KAIZIAN_PACKAGED_BIN_DIR=$tmp/tree "$tmp/usr-bin/kaizian" "$@"; }
fail=0
out=$(run commands --check 2>&1) || { echo "$out"; fail=1; }
echo "${out##*$'\n'}"
for c in "update --help" "channel --help" "version --help" "runner --help" "settings --help" "lockscreen --help"; do
    # shellcheck disable=SC2086
    run $c >/dev/null 2>&1 || { echo "commands-metadata: 'kaizian $c' does not resolve"; fail=1; }
done
for c in calc zed; do
    [[ $(run "$c" 2>&1) == "Unknown Kaizian command"* ]] || { echo "commands-metadata: 'kaizian $c' runs an app as a command"; fail=1; }
done
((fail == 0)) && echo "commands-metadata: ok"
exit "$fail"
