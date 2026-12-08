#!/usr/bin/env python3
"""Kaizian's agent skills, made from Omarchy's.

    python3 -I skills/import.py [omarchy-skills-dir]     (default /usr/share/omarchy/default/agents/skills)

Reads Omarchy 4.6's skills (unpatched: Omarchy's own package, not a Kaizian install, whose copy
the rebrand has already rewritten), and writes skills/kaizian-*/ in this repository:

  1. the edits below, for what is different on Kaizian (each must match exactly once, so a
     change upstream fails here instead of shipping a skill that says something untrue);
  2. the renames: skill names, `omarchy <group>` commands to `kaizian <group>`, and "Omarchy"
     the system to "Kaizian" (identifiers such as ~/.config/omarchy and omarchy-shell stay);
  3. the overlay files in skills/overlay/<skill>/: whole new files, and the new
     kaizian-convert-plugin skill.

In the edits, @@OMARCHY@@ and @@omarchy@@ are kept as "Omarchy" and "omarchy" through step 2.
The output is committed; chroot/desktop.sh installs it in place of Omarchy's skills.
"""
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else '/usr/share/omarchy/default/agents/skills'
OVERLAY = os.path.join(HERE, 'overlay')

NAMES = {
    'omarchy': 'kaizian',
    'omarchy-contribute': 'kaizian-contribute',
    'omarchy-diagnose-crash': 'kaizian-diagnose-crash',
    'omarchy-make-app': 'kaizian-make-app',
    'omarchy-make-game': 'kaizian-make-game',
    'omarchy-make-plugin': 'kaizian-make-plugin',
    'omarchy-make-theme': 'kaizian-make-theme',
}
# Skills whose prose is about Omarchy upstream as much as about this system: renamed, but
# "Omarchy" is left as it is.
KEEP_PROSE = {'omarchy-contribute', 'omarchy-make-app'}

KZ = '../kaizian/kaizian.md'

