#!/usr/bin/env python3
"""ROADMAP 2F step 2: omarchy-* commands become kaizian-*.

    python3 -I tools/rename-commands.py <tree>            report what would change (default)
    python3 -I tools/rename-commands.py <tree> --apply    rename and rewrite in <tree>

<tree> is a copy of the repository (git archive HEAD | tar -x), or the repository itself in
the rename's freeze window. What it does:

  1. renames base/bin/omarchy-<name> and pkg/bin/omarchy-pkg-* to kaizian-<name>;
  2. rewrites every use of those names where it stands as a command: in scripts, QML,
     Lua, units, polkit and sudo rules, the menu, skills and docs. A name that is part of
     a longer one is left alone: omarchy-migrate-notify.service is a unit (step 3), and
     omarchy-menu.jsonc a file;
  3. writes compat/commands.list, the old names the image keeps as links for third-party
     plugins and for configs users already have (ROADMAP 2F shim).

It leaves for a person, and lists in the report: names built at runtime ("omarchy-$x",
"omarchy-${x}", globs), the router itself (base/bin/omarchy: `omarchy <group> <verb>` and
its filename lookups), and plugins/ (some run on upstream too; the old names keep working).
"""
import os
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

SKIP_FILES = {"NOTICE", "ROADMAP.md", "tests/omarchy-baseline.tsv", "tools/rename-commands.py"}
SKIP_DIRS = {".git", "out", "compat"}
BINARY = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".ttf", ".otf", ".woff", ".woff2",
          ".gguf", ".deb", ".gz", ".xz", ".zst", ".iso", ".squashfs", ".mp4", ".webm", ".ogg", ".wav", ".pdf"}
# A command name: not preceded by a name character or a dot, not followed by a name
# character, "@" (a unit template) or ".<letter>" (a unit, a file).
TOKEN = re.compile(r"(?<![A-Za-z0-9_.-])omarchy-[a-z0-9][a-z0-9-]*(?![A-Za-z0-9_@-])(?!\.[A-Za-z0-9])")
DYNAMIC = re.compile(r"omarchy-(\$|\"|'|\*|%s|\{)|[\"']omarchy-[\"']")
# Lines whose omarchy-* names are identifiers that only look like commands: Wayland layers,
# icon names, Hyprland app modules (default/hypr/apps/<name>.lua), journal identifiers.
LAYER = re.compile(r"namespace|layer_rule|layerrule|WlrLayershell|layerNamespace|^Icon=|Titlebar-Icon=|iconName|default\.hypr\.apps")
ROUTER = re.compile(r"(?<![A-Za-z0-9_./~-])omarchy(?= [a-z])")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    tree = Path(sys.argv[1]).resolve()
    apply = "--apply" in sys.argv[2:]
    if not (tree / "base/bin/omarchy").is_file():
        sys.exit(f"{tree}: no base/bin/omarchy (not a Kaizian tree, or already renamed)")

    renames = {}
    for d in ("base/bin", "pkg/bin"):
        for f in sorted((tree / d).iterdir()):
            if f.name.startswith("omarchy-") and f.is_file():
                new = "kaizian-" + f.name[len("omarchy-"):]
                if (tree / d / new).exists():
                    sys.exit(f"{d}/{new} already exists")
                renames[f.name] = new
    commands = set(renames)

    per_area, per_name = Counter(), Counter()
    edits, dynamic, router, plugin_uses = defaultdict(int), [], [], Counter()
    near_misses = Counter()
    for root, dirs, files in os.walk(tree):
        rel_root = Path(root).relative_to(tree)
        if rel_root.parts and rel_root.parts[0] == "plugins":
            for name in files:
                try:
                    text = (Path(root) / name).read_text()
                except (UnicodeDecodeError, OSError):
                    continue
                for m in TOKEN.finditer(text):
                    if m.group(0) in commands:
                        plugin_uses[str(rel_root / name)] += 1
            dirs[:] = [d for d in dirs if d not in (".git",)]
            continue
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in files:
            path = Path(root) / name
            rel = str(path.relative_to(tree))
            if rel in SKIP_FILES or path.suffix.lower() in BINARY or path.is_symlink():
                continue
            try:
                text = path.read_text()
            except (UnicodeDecodeError, OSError):
                continue
            n = 0

            def sub(m):
                nonlocal n
                word = m.group(0)
                if word in commands:
                    n += 1
                    per_name[word] += 1
                    return renames[word]
                return word

            # A line that names a Wayland layer (or matches one in a rule) holds an identifier
            # that only looks like a command, such as the bar's "omarchy-bar": step 4 renames those.
            new_text = "\n".join(l if LAYER.search(l) else TOKEN.sub(sub, l) for l in text.split("\n"))
            # A command name inside a longer name: reported, not changed.
            for m in re.finditer(r"omarchy-[a-z0-9][a-z0-9-]*(?:\.[a-z]+|@)", text):
                base = re.match(r"omarchy-[a-z0-9-]*[a-z0-9]", m.group(0)).group(0)
                if base in commands:
                    near_misses[m.group(0)] += 1
            for i, line in enumerate(text.splitlines(), 1):
                if DYNAMIC.search(line):
                    dynamic.append(f"{rel}:{i}: {line.strip()[:110]}")
                if ROUTER.search(line) and not line.lstrip().startswith(("#", "//", "--")):
                    router.append(f"{rel}:{i}: {line.strip()[:110]}")
            if n:
                edits[rel] = n
                area = rel.split("/")[0] if not rel.startswith("base/") else "/".join(rel.split("/")[:2])
                per_area[area] += n
                if apply:
                    path.write_text(new_text)

    if apply:
        for d in ("base/bin", "pkg/bin"):
            for old, new in renames.items():
                p = tree / d / old
                if p.exists():
                    p.rename(tree / d / new)
        (tree / "compat").mkdir(exist_ok=True)
        (tree / "compat/commands.list").write_text(
            "# Old command names kept as links to Kaizian's (ROADMAP 2F step 2): omarchy-<x> -> kaizian-<x>.\n"
            "# For third-party plugins and configs written before the rename. Removable with the shim.\n"
            + "".join(f"{o}\n" for o in sorted(renames)))

    print(f"{'APPLIED' if apply else 'DRY RUN'} on {tree}")
    print(f"commands renamed: {len(renames)} (base/bin {sum(1 for o in renames if (tree / 'base/bin' / (renames[o] if apply else o)).exists())}, pkg/bin {sum(1 for o in renames if o.startswith('omarchy-pkg-'))})")
    print(f"uses rewritten: {sum(edits.values())} in {len(edits)} files")
    for area, n in per_area.most_common():
        print(f"  {area:<28} {n}")
    print(f"never used by name outside their own file: {sum(1 for c in commands if per_name[c] == 0)}")
    print(f"\nleft for step 3 (a command's name inside a unit or file name): {len(near_misses)} names")
    for w, n in near_misses.most_common(12):
        print(f"  {w} ({n})")
    print(f"\nfor a person: names built at runtime: {len(dynamic)} lines")
    for line in dynamic[:40]:
        print("  " + line)
    print(f"\nfor a person: the router as a command (`omarchy <group> ...`): {len(router)} lines")
    for line in router[:15]:
        print("  " + line)
    print(f"\nplugins/ (not changed; the compat links keep them working): {sum(plugin_uses.values())} uses in {len(plugin_uses)} files")
    for f, n in plugin_uses.most_common(8):
        print(f"  {f} ({n})")


if __name__ == "__main__":
    main()
