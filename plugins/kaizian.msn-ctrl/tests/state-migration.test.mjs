import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"

// Migration 0023 moves Workspaces' state files to their Kaizian names. Each
// case runs the real migration, as kaizian-migrate does, in a throwaway home.
const migration = fileURLToPath(new URL("../../../base/migrations/0023.sh", import.meta.url))
const kinds = ["spaces", "space-names", "settings"]

function sandbox() {
  const home = mkdtempSync(join(tmpdir(), "kaizian-workspaces-migration-"))
  const state = join(home, ".local/state/kaizian")
  mkdirSync(state, { recursive: true })
  return { home, state, old: (k) => join(state, `omission-${k}.json`), now: (k) => join(state, `workspaces-${k}.json`) }
}

function migrate(home) {
  return execFileSync("bash", ["-euo", "pipefail", migration], {
    env: { PATH: "/usr/bin:/bin", HOME: home },
    encoding: "utf8"
  })
}

test("old files move to the new names, with their contents", () => {
  const s = sandbox()
  try {
    for (const k of kinds) writeFileSync(s.old(k), `${k}\n`)
    migrate(s.home)
    for (const k of kinds) {
      assert.equal(existsSync(s.old(k)), false)
      assert.equal(readFileSync(s.now(k), "utf8"), `${k}\n`)
    }
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("nothing to move: no files appear", () => {
  const s = sandbox()
  try {
    migrate(s.home)
    for (const k of kinds) assert.equal(existsSync(s.now(k)), false)
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("no state folder at all: the migration still succeeds", () => {
  const home = mkdtempSync(join(tmpdir(), "kaizian-workspaces-migration-"))
  try {
    migrate(home)
    assert.equal(existsSync(join(home, ".local/state/kaizian")), false)
  } finally { rmSync(home, { recursive: true, force: true }) }
})

test("a new file already there is kept and the old one goes", () => {
  const s = sandbox()
  try {
    writeFileSync(s.old("settings"), "old\n")
    writeFileSync(s.now("settings"), "new\n")
    writeFileSync(s.old("spaces"), "[1,2]\n")
    migrate(s.home)
    assert.equal(readFileSync(s.now("settings"), "utf8"), "new\n")
    assert.equal(existsSync(s.old("settings")), false)
    assert.equal(readFileSync(s.now("spaces"), "utf8"), "[1,2]\n")
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("a symlink under an old name is left alone", () => {
  const s = sandbox()
  try {
    writeFileSync(join(s.state, "elsewhere.json"), "{}\n")
    symlinkSync(join(s.state, "elsewhere.json"), s.old("settings"))
    migrate(s.home)
    assert.equal(existsSync(s.now("settings")), false)
    assert.equal(readFileSync(s.old("settings"), "utf8"), "{}\n")
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("running twice changes nothing more", () => {
  const s = sandbox()
  try {
    writeFileSync(s.old("space-names"), "{\"3\":\"Mail\"}\n")
    migrate(s.home)
    migrate(s.home)
    assert.equal(readFileSync(s.now("space-names"), "utf8"), "{\"3\":\"Mail\"}\n")
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})
