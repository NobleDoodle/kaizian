-- Window zones for floating windows (kaizian-zones): Super + the arrow keys snap the active
-- floating window into the halves and quarters of the usable screen, maximize it and bring it
-- back to its own size; Super + Shift + Left / Right carry it to the next monitor in its zone.
--
-- The same keys are Hyprland's focus and swap dispatchers for a tiled window, bound in
-- bindings/tiling.lua, and keep that meaning: each key is rebound here to a function that
-- looks at the active window first. A tiled or fullscreen window gets the tiling dispatcher,
-- with no process spawned; a floating one runs kaizian-zones, which reads the usable area
-- from hyprctl (the reserved insets Hyprland 0.55's Lua monitor has no field for).
--
-- Loaded by default/hypr/kaizian.lua after the tiling bindings, and only when the defaults are
-- on; a personal bindings.lua loads later still, so hl.unbind("SUPER + LEFT") there removes
-- the zone key as it removed the focus key.

require("default.hypr.helpers")

local M = {}

local function floating_target()
  local window = hl.get_active_window()
  if not window or not window.floating or (window.fullscreen or 0) ~= 0 then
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
  bind_zone("SUPER + LEFT", "Focus left, or snap a floating window left", "kaizian-zones left", hl.dsp.focus({ direction = "l" }))
  bind_zone("SUPER + RIGHT", "Focus right, or snap a floating window right", "kaizian-zones right", hl.dsp.focus({ direction = "r" }))
  bind_zone("SUPER + UP", "Focus up, or maximize a floating window", "kaizian-zones up", hl.dsp.focus({ direction = "u" }))
  bind_zone("SUPER + DOWN", "Focus down, or restore then minimize a floating window", "kaizian-zones down", hl.dsp.focus({ direction = "d" }))
  bind_zone("SUPER + SHIFT + LEFT", "Swap window left, or move a floating window to the left monitor", "kaizian-zones monitor l", hl.dsp.window.swap({ direction = "l" }))
  bind_zone("SUPER + SHIFT + RIGHT", "Swap window right, or move a floating window to the right monitor", "kaizian-zones monitor r", hl.dsp.window.swap({ direction = "r" }))
end

M.bind()

return M
