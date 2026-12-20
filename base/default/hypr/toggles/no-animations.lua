-- Animations off: windows, workspaces and the shell's own motion (Style.duration)
-- jump instead of moving. Blur and shadows keep their own switches (Settings >
-- Effects); a session that renders on the CPU turns those off as well
-- (default/hypr/software-rendering.lua). How see-through windows are is left to
-- Appearance > Windows > Window Opacity.
hl.config({
  animations = {
    enabled = false,
  },
})
