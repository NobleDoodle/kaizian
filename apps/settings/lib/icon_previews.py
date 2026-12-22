#!/usr/bin/python3 -I
"""For each icon set Theme Sync offers, the files of the same eight icons, so
the Icons page can draw a preview of each set from the set itself.

Prints {"<set>": {"installed": bool, "icons": [path or "" per slot]}}.
Every set shows what Theme Sync would draw for the current theme: the icons it
recolors (folders, Reversal's file manager) come from `kaizian-theme-sync icons
preview`, whose JSON icons.sh passes on stdin, and the rest from the variant
the set would inherit (Reversal-purple-dark, Yaru-red, ...). Without that JSON
(an older Theme Sync), the set in use shows its folders from Kaizian-Icons and
the others their stock ones. A set with no icon of its own for an app (Adwaita
has none) shows the app's own, from hicolor, which is what choosing it gives.
"""

import json
import os
import re
import sys
from pathlib import Path

HOME = Path(os.environ.get("HOME") or os.path.expanduser("~"))
DATA_HOME = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
ROOTS = [HOME / ".icons", DATA_HOME / "icons"] + [
    Path(d) / "icons" for d in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if d.startswith("/")
]

SETS = {
    "reversal": ["Reversal"],
    "yaru": ["Yaru"],
    "adwaita": ["Adwaita", "AdwaitaLegacy"],
    "whitesur": ["WhiteSur"],
}

# (context the file should be in, names to try in order)
SLOTS = [
    ("places", ["folder", "inode-directory"]),
    ("places", ["user-home", "folder-home"]),
    ("apps", ["firefox", "org.mozilla.firefox", "web-browser", "brave-browser", "brave-origin", "chromium"]),
    ("apps", ["utilities-terminal", "org.gnome.Terminal", "com.mitchellh.ghostty", "terminal", "kaizian-terminal"]),
    ("apps", ["org.gnome.Nautilus", "system-file-manager", "file-manager"]),
    ("apps", ["preferences-system", "org.gnome.Settings", "preferences-desktop", "kaizian-settings"]),
    ("apps", ["accessories-text-editor", "org.gnome.TextEditor", "text-editor", "plain", "kaizian-write"]),
    ("apps", ["multimedia-audio-player", "audio-player", "org.gnome.Rhythmbox3", "rhythmbox"]),
]


def find_theme(name):
    for root in ROOTS:
        if (root / name / "index.theme").is_file():
            return root / name
    return None


def index(theme_dir):
    """Best file per (context, name) in one theme: SVG first, then the largest PNG."""
    best = {}
    for directory, dirs, files in os.walk(theme_dir, followlinks=True):
        dirs[:] = [d for d in dirs if not d.startswith("symbolic") and "symbolic" not in d]
        text = directory + "/"
        context = "places" if "/places/" in text else "apps" if ("/apps/" in text or "/devices/" in text) else ""
        if not context:
            continue
        size = 0
        match = re.search(r"/(\d+)(?:x\d+)?(?:@(\d)x)?/", text)
        if match:
            size = int(match.group(1)) * int(match.group(2) or 1)
        for name in files:
            stem, _dot, suffix = name.rpartition(".")
            if suffix not in ("svg", "png") or stem.endswith("-symbolic"):
                continue
            score = (10_000 if suffix == "svg" else 0) + (500 if "/scalable/" in text else 0) + min(size, 512)
            key = (context, stem)
            path = os.path.join(directory, name)
            if key not in best or score > best[key][0]:
                if os.path.isfile(path):
                    best[key] = (score, path)
    return {key: path for key, (_score, path) in best.items()}


def inherited(name, family, depth=4):
    """A theme's directory, then those it inherits from its own set (family:
    the set's theme names); Reversal's breeze and hicolor are left out."""
    found, queue = [], [name]
    while queue and len(found) < depth:
        theme = find_theme(queue.pop(0))
        if theme is None or theme in found or not theme.name.startswith(tuple(family)):
            continue
        found.append(theme)
        try:
            text = (theme / "index.theme").read_text(errors="replace")[:65536]
        except OSError:
            continue
        match = re.search(r"^Inherits\s*=\s*(.+)$", text, re.M)
        if match:
            queue += [part.strip() for part in match.group(1).split(",") if part.strip()]
    return found


def theme_sync_previews():
    """`kaizian-theme-sync icons preview` output from stdin, or {} without it."""
    if sys.stdin is None or sys.stdin.isatty():
        return {}
    try:
        value = json.loads(sys.stdin.read(1 << 20) or "{}")
    except ValueError:
        return {}
    sets = value.get("sets") if isinstance(value, dict) else None
    return sets if isinstance(sets, dict) else {}


def drawn_icons(entry):
    """{(context, name): path} of a set's recolored previews."""
    icons = entry.get("icons") if isinstance(entry, dict) else None
    out = {}
    for key, path in (icons or {}).items():
        context, _slash, name = str(key).partition("/")
        if context in ("places", "apps") and isinstance(path, str) and path.startswith("/") and os.path.isfile(path):
            out[(context, name)] = path
    return out


def current_set():
    state = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state")
    try:
        with open(state / "kaizian/theme-sync/icons/settings.json") as handle:
            value = json.load(handle).get("icon_set", "reversal")
    except (OSError, ValueError, AttributeError):
        value = "reversal"
    return value if value in SETS else "reversal"


def main():
    hicolor_dir = find_theme("hicolor")
    hicolor = index(hicolor_dir) if hicolor_dir else {}
    drawn = theme_sync_previews()
    live = {}
    if not drawn:
        live_dir = find_theme("Kaizian-Icons")
        live = {key: path for key, path in (index(live_dir) if live_dir else {}).items() if key[0] == "places"}
    chosen = current_set()
    indexed = {}
    out = {}
    for name, themes in SETS.items():
        dirs = [d for d in (find_theme(t) for t in themes) if d is not None]
        entry = drawn.get(name) if isinstance(drawn.get(name), dict) else {}
        base = str(entry.get("base") or "")
        # The variant Theme Sync would inherit, then the set itself.
        chain = (inherited(base, themes) if base else []) + dirs
        chain = [d for i, d in enumerate(chain) if d not in chain[:i]]
        for directory in chain:
            if directory not in indexed:
                indexed[directory] = index(directory)
        first = drawn_icons(entry) if drawn else (live if name == chosen else {})
        icons = []
        for context, names in SLOTS:
            sources = [first] + [indexed[d] for d in chain] + [hicolor]
            found = ""
            for source in sources:
                for stem in names:
                    if (context, stem) in source:
                        found = source[(context, stem)]
                        break
                if found:
                    break
            icons.append(found)
        out[name] = {"installed": bool(dirs), "icons": icons}
    json.dump(out, sys.stdout)


if __name__ == "__main__":
    main()
