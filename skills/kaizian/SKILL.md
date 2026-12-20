---
name: kaizian
description: >
  REQUIRED for end-user customization of a Kaizian desktop (Hyprland on Debian 13), and when editing ANY file in ~/.config/
  (hypr, kaizian, alacritty, foot, kitty, ghostty). Triggers: Hyprland, keybindings, monitors, window
  rules, gaps, borders, blur, opacity, animations, workspaces, the bar, dock and widgets, themes, fonts,
  backgrounds, terminal config, default apps (browser, terminal, editor), web apps, installing software,
  environment variables, keyboard layouts, language, power profiles, night light, idle, lock screen,
  screenshots, screen recording, reminders, and user-facing kaizian commands. Not for Kaizian source
  development (`kaizian dev link`). Making a new theme, shell plugin, app, or game follows
  kaizian-make-theme, kaizian-make-plugin, kaizian-make-app, or kaizian-make-game instead, and
  reporting a bug or contributing upstream follows kaizian-contribute, and bringing an Omarchy plugin
  over follows kaizian-convert-plugin.
---

# Kaizian Skill

Manage Kaizian systems: an agentic Hyprland desktop on Debian 13 (trixie) that grew out of Omarchy. Read [`kaizian.md`](kaizian.md) before running a command you haven't seen work here, installing software, or following advice written for Omarchy on Arch.

This skill is for end-user customization on installed systems.
It is not for contributing to Kaizian source code.

## Topic Guides

Deeper instructions for common areas live next to this file. Read the
matching guide before starting:

- [`hyprland.md`](hyprland.md) - keybindings, monitors, window look and feel, keyboard and touchpad, window rules
- [`shell.md`](shell.md) - the Kaizian shell: bar layout, dock, built-in widgets, idle behavior
- [`theming.md`](theming.md) - switching and tweaking themes, backgrounds, fonts, icons, and the boot screen
- [`apps.md`](apps.md) - default apps, web app and TUI launchers, installing and removing software
- [`system.md`](system.md) - environment variables, toggles, language, power, network, audio, security, updates
- [`hooks.md`](hooks.md) - automation hooks that run on system events
- [`capture.md`](capture.md) - screenshots, screen recordings, OCR and QR capture, and file sharing
- [`kaizian.md`](kaizian.md) - apt and the package catalog, versions, updates, Kaizian's own pieces, advice written for Arch

Making something new has a skill of its own: `kaizian-make-theme`, `kaizian-make-plugin`, `kaizian-make-app`, and `kaizian-make-game`. Reporting a bug or contributing a fix upstream follows `kaizian-contribute`, and making an Omarchy plugin work here follows `kaizian-convert-plugin`.

## Critical Safety Rules

For privileged commands, follow the Privilege Escalation rules below: `sudo` when a terminal is available for the password prompt, `pkexec` with a reason for its dialog when it is not. Do not wrap commands that already manage privilege elevation themselves.

**For end-user customization tasks, NEVER modify anything in `/usr/share/kaizian/`** - but READING is safe and encouraged.

This directory is Kaizian's desktop tree, installed with the system image. Local
changes are lost when it is replaced.

```
/usr/share/kaizian/     # READ-ONLY - NEVER EDIT (reading is OK)
├── bin/                    # Command source (packaged binaries are on PATH)
├── config/                 # Default config templates
├── themes/                 # Stock themes
├── default/                # System defaults
├── shell/                  # Kaizian shell source and defaults
├── migrations/             # Update migrations
└── install/                # Installation scripts
```

**Reading `/usr/share/kaizian/` is SAFE and useful** - do it freely to:
- Understand how kaizian commands work: `kaizian theme set --help` or `cat $(which kaizian-theme-set)`
- See default configs before customizing: `cat "$KAIZIAN_PATH/config/kaizian/shell.json"`
- Check stock theme files to copy for customization
- Reference default hyprland settings: `cat /usr/share/kaizian/default/hypr/*`

