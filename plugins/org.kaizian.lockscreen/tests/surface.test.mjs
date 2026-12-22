// What the lock screen offers others, pinned so a move between files can't
// drop part of it: the `lock` IPC target, the design registry, and the
// helpers that write the user's files (safe-paths, bar-icon.sh).
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { execFileSync, spawnSync } from "node:child_process"
import { chmodSync, existsSync, lstatSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, readlinkSync,
  rmSync, symlinkSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import vm from "node:vm"

const plugin = fileURLToPath(new URL("../", import.meta.url))
const read = name => readFileSync(join(plugin, name), "utf8")

function qmlFiles(dir = plugin) {
  const out = []
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name)
    if (entry.isDirectory() && !["tests", "videos"].includes(entry.name)) out.push(...qmlFiles(path))
    else if (entry.name.endsWith(".qml")) out.push(path)
  }
  return out
}

// The IpcHandler whose target is "lock", wherever it lives in the plugin.
function lockTarget() {
  const found = []
  for (const file of qmlFiles()) {
    const text = readFileSync(file, "utf8")
    const at = text.indexOf('target: "lock"')
    if (at === -1) continue
    const start = text.lastIndexOf("IpcHandler {", at)
    const indent = text.slice(text.lastIndexOf("\n", start) + 1, start)
    const end = text.indexOf("\n" + indent + "}\n", at)
    const body = text.slice(start, end)
    found.push([...body.matchAll(new RegExp("^" + indent + "  function (\\w+)\\(", "gm"))].map(m => m[1]))
  }
  assert.equal(found.length, 1, "one lock IPC target")
  return found[0]
}

// Every public `kaizian-shell lock <fn>`. Removing one is an API change for
// the owner's review; adding one, a line here.
const LOCK_IPC = `
  lock isLocked status preview hidePreview design designs setDesign setDesignForAll
  setKeepDisplayOn setBlankDelay powerActions setPowerActions mediaControls setMediaControls
  followTheme setFollowTheme rotateDesigns setRotateDesigns ownerMessage setOwnerMessage
  awayReport setAwayReport openAs setOpenAs tour barIcon setBarIcon lockOnKeyRemoval
  setLockOnKeyRemoval wakeOnKeyInsert setWakeOnKeyInsert fingerprintInDark setFingerprintInDark
  favorites toggleFavorite wallpaperBlur setWallpaperBlur reduceMotion setReduceMotion fieldItems
  setFieldItem language setLanguage size setSize wallpaperDim setWallpaperDim wakeGrace setWakeGrace
  faceStart setFaceStart boot setBoot useBoot setBootResync bootRotation toggleBootRotation
  enableBootRotation removeBootRotationHelper setBootClipSeconds bootShutdown setBootShutdown
  bootClock setBootClock previewDesign monitors inputMonitor setInputMonitor unlockAnimation
  setUnlockAnimation setUnlockDuration previewUnlock previewType previewFail customize editDesign
  reloadDesigns rescanDesigns rescanComponents components avatar setAvatar clearAvatar resetAvatar
  pickAvatar video setVideo clearVideo pickVideo sting setSting clearSting pickSting newClipDesign
  clipWallpaper setClipWallpaper clipSpeed setClipSpeed menuEntry setMenuEntry clockFormat
  setClockFormat createClipDesign deleteDesign deleteBootItem stingVolume setStingVolume
  previewSting explore explorePanel exploreFull editBootLayout openDesigner exploreTab
`.trim().split(/\s+/)

test("the lock IPC target offers exactly the pinned functions", () => {
  const actual = lockTarget()
  assert.equal(new Set(actual).size, actual.length, "no function declared twice")
  assert.deepEqual([...actual].sort(), [...LOCK_IPC].sort())
})

