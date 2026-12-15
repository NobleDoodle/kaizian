#!/usr/bin/env python3
"""Put the walk's settings snapshot back without ever emptying a folder that Hyprland or the
shell watches: only changed files are rewritten, each through a temporary file and an atomic
rename, and only files the action added are removed.

    restore.py <snapshot> <home> <dir>...     (dirs relative to both, e.g. .config/hypr)
"""
import filecmp, os, shutil, sys


def same(src, dst):
    if os.path.islink(src) or os.path.islink(dst):
        return os.path.islink(src) and os.path.islink(dst) and os.readlink(src) == os.readlink(dst)
    return (os.path.isfile(dst) and os.stat(src).st_mode == os.stat(dst).st_mode
            and filecmp.cmp(src, dst, shallow=False))


def put(src, dst):
    if same(src, dst):
        return False
    if os.path.isdir(dst) and not os.path.islink(dst):
        shutil.rmtree(dst)
    tmp = dst + ".walk-restore"
    if os.path.lexists(tmp):
        os.remove(tmp)
    if os.path.islink(src):
        os.symlink(os.readlink(src), tmp)
    else:
        shutil.copy2(src, tmp)
    os.replace(tmp, dst)
    return True


def restore(snap, live):
    changed = 0
    for root, dirs, files in os.walk(live, topdown=False):          # what the action added
        rel = os.path.relpath(root, live)
        for name in files + [d for d in dirs if os.path.islink(os.path.join(root, d))]:
            if not os.path.lexists(os.path.join(snap, rel, name)):
                os.remove(os.path.join(root, name)); changed += 1
        for name in dirs:
            path = os.path.join(root, name)
            if not os.path.islink(path) and not os.path.lexists(os.path.join(snap, rel, name)):
                shutil.rmtree(path); changed += 1
    for root, dirs, files in os.walk(snap):                         # what it changed
        rel = os.path.relpath(root, snap)
        target = os.path.normpath(os.path.join(live, rel))
        if os.path.islink(target) or (os.path.lexists(target) and not os.path.isdir(target)):
            os.remove(target)
        os.makedirs(target, exist_ok=True)
        for name in files + [d for d in dirs if os.path.islink(os.path.join(root, d))]:
            changed += put(os.path.join(root, name), os.path.join(target, name))
    return changed


def main():
    snap, home, dirs = sys.argv[1], sys.argv[2], sys.argv[3:]
    for d in dirs:
        s, h = os.path.join(snap, d), os.path.join(home, d)
        if os.path.isdir(s):
            try:
                n = restore(s, h)
                if n: print(f"{d}: {n} restored")
            except OSError as e:
                print(f"{d}: {e}")


if __name__ == "__main__":
    main()
