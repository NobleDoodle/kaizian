#!/usr/bin/env bash
# Every default-app installer (browsers, terminals, editors, shells, agents, dictation),
# run for real on a throwaway copy of an installed Kaizian test machine: a writable btrfs
# snapshot of its root (no /home), with this checkout's package layer, patches, commands
# and built extras laid over it, in a memory-capped container. Nothing touches the running
# system or anyone's home; the snapshot is deleted afterwards (KEEP=1 keeps it).
#
#   sudo bash tests/installers-test.sh [group...]      on the test machine, from ~/kaizian
#   groups: browsers files terminals editors shells dictation agents (default: all)
#   ONLY="opt ..." runs only those options (e.g. ONLY="ghostty kitty" ... terminals)
# Results: out/installers/summary.txt and one log per option.
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }
[[ -f /etc/kaizian/image ]] || { echo "not a Kaizian install" >&2; exit 1; }
ROOT=/var/tmp/kz-installers-root
RES=$REPO/out/installers
O=$ROOT/usr/share/kaizian

[[ -d $ROOT ]] && btrfs subvolume delete "$ROOT" >/dev/null
btrfs subvolume snapshot / "$ROOT" >/dev/null
trap '[[ ${KEEP:-} == 1 ]] || btrfs subvolume delete "$ROOT" >/dev/null 2>&1 || true' EXIT
echo "throwaway root: $ROOT"

# This checkout's pieces, as the image build installs them.
rsync -a --delete --no-owner --no-group --exclude='/themes/*/backgrounds' --exclude='/default/agents/skills/kaizian*' "$REPO/base/" "$O/"
install -D -m 0644 "$REPO/pkg/lib.sh" "$ROOT/usr/share/kaizian/pkg/lib.sh"
install -m 0644 "$REPO"/packages/{kaizian-catalog,upstream-names,kaizian-desktop}.list "$ROOT/usr/share/kaizian/pkg/"
install -m 0755 "$REPO"/pkg/bin/kaizian-pkg-* "$O/bin/"
rm -rf "$ROOT/usr/share/kaizian/pkg/repos" "$ROOT/usr/share/kaizian/pkg/install"
install -D -m 0644 -t "$ROOT/usr/share/kaizian/pkg/repos" "$REPO"/pkg/repos/*.repo
install -D -m 0755 -t "$ROOT/usr/share/kaizian/pkg/install" "$REPO"/pkg/install/*.sh
install -D -m 0755 "$REPO/bin/yazi-filemanager1" "$ROOT/usr/share/kaizian/yazi-filemanager1"
install -D -m 0644 -t "$ROOT/usr/share/kaizian/profile" "$REPO"/files/shell/kaizian.fish "$REPO"/files/shell/kaizian.zsh
install -D -m 0755 "$REPO/bin/kaizian-browser-wrap" "$ROOT/usr/local/sbin/kaizian-browser-wrap"
printf 'DPkg::Post-Invoke { "if [ -x /usr/local/sbin/kaizian-browser-wrap ]; then /usr/local/sbin/kaizian-browser-wrap --all || true; fi"; };\n' \
    > "$ROOT/etc/apt/apt.conf.d/80kaizian-browser-wrap"
for f in "$O"/bin/kaizian-*; do
    n=${f##*/}; [[ -e $ROOT/usr/bin/$n ]] || ln -s "$f" "$ROOT/usr/bin/$n"
done
while read -r piece; do   # the pieces extras/build.sh still lists, as the image takes them
    if [[ -d $REPO/out/extras/$piece/root ]]; then cp -a "$REPO/out/extras/$piece/root/." "$ROOT/"; fi
done < <(bash "$REPO/extras/build.sh" --names)
# No snapshots from inside the copy (apt-snapper), no boot-menu refresh.
grep -lrs snapper "$ROOT/etc/apt/apt.conf.d/" | xargs -r rm -f
install -m 0755 "$REPO/tests/installers-inside.sh" "$ROOT/root/installers-inside.sh"

rm -rf "$RES"; mkdir -p "$RES"
echo "running: ${*:-all groups} (log per option in $RES)"
podman run --rm --network host --memory=8g --memory-swap=8g \
    -v "$RES:/results" --env "groups=$*" --env "ONLY=${ONLY:-}" \
    --rootfs "$ROOT" /bin/bash -c 'bash /root/installers-inside.sh $groups'
chown -R "$(stat -c %u "$REPO")":"$(stat -c %g "$REPO")" "$RES"
echo "summary: $RES/summary.txt"
grep -c '^PASS' "$RES/summary.txt" | sed 's/^/passed: /'
grep -c '^FAIL' "$RES/summary.txt" | sed 's/^/failed: /' || true
