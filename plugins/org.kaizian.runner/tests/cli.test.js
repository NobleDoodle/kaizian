// bin/kaizian-runner: the launcher's commands only. Kaizian sets the runner's keys
// (kaizian menu keys, ~/.config/hypr/kaizian-runner.lua) and installs the plugin.
const test = require("node:test")
const assert = require("node:assert/strict")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

const cli = path.join(__dirname, "../bin/kaizian-runner")
// HOME and every XDG folder point into a scratch folder: nothing reaches the real home.
const scratch = require("node:fs").mkdtempSync(path.join(require("node:os").tmpdir(), "kz-plugins-a."))
test.after(() => require("node:fs").rmSync(scratch, { recursive: true, force: true }))
const env = { PATH: "/usr/bin:/bin", HOME: scratch, XDG_CONFIG_HOME: scratch + "/.config", XDG_DATA_HOME: scratch + "/.local/share",
  XDG_STATE_HOME: scratch + "/.local/state", XDG_CACHE_HOME: scratch + "/.cache", XDG_RUNTIME_DIR: scratch }
const run = (...args) => spawnSync(cli, args, { encoding: "utf8", env })

test("--help lists the launcher's commands", () => {
  const help = run("--help")
  assert.equal(help.status, 0)
  for (const command of ["toggle", "show | hide", "run <commandId>", "doctor"]) assert.match(help.stdout, new RegExp(command.replace(/[|<>]/g, "\\$&")))
  for (const gone of ["install", "setup", "build-search", "reload", "dev", "call"]) {
    assert.doesNotMatch(help.stdout, new RegExp(`^  ${gone}\\b`, "m"), gone)
  }
})

test("the standalone setup and debug commands are gone", () => {
  for (const args of [["install"], ["uninstall", "--yes"], ["setup", "hyprland", "--yes"], ["dev"], ["reload"], ["build-search"], ["call", "system.info"]]) {
    const result = run(...args)
    assert.equal(result.status, 1, args.join(" "))
    assert.match(result.stderr, /Usage: kaizian-runner/)
  }
})

test("the IPC target offers the launcher's functions, not a backend debug call", () => {
  const source = require("node:fs").readFileSync(path.join(__dirname, "../Launcher.qml"), "utf8")
  const ipc = source.slice(source.indexOf("IpcHandler {"))
  const names = [...ipc.matchAll(/^    function (\w+)\(/gm)].map(m => m[1])
  assert.deepEqual(names, ["toggle", "show", "hide", "isOpen", "ping", "run"])
})
