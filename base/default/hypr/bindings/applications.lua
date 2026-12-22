local keyboard = require("default.hypr.keyboard")

-- Essential application bindings.
o.bind("SUPER + RETURN", "Terminal", o.launch_terminal())
o.bind("SUPER + SHIFT + RETURN", "Browser", { kaizian = "browser" })
o.bind("SUPER + SHIFT + F", "File manager", { kaizian = "files" })
o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)", { kaizian = "files-cwd" })
o.bind("SUPER + SHIFT + B", "Browser", { kaizian = "browser" })
o.bind("SUPER + SHIFT + ALT + B", "Browser (private)", { kaizian = "browser --private" })
o.bind("SUPER + SHIFT + N", "Editor", { kaizian = "editor" })

if o.preinstalled_bindings_enabled() then
  -- Bindings for preinstalled Kaizian applications, TUIs, and web apps.
  o.bind("SUPER + ALT + RETURN", "Tmux", { kaizian = "terminal-tmux" })
  -- Herdr comes with AI (kaizian ai on), not with every install.
  if o.cmd_present("herdr") then
    o.bind("SUPER + CTRL + RETURN", "Herdr", { kaizian = "terminal-herdr" })
  end
  o.bind("SUPER + SHIFT + Q", "Calculator", "kaizian-calc")
  o.bind("XF86Calculator", "Calculator", "kaizian-calc")
  if o.cmd_present("lazydocker") then
    o.bind("SUPER + SHIFT + D", "Docker", { tui = "kaizian-launch-docker-tui" })
  end
  o.bind("SUPER + SHIFT + O", "Obsidian", { launch = "obsidian", focus = "^obsidian$" })
  o.bind("SUPER + SHIFT + W", "Write", { launch = "kaizian-write" })
  o.bind("SUPER + SHIFT + " .. keyboard.key("SLASH"), "Passwords", { kaizian = "1password" })
  -- A new chat each press, not the open one: no focus.
  o.bind("SUPER + SHIFT + A", "Claude", { webapp = "https://claude.ai/new" })

  -- Hotkeys for apps whose services depend on the region
  -- (docs/regions.md).
  require("default.hypr.require_optional").module("default.hypr.bindings.regions." .. o.region())
end
