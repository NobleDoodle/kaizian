local keyboard = require("default.hypr.keyboard")
local paths = require("default.hypr.paths")

-- A tap of Super by itself and Super+Space: one opens the Kaizian menu, the
-- other the runner. ~/.config/kaizian/defaults/super-key says what the tap
-- opens, menu (the default) or runner, and Super+Space opens the other;
-- `kaizian-menu-keys swap` and Settings > Keyboard switch them. The tap is
-- the chord SUPER + SUPER_L on release: Super is still down when Super_L
-- comes up, and holding Super for another shortcut opens nothing. It runs a
-- command, since a global shortcut dispatched from a release bind opens
-- nothing.
local function super_key()
  local file = io.open(paths.config_home .. "/kaizian/defaults/super-key", "r")
  if not file then
    return "menu"
  end
  local value = file:read("*l")
  file:close()
  return value == "runner" and "runner" or "menu"
end

if super_key() == "runner" then
  o.bind("SUPER + SUPER_L", "Runner", "kaizian-runner toggle", { release = true })
  o.bind("SUPER + SPACE", "Kaizian menu", { menu = "root" })
else
  o.bind("SUPER + SUPER_L", "Kaizian menu", "kaizian-menu toggle root", { release = true })
  o.bind("SUPER + SPACE", "Runner", "kaizian-runner toggle")
end
o.bind("SUPER + ALT + SPACE", "Apps", "kaizian-shell org.kaizian.dock apps")
o.bind("SUPER + CTRL + E", "Emojis", { panel = "kaizian.emojis" })
o.bind("SUPER + CTRL + C", "Capture menu", { menu = "capture" })
o.bind("SUPER + CTRL + O", "Toggle menu", { menu = "toggle" })
o.bind("SUPER + CTRL + H", "Hardware menu", { menu = "hardware" })
o.bind("SUPER + SHIFT + code:201", "Kaizian menu", { menu = "root" })
o.bind("SUPER + ESCAPE", "System menu", { menu = "system" })
o.bind("XF86PowerOff", "Power menu", { menu = "system" }, { locked = true })
o.bind("SUPER + K", "Keybindings", { menu = "learn.keybindings" })
o.bind("SUPER + ALT + K", "Tmux keybindings", "kaizian-menu-tmux-keybindings")
if o.cmd_present("herdr") then
  o.bind("SUPER + CTRL + K", "Herdr keybindings", "kaizian-menu-herdr-keybindings")
end
o.bind_toggle("SUPER + SHIFT + SPACE", "Toggle top bar", "bar")
o.bind("SUPER + CTRL + SPACE", "Background switcher", { menu = "background" })
o.bind("SUPER + CTRL + W", "Background switcher", { menu = "background" })
o.bind("SUPER + SHIFT + CTRL + SPACE", "Theme menu", { menu = "theme" })
o.bind("SUPER + CTRL + T", "Theme menu", { menu = "theme" })
o.bind("SUPER + BACKSPACE", "Toggle transparency on a window", "kaizian-hyprland-window-transparency-toggle")
o.bind("SUPER + SHIFT + BACKSPACE", "Toggle window gaps", "kaizian-hyprland-window-gaps-toggle")
o.bind("SUPER + CTRL + BACKSPACE", "Toggle single-window square aspect", "kaizian-hyprland-window-single-square-aspect-toggle")
o.bind_toggle("SUPER + CTRL + ALT + F", "Toggle full screen desktop", "fullscreen-desktop")

-- xkbcommon names the comma keysym "comma"; the upper-case "COMMA" does not match.
o.bind("SUPER + comma", "Dismiss, invoke, or focus last notification", { ipc = "notifications.act" })
o.bind("SUPER + SHIFT + comma", "Dismiss all notifications", { ipc = "notifications.dismissAll" })
o.bind("SUPER + CTRL + comma", "Control notifications with the keyboard", { ipc = "notifications.keyboard" })
o.bind("SUPER + ALT + comma", "Dismiss last notification", { ipc = "notifications.dismissOne" })
o.bind("SUPER + SHIFT + ALT + comma", "Open notification history", { ipc = "notifications.showHistory" })
o.bind("SUPER + CTRL + ALT + comma", "Toggle silencing notifications", { ipc = "notifications.toggleDnd" })

o.bind_toggle("SUPER + CTRL + I", "Toggle locking on idle", "idle")
o.bind("SUPER + CTRL + Delete", "Toggle laptop display", "kaizian-hyprland-monitor-internal toggle")
o.bind("SUPER + CTRL + ALT + Delete", "Toggle laptop display mirroring", "kaizian-hyprland-monitor-internal-mirror toggle")
o.bind("switch:on:Lid Switch", nil, "kaizian-system-lid-close", { locked = true })
o.bind("switch:off:Lid Switch", nil, "kaizian-system-lid-open", { locked = true })
-- Apple Silicon reports its lid through the SMC, under its own switch name.
o.bind("switch:on:Apple SMC power/lid events", nil, "kaizian-system-lid-close", { locked = true })
o.bind("switch:off:Apple SMC power/lid events", nil, "kaizian-system-lid-open", { locked = true })
-- ChromeOS EC laptops (Googlebooks, Chromebooks) report their lid through cros_ec_buttons.
o.bind("switch:on:cros_ec_buttons", nil, "kaizian-system-lid-close", { locked = true })
o.bind("switch:off:cros_ec_buttons", nil, "kaizian-system-lid-open", { locked = true })

