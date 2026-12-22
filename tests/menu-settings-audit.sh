#!/usr/bin/env bash
# Audits the desktop tree Kaizian ships (`base/` by default): every menu row runs something that
# exists, and nothing of Arch Linux, systemd-boot, 37signals or the apps Kaizian dropped is left.
# Exits 1 on any finding. Changes nothing outside a temporary folder; needs no root.
#
#   tests/menu-settings-audit.sh                  audit base/ in this repo
#   tests/menu-settings-audit.sh --tree DIR       audit a tree already installed (/usr/share/kaizian)
#   tests/menu-settings-audit.sh --with-settings  also every command the Settings app calls
#   tests/menu-settings-audit.sh --rebaseline     lock in lower Omarchy/Arch counts (--force to raise)
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$REPO" || exit 1
BASELINE=$REPO/tests/omarchy-baseline.tsv
tree="" settings=0 failures=0 rebaseline=0 force=0
while (($#)); do
    case $1 in
        --tree) tree=${2:?--tree needs a folder}; shift ;;
        --with-settings) settings=1 ;;
        --rebaseline) rebaseline=1 ;;
        --force) force=1 ;;
        *) sed -n '2,14p' "$0"; exit 2 ;;
    esac
    shift
done

# The folder a path counts toward: base/ by its subfolder, the rest by the top folder, files at the top as ".".
ratchet_folder() { awk -F/ '{ print (NF == 1 ? "." : ($1 == "base" && NF > 2) ? $1 "/" $2 : $1) }'; }
# Migrations that take an account off an old upstream-named setup must name what they remove;
# each is listed here by name (0002: the old Emacs preset; 0004: the old Flea and Strata paths), so no other one can add names.
ratchet_exempt() { grep -vE '^(NOTICE|ROADMAP\.md|compat/.*|tests/omarchy-baseline\.tsv|base/migrations/000[24]\.sh)(:|$)'; }
# "metric<TAB>folder<TAB>count" for tracked and new (not ignored) files of the working tree.
ratchet_counts() {
    {
        git grep -Iio --untracked omarchy | ratchet_exempt | cut -d: -f1 | ratchet_folder | sed 's/^/mentions\t/'
        git ls-files -co --exclude-standard | grep -i omarchy | ratchet_exempt | ratchet_folder | sed 's/^/names\t/'
        git grep -Iow --untracked -E 'pacman|yay|makepkg|mkinitcpio' | ratchet_exempt | cut -d: -f1 | ratchet_folder | sed 's/^/arch\t/'
    } | sort | uniq -c | awk '{ printf "%s\t%s\t%d\n", $2, $3, $1 }'
}
# Lines of $1 whose count is above $2's (a folder missing from $2 counts as 0).
ratchet_compare() {
    awk -F'\t' 'NR == FNR { base[$1 FS $2] = $3; next }
        $3 > base[$1 FS $2] + 0 { printf "%s in %s: %d, was %d\n", $1, $2, $3, base[$1 FS $2] + 0 }' "$2" "$1"
}
pass() { echo "ok    $*"; }
flunk() { echo "FAIL  $*" >&2; failures=$((failures + 1)); }
# none <what> <findings>: passes when there are none
none() { if [[ -z $2 ]]; then pass "$1"; else flunk "$1:"; printf '%s\n' "$2" | cut -c1-200 | head -20 | sed 's/^/        /' >&2; fi; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$work"

if [[ -z $tree ]]; then
    tree=$REPO/base
    [[ -d $tree/bin && -d $tree/shell ]] || { echo "no base tree in $tree" >&2; exit 1; }
    pass "auditing intact in-tree base/"
fi
menu=$tree/default/kaizian/kaizian-menu.jsonc
[[ -f $menu ]] || { echo "no menu in $tree" >&2; exit 1; }

# ---- 1. The menu: every command in it is there, every package in it can be installed ----------------
cat > "$work/menu.py" <<'PY'
import json, re, shlex, sys
from pathlib import Path

tree, repo = Path(sys.argv[1]), Path(sys.argv[2])
raw = (tree / "default/kaizian/kaizian-menu.jsonc").read_text()
clean = "\n".join(l for l in raw.splitlines() if not re.match(r"^\s*//", l))
menu = json.loads(re.sub(r",(\s*[}\]])", r"\1", clean))

ours = (
    {p.name for p in (tree / "bin").iterdir()}
    | {p.name for p in (repo / "pkg/bin").glob("kaizian-pkg-*")}
    | {p.name for p in (repo / "bin").glob("kaizian-*")}
    # The apps' launchers (kaizian-settings, kaizian-welcome), installed to /usr/bin with the app.
    | {p.name for p in (repo / "apps").glob("*/kaizian-*") if p.is_file()}
    # The shell plugins' own commands (kaizian-theme-sync from Theme Sync), installed to /usr/bin with kaizian-plugins.
    | {p.name for p in (repo / "plugins").glob("*/bin/*") if p.is_file()}
    # The Try Kaizian session's own commands (iso/live/layer.sh installs them): its menu
    # rows show only there.
    | {p.name for p in (repo / "iso/live").glob("kaizian-live-*") if not p.name.endswith(".service")}
)
# kaizian-* names for the tree's commands are links desktop_wire makes.
# The old omarchy-* names are links the image keeps for each kaizian-* command (compat/).
ours |= {"omarchy" + n[len("kaizian"):] for n in ours if n.startswith("kaizian")}

# Commands from packages of the image: command -> Debian package.
DEBIAN = {
    "awk": "gawk", "cat": "coreutils", "find": "findutils", "findmnt": "util-linux", "flatpak": "flatpak",
    "getconf": "libc-bin", "grep": "grep", "hyprpicker": "hyprpicker", "pkill": "procps", "snapper": "snapper",
    "systemctl": "systemd", "uwsm-app": "uwsm", "wc": "coreutils", "xdg-terminal-exec": "xdg-terminal-exec",
    "localsend": "localsend", "nmcli": "network-manager", "powerprofilesctl": "power-profiles-daemon",
}
# From an optional package: the row's own "when" asks for it first.
GUARDED = {"dell-xps-touchpad-haptics"}
BUILTIN = {"[[", "]]", "echo", "command", "compgen", "test", "true", "false", "cd", "exec", "source", "printf", "read", ":"}
KEYWORD = {"if", "then", "elif", "else", "fi", "while", "do", "done", "for", "!", "{", "}"}
RUNS_REST = {"kaizian-launch-floating-terminal-with-presentation", "uwsm-app", "xdg-terminal-exec", "exec", "command"}


def commands(text):
    """The command words of a shell line, those inside $( ) and in quoted command lines included."""
    out = []
    text = re.sub(r"\$'(?:\\.|[^'\\])*'", "X", text)
    inner = re.findall(r"\$\(((?:[^()]|\([^()]*\))*)\)", re.sub(r"\(\((.*?)\)\)", r" \1 ", text))
    for part in inner:
        if not part.startswith("("):
            out += commands(part)
    text = re.sub(r"\$\((?:[^()]|\([^()]*\))*\)", "X", re.sub(r"\(\(.*?\)\)(?=$|\s)", "true", text))
    text = re.sub(r"\[\[.*?\]\]", "true", text)
    lexer = shlex.shlex(text, posix=True, punctuation_chars=";|&<>")
    lexer.whitespace_split = True
    lexer.commenters = ""
    start, words = True, []
    for word in list(lexer) + [";"]:
        if re.fullmatch(r"[;|&]+", word):
            if words:
                out.append(words[0])
                if words[0] in RUNS_REST:
                    rest = [w for w in words[1:] if not w.startswith("-")]
                    if rest:
                        out += commands(rest[0])
            words = []
        elif not words and (word in KEYWORD or re.match(r"^\w+=", word)):
            continue
        else:
            words.append(word)
    return out


kinds, upstream, catalog = {}, {}, set()
for line in (repo / "packages/kaizian-catalog.list").read_text().splitlines():
    f = line.split()
    if len(f) > 1 and not line.startswith("#"):
        kinds.setdefault(f[0], f[1]); catalog.add(f[0])
for line in (repo / "packages/upstream-names.list").read_text().splitlines():
    f = line.split()
    if len(f) > 1 and not line.startswith("#"):
        upstream[f[0]] = f[1]
        kinds.setdefault(f[0], "none" if f[1] == "-" else kinds.get(f[1], "unknown"))

checked, bad = set(), []
providers = (tree / "shell/plugins/menu/Menu.qml").read_text()
for key, row in menu.items():
    for field in ("when", "checked", "disabled", "action"):
        line = row.get(field, "")
        if not line:
            continue
        try:
            found = commands(line)
        except ValueError as error:
            bad.append(f"{key}: {field} does not parse as shell ({error}): {line}")
            continue
        # Every command of ours named anywhere, in a quoted line or an argument too.
        found += re.findall(r"(?<![\w./-])(?:omarchy|kaizian)-[a-z0-9-]+", line)
        for command in found:
            checked.add(command)
            if command in ours or command in DEBIAN or command in BUILTIN or command in GUARDED:
                continue
            if command.startswith("$") or command == "X" or command in kinds:   # a package's name
                continue
            if f"|{command})" in line and any(c.startswith(command + "-") for c in ours):   # a pattern
                continue
            bad.append(f"{key}: {field} runs {command}, which is nowhere")
    if row.get("target") and row["target"] not in menu:
        bad.append(f"{key}: leads to {row['target']}, which is not in the menu")
    if row.get("provider") and row["provider"] != "apps" and f'"{row["provider"]}": {{' not in providers:
        bad.append(f"{key}: no provider {row['provider']} in Menu.qml")
    if "." in key and key.rsplit(".", 1)[0] not in menu:
        bad.append(f"{key}: its parent is not in the menu")
    if not any(f in row for f in ("action", "target", "provider")) and not any(k.startswith(key + ".") for k in menu):
        bad.append(f"{key}: an empty submenu")
    if key.startswith("install."):
        text = row.get("disabled", "") + " ; " + row.get("action", "")
        names = [n for g in re.findall(r"kaizian-pkg-(?:present|add|add-curated) ([\w+. -]+)", text) for n in g.split()]
        names += [n for q, b in re.findall(r"kaizian-install-(?:and-launch|app|font) (?:'[^']*'|\S+) (?:'([^']*)'|([\w+.-]+))", text) for n in (q or b).split()]
        for name in names:
            if kinds.get(name, "unknown") in ("later", "dropped", "unknown"):
                bad.append(f"{key}: package {name} is {kinds.get(name, 'in no map')}")

# Kaizian's own rows ask by catalog name; upstream names are for third-party plugins only.
for key, row in menu.items():
    for field in ("when", "disabled", "action"):
        for g in re.findall(r"kaizian-pkg-(?:present|missing|add|add-curated|drop) ([\w+. -]+)", row.get(field, "")):
            for name in g.split():
                if name in upstream and name not in catalog:
                    bad.append(f"{key}: asks for {name} by its upstream name ({upstream[name]} in the catalog)")

ids = [k for k in menu if k.startswith("update.channel.")]
if ids != ["update.channel.stable", "update.channel.test", "update.channel.dev"]:
    bad.append(f"the channels are {ids}, not stable, test, dev")
# Every label, description and title is mirrored in the English catalog the other languages
# translate from (base/docs/i18n.md), so no row is left untranslatable.
english = json.loads((tree / "default/i18n/en/menu.json").read_text())
for key, row in menu.items():
    for field in ("label", "description", "title"):
        if field in row and english.get(key, {}).get(field) != row[field]:
            bad.append(f"{key}: its {field} is not mirrored in default/i18n/en/menu.json")
for need in ("update.kaizian", "update.kernel", "learn.kaizian", "system.snapshots", "system.snapshots.restore"):
    if need not in menu:
        bad.append(f"{need} is missing")
print(f"{len(menu)} rows, {len(checked)} commands", file=sys.stderr)
print("\n".join(dict.fromkeys(bad)))
PY
findings=$(python3 "$work/menu.py" "$tree" "$REPO" 2> "$work/count") || { cat "$work/count" >&2; flunk "the menu could not be read"; }
none "menu: every command and package exists ($(tail -n1 "$work/count"))" "$findings"

# The runner reads the same menu: what it runs by name must be there as well.
findings=$(grep -rhoE '(omarchy|kaizian)-[a-z]+(-[a-z0-9]+)*' plugins/org.kaizian.runner/{core,services,ui,bin,*.qml} 2>/dev/null | sort -u |
    while read -r c; do
        [[ -e $tree/bin/$c || -e bin/$c || -e pkg/bin/$c || -e $tree/bin/kaizian${c#omarchy} || -e pkg/bin/kaizian${c#omarchy} ]] && continue
        # Names that are not commands: list ids, layer names, its own launcher and the names it
        # gives its own windows and processes (kaizian-runner-glow, -setup, -zones).
        case $c in kaizian-action | kaizian-link | kaizian-menu | kaizian-runner | kaizian-runner-*) continue ;; esac
        echo "$c"
    done)
none "runner: every command it names exists" "$findings"

# ---- 2. and 3. What must not be left -----------------------------------------------------------------
code=("$tree/bin" "$menu" "$tree/applications" "$tree/shell/plugins/menu" "$tree/config" "$tree/default/hypr"
    "$tree/default/applications" "$tree/default/regions" "$tree/default/systemd" bin pkg/bin files plugins/org.kaizian.runner/{core,services,ui,bin})
look() { grep -rnI --exclude='*.md' "$@" 2>/dev/null | sed "s|^$tree/||"; }

none "no Arch tools in any command" \
    "$(look -wE 'pacman|pacman-(key|conf)|checkupdates|makepkg|yay|paru|aur|AUR|mkinitcpio|limine-mkinitcpio|limine-entry-tool|sbctl|bootctl|arch-chroot' "$tree/bin" "$menu" "$tree/shell/plugins/menu" bin files | grep -v 'bin/\(kaizian\|omarchy\)-\(hw-platform\|security-functions\|theme-set-gnome\):.*arch-chroot')"
none "no systemd-boot guards" "$(look -F 'systemd-boot' "$tree/bin" "$menu" "$tree/shell/plugins/menu" bin files)"
# Arch's logo glyphs (Nerd Font linux-archlinux U+F303 and Material arch U+F08C7): anything
# branded after Arch takes Debian's (U+F306, U+F08DA).
# A row with no glyph is a gap in the menu's icon column (an editor can strip private-use
# glyphs, and the runner draws them blank).
none "every menu row has an icon" "$(grep -nE '^  "[^"]+": \{"icon":""' "$menu" | cut -d: -f1-2)"
none "no Arch logo glyphs" "$(look -P '\x{F303}|\x{F08C7}' "$menu" "$tree/default/i18n" "$tree/shell" "$tree/bin" apps plugins files 2>/dev/null)"
none "no rc or edge channel" \
    "$(look -E 'channel[ ._-](set[ ._-])?(rc|edge)\b|(stable|test|dev)\|(rc|edge)\b|\b(rc|edge)\|(stable|dev)\b|kaizian-(rc|edge)\b' "$tree/bin" "$menu" "$tree/shell/plugins/menu" bin files chroot)"
none "no 37signals, no mislabeled editor" \
    "$(look -E '\bonce-bin\b|\bBasecamp\b|\bbasecamp\b|\bHEY\b|\bhey-cli\b|app\.hey\.com|37signals|Grok Build' "${code[@]}" "$tree/default/polkit"; look -F cursor-bin "$menu")"
none "no Omarchy catalog, news or log uploads" "$(look -E 'plugins\.omarchy\.org|omarchy\.org/news|logs\.omarchy\.org|omarchy\.org/discord|discord\.gg' "${code[@]}")"
none "no dropped apps in the menu, launchers, defaults or bindings" \
    "$(look -wE 'folio|omaview|omacut|hype|monologue|signed|fantasi|flowtunes|gliff|owe|cliamp|omarchy-nvim|omarchy-local-ai' "$menu" "$tree/applications" "$tree/default/applications" "$tree/default/hypr/bindings" "$tree/default/regions" | grep -v 'folio-chooser')"
none "no removed files" "$(cd "$tree" && find . \( -iname '*basecamp*' -o -name 'HEY.*' -o -name 'hey.svg*' -o -name 'omarchy-secure-boot-ca*' -o -path './default/pacman' \
    -o -path './default/libalpm' -o -path './default/initcpio' -o -name 'snapdragon-power-tuning.md' -o -path '*/tunings/*n1x' -o -path '*/tunings/*ux3607oa' \) -not -path './test/*' 2>/dev/null)"
# Kaizian's own commands ask the package layer by catalog name (upstream names are for
# third-party plugins, through packages/upstream-names.list).
none "package commands use catalog names" "$(python3 -I - "$REPO" "$tree" <<'PY'
import re, sys
from pathlib import Path
repo, tree = Path(sys.argv[1]), Path(sys.argv[2])
def names(f):
    return {l.split()[0]: l.split()[1] for l in (repo / "packages" / f).read_text().splitlines() if l.strip() and not l.startswith("#")}
catalog, upstream = names("kaizian-catalog.list"), names("upstream-names.list")
cmd = re.compile(r"kaizian-pkg-(?:add-curated|add|present|missing|drop)\b((?:\s+[a-z0-9][a-z0-9+._-]*)+)")
roots = [tree / "bin", tree / "install", repo / "bin", repo / "files", repo / "apps", repo / "pkg/install"]
for root in roots:
    for f in sorted(p for p in root.rglob("*") if p.is_file()):
        try: lines = f.read_text().splitlines()
        except Exception: continue
        for i, line in enumerate(lines, 1):
            if "Usage:" in line: continue
            for m in cmd.finditer(line):
                for n in m.group(1).split():
                    if n in upstream and n not in catalog:
                        print(f"{f}:{i}: {n} (catalog: {upstream[n]})")
PY
)"
# On-screen text says Kaizian: no translation string, menu label or alias
# names Omarchy, in any language.
none "on-screen text never says Omarchy" "$(python3 -I - "$tree" <<'PY'
import json, re, sys
from pathlib import Path
tree = Path(sys.argv[1])
def walk(v, where):
    if isinstance(v, str):
        if re.search(r"omarchy", v, re.I): print(f"{where}: {v[:100]}")
    elif isinstance(v, dict):
        for k, x in v.items(): walk(x, f"{where}:{k}")
    elif isinstance(v, list):
        for x in v: walk(x, where)
for f in sorted((tree / "default/i18n").glob("*/*.json")):
    walk(json.loads(f.read_text()), f"{f.parent.name}/{f.name}")
raw = (tree / "default/kaizian/kaizian-menu.jsonc").read_text()
for m in re.finditer(r'"(label|aliases|description)":\s*("[^"]*"|\[[^\]]*\])', raw):
    if re.search(r"omarchy", m.group(2), re.I): print(f"menu {m.group(1)}: {m.group(2)[:100]}")
PY
)"
none "sign-in goes through common-auth, SSH is ssh.service" \
    "$(look -E 'sshd\.service|is-(active|enabled)[^|;]* sshd\b|system-auth|system-local-login|(sed|tee)[^|]*/etc/pam\.d/(sudo|polkit-1)' "$tree/bin" "$menu" bin files)"

# ---- 4. Everything parses ------------------------------------------------------------------------------
findings=""
while IFS= read -r -d '' f; do
    case $(head -c 64 "$f" | tr -d '\0' | head -n1) in
        '#!'*bash*) out=$(bash -n "$f" 2>&1) ;;
        '#!/bin/sh'*) out=$(sh -n "$f" 2>&1) ;;
        '#!'*) continue ;;
        *) [[ $f == *.sh ]] && out=$(bash -n "$f" 2>&1) || continue ;;
    esac || findings+="${out:-$f}"$'\n'
