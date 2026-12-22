-- The keys of Workspaces (the kaizian.msn-ctrl plugin): Control+Up and Control+Down open and
-- close the overview, and Alt+Tab steps through the windows in its switcher. The plugin sets
-- _G.kaizian_workspaces_ready while it runs; without it Alt+Tab cycles windows the way
-- Hyprland does, so the keys keep working with the plugin off.

local SUBMAP = "kaizian-workspaces-alt-tab"
local IPC = "kaizian-shell -q shell call kaizian.msn-ctrl "
local COALESCE_MS = 60
local POLL_MS = 16
local MAX_POLL_TICKS = 700
local COMMIT_DELAY_MS = 40

o.bind("CTRL + UP", "Open Workspaces", "kaizian-shell -q shell summon kaizian.msn-ctrl {}")
o.bind("CTRL + DOWN", "Close Workspaces", "kaizian-shell -q shell hide kaizian.msn-ctrl")

local function ready()
  return _G.kaizian_workspaces_ready == true
end

local active = false
local pending_delta = 0
local flush_scheduled = false
local poll_ticks = 0
-- Each switch is numbered, so a timer left from an earlier one does nothing.
local generation = 0
-- Hyprland 0.56 can be asked whether a key is down; 0.55 cannot, and has only the release
-- binds below.
local can_poll = type(hl.is_key_down) == "function"

local function live()
  return active and ready()
end

local function shell_call(method, argument)
  pcall(hl.exec_cmd, IPC .. method .. " " .. argument)
end

-- Leave the switcher's submap only when it is the current one, so another submap is never reset.
local function reset_submap()
  if hl.get_current_submap() == SUBMAP then
    hl.dispatch(hl.dsp.submap("reset"))
  end
end

local function stop()
  active = false
  pending_delta = 0
  flush_scheduled = false
  poll_ticks = 0
  reset_submap()
end

-- A burst of Tab presses becomes one step forward or back, one IPC call instead of one per key.
local function flush_delta()
  flush_scheduled = false
  if not live() then
    pending_delta = 0
    return
  end
  if pending_delta == 0 then return end
  shell_call("advance", tostring(pending_delta))
  pending_delta = 0
end

local function push_advance(delta)
  if not live() then
    pending_delta = 0
    return
  end
  pending_delta = pending_delta + delta
  if not flush_scheduled then
    flush_scheduled = true
    hl.timer(flush_delta, { timeout = COALESCE_MS, type = "oneshot" })
  end
end

-- Up and Down move between the grid's rows. Tab presses still waiting go first, so the move
-- starts from the right card.
local function move_row(direction)
  if not live() then return end
  flush_delta()
  shell_call("move", tostring(direction))
end

local function settle(method, apply_pending)
  local was_live = live()
  local final_delta = apply_pending and pending_delta or 0
  stop()
  if was_live then
    local argument = apply_pending and tostring(final_delta) or "ignored"
    hl.timer(function()
      if ready() then shell_call(method, argument) end
    end, { timeout = COMMIT_DELAY_MS, type = "oneshot" })
  end
end

-- Alt's release ends the switch. Two paths see it: release binds on Alt_L and Alt_R inside the
-- submap, which fire although Alt went down before the submap was entered, and, where Hyprland
-- offers hl.is_key_down, bounded polling. A release bind fires after Tab was pressed in between
-- only with transparent set (Hyprland 0.55; without it, a release bind is for a key tapped
-- alone). Neither is a global bind, so no modifier bind of the user's is shadowed. Whichever
-- sees the release first settles the switch, and the other finds nothing left to do.
local watch_alt
watch_alt = function()
  if not live() then
    poll_ticks = 0
    return
  end
  if not hl.is_key_down("Alt_L") and not hl.is_key_down("Alt_R") then
    settle("commit", true)
    return
  end
  poll_ticks = poll_ticks + 1
  if poll_ticks >= MAX_POLL_TICKS then
    settle("commit", true)
    return
  end
  hl.timer(watch_alt, { timeout = POLL_MS, type = "oneshot" })
end

-- Without Workspaces, Alt+Tab focuses the next window and raises it. Going backwards lowers the
-- window it leaves instead of raising the one it lands on: bring_to_top moves the active window
-- to the end of the same list cycle_next walks, so a raise there ping-pongs.
local function cycle(direction)
  if direction > 0 then
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.bring_to_top())
  else
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "bottom" }))
    hl.dispatch(hl.dsp.window.cycle_next({ next = false }))
  end
end

local function begin(direction)
  if not ready() then
    cycle(direction)
    return
  end
  if active then return end
  active = true
  pending_delta = 0
  poll_ticks = 0
  generation = generation + 1
  hl.dispatch(hl.dsp.submap(SUBMAP))
  shell_call("advance", tostring(direction))
  if can_poll then
    hl.timer(watch_alt, { timeout = POLL_MS, type = "oneshot" })
  else
    -- The same longest switch the polling allows, in one timer.
    local mine = generation
    hl.timer(function()
      if live() and generation == mine then settle("commit", true) end
    end, { timeout = POLL_MS * MAX_POLL_TICKS, type = "oneshot" })
  end
end

-- A config reload leaves no switch half done.
reset_submap()

-- Inside the submap Alt is held, so the keys that move, pick and cancel ignore modifiers;
-- bound bare they would never match with Alt down.
hl.define_submap(SUBMAP, function()
  hl.bind("ALT + TAB", function() push_advance(1) end, { description = "Alt-Tab: next" })
  hl.bind("ALT + SHIFT + TAB", function() push_advance(-1) end, { description = "Alt-Tab: previous" })
  hl.bind("LEFT", function() push_advance(-1) end, { ignore_mods = true, description = "Alt-Tab: previous" })
  hl.bind("RIGHT", function() push_advance(1) end, { ignore_mods = true, description = "Alt-Tab: next" })
  hl.bind("UP", function() move_row(-1) end, { ignore_mods = true, description = "Alt-Tab: row above" })
  hl.bind("DOWN", function() move_row(1) end, { ignore_mods = true, description = "Alt-Tab: row below" })
  hl.bind("Alt_L", function() settle("commit", true) end,
    { release = true, ignore_mods = true, transparent = true, description = "Alt-Tab: release Alt" })
  hl.bind("Alt_R", function() settle("commit", true) end,
    { release = true, ignore_mods = true, transparent = true, description = "Alt-Tab: release Alt" })
  hl.bind("ESCAPE", function() settle("cancel", false) end, { ignore_mods = true, description = "Alt-Tab: cancel" })
  hl.bind("RETURN", function() settle("commit", true) end, { ignore_mods = true, description = "Alt-Tab: select" })
end)

o.bind("ALT + TAB", "Switch windows", function() begin(1) end)
o.bind("ALT + SHIFT + TAB", "Switch windows backwards", function() begin(-1) end)
