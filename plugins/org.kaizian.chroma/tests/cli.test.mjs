// bin/hyprchroma's command line: what it accepts and refuses before it reads a palette.
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdtempSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"

const bin = new URL("../bin/hyprchroma", import.meta.url).pathname

function run(...args) {
  const home = mkdtempSync(join(tmpdir(), "theme-sync-cli-"))
  try {
    return spawnSync(bin, args, {
      encoding: "utf8",
      env: { HOME: home, XDG_RUNTIME_DIR: home, DBUS_SESSION_BUS_ADDRESS: "unix:path=/nonexistent" },
    })
  } finally {
    rmSync(home, { recursive: true, force: true })
  }
}

test("--help lists the commands", () => {
  const help = run("--help")
  assert.equal(help.status, 0)
  assert.match(help.stdout, /restart-stale/)
  assert.doesNotMatch(help.stdout, /--notify/)
})

test("--notify is refused: Theme Sync reports in Settings", () => {
  for (const args of [["--notify"], ["--force", "--notify"], ["restart-stale", "--notify"]]) {
    const result = run(...args)
    assert.equal(result.status, 2, args.join(" "))
    assert.match(result.stderr, /unknown option/)
  }
})

test("an unknown option exits 2", () => {
  assert.equal(run("--bogus").status, 2)
})

test("Qt and KDE are Kaizian's own: there is no qt-kde target", () => {
  const result = run("--target=qt-kde", "--set-enabled=false")
  assert.equal(result.status, 2)
  assert.doesNotMatch(run("--help").stdout, /qt-kde/)
})

test("the palette comes from the Kaizian theme: no palette command", () => {
  assert.equal(run("palette", "--capture").status, 2)
  assert.doesNotMatch(run("--help").stdout, /palette/)
})