**Always use these safe locations instead:**
- `~/.config/` - User configuration (safe to edit)
- `~/.config/kaizian/themes/<custom-name>/` - Custom themes
- `~/.config/kaizian/hooks/` - Custom automation hooks

If the request is to develop Kaizian itself, this skill is out of scope. Follow repository development instructions instead of this skill.

## Privilege Escalation

For an interactive script or command run in a visible terminal, use `sudo` for
privileged work. Kaizian may grant passwordless `sudo` access to particular
commands, and the terminal is the appropriate place to request a password
when one is needed.

Use `pkexec` only when the caller cannot interact with a terminal or cannot
enter a password there, such as a command launched by an agent or a graphical
background process. Do not replace `sudo` with `pkexec` merely because a
command changes system state.

The one exception is installing an app Kaizian curates (a coding agent, an
_Install > CLI_ tool, `gh`, an AI desktop app): use `kaizian-pkg-add-curated`,
from a terminal or not. Its polkit action is what lets the machine's own
session install without a password while SSH still asks, which `sudo` can't
tell apart.

When you run `pkexec` yourself, give the password dialog a reason. Without one, the dialog shows who is asking (when it can tell) and the command, shortened once the command gets long. That tells the person what will run, but not why. Set the reason directly before `pkexec`, in the same shell command, using one array for both:

```bash
cmd=(install -d -m 0755 /etc/myapp)
kaizian-shell -q kaizian.polkit expect "${cmd[*]}" "Claude needs a system configuration directory for MyApp"
pkexec "${cmd[@]}"
```

The reason appears only on a prompt whose command line matches the one you gave it. That is the command after `pkexec`, with each argument joined by single spaces. A bare program name also matches the full path pkexec finds for it. Keep `pkexec`'s own options out of the array (`pkexec --user postgres "${cmd[@]}"`), because they are not part of the command line. The array keeps the two in step. Typing the command twice may not match, because globs, `$` and quoting expand differently inside a string. If they don't match, nothing fails: the dialog just has no reason. The reason replaces the line that names who is asking, and it is shown on a single line, so name yourself and keep it short. Your command still appears on its own line beneath the reason, so don't repeat it. A reason is used once, by the next matching prompt within a minute, and only the latest one is kept. Give each `pkexec` its own reason, and run them one at a time.

## System Architecture

Kaizian is built on:

| Component | Purpose | Config Location |
|-----------|---------|-----------------|
| **Debian 13 (trixie)** | Base OS, apt packages | `/etc/`, `~/.config/` |
| **Hyprland** | Wayland compositor/WM | `~/.config/hypr/` |
| **Kaizian shell** | Bar, dock, notifications, panels, OSD (Quickshell) | `~/.config/kaizian/shell.json` |
| **Launcher/menus** | Quickshell menu | `~/.config/kaizian/extensions/kaizian-menu.jsonc` |
| **foot** (default), Alacritty, Kitty, Ghostty | Terminals | `~/.config/<terminal>/` |
| **UWSM** | Session and its environment | `~/.config/uwsm/env.d/` |
| **Settings** (`kaizian-settings [page]`) | One window for the desktop's settings | the same files these guides name |

The default apps are Ghostty (with fish as the shell), Brave Origin, Plain (editor), Nautilus (files), Papers (PDF) and Write (Markdown, `kaizian-write`); [`apps.md`](apps.md) has the full list and how to change each, and [`kaizian.md`](kaizian.md) the Omarchy apps Kaizian doesn't have yet.

## Command Discovery

Kaizian ships a single `kaizian` CLI that dispatches to all `kaizian-*` binaries via `kaizian <group> <action>`. Always prefer this form — it is self-documenting and stable. The underlying `kaizian-*` binaries (and their old `omarchy-*` names) still exist on `PATH` and remain safe to read for source. The one exception is diagnostics: run `kaizian-debug --no-sudo --print` directly. On a package install it lives outside the directory the `kaizian` router searches, so `kaizian debug` can fail there with "Unknown Kaizian command".

