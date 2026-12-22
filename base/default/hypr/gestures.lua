-- Touchpad gestures. See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Gestures/
--
-- Hyprland rejects a second gesture on the same fingers and direction, so
-- overriding one of these means unsetting it first:
--   hl.gesture({ fingers = 3, direction = "up", action = "unset" })
-- Or turn them all off with kaizian_default_gestures = false in hyprland.lua.

-- Swipe through workspaces, empty ones included: the switch happens when the swipe
-- ends, and the workspace slides in. Settings > Pointer > Touchpad > Reverse workspace
-- swipe turns the left/right swipes around (in the managed kaizian-settings.lua).
hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r-1" })) end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" })) end })

-- Push up for Workspaces' overview, and pull down to go to the space it shows. Without
-- Workspaces (it sets kaizian_workspaces_ready while it runs), push up for the AI console,
-- unless AI is off (ai-off.lua), and pull down for the Kaizian menu.
_G.kaizian_ai_console_swipe = true
hl.gesture({ fingers = 3, direction = "up", action = function()
  if _G.kaizian_workspaces_ready == true then
    hl.exec_cmd("kaizian-shell -q shell summon kaizian.msn-ctrl {}")
  elseif _G.kaizian_ai_console_swipe then
    hl.dispatch(hl.dsp.workspace.toggle_special("qconsole"))
  end
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
  if _G.kaizian_workspaces_ready == true then
    hl.exec_cmd("kaizian-shell -q shell call kaizian.msn-ctrl activateDisplayed ignored")
  else
    hl.dispatch(hl.dsp.global("kaizian:menu.root"))
  end
end })

-- Four fingers take the active window along to the neighbouring workspace.
hl.gesture({ fingers = 4, direction = "left", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end })
hl.gesture({ fingers = 4, direction = "right", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end })
hl.gesture({ fingers = 4, direction = "down", action = "fullscreen" })
