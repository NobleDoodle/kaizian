// Theme Sync's Python tests (tests/test_*.py), from CI's plugin test glob.
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { test } from "node:test"

test("Theme Sync's Python tests pass", () => {
  const dir = new URL(".", import.meta.url).pathname
  const run = spawnSync("python3", ["-B", "-m", "unittest", "discover", "-s", dir, "-p", "test_*.py"], {
    encoding: "utf8",
  })
  assert.equal(run.status, 0, `${run.stdout}${run.stderr}`)
})
