// ExplorerProtocol.js: the messages between the lock screen service (ExplorerLink.qml,
// in the shell) and the Lockscreen Settings application (ExplorerApp.qml), and the facade
// they carry (Service.qml explorerApiComponent).
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const here = new URL("../", import.meta.url)
const read = name => readFileSync(new URL(name, here), "utf8")
const protocol = {}
vm.createContext(protocol)
vm.runInContext(read("ExplorerProtocol.js").replace(/^\.pragma library\s*/m, ""), protocol,
  { filename: "ExplorerProtocol.js" })
const plain = value => JSON.parse(JSON.stringify(value))

// The facade as Service.qml declares it.
const service = read("Service.qml")
const facadeStart = service.indexOf("id: explorerApiComponent")
// The component ends where the next top-level member of the service begins.
const facadeEnd = service.indexOf("\n  }\n", service.indexOf("\n    QtObject {", facadeStart))
const facade = service.slice(facadeStart, facadeEnd)
const facadeProps = [...facade.matchAll(/readonly property \w+ (\w+):/g)].map(m => m[1])
const facadeFunctions = [...facade.matchAll(/^\s+function (\w+)\(/gm)].map(m => m[1])
const facadeSignals = [...facade.matchAll(/^\s+signal (\w+)\(([^)]*)\)/gm)]
  .map(m => [m[1], m[2].trim() ? m[2].split(",").length : 0])

// A stand-in for the facade object as QML hands it to JavaScript: properties,
// their notifiers, functions, signals, and what every QObject has.
function fakeFacade() {
  const signal = () => { const s = () => {}; s.connect = () => {}; s.disconnect = () => {}; return s }
  const api = { objectName: "", objectNameChanged: signal(), destroyed: signal(), deleteLater() {}, toString() { return "x" } }
  for (const name of facadeProps) { api[name] = name.length; api[name + "Changed"] = signal() }
  for (const name of facadeFunctions) api[name] = function(...args) { return { called: name, args } }
  for (const [name] of facadeSignals) api[name] = signal()
  return api
}

test("the facade is parsed from Service.qml", () => {
  assert.ok(facadeProps.length > 80, `${facadeProps.length} properties`)
  assert.ok(facadeFunctions.length > 80, `${facadeFunctions.length} functions`)
  for (const name of ["designId", "userDesigns", "appAvailable"]) assert.ok(facadeProps.includes(name), name)
  for (const name of ["setDesign", "openFullExplorer", "showSidePanel"]) assert.ok(facadeFunctions.includes(name), name)
})

test("every facade signal is either forwarded to the application or the shell's own, with its arity", () => {
  for (const [name, arity] of facadeSignals) {
    const known = protocol.FORWARDED_SIGNALS[name] ?? protocol.SHELL_SIGNALS[name]
    assert.equal(known, arity, `signal ${name}(${arity} arguments)`)
  }
  const declared = facadeSignals.map(([name]) => name).sort()
  const listed = [...Object.keys(protocol.FORWARDED_SIGNALS), ...Object.keys(protocol.SHELL_SIGNALS)].sort()
  assert.deepEqual(declared, listed)
})

test("every facade member can be mirrored: a plain name, never a keyword or the mirror's own", () => {
  for (const name of [...facadeProps, ...facadeFunctions]) assert.ok(protocol.validName(name), name)
  for (const bad of ["property", "import", "parent", "kzMirrorCall", "Upper", "a-b", "x;y", "", "destroy", "toString"])
    assert.equal(protocol.validName(bad), false, bad)
})

test("describe() sorts the facade into properties, functions and forwarded signals", () => {
  const d = plain(protocol.describe(fakeFacade()))
  assert.deepEqual(d.props.sort(), [...facadeProps].sort())
  assert.deepEqual(d.functions.sort(), [...facadeFunctions].sort())
  assert.deepEqual(d.signals, plain(protocol.FORWARDED_SIGNALS))
  for (const name of ["objectName", "destroyed", "deleteLater", "designIdChanged", "bootResnapshotRequested"]) {
    assert.ok(!d.props.includes(name) && !d.functions.includes(name), name)
  }
  assert.deepEqual(plain(protocol.describe(null)), { props: [], functions: [], signals: {} })
})

