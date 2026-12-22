#!/usr/bin/env bash
# The image's copy of Kaizian's plugins (chroot/defaults.sh defaults_plugins) keeps what they
# run and leaves out what they don't (PLUGIN_NOT_RUN): every manifest entry point is still
# there, a LICENSE stays, and no README, docs, sources or development files are left.
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d -t kz-plugin-copy.XXXXXX)
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT
die() { echo "plugin-copy: $*" >&2; exit 1; }

# The tracked plugin files, without tests, as the image's tree has them (lib/tree-files.sh).
mkdir -p "$T/tree" "$T/out"
git -C "$REPO" ls-files -z -- plugins ':(exclude,glob)**/tests/**' | tar -C "$REPO" --null -T - -cf - | tar -C "$T/tree" -xf -
eval "$(sed -n '/^PLUGIN_NOT_RUN=/,/)$/p; /^defaults_plugins() {/,/^}/p' "$REPO/chroot/defaults.sh")"
[[ $(type -t defaults_plugins) == function && ${#PLUGIN_NOT_RUN[@]} -gt 0 ]] || die "defaults_plugins or PLUGIN_NOT_RUN not found in chroot/defaults.sh"
HERE=$T/tree KAIZIAN=$T/out defaults_plugins

n=0 fails=0
check() { n=$((n + 1)); if eval "$2"; then :; else echo "FAIL  $1"; fails=$((fails + 1)); fi; }
for src in "$T"/tree/plugins/*/; do
    id=$(basename "$src"); dst=$T/out/plugins/$id
    while IFS= read -r ep; do
        check "$id: entry point $ep is copied" '[[ -e $dst/$ep ]]'
    done < <(jq -r '.entryPoints[]' "$dst/manifest.json")
    [[ ! -f $src/LICENSE ]] || check "$id: LICENSE is copied" '[[ -f $dst/LICENSE ]]'
    for f in "${PLUGIN_NOT_RUN[@]}"; do
        check "$id: $f is left out" '[[ ! -e $dst/$f ]]'
    done
done
echo "$n checks over $(find "$T/out/plugins" -mindepth 1 -maxdepth 1 | wc -l) plugins, $fails failed"
((fails == 0))
