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

-- The current theme's colors; a theme change reloads this file.
local colors = {}
local theme = io.open(os.getenv("HOME") .. "/.local/state/omarchy/current/theme/colors.toml", "r")
if theme then
  for line in theme:lines() do
    local key, value = line:match('^%s*([%w_]+)%s*=%s*"#(%x%x%x%x%x%x)"')
    if key then
      colors[key] = "rgb(" .. value .. ")"
    end
  end
  theme:close()
end
local text = colors.foreground or "rgb(d9cee8)"
local bar = colors.lighter_background
if not bar or bar == colors.background then
  bar = colors.selection or colors.background or "rgb(2a1733)"
end

-- The icons grow with the bar: the plugin draws one at a bit over 0.4 of its button, and only
-- the icon is visible.
local height = options.height or 30
local button_size = height

local maximize = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]

hl.config({
  plugin = {
    hyprbars = {
      enabled = true,
      bar_height = height,
      bar_color = bar,
      col = { text = text },
      bar_text_size = 12,
      bar_text_align = "center",
      bar_buttons_alignment = options.buttons or "right",
      bar_part_of_window = true,
      bar_precedence_over_border = true,
      bar_padding = 4,
      bar_button_padding = 0,
      on_double_click = maximize,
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
    bg_color = "rgba(00000000)",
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
