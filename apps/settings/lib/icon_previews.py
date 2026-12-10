#!/usr/bin/python3 -I
"""For each icon set Theme Sync offers, the files of the same eight icons, so
the Icons page can draw a preview of each set from the set itself.

Prints {"<set>": {"installed": bool, "icons": [path or "" per slot]}}.
The set in use draws its folders from Theme Sync's own theme (Kaizian-Icons),
in the current theme's colors; the others show their own. A set with no icon
of its own for an app (Adwaita has none) shows the app's own, from hicolor,
which is what choosing it gives.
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
    ("apps", ["utilities-terminal", "org.gnome.Terminal", "com.mitchellh.ghostty", "terminal", "omarchy-terminal"]),
    ("apps", ["org.gnome.Nautilus", "system-file-manager", "file-manager"]),
    ("apps", ["preferences-system", "org.gnome.Settings", "preferences-desktop", "kaizian-settings"]),
    ("apps", ["accessories-text-editor", "org.gnome.TextEditor", "text-editor", "plain", "omawrite"]),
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


def current_set():
    state = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state")
    try:
        with open(state / "hyprchroma/icons/settings.json") as handle:
            value = json.load(handle).get("icon_set", "reversal")
    except (OSError, ValueError, AttributeError):
        value = "reversal"
    return value if value in SETS else "reversal"


def main():
    hicolor_dir = find_theme("hicolor")
    hicolor = index(hicolor_dir) if hicolor_dir else {}
    live_dir = find_theme("Kaizian-Icons")
    live = index(live_dir) if live_dir else {}
    chosen = current_set()
    out = {}
    for name, themes in SETS.items():
        dirs = [d for d in (find_theme(t) for t in themes) if d is not None]
        indexes = [index(d) for d in dirs]
        icons = []
        for context, names in SLOTS:
            sources = ([live] if name == chosen and context == "places" else []) + indexes + [hicolor]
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
