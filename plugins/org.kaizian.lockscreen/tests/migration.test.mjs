// base/migrations/0025.sh in a scratch home: what the lock screen no longer
// has comes off the user's files, and nothing else changes.
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import { scratchEnv } from "./scratch-env.mjs"

const migration = fileURLToPath(new URL("../../../base/migrations/0025.sh", import.meta.url))

test("0025 drops language, faceStart, the menu row and the opt-in launcher entry, once", () => {
  const home = mkdtempSync(join(tmpdir(), "kz-lockscreen-0025-"))
  try {
    const kz = join(home, ".config/kaizian")
    mkdirSync(join(kz, "extensions"), { recursive: true })
    const shell = { version: 1, plugins: [{ id: "x", language: "da" }, { id: "org.kaizian.lockscreen", design: "split", language: "da", faceStart: "wake" }] }
    writeFileSync(join(kz, "shell.json"), JSON.stringify(shell, null, 2) + "\n", { mode: 0o600 })
    writeFileSync(join(kz, "lockscreen.json"), JSON.stringify({ design: "split", faceStart: "off" }))
    writeFileSync(join(kz, "extensions/kaizian-menu.jsonc"), [
      "{", '  // mine', '  "mine.thing": {"label":"Mine","action":"true"},',
      '  "style.lockscreen": {"icon":"","label":"Lock Screen","action":"kaizian-shell lock explore"}', "}", ""].join("\n"))
    const apps = join(home, ".local/share/applications")
    mkdirSync(apps, { recursive: true })
    writeFileSync(join(apps, "lock-screen-explorer.desktop"), "[Desktop Entry]\nExec=kaizian-shell lock explore\n")
    const bin = join(home, ".bin")
    mkdirSync(bin)
    writeFileSync(join(bin, "update-desktop-database"), "#!/bin/sh\nexit 0\n", { mode: 0o755 })
    const run = () => spawnSync("bash", [migration], { env: scratchEnv(home, { PATH: `${bin}:${process.env.PATH}` }), encoding: "utf8" })

    assert.equal(run().status, 0)
    const after = JSON.parse(readFileSync(join(kz, "shell.json"), "utf8"))
    assert.deepEqual(after.plugins, [{ id: "x", language: "da" }, { id: "org.kaizian.lockscreen", design: "split" }])
    assert.equal(statSync(join(kz, "shell.json")).mode & 0o777, 0o600, "the file keeps its mode")
    assert.deepEqual(JSON.parse(readFileSync(join(kz, "lockscreen.json"), "utf8")), { design: "split" })
    const menu = readFileSync(join(kz, "extensions/kaizian-menu.jsonc"), "utf8")
    assert.equal(menu, ["{", '  // mine', '  "mine.thing": {"label":"Mine","action":"true"}', "}", ""].join("\n"))
    assert.ok(!existsSync(join(apps, "lock-screen-explorer.desktop")))

    const before = readFileSync(join(kz, "shell.json"), "utf8")
    assert.equal(run().status, 0)
    assert.equal(readFileSync(join(kz, "shell.json"), "utf8"), before, "a second run changes nothing")
  } finally { rmSync(home, { recursive: true, force: true }) }
})

test("0025 leaves a launcher entry of the user's own and a missing config alone", () => {
  const home = mkdtempSync(join(tmpdir(), "kz-lockscreen-0025-"))
  try {
    const apps = join(home, ".local/share/applications")
    mkdirSync(apps, { recursive: true })
    writeFileSync(join(apps, "lock-screen-explorer.desktop"), "[Desktop Entry]\nExec=my-own-thing\n")
    assert.equal(spawnSync("bash", [migration], { env: scratchEnv(home) }).status, 0)
    assert.ok(existsSync(join(apps, "lock-screen-explorer.desktop")))
    assert.ok(!existsSync(join(home, ".config/kaizian/shell.json")))
  } finally { rmSync(home, { recursive: true, force: true }) }
})