o.bind("PRINT", "Screenshot", "kaizian-capture-screenshot")
o.bind("SUPER + CTRL + ALT + C", "Screenshot", "kaizian-capture-screenshot")
o.bind("SUPER + SHIFT + CTRL + ALT + C", "Screenrecording with no audio", "kaizian-capture-screenrecording")
o.bind("ALT + PRINT", "Screenrecording", "kaizian-capture-screenrecording --stop-recording || kaizian-menu toggle trigger.capture.screenrecord")
o.bind("SUPER + ALT + code:34", "Make webcam overlay smaller", "kaizian-capture-webcam-resize smaller")
o.bind("SUPER + ALT + code:35", "Make webcam overlay larger", "kaizian-capture-webcam-resize larger")
o.bind("SUPER + PRINT", "Color picker", "pkill hyprpicker || hyprpicker -a")
o.bind("SUPER + CTRL + PRINT", "Extract text (OCR) from screenshot", "kaizian-capture-text")

-- Keyboard control for the slurp region picker (see kaizian-capture-region).
-- The binds are enabled exactly as long as a selection layer is on screen
-- (slurp opens one per monitor), so they cannot leak or get stuck.
-- They are disabled rather than unbound, since Hyprland's unbind() removes every
-- bind on the chord, the user's own included. Without descriptions, the
-- keybindings menu leaves them out.
local selection_layers = 0
local selection_keys = {
  ["RETURN"] = "--take-window",
  ["CTRL + RETURN"] = "--take-fullscreen",
  ["TAB"] = "--select-window next",
  ["CTRL + TAB"] = "--select-window prev",
  ["LEFT"] = "--select-window left",
  ["RIGHT"] = "--select-window right",
  ["UP"] = "--select-window up",
  ["DOWN"] = "--select-window down",
}
local selection_binds = {}

-- Any unbind of the chord expires the handle, and Hyprland 0.56 dereferences an
-- expired handle in every method but tostring().
local function selection_bind_alive(keybind)
  return keybind ~= nil and tostring(keybind) ~= "HL.Keybind(expired)"
end

hl.on("layer.opened", function(layer)
  if layer.namespace == "selection" then
    selection_layers = selection_layers + 1
    if selection_layers == 1 then
      for keys, mode in pairs(selection_keys) do
        if not selection_bind_alive(selection_binds[keys]) then
          selection_binds[keys] = hl.bind(keys, hl.dsp.exec_cmd("kaizian-capture-region " .. mode))
        end
        selection_binds[keys]:set_enabled(true)
      end
    end
  end
end)

hl.on("layer.closed", function(layer)
  if layer.namespace == "selection" and selection_layers > 0 then
    selection_layers = selection_layers - 1
    if selection_layers == 0 then
      for _, keybind in pairs(selection_binds) do
        if selection_bind_alive(keybind) then
          keybind:set_enabled(false)
        end
      end
    end
  end
end)

o.bind("SUPER + CTRL + S", "Share", { menu = "share" })

o.bind("SUPER + CTRL + " .. keyboard.key("PERIOD"), "Transcode", "kaizian-transcode")

o.bind("SUPER + CTRL + R", "Set reminder", { menu = "reminder-set" })
o.bind("SUPER + CTRL + ALT + R", "Show reminders", "kaizian-reminder show")
o.bind("SUPER + SHIFT + CTRL + R", "Clear reminders", "kaizian-reminder clear")

o.bind("SUPER + CTRL + ALT + T", "Show time", "kaizian-notification-time")
o.bind("SUPER + CTRL + ALT + B", "Show battery remaining", "kaizian-notification-battery")
o.bind("SUPER + CTRL + ALT + W", "Toggle weather", "kaizian-notification-weather")

o.bind("SUPER + SHIFT + CTRL + A", "Agent", "kaizian-agent --pick")
o.bind("SUPER + CTRL + A", "Audio", { panel = "kaizian.audio" })
o.bind("SUPER + CTRL + B", "Bluetooth", { panel = "kaizian.bluetooth" })
o.bind("SUPER + CTRL + D", "Display", { panel = "kaizian.monitor" })
o.bind("SUPER + CTRL + ALT + D", "Calendar", { panel = "kaizian.clock" })
o.bind("SUPER + CTRL + ALT + E", "World clock", { panel = "kaizian.elsewhen" })
o.bind("SUPER + CTRL + N", "Network", { panel = "kaizian.network" })
o.bind("SUPER + CTRL + P", "Power", { panel = "kaizian.power" })
o.bind("SUPER + CTRL + X", "Agents", { panel = "kaizian.agents" })
o.bind("SUPER + SHIFT + T", "Activity", { tui = "btop" })

-- The letters above name a panel; the numbers count them. 1 is the leftmost
-- panel in the bar's right section, and a widget with no panel of its own (the
-- tray) is not counted, so the number matches the icon a user would point at.
-- A bar with fewer panels than this leaves the tail of the range doing nothing.
for panel = 1, 9 do
  o.bind(
    "SUPER + CTRL + code:" .. tostring(panel + 9),
    "Bar panel " .. panel,
    { panel_at = "right:" .. panel }
  )
end

o.bind("SUPER + CTRL + Z", "Zoom in", function()
  local zoom = hl.get_config("cursor.zoom_factor") or 1
  hl.config({ cursor = { zoom_factor = zoom + 1 } })
end)

o.bind("SUPER + CTRL + ALT + Z", "Reset zoom", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end)

o.bind("SUPER + CTRL + L", "Lock system", "kaizian-system-lock")
