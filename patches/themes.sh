#!/usr/bin/env bash
# Takes Omarchy's branding out of the themes in the tree $1 (default /usr/share/omarchy): the
# wallpapers that show its name or logo, and the Anduril Bluechip theme (the support for that
# laptop stays). Idempotent. Runs twice in an image build: from patches/rebrand.sh, for the
# tree, and from desktop_fetched (chroot/desktop.sh) once the wallpapers are downloaded, then
# with their release: every wallpaper on the list must be there, and the release must be the
# one that was looked through. People already using one of them: files/migrations.
#
#   patches/themes.sh [tree [wallpaper-release]]
set -Eeuo pipefail
O=${1:-/usr/share/omarchy}
RELEASE=${2:-}
fail() { echo "kaizian themes: $*" >&2; exit 1; }
[[ -d $O/themes ]] || fail "$O has no themes"

# omarchy-themes-backgrounds release whose every picture was looked at. A newer one: look at
# what it adds or changes (names do not tell: the last three here), update the list, then this.
REVIEWED=2026.12.01
BRANDED=(
    catppuccin/omarchy.webp
    catppuccin-latte/omarchy.webp
    ethereal/omarchy.webp
    everforest/omarchy.webp
    flexoki-light/2-omarchy.webp
    gruvbox/omarchy.webp
    hackerman/omarchy.webp
    jade-horse/omarchy.webp
    kanagawa/omarchy.webp
    lumon/omarchy.webp
    lupine/06-omarchy.webp
    matte-black/omarchy.webp
    miasma/omarchy.webp
    nord/omarchy.webp
    retro-82/omarchy.webp
    ristretto/omarchy.webp
    rose-pine/omarchy.webp
    rose-pine/3-omarchy-plants.webp
    tokyo-night/omarchy.webp
    vantablack/omarchy.webp
    white/omarchy.webp
    lumon/02-opinions-equally.webp      # Omarchy's logo and name
    tokyo-night/6-oma-cityscape.jpg     # the "Oma" mark over a city
    tokyo-night/7-oma.webp              # the "Oma" mark
)

if [[ -n $RELEASE ]]; then
    [[ $RELEASE == "$REVIEWED" ]] ||
        fail "wallpapers $RELEASE were not looked through for Omarchy's logo (last: $REVIEWED): see REVIEWED in $0"
    for w in "${BRANDED[@]}"; do
        [[ -f $O/themes/${w%%/*}/backgrounds/${w#*/} ]] || fail "$w is gone upstream: recheck that theme's wallpapers"
    done
fi

rm -rf "$O/themes/anduril-bluechip"
for w in "${BRANDED[@]}"; do rm -f "$O/themes/${w%%/*}/backgrounds/${w#*/}"; done

left=$(find "$O/themes" \( -iname '*anduril*' -o -iname '*bluechip*' -o -path '*/backgrounds/*' -iname '*omarchy*' \) -print)
[[ -z $left ]] || { printf '%s\n' "$left" >&2; fail "still in the themes"; }
if [[ -n $RELEASE ]]; then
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
