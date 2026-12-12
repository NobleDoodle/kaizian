#!/usr/bin/env bash
# Checks the wallpapers installed for the themes in $1 (default /usr/share/kaizian) during
# desktop_fetched (chroot/desktop.sh): Kaizian's set (NobleDoodle/kaizian-wallpapers) carries
# no Omarchy branding, so nothing is deleted here any more; a release that brought a branded
# file or the Anduril Bluechip theme back fails the build, and so does a theme left with no
# wallpaper. --fetched adds that last check (Kaizian's own themes arrive later, with theirs).
#
#   chroot/clean-themes.sh [tree [--fetched]]
set -Eeuo pipefail
O=${1:-/usr/share/kaizian}
FETCHED=${2:-}
fail() { echo "kaizian themes: $*" >&2; exit 1; }
[[ -d $O/themes ]] || fail "$O has no themes"

left=$(find "$O/themes" \( -iname '*anduril*' -o -iname '*bluechip*' -o -path '*/backgrounds/*' -iname '*omarchy*' \) -print)
[[ -z $left ]] || { printf '%s\n' "$left" >&2; fail "still in the themes"; }
if [[ $FETCHED == --fetched ]]; then
    for t in "$O"/themes/*/; do
        # Kaizian's own themes arrive later (defaults_themes), with their wallpapers.
        [[ -d $t/backgrounds ]] || fail "$(basename "$t") has no wallpapers"
        [[ -n $(find "$t/backgrounds" -maxdepth 1 -type f -size +8k \( -name '*.webp' -o -name '*.jpg' -o -name '*.png' \) -print -quit) ]] ||
            fail "$(basename "$t") has no wallpaper left"
    done
fi

# The theming guide's example of a theme made for one computer.
f=$O/docs/theming.md
if [[ -f $f ]]; then
    perl -pi -e 's/; `themes\/anduril-bluechip\/hardware` holds `anduril,bluechip`\././' "$f"
    ! grep -q 'anduril-bluechip' "$f" || fail "docs/theming.md still names the Anduril Bluechip theme"
fi
echo "  themes: no Omarchy wallpapers, no Anduril Bluechip"
