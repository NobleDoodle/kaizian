# Kaizian: What to Know Before Changing This System

Read this before installing software, updating, or following advice written for another
distribution (Omarchy on Arch in particular, which Kaizian's desktop grew out of).

Kaizian is an independent Hyprland desktop on Debian 13 (trixie). Its desktop tree began as
a port of Omarchy; every name, path and identifier is Kaizian's now, and everything
installs and updates with apt.

## Names

- Every command is `kaizian-*`, and `kaizian <group> <verb>` routes to them
  (`kaizian theme set` runs `kaizian-theme-set`). The old `omarchy` and `omarchy-*` names
  still work, as links kept for plugins written for upstream; use `kaizian` names.
- Paths and identifiers are Kaizian's too: `~/.config/kaizian/`, `~/.local/state/kaizian/`,
  `$KAIZIAN_PATH` (`/usr/share/kaizian`), `kaizian-shell`, plugin ids such as `kaizian.clock`,
  the Lua globals `kaizian_*`, and `require("default.hypr.kaizian")`. Plugins written for
  the upstream desktop still find its old folder and variable names, which point at
  Kaizian's (the compatibility layer); don't write new code against them.
- `kaizian version` prints the installed version (also `/etc/kaizian/version`).

## Versions

| Piece | Version | Why it matters |
|-------|---------|----------------|
| Debian | 13 (trixie), with trixie-backports | apt packages; Debian package names |
| Hyprland | 0.55.2 (backports), Lua config | some 0.56+ calls, events and options are missing |
| Qt | 6.8.2 | QML types from Qt 6.9+ don't exist (`RectangularShadow`, ...) |
| Quickshell | 0.3.0 (backports) | the shell and every plugin run on it |
| bash | 5.2 | no bash 5.3 syntax (`${ cmd; }`) |
| fontconfig | 2.15 | |
| foot | 1.21 | |

## Software: apt, not pacman

```bash
kaizian pkg add <pkg...>        # by Kaizian's catalog names (Debian's where one package does it)
sudo apt install <deb...>       # Debian packages directly
apt search <words>              # Find a Debian package
apt-cache policy <deb>          # Installed and available versions
sudo apt install -t trixie-backports <deb>   # A newer Debian build, where backports has one
```

- There is no AUR. Every name goes through Kaizian's catalog,
  `/usr/share/kaizian/pkg/kaizian-catalog.list`: each name, how Kaizian provides it
  (`apt`, `bp` = backports, `build` = built for Kaizian, `fetch`, `repo` = vendor apt repo,
  `script`, `agent`, `later` = not on Kaizian yet, `dropped` = intentionally not shipped,
  `none` = nothing to install), and the Debian packages. `kaizian pkg add` says plainly
  when something is `later` or `dropped`. Upstream (Arch) names still work, translated by
  `upstream-names.list`; the desktop's own packages are `kaizian-desktop.list`.
- Browsers and editors from vendors' own apt repositories (Brave, Chrome, Edge, Vivaldi,
  VS Code, Cursor, Sublime Text, Ladybird) are added on demand by `kaizian pkg add` and the
  installers, each key checked against a pinned fingerprint (`/usr/share/kaizian/pkg/repos`).
  Zen, Helix and Hex come from their GitHub releases, checked against GitHub's published
  digests (`/usr/share/kaizian/pkg/install`). Zed installs with its own installer into `~/.local`.
- Chromium browsers read `~/.config/<browser>-flags.conf` through a small launcher
  `kaizian-browser-wrap` puts in front of Debian's (after every apt run).
- Every apt run takes a Snapper snapshot before and after (`/usr/sbin/apt-snapper`)
  and adds it to the Limine boot menu: a bad install or update boots back from there.

## Updates

```bash
kaizian update                  # apt update + full-upgrade, snapshots, then Kaizian's migrations
kaizian channel                 # the update channel: stable, test or dev
```

Run updates in a terminal the user can see. The desktop itself (`/usr/share/kaizian`)
comes with the Kaizian image; don't edit it.

No Kaizian command calls Arch tools (pacman, yay, makepkg, mkinitcpio): a guard in
Kaizian's tests keeps it that way. Advice that does is for Arch: translate it (apt,
`update-initramfs`) rather than running it.

## Omarchy apps and Kaizian

