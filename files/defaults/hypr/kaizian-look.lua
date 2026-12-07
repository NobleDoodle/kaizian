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

-- The Settings window, blurred behind like the shell's panels.
hl.layer_rule({ match = { namespace = "kaizian-settings" }, blur = true, ignore_alpha = 0.5 })
