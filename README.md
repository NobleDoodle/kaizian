<p align="center">
  <img src="docs/assets/kaizian-mark.svg" width="84" alt="Kaizian neon katakana ka mark">
</p>

<h1 align="center">Kaizian</h1>

<p align="center">
  <strong>A refined, user-configurable Hyprland desktop on Debian 13.</strong><br>
  <em>Your choice, not chef's choice.</em>
</p>

<p align="center">
  <a href="https://nobledoodle.github.io/kaizian/"><strong>Visit the Landing Page &rarr;</strong></a>
  &nbsp;&middot;&nbsp;
  <a href="#the-story">The Story</a>
  &nbsp;&middot;&nbsp;
  <a href="#your-choice">Your Choice</a>
  &nbsp;&middot;&nbsp;
  <a href="ROADMAP.md">Roadmap</a>
  &nbsp;&middot;&nbsp;
  <a href="CONTRIBUTING.md">Contributing</a>
  &nbsp;&middot;&nbsp;
  <a href="CODE_OF_CONDUCT.md">Code of Conduct</a>
  &nbsp;&middot;&nbsp;
  <a href="SECURITY.md">Security</a>
</p>

<p align="center">
  <img src="docs/assets/preview.png" alt="Kaizian desktop preview highlighting Debian 13, Theme Sync, System Layouts, built-in Settings, and user-selectable core apps">
</p>

---

## The Story

**Kaizian** takes its name from the Japanese word **Kaizen** (*改善* — *kai* "change" + *zen* "good"): the practice of many small, thoughtful improvements rather than chasing reinvention for its own sake.

Kaizian delivers a cohesive, keyboard-friendly Hyprland desktop on the rock-solid foundation of **Debian 13 (trixie)** — approachable enough for Linux newcomers and deeply configurable for power users. Everything is backed by `apt`, predictable releases, broad hardware support, and an offline image-based installer with LUKS2 encryption, Btrfs subvolumes, and automatic bootable Snapper snapshots on Limine around every package transaction.

Out of the box, everything fits together cleanly — Ghostty, fish, Brave Origin, Nautilus, Plain, Voxtype, and the Kaizian theme. Whenever you want something different, **"your choice, not chef's choice"** means your preference is a first-class selector in **Welcome** and **Settings**, wired all the way through MIME defaults, XDG portals, D-Bus services, Hyprland keybindings, and your dock.

---

## Your Choice

Kaizian ships sensible defaults and lets you swap any core piece from **Welcome** (`kaizian-welcome`), **Settings** (`kaizian-settings`), the Setup menu, or the CLI:

| Role | Default | Options | Command |
|---|---|---|---|
| **Layout** | Kaizian | Kaizian, macOS, Windows 11, Ubuntu, elementary, ChromeOS, Compact Island, Cinnamon (+ tiling/floating, bar style & icon size) | `kaizian-layout apply <preset>` |
| **Browser** | Brave Origin | Brave Origin, Chromium, Firefox, Zen, Vivaldi, Brave, Chrome, Edge, Ladybird | `kaizian default browser <id>` |
| **File manager** | Nautilus | Nautilus, Flea, Dolphin, Strata, Yazi | `kaizian default files <id>` |
| **Terminal** | Ghostty | Ghostty, Foot, Alacritty, Kitty | `kaizian default terminal <id>` |
| **Shell** | Fish | Fish, Zsh, Bash *(each pre-configured with prompt, mise, starship, zoxide, fzf)* | `kaizian default shell <id>` |
| **Editor** | Plain | Plain, Neovim, Vim, Helix, Emacs, VS Code, Cursor, Zed, Sublime Text | `kaizian default editor <id>` |
| **Media player** | mpv | mpv, Ferricone, VLC *(music and video)* | `kaizian default media <id>` |
| **Image viewer** | imv | imv, GIMP | `kaizian default image <id>` |
| **AI agent** | Optional | Off (`none`) or 15 coding agents (Claude Code, Codex, Gemini, OpenCode, Grok, Copilot, ...) | `kaizian ai off \| on \| use <id>` |
| **Dictation** | Voxtype | Voxtype (100% local & offline), Hex, or Off | `kaizian default dictation <id>` |

