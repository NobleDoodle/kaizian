"""Theme Sync's safe-I/O helpers: writes through a verified directory, capped reads, the
trusted PATH and lock files. Run by python.test.mjs, or: python3 -m unittest discover tests"""
import importlib.machinery
import importlib.util
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"


def load(name, path):
    saved = os.environ.get("PATH")
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    os.environ["PATH"] = saved  # importing pins PATH, as the helpers do at start
    return module


safe_io = load("theme_sync_state", LIB / "hyprchroma-state")


class Scratch(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        os.chmod(self.dir, 0o700)

    def tearDown(self):
        for root, dirs, _ in os.walk(self.dir):
            for d in dirs:
                os.chmod(os.path.join(root, d), 0o700)
        self.tmp.cleanup()


class AtomicWrite(Scratch):
    def test_writes_and_leaves_no_temporary(self):
        target = self.dir / "a" / "b" / "file.css"
        safe_io.atomic_write(target, "one")
        self.assertEqual(target.read_text(), "one")
        self.assertEqual(os.listdir(target.parent), ["file.css"])
        self.assertEqual(stat.S_IMODE(os.stat(target.parent).st_mode), 0o700)

    def test_new_file_is_0644_and_an_existing_mode_is_kept(self):
        target = self.dir / "file"
        safe_io.atomic_write(target, b"x")
        self.assertEqual(stat.S_IMODE(os.stat(target).st_mode), 0o644)
        os.chmod(target, 0o600)
        safe_io.atomic_write(target, b"y")
        self.assertEqual(stat.S_IMODE(os.stat(target).st_mode), 0o600)
        safe_io.atomic_write(target, b"z", mode=0o755)
        self.assertEqual(stat.S_IMODE(os.stat(target).st_mode), 0o755)

    def test_replaces_a_planted_symlink_instead_of_writing_through_it(self):
        elsewhere = self.dir / "elsewhere"
        elsewhere.write_text("keep")
        link = self.dir / "file"
        link.symlink_to(elsewhere)
        safe_io.atomic_write(link, "new")
        self.assertFalse(link.is_symlink())
        self.assertEqual(link.read_text(), "new")
        self.assertEqual(elsewhere.read_text(), "keep")

    def test_follows_a_linked_directory_of_this_user(self):
        real = self.dir / "dotfiles"
        real.mkdir(mode=0o700)
        (self.dir / "config").symlink_to(real)
        safe_io.atomic_write(self.dir / "config" / "file", "linked")
        self.assertEqual((real / "file").read_text(), "linked")

    def test_refuses_a_directory_others_can_write(self):
        shared = self.dir / "shared"
        shared.mkdir()
        os.chmod(shared, 0o777)
        with self.assertRaises(OSError):
            safe_io.atomic_write(shared / "file", "x")
        self.assertFalse((shared / "file").exists())

    def test_a_sticky_shared_directory_is_allowed(self):
        shared = self.dir / "sticky"
        shared.mkdir()
        os.chmod(shared, 0o1777)
        safe_io.atomic_write(shared / "file", "x")
        self.assertEqual((shared / "file").read_text(), "x")

    def test_atomic_write_at_takes_plain_names_only(self):
        descriptor = safe_io.open_dir(self.dir)
        try:
            for name in ("", ".", "..", "a/b"):
                with self.assertRaises(OSError):
                    safe_io.atomic_write_at(descriptor, name, "x")
            safe_io.atomic_write_at(descriptor, "plain", "x")
        finally:
            os.close(descriptor)
        self.assertEqual((self.dir / "plain").read_text(), "x")


class OpenDir(Scratch):
    def test_missing_without_create_raises(self):
        with self.assertRaises(FileNotFoundError):
            safe_io.open_dir(self.dir / "missing")

    def test_relative_paths_resolve_absolute(self):
        descriptor = safe_io.open_dir(".")
        os.close(descriptor)

    def test_a_file_is_not_a_directory(self):
        (self.dir / "file").write_text("x")
        with self.assertRaises(OSError):
            safe_io.open_dir(self.dir / "file")


class SafeRead(Scratch):
    def test_reads_a_regular_file(self):
        (self.dir / "f").write_text("hello")
        self.assertEqual(safe_io.safe_read(self.dir / "f", 100), "hello")

    def test_none_for_missing_oversized_and_not_utf8(self):
        (self.dir / "big").write_text("x" * 11)
        (self.dir / "bin").write_bytes(b"\xff\xfe")
        self.assertIsNone(safe_io.safe_read(self.dir / "missing", 10))
        self.assertIsNone(safe_io.safe_read(self.dir / "big", 10))
        self.assertEqual(safe_io.safe_read(self.dir / "big", 11), "x" * 11)
        self.assertIsNone(safe_io.safe_read(self.dir / "bin", 10))

    def test_a_fifo_is_refused_without_blocking(self):
        os.mkfifo(self.dir / "fifo")
        self.assertIsNone(safe_io.safe_read(self.dir / "fifo", 10))

    def test_a_directory_others_can_write_is_refused(self):
        shared = self.dir / "shared"
        shared.mkdir()
        (shared / "f").write_text("x")
        os.chmod(shared, 0o777)
        self.assertIsNone(safe_io.safe_read(shared / "f", 10))


class PrepareLock(Scratch):
    def test_only_lock_names(self):
        with self.assertRaises(ValueError):
            safe_io.prepare_lock(self.dir / "settings.json")

    def test_a_planted_symlink_or_fifo_becomes_a_private_file(self):
        victim = self.dir / "victim"
        victim.write_text("keep")
        (self.dir / "a.lock").symlink_to(victim)
        os.mkfifo(self.dir / "b.lock")
        for name in ("a.lock", "b.lock"):
            safe_io.prepare_lock(self.dir / name)
            info = os.lstat(self.dir / name)
            self.assertTrue(stat.S_ISREG(info.st_mode), name)
            self.assertEqual(stat.S_IMODE(info.st_mode), 0o600, name)
        self.assertEqual(victim.read_text(), "keep")


class TrustedPath(Scratch):
    def test_only_root_owned_directories_others_cannot_write(self):
        mine = self.dir / "bin"
        mine.mkdir()
        saved = safe_io.PATH_CANDIDATES
        try:
            safe_io.PATH_CANDIDATES = (str(mine), "/usr/bin")
            self.assertEqual(safe_io.trusted_path(), "/usr/bin")
            safe_io.PATH_CANDIDATES = (str(mine),)
            self.assertEqual(safe_io.trusted_path(), str(mine))  # the fixed set, never the inherited PATH
        finally:
            safe_io.PATH_CANDIDATES = saved

    def test_the_bash_entry_points_agree(self):
        script = (ROOT / "bin/hyprchroma").read_text()
        start = script.index("hyprchroma_trusted_path() {")
        end = script.index("\n}\n", start) + 3
        bash = subprocess.run(["bash", "-c", script[start:end] + "hyprchroma_trusted_path"],
                              capture_output=True, text=True, check=True).stdout
        self.assertEqual(bash, safe_io.trusted_path())


if __name__ == "__main__":
    unittest.main()
