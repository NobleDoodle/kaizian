"""Helpers of debs/harvest.sh (run with python3 -I, inside the build container only).

  harvest.py snapshot <prune regex>
      every path under / except pruned ones, one per line:
      <type>\t<mode>\t<sha256, link target or ->\t<path>

  harvest.py rewrite <folder> <relocated.list>
      rewrites the moved paths in the text files under <folder> (the app recipes)

  harvest.py sort <before> <after> <dpkg-owned> <packages.map> <relocated.list> <out> <tree> <compat list>
      sorts the paths the image's steps made into staging roots <out>/<package>/, as
      packages.map says, moving /usr/local paths as relocated.list says; fails on a path no
      rule takes and on a change to the system no "edit" rule allows.
"""
import hashlib
import os
import re
import shutil
import stat
import sys


def snapshot(prune):
    prune_re = re.compile(prune)
    out = sys.stdout
    for top, dirs, files in os.walk("/", followlinks=False):
        keep = []
        for d in dirs:
            p = os.path.join(top, d)
            if prune_re.search(p):
                continue
            if os.path.islink(p):
                files.append(d)
            else:
                keep.append(d)
        dirs[:] = keep
        if top != "/":
            out.write(f"d\t{stat.S_IMODE(os.lstat(top).st_mode):o}\t-\t{top}\n")
        for f in files:
            p = os.path.join(top, f)
            if prune_re.search(p):
                continue
            st = os.lstat(p)
            if stat.S_ISLNK(st.st_mode):
                out.write(f"l\t777\t{os.readlink(p)}\t{p}\n")
            elif stat.S_ISREG(st.st_mode):
                h = hashlib.sha256()
                with open(p, "rb") as fh:
                    for chunk in iter(lambda: fh.read(1 << 20), b""):
                        h.update(chunk)
                out.write(f"f\t{stat.S_IMODE(st.st_mode):o}\t{h.hexdigest()}\t{p}\n")


def read_snap(path):
    entries = {}
    with open(path, encoding="utf-8", errors="surrogateescape") as fh:
        for line in fh:
            t, mode, data, p = line.rstrip("\n").split("\t", 3)
            entries[p] = (t, mode, data)
    return entries


def glob_re(pattern):
    """A path glob: ** spans folders, * and ? stay within one name; % is one whole name, which
    the rule's package name repeats (packages.map: one package per name)."""
    if pattern.count("%") > 1:
        sys.exit(f"harvest: more than one % in {pattern}")
    out, i = "", 0
    while i < len(pattern):
        c = pattern[i]
        if pattern.startswith("**", i):
            out += ".*"
            i += 2
            continue
        if c == "%":
            out += "([^/]+)"
        else:
            out += "[^/]*" if c == "*" else "[^/]" if c == "?" else re.escape(c)
        i += 1
    return re.compile(out + "$")


