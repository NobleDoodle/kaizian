#!/usr/bin/env bash
# The provenance stamps of debs/lib.sh, in a scratch git repository: a package records the
# commit of its own inputs, so a commit elsewhere leaves it (and the package's bytes) alone; a
# pinned package whose recipe or pins changed without a new version is refused.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d -t kz-debs-stamps.XXXXXX)
# shellcheck source=lib.sh
. "$HERE/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT
REPO=$T/repo
die() { echo "die: $*" >&2; exit 1; }
# shellcheck source=../debs/lib.sh
. "$HERE/debs/lib.sh"

n=0 fails=0
is() {   # is <what> <expected> <actual>
    n=$((n + 1))
    if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
g() { git -C "$REPO" "$@"; }
commit() {   # commit <message>: everything, a minute after the last commit
    local t
    t=$((1765000000 + 60 * ($(g rev-list --count HEAD 2>/dev/null || echo 0) + 1)))
    g add -A
    GIT_AUTHOR_DATE="@$t +0000" GIT_COMMITTER_DATE="@$t +0000" g commit -qm "$1"
    g rev-parse HEAD
}
set_line() { sed -i "s|^$2=.*|$2=$3|" "$REPO/$1"; }   # set_line <file> <name> <value>

mkdir -p "$REPO"/debs/recipes/hyprbars/patches "$REPO"/debs/recipes/kaizian-archive-keyring "$REPO"/extras "$REPO"/plugins/demo/controller
g init -q; g config user.name test; g config user.email test@example.invalid
cat > "$REPO/debs/versions.env" <<'EOF'
HYPRLAND_BP_VERSION=0.55.2
HYPRLAND_BP_SNAPSHOT=20260604T204126Z
HYPRBARS_COMMIT=3aa21f2
HYPRBARS_UPSTREAM=0.55.2
HYPRBARS_DATE=20260512
HYPRBARS_REV=7
KEYRING_UPSTREAM=2026.12
KEYRING_REV=1
KAIZIAN_KEY_FPR="AAAA"
EOF
echo rules > "$REPO/debs/recipes/hyprbars/rules"
echo key > "$REPO/debs/recipes/kaizian-archive-keyring/key.asc"
cat > "$REPO/extras/build.sh" <<'EOF'
PIECES=(
  "demo-controller|1.0.0|repo:plugins/demo|controller"
  "ttfx|0.5.1|https://example.invalid/ttfx.tar.gz|abc"
  "tzupdate|3.1.0|https://example.invalid/tzupdate.tar.gz|def"
)
EOF
printf '%s\n' "demo-controller  demo-controller  1  net  Demo" "ttfx  ttfx  1  utils  Text effects" "tzupdate  tzupdate  1  admin  Time zone" > "$REPO/debs/extras.list"
echo 'fn main() {}' > "$REPO/plugins/demo/controller/main.rs"
echo readme > "$REPO/plugins/demo/README.md"
first=$(commit "everything")

is "stamp: time and short commit, epoch, commit" "$(date -u -d @1765000060 +%Y%m%d%H%M%S).${first:0:7} 1765000060 $first" "$(stamp debs)"
is "hyprbars records its version's commit" "$first" "$(pinned_commit HYPRBARS debs/recipes/hyprbars HYPRLAND)"
is "the keyring records its version's commit" "$first" "$(pinned_commit KEYRING debs/recipes/kaizian-archive-keyring KAIZIAN_KEY)"
is "an extra records its pin's commit" "$first" "$(piece_commit ttfx)"

echo other > "$REPO/README.md"; commit "elsewhere" >/dev/null
is "a commit elsewhere leaves hyprbars' commit" "$first" "$(pinned_commit HYPRBARS debs/recipes/hyprbars HYPRLAND)"
is "a commit elsewhere leaves an extra's commit" "$first" "$(piece_commit ttfx)"

echo patch > "$REPO/debs/recipes/hyprbars/patches/fix.patch"; commit "a patch, no new version" >/dev/null
out=$( (pinned_commit HYPRBARS debs/recipes/hyprbars HYPRLAND) 2>&1 || true)
is "a changed patch without a new version is refused" "yes" "$([[ $out == *"raise HYPRBARS_REV"* ]] && echo yes || echo "no: $out")"
set_line debs/versions.env HYPRBARS_REV 8; raised=$(commit "hyprbars 8")
is "raising the revision makes it the recorded commit" "$raised" "$(pinned_commit HYPRBARS debs/recipes/hyprbars HYPRLAND)"

set_line debs/versions.env HYPRLAND_BP_SNAPSHOT 20260701T000000Z; commit "another Hyprland" >/dev/null
out=$( (pinned_commit HYPRBARS debs/recipes/hyprbars HYPRLAND) 2>&1 || true)
is "a new Hyprland pin without a new version is refused" "yes" "$([[ $out == *"raise HYPRBARS_REV"* ]] && echo yes || echo "no: $out")"
is "the keyring is not hyprbars': its commit stays" "$first" "$(pinned_commit KEYRING debs/recipes/kaizian-archive-keyring KAIZIAN_KEY)"

set_line debs/versions.env KAIZIAN_KEY_FPR '"BBBB"'; commit "another key" >/dev/null
out=$( (pinned_commit KEYRING debs/recipes/kaizian-archive-keyring KAIZIAN_KEY) 2>&1 || true)
is "a new key without a new keyring version is refused" "yes" "$([[ $out == *"raise KEYRING_REV"* ]] && echo yes || echo "no: $out")"

sed -i 's/^tzupdate  tzupdate  1/tzupdate  tzupdate  2/' "$REPO/debs/extras.list"; tz=$(commit "tzupdate rev 2")
is "another piece's line leaves an extra's commit" "$first" "$(piece_commit ttfx)"
is "its own list line moves it" "$tz" "$(piece_commit tzupdate)"
sed -i 's#"ttfx|0.5.1|#"ttfx|0.5.2|#' "$REPO/extras/build.sh"; ttfx=$(commit "ttfx 0.5.2")
is "its own pin moves it" "$ttfx" "$(piece_commit ttfx)"

echo 'fn main() { }' > "$REPO/plugins/demo/controller/main.rs"; src=$(commit "the controller")
echo more > "$REPO/plugins/demo/README.md"; commit "the plugin's readme" >/dev/null
is "a piece from this checkout follows its sources" "$src" "$(piece_commit demo-controller plugins/demo/controller)"

# debs/ci-pieces.sh over the same history: what CI's package build rebuilds.
mkdir -p "$REPO/debs"; cp "$HERE/debs/ci-pieces.sh" "$REPO/debs/"; base=$(commit "ci-pieces")
pieces() { (cd "$REPO" && bash debs/ci-pieces.sh "$@" | paste -sd' '); }
is "ci-pieces: nothing between a commit and itself" "" "$(pieces "$base" "$base")"
is "ci-pieces: a new pin and a new list line" "tzupdate ttfx" "$(pieces "$first" "$ttfx" | tr ' ' '\n' | sort -r | paste -sd' ')"
is "ci-pieces: a change to a checkout piece's sources" "demo-controller" "$(pieces "$ttfx" "$src")"
is "ci-pieces: not to its folder's other files" "" "$(pieces "$src" "$base")"

echo "$n checks, $fails failed"
((fails == 0))
