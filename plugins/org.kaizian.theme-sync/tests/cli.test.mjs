// bin/kaizian-theme-sync's command line: what it accepts and refuses before it reads a palette.
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"

const bin = new URL("../bin/kaizian-theme-sync", import.meta.url).pathname

function run(...args) {
  const home = mkdtempSync(join(tmpdir(), "kz-plugins-a."))
  try {
    return spawnSync(bin, args, {
      encoding: "utf8",
      env: { HOME: home, XDG_CONFIG_HOME: join(home, ".config"), XDG_DATA_HOME: join(home, ".local/share"), XDG_STATE_HOME: join(home, ".local/state"), XDG_CACHE_HOME: join(home, ".cache"), XDG_RUNTIME_DIR: home, DBUS_SESSION_BUS_ADDRESS: "unix:path=/nonexistent" },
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

test("--restart-mode writes settings.json through safe_io and keeps what else is there", () => {
  const home = mkdtempSync(join(tmpdir(), "kz-plugins-a."))
  try {
    const state = join(home, ".local/state/kaizian/theme-sync")
    mkdirSync(state, { recursive: true, mode: 0o700 })
    writeFileSync(join(state, "settings.json"), JSON.stringify({ frameworks: { gtk: false } }))
    const result = spawnSync(bin, ["--restart-mode=confirm"], {
      encoding: "utf8",
      env: { HOME: home, XDG_CONFIG_HOME: join(home, ".config"), XDG_DATA_HOME: join(home, ".local/share"), XDG_STATE_HOME: join(home, ".local/state"), XDG_CACHE_HOME: join(home, ".cache"), XDG_RUNTIME_DIR: home, DBUS_SESSION_BUS_ADDRESS: "unix:path=/nonexistent" },
    })
    assert.equal(result.status, 0, result.stderr)
    const settings = JSON.parse(readFileSync(join(state, "settings.json"), "utf8"))
    assert.deepEqual(settings, { frameworks: { gtk: false }, restartMode: "confirm" })
    assert.ok(readdirSync(state).every(name => !name.endsWith(".tmp")))
  } finally {
    rmSync(home, { recursive: true, force: true })
  }
})

test("--version is the plugin's version", () => {
  const version = readFileSync(new URL("../VERSION", import.meta.url), "utf8").trim()
  const manifest = JSON.parse(readFileSync(new URL("../manifest.json", import.meta.url), "utf8"))
  assert.equal(manifest.version, version)
  const result = run("--version")
  assert.equal(result.status, 0)
  assert.equal(result.stdout.trim().split(" ").pop(), version)
})
