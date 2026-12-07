-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   kaizian menu keybindings --print

-- To disable every Kaizian default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding by unbinding it first, then binding the key again.
-- This example changes SUPER+SPACE from the launcher to the Kaizian root menu.
-- hl.unbind("SUPER + SPACE")
-- o.bind("SUPER + SPACE", "Kaizian menu", "kaizian-menu toggle root")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- >>> Kaizian's default bindings >>>
-- Close the active window with SUPER + Q (Kaizian's default already binds it), not SUPER + W.
hl.unbind("SUPER + W")

-- Move the active window relative to its current workspace.
o.bind("SUPER + BRACKETLEFT", "Move window to previous workspace", hl.dsp.window.move({ workspace = "-1" }))
o.bind("SUPER + BRACKETRIGHT", "Move window to next workspace", hl.dsp.window.move({ workspace = "+1" }))

-- Open the Claude Chat web app instead of ChatGPT on SUPER + SHIFT + A.
-- Deliberately no `focus = true`: every press opens a fresh window on /new
-- rather than returning to an already-open chat. The URL matches
-- ~/.local/share/applications/Claude Chat.desktop so the window keeps the
-- claude-chat icon.
hl.unbind("SUPER + SHIFT + A")
o.bind("SUPER + SHIFT + A", "Claude", { webapp = "https://claude.ai/new" })
-- Toggle dictation (Voxtype, through omarchy-dictation) by pressing SUPER + CTRL (left)
-- or CTRL + ALT (right) together and letting go, in either order.
-- Kaizian runs Debian's Hyprland 0.55, whose release binds still match a two-modifier
-- chord (0.57 broke that, which is why setups on 0.57 listen to
-- input.keyboard.key instead; 0.55 has no such event). Holding SUPER + CTRL also
-- shadows kaizian-runner's tap-of-Super bind, so the chord never opens the launcher.
local function dictation_toggle() hl.exec_cmd("omarchy-dictation toggle") end
o.bind_commands[dictation_toggle] = "omarchy-dictation toggle"
hl.bind("SUPER + CTRL + Control_L", dictation_toggle, { description = "Dictation (Super+Ctrl / right Ctrl+Alt)", release = true })
hl.bind("SUPER + CTRL + Super_L", dictation_toggle, { release = true })
hl.bind("CTRL + ALT + Control_R", dictation_toggle, { release = true })
hl.bind("CTRL + ALT + Alt_R", dictation_toggle, { release = true })
-- Kaizian binds Alt + Space and Right Alt to dictation. Give both back to apps;
-- Right Alt push-to-talk would otherwise turn Right Alt + Left Arrow (the
-- browser's back shortcut) into dictation.
hl.unbind("ALT + SPACE")
hl.unbind("ALT + Alt_R")
-- The older dictation keys go through omarchy-dictation too (Voxtype).
if o.dictation_installed and o.dictation_installed() then
  o.rebind("SUPER + CTRL + X", "Toggle dictation", "omarchy-dictation toggle")
  o.bind_hold("F9", "Start dictation (push-to-talk)", "omarchy-dictation start", "Stop dictation (push-to-talk)", "omarchy-dictation stop")
end

-- <<< Kaizian's default bindings <<<

-- >>> filemanager-switch >>>
-- File manager keys follow the choice made in kaizian-chroma (Settings, f).
hl.unbind("SUPER + SHIFT + F")
o.bind("SUPER + SHIFT + F", "File manager", "hyprchroma file-manager open")
hl.unbind("SUPER + ALT + SHIFT + F")
o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)", "hyprchroma file-manager open --cwd")
-- <<< filemanager-switch <<<