EDITS = {
    # ------------------------------------------------------------------ the main skill
    'omarchy-contribute/SKILL.md': [
        ('''  Report an Omarchy bug, suggest a feature,''',
         '''  Sort a bug seen on Kaizian into Kaizian's (written up locally), Omarchy's or Debian's, and for Omarchy's: report an Omarchy bug, suggest a feature,'''),
    ],
    'omarchy/SKILL.md': [
        ('''  REQUIRED for end-user customization of an Omarchy desktop, and when editing ANY file in ~/.config/''',
         '''  REQUIRED for end-user customization of a Kaizian desktop (Omarchy 4.6 on Debian 13), and when editing ANY file in ~/.config/'''),
        ('''  reporting a bug or contributing upstream follows omarchy-contribute.''',
         '''  reporting a bug or contributing upstream follows omarchy-contribute, and bringing an Omarchy plugin
  over follows kaizian-convert-plugin.'''),
        ('''Manage [Omarchy](https://omarchy.org/) Linux systems - a beautiful, fun, agentic Arch Linux distribution with Hyprland.''',
         '''Manage Kaizian systems: [@@OMARCHY@@](https://omarchy.org/) 4.6, the agentic Hyprland desktop, on Debian 13 (trixie), renamed and restyled as Kaizian. Read [`kaizian.md`](kaizian.md) before running an @@OMARCHY@@ command you haven't seen work here, installing software, or following advice written for @@OMARCHY@@ on Arch.'''),
        ('''- [`capture.md`](capture.md) - screenshots, screen recordings, OCR and QR capture, and file sharing''',
         '''- [`capture.md`](capture.md) - screenshots, screen recordings, OCR and QR capture, and file sharing
- [`kaizian.md`](kaizian.md) - what differs from @@OMARCHY@@ on Arch: apt, versions, commands not ported yet, Kaizian's own pieces'''),
        ('''Reporting a bug or contributing a fix upstream follows `omarchy-contribute`.''',
         '''Reporting a bug or contributing a fix upstream follows `omarchy-contribute`, and making an @@OMARCHY@@ plugin work here follows `kaizian-convert-plugin`.'''),
        ('''This directory is owned by the omarchy package. Any local changes will be
overwritten on the next `omarchy update`.''',
         '''This directory is Kaizian's patched copy of @@OMARCHY@@ 4.6, installed with the system
image. Local changes are lost when it is replaced, and break what the patches fixed.'''),
        ('''| **Arch Linux** | Base OS | `/etc/`, `~/.config/` |''',
         '''| **Debian 13 (trixie)** | Base OS, apt packages | `/etc/`, `~/.config/` |'''),
        ('''| **UWSM** | Session and its environment | `~/.config/uwsm/env.d/` |''',
         '''| **UWSM** | Session and its environment | `~/.config/uwsm/env.d/` |
| **Settings** (`kaizian-settings [page]`) | One window for the desktop's settings | the same files these guides name |'''),
        ('''The default apps are foot, Google Chrome, Plain (editor), Folio (files), and Omaview (images, video, music); [`apps.md`](apps.md) has the full list and how to change each.''',
         '''The default apps are Ghostty (with fish as the shell), Brave Origin, Plain (editor), Nautilus (files), Papers (PDF) and Omawrite (Markdown); [`apps.md`](apps.md) has the full list and how to change each, and [`kaizian.md`](kaizian.md) the @@OMARCHY@@ apps Kaizian doesn't have yet.'''),
        ('''| `omarchy update` / `snapshot` | System updates and snapshots | `omarchy update` |''',
         '''| `omarchy snapshot` | Snapshots (apt also takes one around every run) | `omarchy snapshot create` |'''),
        ('''omarchy update                  # Full system update
omarchy version                 # Show Omarchy version''',
         '''sudo apt update && sudo apt full-upgrade   # Full system update (`@@omarchy@@ update` is not ported)
grep -E '^(NAME|VERSION)=' /etc/os-release # Kaizian version'''),
        ('''# Reset every Omarchy config in $HOME to defaults (destructive)
omarchy reinstall configs

# Reinstall all Omarchy packages and reset every config (nuclear option;
# interactive, needs sudo and a visible terminal, offers a reboot)
omarchy reinstall
```

Both reinstalls wipe customizations: confirm with the user before running either.''',
         '''# Reset every Kaizian config in $HOME to defaults (destructive)
omarchy reinstall configs
```

It wipes customizations: confirm with the user before running it. `@@omarchy@@ reinstall`
(packages) uses pacman and is not ported.'''),
        ('''5. **Is it a package install?** Prefer a curated `omarchy install ...` when one exists, else `omarchy pkg add <pkgs...>` (or `omarchy pkg aur add <pkgs...>` for AUR-only packages); see [`apps.md`](apps.md)''',
         '''5. **Is it a package install?** Prefer a curated `omarchy install ...` when one exists, else `omarchy pkg add <pkgs...>` (Arch or Debian names, installed with apt; there is no AUR) or `sudo apt install`; see [`apps.md`](apps.md) and [`kaizian.md`](kaizian.md)'''),
        ('''9. **Unsure if command exists?** Run `omarchy commands` (or `omarchy <group> --help` for one group)''',
         '''9. **Unsure if command exists?** Run `omarchy commands` (or `omarchy <group> --help` for one group), and check it isn't one that calls pacman ([`kaizian.md`](kaizian.md))
10. **Is it a setting the Settings window has?** Either is fine: Settings (`kaizian-settings`) writes the same files'''),
        ('''- "Report this bug to Omarchy" -> Follow the omarchy-contribute skill''',
         '''- "Report this bug" -> Follow the omarchy-contribute skill (it sorts Kaizian's bugs from @@OMARCHY@@'s)
- "Install this @@OMARCHY@@ plugin" -> Follow the kaizian-convert-plugin skill
- "Update the system" -> `sudo apt update && sudo apt full-upgrade` in a visible terminal'''),
    ],
    'omarchy/apps.md': [
        ('''| Terminal | foot | `omarchy default terminal <alacritty\\|foot\\|ghostty\\|kitty>` |''',
         '''| Terminal | Ghostty | `omarchy default terminal <alacritty\\|foot\\|ghostty\\|kitty>` |
| Shell | fish (Kaizian's setup: Omarchy's prompt, tools and aliases) | `kaizian default shell <fish\\|zsh\\|bash>` |'''),
        ('''| Browser | Google Chrome | `omarchy default browser <chromium\\|chrome\\|brave\\|brave-origin\\|edge\\|firefox\\|zen\\|ladybird>` |''',
         '''| Browser | Brave Origin | `omarchy default browser <chromium\\|chrome\\|brave\\|brave-origin\\|edge\\|firefox\\|zen\\|ladybird\\|vivaldi>` |'''),
        ('''| Files | Folio | `xdg-mime default <app>.desktop inode/directory`, and rebind Super+Shift+F, which always opens Folio |''',
         '''| Files | Nautilus (@@OMARCHY@@'s Folio is not coming to Kaizian) | `omarchy default files <nautilus\\|flea\\|dolphin\\|strata\\|yazi>` |'''),
        ('''| Images, video, music | Omaview | `xdg-mime default <app>.desktop <mimetype>` |''',
         '''| Images, video, music | none chosen (Omaview is not on Kaizian yet) | `xdg-mime default <app>.desktop <mimetype>` |'''),
        ('''Omarchy also ships Omacalc, Omacut (video trimming), Hype (presentations), Monologue (webcam recording), Signed (PDF signing), Obsidian, LibreOffice, Pinta, LocalSend, Fantasi (image and media models), Flowtunes (endless music from the local music model), btop (Activity), and the HEY, ChatGPT and Grok web apps.''',
         '''Kaizian also ships Omacalc, Omawrite, Aether, Herdr, LocalSend, btop (Activity), and the HEY, ChatGPT and Grok web apps. @@OMARCHY@@'s Omacut, Hype, Monologue, Signed, Obsidian, Pinta, Fantasi and Flowtunes are not on Kaizian yet; LibreOffice is `sudo apt install libreoffice`.'''),
        ('''omarchy pkg add <pkg...>          # From the Arch and Omarchy repos
omarchy pkg aur add <pkg...>      # From the AUR
omarchy pkg drop <pkg...>         # Remove packages''',
         '''omarchy pkg add <pkg...>          # With apt; Arch names are mapped to Debian packages
sudo apt install <deb...>         # Debian packages by their own names
omarchy pkg drop <pkg...>         # Remove packages'''),
        ('''`omarchy install --help` and `omarchy remove --help` list them all; the menu's Install and Remove sections hold the same.''',
         '''`omarchy install --help` and `omarchy remove --help` list them all; the menu's Install and Remove sections hold the same. On Kaizian a few still call pacman and fail: the gaming installers for Steam, RetroArch, Xbox controllers and 32-bit GPU libraries, and the OpenClaw CLI. There is no AUR: `@@omarchy@@ pkg aur add` looks the name up like any other.'''),
    ],
    'omarchy/hyprland.md': [
        ('''`{ omarchy = "files" }` always opens Folio, whatever `inode/directory` is set to; to bind another file manager, name it with `{ launch = ... }`.''',
         '''`{ omarchy = "files" }` follows `omarchy default files` too (@@OMARCHY@@'s Folio is not coming to Kaizian).'''),
    ],
    'omarchy/system.md': [
        ('''omarchy setup security fingerprint     # Fingerprint for sudo, polkit and the lock screen''',
         '''omarchy setup security fingerprint     # Fingerprint for sudo, polkit and the lock screen (not ported yet: it installs with pacman)'''),
        ('''Always update with `omarchy update`, never `pacman -Syu` or `yay -Syu`: Omarchy's update takes a snapshot first and runs its migrations and config updates with the new packages, and Omarchy blocks a direct system upgrade.

```bash
omarchy update                        # Snapshot, packages, migrations, config updates
omarchy snapshot create               # Or: omarchy snapshot restore
omarchy channel set <stable|rc|edge>  # Which Omarchy release stream to follow
''',
         '''Kaizian updates with apt. `@@omarchy@@ update` and `@@omarchy@@ channel` are @@OMARCHY@@'s pacman flow and are not ported: don't run them. Every apt run takes a Snapper snapshot before and after and adds it to the Limine menu, so a bad update boots back from there. The desktop itself (`/usr/share/omarchy`) comes with the Kaizian image.

```bash
sudo apt update && sudo apt full-upgrade   # System update, in a terminal the user can see
omarchy snapshot create               # Or: omarchy snapshot restore
'''),
    ],
    'omarchy/hooks.md': [
        ('''├── post-update.d/          # Late in `omarchy update`, after packages, migrations and service restarts
├── pre-refresh-pacman.d/   # After `omarchy refresh pacman` re-syncs the package config, before it updates packages
''', ''),
        (re.compile(r'^Both package hooks run as your user.*$', re.M),
         '''@@OMARCHY@@'s two package hooks, `post-update.d` and `pre-refresh-pacman.d`, belong to its pacman update and never run on Kaizian. To run something after every apt transaction, that is an apt hook: a `DPkg::Post-Invoke` line in a file in `/etc/apt/apt.conf.d/` (root's: show the user the file and ask first; Kaizian's own snapshot hook is `/etc/apt/apt.conf.d/` too).'''),
    ],
    'omarchy/theming.md': [
        ('''built-in one. See `docs/theming.md` in the Omarchy repo.''',
         '''built-in one. See `docs/theming.md` in Omarchy's repository (github.com/omacom/omarchy).'''),
        ('''omarchy theme install <url>     # Install from git repo
''', '''omarchy theme install <url>     # Install from git repo
omarchy theme preview <name>    # Take the preview.png of a theme of your own (in a sandbox, 3 minutes)
'''),
        ('''The boot splash, its disk-unlock prompt and the login screen follow the theme's colors on their own. On Apple Silicon the disk-unlock prompt keeps Omarchy's default look, and nothing themes it.''',
         '''The boot splash, its disk-unlock prompt and the shutdown card are Kaizian's own artwork, drawn for the display by kaizian-art-sync, and don't change with the theme. Lockscreen Settings can replace the boot screen with one of its designs.'''),
    ],
    # ------------------------------------------------------------------ themes
    'omarchy-make-theme/SKILL.md': [
        ('''and `preview.png`, a screenshot taken when a theme is published. A new theme has none of them, so it leaves them all out.''',
         '''and `preview.png`, its picture in the theme picker. A new theme leaves the first two out; the picture is the optional step 5, never drawn by hand.'''),
        ('''4. When done with the theme, run `omarchy theme set "Name of new theme"`.
''',
         '''4. When done with the theme, run `omarchy theme set "Name of new theme"`.
5. Optional: the theme's picture. Without one the theme picker and Settings show its first background, which is fine for a theme of one's own. Take it when the user asks for a preview or is going to share the theme; otherwise offer it in one line once the theme is done, and leave it out if they don't want it.

   ```bash
   omarchy theme preview <slug>
   ```

   This starts a new account's real Kaizian desktop in a sandbox, out of sight, with the same four windows every built-in theme's picture has (editor, btop, terminal, Files), and writes `preview.png` (1920x1080) into the theme, replacing one that is there. It doesn't touch the running desktop, its theme or the user's files, and nothing of theirs is in the picture but btop's name for the processor. It takes about three minutes, so give the command a timeout of ten. Open the picture and look at it: text that is hard to read there is hard to read on the desktop, so fix `colors.toml` and take it again. Take it again too after any later change to the palette or the first background.

   If it fails, it says why and where its logs are (it needs a GPU with an open driver, so not NVIDIA's alone). Tell the user and leave `preview.png` out. Don't put a screenshot of their desktop, a picture from `omarchy agent look theme` or a drawn one in its place.
'''),
    ],
    'omarchy/shell.md': [
        ('''omarchy dock pin folio
omarchy dock unpin folio''', '''omarchy dock pin org.gnome.Nautilus
omarchy dock unpin org.gnome.Nautilus'''),
    ],
    # ------------------------------------------------------------------ crash
    'omarchy-diagnose-crash/SKILL.md': [
        ('''## Establish the facts

''', '''## Establish the facts

Kaizian is Debian, where core dumps need the `systemd-coredump` package (on Arch it is part of
systemd). Check with `command -v coredumpctl`. Without it there are no cores and no
"Process crashed" notifications: say so, install it with the user's go-ahead
(`sudo apt install systemd-coredump`), and work from the journal for the crash at hand;
the next crash will be captured.

'''),
        ('''This is Arch, which runs a public debuginfod server:''',
         '''This is Debian, which runs a public debuginfod server. Install the tools first if they are
missing (`sudo apt install gdb debuginfod`):'''),
        ('''DEBUGINFOD_URLS="https://debuginfod.archlinux.org" \\''',
         '''DEBUGINFOD_URLS="https://debuginfod.debian.net" \\'''),
        ('''Many packages publish no debug symbols.''',
         '''Debian's debuginfod covers packages from Debian's archive. The pieces Kaizian builds itself
(`/usr/share/kaizian/pkg` maps them as `build`: Omacalc, Omawrite, Aether, Herdr, ttfx...)
and vendor packages have no symbols there. Many packages publish no debug symbols.'''),
        ('''## If it is an Omarchy bug

Most application crashes are upstream bugs in those applications, not Omarchy's
doing. In the minority of cases where the cause really does sit within Omarchy's
sphere of control,''',
         '''## If it is a Kaizian or @@OMARCHY@@ bug

Most application crashes are upstream bugs in those applications, not Kaizian's
doing. In the minority of cases where the cause really does sit within Kaizian's
or @@OMARCHY@@'s sphere of control (a Debian version Kaizian picked, one of its patches, the shell),'''),
    ],
    # ------------------------------------------------------------------ apps
    'omarchy-make-app/SKILL.md': [
        ('''  Build a new desktop app for Omarchy the way Omarchy's own apps are built (Omacut, Monologue, Hype, Signed, Folio, Plain, Omawrite, Omacalc): C++ and Qt Quick, built with CMake into a single binary, following the Omarchy theme and language live, tested offscreen on every push, and packaged in omarchy-pkgs so it shows up in the app launcher.''',
         '''  Build a new desktop app for Kaizian the way @@OMARCHY@@'s own apps are built (Omacut, Monologue, Hype, Signed, Folio, Plain, Omawrite, Omacalc): C++ and Qt Quick on Debian 13's Qt 6.8, built with CMake into a single binary, following the theme and language live, tested offscreen on every push, and installed with a launcher entry so it shows up in the app launcher.'''),
        ('''Triggers: new app, make me an app, desktop app, GUI, Qt, QML, Qt Quick, C++ app, CMake, app launcher entry, PKGBUILD for my app.''',
         '''Triggers: new app, make me an app, desktop app, GUI, Qt, QML, Qt Quick, C++ app, CMake, app launcher entry, install my app.'''),
        ('''Omarchy's own apps are dead simple on purpose: one window, one job, driven from the keyboard, following the desktop's theme and language, and installed like any other package. Build new ones the same way. `templates.md` has the starter files; the ones it marks as shared are the same byte for byte in every Omarchy app, so a fix to one reaches all of them. The published apps are the reference for anything bigger:''',
         '''@@OMARCHY@@'s own apps are dead simple on purpose: one window, one job, driven from the keyboard, following the desktop's theme and language. Build Kaizian apps the same way, on Debian's Qt 6.8 (the starter builds and passes its tests there as it is). `templates.md` has the starter files; the ones it marks as shared are the same byte for byte in every @@OMARCHY@@ app, so a fix to one reaches all of them. @@OMARCHY@@'s published apps, built for Arch's newer Qt, are the reference for anything bigger; check anything you take from them against Qt 6.8:'''),
        ('''Everything an app needs is part of Omarchy: `cmake`, `make`, a C++ compiler, Qt's base, declarative, multimedia, SVG, and Wayland modules, and `ffmpeg`. If `cmake` is missing, install the set with `omarchy-pkg-add base-devel cmake qt6-base qt6-declarative qt6-multimedia qt6-svg qt6-wayland ffmpeg`.''',
         '''Kaizian has Qt's runtime and `ffmpeg`, not the tools to build with. Install them once (Debian names): `sudo apt install build-essential cmake qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-dev-tools qt6-svg-dev qt6-wayland-dev libgl-dev`, plus `qt6-multimedia-dev qml6-module-qtmultimedia` for an app that plays or records media. Qt is 6.8: a type or property the Qt docs mark "since 6.9" or later doesn't exist here.'''),
        ('''.github/workflows/test.yml   shared: builds and tests on Arch on every push''',
         '''.github/workflows/test.yml   builds and tests on Debian 13 (Kaizian's Qt) on every push'''),
        ('''No `PKGBUILD` and no `bin/install` in the app's repository: the package lives in `omacom/omarchy-pkgs` (see *README and release*), and `cmake --install` covers trying the app in the launcher before then.''',
         '''No `bin/install` in the app's repository: `cmake --install` puts it in the launcher (see *README and release*).'''),
        ('''Whatever a test needs beyond the app's own dependencies (a font, a codec, a tool) is a `checkdepends` in the app's recipe in omarchy-pkgs, which is where CI reads it from: the CI container has no fonts at all until one is listed.''',
         '''Whatever a test needs beyond the app's own dependencies (a font, a codec, a tool) goes in the workflow's apt list: the CI container has no fonts at all until one is listed.'''),
        ('''- The package lives in `omacom/omarchy-pkgs`, never in the app's repository. To ship: tag `v<version>` and make a GitHub release, then add the recipe under `pkgbuilds/<name>/` as `templates.md` shows, building from the release tarball, with `.omarchy/package.json` set to `"source": "local"`, `"auto_merge": true`, and an `upstream.watch` on the GitHub repo so later releases sync on their own. omarchy-pkgs merges a collaborator's package pull request by itself once its build is green, so open one as a draft when it isn't meant to land yet.
- That recipe is the app's one list of dependencies: the app's CI reads `depends`, `makedepends`, and `checkdepends` from it rather than keeping a copy. Until the recipe has landed, CI fails at installing them and `bin/test` is the check. A new dependency, a test-only one included, goes into the recipe along with the code that needs it.
- Only once that package is published can Omarchy install it: `install/omarchy-base.packages`, the preinstall scripts, and a migration for existing machines.''',
         '''- Install it for this user with `cmake --install build --prefix ~/.local`: the binary in `~/.local/bin`, the `.desktop` file and icon under `~/.local/share`, so it shows in the launcher. `xargs rm < build/install_manifest.txt` removes it again.
- To release: tag `v<version>` and make a GitHub release. The workflow's apt list is the app's one list of dependencies; a new one, a test-only one included, goes in with the code that needs it.
- Kaizian has no package repository of its own: there is no omarchy-pkgs recipe or PKGBUILD to write. An app that ships in the Kaizian image is built by the Kaizian repository's `extras/build.sh` from the pinned release tarball (name, version, URL, sha256, its Debian build packages and an install recipe), and listed as `build` in its package map; `templates.md` shows the entry.'''),
    ],
    'omarchy-make-app/templates.md': [
        ('''Shared. It builds and tests on Arch, as an ordinary user with a desktop's locale, installing what the app's recipe in omarchy-pkgs lists, so it goes green once that recipe has landed.''',
         '''It builds and tests on Debian 13 with trixie-backports, Kaizian's base, as an ordinary user with a desktop's locale. The apt list is the app's dependencies: add to it what the app or its tests need. (@@OMARCHY@@'s shared version tests on Arch from an omarchy-pkgs recipe; Kaizian has neither.)'''),
        ('''    # The app ships as an Arch package built against Arch's Qt, so it's tested there.
    container: archlinux:latest''',
         '''    # Kaizian is Debian 13 with Qt 6.8, so the app is tested against that Qt.
    container: debian:trixie'''),
        ('''      - name: Install git for the checkout
        run: pacman -Syu --noconfirm --needed git''',
         '''      - name: Install git for the checkout
        run: apt-get update -qq && apt-get install -y -qq --no-install-recommends git ca-certificates'''),
        ('''      - name: Install the package's dependencies
        # The package lives in omarchy-pkgs, so its PKGBUILD is the one list of what the app needs and CI reads it rather than keeping a copy.
        run: |
          curl -fsSL "https://raw.githubusercontent.com/omacom/omarchy-pkgs/master/pkgbuilds/${{ github.event.repository.name }}/PKGBUILD" -o "$RUNNER_TEMP/PKGBUILD"
          source "$RUNNER_TEMP/PKGBUILD"
          deps=("${depends[@]}" "${makedepends[@]}" "${checkdepends[@]}")
          pacman -S --noconfirm --needed base-devel cmake dbus "${deps[@]%%[<>=]*}"''',
         '''      - name: Install the app's dependencies
        # The app's one list of what it needs to build, run and test, as Debian packages.
        run: |
          DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \\
            build-essential cmake dbus locales sudo python3 \\
            qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-dev-tools \\
            qt6-svg-dev qt6-wayland-dev libgl-dev qt6-qpa-plugins \\
            qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts \\
            qml6-module-qtquick-window qml6-module-qtquick-templates qml6-module-qtqml-workerscript'''),
        (re.compile(r'## The recipe in omarchy-pkgs: `pkgbuilds/<name>/PKGBUILD`\n.*\Z', re.S),
         '''## In the Kaizian image: an `extras/build.sh` entry

Only for an app that ships with Kaizian itself, in the Kaizian repository (an app for one
machine is `cmake --install build --prefix ~/.local`). `extras/build.sh` builds each piece
from its pinned release tarball in a clean Debian 13 container. The app needs three things
there, beside the existing entries (Omacalc's is the model):

```bash
# PIECES: name | version | release tarball | its sha256 (sha256sum of the downloaded tarball)
  "<name>|0.1.0|https://github.com/<owner>/<name>/archive/refs/tags/v0.1.0.tar.gz|<sha256>"

# builddeps: the Debian packages it builds with, then a ";" and anything only the build runs
        <name>)  echo "cmake g++ make qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-wayland-dev qt6-svg-dev libgl-dev ;" ;;

# recipe: build, test, install under $R (the image root)
    <name>) cat <<'EOS'
./bin/build
QT_QPA_PLATFORM=offscreen ctest --test-dir build --output-on-failure
DESTDIR="$R" cmake --install build --prefix /usr
EOS
```

and a line in `packages/omarchy-4.6-extra.map` (or the base map, to preinstall it):
`<name>  build  # what it is`. Kaizian's installer copies the built tree into place and
installs the Debian runtime packages the build found it links against.
'''),
    ],
    # ------------------------------------------------------------------ games
    'omarchy-make-game/SKILL.md': [
        (re.compile(r'When a fixed key sequence isn\'t enough, play it step by step with `playwright-cli`:.*?Delete `\.playwright-cli/` when you\'re done\. ', re.S),
         '''Kaizian doesn't have `playwright-cli` yet, so a game is checked through `omarchy agent look page` alone: when a fixed key sequence isn't enough to reach a state, make that state happen at once in a scratch copy (above) and look at it. '''),
    ],
    # ------------------------------------------------------------------ plugins
    'omarchy-make-plugin/SKILL.md': [
        ('''Never edit the packaged component to add a plain-text option: that belongs in a pull request to Omarchy.''',
         '''Never edit the packaged component to add a plain-text option: that belongs in a pull request to @@OMARCHY@@.'''),
    ],
}

