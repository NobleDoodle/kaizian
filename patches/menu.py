#!/usr/bin/env python3
"""menu.py <tree> <map...>: Kaizian's menu, from Omarchy's omarchy-menu.jsonc.

Called by debian.sh, again after every refresh of the tree (it changes nothing the second time).
Rows for what Kaizian does not have go: the ones named here, and every Install and Remove row for
a package the maps mark "later" or "dropped", or do not know at all. So a row comes back by
itself once its package is mapped to something that installs. Menus left empty go too.
tests/menu-settings-audit.sh checks the result.
"""
import json
import re
import sys
from pathlib import Path

tree = Path(sys.argv[1])
menu = tree / "default/omarchy/omarchy-menu.jsonc"
TERMINAL = "omarchy-launch-floating-terminal-with-presentation"

kinds = {}
for name in sys.argv[2:]:
    for line in Path(name).read_text().splitlines():
        fields = line.split()
        if len(fields) > 1 and not line.startswith("#"):
            kinds.setdefault(fields[0], fields[1])

REMOVED = {
    # 37signals, and an editor offered under another product's name
    "install.cli.basecamp", "remove.cli.basecamp", "install.cli.hey", "remove.cli.hey",
    "install.service.once", "install.editor.cursor", "setup.default.editor.cursor",
    # Omarchy's community is not Kaizian's
    "learn.community",
    # Arch and systemd-boot only
    "install.aur", "setup.security.secure-boot", "update.channel.rc", "update.channel.edge",
    # Lists of Omarchy's own apps, most of them not shipped
    "install.preinstalls", "remove.preinstalls",
    # Needs the factory image Omarchy's installer leaves behind
    "remove.factory-reset",
    # Their packages have no Debian counterpart (umu-launcher, xpadneo, dropbox)
    "install.gaming.battlenet", "remove.gaming.battlenet",
    "install.gaming.xbox-controllers", "remove.gaming.xbox-controllers",
    "remove.service.dropbox",
    # No Linux release outside the AUR; Kaizian dictates with Voxtype
    "setup.default.dictation.superwhisper", "remove.dictation.superwhisper",
    # Nerd Font packages Debian does not have
    "install.style.font.meslo", "install.style.font.victor", "install.style.font.bitstream",
    "install.style.font.iosevka",
}
RENAMED = {"learn.omarchy": "learn.kaizian", "update.omarchy": "update.kaizian"}


def font(label, package, family):
    return {"label": label, "disabled": f"omarchy-pkg-present {package}",
            "action": f"omarchy-install-font '{label}' {package} '{family}'"}


def channel(name):
    return {"checked": f'[[ "$(kaizian-channel current)" == "{name}" ]]',
            "action": f"{TERMINAL} 'kaizian-channel set {name}'"}


CHANGED = {
    "system.snapshots": {"when": "command -v snapper && [[ -n $(omarchy-snapshot list) ]]"},
    "system.snapshots.restore": {"when": "grep -q 'subvol=@rescue/[0-9]' /proc/cmdline"},
    "update.kaizian": {"action": f"{TERMINAL} kaizian-update"},
    "update.channel.stable": channel("stable"),
    "update.channel.dev": channel("dev"),
    "remove.security.sshd": {"when": "systemctl is-enabled --quiet ssh"},
    "remove.dictation": {"when": "omarchy-pkg-present voxtype-bin || omarchy-pkg-present hex-bin"},
    "remove.ai.desktop.t3-code": {"when": '[[ -f "$HOME/.local/share/t3code/T3-Code.AppImage" ]]'},
    "install.ai.cli.grok": {"label": "Grok CLI"},
    "remove.ai.cli.grok": {"label": "Grok CLI"},
    "install.gaming.tools": {"disabled": "omarchy-pkg-present mangohud gamescope gamemode"},
    "install.style.font.cascadia": font("Cascadia Mono", "fonts-cascadia-code", "Cascadia Mono"),
    "install.style.font.fira": font("Fira Code", "fonts-firacode", "Fira Code"),
}
# New rows, each after the one it names.
ADDED = [
    ("update.channel.stable", "update.channel.test", {"label": "Test", **channel("test")}),
    ("install.style.font.fira", "install.style.font.hack", font("Hack", "fonts-hack", "Hack")),
    ("install.style.font.hack", "install.style.font.plex", font("IBM Plex Mono", "fonts-ibm-plex", "IBM Plex Mono")),
]