done < <(find bin pkg/bin files chroot tests "$tree/bin" -type f -print0)
none "every shell script parses" "${findings%$'\n'}"

# ---- 5. Nothing personal -------------------------------------------------------------------------------
# The names come from the machine this runs on, so the test itself carries none.
mapfile -t words < <({
    id -un; getent passwd "$(id -u)" | cut -d: -f5 | cut -d, -f1 | tr ' ' '\n'; uname -n
    git config --global user.name | tr ' ' '\n'; git config --global user.email | sed 's/@.*//'
} 2>/dev/null | awk 'length($0) > 2' | grep -vixE 'root|user|kaizian|omarchy|debian|localhost|nobledoodle|claude|runner|linux' | sort -u)
mine=(bin pkg/bin files chroot packages plugins/org.kaizian.runner tests/menu-settings-audit.sh)
findings=$(for w in "${words[@]}"; do look -wiF -- "$w" "${mine[@]}"; done)
none "no personal or host names" "$findings"
# Docker's and Podman's own bridges, and whole networks (a /prefix), are nobody's address.
none "no LAN addresses" "$(look -P '(?<![\d.])(192\.168|10\.\d{1,3}|172\.(1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?![\d./])' "${mine[@]}" |
    sed -E 's/172\.17\.0\.1|10\.88\.0\.1//g' | grep -P '(192\.168|10\.\d{1,3}|172\.(1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?![\d./])')"

