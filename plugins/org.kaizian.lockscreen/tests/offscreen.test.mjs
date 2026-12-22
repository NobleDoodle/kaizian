// The lock screen service loaded for real, in Quickshell on a headless sway
// in a scratch home (offscreen/run.sh): the IPC target and the facade it
// builds at run time, the status document, and settings round trips.
// Skipped where quickshell or sway is missing.
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import { LOCK_IPC } from "./lock-ipc.mjs"

const run = spawnSync("bash", [fileURLToPath(new URL("offscreen/run.sh", import.meta.url))], { encoding: "utf8", timeout: 90000 })
const skip = run.status === 77 ? "quickshell or sway is missing" : false
const lines = new Map()
const calls = []
for (const line of (run.stdout || "").split("\n")) {
  const m = /LOCKSCREEN_OFFSCREEN (\w+) (.*)$/.exec(line)
  if (m) lines.set(m[1], JSON.parse(m[2]))
  const c = /^LOCKSCREEN_OFFSCREEN_CALL (.*)$/.exec(line)
  if (c) calls.push(c[1])
}
const report = key => {
  assert.equal(run.status, 0, run.stdout + run.stderr)
  assert.ok(lines.has(key), `no ${key} line`)
  return lines.get(key)
}

// The facade as Service.qml declares it (explorer-protocol.test.mjs reads it the same way).
const service = readFileSync(new URL("../Service.qml", import.meta.url), "utf8")
const facadeStart = service.indexOf("id: explorerApiComponent")
const facade = service.slice(facadeStart, service.indexOf("\n  }\n", service.indexOf("\n    QtObject {", facadeStart)))
const facadeFunctions = [...facade.matchAll(/^\s+function (\w+)\(/gm)].map(m => m[1])

test("the service comes up and offers the pinned lock IPC target", { skip }, () => {
  const names = report("ipc").filter(name => !/Changed$|^(postReload|onSignalTriggered)$/.test(name))
  assert.deepEqual([...names].sort(), [...LOCK_IPC].sort())
})

test("the facade it publishes has every function it declares", { skip }, () => {
  const live = new Set(report("facade"))
  for (const name of facadeFunctions) assert.ok(live.has(name), name)
})

test("status answers with the lock state and the settings Settings reads", { skip }, () => {
  const status = report("status")
  for (const key of ["locked", "requested", "passwordPam", "fingerprintConfigured", "fido2Configured", "design", "boot",
                     "unlock", "unlockMs", "blankMs", "wakeGraceMs", "powerActions", "mediaControls", "awayReport",
                     "wallpaperBlur", "wallpaperDim", "reduceMotion", "uiScale", "fieldItems", "keepDisplayOn"])
    assert.ok(key in status, key)
  assert.equal(status.locked, false)
  assert.equal(report("isLocked"), "false")
  assert.ok(report("designs") > 50)
})

test("settings round trip through the IPC target, and a bad value is refused", { skip }, () => {
  assert.deepEqual(report("setDesign"), ["ok", "split"])
  assert.deepEqual(report("setOpenAs"), ["invalid-value", "ok", "panel"])
  assert.deepEqual(report("setFido2Enabled"), ["invalid-value (on or off)", "ok", false])
})

test("settings are the shell's pluginConfig entry, written back whole; the bar icon is read off barConfig", { skip }, () => {
  assert.deepEqual(report("entry"), ["ok", "ok", "split", "panel", true, "darker", "on", true])
})

test("the lock screen follows Kaizian's language, from its catalogs", { skip }, () => {
  assert.deepEqual(report("strings"), ["da", "da", "da-DK", "Låst", "󰌾  LÅST  ·  Esc rydder feltet", "Not translated"])
})

test("the explorer opens full, shows every page and the designer, then the side panel", { skip }, () => {
  assert.equal(report("designer"), true)
  assert.deepEqual(report("panel"), [true, "panel"])
  assert.ok(calls.includes("kaizian-settings lockscreen"), "U and the Settings page open Settings > Lockscreen")
  // The explorer reads Kaizian's own catalogs, where Danish has its translations.
  assert.equal(report("explorer"), "Låst")
  assert.deepEqual(report("overlay"), [true, true], "the overlay entry builds its explorer on the facade and opens it")
})

test("no QML error from the plugin while it ran", { skip }, () => {
  report("ipc")
  const errors = (run.stdout || "").split("\n").filter(line => /@plugin\//.test(line) && /Error|is not a function|Cannot (read|assign|call)|Unable to assign|is not defined/.test(line))
  assert.deepEqual(errors, [])
})

test("the boot screen setting lands on the entry and is applied through apply.sh and pkexec", { skip }, () => {
  assert.deepEqual(report("setBoot"), ["unknown-boot", "ok", "theme"])
  assert.ok(calls.some(c => /^pkexec bash \S+\/plymouth\/install-root\.sh theme /.test(c)),
    "apply.sh asked pkexec: " + calls.filter(c => /^pkexec /.test(c)).join(" | "))
})

test("customizing a design writes the user's copy, which the design scan then lists", { skip }, () => {
  assert.equal(report("customize"), "ok")
  assert.deepEqual(report("userDesigns"), ["my-mydesign", "my-poster"])
})

test("lock doctor opens the install check in a terminal, its path quoted as one word", { skip }, () => {
  assert.equal(report("doctor"), "ok")
  assert.ok(calls.some(c => /^kaizian-launch-floating-terminal-with-presentation bash '\/\S+\/extras\/doctor\.sh'$/.test(c)),
    calls.filter(c => c.startsWith("kaizian-launch")).join(" | "))
})

test("nothing reached a real command: only recorders ran", { skip }, () => {
  report("ipc")
  for (const call of calls) assert.match(call, /^(hyprctl|notify-send|kaizian-[a-z-]+|udevadm|systemctl|loginctl|fprintd-list|magick|ffmpeg|ffprobe|pkexec|fc-match) /, call)
})
