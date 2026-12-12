-- Kaizian's window spacing, corners, blur, and shadow defaults (loaded from hyprland.lua before user looknfeel).
hl.config({
  general = {
    gaps_in = 3,
    gaps_out = 6,
    border_size = 2,
  },
  decoration = {
    rounding = 12,
    rounding_power = 2,
    blur = {
      enabled = true,
      size = 9,
      passes = 2,
      brightness = 1.20,
      vibrancy_darkness = 0.04,
    },
    shadow = {
      enabled = true,
      range = 3,
      render_power = 2,
    },
  },
})

-- Kaizian's cursor: Capitaine at 36 px. It ships XCursor images only, so Hyprland uses
-- XCURSOR_THEME; 36 is one of its native sizes, so XWayland and GTK cursors stay unscaled.
-- ("capitaine-cursors-light" is the light variant.)
hl.env("XCURSOR_THEME", "capitaine-cursors")
hl.env("XCURSOR_SIZE", "36")
hl.env("HYPRCURSOR_SIZE", "36")

-- Settings and Welcome (kaizian-settings, kaizian-welcome) are windows of their own: floated
-- and centered like the desktop's own utility windows. Everything else about them is yours.
o.window({ class = "^(kaizian-settings|org\\.quickshell)$", title = "^Settings$" }, { float = true, center = true, size = { 1200, 820 } })
o.window({ class = "^(kaizian-welcome|org\\.quickshell)$", title = "^Welcome$" }, { float = true, center = true, size = { 1040, 700 } })

-- Kaizian Dock: honor Hyprland's decoration:blur settings without blurring the
-- transparent area around the floating pill, and let QML own its slide animation.
hl.layer_rule({
  match = { namespace = "^kaizian-dock$" },
  blur = true,
  ignore_alpha = 0.25,
  no_anim = true,
  animation = "none",
})