```bash
# List every documented command and its summary (--all includes hidden commands)
kaizian commands

# Show the commands inside a group
kaizian theme --help
kaizian refresh --help
kaizian restart --help

# Show help for a specific command (does not execute it)
kaizian theme set --help

# Machine-readable listing (binary, route, summary, args, aliases)
kaizian commands --json

# Read a command's source to understand it
cat $(which kaizian-theme-set)
```

### Command Groups

Run `kaizian --help` for the full list. The most common groups:

| Group | Purpose | Example |
|-------|---------|---------|
| `kaizian default` | Default browser, terminal, editor, dictation, agent | `kaizian default browser firefox` |
| `kaizian refresh` | Reset config to defaults (backs up first) | `kaizian refresh shell` |
| `kaizian restart` | Restart a service/app | `kaizian restart shell` |
| `kaizian toggle` | Toggle feature on/off | `kaizian toggle idle` |
| `kaizian theme` | Theme and background | `kaizian theme set <name>` |
| `kaizian font` / `icons` | Monospace font, app icon set | `kaizian font set <name>` |
| `kaizian bar` / `dock` | Bar and dock layout | `kaizian bar position bottom` |
| `kaizian hyprland` | Windows, monitors, layouts | `kaizian hyprland monitor scaling --monitor DP-1 1.5` |
| `kaizian display` | Text scaling everywhere | `kaizian display text size 14` |
| `kaizian device` | Touchpad, touchscreen, keyboard top row | `kaizian device touchpad off` |
| `kaizian plugin` | Manage/clone shell plugins | `kaizian plugin clone kaizian.clock` |
| `kaizian hook` | Install automation hooks | `kaizian hook install theme-set <script>` |
| `kaizian install` / `remove` | Curated software installers | `kaizian install browser firefox` |
| `kaizian pkg` | Package management | `kaizian pkg add <pkg>` |
| `kaizian webapp` / `tui` | Launchers for web apps and terminal apps | `kaizian webapp install` |
| `kaizian launch` | Launch apps | `kaizian launch browser` |
| `kaizian capture` | Screenshots, recordings, OCR, QR | `kaizian capture screenshot` |
| `kaizian language` / `region` | Display language, date and number formats | `kaizian language da` |
| `kaizian powerprofiles` | Power profile per power source | `kaizian powerprofiles set battery power-saver` |
| `kaizian setup` | Interactive setup wizards | `kaizian setup security fingerprint` |
| `kaizian agent` | Coding agents, accounts, local models | `kaizian agent account list` |
| `kaizian reminder` | Desktop notification reminders | `kaizian reminder 15 "Pickup Jack"` |
| `kaizian snapshot` | Snapshots (apt also takes one around every run) | `kaizian snapshot create` |

## Configuration Locations

Hyprland config lives in `~/.config/hypr/` — see [`hyprland.md`](hyprland.md).
The Kaizian shell (bar, notifications, plugins, idle) is configured in
`~/.config/kaizian/shell.json` — see [`shell.md`](shell.md).

### Terminals

```
~/.config/alacritty/alacritty.toml
~/.config/foot/foot.ini
~/.config/kitty/kitty.conf
~/.config/ghostty/config
```

**Command:** `kaizian restart terminal`

### Other Configs

| App | Location |
|-----|----------|
| btop | `~/.config/btop/btop.conf` |
| fastfetch | `/etc/fastfetch/config.jsonc` default; `~/.config/fastfetch/config.jsonc` user override |
| lazygit | `~/.config/lazygit/config.yml` |
| starship | `~/.config/starship.toml` |
| git | `~/.config/git/config` (name and email: `kaizian setup git`) |
| tmux | `~/.config/tmux/tmux.conf` (`kaizian restart tmux`) |
| Shell aliases and exports | `~/.bashrc` |
| Desktop environment variables | `~/.config/uwsm/env.d/` (see [`system.md`](system.md)) |
| Which app opens a file type | `~/.config/mimeapps.list` (see [`apps.md`](apps.md)) |

