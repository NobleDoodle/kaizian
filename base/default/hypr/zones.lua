-- Window zones on floating workspaces (kaizian-zones): Super + the arrow keys snap the active
-- window into the halves and quarters of the usable screen, maximize it and bring it back to
-- its own size; Super + Shift + Left / Right carry it to the next monitor in its zone; Super + Z
-- opens the zone layouts picker (plugins/org.kaizian.zones).
--
-- Only where the workspace layout is Floating (Super + L, or Settings > System Layout). The
-- same keys are Hyprland's focus and swap dispatchers everywhere else, bound in
-- bindings/tiling.lua, and keep that meaning: each key is rebound here to a function that
-- looks at the active window first. On a tiled workspace, or for a tiled or fullscreen window,
-- it is the tiling dispatcher, with no process spawned; a floating window on a floating
-- workspace runs kaizian-zones, which reads the usable area from hyprctl (the reserved insets
-- Hyprland 0.55's Lua monitor has no field for).
--
-- Loaded by default/hypr/kaizian.lua after the tiling bindings, and only when the defaults are
-- on; a personal bindings.lua loads later still, so hl.unbind("SUPER + LEFT") there removes
-- the zone key as it removed the focus key.
--
-- Snap groups: windows snapped side by side share kaizian-zone-group-<id> (kaizian-zones). The
-- keys that resize (Super + minus and equal, with Shift, Alt and Ctrl) move such a window's
-- shared edge with its neighbors through kaizian-zones resize; for every other window they stay
-- Hyprland's resize, with no process spawned. Hyprland's own maximize and a move to another
-- workspace (minimize is one) take a window out of its group here, as kaizian-zones does for
-- what it does itself.
--
-- Settings > Windows > Zones can turn the zone keys off (kaizian-zones settings set keys false,
-- which writes "keys": false into ~/.config/kaizian/zones.json and reloads): the arrows are then
-- the tiling bindings everywhere. Super + Z stays; the Keybindings page can remove it.

require("default.hypr.helpers")
local paths = require("default.hypr.paths")

local M = {}

-- Whether the zone keys are on: kaizian-zones writes zones.json with json.dump, a key per
-- line, and leaves a setting out while it has its default (on).
function M.keys_enabled(path)
  local file = io.open(path or (paths.config_home .. "/kaizian/zones.json"), "r")
  if not file then
    return true
  end
  local text = file:read("a") or ""
  file:close()
  return not text:find('"keys"%s*:%s*false')
end

local function floating_target()
  local window = hl.get_active_window()
  if not window or not window.floating or (window.fullscreen or 0) ~= 0 then
    return nil
  end
  -- A floating dialog on a tiled workspace is not zoned: the keys move focus around it.
  local workspace = window.workspace and window.workspace.id
  if not (o.workspace_floats and workspace and o.workspace_floats(workspace)) then
    return nil
  end
  return window
end

local GROUP_TAG = "kaizian-zone-group-"

local function group_tags(window)
  local out = {}
  for _, tag in ipairs((window and window.tags) or {}) do
    local plain = tag:gsub("%*$", "")
    if plain:sub(1, #GROUP_TAG) == GROUP_TAG then
      out[#out + 1] = plain
    end
  end
  return out
end

-- A key with one meaning for a floating window and another for a tiled one. The zone command
-- is what the keybindings menu shows and runs for it.
local function bind_zone(keys, description, command, tiled)
  local function act()
    if floating_target() then
      hl.exec_cmd(command)
    else
      hl.dispatch(tiled)
    end
  end
  o.bind_commands[act] = command
  o.rebind(keys, description, act)
end

-- The resize keys of bindings/tiling.lua: a window in a snap group moves its shared edge.
M.resize_keys = {
  { "SUPER + code:20", "Expand window left", -100, 0 },
  { "SUPER + code:21", "Shrink window left", 100, 0 },
  { "SUPER + SHIFT + code:20", "Shrink window up", 0, -100 },
  { "SUPER + SHIFT + code:21", "Expand window down", 0, 100 },
  { "SUPER + ALT + code:20", "Expand window left a little", -25, 0 },
  { "SUPER + ALT + code:21", "Shrink window left a little", 25, 0 },
  { "SUPER + SHIFT + ALT + code:20", "Shrink window up a little", 0, -25 },
  { "SUPER + SHIFT + ALT + code:21", "Expand window down a little", 0, 25 },
  { "SUPER + CTRL + code:20", "Expand window left a lot", -300, 0 },
  { "SUPER + CTRL + code:21", "Shrink window left a lot", 300, 0 },
  { "SUPER + CTRL + SHIFT + code:20", "Shrink window up a lot", 0, -300 },
  { "SUPER + CTRL + SHIFT + code:21", "Expand window down a lot", 0, 300 },
}

local function bind_resize(keys, description, dx, dy)
  local command = string.format("kaizian-zones resize %d %d", dx, dy)
  local own = hl.dsp.window.resize({ x = dx, y = dy, relative = true })
  local function act()
    local window = floating_target()
    if window and #group_tags(window) > 0 then
      hl.exec_cmd(command)
    else
      hl.dispatch(own)
    end
  end
  o.bind_commands[act] = command
  o.rebind(keys, description .. "; in a snap group, its shared edge with the neighbors", act)
end

-- Out of its group: Hyprland's own maximize or fullscreen, or another workspace.
local function leave_group(window)
  for _, tag in ipairs(group_tags(window)) do
    hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = window }))
  end
end

function M.watch()
  hl.on("window.fullscreen", function(window)
    if window and (window.fullscreen or 0) ~= 0 then
      leave_group(window)
    end
  end)
  hl.on("window.move_to_workspace", function(window)
    leave_group(window)
  end)
end

function M.bind()
  if M.keys_enabled() then
    M.bind_keys()
  end
  -- The picker says so itself on a workspace that is not floating.
  o.bind("SUPER + Z", "Zone layouts for the window", "kaizian-zones pick")
end

function M.bind_keys()
  bind_zone("SUPER + LEFT", "Focus left; on a floating workspace, snap the window left", "kaizian-zones left", hl.dsp.focus({ direction = "l" }))
  bind_zone("SUPER + RIGHT", "Focus right; on a floating workspace, snap the window right", "kaizian-zones right", hl.dsp.focus({ direction = "r" }))
  bind_zone("SUPER + UP", "Focus up; on a floating workspace, maximize the window", "kaizian-zones up", hl.dsp.focus({ direction = "u" }))
  bind_zone("SUPER + DOWN", "Focus down; on a floating workspace, restore the window, then minimize it", "kaizian-zones down", hl.dsp.focus({ direction = "d" }))
  bind_zone("SUPER + SHIFT + LEFT", "Swap window left; on a floating workspace, move it to the left monitor", "kaizian-zones monitor l", hl.dsp.window.swap({ direction = "l" }))
  bind_zone("SUPER + SHIFT + RIGHT", "Swap window right; on a floating workspace, move it to the right monitor", "kaizian-zones monitor r", hl.dsp.window.swap({ direction = "r" }))
  for _, key in ipairs(M.resize_keys) do
    bind_resize(key[1], key[2], key[3], key[4])
  end
end

M.bind()
M.watch()

return M
