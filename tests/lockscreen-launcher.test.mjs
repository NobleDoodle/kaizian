// apps/lockscreen/kaizian-lockscreen: the Lockscreen Settings application's launcher, with
// kaizian-shell, qs, hyprctl and kaizian-window stubbed (they write what they were
// asked into a log).
//   node --test tests/lockscreen-launcher.test.mjs
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"

const launcher = fileURLToPath(new URL("../apps/lockscreen/kaizian-lockscreen", import.meta.url))

function sandbox() {
  const root = mkdtempSync(join(tmpdir(), "kz-lockscreen-"))
  const bin = join(root, "bin")
  const log = join(root, "log")
  mkdirSync(bin)
  writeFileSync(log, "")
  const stub = (name, body) => {
    writeFileSync(join(bin, name), `#!/bin/bash\n${body}\n`)
    chmodSync(join(bin, name), 0o755)
  }
  stub("kaizian-shell", `echo "kaizian-shell $*" >> "${log}"; [[ -n \${STUB_SHELL_REPLY:-} ]] && echo "$STUB_SHELL_REPLY"; exit 0`)
  stub("qs", `echo "qs $* plugin=$KAIZIAN_LOCKSCREEN_PLUGIN" >> "${log}"`)
  stub("hyprctl", `if [[ $1 == -j && $2 == clients ]]; then echo "\${STUB_CLIENTS:-[]}"; else echo "hyprctl $*" >> "${log}"; fi`)
  stub("kaizian-window", `echo "kaizian-window $*" >> "${log}"`)
  const home = join(root, "home")
  const system = join(root, "kaizian")
  mkdirSync(join(system, "plugins", "org.kaizian.lockscreen"), { recursive: true })
  writeFileSync(join(system, "plugins", "org.kaizian.lockscreen", "ExplorerApp.qml"), "Item {}\n")
  mkdirSync(home)
  return {
    root, home, system, log,
    run(args, env = {}) {
      const result = spawnSync("bash", [launcher, ...args], {
        encoding: "utf8",
        env: {
          PATH: `${bin}:/usr/bin:/bin`, HOME: home, XDG_CONFIG_HOME: join(home, ".config"),
          KAIZIAN_PATH: system, KAIZIAN_LOCKSCREEN_DIR: "/app/lockscreen", ...env
        }
      })
      return { ...result, log: readFileSync(log, "utf8").trim().split("\n").filter(Boolean) }
    },
    done() { rmSync(root, { recursive: true, force: true }) }
  }
}

test("opens through the shell's lock screen, on the page asked for", () => {
  const box = sandbox()
  try {
    const cases = [
      [[], "kaizian-shell lock exploreFull"],
      [["boot"], "kaizian-shell lock exploreTab boot"],
      [["settings"], "kaizian-shell lock exploreTab settings"],
      [["designer"], "kaizian-shell lock openDesigner"]
    ]
    for (const [args, expected] of cases) {
      writeFileSync(box.log, "")
      const result = box.run(args, { STUB_SHELL_REPLY: "ok" })
      assert.equal(result.status, 0, result.stderr)
      assert.deepEqual(result.log, [expected], args.join(" "))
    }
  } finally { box.done() }
})

test("refuses a page it does not know, and explains itself", () => {
  const box = sandbox()
  try {
    const bad = box.run(["../../etc"])
    assert.equal(bad.status, 2)
    assert.match(bad.stderr, /no page/)
    assert.deepEqual(bad.log, [])
    const help = box.run(["--help"])
    assert.equal(help.status, 0)
    assert.match(help.stdout, /Usage: kaizian-lockscreen \[page\]/)
  } finally { box.done() }
})

test("with no lock screen answering, starts the window itself so it can say so", () => {
  const box = sandbox()
  try {
    const result = box.run([])
    assert.equal(result.status, 0)
    assert.deepEqual(result.log, ["kaizian-shell lock exploreFull",
      `qs -n -p /app/lockscreen plugin=${box.system}/plugins/org.kaizian.lockscreen`])
    // A copy of the plugin in the account comes first, as the shell loads it first.
    const copy = join(box.home, ".config", "kaizian", "plugins", "org.kaizian.lockscreen")
    mkdirSync(copy, { recursive: true })
    writeFileSync(join(copy, "ExplorerApp.qml"), "Item {}\n")
    writeFileSync(box.log, "")
    assert.deepEqual(box.run([]).log.slice(1), [`qs -n -p /app/lockscreen plugin=${copy}`])
  } finally { box.done() }
})

test("--start runs one window on the plugin folder the shell names, and nothing else", () => {
  const box = sandbox()
  try {
    const plugin = join(box.system, "plugins", "org.kaizian.lockscreen")
    const ok = box.run(["--start", plugin])
    assert.equal(ok.status, 0)
    assert.deepEqual(ok.log, [`qs -n -p /app/lockscreen plugin=${plugin}`])
    writeFileSync(box.log, "")
    for (const bad of [[], [box.root], ["/nonexistent"]]) {
      const refused = box.run(["--start", ...bad])
      assert.equal(refused.status, 2, bad.join(" "))
      assert.deepEqual(refused.log, [])
    }
  } finally { box.done() }
})

test("--focus brings the window forward, and back from the dock when it is minimized", () => {
  const box = sandbox()
  try {
    const client = workspace => JSON.stringify([
      { class: "firefox", address: "0x1", workspace: { id: 1, name: "1" } },
      { class: "kaizian-lockscreen", address: "0xabc", workspace }
    ])
    const shown = box.run(["--focus"], { STUB_CLIENTS: client({ id: 2, name: "2" }) })
    assert.equal(shown.status, 0)
    assert.equal(shown.log.length, 1)
    assert.match(shown.log[0], /^hyprctl --batch dispatch hl\.dsp\.focus\(\{ window = "address:0xabc" \}\); dispatch hl\.dsp\.window\.alter_zorder/)
    writeFileSync(box.log, "")
    const minimized = box.run(["--focus"], { STUB_CLIENTS: client({ id: -98, name: "special:minimized" }) })
    assert.deepEqual(minimized.log, ["kaizian-window restore 0xabc"])
    writeFileSync(box.log, "")
    const none = box.run(["--focus"], { STUB_CLIENTS: "[]" })
    assert.equal(none.status, 0)
    assert.deepEqual(none.log, [])
  } finally { box.done() }
})
