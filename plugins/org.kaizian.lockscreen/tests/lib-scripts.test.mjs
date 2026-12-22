// lib/*.sh, the helpers the service runs on the user's files, in a scratch
// home: what each writes, prints and refuses.
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import { scratchEnv } from "./scratch-env.mjs"

const plugin = fileURLToPath(new URL("../", import.meta.url))
const imp = 'import "../plugins/org.kaizian.lockscreen/designs"'

function withHome(fn) {
  const home = mkdtempSync(join(tmpdir(), "kz-lockscreen-lib-"))
  chmodSync(home, 0o700)
  const bin = join(home, ".bin")
  mkdirSync(bin)
  const run = (script, ...args) => spawnSync("bash", [join(plugin, "lib", script), ...args],
    { env: scratchEnv(home, { PATH: `${bin}:${process.env.PATH}`, USER: "tester" }), encoding: "utf8" })
  try { fn({ home, bin, run, designs: join(home, ".config/kaizian/lock-designs"), videos: join(home, ".config/kaizian/lock-videos") }) }
  finally { rmSync(home, { recursive: true, force: true }) }
}

test("customize-design.sh copies a design with the parts import, then reuses that copy unless asked fresh", () => withHome(({ run, designs }) => {
  const first = run("customize-design.sh", join(plugin, "designs/Poster.qml"), designs, "Poster", imp, "Poster", "")
  assert.equal(first.status, 0, first.stderr)
  const path = first.stdout.trim()
  assert.equal(path, join(designs, "Poster.qml"))
  const text = readFileSync(path, "utf8")
  assert.match(text, /^\/\/ Customized copy of the Poster design\./)
  assert.match(text, /^\/\/   kaizian-shell lock editDesign my-poster$/m)
  assert.ok(text.includes(imp + "\n"), "the import after the last import line")
  assert.equal(run("customize-design.sh", join(plugin, "designs/Poster.qml"), designs, "Poster", imp, "Poster", "").stdout.trim(), path)
  assert.equal(run("customize-design.sh", join(plugin, "designs/Poster.qml"), designs, "Poster", imp, "Poster", "fresh").stdout.trim(),
    join(designs, "Poster2.qml"))
}))

test("new-designer-design.sh writes the designer's text under the next free name", () => withHome(({ run, designs }) => {
  assert.equal(run("new-designer-design.sh", designs, "// designer:1:{}\n").stdout.trim(), join(designs, "MyLayout.qml"))
  assert.equal(run("new-designer-design.sh", designs, "x").stdout.trim(), join(designs, "MyLayout2.qml"))
  assert.equal(readFileSync(join(designs, "MyLayout.qml"), "utf8"), "// designer:1:{}\n")
}))

test("new-clip-design.sh copies the video under an inert name and writes a one-line ClipDesign", () => withHome(({ home, run, designs, videos }) => {
  const src = join(home, "my clip\";$(x).mp4")
  writeFileSync(src, "video")
  const out = run("new-clip-design.sh", src, videos, designs, imp)
  assert.equal(out.status, 0, out.stderr)
  const [path, name] = out.stdout.trim().split("\t")
  assert.equal(name, "my_clip____x_.mp4")
  assert.equal(readFileSync(join(videos, name), "utf8"), "video")
  const text = readFileSync(path, "utf8")
  assert.ok(text.includes(imp), "the parts import")
  assert.match(text, /^ClipDesign \{ clipName: "my_clip____x_\.mp4" \}$/m)
  // The same name with other bytes gets a name of its own.
  writeFileSync(src, "another")
  assert.equal(run("new-clip-design.sh", src, videos, designs, imp).stdout.trim().split("\t")[1], "my_clip____x_-2.mp4")
}))

test("delete-design.sh removes a design, and its clip only when no other design names it", () => withHome(({ run, designs, videos }) => {
  mkdirSync(designs, { recursive: true }); mkdirSync(videos, { recursive: true })
  writeFileSync(join(videos, "a.mp4"), "v")
  writeFileSync(join(designs, "A.qml"), 'ClipDesign { clipName: "a.mp4" }')
  writeFileSync(join(designs, "B.qml"), 'ClipDesign { clipName: "a.mp4" }')
  assert.equal(run("delete-design.sh", join(designs, "A.qml"), videos, "a.mp4", designs).status, 0)
  assert.ok(existsSync(join(videos, "a.mp4")), "B still uses it")
  assert.equal(run("delete-design.sh", join(designs, "B.qml"), videos, "a.mp4", designs).status, 0)
  assert.deepEqual(readdirSync(designs), [])
  assert.deepEqual(readdirSync(videos), [])
}))