| Omarchy | On Kaizian |
|---------|------------|
| Folio (files) | Not shipped on Kaizian: Nautilus is default; `kaizian default files <nautilus\|flea\|dolphin\|strata\|yazi>` switches |
| Omaview (images, video, music) | Not shipped on Kaizian: set a media app with `xdg-mime default` |
| Omacut, Hype, Monologue, Signed, Fantasi, Flowtunes, Gliff, Owe, cliamp, Hermes desktop | Not shipped on Kaizian (`dropped`) |
| Obsidian, Pinta | not yet |
| LibreOffice | not preinstalled: `sudo apt install libreoffice` |
| local AI models (`kaizian models`) | Not shipped on Kaizian (`dropped`) |

Plain (the default editor), Snap (screenshots, `kaizian-snap`), Calculator (`kaizian-calc`), Write (`kaizian-write`), Aether, disktree,
Herdr, LocalSend, btop, the screensaver and the web apps are here.

## Kaizian's own pieces

| Piece | What it is | Where |
|-------|------------|-------|
| Settings | One window for the desktop's settings, an app of its own (`kaizian-settings [page]`, e.g. `kaizian-settings displays`) | `/usr/share/kaizian/settings`; writes `~/.config/kaizian/omacontrol.json`, your hypr files and `~/.config/hypr/omacontrol.lua` |
| Lockscreen Settings | The lock screen (plugin `org.kaizian.lockscreen`, a clone of `kaizian.lock`), Poster design by default | `kaizian-shell lock <call>`, `kaizian-shell lock status` |
| Buoybar | The bar (`io.github.nobledoodle.buoybar`); `kaizian bar ...` edits its layout as usual | `shell.json` `bar` |
| Pocket | The only drawer on the bar (`org.kaizian.pocket`): hides its `members` until hovered. The tray has no chevron drawer of its own here | Pocket's `members` in `shell.json` |
| kaizian-runner | Super+Space opens it, a tap of Super the Kaizian menu; `kaizian menu keys swap` switches them (`org.kaizian.runner`) | `~/.config/kaizian/defaults/super-key`; keys of your own in `~/.config/hypr/kaizian-runner.lua` |
| Workspaces (`kaizian.msn-ctrl`), Theme Sync, LocalSend | Mission control, app theming (browsers, GTK, Qt...), LocalSend | plugins in `~/.config/kaizian/plugins/` |
| Welcome | The first-login walk through the default apps (browser, file manager, terminal, shell, editor, media player, image viewer, agent, dictation): `kaizian-welcome` | `/usr/share/kaizian/welcome` |
| Lockscreen Settings | The lock screen's designs, designer, code editor and settings in a window of its own: `kaizian-lockscreen [styling\|animation\|seasonal\|favorites\|boot\|settings\|designer]` (or `kaizian-shell lock exploreTab <page>`); the quick side panel is `kaizian-shell lock explorePanel` | `/usr/share/kaizian/lockscreen`, QML in the plugin `org.kaizian.lockscreen`; settings on the plugin's entry in `shell.json` |
| File managers | `kaizian default files [nautilus\|flea\|dolphin\|strata\|yazi]`: Nautilus is default; switches folder handler, `FileManager1`, file-chooser portal, `Super+Shift+F` and dock pin | `/usr/share/kaizian/bin/kaizian-default-files`, `/usr/share/kaizian/yazi-filemanager1` |
| AI switch | `kaizian ai off` takes AI off the desktop (Agents widget, shortcuts, launchers, Install > AI); `kaizian ai on` brings it back; `kaizian ai use <agent>` picks the agent. Also in Welcome and Settings > Default Apps. If `kaizian ai` says off, don't turn it on unasked | `~/.local/state/kaizian/toggles/ai-off` |
| Shells | `kaizian default shell fish\|zsh\|bash`: fish is the default; fish and zsh get Kaizian's environment, prompt, tools and aliases | `/usr/share/kaizian/shell/kaizian.{fish,zsh}`, `~/.config/fish/conf.d/kaizian.fish`, `~/.zshrc` |
| Look | Kaizian's gaps, borders, corners, cursor (Capitaine, 36 px: `XCURSOR_THEME`/`XCURSOR_SIZE`) and the Settings window rule. Other defaults: Noto Mono as the monospace font (`kaizian font set` changes it), display scale 1 where none was chosen (patched into `default/hypr/monitors.lua`) | `~/.config/hypr/kaizian-look.lua` |
| Title bars | Theme-colored bars with close, maximize and (in layouts with a dock or taskbar) minimize on floating windows, from the `kaizian-hyprbars` package (nothing happens without it). Settings > Windows > Title bars: floating, always or never; height; button side | `~/.config/hypr/kaizian-titlebars.lua` |
| Themes | kaizian (default), joyful, verdant, scotch, plus the ones Kaizian took over from Omarchy (Catppuccin, Nord, Gruvbox...) | `kaizian theme list` |