def old_name(compat_list):
    """The upstream name the compatibility shim keeps (compat/commands.list: <old>-<x>)."""
    for line in open(compat_list, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            return line.split("-", 1)[0]
    sys.exit("harvest: compat/commands.list names no command")


def read_rules(path, tree, old):
    rules = []
    with open(path, encoding="utf-8") as fh:
        for n, line in enumerate(fh, 1):
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            action, pattern = line.split(None, 1)
            if ("%" in action) != ("%" in pattern):
                sys.exit(f"harvest: packages.map line {n}: % must be in both the package and the path")
            rules.append((action, glob_re(pattern.replace("$TREE", tree).replace("$OLD", old)), n))
    return rules


def read_relocations(path):
    pairs = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.split("#", 1)[0].strip()
            if line:
                a, b = line.split()
                pairs.append((a, b))
    # Longest first, so a path wins over a folder that holds it.
    return sorted(pairs, key=lambda ab: -len(ab[0]))


def relocate(path, pairs):
    """A moved path, or one inside a moved folder."""
    for a, b in pairs:
        if path == a:
            return b
        if path.startswith(a + "/"):
            return b + path[len(a):]
    return path


NAME_CHAR = re.compile(rb"[A-Za-z0-9._-]")
# Where a package keeps its versions of other packages' files (packages.map "divert:").
DIVERTED = "/usr/share/kaizian/diverted"


def rewrite(data, pairs):
    """Every reference to a moved path, in a text file; returns (data, count)."""
    count = 0
    for a, b in pairs:
        ab, bb = a.encode(), b.encode()
        start = 0
        while True:
            i = data.find(ab, start)
            if i < 0:
                break
            end = i + len(ab)
            # A whole name only: /usr/local/bin/kaizian-update, not .../kaizian-update-available.
            if end < len(data) and NAME_CHAR.match(data[end:end + 1]):
                start = end
                continue
            data = data[:i] + bb + data[end:]
            start = i + len(bb)
            count += 1
    return data, count


def nowrite(t, mode):
    """A mode without group and other write. The image's cp -a keeps the checkout's modes, so a
    checkout made with umask 002 would give group-writable files, and packages that differ by
    the build host's umask."""
    return mode if t == "l" else f"{int(mode, 8) & ~0o022:o}"


def unit_of(path, target):
    """(scope, verb, unit) for a link systemctl made under /etc/systemd, else None."""
    m = re.match(r"/etc/systemd/(system|user)/(.+)$", path)
    if not m:
        return None
    scope = "--global " if m.group(1) == "user" else ""
    rest, name = m.group(2), os.path.basename(path)
    if target == "/dev/null":
        return scope, "mask", name
    if "/" in rest and re.search(r"\.(wants|requires)/", rest + "/"):
        return scope, "enable", name
    return scope, "enable", os.path.basename(target)


def sort(before_p, after_p, owned_p, map_p, reloc_p, out, tree, compat_list):
    before, after = read_snap(before_p), read_snap(after_p)
    with open(owned_p, encoding="utf-8", errors="surrogateescape") as fh:
        owned = {line.rstrip("\n") for line in fh}
    rules = read_rules(map_p, tree, old_name(compat_list))
    pairs = read_relocations(reloc_p)

    def rule_for(p, kind=""):
        """The package of the first rule of this kind ("", "edit" or "divert") for p."""
        for action, rx, n in rules:
            k, _, pkg = action.rpartition(":")
            m = rx.match(p)
            if k == kind and m:
                return (pkg.replace("%", m.group(1)) if m.groups() else pkg), n
        return None, None

    errors, staged, units, edits, diverts, used = [], [], set(), [], [], set()
    for p in sorted(after):
        t, mode, data = after[p]
        if p in before:
            if before[p] != after[p] and t != "d":
                pkg, n = rule_for(p, "divert")
                if pkg is not None:
                    # Another package's file the image replaces: the package diverts the
                    # other aside (preinst) and puts the image's version in its place
                    # (postinst) from DIVERTED. Not shipped at the path itself: dpkg asks
                    # about a conffile shipped where another package's was diverted from.
                    diverts.append((pkg, p))
                    staged.append((pkg, t, nowrite(t, mode), data, p, DIVERTED + p))
                    used.add(n)
                    continue
                pkg, n = rule_for(p, "edit")
                if pkg is None:
                    errors.append(f"changed, and no edit rule allows it: {p}")
                else:
                    edits.append((pkg, p))
                    used.add(n)
            continue
        if p in owned:
            continue   # a Debian package's file (one a step installed, such as Yaru)
        pkg, n = rule_for(p)
        if pkg is None:
            errors.append(f"no rule in packages.map takes: {p}")
            continue
        used.add(n)
        if pkg == "-":
            continue
        u = unit_of(p, data) if t == "l" else None
        if u:
            units.add((pkg,) + u)
            continue
        staged.append((pkg, t, nowrite(t, mode), data, p, relocate(p, pairs)))
    for p in sorted(set(before) - set(after)):
        pkg, n = rule_for(p, "edit")
        if pkg is None:
            errors.append(f"removed, and no edit rule allows it: {p}")
        else:
            edits.append((pkg, p))
            used.add(n)
    # Two packages cannot ship one path.
    by_dest, dropped = {}, []
    for s in staged:
        by_dest.setdefault(s[5], []).append(s)
    for q, group in by_dest.items():
        if len(group) > 1 and not all(s[1] == "d" for s in group):
            errors.append(f"{q}: more than one package ships it ({', '.join(s[0] for s in group)})")
    # Every /usr/local path the image made must be moved by relocated.list.
    for pkg, t, mode, data, p, q in staged:
        if q.startswith("/usr/local/"):
            errors.append(f"{p}: in /usr/local, and relocated.list does not move it")
    for line_no in sorted({n for _, _, n in rules} - used):
        print(f"harvest: packages.map line {line_no} takes nothing", file=sys.stderr)
    if errors:
        for e in errors:
            print(f"harvest: {e}", file=sys.stderr)
        sys.exit(1)

    named = {a.rpartition(":")[2] for a, _, _ in rules} - {"-"}
    packages = sorted({p for p in named if "%" not in p} | {s[0] for s in staged})
    # The packages a % rule made, for kaizian-themes' Depends (kaizian-wallpapers-<theme>).
    per_name = sorted({s[0] for s in staged} - named)
    for pkg in packages:
        os.makedirs(os.path.join(out, pkg), exist_ok=True)
    rewritten = []
    image = []
    # Folders first, then files and links, so modes of folders made on the way are set last.
    for pkg, t, mode, data, p, q in sorted(staged, key=lambda s: (s[1] != "d", s[5])):
        dest = os.path.join(out, pkg) + q
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        if t == "d":
            os.makedirs(dest, exist_ok=True)
            os.chmod(dest, int(mode, 8))
        elif t == "l":
            target = relocate(data, pairs) if data.startswith("/") else data
            os.symlink(target, dest)
            data = target
        else:
            with open(p, "rb") as fh:
                content = fh.read()
            if b"/usr/local/" in content and b"\0" not in content[:8192]:
                content, n = rewrite(content, pairs)
                if n:
                    rewritten.append(f"{pkg}\t{n}\t{q}")
            with open(dest, "wb") as fh:
                fh.write(content)
            os.chmod(dest, int(mode, 8))
            data = hashlib.sha256(content).hexdigest()
        image.append(f"{pkg}\t{t}\t{mode}\t{data}\t{q}")

    def write(name, lines):
        with open(os.path.join(out, name), "w", encoding="utf-8", errors="surrogateescape") as fh:
            fh.writelines(line + "\n" for line in lines)

    write("image.list", image)
    write("edits.list", [f"{pkg}\t{p}" for pkg, p in sorted(edits)])
    write("diverts.list", [f"{pkg}\t{p}" for pkg, p in sorted(diverts)])
    write("units.list", [f"{pkg}\t{scope}{verb} {unit}" for pkg, scope, verb, unit in sorted(units)])
    with open(os.path.join(out, "wallpaper-depends"), "w", encoding="utf-8") as fh:
        fh.write(", ".join(p for p in per_name if p.startswith("kaizian-wallpapers-")) + "\n")
    write("relocated.list", sorted(rewritten) + [f"-\tmoved\t{p} -> {q}" for _, _, _, _, p, q in staged if p != q] + dropped)
    counts = {}
    for line in image:
        counts[line.split("\t", 1)[0]] = counts.get(line.split("\t", 1)[0], 0) + 1
    for pkg in packages:
        print(f"harvest: {pkg}: {counts.get(pkg, 0)} paths")
    print(f"harvest: {len(edits)} system files changed, {len(units)} units, {len(rewritten)} files rewritten for /usr")


def rewrite_tree(root, reloc_p):
    """Rewrites the moved paths in every text file under root (the app recipes)."""
    pairs = read_relocations(reloc_p)
    for top, _, files in os.walk(root):
        for f in files:
            p = os.path.join(top, f)
            if os.path.islink(p) or not os.path.isfile(p):
                continue
            with open(p, "rb") as fh:
                content = fh.read()
            if b"/usr/local/" not in content or b"\0" in content[:8192]:
                continue
            content, n = rewrite(content, pairs)
            if n:
                with open(p, "wb") as fh:
                    fh.write(content)
                print(f"rewritten for /usr: {p} ({n})")


if __name__ == "__main__":
    if sys.argv[1] == "snapshot":
        snapshot(sys.argv[2])
    elif sys.argv[1] == "sort":
        sort(*sys.argv[2:10])
    elif sys.argv[1] == "rewrite":
        rewrite_tree(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
