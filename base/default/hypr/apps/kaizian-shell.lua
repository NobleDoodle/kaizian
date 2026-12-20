-- Window and layer rules for the Kaizian Quickshell surfaces. The
-- shell-wide bar / menu / popouts are layer-shell.

-- Keep the bar instant: no layer-shell fade/slide animation.
hl.layer_rule({ match = { namespace = "kaizian-bar" }, no_anim = true, animation = "none" })

-- Launcher, image selector, emojis, clipboard overlays, the OSD, reminders, the
-- Wi-Fi QR code and keyboard-driven panels should pop without compositor layer
-- animations. Overlays open as soon as their scale is ready, without a
-- compositor fade or slide. Panels keep their own QML opacity transition
-- for normal open/close, and skip it for panel handoff.
hl.layer_rule({ match = { namespace = "^(kaizian-menu|kaizian-image-selector|kaizian-emojis|kaizian-clipboard|kaizian-keyboard-panel|kaizian-osd|kaizian-reminders|kaizian-network-qr|kaizian-dock|kaizian-dock-apps)$" }, no_anim = true, animation = "none" })

-- The menu's and the Apps grid's cards are as see-through as the windows
-- (Style.surfaceOpacity), so what shows through them is blurred like what
-- shows through a window, whenever blur is on (Settings > Effects > Blur).
-- ignore_alpha keeps the dimmed backdrop behind them (half see-through) clear.
hl.layer_rule({ match = { namespace = "^(kaizian-menu|kaizian-dock-apps)$" }, blur = true, ignore_alpha = 0.6 })

-- Blur behind the bar and the dock whenever blur is on: a gradient or solid bar,
-- or the dock, that is translucent frosts what shows through it. A transparent
-- bar has nothing under 0.3 alpha to blur.
hl.layer_rule({ match = { namespace = "^(kaizian-bar|kaizian-dock)$" }, blur = true, ignore_alpha = 0.3 })

-- The lock screen's side panel is drawn as a focused window is (its rounding,
-- border and active opacity), so it is blurred behind like one when blur is
-- on. The rest of its full-screen layer is clear and stays unblurred.
hl.layer_rule({ match = { namespace = "^kaizian-lockscreen$" }, blur = true, ignore_alpha = 0.3 })

-- A boot intro hands the desktop between OWE's video layer and the shell's
-- background layer. The media fades itself, so a compositor fade on either
-- layer only dips the screen toward the empty desktop during the handoff.
hl.layer_rule({ match = { namespace = "^(kaizian-background|owe-background)$" }, no_anim = true, animation = "none" })

-- The shutdown cover fades itself into the Plymouth logo before poweroff/reboot.
hl.layer_rule({ match = { namespace = "kaizian-shutdown" }, no_anim = true, animation = "none" })

-- The restart cover is a still of the screen it covers and fades itself out.
hl.layer_rule({ match = { namespace = "kaizian-restart-cover" }, no_anim = true, animation = "none" })

-- Dev gallery is the main shell workbench; open it maximized like
-- SUPER+ALT+F so component previews have the whole workspace.
o.window({ class = "^org.quickshell$", title = "^Kaizian shell – dev gallery$" }, { maximize = true })

-- Lock Screen (kaizian-lockscreen), the lock screen's explorer as an application: an
-- ordinary window that tiles where windows tile and floats where they float. Floating,
-- it opens centered, at a size that shows three columns of designs.
o.window({ class = "^kaizian-lockscreen$", title = "^Lock Screen$" }, { center = true, size = { 1360, 880 } })