// Settings > Lockscreen (apps/settings/lib/lockscreen.sh): the calls it may
// make and the values it reads. A name here that the target no longer has is
// a row Settings still shows; SETTINGS_PENDING lists those whose row Settings
// has yet to drop.
const SETTINGS_PENDING = []
test("everything Settings asks the lock target for exists", () => {
  const settings = readFileSync(join(plugin, "../../apps/settings/lib/lockscreen.sh"), "utf8")
  const calls = /LOCKSCREEN_CALLS="([^"]*)"/.exec(settings)[1].trim().split(/\s+/)
  const state = /for k in ([^;]*); do/.exec(settings)[1].replace(/\\\n/g, " ").trim().split(/\s+/)
  assert.ok(calls.length > 40 && state.length > 10, `${calls.length} calls, ${state.length} values`)
  const actual = new Set(lockTarget())
  const missing = [...calls, ...state].filter(name => !actual.has(name))
  assert.deepEqual(missing.sort(), [...SETTINGS_PENDING].sort())
})

const registry = {}
vm.createContext(registry)
vm.runInContext(read("Designs.js").replace(/^\.pragma library\s*/m, ""), registry, { filename: "Designs.js" })

test("every registered design has its file, a unique id and known categories", () => {
  const list = [...registry.DESIGNS, ...registry.HIDDEN]
  const ids = list.map(d => d.id)
  assert.equal(new Set(ids).size, ids.length, "unique ids")
  const categories = new Set(registry.CATEGORIES.map(c => c.id))
  for (const d of list) {
    assert.ok(existsSync(join(plugin, "designs", d.file)), d.file)
    for (const tag of d.tags) assert.ok(categories.has(tag), `${d.id}: ${tag}`)
  }
  assert.ok(registry.byId(registry.DEFAULT_ID), "the default design is registered")
})

test("every boot-capable design has its Plymouth generator, and a clip twin its clip", () => {
  for (const d of registry.bootCapable()) {
    assert.ok(existsSync(join(plugin, "plymouth", d.id, "generate.sh")), `plymouth/${d.id}/generate.sh`)
    if (d.bootKind === "clip") assert.ok(existsSync(join(plugin, "videos", d.clipFile)), d.clipFile)
  }
})

// safe-paths.py in a scratch home: what every script that writes a user file relies on.
function scratchHome() {
  const home = mkdtempSync(join(tmpdir(), "kz-lockscreen-"))
  chmodSync(home, 0o700)
  return home
}
function safePaths(home, args, input = "") {
  return spawnSync("python3", ["-I", join(plugin, "extras/safe-paths.py"), ...args],
    { env: { PATH: process.env.PATH, HOME: home }, input, encoding: "utf8" })
}

test("safe-paths writes a file under home through directories it creates", () => {
  const home = scratchHome()
  try {
    const dir = join(home, ".config/kaizian/lock-designs")
    assert.equal(safePaths(home, ["put", dir, "A.qml", "0644"], "one\n").status, 0)
    assert.equal(readFileSync(join(dir, "A.qml"), "utf8"), "one\n")
    assert.equal(safePaths(home, ["put", dir, "A.qml", "0644"], "two\n").status, 0)
    assert.equal(readFileSync(join(dir, "A.qml"), "utf8"), "two\n")
    assert.deepEqual(readdirSync(dir), ["A.qml"], "no temporary left behind")
    assert.equal(safePaths(home, ["drop", dir, "A.qml"]).status, 0)
    assert.deepEqual(readdirSync(dir), [])
  } finally { rmSync(home, { recursive: true, force: true }) }
})

