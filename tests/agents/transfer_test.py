"""kaizian-agent-account-transfer: the stream `kaizian agent account copy` sends over SSH. Export
from one scratch home, import into another; every malformed stream is refused before anything is
written, and a failed import puts back what was there."""

from __future__ import annotations

import json
import os
import subprocess
from pathlib import Path

from fixtures import BIN, ScratchHome, claude_login, codex_login, grok_login, mode, write

TRANSFER = str(BIN / "kaizian-agent-account-transfer")
STATE = str(BIN / "kaizian-agent-account-state")


class Transfer(ScratchHome):
  def setUp(self) -> None:
    super().setUp()
    self.source = self.home
    self.dest = self.root / "dest"
    self.dest.mkdir()

  def env(self, home: Path) -> dict:
    return dict(os.environ, HOME=str(home), XDG_STATE_HOME=str(home / ".local/state"))

  def run_in(self, home: Path, *args: str, stdin: str = "", command: str = TRANSFER) -> subprocess.CompletedProcess:
    return subprocess.run([command, *args], input=stdin, capture_output=True, text=True, env=self.env(home))

  def add(self, home: Path, provider: str, label: str, login) -> dict:
    pending = Path(self.run_in(home, "begin", provider, label, command=STATE).stdout.strip())
    login(pending)
    run = self.run_in(home, "register", provider, label, str(pending), command=STATE)
    self.assertEqual(run.returncode, 0, run.stderr)
    return json.loads(run.stdout)

  def signed_in_source(self) -> None:
    claude_login(self.source / ".claude", self.source / ".claude.json", "u-main", "main@example.com", "tok-main")
    self.add(self.source, "claude", "Work", lambda h: claude_login(h, h / ".claude.json", "u-work", "work@example.com", "tok-work"))
    codex_login(self.source / ".codex", "c-main", "me@example.com")
    grok_login(self.source / ".grok", "g-main", "me@x.example")

  def export(self, *args: str) -> str:
    run = self.run_in(self.source, "export", *args)
    self.assertEqual(run.returncode, 0, run.stderr)
    return run.stdout

  def registry(self, home: Path, provider: str) -> dict:
    return json.loads(self.run_in(home, "registry", provider, command=STATE).stdout)

  # ---- the round trip
  def test_export_import_round_trip(self) -> None:
    self.signed_in_source()
    stream = self.export()
    run = self.run_in(self.dest, "import", stdin=stream)
    self.assertEqual(run.returncode, 0, run.stderr)
    self.assertIn("Claude: copied Work (work@example.com)", run.stdout)
    claude = self.registry(self.dest, "claude")
    self.assertEqual([(a["id"], a["email"], a["signedIn"]) for a in claude["accounts"]],
                     [("main", "main@example.com", True), ("work", "work@example.com", True)])
    self.assertEqual(json.loads((self.dest / ".claude/.credentials.json").read_text())["claudeAiOauth"]["accessToken"], "tok-main")
    work_home = self.dest / ".local/state/kaizian/agents/accounts/claude/work"
    self.assertEqual(mode(work_home / ".credentials.json"), 0o600)
    self.assertEqual(mode(work_home), 0o700)
    self.assertTrue((work_home / "projects").is_symlink())
    self.assertEqual(self.registry(self.dest, "codex")["accounts"][0]["email"], "me@example.com")
    self.assertEqual(self.registry(self.dest, "grok")["accounts"][0]["plan"], "SuperGrok")
    self.assertEqual(self.recorded(), ["kaizian-agent-usage-update|--force|--limits-only|claude|codex|grok"])
    self.assertEqual(list(work_home.glob(".account-copy-*")), [])

  def test_only_named_providers_and_only_login_fields(self) -> None:
    self.signed_in_source()
    config = json.loads((self.source / ".claude.json").read_text())
    config["projects"] = {"/secret/path": {}}
    write(self.source / ".claude.json", config)
    payload = json.loads(self.export("claude"))
    self.assertEqual(list(payload["providers"]), ["claude"])
    files = payload["providers"]["claude"]["accounts"][0]["files"]
    self.assertEqual(set(files[".claude.json"]), {"oauthAccount"})

  def test_import_keeps_an_account_already_here(self) -> None:
    self.signed_in_source()
    codex_login(self.dest / ".codex", "c-main", "me@example.com")
    (self.dest / ".codex/auth.json").write_text(json.dumps({"tokens": {"account_id": "c-main", "access_token": "dest-own"}}))
    stream = self.export("codex")
    run = self.run_in(self.dest, "import", stdin=stream)
    self.assertIn("kept Main (already present)", run.stdout)
    self.assertEqual(json.loads((self.dest / ".codex/auth.json").read_text())["tokens"]["access_token"], "dest-own")
    run = self.run_in(self.dest, "import", "--replace", stdin=stream)
    self.assertEqual(run.returncode, 0, run.stderr)
    self.assertEqual(json.loads((self.dest / ".codex/auth.json").read_text())["tokens"]["access_token"], "a-c-main")

  def test_import_matches_the_source_names(self) -> None:
    self.signed_in_source()
    # The destination already has an account called "work" that is someone else.
    claude_login(self.dest / ".claude", self.dest / ".claude.json", "u-dest", "dest@example.com", "tok-dest")
    self.add(self.dest, "claude", "Work", lambda h: claude_login(h, h / ".claude.json", "u-other", "other@example.com", "tok-other"))
    run = self.run_in(self.dest, "import", stdin=self.export("claude"))
    self.assertEqual(run.returncode, 0, run.stderr)
    accounts = {a["email"]: (a["id"], a["label"]) for a in self.registry(self.dest, "claude")["accounts"]}
    self.assertEqual(accounts["work@example.com"], ("work", "Work"))
    self.assertEqual(accounts["other@example.com"], ("work-2", "Work 2"))

  def test_nothing_signed_in_to_copy(self) -> None:
    run = self.run_in(self.source, "export")
    self.assertEqual((run.returncode, run.stdout), (1, ""))
    self.assertIn("No signed-in subscription accounts to copy", run.stderr)

  # ---- refused streams
  def refused(self, payload, message: str) -> None:
    stream = payload if isinstance(payload, str) else json.dumps(payload)
    run = self.run_in(self.dest, "import", stdin=stream)
    self.assertEqual(run.returncode, 1, run.stdout)
    self.assertIn(message, run.stderr)
    self.assertFalse((self.dest / ".codex").exists())
    self.assertFalse((self.dest / ".local/state/kaizian/agents/accounts/codex").exists())

  def codex_stream(self, **changes) -> dict:
    entry = {"id": "main", "label": "Main", "primary": True, "accountId": "c-main", "files": {"auth.json": {"tokens": {"account_id": "c-main"}}}}
    entry.update(changes)
    return {"version": 1, "providers": {"codex": {"active": entry["id"], "threshold": 95, "accounts": [entry]}}}

  def test_malformed_streams_are_refused(self) -> None:
    self.refused("not json", "Account copy failed")
    self.refused({"version": 2, "providers": {}}, "Unsupported account transfer stream")
    self.refused({"version": 1, "providers": {"gemini": {"accounts": [{}]}}}, "Invalid account transfer provider")
    self.refused(self.codex_stream(id="../../etc"), "Invalid account transfer ID")
    self.refused(self.codex_stream(id="next"), "Invalid account transfer ID")
    self.refused(self.codex_stream(files={"../.bashrc": {}}), "Invalid account transfer files")
    self.refused(self.codex_stream(files={"auth.json": "text"}), "Invalid account transfer files")
    self.refused(self.codex_stream(primary="yes"), "Invalid account transfer account")
    stream = self.codex_stream()
    stream["providers"]["codex"]["threshold"] = 10
    self.refused(stream, "Invalid account transfer preferences")
    stream = self.codex_stream()
    stream["providers"]["codex"]["active"] = "other"
    self.refused(stream, "Invalid active account in transfer")
    stream = self.codex_stream()
    stream["providers"]["codex"]["accounts"].append(dict(stream["providers"]["codex"]["accounts"][0], id="two"))
    self.refused(stream, "Duplicate account transfer identity")
    claude = {"version": 1, "providers": {"claude": {"active": "main", "threshold": 95, "accounts": [{
      "id": "main", "label": "Main", "primary": True, "accountId": "u",
      "files": {".claude.json": {"oauthAccount": {}, "mcpServers": {}}, ".credentials.json": {"claudeAiOauth": {}}}}]}}}
    self.refused(claude, "Invalid Claude account transfer fields")
    self.refused(" " * (8 * 1024 * 1024 + 1), "too large")

  def test_credentials_that_name_another_account_roll_back(self) -> None:
    codex_login(self.dest / ".codex", "c-main", "me@example.com")
    before = (self.dest / ".codex/auth.json").read_text()
    stream = self.codex_stream(accountId="c-claimed", files={"auth.json": {"tokens": {"account_id": "c-actual"}}})
    stream["providers"]["codex"]["accounts"][0]["id"] = "two"
    stream["providers"]["codex"]["active"] = "two"
    stream["providers"]["codex"]["accounts"][0]["primary"] = False
    run = self.run_in(self.dest, "import", stdin=json.dumps(stream))
    self.assertEqual(run.returncode, 1)
    self.assertIn("do not match their account identity", run.stderr)
    self.assertEqual((self.dest / ".codex/auth.json").read_text(), before)
    self.assertEqual([a["id"] for a in self.registry(self.dest, "codex")["accounts"]], ["main"])
    self.assertEqual([p.name for p in (self.dest / ".local/state/kaizian/agents/accounts/codex").iterdir() if not p.name.startswith(".")], [])

  # ---- over SSH: what account copy runs at the other end
  def test_receiver_command_imports_with_the_installed_command(self) -> None:
    # Only the destination's own importer runs there: the stream is data.
    self.signed_in_source()
    receiver = self.run_in(self.source, "receiver-command").stdout.strip()
    self.assertTrue(receiver.startswith("/bin/bash --noprofile --norc -p -c "))
    self.assertNotIn("tok-", receiver)
    self.assertIn("exec /usr/bin/python3 -I", receiver)
    payload = self.export("codex")
    run = subprocess.run(["/bin/bash", "-c", receiver], input=payload, capture_output=True, text=True, env=self.env(self.dest))
    self.assertEqual(run.returncode, 0, run.stderr)
    self.assertEqual(self.registry(self.dest, "codex")["accounts"][0]["email"], "me@example.com")
