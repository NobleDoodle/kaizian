// base/shell/Commons/BorderGeometry.js: the shell's border overlay, drawn as
// Hyprland draws a window border.
//   node --test tests/border-geometry.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../base/shell/Commons/BorderGeometry.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const geometry = {}
vm.createContext(geometry)
vm.runInContext(source, geometry, { filename: "BorderGeometry.js" })

// Hyprland's border shader: for an angle in 0-90 degrees the colors run along
// sin(a) * y/h + (1 - sin(a)) * x/w, mirrored in x, y or both for the others.
function hyprProgress(x, y, w, h, angle) {
  let a = ((angle % 360) + 360) % 360
  let nx = x / w, ny = y / h
  if (a > 270) { ny = 1 - ny; a = 360 - a }
  else if (a > 180) { nx = 1 - nx; ny = 1 - ny; a = a - 180 }
  else if (a > 90) { nx = 1 - nx; a = 180 - a }
  const s = Math.sin(a * Math.PI / 180)
  return ny * s + nx * (1 - s)
}

test("the gradient line reproduces Hyprland's progress at every angle", () => {
  const w = 941, h = 508
  for (const angle of [0, 30, 45, 90, 135, 180, 225, 270, 300, 359, -45, 405]) {
    const line = geometry.hyprGradientLine(w, h, angle)
    const dx = line.x2 - line.x1, dy = line.y2 - line.y1
    for (const [x, y] of [[0, 0], [w, 0], [0, h], [w, h], [300, 120], [w / 2, h / 2]]) {
      const ours = ((x - line.x1) * dx + (y - line.y1) * dy) / (dx * dx + dy * dy)
      assert.ok(Math.abs(ours - hyprProgress(x, y, w, h, angle)) < 1e-9, `angle ${angle} at ${x},${y}`)
    }
  }
  assert.ok(isFinite(geometry.hyprGradientLine(0, 0, "x").x2))
})

test("stops spread evenly and the last color holds", () => {
  const colors = ["#ff0000", "#00ff00", "#0000ff"]
  assert.deepEqual([0, 1, 2, 3].map(i => geometry.stopPosition(colors, i)), [0, 0.5, 1, 1])
  assert.equal(geometry.stopColor(colors, 5), "#0000ff")
  assert.equal(geometry.stopColor([], 0), "transparent")
  assert.deepEqual([0, 1].map(i => geometry.stopPosition(["#fff"], i)), [0, 1])
})
