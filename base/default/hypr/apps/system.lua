-- Floating windows.
o.window({ tag = "floating-window" }, { float = true })
o.window({ tag = "floating-window" }, { center = true })
o.window({ tag = "floating-window" }, { size = { 875, 600 } })

o.window(
  "(org.kaizian.btop|org.kaizian.terminal|org.kaizian.bash|org.codeberg.dnkl.foot|org.gnome.NautilusPreviewer|org.gnome.Papers|Kaizian|About|TUI.float)",
  {
    tag = "+floating-window",
  }
)

-- The portal only ever shows dialogs — file pickers, screen shares, permission
-- prompts — so every one of its windows belongs in the floating treatment,
-- whatever the app that asked for it titled it.
o.window("xdg-desktop-portal-gtk", { tag = "+floating-window" })
o.window({
  class = "(sublime_text|DesktopEditors|org.gnome.Nautilus)",
  title = "^(Open.*Files?|Open [F|f]older.*|Save.*Files?|Save.*As|Save|All Files|.*wants to [open|save].*|[C|c]hoose.*)",
}, { tag = "+floating-window" })

-- The About fastfetch layout needs more columns than the standard float provides.
-- This size only covers the first launch: kaizian-launch-about measures the
-- rendered content, remembers the size that hugs it, and applies that as its own
-- rule before every later launch.
o.window("org.kaizian.about", { float = true })
o.window("org.kaizian.about", { center = true })
o.window("org.kaizian.about", { size = { 920, 480 } })

-- Files' Space preview floats over the file manager, at the size it picks
-- to fit the screen.

-- Files is the file chooser other apps get through the portal (see
-- hyprland-portals.conf), and its dialogs float as the GTK ones did.
o.window("folio-chooser", { tag = "+floating-window" })
o.window("com.thisisgm.flea.picker", { tag = "+floating-window" })
o.window("io.github.lgse.Strata.FileChooser", { tag = "+floating-window" })

o.window("kaizian-calc", { float = true })

-- Omaview sizes its window to the picture or video it opens, so it floats and
-- centers without the standard float's fixed size.

-- Popped window rounding.
o.window({ tag = "pop" }, { rounding = 8 })

-- Prevent idle while open.
o.window({ tag = "noidle" }, { idle_inhibit = "always" })

-- The Try Kaizian live session's installer (iso/live/kaizian-live-install): full screen, as on
-- tty1, whatever the terminal makes of its own fullscreen request; no idle lock or suspend
-- while it works.
o.window("kaizian-installer", { fullscreen = true, idle_inhibit = "always" })
