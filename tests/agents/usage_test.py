"""The usage collectors (kaizian-agent-usage-*): one scratch HOME holds a pi session with a reply
from each provider and an opencode database with a reply from each; every collector runs on it
with no network, and each must count exactly the replies it bills, keep its cache, and find a key
pi keeps in a moved agent folder."""

from __future__ import annotations

import concurrent.futures
import datetime as dt
import json
import os
import shutil
import sqlite3
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from fixtures import BIN, REPO, write

COLLECTORS = sorted(p.name.removeprefix("kaizian-agent-usage-") for p in BIN.glob("kaizian-agent-usage-*") if p.name != "kaizian-agent-usage-update")

# Each pi reply i is on provider PI[i], model "<provider>-model", spending 1000+i input and
# 100+i output tokens; each opencode reply j on OPENCODE[j], 2000+j and 200+j.
PI = ["anthropic", "openai-codex", "google-antigravity", "deepseek", "devin", "kimi-coding", "minimax", "meta", "ollama-cloud",
      "opencode", "openrouter", "alibaba-coding-plan", "synthetic", "mistral", "zai", "ollama", "kimchi", "fireworks"]
OPENCODE = ["deepseek", "minimax", "opencode", "openrouter", "zai", "synthetic", "kimi-coding", "ollama-cloud", "mistral", "meta",
            "fireworks-ai", "ollama", "google"]

# What each collector bills: its pi providers and its opencode providers.
BILLS = {
  "agy": (["google-antigravity"], ["google"]),
  "claude": (["anthropic"], []),
  "codex": (["openai-codex"], []),
  "deepseek": (["deepseek"], ["deepseek"]),
  "devin": (["devin"], []),
  "kimchi": (["kimchi"], []),
  "kimi": (["kimi-coding"], ["kimi-coding"]),
  "local": (["ollama"], ["ollama"]),
  "minimax": (["minimax"], ["minimax"]),
  "muse": (["meta"], ["meta"]),
  "ollama": (["ollama-cloud"], ["ollama-cloud"]),
  "opencode": (["opencode"], ["opencode"]),
  "openrouter": (["openrouter"], ["openrouter"]),
  "qwen": (["alibaba-coding-plan"], []),
  "synthetic": (["synthetic"], ["synthetic"]),
  "vibe": (["mistral"], ["mistral"]),
  "zai": (["zai"], ["zai"]),
}

# Collectors that read a key from pi's auth.json, and what the record says once one is found.
PI_KEYS = {"deepseek": "deepseek", "minimax": "minimax", "ollama": "ollama-cloud", "opencode": "opencode", "openrouter": "openrouter", "zai": "zai"}


def opencode_model(provider: str) -> str:
  return "antigravity-gemini" if provider == "google" else f"{provider}-oc"


def build(home: Path) -> None:
  now = dt.datetime.now(dt.timezone.utc) - dt.timedelta(minutes=2)
  lines = [{"type": "session", "id": "s1", "timestamp": now.isoformat(), "cwd": "/w"}]
  for i, provider in enumerate(PI):
    stamp = (now + dt.timedelta(seconds=i)).isoformat()
    lines += [
      {"type": "message", "id": f"u{i}", "timestamp": stamp, "message": {"role": "user", "content": "hi"}},
      {"type": "model_change", "id": f"m{i}", "timestamp": stamp, "provider": provider, "modelId": f"{provider}-model"},
      {"type": "message", "id": f"a{i}", "timestamp": stamp, "message": {
        "role": "assistant", "provider": provider, "model": f"{provider}-model", "responseId": f"r{i}", "timestamp": int(time.time() * 1000) + i,
        "usage": {"input": 1000 + i, "output": 100 + i, "cacheRead": 10, "cacheWrite": 1, "cost": {"total": 0.01}}}},
    ]
  write(home / ".pi/agent/sessions/--w--/session.jsonl", "\n".join(json.dumps(line) for line in lines) + "\n")
  db = home / ".local/share/opencode/opencode.db"
  db.parent.mkdir(parents=True)
  created = int(time.time() * 1000) - 60_000
  conn = sqlite3.connect(db)
  with conn:
    conn.execute("CREATE TABLE message (id TEXT PRIMARY KEY, session_id TEXT, data TEXT)")
    for j, provider in enumerate(OPENCODE):
      compact = {"separators": (",", ":")}
      conn.execute("INSERT INTO message VALUES (?, ?, ?)", (f"ou{j}", f"os{j}", json.dumps(
        {"role": "user", "time": {"created": created + j}, "providerID": provider, "modelID": opencode_model(provider)}, **compact)))
      conn.execute("INSERT INTO message VALUES (?, ?, ?)", (f"oa{j}", f"os{j}", json.dumps(
        {"role": "assistant", "parentID": f"ou{j}", "providerID": provider, "modelID": opencode_model(provider), "time": {"created": created + j + 1},
         "cost": 0.5, "tokens": {"input": 2000 + j, "output": 200 + j, "reasoning": 0, "cache": {"read": 5, "write": 0}}}, **compact)))
  conn.close()


