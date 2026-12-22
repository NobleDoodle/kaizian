"""kaizian-agent-account-state: the registry of Claude, Codex and Grok accounts, where each login
lives, seating a Claude login in ~/.claude, removal and promotion, and the limit alerts."""

from __future__ import annotations

import datetime as dt
import json
import os
import subprocess
import unittest
from pathlib import Path

from fixtures import BIN, ScratchHome, claude_login, codex_login, grok_login, load_command, mode, write

accounts = load_command("kaizian-agent-account-state")
NOW = dt.datetime(2026, 12, 1, 12, tzinfo=dt.timezone.utc)


class Registry(ScratchHome):
  def add(self, provider: str, label: str, login) -> dict:
    pending = accounts.begin(provider, label)
    login(pending)
    return accounts.register(provider, label, pending)

  def add_claude(self, label: str, uuid: str, email: str) -> dict:
    return self.add("claude", label, lambda home: claude_login(home, home / ".claude.json", uuid, email, "tok-" + uuid))

  def primary_claude(self) -> None:
    claude_login(self.home / ".claude", self.home / ".claude.json", "u-main", "main@example.com", "tok-u-main")

  def cli(self, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([str(BIN / "kaizian-agent-account-state"), *args], capture_output=True, text=True)

  # ---- reading
  def test_primary_login_is_the_main_account(self) -> None:
    self.primary_claude()
    codex_login(self.home / ".codex", "c-main", "me@example.com")
    grok_login(self.home / ".grok", "g-main", "me@x.example")
    listed = json.loads(self.cli("list").stdout)
    self.assertEqual([r["provider"] for r in listed], ["claude", "codex", "grok"])
    claude, codex, grok = (r["accounts"][0] for r in listed)
    self.assertEqual((claude["id"], claude["email"], claude["plan"], claude["signedIn"]), ("main", "main@example.com", "Max 20x", True))
    self.assertEqual((codex["email"], codex["plan"]), ("me@example.com", "Pro"))
    self.assertEqual((grok["email"], grok["plan"]), ("me@x.example", "SuperGrok"))
    self.assertEqual(self.cli("home", "codex").stdout, "")

  def test_signed_out_and_unreadable_files(self) -> None:
    write(self.home / ".claude.json", "{not json")
    summary = json.loads(self.cli("registry", "claude").stdout)
    self.assertFalse(summary["accounts"][0]["signedIn"])
    self.assertEqual(self.cli("registry", "gemini").returncode, 1)

  # ---- adding
  def test_register_makes_a_private_home_sharing_the_rest(self) -> None:
    self.primary_claude()
    entry = self.add_claude("Work", "u-work", "work@example.com")
    home = Path(entry["home"])
    self.assertEqual((entry["id"], entry["email"]), ("work", "work@example.com"))
    self.assertEqual(home, self.home / ".local/state/kaizian/agents/accounts/claude/work")
    self.assertEqual(mode(home), 0o700)
    self.assertEqual(mode(accounts.registry_path("claude")), 0o600)
    self.assertEqual(mode(home.parent), 0o700)
    self.assertEqual(os.readlink(home / "projects"), str(self.home / ".claude/projects"))
    self.assertEqual(os.readlink(home / "settings.json"), str(self.home / ".claude/settings.json"))
    self.assertFalse((home / accounts.LOGIN_RECEIPT).exists())
    self.assertEqual(list((home.parent / ".pending").iterdir()), [])

  def test_register_carries_claude_settings(self) -> None:
    self.primary_claude()
    config = json.loads((self.home / ".claude.json").read_text())
    config.update({"mcpServers": {"x": {}}, "theme": "dark", "secret": "not carried"})
    write(self.home / ".claude.json", config)
    entry = self.add_claude("Work", "u-work", "work@example.com")
    carried = json.loads((Path(entry["home"]) / ".claude.json").read_text())
    self.assertEqual((carried["mcpServers"], carried["theme"]), ({"x": {}}, "dark"))
    self.assertNotIn("secret", carried)

  def test_register_refuses_the_same_account_twice(self) -> None:
    self.primary_claude()
    with self.assertRaisesRegex(accounts.AccountError, "That's Main"):
      self.add_claude("Again", "u-main", "main@example.com")
    self.assertEqual([a["id"] for a in accounts.load("claude")["accounts"]], ["main"])

  def test_register_refuses_an_unfinished_login(self) -> None:
    pending = accounts.begin("codex", "Half")
    with self.assertRaisesRegex(accounts.AccountError, "didn't finish"):
      accounts.register("codex", "Half", pending)
    self.assertFalse(pending.exists())
    pending = accounts.begin("claude", "Half")
    write(pending / ".claude.json", {"oauthAccount": {"accountUuid": "u-half"}})
    with self.assertRaises(accounts.AccountError):
      accounts.register("claude", "Half", pending)

  def test_register_refuses_a_home_outside_pending(self) -> None:
    elsewhere = self.home / "elsewhere"
    codex_login(elsewhere, "c-x", "x@example.com")
    with self.assertRaisesRegex(accounts.AccountError, "not a pending"):
      accounts.register("codex", "X", elsewhere)
    self.assertTrue((elsewhere / "auth.json").exists())

  def test_ids_avoid_reserved_words_and_clashes(self) -> None:
    codex_login(self.home / ".codex", "c-main", "me@example.com")
    first = self.add("codex", "Next", lambda h: codex_login(h, "c-1", "one@example.com"))
    second = self.add("codex", "Next", lambda h: codex_login(h, "c-2", "two@example.com"))
    self.assertEqual((first["id"], second["id"]), ("next-2", "next-3"))
    unnamed = self.add("codex", "", lambda h: codex_login(h, "c-3", "three@example.com"))
    self.assertEqual((unnamed["id"], unnamed["label"]), ("three", "three"))

  def test_recover_registers_a_login_left_by_a_dead_process(self) -> None:
    pending = accounts.begin("codex", "Late", owner=2 ** 22 + 1)
    codex_login(pending, "c-late", "late@example.com")
    recovered = accounts.recover("codex")
    self.assertEqual([e["id"] for e in recovered], ["late"])

  # ---- switching
  def test_use_codex_changes_the_home_new_sessions_get(self) -> None:
    codex_login(self.home / ".codex", "c-main", "me@example.com")
    two = self.add("codex", "Two", lambda h: codex_login(h, "c-2", "two@example.com"))
    result = json.loads(self.cli("use", "codex", "two").stdout)
    self.assertEqual((result["previous"]["id"], result["active"]["id"], result["seated"]), ("main", "two", False))
    self.assertEqual(self.cli("home", "codex").stdout.strip(), two["home"])
    self.assertEqual(json.loads(self.cli("use", "codex").stdout)["active"]["id"], "main")
    self.assertEqual(self.cli("use", "codex", "nobody").returncode, 1)

  def test_use_claude_seats_the_login_in_claude_home(self) -> None:
    self.primary_claude()
    config = json.loads((self.home / ".claude.json").read_text())
    config["projects"] = {"/w": {"trusted": True}}
    write(self.home / ".claude.json", config)
    work = self.add_claude("Work", "u-work", "work@example.com")
    result = json.loads(self.cli("use", "claude", "work").stdout)
    self.assertEqual((result["seated"], result["moved"]), (True, True))
    seated = json.loads((self.home / ".claude/.credentials.json").read_text())
    self.assertEqual(seated["claudeAiOauth"]["accessToken"], "tok-u-work")
    profile = json.loads((self.home / ".claude.json").read_text())
    self.assertEqual(profile["oauthAccount"]["accountUuid"], "u-work")
    self.assertEqual(profile["projects"], {"/w": {"trusted": True}})
    # One copy of a login: the added home's is gone, the primary's parked.
    self.assertFalse((Path(work["home"]) / ".credentials.json").exists())
    parked = self.home / ".local/state/kaizian/agents/accounts/claude/.primary"
    self.assertEqual(json.loads((parked / ".credentials.json").read_text())["claudeAiOauth"]["accessToken"], "tok-u-main")
    self.assertEqual(mode(self.home / ".claude/.credentials.json"), 0o600)
    self.assertEqual(self.cli("home", "claude").stdout, "")
    registry = json.loads(accounts.registry_path("claude").read_text())
    self.assertEqual(registry["seated"], "work")
    self.assertNotIn("tok-", accounts.registry_path("claude").read_text())
    # And back.
    json.loads(self.cli("use", "claude", "main").stdout)
    self.assertEqual(json.loads((self.home / ".claude/.credentials.json").read_text())["claudeAiOauth"]["accessToken"], "tok-u-main")
    self.assertEqual(json.loads((Path(work["home"]) / ".credentials.json").read_text())["claudeAiOauth"]["accessToken"], "tok-u-work")

  def test_settle_finishes_a_move_cut_short(self) -> None:
    self.primary_claude()
    work = self.add_claude("Work", "u-work", "work@example.com")
    # ~/.claude got Work's token, but the registry still says Main is seated.
    (self.home / ".claude/.credentials.json").write_text((Path(work["home"]) / ".credentials.json").read_text())
    registry = accounts.load("claude")
    accounts.settle("claude", registry)
    self.assertEqual(registry["seated"], "work")
    self.assertFalse((Path(work["home"]) / ".credentials.json").exists())
    self.assertEqual(json.loads((self.home / ".claude.json").read_text())["oauthAccount"]["accountUuid"], "u-work")

  def test_an_unreadable_account_file_stops_a_move(self) -> None:
    self.primary_claude()
    self.add_claude("Work", "u-work", "work@example.com")
    (self.home / ".claude.json").write_text("{broken")
    run = self.cli("use", "claude", "work")
    self.assertEqual(run.returncode, 1)
    self.assertIn("can't be read", run.stderr)
    self.assertEqual(json.loads((self.home / ".claude/.credentials.json").read_text())["claudeAiOauth"]["accessToken"], "tok-u-main")

  # ---- renaming, removing
  def test_rename_moves_active_and_seated_with_it(self) -> None:
    self.primary_claude()
    work = self.add_claude("Work", "u-work", "work@example.com")
    accounts.use("claude", "work")
    renamed = accounts.rename("claude", "work", "Office")
    registry = accounts.load("claude")
    self.assertEqual((renamed["id"], registry["active"], registry["seated"]), ("office", "office", "office"))
    self.assertEqual(renamed["home"], work["home"])
    with self.assertRaises(accounts.AccountError):
      accounts.rename("claude", "office", "  ")

  def test_remove_an_added_account(self) -> None:
    codex_login(self.home / ".codex", "c-main", "me@example.com")
    two = self.add("codex", "Two", lambda h: codex_login(h, "c-2", "two@example.com"))
    accounts.use("codex", "two")
    removed = accounts.remove("codex", "two")
    self.assertFalse(removed["last"])
    self.assertFalse(Path(two["home"]).exists())
    self.assertTrue((self.home / ".codex/auth.json").exists())
    self.assertEqual(accounts.load("codex")["active"], "main")

  def test_remove_the_primary_promotes_the_next(self) -> None:
    codex_login(self.home / ".codex", "c-main", "me@example.com")
    two = self.add("codex", "Two", lambda h: codex_login(h, "c-2", "two@example.com"))
    accounts.remove("codex", "main")
    registry = accounts.load("codex")
    self.assertEqual([(a["id"], a["primary"], a["home"]) for a in registry["accounts"]], [("two", True, "")])
    self.assertEqual(json.loads((self.home / ".codex/auth.json").read_text())["tokens"]["account_id"], "c-2")
    self.assertFalse(Path(two["home"]).exists())

  def test_remove_the_seated_claude_account_seats_another(self) -> None:
    self.primary_claude()
    self.add_claude("Work", "u-work", "work@example.com")
    accounts.use("claude", "work")
    accounts.remove("claude", "work")
    registry = accounts.load("claude")
    self.assertEqual((registry["seated"], registry["active"]), ("main", "main"))
    self.assertEqual(json.loads((self.home / ".claude/.credentials.json").read_text())["claudeAiOauth"]["accessToken"], "tok-u-main")

  def test_remove_the_only_account_signs_it_out_here(self) -> None:
    self.primary_claude()
    removed = accounts.remove("claude", "main")
    self.assertTrue(removed["last"])
    self.assertFalse((self.home / ".claude/.credentials.json").exists())
    self.assertNotIn("oauthAccount", json.loads((self.home / ".claude.json").read_text()))

  def test_remove_home_never_leaves_the_accounts_root(self) -> None:
    outside = self.home / "keep"
    outside.mkdir()
    accounts.remove_home("codex", outside)
    self.assertTrue(outside.exists())

  # ---- shared files
  def test_link_shared_keeps_what_is_there(self) -> None:
    (self.home / ".codex").mkdir()
    target = self.home / "added"
    write(target / "config.toml", "mine")
    (self.home / "dotfiles-missing").symlink_to(self.home / "nowhere")
    (self.home / ".codex" / "skills").symlink_to(self.home / "nowhere")
    accounts.link_shared("codex", target)
    self.assertEqual((target / "config.toml").read_text(), "mine")
    self.assertFalse((self.home / "nowhere").exists())
    self.assertTrue((target / "sessions").is_symlink())

  def test_write_private_keeps_a_symlink(self) -> None:
    real = write(self.home / "dotfiles/claude.json", "{}")
    link = self.home / ".claude.json"
    link.symlink_to(real)
    accounts.write_private(link, '{"a": 1}')
    self.assertTrue(link.is_symlink())
    self.assertEqual((real.read_text(), mode(real)), ('{"a": 1}', 0o600))

  # ---- threshold and alerts
  def test_threshold_is_clamped(self) -> None:
    self.assertEqual(accounts.set_threshold("codex", "30")["threshold"], 50)
    self.assertEqual(accounts.set_threshold("codex", "120")["threshold"], 100)
    with self.assertRaises(accounts.AccountError):
      accounts.set_threshold("codex", "most")

  def registry(self, **extra) -> dict:
    base = {"active": "a", "threshold": 90, "alert": "", "held": "", "accounts": [{"id": "a", "label": "A"}, {"id": "b", "label": "B"}, {"id": "c", "label": "C"}]}
    return base | extra

  @staticmethod
  def limit(percent: float, hours: float = 5) -> list[dict]:
    return [{"percent": percent, "resetsAt": (NOW + dt.timedelta(hours=hours)).isoformat()}]

  def test_decide_offers_the_account_with_most_room(self) -> None:
    usage = {"a": self.limit(0.95), "b": self.limit(0.5), "c": self.limit(0.2)}
    decision = accounts.decide(self.registry(), usage, NOW)
    self.assertEqual((decision["action"], decision["to"]["id"], decision["alert"]), ("notify", "c", "notify:a:c"))
    self.assertIsNone(accounts.decide(self.registry(alert="notify:a:c"), usage, NOW))
    # Fresh numbers win over stale ones when both have room.
    self.assertEqual(accounts.decide(self.registry(), usage, NOW, frozenset({"c"}))["to"]["id"], "b")

  def test_decide_after_a_reset_and_when_held(self) -> None:
    passed = [{"percent": 0.99, "resetsAt": (NOW - dt.timedelta(minutes=1)).isoformat()}]
    self.assertIsNone(accounts.decide(self.registry(), {"a": passed}, NOW))
    usage = {"a": self.limit(0.95), "b": self.limit(0.1)}
    self.assertIsNone(accounts.decide(self.registry(held="a"), usage, NOW))
    self.assertEqual(accounts.decide(self.registry(held="a"), {"a": self.limit(0.2)}, NOW), {"action": "clear", "release": True})

  def test_decide_exhausted_names_the_soonest_reset(self) -> None:
    usage = {"a": self.limit(0.95, 1), "b": self.limit(0.99, 3), "c": self.limit(0.97, 2)}
    decision = accounts.decide(self.registry(), usage, NOW)
    self.assertEqual((decision["action"], decision["soonest"][1]["id"]), ("exhausted", "a"))
    del usage["c"]
    self.assertIsNone(accounts.decide(self.registry(), usage, NOW))

  def test_alert_notifies_with_a_switch_action(self) -> None:
    codex_login(self.home / ".codex", "c-main", "me@example.com")
    self.add("codex", "Two", lambda h: codex_login(h, "c-2", "two@example.com"))
    write(accounts.usage_record_path("codex"), {"accounts": [
      {"id": "main", "limits": self.limit(0.97)},
      {"id": "two", "limits": self.limit(0.1)},
    ]})
    accounts.alert("codex", NOW)
    self.assertEqual(self.recorded()[1:], [
      "kaizian-notification-send|--app-name|Kaizian Agents|-g|󰚩|Main is at 97% of a Codex limit|Two is at 10%. Click to switch new sessions to it.|--exec|kaizian-agent-account-use|codex|two",
    ])
    accounts.alert("codex", NOW)
    self.assertEqual(len(self.recorded()), 2)

  def test_alert_skips_signed_out_accounts(self) -> None:
    usage = {"accounts": [{"id": "a", "limits": self.limit(0.9)}, {"id": "b", "usageStatusText": "Waiting for auth", "limits": self.limit(0.1)}]}
    write(accounts.usage_record_path("codex"), usage)
    self.assertEqual(accounts.usage_by_account("codex")[0], {"a": self.limit(0.9)})

  def test_duration_text(self) -> None:
    self.assertEqual(accounts.duration(dt.timedelta(days=2, hours=3)), "2d 3h")
    self.assertEqual(accounts.duration(dt.timedelta(seconds=10)), "1m")


if __name__ == "__main__":
  unittest.main()
