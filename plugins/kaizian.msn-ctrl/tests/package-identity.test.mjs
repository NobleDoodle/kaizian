import assert from "node:assert/strict"
import { readFileSync, readdirSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { test } from "node:test"

const root = new URL("../", import.meta.url)
const rootPath = fileURLToPath(root)
const manifest = JSON.parse(readFileSync(new URL("manifest.json", root), "utf8"))
const shippedFiles = readdirSync(rootPath, { withFileTypes: true })
  .filter(entry => entry.isFile() && /\.(?:js|json|md|qml)$/.test(entry.name))
  .map(entry => ({
    name: entry.name,
    source: readFileSync(new URL(entry.name, root), "utf8"),
  }))

// Mission Control's identifiers, which Workspaces was derived from: its plugin id
// (bitr0t.<desktop>-mission-control), IPC namespace (with dashes) and Lua namespace
// (with underscores). Only the README may name them; nothing that runs may. Matched
// by pattern, whatever the desktop's name, so this file does not spell them out.
const upstreamId = /bitr0t\.[a-z]+-mission-control/
const upstreamDashNamespace = /bitr0t-[a-z]+-mission-control/
const upstreamLuaNamespace = /bitr0t_[a-z]+_mission_control/

test("package uses one public plugin identity", () => {
  assert.equal(manifest.id, "kaizian.msn-ctrl")
  assert.equal(manifest.name, "Workspaces")
  assert.equal(manifest.version, "1.5.0")
  assert.equal(manifest.author, "NobleDoodle")
  assert.equal(manifest.license, "MIT")
  for (const file of shippedFiles) {
    assert.doesNotMatch(file.source, upstreamId, `${file.name} contains Mission Control's plugin id`)
    assert.doesNotMatch(file.source, upstreamDashNamespace, `${file.name} contains Mission Control's IPC namespace`)
    assert.doesNotMatch(file.source, upstreamLuaNamespace, `${file.name} contains Mission Control's Lua namespace`)
  }
})

test("plugin service never rewrites shell configuration", () => {
  const service = readFileSync(new URL("Service.qml", root), "utf8")
  assert.doesNotMatch(service, /mutateShellConfig|barMigration|shellConfig|bar\.layout/)
})

test("the package documents how it ships, updates, and is removed", () => {
  const readme = readFileSync(new URL("README.md", root), "utf8")
  assert.match(readme, /ships with Kaizian, in the `kaizian-plugins` package/)
  assert.match(readme, /`kaizian plugin add` refuses the namespace/)
  assert.match(readme, /is updated with it \(`kaizian update`\)/)
  assert.match(readme, /`kaizian plugin disable kaizian\.msn-ctrl`/)
  assert.match(readme, /`kaizian plugin remove kaizian\.msn-ctrl` also only turns a packaged plugin off/)
  assert.match(readme, /never edits `~\/\.config\/kaizian\/shell\.json` or `bar\.layout` itself/)
  assert.match(readme, /\[MIT\]\(LICENSE\)/)
})

test("the license keeps the original author's copyright alongside ours", () => {
  const license = readFileSync(new URL("LICENSE", root), "utf8")
  assert.match(license, /^MIT License/)
  assert.match(license, /Copyright \(c\) 2026 NobleDoodle/)
  assert.match(license, /Copyright \(c\) 2026 Ryan Macy/)
  const readme = readFileSync(new URL("README.md", root), "utf8")
  assert.match(readme, /Ryan Macy/)
  assert.match(readme, /\[Mission Control\]\(https:\/\/github\.com\/rmacy\/[a-z]+-mission-control\)/)
})
