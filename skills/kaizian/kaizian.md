# Kaizian: What Differs From Omarchy

Read this before running an Omarchy command you haven't run on this machine, installing
software, or following advice written for Omarchy on Arch.

Kaizian is Omarchy 4.6 on Debian 13 (trixie), renamed and restyled. The desktop is
Omarchy's own code, patched where Debian's versions need it, so almost everything in
these guides works as written. What doesn't is below.

## Names

- `kaizian` and `omarchy` are the same command, and every `omarchy-*` command also has
  a `kaizian-*` name (`kaizian theme set` = `omarchy theme set`). The guides use `kaizian`.
- Everything underneath keeps Omarchy's names: `~/.config/omarchy/`, `$OMARCHY_PATH`
  (`/usr/share/omarchy`), `omarchy-shell`, plugin ids such as `omarchy.clock`, the Lua
  globals `omarchy_*`, and `require("default.hypr.omarchy")`. Don't rename them.
- The version is in `/etc/os-release` (`NAME="Kaizian"`); `kaizian version` reads pacman
  and prints nothing.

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
kaizian pkg add <pkg...>        # Arch or Debian names; Arch names are mapped to Debian packages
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
- Chromium browsers read Omarchy's `~/.config/<browser>-flags.conf` through a small launcher
  `kaizian-browser-wrap` puts in front of Debian's (after every apt run).
- Every apt run takes a Snapper snapshot before and after (`/usr/local/sbin/apt-snapper`)
  and adds it to the Limine boot menu: a bad install or update boots back from there.

## Updates

```bash
sudo apt update && sudo apt full-upgrade     # in a terminal the user can see
```

`kaizian update` is Omarchy's pacman update and is not ported: don't run it. The desktop
itself (`/usr/share/omarchy`) comes with the Kaizian image, patched for Debian; don't edit it.

## Omarchy commands that don't work here yet

A command that calls pacman, yay, makepkg or expac fails on Kaizian. Before running an
Omarchy command you haven't seen work, check it:

```bash
grep -lE '\b(pacman|yay|paru|makepkg|expac)\b' "$(command -v omarchy-<group>-<action>)"
```

Today that is 51 of 686, among them `update` and everything under it, `channel`,
`version`, `reinstall` (packages), `refresh pacman`, `migrate`, `models`,
`setup security fingerprint`, `setup security secure-boot`, `sudo passwordless`, and the
gaming installers for Steam, RetroArch, Xbox controllers and 32-bit GPU libraries.
`omarchy-debug --no-sudo --print` works apart from its package section (ignore its
`pacman: command not found` lines). Say so when a request needs one of these, rather
than running it.

## Omarchy apps that aren't on Kaizian yet

| Omarchy | On Kaizian |
|---------|------------|
| Folio (files) | Not shipped on Kaizian: Nautilus is default; `kaizian default files <nautilus\|flea\|dolphin\|strata\|yazi>` switches |
| Omaview (images, video, music) | Not shipped on Kaizian: set a media app with `xdg-mime default` |
| Omacut, Hype, Monologue, Signed, Fantasi, Flowtunes, Gliff, Owe, cliamp, Hermes desktop | Not shipped on Kaizian (`dropped`) |
| Obsidian, Pinta | not yet |
| LibreOffice | not preinstalled: `sudo apt install libreoffice` |
| local AI models (`kaizian models`) | Not shipped on Kaizian (`dropped`) |

Plain (the default editor), Omasnap (screenshots), Omacalc, Omawrite, Aether, disktree,
Herdr, LocalSend, btop, the screensaver and the web apps are here.

## Kaizian's own pieces