APPEND = {   # overlay file appended to a skill file
    'omarchy/hyprland.md': 'kaizian/hyprland.append.md',
    'omarchy/shell.md': 'kaizian/shell.append.md',
    'omarchy/theming.md': 'kaizian/theming.append.md',
    'omarchy-make-plugin/SKILL.md': 'kaizian-make-plugin/append.md',
    'omarchy-make-theme/SKILL.md': 'kaizian-make-theme/append.md',
    'omarchy-make-game/SKILL.md': 'kaizian-make-game/append.md',
}
INSERT_AFTER_TITLE = {   # overlay file put right after the first "# " heading
    'omarchy-contribute/SKILL.md': 'kaizian-contribute/kaizian-triage.md',
}
NEW_FILES = {   # overlay file -> output path
    'kaizian/kaizian.md': 'kaizian/kaizian.md',
    'kaizian-convert-plugin/SKILL.md': 'kaizian-convert-plugin/SKILL.md',
    'kaizian-convert-plugin/scan.sh': 'kaizian-convert-plugin/scan.sh',
}


def apply_edits(rel, text):
    for old, new in EDITS.get(rel, []):
        # In the new text "Omarchy" always means Omarchy itself, never this system.
        new = new.replace('@@OMARCHY@@', 'Omarchy').replace('Omarchy', '@@OMARCHY@@')
        if isinstance(old, re.Pattern):
            text, n = old.subn(lambda _m, new=new: new, text)
        else:
            n = text.count(old)
            text = text.replace(old, new)
        if n != 1:
            sys.exit(f'import.py: {rel}: an edit matched {n} times (Omarchy changed?):\n  '
                     f'{(old.pattern if isinstance(old, re.Pattern) else old)[:120]!r}')
    return text


