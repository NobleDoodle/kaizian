"""Shared helpers for the agents tests: a scratch HOME per test, fake logins written the way
Claude Code, Codex and Grok write theirs, and the account commands loaded as modules."""

from __future__ import annotations

import base64
import importlib.machinery
import importlib.util
import json
import os
import shutil
import stat
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
BIN = REPO / "base" / "bin"
sys.dont_write_bytecode = True


def load_command(name: str):
  loader = importlib.machinery.SourceFileLoader(name.replace("-", "_"), str(BIN / name))
  spec = importlib.util.spec_from_loader(loader.name, loader)
  module = importlib.util.module_from_spec(spec)
  loader.exec_module(module)
  return module


def write(path: Path, data) -> Path:
  path.parent.mkdir(parents=True, exist_ok=True)
  path.write_text(json.dumps(data) if not isinstance(data, str) else data)
  return path


def jwt(claims: dict) -> str:
  body = base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=")
  return f"e30.{body}.sig"


def claude_login(home: Path, account_file: Path, uuid: str, email: str, token: str) -> None:
  write(home / ".credentials.json", {"claudeAiOauth": {"accessToken": token, "refreshToken": "r-" + token, "subscriptionType": "max", "rateLimitTier": "default_claude_max_20x"}})
  config = json.loads(account_file.read_text()) if account_file.exists() else {}
  config["oauthAccount"] = {"accountUuid": uuid, "emailAddress": email, "organizationName": "Org " + uuid}
  write(account_file, config)


def codex_login(home: Path, account_id: str, email: str) -> None:
  claims = {"email": email, "https://api.openai.com/auth": {"chatgpt_plan_type": "pro", "chatgpt_account_id": account_id}}
  write(home / "auth.json", {"tokens": {"account_id": account_id, "id_token": jwt(claims), "access_token": "a-" + account_id}})


def grok_login(home: Path, user_id: str, email: str) -> None:
  write(home / "auth.json", {"https://auth.x.ai": {"user_id": user_id, "email": email, "token": "t-" + user_id}})
  write(home / "settings_cache.json", {"payload": json.dumps({"settings": {"subscription_tier_display": "SuperGrok"}})})


def mode(path: Path) -> int:
  return stat.S_IMODE(path.stat().st_mode)


class ScratchHome(unittest.TestCase):
  """Each test runs in its own HOME and XDG folders, with a PATH of recording stubs."""

  def setUp(self) -> None:
    self.root = Path(tempfile.mkdtemp(prefix="kz-cmd-agents."))
    self.home = self.root / "home"
    self.home.mkdir()
    self.stubs = self.root / "bin"
    self.stubs.mkdir()
    self.calls = self.root / "calls"
    self.calls.touch()
    for name in ("kaizian-notification-send", "kaizian-agent-usage-update", "kaizian-agent-logo"):
      stub = self.stubs / name
      stub.write_text('#!/bin/sh\nprintf "%s" "${0##*/}" >>"$CALLS"; for a in "$@"; do printf "|%s" "$a" >>"$CALLS"; done; echo >>"$CALLS"\n')
      stub.chmod(0o755)
    self.saved_env = dict(os.environ)
    for name in ("CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME"):
      os.environ.pop(name, None)
    os.environ.update({
      "HOME": str(self.home),
      "XDG_CONFIG_HOME": str(self.home / ".config"),
      "XDG_DATA_HOME": str(self.home / ".local" / "share"),
      "XDG_STATE_HOME": str(self.home / ".local" / "state"),
      "XDG_CACHE_HOME": str(self.home / ".cache"),
      "XDG_RUNTIME_DIR": str(self.root / "run"),
      "KAIZIAN_PATH": str(REPO / "base"),
      "PATH": f"{self.stubs}:{BIN}:/usr/bin:/bin",
      "CALLS": str(self.calls),
    })

  def tearDown(self) -> None:
    os.environ.clear()
    os.environ.update(self.saved_env)
    shutil.rmtree(self.root, ignore_errors=True)

  def recorded(self) -> list[str]:
    return [line for line in self.calls.read_text().splitlines() if line]
