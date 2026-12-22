-- Dictation keys are bound only once the chosen backend's own program is
-- installed (Kaizian ships every adapter), so a selected backend that was
-- removed holds no keys for nothing. Personal bindings.lua dictation keys use
-- the same check. Alt + Space and Right Alt stay the apps': Right Alt held to
-- talk would turn Right Alt + Left (the browser's back) into dictation.
local paths = require("default.hypr.paths")

local function default_dictation()
  local file = io.open(paths.config_home .. "/kaizian/defaults/dictation", "r")
  if not file then
    return nil
  end

  local backend = file:read("*l")
  file:close()

  if backend and backend:match("^[a-z0-9][a-z0-9-]*$") then
    return backend
  end

  return nil
end

function o.dictation_installed()
  local backend = default_dictation()
  return backend ~= nil and not o.cmd_missing(backend)
end

if o.dictation_installed() then
  -- Super + Ctrl (left) or Ctrl + Alt (right), pressed together and let go, in
  -- either order. Hyprland 0.55's release binds match a two-modifier chord
  -- (from 0.57 the chord needs input.keyboard.key instead). Holding Super +
  -- Ctrl also shadows the tap of Super, so the chord never opens the menu or
  -- the runner.
  local function toggle() hl.exec_cmd("kaizian-dictation toggle") end
  o.bind_commands[toggle] = "kaizian-dictation toggle"
  hl.bind("SUPER + CTRL + Control_L", toggle, { description = "Dictation (Super+Ctrl / right Ctrl+Alt)", release = true })
  hl.bind("SUPER + CTRL + Super_L", toggle, { release = true })
  hl.bind("CTRL + ALT + Control_R", toggle, { release = true })
  hl.bind("CTRL + ALT + Alt_R", toggle, { release = true })
  -- Over the Agents panel (bindings/utilities.lua) while dictation is installed.
  o.rebind("SUPER + CTRL + X", "Toggle dictation", "kaizian-dictation toggle")
  o.bind_hold("F9", "Start dictation (push-to-talk)", "kaizian-dictation start", "Stop dictation (push-to-talk)", "kaizian-dictation stop")
end