# ---- 6. The contract Settings relies on ------------------------------------------------------------------
findings=""
want() { [[ $2 == "$3" ]] || findings+="$1: got '$2', expected '$3'"$'\n'; }
export KAIZIAN_ROOT=$work/root
if ((EUID)); then
    mkdir -p "$KAIZIAN_ROOT"
    want "list" "$(bash bin/kaizian-channel list | paste -sd' ')" "stable test dev"
    want "current, nothing set" "$(bash bin/kaizian-channel)" stable
    SUITE=trixie bash bin/kaizian-channel write dev
    want "current" "$(bash bin/kaizian-channel current)" dev
    want "suites" "$(sed -n 's/^Suites: //p' "$KAIZIAN_ROOT/etc/apt/sources.list.d/kaizian.sources")" "trixie-kaizian-dev trixie-kaizian-security"
    rm "$KAIZIAN_ROOT/etc/kaizian/channel"
    want "current, from the apt source" "$(bash bin/kaizian-channel current)" dev
    for c in rc edge "" main; do bash bin/kaizian-channel set "$c" >/dev/null 2>&1 && findings+="set '$c' was accepted"$'\n'; done
fi
unset KAIZIAN_ROOT
want "the outer snapshot guard" "$(KAIZIAN_SNAPPER_OUTER=1 bash -x files/apt-snapper pre 2>&1 | grep -c snapper)" 0
grep -q '/etc/kaizian/image' chroot/system.sh || findings+="system_seal writes no /etc/kaizian/image"$'\n'
none "kaizian-channel and the snapshot guard keep the contract" "${findings%$'\n'}"