def collect(home: Path, name: str, *args: str, **env: str) -> dict:
  run = subprocess.run(
    ["python3", "-B", str(BIN / f"kaizian-agent-usage-{name}"), *args],
    capture_output=True, text=True, timeout=60,
    env={"HOME": str(home), "PATH": "/usr/bin:/bin", "KAIZIAN_PATH": str(REPO / "base"), "LANG": "C.UTF-8",
         "XDG_CONFIG_HOME": str(home / ".config"), "XDG_DATA_HOME": str(home / ".local/share"), "XDG_STATE_HOME": str(home / ".local/state"),
         "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(home / "run"), **env},
  )
  if run.returncode != 0:
    raise AssertionError(f"{name} exited {run.returncode}: {run.stderr}")
  return json.loads(run.stdout)


class Collectors(unittest.TestCase):
  @classmethod
  def setUpClass(cls) -> None:
    cls.root = Path(tempfile.mkdtemp(prefix="kz-cmd-agents."))
    cls.home = cls.root / "home"
    build(cls.home)
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
      cls.records = dict(zip(COLLECTORS, pool.map(lambda name: collect(cls.home, name, "--force"), COLLECTORS)))

  @classmethod
  def tearDownClass(cls) -> None:
    shutil.rmtree(cls.root, ignore_errors=True)

  def test_every_collector_prints_its_record(self) -> None:
    self.assertEqual(len(COLLECTORS), 23)
    for name, record in self.records.items():
      with self.subTest(name):
        self.assertEqual(record["id"], name)
        self.assertEqual(record["schemaVersion"], 1)

  def test_each_reply_is_billed_by_its_collector_alone(self) -> None:
    for name in COLLECTORS:
      pi, opencode = BILLS.get(name, ([], []))
      expected = {}
      for provider in pi:
        i = PI.index(provider)
        expected[f"{provider}-model"] = {"inputTokens": 1000 + i, "outputTokens": 100 + i, "cacheReadInputTokens": 10, "cacheCreationInputTokens": 1}
      for provider in opencode:
        j = OPENCODE.index(provider)
        expected[opencode_model(provider)] = {"inputTokens": 2000 + j, "outputTokens": 200 + j, "cacheReadInputTokens": 5, "cacheCreationInputTokens": 0}
      with self.subTest(name):
        self.assertEqual(self.records[name].get("modelUsage") or {}, expected)

  def test_a_cached_scan_gives_the_same_record(self) -> None:
    for name in ("deepseek", "zai", "local"):
      with self.subTest(name):
        again = collect(self.home, name)
        self.assertEqual(again["modelUsage"], self.records[name]["modelUsage"])
        self.assertEqual(again.get("activeDays"), self.records[name].get("activeDays"))

  def test_a_key_in_a_moved_pi_folder_is_found(self) -> None:
    moved = self.root / "pi-elsewhere"
    write(moved / "auth.json", {provider: {"type": "api_key", "key": "sk-test"} for provider in PI_KEYS.values()})
    for name in PI_KEYS:
      with self.subTest(name):
        record = collect(self.home, name, "--force", PI_CODING_AGENT_DIR=str(moved))
        # The key is found; with no network the provider can't be reached.
        self.assertRegex(record["usageStatusText"], "unavailable")
        self.assertNotEqual(record["usageStatusText"], self.records[name].get("usageStatusText"))

  def test_without_kaizian_path_the_library_is_still_found(self) -> None:
    for name in ("zai", "local"):
      with self.subTest(name):
        run = subprocess.run(["python3", "-B", str(BIN / f"kaizian-agent-usage-{name}")], capture_output=True, text=True,
                             env={"HOME": str(self.home), "PATH": "/usr/bin:/bin", "XDG_CACHE_HOME": str(self.home / ".cache"),
                              "XDG_STATE_HOME": str(self.home / ".local/state"), "XDG_RUNTIME_DIR": str(self.home / "run")})
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(json.loads(run.stdout)["modelUsage"], self.records[name]["modelUsage"])


if __name__ == "__main__":
  unittest.main()