Switching your **default file manager** updates folder opens (`inode/directory`), "Show in folder" (`org.freedesktop.FileManager1`, including a lightweight on-demand D-Bus service for Yazi), file-chooser portals (`flea;gtk`, `strata;gtk`, or `gtk`), `Super+Shift+F`, and your pinned dock app together.

---

## Key Features

- **Theme Sync (`org.kaizian.theme-sync`) & 27 Curated Themes** — Four original Kaizian themes (`kaizian`, `joyful`, `verdant`, `scotch`) alongside 23 curated community themes, each previewed on a real sandboxed Kaizian desktop (`kaizian theme preview <slug>`). Theme Sync keeps GTK, Qt/KDE, browsers, Dark Reader, Vesktop, Flatpak apps, and folder/file-manager icons synchronized with your palette.
- **Built-in Settings (`kaizian-settings`)** — A standalone, theme-aware Quickshell control center covering Network, Bluetooth, Appearance, Effects, Bar, System Layout, Windows, Workspaces, Keybindings, Input, Sound, Displays, Power, Idle & Lockscreen, Security, Storage & Snapshots, Processes, Date & Time, Default Apps, Apps, Packages (`apt`/`dpkg`), Plugins, Usage, and Configs — with live search and undo.
- **First-Login Welcome (`kaizian-welcome`)** — Walks you through your layout, browser, file manager, terminal, shell, editor, media player, image viewer, AI, and offline dictation on first sign-in without forcing any single workflow.
- **System Layout Switcher (`kaizian-layout`)** — Switch instantaneously between 8 bar, dock, and taskbar geometries, toggle tiling vs. floating defaults, and choose floating or pinned bar styles at three icon scales.
- **100% Local Offline Dictation** — Voxtype with Parakeet Ultra GGUF runs completely offline on your machine. Off until you choose it in Welcome or Settings › Defaults; then toggle it with `Super+Ctrl` or right `Ctrl+Alt`. Not using it? Delete it and its model (about 1.7 GB) from the same places, and pick it again to download it.
- **Optional AI (`kaizian ai`)** — Keep coding agents one key away, or run `kaizian ai off` to remove AI from the bar, launchers, shortcuts, and Install menu without uninstalling anything.
- **Debian 13 Foundation & Bootable Snapshots** — Installed offline from a self-contained squashfs image onto LUKS2-encrypted Btrfs. Every `apt` run creates pre/post Snapper snapshots synced into the Limine boot menu (`apt-snapper`, `limine-snapper-sync`). Flatpak with Flathub is configured; `snapd` is pinned out.
- **Wayland Desktop Polish** — Includes the floating bar, Pocket drawer, `kaizian-runner`, Workspaces (`kaizian.msn-ctrl`), LocalSend panel, the lock screen (`org.kaizian.lockscreen`, with Lockscreen Settings, `kaizian-lockscreen`, for its designs, designer and settings), `disktree`, Snap (screenshots), Calculator, Write, and Aether.

---

## Build the ISO

```bash
iso/build.sh            # -> out/kaizian-YYYYMMDD.iso (in a container unless on a trixie host as root)
```

## Install

Boot the ISO in UEFI mode. It signs in on its own, helps connect to Wi-Fi if needed, and asks: keyboard, username, password (also the disk passphrase), full name, email, hostname, timezone, disk, then `YES`.

## Test

The ISO check, on a host with KVM (`qemu-system-x86`, `qemu-utils`, `ovmf`, `socat`, about 5 GB free memory):

```bash
tests/vm-test.sh --iso out/kaizian-YYYYMMDD.iso   # boot the ISO, answer, install, unlock, screenshots
tests/server-run.sh [--test-only|--iso-only]      # build image + ISO, then the ISO check, as a background unit
```

Changes to the desktop are checked by hand on real hardware: install the ISO on a spare machine,
then `KAIZIAN_LIVE=user@host tests/live-apply.sh <stage>` copies this checkout there and applies
it (a Snapper snapshot first), and [tests/walk/](tests/walk/README.md) walks every menu row and
Settings page.

