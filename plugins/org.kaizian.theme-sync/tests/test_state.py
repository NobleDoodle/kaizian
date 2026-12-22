"""lib/theme-sync-state: window dispatches go out in Hyprland's Lua form only, and a profile's
old-named files go the next time it is written with the app closed."""
import os
import tempfile
import unittest
from pathlib import Path

from test_safe_io import LIB, load

state = load("theme_sync_state", LIB / "theme-sync-state")


class WindowDispatch(unittest.TestCase):
    def use(self, answer):
        calls = []
        saved = state.hyprctl
        state.hyprctl = lambda *args: calls.append(args) or answer
        self.addCleanup(setattr, state, "hyprctl", saved)
        return calls

    def test_one_lua_dispatch(self):
        calls = self.use("ok")
        self.assertTrue(state.close_window("0x55d1"))
        self.assertEqual(calls, [("dispatch", 'hl.dsp.window.close({ window = "address:0x55d1" })')])

    def test_an_error_is_not_retried_in_the_old_syntax(self):
        calls = self.use("error: no such window")
        self.assertFalse(state.move_window_silently("0x55d1", "special:x"))
        self.assertEqual(len(calls), 1)

    def test_bad_addresses_never_reach_hyprctl(self):
        calls = self.use("ok")
        self.assertFalse(state.close_window('0x1" }) os.exit() --'))
        self.assertEqual(calls, [])


class OldProfileNames(unittest.TestCase):
    """A profile migration 0022 found open keeps hyprchroma.css until Theme Sync writes it again
    with the app closed."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="kz-plugins-a.")
        self.addCleanup(tmp.cleanup)
        self.anchor = Path(tmp.name)
        os.chmod(self.anchor, 0o700)
        self.chrome = self.anchor / "abc.default" / "chrome"
        self.chrome.mkdir(parents=True)
        (self.chrome / "hyprchroma.css").write_text("old")
        (self.chrome / "userChrome.css").write_text('@import url("hyprchroma.css");\n#nav-bar {}\n')
        self.profile = state.BrowserProfile(str(self.anchor), ("abc.default",))
        saved = state.profile_holders
        self.addCleanup(setattr, state, "profile_holders", saved)

    def holders(self, pids):
        state.profile_holders = lambda profile: list(pids)

    def test_with_the_app_closed_the_old_names_go_and_the_new_ones_are_written(self):
        self.holders([])
        self.assertEqual(state.sync_firefox_profile(self.profile, "new", {}), [])
        self.assertFalse((self.chrome / "hyprchroma.css").exists())
        self.assertEqual((self.chrome / "kaizian-theme-sync.css").read_text(), "new")
        self.assertEqual((self.chrome / "userChrome.css").read_text(),
                         '@import url("kaizian-theme-sync.css");\n#nav-bar {}\n')

    def test_while_the_app_is_open_they_wait_and_its_pids_say_so(self):
        self.holders([4242])
        self.assertEqual(state.sync_firefox_profile(self.profile, "new", {}), [4242])
        self.assertEqual((self.chrome / "hyprchroma.css").read_text(), "old")
        self.assertIn('@import url("hyprchroma.css");', (self.chrome / "userChrome.css").read_text())

    def test_a_revert_takes_them_out_too_and_keeps_the_record_while_open(self):
        manifest = {}
        self.holders([4242])
        state.sync_firefox_profile(self.profile, "new", manifest)
        self.assertEqual(state.revert_firefox_profile(self.profile, manifest), [4242])
        self.assertIn(str(self.profile), manifest["browsers"]["firefox"])
        self.holders([])
        self.assertEqual(state.revert_firefox_profile(self.profile, manifest), [])
        self.assertEqual(sorted(p.name for p in self.chrome.iterdir()), ["userChrome.css"])
        self.assertEqual((self.chrome / "userChrome.css").read_text(), "#nav-bar {}\n")

    def test_a_profile_without_old_files_never_asks_who_holds_it(self):
        (self.chrome / "hyprchroma.css").unlink()
        state.profile_holders = lambda profile: self.fail("asked")
        self.assertEqual(state.sync_firefox_profile(self.profile, "new", {}), [])


if __name__ == "__main__":
    unittest.main()
