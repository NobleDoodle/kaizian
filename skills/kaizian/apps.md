# Apps: Defaults, Launchers, and Installing

Read this before changing which app opens something, adding a web app or TUI launcher, or installing or removing software.

## Default Applications

| Role | Default | Change it with |
|------|---------|----------------|
| Terminal | Ghostty | `kaizian default terminal <alacritty\|foot\|ghostty\|kitty>` |
| Shell | fish (Kaizian's setup: its prompt, tools and aliases) | `kaizian default shell <fish\|zsh\|bash>` |
| Browser | Brave Origin | `kaizian default browser <chromium\|chrome\|brave\|brave-origin\|edge\|firefox\|zen\|ladybird\|vivaldi>` |
| Editor (GUI and `$EDITOR`) | Plain | `kaizian default editor <plain\|code\|cursor\|zed\|sublime_text\|helix\|vim\|emacs\|nvim>` |
| Dictation | Superwhisper | `kaizian default dictation <superwhisper\|voxtype\|hex>` |
| Coding agent | chosen at first use | `kaizian default agent <claude\|codex\|opencode\|pi\|...>` |
| Files | Nautilus (Omarchy's Folio is not coming to Kaizian) | `kaizian default files <nautilus\|flea\|dolphin\|strata\|yazi>` |
| Music and video | mpv | `kaizian default media <mpv\|ferricone\|vlc>` (every `audio/*` and `video/*` type the player declares) |
| Images | imv | `kaizian default image <imv\|gimp>` (every `image/*` type the app declares; PDFs stay in Papers) |
| PDF | Papers | `xdg-mime default <app>.desktop application/pdf` |
| Markdown | Write (`kaizian-write`) | `xdg-mime default <app>.desktop text/markdown` |
| Email links | HEY web app | `xdg-mime default <app>.desktop x-scheme-handler/mailto` |

Each `kaizian default` command prints the current choice when run without an argument, and the same choices are in the menu under Setup > Defaults. `kaizian install terminal <name>` installs a terminal and switches to it; `kaizian install browser <name>` only installs, so change the browser with `kaizian default browser <name>`, which installs a missing one first. The terminal is reached through `xdg-terminal-exec` (`$TERMINAL`), and every editor through `kaizian-launch-editor` (`$EDITOR`), so bindings and scripts that use those follow the choice.

`xdg-mime default` writes `~/.config/mimeapps.list`, which overrides Kaizian's defaults in `/usr/share/applications/mimeapps.list`. Leave `~/.config/hyprland-mimeapps.list` alone: it routes web links through `kaizian-browser.desktop`, which opens them in whichever browser is the default.

Kaizian also ships Calculator (`kaizian-calc`), Write (`kaizian-write`), Aether, Herdr, LocalSend, btop (Activity), and the HEY, ChatGPT and Grok web apps. Omarchy's Omacut, Hype, Monologue, Signed, Obsidian, Pinta, Fantasi and Flowtunes are not on Kaizian yet; LibreOffice is `sudo apt install libreoffice`. `kaizian menu keybindings --print` shows which of them have hotkeys.

## Web Apps and TUIs

A web app opens a site in its own browser window with its own launcher entry; a TUI launcher opens a terminal program in its own window. Both write a `.desktop` file to `~/.local/share/applications/`, so they show in the app launcher:

```bash
kaizian webapp install "YouTube" https://youtube.com https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/youtube.png
kaizian webapp remove YouTube
kaizian tui install "Disk Usage" "dust" float <icon-url-or-name>   # window style: float or tile
kaizian tui remove "Disk Usage"
```

Run either without arguments for an interactive prompt. To put one on a key, use the `{ webapp = ... }` or `{ tui = ... }` binding forms in [`hyprland.md`](hyprland.md).

## Installing and Removing Software

```bash
kaizian pkg add <pkg...>          # With apt; Arch names are mapped to Debian packages
sudo apt install <deb...>         # Debian packages by their own names
kaizian pkg drop <pkg...>         # Remove packages
kaizian pkg install / pkg remove  # Fuzzy pickers for browsing what to add or remove
```

Curated installers set an app up the Kaizian way (theme, defaults, launcher), and most have a matching `kaizian remove ...`:

```bash
kaizian install browser firefox
kaizian install editor vscode          # Also helix, zed, emacs
kaizian install dev-env ruby           # node, python, go, rust, elixir, ... (via mise)
kaizian install service tailscale      # Also 1password, dropbox, signal, nordvpn, sunshine, ...
kaizian install gaming steam           # Also epic, lutris, heroic, retroarch, geforce-now, xbox-cloud, ...
kaizian install docker dbs             # A database in Docker
kaizian remove preinstalls             # Drop the preinstalled web apps, TUIs and apps, with their hotkeys
kaizian install preinstalls            # Bring them back
```

`kaizian install --help` and `kaizian remove --help` list them all; the menu's Install and Remove sections hold the same. There is no AUR: every name goes through Kaizian's catalog (`/usr/share/kaizian/pkg/kaizian-catalog.list`), and one Kaizian does not have yet says so.
