-- Kaizian's window borders: the active window in the neon カ's gradient, magenta to
-- violet to cyan; inactive windows a quiet purple. Loaded while Kaizian is the theme.
local active_border = { colors = { "0xFFFA49E1", "0xFF9D7BEC", "0xFF62C5FC" }, angle = 45 }
local inactive_border = "rgba(2a1733cc)"

hl.config({
  general = { col = { active_border = active_border, inactive_border = inactive_border } },
  group = { col = { border_active = active_border, border_inactive = inactive_border } },
})
