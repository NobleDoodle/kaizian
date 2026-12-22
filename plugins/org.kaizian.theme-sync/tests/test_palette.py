"""lib/theme-sync-palette: the Kaizian theme's palette, from Kaizian's resolver alone."""
import contextlib
import io
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_safe_io import LIB, load

palette = load("theme_sync_palette", LIB / "theme-sync-palette")

COLORS = {key: "#%06x" % (index * 0x0a0b0c) for index, key in enumerate(palette.REQUIRED, 1)}


class FakeKaizian:
    def __init__(self, colors, mode="dark", status=0):
        self.calls = []
        self.out = "".join(f"{k}\t{v}\n" for k, v in colors.items()) + f"mode\t{mode}\n"
        self.status = status

    def __call__(self, argv, **_):
        self.calls.append(argv)
        out = self.out if argv[:3] == ["kaizian", "theme", "color"] else "tokyo-night\n"
        return subprocess.CompletedProcess(argv, self.status, out, "")


class Resolve(unittest.TestCase):
    def use(self, fake):
        saved = palette.subprocess.run
        palette.subprocess.run = fake
        self.addCleanup(setattr, palette.subprocess, "run", saved)
        return fake

    def test_the_whole_palette_in_one_run(self):
        fake = self.use(FakeKaizian(COLORS, mode="Light"))
        resolved = palette.resolve()
        self.assertEqual(fake.calls, [["kaizian", "theme", "color", "--all"]])
        self.assertEqual({k: resolved[k] for k in palette.REQUIRED}, COLORS)
        self.assertEqual(resolved["mode"], "light")

    def test_a_missing_or_malformed_color_is_refused(self):
        broken = dict(COLORS, accent="red", muted="")
        self.use(FakeKaizian(broken))
        with self.assertRaises(SystemExit) as raised:
            palette.resolve()
        self.assertIn("accent", str(raised.exception))
        self.assertIn("muted", str(raised.exception))

    def test_kaizian_failing_is_said(self):
        self.use(FakeKaizian(COLORS, status=1))
        with self.assertRaises(SystemExit):
            palette.resolve()

    def test_a_palette_file_is_not_a_source(self):
        with tempfile.TemporaryDirectory(prefix="kz-plugins-a.") as config:
            (Path(config) / "kaizian-theme-sync").mkdir()
            (Path(config) / "kaizian-theme-sync/palette.toml").write_text(
                "".join(f'{k} = "#000000"\n' for k in palette.REQUIRED))
            saved = os.environ.get("XDG_CONFIG_HOME")
            os.environ["XDG_CONFIG_HOME"] = config
            try:
                fake = self.use(FakeKaizian(COLORS))
                self.assertEqual(palette.resolve()["accent"], COLORS["accent"])
                self.assertTrue(fake.calls)
            finally:
                if saved is None:
                    del os.environ["XDG_CONFIG_HOME"]
                else:
                    os.environ["XDG_CONFIG_HOME"] = saved

    def test_for_sync_adds_the_theme_name(self):
        self.use(FakeKaizian(COLORS))
        out = io.StringIO()
        saved = palette.sys.argv
        palette.sys.argv = ["theme-sync-palette", "--for-sync"]
        try:
            with contextlib.redirect_stdout(out):
                self.assertEqual(palette.main(), 0)
        finally:
            palette.sys.argv = saved
        lines = dict(line.split("\t") for line in out.getvalue().splitlines())
        self.assertEqual(lines["source_id"], "tokyo-night")
        self.assertEqual(lines["background"], COLORS["background"])


if __name__ == "__main__":
    unittest.main()
