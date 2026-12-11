#!/usr/bin/env python3
"""ROADMAP 2F steps 3 and 4: every remaining Omarchy name becomes Kaizian's.

    python3 -I tools/rename-names.py <tree>            report what would change (default)
    python3 -I tools/rename-names.py <tree> --apply    rename and rewrite in <tree>

One rule, applied everywhere at once so a file and every reference to it change together
(step 2 broke where they did not): "omarchy" -> "kaizian", "OMARCHY" -> "KAIZIAN", and
"Omarchy" -> "Kaizian" where it is part of an identifier (OmarchyMenu, X-Omarchy-Dock-Click).
Files and folders with the name in it are renamed the same way.

Left as they are (see PROTECT and SKIP_FILES): URLs and upstream repositories, upstream
package names (packages/upstream-names.list), upstream's Plymouth theme files, the upstream
package omarchy-settings, NOTICE, the roadmap, the extras recipes (their sources keep
upstream's names; the paths they install to are changed by hand), and "Omarchy" as a word in
prose, which credits upstream and is reviewed by hand.
"""
import os
import re
import sys
from collections import Counter
from pathlib import Path

SKIP_FILES = {
    "NOTICE", "ROADMAP.md", "packages/upstream-names.list", "tests/omarchy-baseline.tsv",
    "extras/build.sh", "debs/extras.list",
    "tools/rename-commands.py", "tools/rename-names.py",
}
SKIP_DIRS = {".git", "out", "compat"}
KEEP_PATHS = re.compile(r"^base/default/plymouth/omarchy\.")
BINARY = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".ttf", ".otf", ".woff", ".woff2",
          ".gguf", ".deb", ".gz", ".xz", ".zst", ".iso", ".squashfs", ".mp4", ".webm", ".ogg",
          ".wav", ".pdf", ".mo"}
# Spans kept as they are: external names and upstream's own things.
PROTECT = re.compile(
    r"https?://[^\s\"'<>)\]`]+"
    r"|github\.com/[\w./-]+"
    r"|omacom/[\w.-]+"
    r"|[\w.-]+/omarchy-pocket"
    r"|omarchy-themes-backgrounds"
    r"|omarchy-settings"
    r"|omarchy-pkgs"
    r"|(?:plymouth/themes/|)omarchy\.(?:plymouth|script)"
    r"|plymouth/themes/omarchy(?![\w-])"
    r"|omarchy\.org"
)
WORD_OMARCHY = re.compile(r"(?<![A-Za-z0-9_-])Omarchy(?![A-Za-z0-9_-])")


def rename_text(text):
    out, pos, n = [], 0, 0
    for m in PROTECT.finditer(text):
        seg, k = rename_segment(text[pos:m.start()])
        out += [seg, m.group(0)]; n += k; pos = m.end()
    seg, k = rename_segment(text[pos:])
    out.append(seg); n += k
    return "".join(out), n


def rename_segment(s):
    n = 0
    def low(m):
        nonlocal n; n += 1; return "kaizian"
    def up(m):
        nonlocal n; n += 1; return "KAIZIAN"
    def cap(m):
        nonlocal n; n += 1; return "Kaizian"
    s = re.sub(r"omarchy", low, s)
    s = re.sub(r"OMARCHY", up, s)
    # Capitalized: only where it is part of an identifier.
    s = re.sub(r"(?<=[A-Za-z0-9_-])Omarchy|Omarchy(?=[A-Za-z0-9_-])", cap, s)
    return s, n


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    tree = Path(sys.argv[1]).resolve()
    apply = "--apply" in sys.argv[2:]
    if not (tree / "base/bin/kaizian").is_file():
        sys.exit(f"{tree}: not a Kaizian tree after rename step 2")

    per_area, edits, words = Counter(), 0, Counter()
    renames = []
    for root, dirs, files in os.walk(tree):
        rel_root = Path(root).relative_to(tree)
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in files:
            path = Path(root) / name
            rel = str(path.relative_to(tree))
            if rel in SKIP_FILES or path.is_symlink():
                continue
            if "omarchy" in rel.lower() and not KEEP_PATHS.match(rel):
                renames.append(rel)
            if path.suffix.lower() in BINARY:
                continue
            try:
                text = path.read_text()
            except (UnicodeDecodeError, OSError):
                continue
            new, n = rename_text(text)
            words["Omarchy (prose, kept)"] += len(WORD_OMARCHY.findall(new))
            if n:
                edits += n
                area = rel.split("/")[0] if not rel.startswith(("base/", "plugins/")) else "/".join(rel.split("/")[:2])
                per_area[area] += n
                if apply:
                    path.write_text(new)

    def new_name(rel):
        return re.sub("Omarchy", "Kaizian", re.sub("OMARCHY", "KAIZIAN", re.sub("omarchy", "kaizian", rel)))
    targets = {}
    for rel in renames:
        to = new_name(rel)
        if (tree / to).exists() and to != rel:
            sys.exit(f"collision: {rel} -> {to} exists")
        if to in targets:
            sys.exit(f"collision: {rel} and {targets[to]} both -> {to}")
        targets[to] = rel
    if apply:
        for rel in sorted(renames, key=len, reverse=True):
            src, dst = tree / rel, tree / new_name(rel)
            dst.parent.mkdir(parents=True, exist_ok=True)
            src.rename(dst)
        # Empty folders left behind by the moves.
        for root, dirs, files in sorted(os.walk(tree), key=lambda x: -len(x[0])):
            if "omarchy" in Path(root).name.lower() and not os.listdir(root):
                os.rmdir(root)

    print(f"{'APPLIED' if apply else 'DRY RUN'} on {tree}")
    print(f"replacements: {edits}; files renamed: {len(renames)}")
    for area, n in per_area.most_common(25):
        print(f"  {area:<34} {n}")
    for k, v in words.items():
        print(f"{k}: {v}")


if __name__ == "__main__":
    main()
