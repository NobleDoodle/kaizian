-- Blur behind the bar and the dock: on for every bar that has a background
-- (kaizian-bar keeps this toggle in step with it; the dock paints the bar's
-- background color, so it follows). Glassy draws the bar see-through; a solid
-- or gradient bar or dock that is translucent frosts what shows through it.
require("default.hypr.glass")()

hl.layer_rule({
  match = { namespace = "^(kaizian-bar|kaizian-dock)$" },
  blur = true,
  ignore_alpha = 0.3,
})
