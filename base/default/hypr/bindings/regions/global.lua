-- Hotkeys for apps whose services depend on the region, everywhere without a
-- region file of its own (docs/regions.md). No web apps: a fresh install has
-- none, and their hotkeys went with them (bind your own in ~/.config/hypr/bindings.lua).
o.bind("SUPER + SHIFT + G", "Signal", { kaizian = "signal" })