test("delete-boot-item.sh removes a video or a custom layout with its previews, and refuses a path", () => withHome(({ home, run }) => {
  const dirs = ["videos", "boot", "lock", "previews"].map(d => { mkdirSync(join(home, d)); return join(home, d) })
  const [videos, boot, lock, previews] = dirs
  writeFileSync(join(videos, "v.mp4"), ""); writeFileSync(join(previews, "video-v.mp4-dark.png"), "")
  writeFileSync(join(boot, "c.conf"), ""); writeFileSync(join(lock, "c.qml"), ""); writeFileSync(join(previews, "custom-c-dark.png"), "")
  writeFileSync(join(home, "keep.conf"), "")
  assert.equal(run("delete-boot-item.sh", "video:v.mp4", ...dirs).status, 0)
  assert.equal(run("delete-boot-item.sh", "custom:c", ...dirs).status, 0)
  for (const dir of dirs) assert.deepEqual(readdirSync(dir), [], dir)
  for (const bad of ["custom:../keep", "custom:", "video:a/b", "custom:.hidden"])
    assert.notEqual(run("delete-boot-item.sh", bad, ...dirs).status, 0, bad)
  assert.ok(existsSync(join(home, "keep.conf")))
}))

test("detect-avatar.sh finds the account picture in the usual places", () => withHome(({ home, run }) => {
  assert.equal(run("detect-avatar.sh").stdout, "")
  writeFileSync(join(home, ".face"), "p")
  assert.equal(run("detect-avatar.sh").stdout.trim(), join(home, ".face"))
  mkdirSync(join(home, ".config/kaizian"), { recursive: true })
  writeFileSync(join(home, ".config/kaizian/lock-avatar.png"), "p")
  assert.equal(run("detect-avatar.sh").stdout.trim(), join(home, ".config/kaizian/lock-avatar.png"))
}))

test("clip-wallpaper.sh makes the frame once and only from a local file", () => withHome(({ home, bin, run }) => {
  writeFileSync(join(bin, "ffmpeg"), '#!/bin/sh\necho "$*" >> "$HOME/ffmpeg.log"\nfor last; do :; done\nprintf png > "$last"\n', { mode: 0o755 })
  const src = join(home, "c.mp4")
  writeFileSync(src, "v")
  const out = join(home, "frames")
  assert.equal(run("clip-wallpaper.sh", src, out).stdout.trim(), join(out, "c.png"))
  assert.equal(readFileSync(join(out, "c.png"), "utf8"), "png")
  assert.equal(run("clip-wallpaper.sh", src, out).status, 0)
  const calls = readFileSync(join(home, "ffmpeg.log"), "utf8").trim().split("\n")
  assert.equal(calls.length, 1, "made once")
  assert.match(calls[0], /-protocol_whitelist file -format_whitelist /)
}))

test("scan-user-designs.sh tags clip and designer designs", () => withHome(({ run, designs }) => {
  mkdirSync(designs, { recursive: true })
  writeFileSync(join(designs, "A.qml"), 'ClipDesign { clipName: "a.mp4" }')
  writeFileSync(join(designs, "B.qml"), "ClipDesign { }")
  writeFileSync(join(designs, "C.qml"), "// designer:1:{}\nItem {}")
  writeFileSync(join(designs, "D.qml"), "Item {}")
  assert.deepEqual(run("scan-user-designs.sh", designs).stdout.trim().split("\n").sort(), [
    `${designs}/A.qml\tclip\ta.mp4`, `${designs}/B.qml\tclip`, `${designs}/C.qml\tdesigner`, `${designs}/D.qml`])
  assert.equal(run("scan-user-designs.sh", join(designs, "none")).stdout, "")
}))

test("new-boot-design.sh copies the template under the next free my-boot name", () => withHome(({ home, run }) => {
  const template = join(plugin, "plymouth/custom/template.conf")
  assert.equal(run("new-boot-design.sh", template).stdout.trim(), "my-boot")
  assert.equal(run("new-boot-design.sh", template).stdout.trim(), "my-boot-2")
  assert.equal(readFileSync(join(home, ".config/kaizian/boot-designs/my-boot.conf"), "utf8"), readFileSync(template, "utf8"))
}))