## Boot and system

- Disk: LUKS-encrypted Btrfs, Snapper snapshots, bootable from the Limine menu
  (`/usr/sbin/limine-snapper-sync` refreshes it).
- Initramfs: Debian's `update-initramfs -u -k all` (not mkinitcpio); Kaizian's hook copies
  the result to the ESP. The boot splash lives in it, so a Plymouth change needs a rebuild.
- Sign-in: greetd starts Hyprland straight after the disk is unlocked.
- Debian layout: libraries and PAM modules under `/usr/lib/x86_64-linux-gnu/`
  (`.../security/pam_*.so`), PAM files include `common-auth` / `common-account` (not
  `system-local-login`), `fdfind` and `batcat` are also `fd` and `bat` in `/usr/bin`.

## Hyprland 0.55 on a Lua config

- Change a setting live with `hyprctl eval 'hl.config({ input = { natural_scroll = true } })'`;
  `hyprctl keyword` answers "can't work with non-legacy parsers" and changes nothing.
- Dispatch with a Lua dispatcher: `hyprctl dispatch 'hl.dsp.focus({ direction = "l" })'`
  (shorthand for `hyprctl eval 'hl.dispatch(...)'`). The legacy form,
  `hyprctl dispatch focuswindow address:0x...`, fails. `hyprctl eval` prints no return
  value, and `print()` output does not come back either: to read a value, raise it,
  `hyprctl eval 'error("submap=" .. hl.get_current_submap())'`, and the message comes back.
- `hl.monitor({...})` does not merge a partial table into the monitor's rule: a field left out
  takes Hyprland's default (mode 1280x720@60). Give the whole rule.
- Options added after 0.55 don't exist: `hyprctl getoption <option>` answers
  "no such option". Check before writing one into a config, where it is an error on every reload.
- There is no `stableid:` window selector: `hl.dsp.focus({ window = "stableid:..." })`
  answers "window not found". Name a window by `address:0x...` (`hyprctl clients -j`).

### Keybindings in Lua

Found building Workspaces' Alt-Tab (`kaizian.msn-ctrl`), each checked with real keys on 0.55.2:

- `hl.is_key_down` does not exist (it came with 0.56), so a key's state cannot be polled.
  To act when a held key goes up, use a release bind.
- A release bind (`{ release = true }`) fires only if no other key went down while its key
  was held: it is for a key tapped alone, as the Super tap is. To catch Alt going up after
  Alt+Tab, add `transparent = true`:
  `hl.bind("Alt_L", fn, { release = true, ignore_mods = true, transparent = true })`.
  It fires even when the key went down before the submap holding the bind was entered.
- In a submap entered while a modifier is held, a bare key never matches: `"ESCAPE"` or
  `"LEFT"` bound inside it does nothing while Alt is down, since the modifier is in the mask.
  Give those binds `ignore_mods = true`, or name the modifier (`"ALT + ESCAPE"`).
- `handle:set_enabled(false)` leaves a bind in `hyprctl binds`, listed but inert;
  `handle:remove()` takes it out. A handle kept across a config reload is expired
  (`tostring(handle) == "HL.Keybind(expired)"`): check that before calling a method on it.
- To try a binding from a script, `wtype` and other virtual-keyboard tools never trigger
  Hyprland's binds; `ydotool` does, as a real input device: `ydotool key 56:1 15:1 15:0 56:0`
  is Alt+Tab (Linux key codes: Alt 56, Tab 15, Shift 42, Esc 1, Enter 28). It needs the
  ydotool user service (`systemctl --user status ydotool`). The keys reach the live session.

## The shell

- Plugins hot-reload when their files change, but a plugin with an `IpcHandler` can be left
  answering "Function not found" after a reload: `kaizian restart shell` fixes it.
- Bringing an Omarchy plugin over: the kaizian-convert-plugin skill.

## The desktop tree

`/usr/share/kaizian` is Kaizian's desktop tree (its name is due to change): written for
Qt 6.8's QML, Hyprland 0.55's Lua API, whole monitor rules, Debian PAM and paths,
Nautilus and `kaizian default files`, Pocket as the only bar drawer, and a monospace font
rule that lets the chosen font win. Reading it is fine; it shows what actually runs here.
