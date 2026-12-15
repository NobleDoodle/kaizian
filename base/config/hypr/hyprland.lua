-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Kaizian's bootstrap keeps path setup out of this user config.
dofile((os.getenv("KAIZIAN_PATH") or "/usr/share/kaizian") .. "/default/hypr/bootstrap.lua")

-- Disable all Kaizian default bindings. Add your own in hypr/bindings.lua.
-- kaizian_default_bindings = false
--
-- Or disable only bindings for Kaizian's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- kaizian_preinstalled_bindings = false
--
-- Disable Kaizian's default touchpad gestures. Add your own in hypr/input.lua.
-- kaizian_default_gestures = false

-- Load Kaizian defaults.
require("default.hypr.kaizian")

-- Put your personal overrides in these files. They're loaded after Kaizian's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })
