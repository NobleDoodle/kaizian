#!/usr/bin/env bash
# Rebrands the desktop tree in $1 (default /usr/share/omarchy) as Kaizian: every name, logo
# and command a user reads or sees. Runs after patches/apply.sh; idempotent. What code
# matches on keeps its name (paths, omarchy-* commands, OMARCHY_* variables, desktop-file
# keys), so plugins and scripts written for Omarchy go on working. The license keeps
# Omarchy's name, as MIT requires (see NOTICE).
#
#   patches/rebrand.sh [tree]            needs python3, rsvg-convert, python3-fonttools
#   SKIP_FONT=1 patches/rebrand.sh tree  (tests on a machine without fontTools)
set -Eeuo pipefail
O=${1:-/usr/share/omarchy}
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ART=${KAIZIAN_ART:-$HERE/branding/kaizian-art}
fail() { echo "kaizian rebrand: $*" >&2; exit 1; }
ok() { echo "  rebranded: $*"; }
[[ -d $O/bin && -d $O/shell ]] || fail "$O is not an Omarchy tree"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# 1. The name. "Omarchy" (and its inflections in the manual's other languages: Omarchyn,
#    Omarchys...) becomes "Kaizian" in every text file but the license. Kept: desktop-file
#    keys X-Omarchy-*, the shell's load pragma, and two identifiers in the shell's code.
KEEP='X-Omarchy-|OmarchyLoadPatch|ownedByOmarchy|runOmarchy'
mapfile -d '' files < <(grep -rIlZ --exclude='LICENSE*' --exclude-dir=.git 'Omarchy' "$O" || true)
if ((${#files[@]})); then
    perl -pi -e 's/(X-|)Omarchy(LoadPatch|-)?/$1 eq "X-" && $2 eq "-" ? "X-\x01-" : $2 eq "LoadPatch" ? "\x01LoadPatch" : "Kaizian".($2 \/\/ "")/ge;
                 s/(ownedBy|run)Kaizian/$1\x01/g;
                 s/\x01/Omarchy/g' "${files[@]}"
fi
left=$(grep -rIn --exclude='LICENSE*' --exclude-dir=.git 'Omarchy' "$O" | grep -Ev "$KEEP" || true)
[[ -z $left ]] || { printf '%s\n' "$left" | head -5 >&2; fail "\"Omarchy\" is still shown somewhere"; }
ok "the name, in ${#files[@]} files"

# 2. Commands and paths in what people read: the manual, the shell's and the command line's
#    text (values only, not the keys code looks them up by), launcher entries and the
#    commands' own help. kaizian and kaizian-* run the same commands (chroot/desktop.sh links
#    them), and ~/.config/kaizian is the config folder (a link to ~/.config/omarchy).
read -r -d '' PROSE <<'PERL' || true
sub prose {
    my $t = shift;
    $t =~ s{~/\.config/omarchy\b}{~/.config/kaizian}g;
    $t =~ s{(?<![\w/.~@\\-])omarchy-(?=[a-z])}{kaizian-}g;
    $t =~ s{(?<![\w/.~@\\-])omarchy(?= [a-z])}{kaizian}g;
    $t =~ s{`omarchy`}{`kaizian`}g;
    return $t;
}
PERL
mapfile -d '' manual < <(find "$O/manual" -name '*.md' -print0 2>/dev/null)
((${#manual[@]})) && perl -pi -e "$PROSE"' $_ = prose($_) unless /\]\(|https?:/;' "${manual[@]}"
# Links keep their targets: a line with a link gets only the text outside it rewritten.
((${#manual[@]})) && perl -pi -e "$PROSE"' if (/\]\(|https?:/) { my @p = split /(\]\([^)]*\)|https?:\S+)/; $_ = join "", map { /^(\]\(|https?:)/ ? $_ : prose($_) } @p; }' "${manual[@]}"
mapfile -d '' i18n < <(find "$O/default/i18n" -name '*.json' -print0 2>/dev/null)
((${#i18n[@]})) && perl -pi -e "$PROSE"' if (/^(\s*"([^"]*)"\s*:\s*")(.*)$/s && $2 !~ /^(action|exec|command|icon|iconFont)$/) { $_ = $1 . prose($3); }' "${i18n[@]}"
mapfile -d '' apps < <(find "$O/applications" -name '*.desktop' -print0 2>/dev/null)
((${#apps[@]})) && perl -pi -e "$PROSE"' s/^((?:Generic)?Name(?:\[[^]]*\])?=|Comment(?:\[[^]]*\])?=)(.*)$/$1 . prose($2)/e;' "${apps[@]}"
mapfile -d '' bins < <(find "$O/bin" -maxdepth 1 -type f -print0)
perl -pi -e "$PROSE"' s/^(# omarchy:(?:summary|args|examples)=)(.*)$/$1 . prose($2)/e; s/^(\s*echo "Usage: )omarchy/$1kaizian/;' "${bins[@]}"
ok "command names in the manual, menus, help and launcher entries"

# 3. The logos. Terminal art (About, screensaver, first-boot setup), the shell's startup
#    cover, the app icon, and the mark in the icon font (the bar's menu button and the
#    shell's own notifications).
# Each drawn aside first: a failed drawing must not leave an empty logo behind.
"$ART" ascii lockup > "$tmp/logo.txt"
"$ART" ascii mark > "$tmp/icon.txt"
"$ART" svg mark 512 512 > "$tmp/logo.svg"
"$ART" mark 512 "$tmp/icon.png"
for f in logo.txt icon.txt logo.svg icon.png; do
    [[ -s $tmp/$f ]] || fail "$f came out empty"
    install -m 0644 "$tmp/$f" "$O/$f"
done
f=$O/default/splash/ui/Logo.qml
[[ -f $f ]] || fail "Logo.qml is gone upstream"
# The startup cover's logo: the neon カ and the wordmark, colored from the theme's accent.
grep -q 'property color color' "$f" || fail "Logo.qml no longer takes a color: recheck startup-cover.qml"
"$ART" qml-logo > "$tmp/Logo.qml"
grep -q 'property color color' "$tmp/Logo.qml" || fail "kaizian-art qml-logo: no Logo.qml"
install -m 0644 "$tmp/Logo.qml" "$f"
ok "logo.txt, icon.txt, logo.svg, icon.png, the startup cover's neon logo"
if [[ ${SKIP_FONT:-} != 1 ]]; then
    "$ART" glyph-json > "$tmp/mark.json"
    python3 "$HERE/patches/rebrand-font.py" "$O/default/fonts/omarchy/omarchy.ttf" "$tmp/mark.json" ||
        fail "icon font: the mark did not go in"
fi

# 4. Boot and shutdown pictures are Kaizian's own, drawn for the display by kaizian-art-sync:
#    the theme no longer repaints them (its writer would put Omarchy's icon back), and the
#    shutdown cover shows the card pixel for pixel, as plymouthd does (DeviceScale=1).
f=$O/bin/omarchy-theme-set-splash
grep -q '^# Kaizian: the boot splash' "$f" ||
    perl -0pi -e 's/\nSYSTEM_COPY=/\n# Kaizian: the boot splash and shutdown card are drawn by kaizian-art-sync, not the theme.\nexit 0\n\nSYSTEM_COPY=/' "$f"
grep -q '^exit 0$' "$f" || fail "omarchy-theme-set-splash not disabled"
f=$O/shell/services/ShutdownCover.qml
grep -q 'Kaizian: plymouthd runs at device scale 1' "$f" ||
    perl -0pi -e 's/(function plymouthDeviceScale\(width, height, mmWidth, mmHeight\) \{\n)/$1    return 1  \/\/ Kaizian: plymouthd runs at device scale 1 (plymouthd.conf)\n/' "$f"
grep -q 'Kaizian: plymouthd runs at device scale 1' "$f" || fail "ShutdownCover.qml: device scale not pinned"
ok "splash and shutdown card left to kaizian-art-sync"

# 5. About: the OS line names Kaizian's own version, not Omarchy's, and has the mark at the
#    code only our icon font has (rebrand-font.py): at U+E900 terminals find COBOL's logo.
f=$O/etc/fastfetch/config.jsonc
if [[ -f $f ]]; then
    perl -pi -e 's/"text": "version=\$\(omarchy-version\) && echo \\"Kaizian \$version\\""/"text": ". \/etc\/os-release && echo \\"\$NAME \$VERSION\\""/' "$f"
    grep -q 'os-release' "$f" || fail "fastfetch: OS line not replaced"
    perl -CSD -pi -e 's/(?:\x{E900}|\\ue900)(?= OS")/\x{10CA00}/i' "$f"
    grep -q $'\xf4\x8c\xa8\x80 OS"' "$f" || fail "fastfetch: the OS line's icon not replaced"
    ok "About's OS line"
fi

# 6. The themes: no wallpapers with Omarchy's name or logo, no Anduril Bluechip theme, and a
#    migration for people who use one of them. The wallpapers of an image build are only
#    downloaded later: desktop_fetched runs themes.sh again.
bash "$HERE/patches/themes.sh" "$O" || fail "the themes"
[[ -d $O/migrations ]] || fail "migrations/ is gone upstream"
install -m 0644 -t "$O/migrations" "$HERE"/files/migrations/*.sh
ok "themes"
echo "kaizian rebrand: done for $O"
