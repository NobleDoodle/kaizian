import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { createHash } from "node:crypto"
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
  const home = mkdtempSync(join(tmpdir(), "kz-workspaces-migration-"))
  const state = join(home, ".local/state/kaizian")
  mkdirSync(state, { recursive: true })
  return { home, state, old: (k) => join(state, `omission-${k}.json`), now: (k) => join(state, `workspaces-${k}.json`) }
}

// A home and XDG folders inside the sandbox, so nothing outside it is read or made.
const sandboxEnv = (home) => ({
  PATH: "/usr/bin:/bin",
  HOME: home,
  XDG_CONFIG_HOME: join(home, ".config"),
  XDG_DATA_HOME: join(home, ".local/share"),
  XDG_STATE_HOME: join(home, ".local/state"),
  XDG_CACHE_HOME: join(home, ".cache"),
  XDG_RUNTIME_DIR: join(home, "run"),
})

// aiOff stands in for /usr/share/kaizian/ai-off.lua, the copy the package installs.
function migrate(home, aiOff = "/nonexistent/ai-off.lua") {
  const script = readFileSync(migration, "utf8")
    .replace(/^shipped_ai_off=.*$/m, () => `shipped_ai_off=${aiOff}`)
  return execFileSync("bash", ["-euo", "pipefail", "-c", script], {
    env: sandboxEnv(home),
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
  const home = mkdtempSync(join(tmpdir(), "kz-workspaces-migration-"))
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

// The AI-off bindings an account holds while AI is off: a copy Kaizian shipped is replaced with
// the new one, which no longer unsets the swipe up that Workspaces uses.
const repo = fileURLToPath(new URL("../../../", import.meta.url))
// The copy Kaizian shipped until this change, as `kaizian ai off` installs it.
const shippedAiOff = [
  "-- AI is off (kaizian ai off): its shortcuts and the swipe to the AI console are taken away.",
  "-- Copied into ~/.local/state/kaizian/toggles/hypr/ while it is off; kaizian ai on removes it.",
  "hl.unbind(\"SUPER + SHIFT + A\")          -- Claude or ChatGPT",
  "hl.unbind(\"SUPER + SHIFT + ALT + A\")    -- Grok",
  "hl.unbind(\"SUPER + SHIFT + CTRL + A\")   -- Agent",
  "hl.unbind(\"SUPER + CTRL + RETURN\")      -- Herdr",
  "hl.unbind(\"SUPER + CTRL + K\")           -- Herdr keybindings",
  "-- The Agents panel, unless dictation has taken the key over (Kaizian's bindings.lua).",
  "if not (o.dictation_installed and o.dictation_installed()) then",
  "  hl.unbind(\"SUPER + CTRL + X\")",
  "end",
  "if kaizian_default_gestures ~= false then",
  "  hl.gesture({ fingers = 3, direction = \"up\", action = \"unset\" })",
  "end"
].join("\n") + "\n"
const newAiOff = readFileSync(join(repo, "files/defaults/ai-off.lua"), "utf8")

function aiOffSandbox(content) {
  const s = sandbox()
  const toggles = join(s.state, "toggles/hypr")
  mkdirSync(toggles, { recursive: true })
  if (content !== null) writeFileSync(join(toggles, "ai-off.lua"), content)
  const shipped = join(s.home, "shipped-ai-off.lua")
  writeFileSync(shipped, newAiOff)
  return { ...s, copy: join(toggles, "ai-off.lua"), shipped }
}

test("a shipped AI-off copy is replaced with the new one", () => {
  const s = aiOffSandbox(shippedAiOff)
  try {
    migrate(s.home, s.shipped)
    assert.equal(readFileSync(s.copy, "utf8"), newAiOff)
    assert.doesNotMatch(readFileSync(s.copy, "utf8"), /action = "unset"/)
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("an AI-off copy the user changed is left as it is", () => {
  const changed = shippedAiOff + "hl.unbind(\"SUPER + G\")\n"
  const s = aiOffSandbox(changed)
  try {
    migrate(s.home, s.shipped)
    assert.equal(readFileSync(s.copy, "utf8"), changed)
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("AI on (no copy): none is made", () => {
  const s = aiOffSandbox(null)
  try {
    migrate(s.home, s.shipped)
    assert.equal(existsSync(s.copy), false)
  } finally { rmSync(s.home, { recursive: true, force: true }) }
})

test("the migration knows the shipped copy by its checksum", () => {
  const sum = createHash("sha256").update(shippedAiOff).digest("hex")
  assert.match(readFileSync(migration, "utf8"), new RegExp(sum))
})