def rename(text, prose):
    # Skill names, wherever they appear (also in paths to the skill directories).
    for old, new in sorted(NAMES.items(), key=lambda kv: -len(kv[0])):
        if old != 'omarchy':
            text = re.sub(rf'\b{re.escape(old)}\b', new, text)
    text = re.sub(r'^name: omarchy$', 'name: kaizian', text, flags=re.M)
    text = re.sub(r'\b(the |`)omarchy( skill|`(?= skill))', r'\1kaizian\2', text)
    text = text.replace('agents/skills/omarchy/', 'agents/skills/kaizian/')
    # The command: `omarchy <group>` -> `kaizian <group>` (omarchy-*, omarchy.*, ~/.config/omarchy stay).
    text = re.sub(r'(?<![\w./$-])omarchy (?=[a-z<\[])', 'kaizian ', text)
    if prose:
        urls = re.compile(r'(https?://\S+|omarchy\.org\S*|omacom/\S+)')
        parts = urls.split(text)
        for i in range(0, len(parts), 2):
            p = re.sub(r'\b([Aa])n Omarchy\b', r'\1 Kaizian', parts[i])
            parts[i] = re.sub(r'\bOmarchy\b(?!-)', 'Kaizian', p)
        text = ''.join(parts)
    return text.replace('@@OMARCHY@@', 'Omarchy').replace('@@omarchy@@', 'omarchy')


