// The theme hook's list of shipped hashes. An update replaces a hook whose hash is listed and
// moves any other file of that name aside as the user's own, so every hook Kaizian has shipped
// must stay listed, and the one in the tree must be listed before it ships.
import assert from "node:assert/strict"
import { createHash } from "node:crypto"
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs"
import { spawnSync } from "node:child_process"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"

const root = new URL("..", import.meta.url).pathname
const hookPath = join(root, "share/hooks/kaizian-theme-sync")
const listPath = `${hookPath}.sha256`
const sha256 = data => createHash("sha256").update(data).digest("hex")
const listed = readFileSync(listPath, "utf8").split("\n").filter(line => /^[0-9a-f]{64}$/.test(line))

// Hooks Kaizian releases have installed.
const SHIPPED = [
  "cf742c70fb3e101dc717a3db2c9195f11b4c128de6d85395dac650c7a0c756c4",
  "a45e03ddbff871cabe188a2d959087b885f18dc9903d2999a274392809425df1",
]

test("the hook in the tree is listed", () => {
  assert.ok(listed.includes(sha256(readFileSync(hookPath))), "add its sha256 to share/hooks/kaizian-theme-sync.sha256")
})

test("every hook Kaizian shipped stays listed", () => {
  for (const sum of SHIPPED) assert.ok(listed.includes(sum), `${sum} is missing`)
})

// shipped_hook() itself, taken from bin/kaizian-theme-sync: a listed hook is an update, an edited one is the user's.
test("shipped_hook tells a shipped hook from the user's own", () => {
  const script = readFileSync(join(root, "bin/kaizian-theme-sync"), "utf8")
  const fn = script.match(/^shipped_hook\(\) \{\n[\s\S]*?\n\}\n/m)
  assert.ok(fn, "shipped_hook() not found in bin/kaizian-theme-sync")
  const dir = mkdtempSync(join(tmpdir(), "kz-plugins-a."))
  try {
    const hook = readFileSync(hookPath)
    writeFileSync(join(dir, "shipped"), hook)
    writeFileSync(join(dir, "edited"), Buffer.concat([hook, Buffer.from("# mine\n")]))
    const run = file => spawnSync("bash", ["-c", `${fn[0]}\nshipped_hook "$1"`, "test", join(dir, file)], {
      env: { PATH: process.env.PATH, HOME: dir, XDG_CONFIG_HOME: join(dir, ".config"), XDG_DATA_HOME: join(dir, ".local/share"), XDG_STATE_HOME: join(dir, ".local/state"), XDG_CACHE_HOME: join(dir, ".cache"), XDG_RUNTIME_DIR: dir, THEME_SYNC_SHARE: join(root, "share") },
    }).status
    assert.equal(run("shipped"), 0)
    assert.equal(run("edited"), 1)
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
})
