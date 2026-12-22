import assert from "node:assert/strict"
import { execFileSync, spawnSync } from "node:child_process"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import { fileURLToPath } from "node:url"

// Workspaces' keys live in Kaizian's default bindings (base/default/hypr/bindings/workspaces.lua
// and gestures.lua). Each case loads the real file under Lua with a stand-in for Hyprland's `hl`
// that records what it is asked to do, presses keys, and runs the timers it set.
const bindingsFile = fileURLToPath(new URL("../../../base/default/hypr/bindings/workspaces.lua", import.meta.url))
const gesturesFile = fileURLToPath(new URL("../../../base/default/hypr/gestures.lua", import.meta.url))
const aiOffFile = fileURLToPath(new URL("../../../files/defaults/ai-off.lua", import.meta.url))
const lua = ["lua5.4", "lua"].find((name) => spawnSync(name, ["-v"]).status === 0)

const stub = `
log = {}
local function note(text) log[#log + 1] = text end
local binds, submaps, timers, gestures = {}, {}, {}, {}
local defining, current = nil, ""
down = { Alt_L = true }
local function dsp(path)
  return setmetatable({}, {
    __index = function(_, key) return dsp(path .. "." .. key) end,
    __call = function(_, arg)
      if path == "submap" then return function() current = arg == "reset" and "" or arg end end
      local text = path
      if type(arg) == "table" then
        for k, v in pairs(arg) do text = text .. " " .. k .. "=" .. tostring(v) end
      elseif arg ~= nil then text = text .. " " .. tostring(arg) end
      return function() note("dispatch " .. text) end
    end,
  })
end
hl = {
  dsp = dsp(""),
  bind = function(keys, fn, opts)
    local where = defining or ""
    binds[where] = binds[where] or {}
    binds[where][keys] = binds[where][keys] or {}
    table.insert(binds[where][keys], { fn = fn, opts = opts or {} })
    if where == "" then note("bind " .. keys .. " = " .. tostring((opts or {}).description)) end
  end,
  define_submap = function(name, body) defining = name; body(); defining = nil end,
  dispatch = function(action) action() end,
  exec_cmd = function(cmd) note("exec " .. cmd) end,
  timer = function(fn) timers[#timers + 1] = fn end,
  get_current_submap = function() return current end,
  is_key_down = function(key) return down[key] == true end,
  gesture = function(g) gestures[g.direction .. g.fingers] = g.action end,
}
hl.dsp = setmetatable({ submap = dsp("submap") }, { __index = function(_, key) return dsp(key) end })
o = { bind = function(keys, description, dispatcher, options)
  local opts = options or {}
  opts.description = description
  if type(dispatcher) == "string" then
    local cmd = dispatcher
    dispatcher = function() hl.exec_cmd(cmd) end
  end
  hl.bind(keys, dispatcher, opts)
end }
function press(keys)
  local list = (binds[current] or {})[keys]
  if not list and current ~= "" then return note("unbound " .. keys) end
  for _, b in ipairs(list or {}) do b.fn() end
end
function run_timers()
  for _ = 1, 50 do
    if #timers == 0 then return end
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
  end
end
function swipe(direction) gestures[direction .. 3]() end
function submap() return current end
`

function run(steps, files = [bindingsFile]) {
  const script = stub
    + files.map((file) => `dofile(${JSON.stringify(file)})\n`).join("")
    + steps
    + `\nfor _, line in ipairs(log) do print(line) end\nprint("submap=" .. submap())\n`
  return execFileSync(lua, ["-"], { input: script, encoding: "utf8" }).trim().split("\n")
}

const ipc = "exec kaizian-shell -q shell call kaizian.msn-ctrl "
const after = (lines, marker) => lines.slice(lines.indexOf(marker) + 1)

test("Settings sees the keys: Control+Up/Down and Alt+Tab are global binds with descriptions", { skip: !lua }, () => {
  const lines = run("")
  for (const bind of ["bind CTRL + UP = Open Workspaces", "bind CTRL + DOWN = Close Workspaces",
    "bind ALT + TAB = Switch windows", "bind ALT + SHIFT + TAB = Switch windows backwards"])
    assert.ok(lines.includes(bind), bind)
})

test("Control+Up and Control+Down open and close the overview", { skip: !lua }, () => {
  const lines = run('log = {}\npress("CTRL + UP")\npress("CTRL + DOWN")')
  assert.deepEqual(lines, [
    "exec kaizian-shell -q shell summon kaizian.msn-ctrl {}",
    "exec kaizian-shell -q shell hide kaizian.msn-ctrl",
    "submap="
  ])
})