test("every service member the explorer's QML reads is on the facade, so the application has it", () => {
  const members = new Set([...facadeProps, ...facadeFunctions, ...facadeSignals.map(([name]) => name)])
  const ui = ["Explorer.qml", "SidePanel.qml", "Designer.qml", "Editor.qml", "DesignerField.qml", "ExplorerHost.qml"]
  const missing = []
  for (const file of ui) {
    const text = read(file)
    for (const m of text.matchAll(/\b(?:root|side|explorer|designer|editor|host|field)?\.?service(?:Api)?\.([a-z]\w*)/g)) {
      if (!members.has(m[1])) missing.push(`${file}: service.${m[1]}`)
    }
  }
  assert.deepEqual([...new Set(missing)], [])
})

test("the hello carries every property's value, the functions and the signals", () => {
  const api = fakeFacade()
  api.userDesigns = [{ id: "mine", name: "Mine", path: "/home/u/.config/kaizian/lock-designs/Mine.qml" }]
  api.locked = true
  api.uiScale = Infinity
  const hello = plain(protocol.helloMessage(api, protocol.describe(api), "/usr/share/kaizian/plugins/org.kaizian.lockscreen"))
  assert.equal(hello.type, "hello")
  assert.equal(hello.version, protocol.VERSION)
  assert.equal(hello.pluginDir, "/usr/share/kaizian/plugins/org.kaizian.lockscreen")
  assert.deepEqual(hello.props.userDesigns, api.userDesigns)
  assert.equal(hello.props.locked, true)
  assert.equal(hello.props.uiScale, null, "what JSON cannot carry travels as null")
  assert.ok(hello.functions.includes("setDesign"))
  assert.equal(hello.signals.bootDesignLoaded, 2)
  assert.equal(protocol.parseServerMessage(JSON.stringify(hello)).type, "hello")
  assert.equal(protocol.parseServerMessage(JSON.stringify({ ...hello, version: 99 })), null, "another version is refused")
})

test("state and signal messages carry what changed", () => {
  const api = fakeFacade()
  api.designId = "split"
  assert.deepEqual(plain(protocol.stateMessage(api, ["designId"])), { type: "state", props: { designId: "split" } })
  const message = plain(protocol.signalMessage("designCustomized", ["mine", "/p/Mine.qml"]))
  assert.deepEqual(message, { type: "signal", name: "designCustomized", args: ["mine", "/p/Mine.qml"] })
  assert.ok(protocol.parseServerMessage(JSON.stringify(message)))
  // The shell's own signals never reach the application.
  assert.equal(protocol.parseServerMessage(JSON.stringify({ type: "signal", name: "bootResnapshotRequested", args: [] })), null)
  assert.equal(protocol.parseServerMessage("not json"), null)
  assert.equal(protocol.parseServerMessage(JSON.stringify({ type: "exec", command: "rm" })), null)
})

test("calls reach the facade's functions by name and nothing else", () => {
  const api = fakeFacade()
  const d = protocol.describe(api)
  const ok = plain(protocol.callFacade(api, d, "setDesign", ["split", "all"]))
  assert.deepEqual(ok, { value: { called: "setDesign", args: ["split", "all"] } })
  for (const name of ["deleteLater", "toString", "designIdChanged", "bootResnapshotRequested", "designId", "constructor", "__proto__"]) {
    const refused = protocol.callFacade(api, d, name, [])
    assert.match(refused.error, /unknown function/, name)
  }
  api.runDoctor = () => { throw new Error("boom") }
  assert.match(protocol.callFacade(api, protocol.describe(api), "runDoctor", []).error, /boom/)
  const many = protocol.callFacade(api, d, "logEvent", Array.from({ length: 40 }, (_, i) => i))
  assert.equal(many.value.args.length, 16, "at most 16 arguments")
})

