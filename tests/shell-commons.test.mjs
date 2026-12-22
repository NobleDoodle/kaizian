// base/shell/Commons/Numbers.js and ShellWords.js: the helpers the shell and
// its plugins share (Util, BorderGeometry, HyprLook and the panels' models).
//   node --test tests/shell-commons.test.mjs
import assert from "node:assert/strict"
import { test } from "node:test"
import { loadQmlJs } from "./lib/qml-js.mjs"

const numbers = loadQmlJs(new URL("../base/shell/Commons/Numbers.js", import.meta.url))
const words = loadQmlJs(new URL("../base/shell/Commons/ShellWords.js", import.meta.url))

test("clamp keeps a number in range; anything not a number is the minimum", () => {
  assert.equal(numbers.clamp(5, 0, 10), 5)
  assert.equal(numbers.clamp(-1, 0, 10), 0)
  assert.equal(numbers.clamp(11, 0, 10), 10)
  assert.equal(numbers.clamp("3", 0, 10), 3)
  assert.equal(numbers.clamp(NaN, 2, 10), 2)
  assert.equal(numbers.clamp(undefined, 2, 10), 2)
})

test("formatBytes: decimal units, one decimal under 100, none from 100 on", () => {
  assert.equal(numbers.formatBytes(0), "0 B")
  assert.equal(numbers.formatBytes(999), "999 B")
  assert.equal(numbers.formatBytes(1000), "1 KB")
  assert.equal(numbers.formatBytes(1500), "1.5 KB")
  assert.equal(numbers.formatBytes(99_940_000), "99.9 MB")
  assert.equal(numbers.formatBytes(255_230_000_000), "255 GB")
  assert.equal(numbers.formatBytes(2.5e12), "2.5 TB")
  assert.equal(numbers.formatBytes(-5), "0 B")
  assert.equal(numbers.formatBytes("junk"), "0 B")
})

test("formatBytes writes the number with the formatter it is given", () => {
  const comma = (value, decimals) => Number(value).toFixed(decimals ?? 0).replace(".", ",")
  assert.equal(numbers.formatBytes(1500, comma), "1,5 KB")
  assert.equal(numbers.formatBytes(12, comma), "12 B")
})

test("quote makes any value one bash word", () => {
  assert.equal(words.quote("plain"), "'plain'")
  assert.equal(words.quote("it's"), "'it'\\''s'")
  assert.equal(words.quote("$(id)"), "'$(id)'")
  assert.equal(words.quote(""), "''")
  assert.equal(words.quote(null), "''")
})

test("the menu runs a bare kaizian-shell summon in-process, and leaves anything else to bash", () => {
  const menu = loadQmlJs(new URL("../base/shell/plugins/menu/MenuModel.js", import.meta.url))
  const summon = menu.summonAction("kaizian-shell shell summon kaizian.clock '{\"tab\":1}'")
  assert.deepEqual({ ...summon }, { id: "kaizian.clock", payload: "{\"tab\":1}" })
  assert.deepEqual({ ...menu.summonAction("kaizian-shell shell summon kaizian.menu") }, { id: "kaizian.menu", payload: "{}" })
  assert.equal(menu.summonAction("kaizian-shell shell summon kaizian.menu; rm -rf ~"), null)
  assert.equal(menu.summonAction("omarchy-shell shell summon kaizian.menu"), null)
})

test("Catalog: a catalog file's strings, a lookup with its fallback, a language code", () => {
  const catalog = loadQmlJs(new URL("../base/shell/Commons/Catalog.js", import.meta.url))
  assert.deepEqual({ ...catalog.parse('{"a": "A"}') }, { a: "A" })
  for (const raw of ["", "not json", "[1]", "null", "3"]) assert.deepEqual({ ...catalog.parse(raw) }, {})
  const strings = { a: "A", empty: "", plural: { one: "one file", other: "%1 files" } }
  assert.equal(catalog.lookup(strings, "a"), "A")
  assert.equal(catalog.lookup(strings, "plural"), "%1 files")
  assert.equal(catalog.lookup(strings, "empty", "Fallback"), "Fallback")
  assert.equal(catalog.lookup(strings, "missing"), "missing")
  assert.equal(catalog.languageCode(" da\n"), "da")
  assert.equal(catalog.languageCode("pt-BR"), "pt-BR")
  assert.equal(catalog.languageCode("../etc"), "en")
})

test("AudioNodesModel: stream rules the audio panel, media service and Bluetooth share", () => {
  const audio = loadQmlJs(new URL("../base/shell/Commons/AudioNodesModel.js", import.meta.url), { module: undefined })
  const ready = { ready: true, isStream: true, type: "Stream/Output/Audio", properties: { "application.name": "Firefox", "node.name": "firefox" } }
  assert.deepEqual({ ...audio.nodeProps(ready) }, ready.properties)
  assert.deepEqual({ ...audio.nodeProps({ ...ready, ready: false }) }, {})
  assert.equal(audio.isPlaybackStream(ready), true)
  assert.equal(audio.isPlaybackStream({ isStream: true, type: "Stream/Input/Audio" }), false)
  assert.equal(audio.isPlaybackStream({ isStream: false, isSink: true }), false)
  assert.equal(audio.rawStreamLabel(ready), "Firefox")
  assert.equal(audio.rawStreamLabel({ ready: false, description: "Speakers", name: "alsa" }), "Speakers")
  assert.equal(audio.isProxyPlayer({ dbusName: "org.mpris.MediaPlayer2.playerctld" }), true)
  assert.equal(audio.isProxyPlayer({ dbusName: "org.mpris.MediaPlayer2.spotify", desktopEntry: "spotify" }), false)
})