## Safe Customization Patterns

### Edit User Config Directly

For simple changes, edit files in `~/.config/`:

```bash
# 1. Read current config
cat ~/.config/hypr/bindings.lua

# 2. Backup before changes
cp ~/.config/hypr/bindings.lua ~/.config/hypr/bindings.lua.bak.$(date +%s)

# 3. Make changes with Edit tool

# 4. Apply changes
# - Hyprland: auto-reloads on save, but MUST validate with `hyprctl reload` and `hyprctl configerrors`
# - Kaizian shell: shell.json and user plugin code under ~/.config/kaizian/plugins/ hot-reload on save
# - Menus/launcher: ~/.config/kaizian/extensions/kaizian-menu.jsonc hot-reloads on save
# - Terminals: apply with `kaizian restart terminal` (reloads running terminals; foot picks changes up in new windows)
```

### Reset to Defaults -- ALWAYS SEEK USER CONFIRMATION BEFORE RUNNING

When customizations go wrong:

```bash
# Reset specific config (creates backup automatically)
kaizian refresh shell
kaizian refresh hyprland

# The refresh command:
# 1. Backs up current config with timestamp
# 2. Copies default from $KAIZIAN_PATH/config/
# 3. Restarts the component where the refresh needs it (e.g. `refresh shell`)
```

## System Commands

```bash
kaizian update                             # Full system update (apt, snapshots, migrations)
kaizian-version                            # Kaizian version (the OS reports as Debian 13)
kaizian-debug --no-sudo --print # Debug info (ALWAYS use these flags)
kaizian system lock             # Lock screen
kaizian system shutdown         # Shutdown
kaizian system reboot           # Reboot
kaizian system logout           # Log out
kaizian system firmware         # Reboot into the BIOS/UEFI setup
```

**IMPORTANT:** Always run `kaizian-debug` with `--no-sudo --print` flags to avoid interactive sudo prompts that will hang the terminal.

## Troubleshooting

```bash
# Get debug information (ALWAYS use these flags to avoid interactive prompts)
kaizian-debug --no-sudo --print

# Reset specific config to defaults
kaizian refresh <app>

# Refresh specific config file
# config-file path is relative to ~/.config/
# eg. `kaizian refresh config hypr/hyprland.lua` will refresh ~/.config/hypr/hyprland.lua
kaizian refresh config <config-file>

# Reset every Kaizian config in $HOME to defaults (destructive)
kaizian reinstall configs
```

It wipes customizations: confirm with the user before running it. `kaizian reinstall`
reinstalls the desktop's Debian packages.

## Decision Framework

When user requests system changes:

1. **Is it a stock kaizian command?** Use it directly
2. **Is it a config edit?** Edit in `~/.config/`, never `/usr/share/kaizian/`
3. **Is it a theme customization?** Follow [`theming.md`](theming.md); overlay or fork into `~/.config/kaizian/themes/`, never edit a stock theme
4. **Is it automation?** Follow [`hooks.md`](hooks.md); use `kaizian hook install` and the hook `.d` directories
5. **Is it a package install?** Prefer a curated `kaizian install ...` when one exists, else `kaizian pkg add <pkgs...>` (catalog names, installed with apt; there is no AUR) or `sudo apt install`; see [`apps.md`](apps.md) and [`kaizian.md`](kaizian.md)
6. **Is it which app opens something?** Use `kaizian default ...` or `xdg-mime`; see [`apps.md`](apps.md)
7. **Is it an environment variable?** `~/.bashrc` for terminals, `~/.config/uwsm/env.d/` for the desktop; see [`system.md`](system.md)
8. **Is it built-in shell/plugin code?** Follow [`shell.md`](shell.md); clone it with `kaizian plugin clone`, never edit the packaged copy
9. **Unsure if command exists?** Run `kaizian commands` (or `kaizian <group> --help` for one group), and translate advice written for Arch ([`kaizian.md`](kaizian.md))
10. **Is it a setting the Settings window has?** Either is fine: Settings (`kaizian-settings`) writes the same files