def main():
    if not os.path.isdir(os.path.join(SRC, 'omarchy')):
        sys.exit(f'import.py: no Omarchy skills in {SRC}')
    used = set()
    for skill, new_skill in NAMES.items():
        src_dir = os.path.join(SRC, skill)
        out_dir = os.path.join(HERE, new_skill)
        shutil.rmtree(out_dir, ignore_errors=True)
        for root, _dirs, files in os.walk(src_dir):
            for f in files:
                src = os.path.join(root, f)
                rel = os.path.relpath(src, SRC)
                out = os.path.join(out_dir, os.path.relpath(src, src_dir))
                os.makedirs(os.path.dirname(out), exist_ok=True)
                try:
                    text = open(src, encoding='utf-8').read()
                except UnicodeDecodeError:
                    shutil.copy2(src, out)
                    continue
                text = apply_edits(rel, text)
                used.add(rel)
                if rel in INSERT_AFTER_TITLE:
                    extra = open(os.path.join(OVERLAY, INSERT_AFTER_TITLE[rel]), encoding='utf-8').read()
                    text = re.sub(r'^(# .*\n\n)', lambda m: m.group(1) + extra.replace('Omarchy', '@@OMARCHY@@'),
                                  text, count=1, flags=re.M)
                text = rename(text, prose=skill not in KEEP_PROSE)
                if rel in APPEND:
                    text = text.rstrip('\n') + '\n\n' + open(os.path.join(OVERLAY, APPEND[rel]), encoding='utf-8').read()
                open(out, 'w', encoding='utf-8').write(text)
                shutil.copymode(src, out)
    missing = set(EDITS) - used
    if missing:
        sys.exit(f'import.py: files to edit not found upstream: {sorted(missing)}')
    for src, dst in NEW_FILES.items():
        out = os.path.join(HERE, dst)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        shutil.copy2(os.path.join(OVERLAY, src), out)
    print('kaizian skills written:', ', '.join(sorted(set(NAMES.values()) | {'kaizian-convert-plugin'})))


main()
