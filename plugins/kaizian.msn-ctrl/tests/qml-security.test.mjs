import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"
import { loadQmlJs } from "../../../tests/lib/qml-js.mjs"

const qml = readFileSync(new URL("../WindowSwitcher.qml", import.meta.url), "utf8")
const overviewQml = readFileSync(new URL("../Overview.qml", import.meta.url), "utf8")
const switcherSource = readFileSync(new URL("../SwitcherModel.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/m, "")
const switcherModel = {}
vm.createContext(switcherModel)
vm.runInContext(switcherSource, switcherModel, { filename: "SwitcherModel.js" })
// The shell's Hypr helpers, which the QML passes to SwitcherModel.
const hypr = loadQmlJs(new URL("../../../base/shell/Commons/Hypr.js", import.meta.url))

test("client-derived labels are always rendered as plain text", () => {
  const plainTextBindings = qml.match(/textFormat:\s*Text\.PlainText/g) || []
  assert.ok(plainTextBindings.length >= 3, "expected every dynamic label and error label to be PlainText")
  assert.match(qml,
    /text:\s*String\(windowCard\.modelData\.displayTitle[\s\S]{0,120}?textFormat:\s*Text\.PlainText/)
  assert.match(qml,
    /text:\s*String\(windowCard\.modelData\.appName[\s\S]{0,200}?textFormat:\s*Text\.PlainText/)
  assert.match(qml, /text:\s*root\.modelError\s*\n\s*textFormat:\s*Text\.PlainText/)
  assert.doesNotMatch(qml, /textFormat:\s*Text\.(?:AutoText|RichText|StyledText|MarkdownText)/)
})

test("The overview renders workspace and client labels as plain text", () => {
  assert.match(overviewQml,
    /text:\s*workspaceChip\.displayName\s*\n\s*textFormat:\s*Text\.PlainText/)
  assert.match(overviewQml,
    /text:\s*String\(windowCell\.modelData\.appName[\s\S]{0,100}?textFormat:\s*Text\.PlainText/)
  assert.match(overviewQml,
    /text:\s*WindowModel\.shortenedTitle\(String\([\s\S]{0,160}?windowCell\.modelData\.title[\s\S]{0,40}?textFormat:\s*Text\.PlainText/)
})

test("window discovery uses the bounded native Hyprland model", () => {
  assert.match(qml, /SwitcherModel\.switchableClients\(Hypr, Hyprland\.toplevels/)
  assert.match(qml, /SwitcherModel\.MAX_CLIENTS/)
  assert.doesNotMatch(qml, /hyprctl["']?\s*,\s*["']-j["']\s*,\s*["']clients/)
  assert.doesNotMatch(qml, /StdioCollector/)
})

test("commit revalidates and focuses stable identity", () => {
  assert.match(qml, /findSwitchableByStableId\(Hypr, Hyprland\.toplevels/)
  // The stable id finds the window again; its address, checked to be hex, names it to
  // Hyprland (0.55 has no stable-id selector). Nothing else is spliced into the Lua.
  assert.match(qml, /var selectedAddress = Hypr\.hexAddress\(live\)\s*if \(!selectedAddress\) return/)
  assert.equal((qml.match(/window = "address:' \+ selectedAddress/g) || []).length, 1)
  assert.equal((qml.match(/window = "address:'\s*\+ selectedAddress/g) || []).length, 2)
  assert.doesNotMatch(qml, /stableid:/)
})

test("a minimized window is restored by kaizian-window, from a validated address", () => {
  assert.match(qml,
    /if \(Hypr\.isMinimized\(live\)\) \{\s*let minimizedAddress = Hypr\.hexAddress\(live\)\s*if \(!minimizedAddress\) return\s*Quickshell\.execDetached\(\{\s*command: Util\.trustedArgv\(\["kaizian-window", "restore", minimizedAddress\]\)/)
  assert.equal(hypr.hexAddress({ address: "561e3ABFF1a0" }), "0x561e3abff1a0")
  assert.equal(hypr.hexAddress({ address: "0x1f" }), "0x1f")
  assert.equal(hypr.hexAddress({ address: "1f; rm -rf" }), "")
  assert.equal(hypr.hexAddress({}), "")
})

test("class fallback icons pass through the strict model sanitizer", () => {
  assert.match(qml, /SwitcherModel\.safeIconName\(fallbackClass\)/)
})

test("every card exposes an accessible button action", () => {
  assert.equal((qml.match(/Accessible\.role:\s*Accessible\.Button/g) || []).length, 1)
  assert.equal((qml.match(/Accessible\.onPressAction/g) || []).length, 1)
})

test("The overview's client-metadata fallback icons are sanitized before resolution", () => {
  assert.match(overviewQml,
    /var iconName = entry \? String\(entry\.icon \|\| ""\)\s*\n\s*: SwitcherModel\.safeIconName\(metadata\.initialClass \|\| metadata\.class\)/)
  assert.match(overviewQml, /root\.resolveIcon\(iconName\)/)
  assert.match(overviewQml, /library\.iconSource\(iconName\)/)
  assert.doesNotMatch(overviewQml,
    /(?:iconSource|iconPath)\(String\(metadata\.(?:initialClass|class)/)
  assert.doesNotMatch(overviewQml, /safeIconName\(entry\.icon/)

  const fallbackFor = metadata =>
    switcherModel.safeIconName(metadata.initialClass || metadata.class)
  assert.equal(fallbackFor({ initialClass: "file:///tmp/bomb.svg" }),
    "application-x-executable")
  assert.equal(fallbackFor({ initialClass: "/tmp/bomb.svg" }),
    "application-x-executable")
  assert.equal(fallbackFor({ initialClass: "https://example.test/icon" }),
    "application-x-executable")
  assert.equal(fallbackFor({ initialClass: "image://provider/payload" }),
    "application-x-executable")
  assert.equal(fallbackFor({ initialClass: "", class: "org.example.Chromium" }),
    "org.example.Chromium")
  assert.equal(fallbackFor({}), "application-x-executable")
})

test("every launched command resolves through a pinned, root-owned PATH", () => {
  for (const file of ["Service.qml", "Overview.qml", "WindowSwitcher.qml"]) {
    const source = readFileSync(new URL(`../${file}`, import.meta.url), "utf8")
    // Process.environment never reaches the command on Qt 6.8 (Debian 13):
    // the PATH goes through env instead.
    assert.doesNotMatch(source, /\benvironment:/, `${file} sets an environment Qt 6.8 drops`)
    for (const assignment of source.match(/\bcommand\s*[:=]\s*(?:\[|root\.|Util\.)\S*/g) || [])
      assert.match(assignment, /command\s*[:=]\s*Util\.trustedArgv\(/, `${file}: ${assignment}`)
    assert.doesNotMatch(source, /execDetached\(\[/, `${file} launches without a pinned PATH`)
    const detached = source.match(/execDetached\(\{[\s\S]*?\n\s*\}\)/g) || []
    for (const call of detached)
      assert.match(call, /command: Util\.trustedArgv\(\[/, file)
  }
  // The shell's Util.trustedArgv pins that PATH.
  const util = readFileSync(new URL("../../../base/shell/Commons/Util.qml", import.meta.url), "utf8")
  assert.match(util, /function trustedArgv\(argv\) \{\s*return \["\/usr\/bin\/env", "-u", "MALLOC_CONF", "PATH=\/usr\/local\/bin:\/usr\/bin:\/bin"\]\.concat\(argv\)/)
})

test("the bar focuses spaces in process, from a bounded workspace number", () => {
  const bar = readFileSync(new URL("../BarWidget.qml", import.meta.url), "utf8")
  assert.doesNotMatch(bar, /bar\.run\(/)
  assert.match(bar, /var workspace = Math\.floor\(Number\(id\)\)\s*\n\s*if \(!WindowModel\.isSpaceId\(workspace\)\) return\s*\n[\s\S]*?if \(\/\^\[A-Za-z0-9_\.:-\]\{1,64\}\$\/\.test\(name\)\)\s*\n\s*Hyprland\.dispatch\('hl\.dsp\.focus\(\{ monitor = "' \+ name \+ '" \}\)'\)\s*\n\s*Hyprland\.dispatch\('hl\.dsp\.focus\(\{ workspace = "' \+ workspace \+ '" \}\)'\)/)
})

test("only a hex window address is spliced into workspace Lua", () => {
  assert.match(overviewQml, /if \(!\/\^\[0-9A-Fa-f\]\{1,16\}\$\/\.test\(address\)\) address = ""/)
})

test("a commit that arrives before the switcher opens is applied when it does", () => {
  // `advance` and `commit` are separate IPC calls; on a quick tap the commit can win.
  assert.match(qml, /function commit\(argument\) \{\s*if \(!root\.opened\) \{\s*root\.earlyCommitAt = Date\.now\(\)\s*return\s*\}/)
  assert.match(qml,
    /root\.commitWhenReady = root\.earlyCommitAt > 0\s*&& Date\.now\(\) - root\.earlyCommitAt < root\.earlyCommitWindowMs\s*root\.earlyCommitAt = 0/)
  assert.match(qml, /readonly property int earlyCommitWindowMs: 400/)
})
