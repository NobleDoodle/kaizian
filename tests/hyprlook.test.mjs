// base/shell/Commons/HyprLook.js: Hyprland's window look as the shell reads it
// (Style.qml, and through it the lock screen's side panel, Alt-Tab and the dock).
//   node --test tests/hyprlook.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../base/shell/Commons/HyprLook.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const look = {}
vm.createContext(look)
vm.runInContext(source, look, { filename: "HyprLook.js" })

// What `hyprctl -j --batch` prints: pretty JSON objects separated by blank lines.
const answer = (option, field, value) => JSON.stringify({ option, [field]: value, set: true }, null, 2)
const batch = (...answers) => answers.join("\n\n") + "\n"

const kaizian = batch(
  answer("decoration:rounding", "int", 12),
  answer("decoration:rounding_power", "float", 2.0),
  answer("decoration:active_opacity", "float", 0.98),
  answer("decoration:inactive_opacity", "float", 0.95),
  answer("decoration:blur:enabled", "bool", true),
  answer("general:gaps_in", "css", "3 3 3 3"),
  answer("general:gaps_out", "css", "6 6 6 6"),
  answer("general:border_size", "int", 2),
  answer("general:col.active_border", "gradient", "ee33ccff ee00ff99 45deg"),
  answer("general:col.inactive_border", "gradient", "aa595959"),
  answer("animations:enabled", "bool", true)
)

test("the batch command asks for every option, one getoption each", () => {
  const command = look.batchCommand()
  for (const option of look.OPTIONS) assert.match(command, new RegExp(`getoption ${option.replace(/[.]/g, "\\.")}( ;|$)`))
  assert.equal(command.split(" ; ").length, look.OPTIONS.length)
})

test("reads Kaizian's defaults the way Hyprland answers them", () => {
  const parsed = look.parseBatch(kaizian)
  assert.equal(parsed.rounding, 12)
  assert.equal(parsed.roundingPower, 2)
  assert.equal(parsed.activeOpacity, 0.98)
  assert.equal(parsed.inactiveOpacity, 0.95)
  assert.equal(parsed.blur, true)
  assert.equal(parsed.gapsIn, 3)
  assert.equal(parsed.gapsOut, 6)
  assert.equal(parsed.borderSize, 2)
  assert.deepEqual(JSON.parse(JSON.stringify(parsed.activeBorder)), { colors: ["#ee33ccff", "#ee00ff99"], angle: 45 })
  assert.deepEqual(JSON.parse(JSON.stringify(parsed.inactiveBorder)), { colors: ["#aa595959"], angle: 0 })
  assert.equal(parsed.animations, true)
  assert.equal(look.countAnswers(kaizian), look.OPTIONS.length)
})

test("an option Hyprland lacks, or nothing at all, keeps what was known", () => {
  const previous = look.parseBatch(kaizian)
  const partial = batch(
    "no such option",
    answer("decoration:rounding", "int", 4),
    "not json {"
  )
  const next = look.parseBatch(partial, previous)
  assert.equal(next.rounding, 4)
  assert.equal(next.activeOpacity, 0.98)
  assert.equal(next.blur, true)
  assert.equal(look.countAnswers(partial), 1)
  assert.equal(look.countAnswers(""), 0)
  assert.equal(look.countAnswers("hyprctl: could not connect"), 0)
  const kept = look.parseBatch("", previous)
  assert.equal(kept.rounding, 12)
  assert.notEqual(kept, previous, "a new object, so QML sees the change")
})

test("blur answers as a bool, or as an int on older builds", () => {
  assert.equal(look.parseBatch(batch(answer("decoration:blur:enabled", "int", 1))).blur, true)
  assert.equal(look.parseBatch(batch(answer("decoration:blur:enabled", "int", 0))).blur, false)
  assert.equal(look.parseBatch(batch(answer("decoration:blur:enabled", "bool", false))).blur, false)
})

test("values out of range are held to what Hyprland allows", () => {
  const parsed = look.parseBatch(batch(
    answer("decoration:active_opacity", "float", 1.7),
    answer("decoration:inactive_opacity", "float", -0.2),
    answer("decoration:rounding", "int", 400),
    answer("decoration:rounding_power", "float", 0.2),
    answer("general:border_size", "int", 99)
  ))
  assert.equal(parsed.activeOpacity, 1)
  assert.equal(parsed.inactiveOpacity, 0)
  assert.equal(parsed.rounding, 100)
  assert.equal(parsed.roundingPower, 1)
  assert.equal(parsed.borderSize, 20)
})

test("Hyprland's color spellings become QML's #AARRGGBB", () => {
  assert.equal(look.hyprColor("ee33ccff"), "#ee33ccff")
  assert.equal(look.hyprColor("0xff112233"), "#ff112233")
  assert.equal(look.hyprColor("112233"), "#ff112233")
  assert.equal(look.hyprColor("rgb(112233)"), "#ff112233")
  assert.equal(look.hyprColor("rgba(112233cc)"), "#cc112233")
  assert.equal(look.hyprColor("blue"), null)
  assert.equal(look.gradient("45deg"), null)
  assert.deepEqual(JSON.parse(JSON.stringify(look.gradient("rgba(33ccffee) rgb(00ff99) 270deg"))),
    { colors: ["#ee33ccff", "#ff00ff99"], angle: 270 })
})

test("a panel is see-through over blur, nearly opaque without, scaled by window opacity", () => {
  const blurred = look.parseBatch(kaizian)
  assert.ok(Math.abs(look.panelAlpha(blurred, true) - 0.72 * 0.98) < 1e-9)
  assert.ok(Math.abs(look.panelAlpha(blurred, false) - 0.72 * 0.95) < 1e-9)
  const plain = look.parseBatch(batch(answer("decoration:blur:enabled", "bool", false)), blurred)
  assert.ok(Math.abs(look.panelAlpha(plain, true) - 0.96 * 0.98) < 1e-9)
  const opaque = look.parseBatch(batch(answer("decoration:blur:enabled", "bool", false),
    answer("decoration:active_opacity", "float", 1)))
  assert.equal(look.panelAlpha(opaque, true), 0.96)
  // A window opacity near zero still leaves a readable panel.
  const ghost = look.parseBatch(batch(answer("decoration:active_opacity", "float", 0.05)), blurred)
  assert.equal(look.panelAlpha(ghost, true), 0.72 * 0.5)
  assert.equal(look.panelAlpha(null, true), 0.96)
})

test("a frame takes the window border's width and colors", () => {
  const parsed = look.parseBatch(kaizian)
  const active = JSON.parse(JSON.stringify(look.borderSpec(parsed, true)))
  assert.deepEqual(active, {
    color: "#ee33ccff",
    widths: { top: 2, right: 2, bottom: 2, left: 2 },
    gradient: { colors: ["#ee33ccff", "#ee00ff99"], angle: 45, enabled: true }
  })
  const inactive = JSON.parse(JSON.stringify(look.borderSpec(parsed, false)))
  assert.equal(inactive.color, "#aa595959")
  assert.equal(inactive.gradient.enabled, false)
  const none = look.parseBatch(batch(answer("general:border_size", "int", 0)), parsed)
  assert.deepEqual(JSON.parse(JSON.stringify(look.borderSpec(none, true).widths)), { top: 0, right: 0, bottom: 0, left: 0 })
})