| Piece | What it is | Where |
|-------|------------|-------|
| Settings | One window for the desktop's settings, an app of its own (`kaizian-settings [page]`, e.g. `kaizian-settings displays`) | `/usr/share/kaizian/settings`; writes `~/.config/omarchy/omacontrol.json`, your hypr files and `~/.config/hypr/omacontrol.lua` |
| Lockscreen Settings | The lock screen (plugin `org.kaizian.lockscreen`, a clone of `omarchy.lock`), Poster design by default | `omarchy-shell lock <call>`, `omarchy-shell lock status` |
| Buoybar | The bar (`io.github.nobledoodle.buoybar`); `kaizian bar ...` edits its layout as usual | `shell.json` `bar` |
| Pocket | The only drawer on the bar (`jrmmhm.pocket`): hides its `members` until hovered. The tray has no chevron drawer of its own here | Pocket's `members` in `shell.json` |
| kaizian-runner | A tap of Super opens it (`org.kaizian.runner`) | `~/.config/hypr/kaizian-runner.lua` |
| msn-ctrl, Theme Sync, LocalSend | Mission control, app theming (browsers, GTK, Qt...), LocalSend | plugins in `~/.config/omarchy/plugins/` |
| Welcome | The first-login walk through the default apps (browser, file manager, terminal, shell, editor, agent, dictation): `kaizian-welcome` | `/usr/share/kaizian/welcome` |
| File managers | `kaizian default files [nautilus\|flea\|dolphin\|strata\|yazi]`: Nautilus is default; switches folder handler, `FileManager1`, file-chooser portal, `Super+Shift+F` and dock pin | `/usr/share/omarchy/bin/omarchy-default-files`, `/usr/share/kaizian/yazi-filemanager1` |
| AI switch | `kaizian ai off` takes AI off the desktop (Agents widget, shortcuts, launchers, Install > AI); `kaizian ai on` brings it back; `kaizian ai use <agent>` picks the agent. Also in Welcome and Settings > Default Apps. If `kaizian ai` says off, don't turn it on unasked | `~/.local/state/omarchy/toggles/ai-off` |
| Shells | `kaizian default shell fish\|zsh\|bash`: fish is the default; fish and zsh get Omarchy's environment, prompt, tools and aliases | `/usr/share/kaizian/shell/kaizian.{fish,zsh}`, `~/.config/fish/conf.d/kaizian.fish`, `~/.zshrc` |
| Look | Kaizian's gaps, borders, corners, cursor (Capitaine, 36 px: `XCURSOR_THEME`/`XCURSOR_SIZE`) and the Settings window rule. Other defaults: Noto Mono as the monospace font (`kaizian font set` changes it), display scale 1 where none was chosen (patched into `default/hypr/monitors.lua`) | `~/.config/hypr/kaizian-look.lua` |
| Title bars | Theme-colored bars with close, maximize and (in layouts with a dock or taskbar) minimize on floating windows, from the `kaizian-hyprbars` package (nothing happens without it). Settings > Windows > Title bars: floating, always or never; height; button side | `~/.config/hypr/kaizian-titlebars.lua` |
| Themes | kaizian (default), joyful, verdant, scotch, plus Omarchy's | `kaizian theme list` |

## Boot and system

- Disk: LUKS-encrypted Btrfs, Snapper snapshots, bootable from the Limine menu
  (`/usr/local/sbin/limine-snapper-sync` refreshes it).
- Initramfs: Debian's `update-initramfs -u -k all` (not mkinitcpio); Kaizian's hook copies
  the result to the ESP. The boot splash lives in it, so a Plymouth change needs a rebuild.
- Sign-in: greetd starts Hyprland straight after the disk is unlocked.
- Debian layout: libraries and PAM modules under `/usr/lib/x86_64-linux-gnu/`
  (`.../security/pam_*.so`), PAM files include `common-auth` / `common-account` (not
  `system-local-login`), `fdfind` and `batcat` are also `fd` and `bat` in `/usr/local/bin`.

## Hyprland 0.55 on a Lua config

- Change a setting live with `hyprctl eval 'hl.config({ input = { natural_scroll = true } })'`;
  `hyprctl keyword` answers "can't work with non-legacy parsers" and changes nothing.
- Dispatch with a Lua dispatcher: `hyprctl dispatch 'hl.dsp.focus({ direction = "l" })'`
  (shorthand for `hyprctl eval 'hl.dispatch(...)'`). The legacy form,
  `hyprctl dispatch focuswindow address:0x...`, fails. `hyprctl eval` prints no return
  value: write to a file from Lua if you need one.
- `hl.monitor({...})` does not merge a partial table into the monitor's rule: a field left out
  takes Hyprland's default (mode 1280x720@60). Give the whole rule.
- Options added after 0.55 don't exist: `hyprctl getoption <option>` answers
  "no such option". Check before writing one into a config, where it is an error on every reload.

## The shell

- Plugins hot-reload when their files change, but a plugin with an `IpcHandler` can be left
  answering "Function not found" after a reload: `kaizian restart shell` fixes it.
- Bringing an Omarchy plugin over: the kaizian-convert-plugin skill.

## How Kaizian patches Omarchy

`/usr/share/omarchy` is Omarchy 4.6 with Kaizian's patches applied at image build: Qt 6.8's
QML parser, Hyprland 0.55's missing calls guarded, whole monitor rules, Debian PAM and paths,
Nautilus and `kaizian default files` (Folio is not coming to Kaizian), Pocket as the only bar drawer, and a monospace font rule that lets the
chosen font win. Reading the tree is fine; it shows what actually runs here.