# ---- 7. The Settings app ----------------------------------------------------------------------------------
if ((settings)); then
    # icon_previews.py runs nothing: its omarchy-*/kaizian-* words are icon names.
    findings=$(grep -rnoP --exclude=icon_previews.py '(?<![\w./-])(?:omarchy|kaizian)-[a-z]+(?:-[a-z0-9]+)*(?![\w-])' apps/settings/{bin,lib,sections,*.qml} |
        while IFS=: read -r f n c; do
            [[ -e $tree/bin/$c || -e bin/$c || -e pkg/bin/$c || -e files/$c || -e apps/settings/$c || -e $tree/bin/kaizian${c#omarchy} ]] && continue
            # Only where a command stands; the rest are ids, files, layer namespaces and package names.
            line_text=$(sed -n "${n}p" "$f")
            grep -qv 'WlrLayershell\.namespace' <<< "$line_text" &&
                grep -qP "(capture\w*|run|exec|command|terminal|\\\$\(|[\"'\[;&|]|then|do)\s*[\"']?$c\b" <<< "$line_text" && echo "$f:$n: $c"
        done)
    none "Settings: every command it calls exists" "$findings"
fi

# ---- 8. The Omarchy and Arch ratchet ----------------------------------------------------------------------
# Per folder, counts may only go down: Omarchy mentions, paths named omarchy, and pacman/yay/makepkg/
# mkinitcpio words, against tests/omarchy-baseline.tsv. NOTICE, the roadmap and the compatibility
# shim (compat/) are exempt. Only for this repo, not an installed --tree.
if [[ $tree == "$REPO/base" ]]; then
    # The shim links an old name only to a command that exists: a deleted command takes its row along.
    findings=$(grep -v '^#' compat/commands.list | grep . | while read -r old; do
        c=kaizian-${old#*-}
        [[ -e $tree/bin/$c || -e bin/$c || -e pkg/bin/$c ]] || compgen -G "apps/*/$c" >/dev/null || echo "$old: no $c"
    done)
    none "compat/commands.list names only commands that exist" "$findings"
    ratchet_counts > "$work/counts"
    if ((rebaseline)); then
        raised=""; [[ -f $BASELINE ]] && raised=$(ratchet_compare "$work/counts" "$BASELINE")
        if [[ -n $raised && $force -eq 0 ]]; then
            flunk "rebaseline would raise counts (add --force and say why in the commit):"; sed 's/^/        /' <<< "$raised" >&2
        else
            cp "$work/counts" "$BASELINE"; pass "baseline written: $(wc -l < "$BASELINE") folder counts"
        fi
    elif [[ ! -f $BASELINE ]]; then
        flunk "no $BASELINE: run tests/menu-settings-audit.sh --rebaseline"
    else
        none "Omarchy and Arch counts only go down (vs ${BASELINE#"$REPO"/})" "$(ratchet_compare "$work/counts" "$BASELINE")"
        lower=$(ratchet_compare "$BASELINE" "$work/counts" | wc -l)
        ((lower)) && echo "      $lower folder counts went down: run --rebaseline to lock them in"
    fi
fi

# ---- 9. No dependency on Omarchy's servers or repositories ------------------------------------------------
# Nothing Kaizian runs or builds may fetch from or call an Omarchy host or repository: omarchy.org and its
# subdomains, any https://...omarchy.<tld>, omacom.io, and GitHub's omacom, omacom-io and basecamp
# accounts, also as a quoted "owner/repo" (what plugin managers such as lazy.nvim fetch). Credits are fine where nothing runs them: Markdown, NOTICE, the roadmap and comment lines.
# url_pending lists what still has to be replaced, as "file|text on the line"; an entry nothing matches
# any more fails too, so the list only shrinks. Only for this repo, not an installed --tree.
url_pattern='([a-z0-9-]+\.)*omarchy\.org|https?://([a-z0-9-]+\.)*omarchy\.[a-z]+|omacom\.io|github(usercontent)?\.com/(omacom|omacom-io|basecamp)/|["'"'"'](omacom|omacom-io|basecamp)/[A-Za-z0-9_.-]+["'"'"']'
url_pending=(
)
if [[ $tree == "$REPO/base" ]]; then
    hits=$(git -C "$REPO" grep -nIiE --untracked "$url_pattern" -- ':!*.md' ':!NOTICE' ':!ROADMAP.md' ':!tests/omarchy-baseline.tsv' ':!tests/menu-settings-audit.sh' |
        grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|//|--|;|\*|/\*|<!--)')
    findings="" unused=""
    while IFS= read -r hit; do
        [[ -n $hit ]] || continue
        file=${hit%%:*} ok=0
        for entry in "${url_pending[@]}"; do
            [[ $file == "${entry%%|*}" && $hit == *"${entry#*|}"* ]] && { ok=1; break; }
        done
        ((ok)) || findings+="$hit"$'\n'
    done <<< "$hits"
    for entry in "${url_pending[@]}"; do
        grep -qF -- "${entry%%|*}:" <<< "$hits" && grep -qF -- "${entry#*|}" < <(grep -F -- "${entry%%|*}:" <<< "$hits") || unused+="$entry"$'\n'
    done
    none "no Omarchy hosts or repositories outside the 2H list" "${findings%$'\n'}"
    none "the 2H list names only what is still there (remove done entries)" "${unused%$'\n'}"
fi

# Walk findings kept fixed (only for this repo, not an installed --tree):
# - Reset Shell and `kaizian bar defaults` read the shipped shell.json, so it must be the bar a new
#   install has (the bar, runner, dock, Theme Sync, the lock screen), and the install's
#   defaults_shell_json, which merges from it, must leave it as it is.
# - A third-party bar's widget snapshot passed as createObject's initial properties loses its
#   Component references (a bar switched to while the shell ran had no built-in widgets).
if [[ $tree == "$REPO/base" ]]; then
    sj=$REPO/base/config/kaizian/shell.json findings=""
    [[ $(jq -r '.bar.id' "$sj") == kaizian.bar ]] || findings+="bar.id is not kaizian.bar"$'\n'
    for p in org.kaizian.runner org.kaizian.dock org.kaizian.theme-sync org.kaizian.lockscreen; do
        jq -e --arg p "$p" 'any(.plugins[]?; .id == $p)' "$sj" >/dev/null || findings+="plugins[] lacks $p"$'\n'
    done
    sjtmp=$(mktemp)
    cp "$sj" "$sjtmp"
    # shellcheck disable=SC1090,SC2034  # KAIZIAN is read by the function sourced here
    (KAIZIAN=$REPO/base; source <(sed -n '/^defaults_shell_json() {/,/^}/p' "$REPO/chroot/defaults.sh"); defaults_shell_json "$sjtmp")
    cmp -s <(jq -S . "$sj") <(jq -S . "$sjtmp") || findings+="chroot/defaults.sh's defaults_shell_json changes the shipped shell.json"$'\n'
    rm -f "$sjtmp"
    none "the shipped shell.json is the bar a new install has" "${findings%$'\n'}"
    none "a bar plugin's widget snapshot is assigned after createObject, not passed to it" \
        "$(grep -n 'pluginBarWidgetRegistryApiComponent.createObject(null, *{' "$REPO/base/shell/shell.qml")"
fi

# Every outside tool Settings' backend guards with `command -v` is either installed by the image
# (named in chroot/*.sh or packages/kaizian-desktop.list) or listed here as optional, where the
# page hides what needs it. The Audio page called pactl, which the image never installed, and
# every audio write failed on real hardware (a VM without a sound card never showed the page).
if [[ $tree == "$REPO/base" ]]; then
    declare -A settings_tool_pkg=(
        [bluetoothctl]=bluez [gdbus]=libglib2.0-bin [iw]=iw [nmcli]=network-manager
        [pactl]=pulseaudio-utils [powerprofilesctl]=power-profiles-daemon [snapper]=snapper
        [ufw]=ufw [busctl]=systemd [inotifywait]=inotify-tools
    )
    # voxtype: in the image, but deletable from Welcome and Settings > Defaults.
    settings_tool_optional=" docker herdr nvim tmux luac xkbcli di-edid-decode smartctl voxtype "
    installs=$(sed 's/#.*//' "$REPO"/chroot/*.sh "$REPO/packages/kaizian-desktop.list")
    findings=""
    for tool in $(grep -ohE 'command -v [A-Za-z0-9._-]+' "$REPO"/apps/settings/lib/*.sh | awk '{print $3}' | sort -u); do
        [[ $tool == kaizian-* ]] && { [[ -f $REPO/base/bin/$tool ]] || findings+="$tool: no such command in base/bin"$'\n'; continue; }
        [[ $settings_tool_optional == *" $tool "* ]] && continue
        pkg=${settings_tool_pkg[$tool]:-}
        if [[ -z $pkg ]]; then findings+="$tool: not classified (add it to settings_tool_pkg or settings_tool_optional)"$'\n'
        elif [[ $pkg != systemd ]] && ! grep -qwE -- "$pkg" <<< "$installs"; then findings+="$tool: its package $pkg is not installed by the image"$'\n'; fi
    done
    none "every tool Settings depends on is installed by the image" "${findings%$'\n'}"
fi

# The same for the menu's own commands: a tool base/bin calls is installed by the image. The webcam
# recording row showed on a laptop with a camera (udev saw it) and failed, because the webcam list
# asks v4l2-ctl, which the image never installed (a VM without a camera never showed the row).
if [[ $tree == "$REPO/base" ]]; then
    declare -A menu_tool_pkg=(
        [v4l2-ctl]=v4l-utils [grim]=grim [slurp]=slurp [wl-copy]=wl-clipboard [wl-paste]=wl-clipboard
        [tesseract]=tesseract-ocr [zbarimg]=zbar-tools [ffmpeg]=ffmpeg [wtype]=wtype [brightnessctl]=brightnessctl
        [gum]=gum [jq]=jq [socat]=socat [qrencode]=qrencode [notify-send]=libnotify-bin
    )
    installs=$(sed 's/#.*//' "$REPO"/chroot/*.sh "$REPO/packages/kaizian-desktop.list")
    findings=""
    for tool in "${!menu_tool_pkg[@]}"; do
        grep -rqlwE -- "$tool" "$REPO/base/bin" || continue
        grep -qwE -- "${menu_tool_pkg[$tool]}" <<< "$installs" || findings+="$tool (called in base/bin): its package ${menu_tool_pkg[$tool]} is not installed by the image"$'\n'
    done
    none "every tool the menu's commands call is installed by the image" "${findings%$'\n'}"
fi

echo
((failures == 0)) && echo "menu-settings-audit: all passed" || echo "menu-settings-audit: $failures failed" >&2
((failures == 0))
