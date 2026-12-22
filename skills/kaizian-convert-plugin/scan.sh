#!/usr/bin/env bash
# scan.sh <plugin-dir>: what in an Omarchy shell plugin won't work on Kaizian (Debian 13:
# Qt 6.8, Quickshell 0.3.0, Hyprland 0.55, bash 5.2, apt). Read-only.
#
# Prints one line per finding, "[CATEGORY] file:line: text", then a count per category and
# where in SKILL.md each is fixed. Exit 0 when nothing was found, 1 when something was,
# 2 on bad usage. A finding is a place to look, not proof of a bug: read each one.
set -uo pipefail

dir=${1:-}
[[ -n $dir && -d $dir ]] || { echo "usage: scan.sh <plugin-dir>" >&2; exit 2; }
dir=$(cd "$dir" && pwd)
KAIZIAN_PATH=${KAIZIAN_PATH:-/usr/share/kaizian}

declare -A count=()
total=0

# Text files only, outside .git and node_modules.
mapfile -t files < <(find "$dir" -type f \( -path '*/.git/*' -o -path '*/node_modules/*' \) -prune -o \
    -type f -print | while read -r f; do grep -Iq . "$f" 2>/dev/null && printf '%s\n' "$f"; done)
code_files=() qml_files=() shell_files=()
for f in "${files[@]}"; do
    if [[ $f == *.sh ]] || grep -qE '^#!.*\b(ba)?sh\b' < <(head -n1 "$f" 2>/dev/null); then shell_files+=("$f"); fi
    case $f in
        *.md | *.txt | */LICENSE* | */CHANGELOG*) ;;
        *) code_files+=("$f") ;;
    esac
    [[ $f == *.qml ]] && qml_files+=("$f")
done

hit() {   # hit <category> <regex> [file...]: report grep -nE matches
    local cat=$1 re=$2; shift 2
    (($#)) || return 0
    local line
    while IFS= read -r line; do
        [[ -n $line ]] || continue
        printf '[%s] %s\n' "$cat" "${line#"$dir"/}"
        count[$cat]=$((${count[$cat]:-0} + 1)); total=$((total + 1))
    done < <(grep -nHE -- "$re" "$@" 2>/dev/null | cut -c1-220)
}

# Qt 6.9+ QML on Qt 6.8.
hit QT68 '\bRectangularShadow\b|\bSearchField\b|delegateModelAccess|\bQt\.labs\.synchronizer\b' "${qml_files[@]}"
for f in "${qml_files[@]}"; do
    grep -qE '\bDelegate(Chooser|Choice)\b' "$f" && ! grep -q '^import Qt.labs.qmlmodels' "$f" &&
        hit QT68 '^import QtQml\.Models' "$f"
done
js_files=(); for f in "${code_files[@]}"; do [[ $f != *.js ]] || js_files+=("$f"); done
hit QT68 '\b(var|let|const)[[:space:]]+native\b|\bnative\.(width|height|x|y)\b' "${qml_files[@]}" "${js_files[@]}"

# Hyprland newer than 0.55, and legacy hyprctl forms on a Lua config.
hit HYPR 'hl\.dsp\.workspace\.change_id|workspace\.special_active|monitor\.reserved|disable_when_only|hl\.is_key_down|stableid:' "${code_files[@]}"
hit HYPR 'hyprctl[^|;&]*[[:space:]]keyword[[:space:]]|hyprctl[^|;&]*[[:space:]]dispatch[[:space:]]+[a-z]' "${code_files[@]}"
hit HYPR '"keyword"[[:space:]]*,|"dispatch"[[:space:]]*,[[:space:]]*"[a-z]' "${qml_files[@]}"
hit HYPR 'hl\.monitor\(' "${code_files[@]}"

# bash 5.3 syntax on bash 5.2.
hit BASH53 '\$\{[[:space:]|]|\bGLOBSORT\b|\bsource[[:space:]]+-p\b|\bBASH_TRAPSIG\b' "${shell_files[@]}"

# Arch package management and boot tooling.
hit ARCH '\b(pacman|yay|paru|makepkg|expac|paccache|pactree|checkupdates|archlinux-keyring|mkinitcpio|limine-mkinitcpio|limine-update|reflector)\b' "${code_files[@]}"

# Arch paths and PAM names that are different on Debian.
hit DEBIAN '/usr/lib/(security|qt6?/(qml|plugins)|qt/(qml|plugins)|libpam|udev/rules)|system-local-login|system-auth|system-login|/usr/bin/python([^3]|$)|\bplymouth-set-default-theme[^|]*-R\b' "${code_files[@]}"

# kaizian-* commands that still call Arch tools on the tree in use (none on current Kaizian).
if [[ -d $KAIZIAN_PATH/bin ]]; then
    mapfile -t unported < <(grep -lE '\b(pacman|yay|paru|makepkg|expac)\b' "$KAIZIAN_PATH"/bin/kaizian-* 2>/dev/null |
        sed 's|.*/||' | grep -v '^kaizian-pkg-')
    if ((${#unported[@]})); then
        # A plugin may call either name: kaizian-<x>, or the omarchy-<x> compatibility link.
        re=$(printf '%s|' "${unported[@]#kaizian-}"); re="\\b(kaizian|omarchy)-(${re%|})\\b"
        hit UNPORTED "$re" "${code_files[@]}"
    fi
fi

# Omarchy apps not on Kaizian yet.
hit APPS '\b(folio|omaview|omacut|monologue|fantasi|flowtunes|cliamp|playwright-cli)\b' "${code_files[@]}"

# Things Kaizian does its own way.
hit KAIZIAN '"clonedFrom"[[:space:]]*:[[:space:]]*"omarchy\.lock"|(kaizian|omarchy)-shell[^"]*\bsettings\b|"(kaizian|omarchy)-shell",[[:space:]]*"settings"' "${code_files[@]}"

# Qt 6.8's own parser, where it is installed (qt6-declarative-dev-tools).
qmlformat=""
for c in qmlformat /usr/lib/qt6/bin/qmlformat; do command -v "$c" >/dev/null 2>&1 && { qmlformat=$c; break; }; done
if [[ -n $qmlformat ]]; then
    for f in "${qml_files[@]}"; do
        out=$("$qmlformat" "$f" 2>&1 >/dev/null) || {
            printf '[PARSE] %s: %s\n' "${f#"$dir"/}" "$(grep -m1 . <<<"$out" | cut -c1-160)"
            count[PARSE]=$((${count[PARSE]:-0} + 1)); total=$((total + 1))
        }
    done
else
    echo "(qmlformat not installed: sudo apt install qt6-declarative-dev-tools, for Qt 6.8's own parse check)"
fi

echo
echo "${#qml_files[@]} QML files, ${#code_files[@]} code files scanned in $dir"
if ((total == 0)); then
    echo "Nothing found. Still render it with: kaizian agent look plugin $dir"
    exit 0
fi
declare -A where=(
    [QT68]="Qt 6.8" [PARSE]="Qt 6.8" [HYPR]="Hyprland 0.55" [BASH53]="bash 5.2"
    [ARCH]="Packages and boot" [DEBIAN]="Debian paths and PAM" [UNPORTED]="Omarchy commands not ported"
    [APPS]="Omarchy apps" [KAIZIAN]="Kaizian's own way"
)
for c in "${!count[@]}"; do printf '  %-9s %3d   SKILL.md: %s\n' "$c" "${count[$c]}" "${where[$c]}"; done | sort
exit 1
