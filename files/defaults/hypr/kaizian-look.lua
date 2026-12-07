-- Kaizian's window spacing and corners (loaded from hyprland.lua after Kaizian's defaults).
hl.config({
  general = {
    gaps_in = 3,
    gaps_out = 6,
    border_size = 2,
  },
  decoration = {
    rounding = 12,
    rounding_power = 2,
  },
})

-- Settings (kaizian-settings) is a Quickshell window titled "Settings": floated and
-- centered like Omarchy's own utility windows. Everything else about it is yours.
o.window({ class = "^org\\.quickshell$", title = "^Settings$" }, { float = true, center = true, size = { 1200, 820 } })
