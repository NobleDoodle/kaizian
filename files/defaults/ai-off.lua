-- AI is off (kaizian ai off): its shortcuts and the swipe to the AI console are taken away.
-- Copied into ~/.local/state/kaizian/toggles/hypr/ while it is off; kaizian ai on removes it.
hl.unbind("SUPER + SHIFT + A")          -- Claude or ChatGPT
hl.unbind("SUPER + SHIFT + ALT + A")    -- Grok
hl.unbind("SUPER + SHIFT + CTRL + A")   -- Agent
hl.unbind("SUPER + CTRL + RETURN")      -- Herdr
hl.unbind("SUPER + CTRL + K")           -- Herdr keybindings
-- The Agents panel, unless dictation has taken the key over (Kaizian's bindings.lua).
if not (o.dictation_installed and o.dictation_installed()) then
  hl.unbind("SUPER + CTRL + X")
end
if kaizian_default_gestures ~= false then
  hl.gesture({ fingers = 3, direction = "up", action = "unset" })
end
