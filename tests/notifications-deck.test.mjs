// base/shell/plugins/notifications/Delivery.js: where the notification deck stands,
// after the bar (deckCorner, deckMargins) and how a bottom deck is mirrored (deckY).
//   node --test tests/notifications-deck.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const source = readFileSync(new URL("../base/shell/plugins/notifications/Delivery.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
  .replace(/^\.import .*$/gm, "")
const delivery = { Security: {} }
vm.createContext(delivery)
vm.runInContext(source, delivery, { filename: "Delivery.js" })
const plain = (value) => JSON.parse(JSON.stringify(value))

test("the deck stands in the corner by the bar", () => {
  assert.deepEqual(plain(delivery.deckCorner("top")), { bottom: false, left: false })
  assert.deepEqual(plain(delivery.deckCorner("bottom")), { bottom: true, left: false })
  assert.deepEqual(plain(delivery.deckCorner("left")), { bottom: false, left: true })
  assert.deepEqual(plain(delivery.deckCorner("right")), { bottom: false, left: false })
  assert.deepEqual(plain(delivery.deckCorner(undefined)), { bottom: false, left: false })
})

test("the deck clears the bar on its edge and the gap on every edge", () => {
  assert.deepEqual(plain(delivery.deckMargins("top", 32, 6)), { top: 38, right: 6, bottom: 6, left: 6 })
  assert.deepEqual(plain(delivery.deckMargins("bottom", 32, 6)), { top: 6, right: 6, bottom: 38, left: 6 })
  assert.deepEqual(plain(delivery.deckMargins("left", 40, 6)), { top: 6, right: 6, bottom: 6, left: 46 })
  assert.deepEqual(plain(delivery.deckMargins("right", 40, 6)), { top: 6, right: 46, bottom: 6, left: 6 })
  assert.deepEqual(plain(delivery.deckMargins("bottom", NaN, undefined)), { top: 0, right: 0, bottom: 0, left: 0 })
})

test("a top deck keeps the layout's y", () => {
  assert.equal(delivery.deckY(0, 76, 200, false), 0)
  assert.equal(delivery.deckY(86, 76, 200, false), 86)
})

test("a bottom deck mirrors it: the newest card by the bar, older ones above", () => {
  // Two cards of 76 with a 10 px gap: the layout puts them at 0 and 86 in a deck of 162.
  assert.equal(delivery.deckY(0, 76, 162, true), 86)    // newest, against the bottom edge
  assert.equal(delivery.deckY(86, 76, 162, true), 0)    // older, above it
  // An arrival starts `travel` (24) above its place in the layout: on the bottom it
  // starts 24 below its place, rising from the bar.
  assert.equal(delivery.deckY(0 - 24, 76, 162, true), 86 + 24)
})
