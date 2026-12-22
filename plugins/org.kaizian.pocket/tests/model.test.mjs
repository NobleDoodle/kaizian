// Pocket's pure logic (Model.js): reading `members`, naming screens and the tooltip's text
// boundary. Pinned down before its comments and host probes are trimmed.
import assert from "node:assert/strict"
import { createRequire } from "node:module"
import { test } from "node:test"

const M = createRequire(import.meta.url)("../Model.js")

test("members: a list or a comma string, valid ids once each, never the pocket itself", () => {
  assert.deepEqual(M.toList("kaizian.audio, omaplug"), ["kaizian.audio", "omaplug"])
  assert.deepEqual(M.parseMembers(["a.b", "a.b", "bad id", "self", ""], "self"), ["a.b"])
  assert.deepEqual(M.parseMembers("kaizian.clock kaizian.audio", "x"), ["kaizian.clock", "kaizian.audio"])
  assert.deepEqual(M.rejectedMembers(["bad id", "ok"], "x"), ["bad id"])
})

test("members the bar hands over as a sequence that is not an Array still read", () => {
  const sequence = { length: 2, 0: "kaizian.audio", 1: "kaizian.clock" }
  assert.deepEqual(M.parseMembers(sequence, "p"), ["kaizian.audio", "kaizian.clock"])
  assert.deepEqual(M.unreadableEntries([{ name: 1 }, "a", { id: "b" }, 42]), [1, 4])
  assert.deepEqual(M.unreadableEntries(7), [1])
})

test("a members value is written back in the shape it was found in", () => {
  assert.equal(M.membersValue(["a", "b"], "x, y"), "a, b")
  assert.deepEqual(M.membersValue(["a", "b"], ["x"]), ["a", "b"])
})

test("screens: a laptop panel by connector, any other by model and serial", () => {
  assert.equal(M.screenKey({ name: "eDP-1", model: "Panel" }), "eDP-1")
  assert.equal(M.screenKey({ name: "DP-1", model: "ASUS VG289", serialNumber: "S1,2" }), "ASUS VG289 S1 2")
  assert.equal(M.screenKey({ name: "DP-2" }), "DP-2")
  assert.equal(M.screenKey(null), "")
  assert.equal(M.screenKeyAfter("DP-1", ""), "DP-1")
  assert.equal(M.screenKeyAfter("DP-1", "HDMI-A-1"), "HDMI-A-1")
})

test("pinned and locked screens switch one screen and keep the others", () => {
  assert.equal(M.withScreen("eDP-1, DP-1", "DP-2", true), "eDP-1, DP-1, DP-2")
  assert.deepEqual(M.withScreen(["eDP-1", "DP-1"], "DP-1", false), ["eDP-1"])
  assert.ok(M.onScreen("ASUS VG289 S1, eDP-1", "ASUS VG289 S1"))
  assert.ok(!M.onScreen(true, "eDP-1"))
  assert.deepEqual(M.screenList(" a , a, b ,"), ["a", "b"])
})

test("the tooltip never carries markup: < & and control characters are escaped", () => {
  const safe = M.tooltipSafe("<img src=x>&\tq")
  assert.equal(safe, "\\u003cimg src=x\\u003e\\u0026\\u0009q")
  assert.doesNotMatch(safe, /[<&\t]/)
  const text = M.describe({ members: ["kaizian.audio"], rejected: ["<b>x</b>", "&lt;"] })
  assert.match(text, /\\u003cb\\u003ex/)
  assert.doesNotMatch(text, /[<&]/)
})

test("the reveal runs from closed to open", () => {
  assert.equal(M.revealFraction(0, 0, 3, 0.5), 0)
  assert.equal(M.revealFraction(1, 2, 3, 0.5), 1)
  assert.equal(M.revealExtent(100, 0.5), 50)
})