test("without Workspaces, Alt+Tab cycles and raises, and backwards lowers and cycles back", { skip: !lua }, () => {
  const lines = run('log = {}\npress("ALT + TAB")\npress("ALT + SHIFT + TAB")')
  assert.deepEqual(lines, [
    "dispatch window.cycle_next",
    "dispatch window.bring_to_top",
    "dispatch window.alter_zorder mode=bottom",
    "dispatch window.cycle_next next=false",
    "submap="
  ])
})

test("with Workspaces: Alt+Tab opens the switcher, Tabs coalesce, Alt's release commits", { skip: !lua }, () => {
  const lines = run([
    "_G.kaizian_workspaces_ready = true",
    'log = {}',
    'press("ALT + TAB")',
    'print("in=" .. submap())',
    'press("ALT + TAB")', 'press("ALT + TAB")', 'press("ALT + SHIFT + TAB")', 'press("ALT + TAB")',
    "run_timers()",
    'note("--")',
    "down.Alt_L = false",
    "run_timers()"
  ].join("\n"))
  assert.ok(lines.includes("in=kaizian-workspaces-alt-tab"))
  const log = lines.filter((l) => !l.startsWith("in="))
  assert.equal(log[0], ipc + "advance 1")
  assert.equal(log[1], ipc + "advance 2")
  assert.deepEqual(after(log, "--"), [ipc + "commit 0", "submap="])
})

test("Alt's release bind settles once even when the poll also sees it", { skip: !lua }, () => {
  const lines = run([
    "_G.kaizian_workspaces_ready = true",
    'press("ALT + TAB")',
    'log = {}',
    "down.Alt_L = false",
    'press("Alt_L")',
    "run_timers()"
  ].join("\n"))
  assert.deepEqual(lines, [ipc + "commit 0", "submap="])
})

test("Escape cancels; Enter commits; the arrows move by card and by row", { skip: !lua }, () => {
  const cancel = run([
    "_G.kaizian_workspaces_ready = true",
    'press("ALT + TAB")', "log = {}", 'press("ESCAPE")', "run_timers()"
  ].join("\n"))
  assert.deepEqual(cancel, [ipc + "cancel ignored", "submap="])
  const moves = run([
    "_G.kaizian_workspaces_ready = true",
    'press("ALT + TAB")', "log = {}",
    'press("RIGHT")', 'press("RIGHT")', 'press("DOWN")', 'press("LEFT")', 'press("UP")', 'press("RETURN")',
    "run_timers()"
  ].join("\n"))
  assert.deepEqual(moves, [
    ipc + "advance 2", ipc + "move 1", ipc + "advance -1", ipc + "move -1", ipc + "commit 0", "submap="
  ])
})

test("the switcher is gone when Workspaces stops mid-switch: nothing is sent and the submap resets", { skip: !lua }, () => {
  const lines = run([
    "_G.kaizian_workspaces_ready = true",
    'press("ALT + TAB")', "log = {}",
    "_G.kaizian_workspaces_ready = nil",
    'press("ALT + TAB")', 'press("RETURN")', "run_timers()"
  ].join("\n"))
  assert.deepEqual(lines, ["submap="])
})

test("loading the file again (a config reload) leaves the switcher's submap", { skip: !lua }, () => {
  const lines = run([
    "_G.kaizian_workspaces_ready = true",
    'press("ALT + TAB")', "log = {}",
    `dofile(${JSON.stringify(bindingsFile)})`,
    "log = {}"
  ].join("\n"))
  assert.deepEqual(lines, ["submap="])
})

test("the three-finger swipes: Workspaces when it runs, else the AI console and the menu", { skip: !lua }, () => {
  const off = run('log = {}\nswipe("up")\nswipe("down")', [gesturesFile])
  assert.deepEqual(off, ["dispatch workspace.toggle_special qconsole", "dispatch global kaizian:menu.root", "submap="])
  const on = run('_G.kaizian_workspaces_ready = true\nlog = {}\nswipe("up")\nswipe("down")', [gesturesFile])
  assert.deepEqual(on, [
    "exec kaizian-shell -q shell summon kaizian.msn-ctrl {}",
    ipc + "activateDisplayed ignored",
    "submap="
  ])
})

test("AI off keeps the swipe up for Workspaces and drops only the AI console", { skip: !lua }, () => {
  const steps = 'o.dictation_installed = function() return false end\nhl.unbind = function() end\n'
  const off = run(steps + `dofile(${JSON.stringify(aiOffFile)})\nlog = {}\nswipe("up")`, [gesturesFile])
  assert.deepEqual(off, ["submap="])
  const on = run(steps + `dofile(${JSON.stringify(aiOffFile)})\n_G.kaizian_workspaces_ready = true\nlog = {}\nswipe("up")`, [gesturesFile])
  assert.deepEqual(on, ["exec kaizian-shell -q shell summon kaizian.msn-ctrl {}", "submap="])
  assert.doesNotMatch(readFileSync(aiOffFile, "utf8"), /action = "unset"/)
})
