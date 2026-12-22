"""lib/hyprchroma-dark-reader's snapshot: one format, and anything else is refused, never guessed."""
import json
import tempfile
import unittest
from pathlib import Path

from test_safe_io import LIB, load

dark_reader = load("theme_sync_dark_reader", LIB / "hyprchroma-dark-reader")


class Snapshot(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="kz-plugins-a.")
        self.addCleanup(self.tmp.cleanup)
        self.state = Path(self.tmp.name)

    def write(self, value):
        path = self.state / dark_reader.SNAPSHOT
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value))

    def test_none_yet_is_empty(self):
        self.assertEqual(dark_reader.load_snapshot(self.state), dark_reader.empty_snapshot())

    def test_a_saved_snapshot_reads_back(self):
        snapshot = dark_reader.empty_snapshot()
        snapshot["targets"]["/home/u/.mozilla/firefox/p"] = {"browser": "firefox", "captured": False}
        dark_reader.save_snapshot(self.state, snapshot)
        self.assertEqual(dark_reader.load_snapshot(self.state), snapshot)

    def test_another_format_is_refused(self):
        self.write({"browserDesktop": "firefox.desktop", "browserProfile": "/p", "entries": {}})
        self.assertIsNone(dark_reader.load_snapshot(self.state))
        self.write({"version": 2, "targets": []})
        self.assertIsNone(dark_reader.load_snapshot(self.state))


if __name__ == "__main__":
    unittest.main()
