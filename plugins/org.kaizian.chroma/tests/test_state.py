"""lib/hyprchroma-state: window dispatches go out in Hyprland's Lua form only."""
import unittest

from test_safe_io import LIB, load

state = load("theme_sync_state", LIB / "hyprchroma-state")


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


if __name__ == "__main__":
    unittest.main()
