// Theme Sync's Python tests (tests/test_*.py), from CI's plugin test glob.
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdtempSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"

test("Theme Sync's Python tests pass", () => {
  const dir = new URL(".", import.meta.url).pathname
  // HOME and every XDG folder in a scratch folder: nothing reaches the real home.
  const home = mkdtempSync(join(tmpdir(), "kz-plugins-a."))
  try {
    const run = spawnSync("python3", ["-B", "-m", "unittest", "discover", "-s", dir, "-p", "test_*.py"], {
      encoding: "utf8",
      env: { PATH: process.env.PATH, TMPDIR: home, HOME: home, XDG_CONFIG_HOME: join(home, ".config"), XDG_DATA_HOME: join(home, ".local/share"), XDG_STATE_HOME: join(home, ".local/state"), XDG_CACHE_HOME: join(home, ".cache"), XDG_RUNTIME_DIR: home },
    })
    assert.equal(run.status, 0, `${run.stdout}${run.stderr}`)
  } finally {
    rmSync(home, { recursive: true, force: true })
  }
})