ROW = re.compile(r'^  "([^"]+)": (\{.*\})(,?)\s*$')


def packages(row):
    """The packages a row installs or asks about."""
    text = " ; ".join(str(row.get(k, "")) for k in ("when", "disabled", "action"))
    found = []
    for names in re.findall(r"omarchy-pkg-(?:present|add|add-curated|drop) ([\w+. -]+)", text):
        found += names.split()
    for quoted, bare in re.findall(r"omarchy-install-(?:and-launch|app|font) (?:'[^']*'|\S+) (?:'([^']*)'|([\w+.-]+))", text):
        found += (quoted or bare).split()
    return found


def unavailable(key, row):
    if not key.startswith(("install.", "remove.")) or "action" not in row:
        return False
    if re.search(r"\bollama_pkg\b|omarchy-remove-ai-ollama", row["action"]):
        return kinds.get("ollama", "later") in ("later", "dropped")
    names = packages(row)
    # "a || b": one that can be there is enough.
    return bool(names) and all(kinds.get(n, "later") in ("later", "dropped") for n in names)


rows, missing = [], set(CHANGED) | {after for after, _, _ in ADDED}
for line in menu.read_text().splitlines():
    match = ROW.match(line)
    if not match:
        if re.match(r'^\s*"', line):
            sys.exit(f"menu.py: a row is no longer on one line: {line[:80]}")
        rows.append([None, line])
        continue
    key, row = match[1], json.loads(match[2])
    key = RENAMED.get(key, key)
    if key in REMOVED:
        continue
    row.update(CHANGED.get(key, {}))
    if unavailable(key, row):
        continue
    rows.append([key, row])
    missing.discard(key)

have = {key for key, _ in rows if key}
for after, key, row in ADDED:
    if key in have:
        missing.discard(key)
        continue
    for i, (other, value) in enumerate(rows):
        if other == after:
            style = {k: value[k] for k in ("icon", "iconFont") if k in value}
            rows.insert(i + 1, [key, {**style, **row}])
            have.add(key)
            missing.discard(key)
            break
if missing:
    sys.exit(f"menu.py: gone upstream: {', '.join(sorted(missing))}")

# A submenu with nothing in it, until none is left.
while True:
    parents = {key.rsplit(".", 1)[0] for key, _ in rows if key and "." in key}
    kept = [[k, r] for k, r in rows if not k or k in parents or any(f in r for f in ("action", "target", "provider"))]
    if len(kept) == len(rows):
        break
    rows = kept

menu.write_text("\n".join(
    row if key is None else f'  "{key}": {json.dumps(row, ensure_ascii=False, separators=(",", ":"))},'
    for key, row in rows) + "\n")

# The translations are looked up by row: the renamed ones keep theirs, the rest of the gone go.
ids = {key for key, _ in rows if key}
for path in sorted((tree / "default/i18n").glob("*/menu.json")):
    old = json.loads(path.read_text())
    new = {}
    for key, value in old.items():
        key = RENAMED.get(key, key)
        if key in ids or "." not in key:
            if "label" in CHANGED.get(key, {}) and isinstance(value, dict):
                value = {k: v for k, v in value.items() if k != "label"}
            new[key] = value
    if new != old:
        path.write_text(json.dumps(new, ensure_ascii=False, indent=2) + "\n")
print(f"  patched: omarchy-menu.jsonc ({len(ids)} rows, only what Kaizian has)")