```bash
tests/check-packages.sh                           # every mapped Debian name exists
tests/extras-smoke.sh                             # the extras start on a clean Debian 13
tests/pkg-layer.sh                                # package layer on apt, mise agents
tests/installers-test.sh [group...]               # real default-app installer tests on a throwaway snapshot
tests/term-art.sh                                 # the terminal logos fit every screen that shows them
```

---

## Layout

```text
install.sh          live side, offline: questions, LUKS2 + Btrfs, unpack the system image
image/build.sh      ISO build time: debootstrap + chroot/image.sh -> out/rootfs.squashfs
chroot/image.sh     the whole system, in order: the steps in chroot/system.sh (apt, kernel, firmware, NVIDIA modules,
                    Plymouth, Limine, snapper, OS identity), desktop.sh and defaults.sh
chroot/desktop.sh   Desktop package assembly, intact base/ installation, and system configuration (packages/*.map)
chroot/defaults.sh  Kaizian's defaults: themes, plugins, Theme Sync's engine and icon sets, Voxtype, spacing, fonts, keys
chroot/look.sh      boot look shared by the image and live tests: artwork, Plymouth, greetd handoff, Recommends
chroot/machine.sh   install time: locale, keyboard, GPU driver kept or removed, account, greetd, initramfs, boot menu
apps/               standalone Quickshell apps: Settings (kaizian-settings), Welcome (kaizian-welcome) and Lockscreen Settings (kaizian-lockscreen)
bin/                Kaizian commands (kaizian-layout, default-app/theme/AI wrappers, yazi-filemanager1, ...)
extras/build.sh     extra tools and desktop apps built in clean Debian 13 containers
debs/pack-extras.sh those as Debian packages (debs/extras.list), installed by the image and published with debs/
pkg/                Debian package mapping layer (packages/*.map), vendor repos, release installers, agent CLIs
lib/                prompts, apt, mimeapps, and hardware helpers
themes/             Kaizian (the default), joyful, verdant, scotch
previews/           shoot.sh takes every theme's preview.png on a real Kaizian desktop in a sandbox
plugins/            Workspaces, kaizian-runner, Theme Sync, Lockscreen Settings, Dock, Pocket, LocalSend
files/              Plymouth script, Limine look, shell setups (fish/zsh), default bindings, kaizian-art-sync, limine-snapper-sync, apt-snapper
base/               Intact, Debian-adapted and Kaizian-rebranded base desktop tree (shell, scripts, themes, defaults)
iso/                live-build config, launcher, tty1 autologin
branding/           kaizian-art: the mark, wordmark and title card drawn from code at any resolution
skills/             Kaizian's agent skills (installed into every agent's skills folder)
docs/               GitHub Pages landing site (https://nobledoodle.github.io/kaizian/)
tests/              VM, package, installer, and live-apply tests (KAIZIAN_LIVE=user@host tests/live-apply.sh)
```

---

## Community & Roadmap

- **[ROADMAP.md](ROADMAP.md)** — Bugs fixed and every Omarchy name and leftover removed (Phase 2, done); Kaizian's own `.deb` packages (Phase 3, active); Floating Mode window zones and app forks (Phase 4, done but for human-written copy); the live test session and the ISO built from the signed repo (Phase 5, built); the 1.0 release gate (Phase 6); the install on an existing Debian 13 (Phase 7, alpha); and the plugin manager after 1.0. Each phase lists the work that runs in parallel.
- **[CONTRIBUTING.md](CONTRIBUTING.md)** — Packaging conventions, isolated testing instructions, and pull request checklist.
- **[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)** — Ground rules for civil, collaborative, on-topic discussion.
- **[SECURITY.md](SECURITY.md)** — Private, anonymous vulnerability reporting via GitHub Security Advisories.

---

## Credits & Licenses

GPL-3.0 (see [LICENSE](LICENSE)). Kaizian builds on **Debian 13**, **Hyprland**, **Quickshell**, and open-source desktop utilities and plugins. Full upstream attributions, credits, and licenses live in [NOTICE](NOTICE).
