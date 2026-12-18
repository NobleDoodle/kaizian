-- Title bars on floating windows, from the kaizian-hyprbars package (loaded from hyprland.lua
-- after kaizian-look). Without the package this does nothing. Settings > Windows > Title bars
-- sets kaizian_titlebars in omacontrol.lua: show ("floating", "always" or "never"), height and
-- buttons ("right" or "left").
local options = kaizian_titlebars or {}
local show = options.show or "floating"
local PLUGIN = "/usr/lib/x86_64-linux-gnu/hyprland/plugins/hyprbars.so"

local file = io.open(PLUGIN, "r")
if not file then
  return
end
file:close()

if show == "never" then
  -- Hyprland drops a plugin the config stops loading; until it has, nothing is drawn.
  if hl.plugin.hyprbars then
    hl.config({ plugin = { hyprbars = { enabled = false } } })
  end
  return
end

-- Loading the plugin reloads the config, and that second pass finds its options.
hl.plugin.load(PLUGIN)
if not hl.plugin.hyprbars then
  return
end

-- The colors of the shell's bar and dock: [bar] in the theme's shell.toml, or else the palette.
-- A theme change reloads this file.
local theme = os.getenv("HOME") .. "/.local/state/kaizian/current/theme/"
local function read_colors(name, section)
  local colors, current = {}, nil
  local file = io.open(theme .. name, "r")
  if file then
    for line in file:lines() do
      current = line:match("^%s*%[([%w_.-]+)%]") or current
      local key, value = line:match('^%s*([%w_-]+)%s*=%s*"#(%x%x%x%x%x%x)')
      if key and current == section then
        colors[key] = value
      end
    end
    file:close()
  end
  return colors
end
local palette, shell = read_colors("colors.toml", nil), read_colors("shell.toml", "bar")
local text = "rgb(" .. (shell.text or palette.foreground or "d9cee8") .. ")"

-- The floating bar is filled like an inactive window (floatOpacity in the bar's Bar.qml): the
-- same here, with blur behind it. The floor is the one windows have on floating workspaces
-- (workspace-modes.lua). Never fully opaque: the plugin blurs only what is not, and without that
-- kaizian-hyprbars before 1kaizian3 can lose a rounded bar's background.
local floor = hl.get_config("decoration.blur.enabled") and 0.9 or 0.94
local opacity = (tonumber(hl.get_config("decoration.inactive_opacity")) or 1) * 0.96
opacity = math.max(floor, math.min(opacity, 0.99))
local background = shell.background or palette.background or "150a1a"
local bar = string.format("rgba(%s%02x)", background, math.floor(opacity * 255 + 0.5))

-- The icons grow with the bar: the plugin draws one at a bit over 0.4 of its button, and only
-- the icon is visible.
local height = options.height or 30
local button_size = height

-- Icons have the color of the title. kaizian-hyprbars before 1kaizian2 ignores it, and draws black
-- on a light button and white on a dark one, so the buttons, though invisible, suit the bar.
local red, green, blue = background:match("(%x%x)(%x%x)(%x%x)")
local light = tonumber(red, 16) * 0.299 + tonumber(green, 16) * 0.587 + tonumber(blue, 16) * 0.114 > 140
local button_color = light and "rgba(ffffff00)" or "rgba(00000000)"

-- Maximize is a window zone (kaizian-zones): the window fills the usable screen and comes back to
-- its own size, and can be dragged out of it by its bar. On a workspace that is not floating,
-- kaizian-zones hands it to Hyprland's own maximize.
local maximize = "kaizian-zones toggle-maximize"
-- A drag by the bar snaps the window into a zone at the screen's edges, with a preview while it
-- is there; kaizian-hyprbars from 1kaizian4 runs these at the start and the end of a drag.
local drag_hooks = hl.get_config("plugin.hyprbars.on_drag_end") ~= nil

hl.config({
  plugin = {
    hyprbars = {
      enabled = true,
      bar_height = height,
      bar_color = bar,
      bar_blur = true,
      col = { text = text },
      bar_text_size = 12,
      bar_text_align = "center",
      bar_buttons_alignment = options.buttons or "right",
      bar_part_of_window = true,
      bar_precedence_over_border = true,
      bar_padding = 4,
      bar_button_padding = 0,
      on_double_click = maximize,
      on_drag_start = drag_hooks and "kaizian-zones drag-watch" or nil,
      on_drag_end = drag_hooks and "kaizian-zones drop" or nil,
    },
  },
})

-- A click on a bar focuses its window first, so the buttons act on the active one.
-- The first is the outermost. The icons are window-close, -maximize and -minimize from the Nerd Font.
local buttons = {
  { icon = "󰖭", action = "hyprctl dispatch 'hl.dsp.window.close()'" },
  { icon = "󰖯", action = maximize },
}
-- Only in a layout that shows minimized windows; the dock reloads this when that changes.
if o.shell_succeeds("kaizian-window can-minimize") then
  table.insert(buttons, { icon = "󰖰", action = "kaizian-window minimize" })
end

for _, button in ipairs(buttons) do
  hl.plugin.hyprbars.add_button({
    bg_color = button_color,
    fg_color = text,
    size = button_size,
    icon = button.icon,
    action = button.action,
  })
end

if show ~= "always" then
  hl.window_rule({ match = { float = false }, ["hyprbars:no_bar"] = true })
end
-- Every other window has one, browsers too, so that all can be moved and closed the same way.
-- Picture-in-picture stays bare.
hl.window_rule({ match = { tag = "pip" }, ["hyprbars:no_bar"] = true })
-- The screenshot tool's preview and pinned shots: small floating thumbnails with pin and edit
-- buttons of their own, which a bar with minimize and maximize only crowded.
hl.window_rule({ match = { class = "^kaizian-snap$" }, ["hyprbars:no_bar"] = true })
-- The desktop portal's file chooser and other dialogs draw their own GTK header.
hl.window_rule({ match = { class = "^xdg-desktop-portal-gtk$" }, ["hyprbars:no_bar"] = true })
