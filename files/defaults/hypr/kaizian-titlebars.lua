-- Title bars on floating windows, from the kaizian-hyprbars package (loaded from hyprland.lua
-- after kaizian-look). Without the package this does nothing. Settings > Windows > Title bars
-- sets kaizian_titlebars in omacontrol.lua: show ("floating", "always" or "never"), height,
-- buttons (the corner: "right" or "left"), style ("kaizian", "circles" or "gnome"), close,
-- minimize, maximize and tile (false hides that button) and title ("center" or "left").
-- A layout preset (kaizian-layout) sets the corner and the style. This is the only place
-- the title bars are configured.
local options = kaizian_titlebars or {}
local show = options.show or "floating"
local style = options.style or "kaizian"
if style ~= "circles" and style ~= "gnome" then
  style = "kaizian"
end
local left = options.buttons == "left"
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
-- The title's color, rrggbb; the round styles' fills are made from it too.
local foreground = shell.text or palette.foreground or "d9cee8"
local text = "rgb(" .. foreground .. ")"

-- The floating bar is filled like an inactive window (floatOpacity in the bar's Bar.qml): the
-- same here, with blur behind it. The floor is the one windows have on floating workspaces
-- (workspace-modes.lua). Never fully opaque: the plugin blurs only what is not, and without that
-- kaizian-hyprbars before 1kaizian3 can lose a rounded bar's background.
local floor = hl.get_config("decoration.blur.enabled") and 0.9 or 0.94
local opacity = (tonumber(hl.get_config("decoration.inactive_opacity")) or 1) * 0.96
opacity = math.max(floor, math.min(opacity, 0.99))
local background = shell.background or palette.background or "150a1a"
local bar = string.format("rgba(%s%02x)", background, math.floor(opacity * 255 + 0.5))

local height = options.height or 30

-- A color from the palette as rrggbb, with Base16's slot as the fallback.
local function slot(name, base16, fallback)
  return palette[name] or palette[base16] or fallback
end
local function luminance(hex)
  local r, g, b = hex:match("(%x%x)(%x%x)(%x%x)")
  return tonumber(r, 16) * 0.299 + tonumber(g, 16) * 0.587 + tonumber(b, 16) * 0.114
end

-- Maximize is a window zone (kaizian-zones): the window fills the usable screen and comes back to
-- its own size, and can be dragged out of it by its bar. On a workspace that is not floating,
-- kaizian-zones hands it to Hyprland's own maximize.
local maximize = "kaizian-zones toggle-maximize"
-- A drag by the bar snaps the window into a zone at the screen's edges, with a preview while it
-- is there; kaizian-hyprbars from 1kaizian4 runs these at the start and the end of a drag.
local drag_hooks = hl.get_config("plugin.hyprbars.on_drag_end") ~= nil

-- The buttons, by kind. A click on a bar focuses its window first, so they act on the active
-- one. Icons are from the Nerd Font: window-close, -maximize and -minimize for Kaizian's own
-- look, close, minus, plus and a rounded square for the round ones, view-quilt for tile.
local kinds = {
  close = { action = "hyprctl dispatch 'hl.dsp.window.close()'" },
  maximize = { action = maximize },
  minimize = { action = "kaizian-window minimize" },
  -- Tiling takes the bar away (unless title bars show always); Super + T floats it again.
  tile = { action = "kaizian-hyprland-window-tile" },
}

-- Each style: the size of a button, the gaps, and each kind's icon and fill. hyprbars draws a
-- button as a circle of its size with the icon at about 0.62 of it, and grows the title's
-- margins with the buttons.
local look
if style == "circles" then
  -- macOS's: small circles in the theme's red, yellow and green (blue for tile), the symbol on
  -- hover over any of them, all of them the muted gray on a window that is not focused.
  local size = math.max(12, math.min(20, math.floor(height * 0.46 + 0.5)))
  local function circle(hex, icon)
    -- The symbol is dark on a light circle and light on a dark one.
    local fg = luminance(hex) > 110 and "rgba(000000a0)" or "rgba(ffffffd0)"
    return { icon = icon, bg = "rgb(" .. hex .. ")", fg = fg, size = size }
  end
  look = {
    padding = math.max(8, math.floor((height - size) / 2 + 0.5)),
    gap = math.max(6, math.floor(size * 0.55 + 0.5)),
    on_hover = true,
    inactive = "rgba(" .. foreground .. "40)",
    close = circle(slot("red", "color1", "e5534b"), "󰅖"),
    minimize = circle(slot("yellow", "color3", "e2b04a"), "󰍴"),
    maximize = circle(slot("green", "color2", "57ab5a"), "󰐕"),
    tile = circle(slot("blue", "color4", "539bf5"), "󰕴"),
  }
elseif style == "gnome" then
  -- GNOME's: round buttons with a faint fill of the title's color and the symbol always shown.
  local size = math.max(16, height - 8)
  local function round(icon)
    return { icon = icon, bg = "rgba(" .. foreground .. "1f)", fg = "rgb(" .. foreground .. ")", size = size }
  end
  look = {
    padding = 6,
    gap = 6,
    on_hover = false,
    close = round("󰅖"),
    minimize = round("󰍴"),
    maximize = round("󰄱"),
    tile = round("󰕴"),
  }
else
  -- Kaizian's: icons alone, as tall as the bar. Each button is still a circle, which must not
  -- show: kaizian-hyprbars before 1kaizian2 ignores the icon's color and draws black on a light
  -- button and white on a dark one, so the buttons, though invisible, suit the bar.
  local fill = luminance(background) > 140 and "rgba(ffffff00)" or "rgba(00000000)"
  local function bare(icon)
    return { icon = icon, bg = fill, fg = text, size = height }
  end
  look = {
    padding = 4,
    gap = 0,
    on_hover = false,
    close = bare("󰖭"),
    minimize = bare("󰖰"),
    maximize = bare("󰖯"),
    tile = bare("󰕴"),
  }
end

hl.config({
  plugin = {
    hyprbars = {
      enabled = true,
      bar_height = height,
      bar_color = bar,
      bar_blur = true,
      col = { text = text },
      bar_text_size = 12,
      bar_text_align = options.title == "left" and "left" or "center",
      bar_buttons_alignment = left and "left" or "right",
      bar_part_of_window = true,
      bar_precedence_over_border = true,
      bar_padding = look.padding,
      bar_button_padding = look.gap,
      icon_on_hover = look.on_hover,
      -- Fully transparent means unset: the buttons keep their colors on an unfocused window.
      inactive_button_color = look.inactive or "rgba(00000000)",
      on_double_click = maximize,
      on_drag_start = drag_hooks and "kaizian-zones drag-watch" or nil,
      on_drag_end = drag_hooks and "kaizian-zones drop" or nil,
    },
  },
})

-- The first is the one in the corner. On the right, close, maximize and minimize from the corner
-- inward, as on Windows and GNOME; on the left, close, minimize and maximize, as on macOS. Tile
-- is innermost. Close stays unless the account turned it off in Settings, which warns.
local order = left and { "close", "minimize", "maximize", "tile" } or { "close", "maximize", "minimize", "tile" }
local shown = {
  close = options.close ~= false,
  maximize = options.maximize ~= false,
  -- Only in a layout that shows minimized windows; the dock reloads this when that changes.
  minimize = options.minimize ~= false and o.shell_succeeds("kaizian-window can-minimize"),
  -- Off unless asked for: it was never one of the title bar's buttons before.
  tile = options.tile == true,
}

for _, kind in ipairs(order) do
  if shown[kind] then
    local button = look[kind]
    hl.plugin.hyprbars.add_button({
      bg_color = button.bg,
      fg_color = button.fg,
      size = button.size,
      icon = button.icon,
      action = kinds[kind].action,
    })
  end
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