### Reminder Requests

When the user asks to set a reminder, use `kaizian reminder <minutes> [message]` directly. Convert natural language durations to minutes and title-case short reminder labels when appropriate.

```bash
kaizian reminder 15 "Pickup Jack"
kaizian reminder 60 "Check laundry"
kaizian reminder show
kaizian reminder clear
```

## Out of Scope

This skill intentionally does not cover Kaizian source development. Do not use this skill for:
- Editing files in `/usr/share/kaizian/` (`bin/`, `config/`, `default/`, `shell/`, `themes/`, `migrations/`, etc.)
- Creating or editing migrations
- Running `kaizian dev ...` commands

## Example Requests

- "Change my theme to catppuccin" -> `kaizian theme set catppuccin`
- "Add a keybinding for Super+E to open file manager" -> Check existing bindings first, then use `o.rebind` to replace one or `o.bind` to add one in `~/.config/hypr/bindings.lua`
- "Configure my external monitor" -> `kaizian hyprland monitor scaling|resolution|rotate --monitor <name> ...`; edit `~/.config/hypr/monitors.lua` only for the extras in hyprland.md (disabled outputs, 10-bit, VRR, unlisted modes)
- "Make the window gaps smaller" -> Edit `~/.config/hypr/looknfeel.lua` (`kaizian hyprland window gaps toggle` turns them off entirely)
- "Make windows square" -> `kaizian hyprland corners sharp`
- "Turn on night light" -> `kaizian toggle nightlight` (for a schedule, see `system.md`: hyprsunset must also be started from `autostart.lua`)
- "Make Firefox my default browser" -> `kaizian default browser firefox` (installs it first if it's missing)
- "Use Ghostty instead of foot" -> `kaizian install terminal ghostty` (installs it and makes it the default)
- "Open PDFs in another app" -> `xdg-mime default <app>.desktop application/pdf`
- "Add YouTube as an app" -> `kaizian webapp install "YouTube" https://youtube.com <icon-url>`
- "Show a 12-hour clock" -> `kaizian bar set kaizian.clock format "h:mm AP"`
- "Move the bar to the bottom" -> `kaizian bar position bottom`
- "Keep my laptop awake" -> `kaizian toggle idle stay-awake`
- "Add a Danish keyboard layout" -> `kb_layout = "us,dk"` in `~/.config/hypr/input.lua` (or `kaizian setup keyboard`)
- "Set an environment variable for all apps" -> A file in `~/.config/uwsm/env.d/`, applied at next login
- "Make text bigger everywhere" -> `kaizian display text size <9-20>`
- "Set a reminder to pickup jack in 15 minutes" -> `kaizian reminder 15 "Pickup Jack"`
- "Show my reminders" -> `kaizian reminder show`
- "Clear all reminders" -> `kaizian reminder clear`
- "Customize the catppuccin theme colors" -> Overlay: put an edited `colors.toml` in `~/.config/kaizian/themes/catppuccin/`, then re-apply the theme (see `theming.md`)
- "Run a script every time I change themes" -> Install it with `kaizian hook install theme-set <script>`
- "Change how workspaces look on the bar" -> Open the overview (Ctrl + Up) and press `S`: numbers, dots, pills or lines, and how many are shown (`kaizian-shell kaizian.msn-ctrl-state barStyle dots`)
- "Lock after ten minutes" -> Set `idle.lock` to `600` in `~/.config/kaizian/shell.json`
- "Reset shell/bar to defaults" -> `kaizian refresh shell`
- "Record my screen" -> `kaizian screenrecord --fullscreen`, then `kaizian screenrecord --stop-recording` (see `capture.md`)
- "Report this bug" -> Follow the kaizian-contribute skill (it sorts Kaizian's bugs from Omarchy's)
- "Install this Omarchy plugin" -> Follow the kaizian-convert-plugin skill
- "Update the system" -> `sudo apt update && sudo apt full-upgrade` in a visible terminal
