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
end

M.bind()

return M
