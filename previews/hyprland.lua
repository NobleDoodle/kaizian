-- The picture session's Hyprland config (previews/session.sh): a new account's own config, on
-- one headless output: a 1920x1080 desktop at Kaizian's scale, 1. The autostart is left out
-- (session.sh starts the shell; there is no systemd here, and no first login to welcome), and
-- so are the monitor rules. Preloaded, not loaded: Kaizian's bootstrap clears what is loaded.
for _, module in ipairs({ "default.hypr.autostart", "default.hypr.monitors", "hypr.monitors" }) do
  package.preload[module] = function() return true end
end
hl.monitor({ output = "HEADLESS-2", mode = "1920x1080@60", position = "0x0", scale = 1 })
hl.env("GDK_SCALE", "1")

dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")

-- Nothing half-way through a fade in a picture, and no pointer.
hl.config({
  animations = { enabled = false },
  cursor = { invisible = true },
  misc = { disable_watchdog_warning = true },
})