test("lines from the application are calls or nothing", () => {
  const line = JSON.stringify(protocol.callMessage(7, "toggleFavorite", ["split"]))
  assert.deepEqual(plain(protocol.parseIncoming(line)), { type: "call", id: 7, name: "toggleFavorite", args: ["split"] })
  for (const bad of ["", "{", "[]", JSON.stringify({ type: "hello" }), JSON.stringify({ type: "call", name: "x y" }),
                     JSON.stringify({ type: "call", name: "deleteLater", args: [] })])
    assert.equal(protocol.parseIncoming(bad), null, bad)
  assert.deepEqual(plain(protocol.parseIncoming(JSON.stringify({ type: "call", id: "3", name: "runDoctor" }))).args, [])
  assert.deepEqual(plain(protocol.replyMessage(7, { value: false })), { type: "reply", id: 7, value: false })
  assert.deepEqual(plain(protocol.replyMessage(8, { value: null, error: "unknown function x" })),
    { type: "reply", id: 8, value: null, error: "unknown function x" })
})

test("an open request names a tab, the designer or a design, and nothing else", () => {
  assert.deepEqual(plain(protocol.openMessage({ tab: "boot" })), { type: "open", request: { tab: "boot" } })
  assert.deepEqual(plain(protocol.openMessage({ tab: "designer" })).request, { designer: true })
  assert.deepEqual(plain(protocol.openMessage({ designer: true, select: "split" })).request, { designer: true, select: "split" })
  assert.deepEqual(plain(protocol.openMessage({ tab: "../../etc", select: "a b" })).request, {})
  assert.deepEqual(plain(protocol.openMessage(null)).request, {})
  assert.deepEqual(plain(protocol.parseServerMessage(JSON.stringify({ type: "open", request: { tab: "x", select: "poster" } }))).request,
    { select: "poster" })
})

test("the mirror is QML with the facade's members, and nothing from the socket becomes code", () => {
  const api = fakeFacade()
  const hello = plain(protocol.helloMessage(api, protocol.describe(api), "/p"))
  hello.props["evil() { }\n  Component.onCompleted: x"] = 1
  hello.functions.push("x() {} function y")
  hello.signals["bad(var a) ; import"] = 1
  hello.signals.bootResnapshotRequested = 2
  const source = protocol.mirrorSource(hello)
  assert.match(source, /^import QtQuick\nQtObject \{\n/)
  assert.match(source, /\n  property var designId\n/)
  assert.match(source, /\n  property var userDesigns\n/)
  assert.match(source, /\n  signal bootDesignLoaded\(var a0, var a1\)\n/)
  assert.match(source, /\n  signal imagePicked\(var a0\)\n/)
  assert.match(source, /\n  function setDesign\(\) \{ return kzMirror\.kzMirrorInvoke\("setDesign", Array\.prototype\.slice\.call\(arguments\)\) \}\n/)
  for (const bad of ["evil", "function y", "import\n", "bootResnapshotRequested", "Component.onCompleted"])
    assert.ok(!source.includes(bad), bad)
  // Every line is one of the shapes the mirror is made of.
  for (const line of source.trimEnd().split("\n").slice(9, -1))
    assert.match(line, /^  (property var [a-z]\w*|signal [a-z]\w*\((var a\d(, var a\d)*)?\)|function [a-z]\w*\(\) \{ return kzMirror\.kzMirrorInvoke\("[a-z]\w*", Array\.prototype\.slice\.call\(arguments\)\) \})$/, line)
  // Balanced braces: a QML object and nothing after it.
  assert.equal((source.match(/\{/g) || []).length, (source.match(/\}/g) || []).length)
})