test("safe-paths refuses symlinks, shared directories, paths outside home and names with a slash", () => {
  const home = scratchHome()
  try {
    const outside = mkdtempSync(join(tmpdir(), "kz-lockscreen-out-"))
    symlinkSync(outside, join(home, "link"))
    assert.notEqual(safePaths(home, ["put", join(home, "link"), "x", "0644"], "x").status, 0, "a symlinked directory")
    assert.deepEqual(readdirSync(outside), [])

    mkdirSync(join(home, "dir"))
    symlinkSync(join(outside, "target"), join(home, "dir/file"))
    assert.notEqual(safePaths(home, ["put", join(home, "dir"), "file", "0644"], "x").status, 0, "a symlinked file")
    assert.ok(!existsSync(join(outside, "target")))
    assert.equal(safePaths(home, ["drop", join(home, "dir"), "file"]).status, 0)
    assert.ok(lstatSync(join(home, "dir/file")).isSymbolicLink(), "drop leaves a symlink alone")
    assert.equal(readlinkSync(join(home, "dir/file")), join(outside, "target"))

    mkdirSync(join(home, "shared"))
    chmodSync(join(home, "shared"), 0o777)
    assert.notEqual(safePaths(home, ["put", join(home, "shared"), "x", "0644"], "x").status, 0, "a world-writable directory")

    assert.notEqual(safePaths(home, ["put", outside, "x", "0644"], "x").status, 0, "outside home")
    assert.notEqual(safePaths(home, ["put", join(home, "dir"), "a/b", "0644"], "x").status, 0, "a name with a slash")
    rmSync(outside, { recursive: true, force: true })
  } finally { rmSync(home, { recursive: true, force: true }) }
})

// bar-icon.sh on fixtures, with the shell's reload stubbed out.
function barIcon(home, args) {
  const bin = join(home, "bin")
  mkdirSync(bin, { recursive: true })
  writeFileSync(join(bin, "kaizian-shell"), "#!/bin/sh\nexit 0\n", { mode: 0o755 })
  return spawnSync("bash", [join(plugin, "extras/bar-icon.sh"), ...args], {
    env: { PATH: `${bin}:${process.env.PATH}`, HOME: home, KAIZIAN_PATH: join(home, "kaizian") }, encoding: "utf8" })
}

test("bar-icon.sh adds the lock to the right of the bar once, keeps the rest, and removes it", () => {
  const home = scratchHome()
  try {
    mkdirSync(join(home, "kaizian/config/kaizian"), { recursive: true })
    writeFileSync(join(home, "kaizian/config/kaizian/shell.json"),
      JSON.stringify({ bar: { layout: { left: [{ id: "menu" }], right: [{ id: "clock" }] } }, plugins: [{ id: "x", a: 1 }] }))
    assert.equal(barIcon(home, ["--status"]).stdout.trim(), "missing")
    for (let i = 0; i < 2; i++) assert.equal(barIcon(home, []).status, 0)
    const config = join(home, ".config/kaizian/shell.json")
    const added = JSON.parse(readFileSync(config, "utf8"))
    assert.deepEqual(added.bar.layout.left, [{ id: "menu" }])
    assert.deepEqual(added.bar.layout.right.map(w => w.id), ["clock", "lockscreen"])
    assert.equal(added.bar.layout.right[1].source, join(plugin, "BarWidget.qml"))
    assert.deepEqual(added.plugins, [{ id: "x", a: 1 }])
    assert.equal(barIcon(home, ["--status"]).stdout.trim(), "installed")
    assert.equal(barIcon(home, ["--remove"]).status, 0)
    assert.deepEqual(JSON.parse(readFileSync(config, "utf8")).bar.layout.right, [{ id: "clock" }])
    assert.equal(barIcon(home, ["--bogus"]).status, 2)
  } finally { rmSync(home, { recursive: true, force: true }) }
})

test("bar-icon.sh refuses to edit a shell.json that is a symlink", () => {
  const home = scratchHome()
  try {
    const real = join(home, "real.json")
    writeFileSync(real, "{}")
    mkdirSync(join(home, ".config/kaizian"), { recursive: true })
    symlinkSync(real, join(home, ".config/kaizian/shell.json"))
    assert.notEqual(barIcon(home, []).status, 0)
    assert.equal(readFileSync(real, "utf8"), "{}")
  } finally { rmSync(home, { recursive: true, force: true }) }
})

test("every shell script in the plugin parses", () => {
  const scripts = execFileSync("git", ["-C", plugin, "ls-files", "*.sh"], { encoding: "utf8" }).trim().split("\n")
  for (const script of scripts) assert.equal(spawnSync("bash", ["-n", join(plugin, script)]).status, 0, script)
})
