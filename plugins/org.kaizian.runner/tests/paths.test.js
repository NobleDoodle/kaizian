const test = require("node:test")
const assert = require("node:assert/strict")
const Paths = require("../core/Paths.js")

const envOf = (vars) => (name) => vars[name] || ""

test("defaults follow the XDG base directory spec", () => {
  const p = Paths.resolve(envOf({ HOME: "/home/u", XDG_RUNTIME_DIR: "/run/user/1000" }))
  assert.equal(p.config, "/home/u/.config/kaizian/runner")
  assert.equal(p.configFile, "/home/u/.config/kaizian/runner/config.json")
  assert.equal(p.db, "/home/u/.local/share/kaizian/runner/db")
  assert.equal(p.extensions, "/home/u/.local/share/kaizian/runner/extensions")
  assert.equal(p.cache, "/home/u/.cache/kaizian/runner")
  assert.equal(p.logs, "/home/u/.local/state/kaizian/runner/logs")
  assert.equal(p.runtime, "/run/user/1000/kaizian/runner")
  assert.equal(p.scriptCommands, "/home/u/.config/kaizian/runner/script-commands")
})

test("absolute XDG overrides win, relative ones are ignored", () => {
  const p = Paths.resolve(envOf({
    HOME: "/home/u/",
    XDG_CONFIG_HOME: "/cfg/",
    XDG_DATA_HOME: "relative/data",
    XDG_STATE_HOME: "/st"
  }))
  assert.equal(p.config, "/cfg/kaizian/runner")
  assert.equal(p.data, "/home/u/.local/share/kaizian/runner")
  assert.equal(p.state, "/st/kaizian/runner")
})

test("missing HOME is an error", () => {
  assert.throws(() => Paths.resolve(envOf({})), /HOME is not set/)
})

test("startup creates the persistent dirs and the runtime dir", () => {
  const p = Paths.resolve(envOf({ HOME: "/h", XDG_RUNTIME_DIR: "/r" }))
  assert.deepEqual(Paths.directoriesToCreate(p), [
    "/h/.config/kaizian/runner", "/h/.local/share/kaizian/runner/db", "/h/.cache/kaizian/runner",
    "/h/.local/state/kaizian/runner/logs", "/h/.local/state/kaizian/runner/backups", "/r/kaizian/runner"
  ])
})
