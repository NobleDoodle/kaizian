# Kaizian Roadmap — An Independent, Refined Hyprland Desktop on Debian 13

## North Star

**Kaizian** is an independent, self-hosted, fully Kaizian-branded Hyprland desktop on Debian 13 (trixie): welcoming for Linux newcomers and deeply configurable for power users (**"your choice, not chef's choice"**).

It reaches people three ways, all built from the same packages:

1. **A bootable ISO with a quick install**: offline, LUKS2 + Btrfs, bootable Snapper snapshots on Limine. *(Working today; `kaizian-0.1.1-alpha`.)*
2. **An install script for an existing Debian 13 system**: turns a plain Debian install into Kaizian, with or without Limine and with or without snapshots.
3. **A live test session**: boots the real system from the ISO to try it, with a way to switch to the installer at any time.

### Priorities, in order

1. **Fix bugs and remove Omarchy.** Kaizian began as a Debian port of Omarchy. Every Omarchy name, path, script and leftover goes, except the attributions in [NOTICE](NOTICE) and a small, removable compatibility shim for third-party plugins. This comes first and is never paused for feature work.
2. **Kaizian's own packages**, so every fix and feature reaches installed machines through `kaizian-update`.
3. **Planned features:** Floating Mode window zones, the plugin manager, and app forks where needed.
4. **New ways in:** the install script for an existing Debian system, the live test session, and the ISO built from the signed repo.
5. **The 1.0 release gate.**

### Guiding principles

- **Debian first.** Hyprland, Quickshell and Qt come from Debian `trixie` and `trixie-backports`, so Debian's security maintenance covers them. Kaizian keeps Debian 13's system **Qt 6.8.2** rather than bundling a newer Qt, for binary compatibility with Debian's KDE Frameworks and Qt apps and for Debian's Qt security updates.
- **Everything on disk belongs to a package.** `apt` installs, updates and removes every Kaizian file, so every change is reversible through Snapper and reaches installed machines through `kaizian-update`.
- **Lean by default.** Unmigrated upstream apps stay out. After 1.0, `stable` takes security patches and critical bug fixes only; new features go to `dev` under heavy scrutiny for real UX value, maturity and stability.
- **Credit kept, names dropped.** Upstream attributions and licenses live in [NOTICE](NOTICE); the product itself carries Kaizian's names only.

---

## At a Glance

| Phase | Status | Focus | Lanes that run in parallel | Gate to close |
|---|---|---|---|---|
| **Done** | Complete | Foundations: Debian port, signed APT repo, `kaizian-hyprbars`, in-tree base, build cache, two alpha releases | — | — |
| **2** | **Active (primary)** | Fix bugs and remove Omarchy | 2A guard · 2B bugs · 2C cruft · 2D installer split · 2E third-party packages · 2F rename *(one owner)* · 2G full walk · 2H cut Omarchy dependencies | No Omarchy outside NOTICE and the shim; no dependency on Omarchy's projects or servers; every menu and Settings route works on bare metal |
| **3** | Next | Kaizian's own packages; wallpapers without generative AI art | 3A Kaizian packages (one lane, split by package) · 3B wallpapers (done) | Every Kaizian file installed and updated by `apt`; no generative AI wallpapers |
| **4** | Planned | Floating Mode zones, app forks, human-written copy (the plugin manager moved after 1.0) | 4A Floating Mode · 4C forks · 4D README and landing copy · 4B plugin manager after 1.0 | Each lane's own definition of done |
| **5** | Planned | New ways in: live session, ISO from the repo | 5B live session · 5C ISO from the repo (done) | Both ways in install the same packages and pass their tests |
| **6** | Release gate | Hardware validation, 1.0, maintenance | Test matrix · NVIDIA · freeze | Kaizian 1.0 tagged and `stable` frozen |
| **7** | Alpha, to revisit | Install on an existing Debian 13 | 7A install on Debian *(partial, alpha)* | Revisited and redesigned; until then it stays alpha |

Phases overlap. A lane that needs nothing from the phases before it may start early when there is spare capacity (each lane map says when), but never ahead of Phase 2 work, and earlier phases keep first claim on every lane. Phases 4 and 5 do not depend on each other, so they can run side by side once Phase 3 has landed. Phase 7 is not part of the 1.0 gate: its partial implementation ships as alpha and stays alpha, whatever Kaizian's own release stage, until it is revisited.

---

## Working in Parallel

- **One worktree and branch per lane**, each owning named folders; a coordinating session merges into `dev`. Two lanes never edit the same folder at the same time.
- **The rename (2F) has one owner and works in freeze windows.** Before each step it names the folders it will touch; every open branch touching them is merged first; the rename runs as a script in one commit per area, with the tests; then the folders reopen. Other lanes keep working everywhere else.
- **Never touch a tester's live desktop from automated tests**: scratch `HOME`/`XDG` folders, offscreen QML, throwaway VMs and snapshots.
- **About four lanes at once** fits the current setup. In Phase 2 that is typically 2B, 2E, one of 2C/2D/the 5B spike, and 2F whenever a rename window is open.

### Phase 2 lane map

| Lane | Owns | Runs alongside | Must finish before |
|---|---|---|---|
| 2A Guard | `tests/` | Everything; do it first | — |
| 2B Bugs and polish | Whatever the bug touches | Everything except an open rename window over the same folder | 2G |
| 2C Cruft | `base/` (by subfolder), `packages/`, `skills/` | Everything; split by subfolder | 2F reaches that subfolder |
| 2D Installer split | `chroot/`, `image/` | Everything | 2F reaches `chroot/`; 7A |
| 2E Third-party packages | `debs/`, `extras/` | Everything (nothing there carries Omarchy names) | 5C |
| 2F Rename | One area per window | Lanes outside the frozen area | 2G; 3A |
| 2G Full walk | The whole desktop, read-mostly | 3A build setup; 5B spike and 7A work that need no final names | Phase 2 closes |
| 2H Cut dependencies | `extras/` sources, wallpapers, runtime URLs; new Kaizian repositories | Everything; app forks one at a time, coordinated with 2E | Phase 2 closes (the walk in 2G covers the DNS check) |

### Phases 3–5 and 7 lane map

| Lane | Can start | Needs before it can finish |
|---|---|---|
| 3A Kaizian packages | Build setup and recipes during Phase 2 | 2F (final paths); a system-wide plugin folder |
| 3B Wallpapers | Any time (touches `themes/` and NOTICE only) | Replacement art with confirmed licenses |
| 4A–4C Planned features | After Phase 3 (4A sooner with spare capacity: it touches hypr Lua and Settings › Windows only) | 4B is after 1.0 (decided 2026-12-18); it needs 2F's shim |
| 4D README and landing copy | After Phase 3, or sooner with spare capacity (touches README and `docs/` only) | The owner's sign-off on the copy |
| 5B Live session | Spike any time (touches `iso/` only) | 2F, for Welcome and launcher names |
| 5C ISO from the repo | Any time | 2E |
| 7A Install on Debian | Paused at alpha (`install-debian/`); revisit when the owner reopens it | A new design; 3A |

---

## Phase 2 — Fix Bugs and Remove Omarchy *(Active, Primary)*

Kaizian still carries much of the Omarchy tree it was ported from. Measured on `dev` at `b04779f` (2026-12-11):

- **1,941 files** mention Omarchy (**16,539** times); **946** files or folders carry it in their name.
- `base/` holds **13,384** of those mentions, **618** `omarchy-*` commands, and **426** upstream migrations that a fresh install marks as done without running.
- **132** files in `base/` still call `pacman`, `yay` or `makepkg` (49 of them migrations).
- User-facing names: `~/.config/omarchy` (384 uses), `~/.local/state/omarchy` (359), `~/.local/share/omarchy` (48), `~/.cache/omarchy` (6); `omarchy-shell` in QML (84); 43 `omarchy.*` widget IDs in `shell.json` layouts.
- Leftovers for hardware Kaizian does not support (Apple, Qualcomm and arm64 package lists in `base/install`), and upstream's `.github` and `.greptile` folders inside `base/`.

Also open: nothing outside `apt` reaches installed machines. `kaizian-update` runs `apt dist-upgrade` only, so fixes to the files the image copies in (`base/`, Settings, Welcome, plugins, `/usr/local` tools, extras) reach existing installs only by reinstalling. Lanes 2E and 3A close that gap.

### 2A Guard Against New Omarchy Names *(Done)*
- [x] Add an Omarchy count check to [tests/menu-settings-audit.sh](tests/menu-settings-audit.sh): it records the current count per folder in [tests/omarchy-baseline.tsv](tests/omarchy-baseline.tsv) and fails when any count goes up, so every merge can only lower it; `--rebaseline` locks in lower counts. [NOTICE](NOTICE), this roadmap and the compatibility shim (`compat/`) are exempt.
- [x] Extend the existing Arch check to fail on any new `pacman`/`yay`/`makepkg`/`mkinitcpio` call, in every folder (baseline: 733 uses).

### 2B Bugs and Polish *(Continuous)*
- [ ] Fix bugs reported by testers and found in VM runs as they come, in small per-area branches.
- [x] **Logging out goes through Plymouth and comes back on the password.** *(2026-12-18: [base/bin/kaizian-greeter](base/bin/kaizian-greeter) is greetd's login screen: plymouthd draws the machine's boot theme, stock or the lock screen's, asks for the password as the disk unlock does, greetd checks it; the installer and kaizian-desktop's postinst switch greetd's `default_session` to it. The owner's logout of 2026-12-17 hung on bt-agent ignoring SIGTERM for the user manager's whole stop timeout: `TimeoutStopSec=2s` on its unit. Checked in the VM, QEMU and VirtualBox: logout, wrong password, right password, desktop. Decided by the owner on 2026-12-18: the greeter stays a root program under Debian's unpatched greetd (plymouthd answers root alone; a patched greetd would still need root for Plymouth and would make Kaizian carry a security daemon of its own), and one account per login screen stays: greetd's `initial_session` names it, else the first account; other accounts sign in on a text console.)*
- [x] **One transition after the password, for every Plymouth theme.** *(2026-12-18: the splash's last frame (the stock quit frame, or a lock screen theme's `hold.png`) is Hyprland's default wallpaper and the startup cover's picture, so nothing moves until the desktop fades in; [base/bin/kaizian-splash-handoff](base/bin/kaizian-splash-handoff) hands the display over without the console in between ("Kaizian: Plymouth, greetd and the handoff" in [base/docs/boot-splash.md](base/docs/boot-splash.md)). Measured on the owner's laptop (i915, what each plane shows at 10 ms) on 2026-12-18: the black after the splash was plymouthd's own frame leaving with it, 1.4 s before Hyprland's first frame, plus one console frame at greetd's terminal takeover; now the splash ends only once a frame of the compositor's is on the display, fbcon is unbound while the splash is up (a getty binds it back), the splash's frame is painted into the fbdev buffer for the logout, and Hyprland's backing color follows the frame. On the laptop's logout: no console frame, no black between the splash and the desktop. QEMU's virtio-gpu still blanks 0.3 s at Hyprland's modeset, i915 does not.)*
- [ ] Hands-on hardware checks: screenshot tool (`Print`, region drag, window pick, editor, OCR, pin, scroll capture), Plain as the editor, Voxtype dictation, lock before suspend, the Welcome AI switch and its floating rule. *(2026-12-18, on the laptop with real keys and a pointer: Print, region drag, window pick and scroll capture bring the snap overlay up and a region saves and copies; OCR put Plain's two lines on the clipboard; Plain is the editor; Welcome floats. The annotation editor (`--editor overlay`) and the pin from its toolbar work too; the preview no longer wears 4A's title bar. Voxtype dictation: with Defaults > Dictation on Voxtype, the daemon runs, a record toggle starts and stops a transcription and the Overview tile follows it. Left: lock before suspend and the AI switch.)*
- [x] Welcome: keyboard arrow/Tab navigation between choice cards; install progress beyond simple polling. *(2026-12-18: the arrows, Tab and Shift+Tab move the pick along a page's cards (the layout presets apply as picked, as a click does), Backspace goes back, and a choice whose command fails is said so instead of polled for; checked on the laptop in a headless sway.)*
- [x] Settings: the pocket and the application icons. *(2026-12-18: Bar > Tray listed the status icons; the owner's word the same evening: the tray is not a thing to the user, the pocket is. Bar > Pocket now lists every widget on the bar with a switch that tucks it behind the pocket's mark or takes it out (the pocket's own `members` list in shell.json, which the running pocket follows at once), then the icons applications put on the bar with a switch that hides one, and the hidden ones whose application is not running; `lib/pocket.sh`, `omacontrol pocket tuck|free <id>` and `pocket icon hide|show <id>`. Checked on the laptop: the page, and a tuck and free from the command line moving the keyboard layout widget into the pocket and back. Later the same evening: Appearance > Menu Bar > Pocket opens the page from the menu; and the menu's Bar Background entries, which Buoybar ignored (it read the old `bar.transparent` key, not the `bar.background` kaizian-bar writes), are now Transparent, Gradient and Solid through `kaizian-bar look`, offered on Settings > Effects as well; Buoybar reads the background key. Checked on the laptop: the three looks on the live bar, the menu rows, the Effects page. Then, at the owner's word: Hyprland blurs behind the bar and the dock whenever the bar has a background (gradient and solid, not only glassy; off for transparent), through the same toggle `kaizian-bar` keeps in step. And: windows default to 98% opacity focused and 95% unfocused (looknfeel.lua), and the menu's Window Opacity rows (opaque, transparent, glassy) are gone; the command and Super+Backspace stay, Settings > Windows has the sliders.)*
- [x] Port or drop the system tuning in `base/etc` that the image never installs (it ships only to `/usr/share/omarchy/etc`): logind (power key, lid on external power, inhibit delay), faster shutdown and `NOFILE` limits, the session/user slice memory protection, the sleep login-recover and shutdown-splash drop-ins, resolved (no LLMNR/mDNS, Docker DNS), Docker's `daemon.json`, PipeWire's rtkit, cups-browsed hardening, thermald on DYTC ThinkPads, plocate on AC only, dirmngr keyservers. Each needs a VM check before it goes in. *(2026-12-18: `desktop_system_tuning` in [chroot/desktop.sh](chroot/desktop.sh) installs the ported ones, each with its reason, and names the dropped ones with theirs: thermald (not in the image), Docker's `DefaultDependencies=no`, plocate's AC condition (never true without power-supply information), the shutdown-splash set and the splash hold (upstream's Quickshell handoff; Kaizian's is `kaizian-splash-handoff`). Also in: `kaizian-login` as greetd's PAM service (sessions recorded as Wayland), the user-sessions and ufw unit overrides, the keep-shell drop-in, the DRM wait before greetd. Every value checked in the QEMU VM after a reboot; lock before suspend checked there too (secure before `sleep.target`). The sysctl, udev, tmpfiles, modprobe and NetworkManager files in `base/etc` are still uninstalled: hardware tuning for a check of its own.)*
- [x] **msn-ctrl is Workspaces, `kaizian.msn-ctrl`.** *(2026-12-18, the owner: the plugin's name on screen is Workspaces and its id `kaizian.msn-ctrl`; the folder, manifest, IPC targets (`kaizian.msn-ctrl`, `-state`, `-spaces`), the shipped shell.json and the eight `kaizian-layout` presets follow, and migration 0008 renames the id in an existing account's shell.json (plugins, bar entries, a Pocket's members, the center anchor). The shell kept `kaizian.*` for its built-ins: [PluginRegistry.qml](base/shell/services/PluginRegistry.qml) now lets a packaged plugin carry such an id, and a user copy of the same id still takes its place; `kaizian plugin add` still refuses the namespace. Checked on the laptop with the plugin, the registry and `kaizian-layout` overlaid and its shell.json migrated: the bar's spaces, the overview and Alt-Tab answer under the new id.)*
- [x] **One workspace indicator: the built-in `kaizian.workspaces` widget is retired.** *(2026-12-18, the owner: the bar editor listed two widgets named Workspaces, the shell's built-in number row from Omarchy and Kaizian's own (`kaizian.msn-ctrl`). The built-in one and Buoybar's unused copy are gone; the shell's fallback layout and the left section's anchor name `kaizian.msn-ctrl`; migration 0010 gives a bar that still held the old widget Workspaces in its place. Checked on the laptop with the files overlaid: the plugin list has one Workspaces, and its own bar is unchanged.)*
- [ ] Cover every fixed bug in [apps/settings/tests/run.sh](apps/settings/tests/run.sh) or the menu audit where it can be tested. *(2026-12-18, from a keyboard-driven Settings walk in a headless sway on the laptop ([tests/walk/sway-walk.sh](tests/walk/sway-walk.sh), for a desktop whose session is locked): Overview's tiles showed nothing for 5-7 s after a press; the Dictation tile said Ready with voxtype stopped; repeated lock-screen setters queued one call per arrow press; a menu group offered rows the menu hides (AliDNS); `kaizian-settings apps.nvim` opened the Neovim page on a laptop with no nvim and wrote a config. All fixed; tests cover the tile, the group and the tray. The System Menu gained quick options for the major settings, each with a More… into Settings.)*
- [x] **LocalSend is `kaizian.localsend`:** the plugin was `io.github.nobledoodle.localsend`, a third-party id from before it was Kaizian's own. *(2026-12-18: the folder, manifest, QML, the shipped shell.json, every layout preset in [bin/kaizian-layout](bin/kaizian-layout), `kaizian-menu-share`'s IPC calls, the extras piece's source path, the walk test and the shell skill carry the new id; [base/migrations/0009.sh](base/migrations/0009.sh) renames it wherever an existing account's shell.json has it (bar entries, a Pocket's members, plugins, disabledPlugins) and removes a stale plain copy under the old id from the account's plugin folder; its state folders never carried the id. The shell's registry rule for packaged `kaizian.*` plugins comes from the msn-ctrl lane. Checked on the laptop after the migration and a shell restart: the widget sits after the pocket on the bar, `kaizian-shell kaizian.localsend refresh|share` answer, the old target is gone, the receiver holds its port, and Share > Files from the menu opens the panel with the file staged.)*

### 2C Delete Cruft *(Done)*
- [x] Remove every script and migration that only makes sense on Arch (the 132 files above), keeping Debian replacements in `bin/debian/` where a feature is still wanted. Arch calls are gone from everything Kaizian runs; what remains is in `base/docs`, `skills/` and the package maps (items below), plus the tests that check for them.
- [x] Retire the 426 upstream migrations and start a Kaizian migrations folder (numbered from `0001.sh`; Kaizian's one migration, Theme Sync off the bar, is `0001`), so `kaizian-update` runs only Kaizian's own migrations.
- [x] Remove package lists and helpers for hardware Kaizian does not support (Apple, Qualcomm, Snapdragon, arm64), upstream's `.github`/`.greptile` folders inside `base/`, and `base/install` steps the image no longer runs (112 files nothing reached; the hardware quirk fixes stay in git history for any Debian port under 2B).
- [x] `base/docs`: the docs for what Kaizian does not have are gone (systemd-boot, the pacman update process, local models, upstream's test suites and installer skills).
  - [x] What stays is rewritten for Kaizian: `file-layout.md` (where the image puts things), `regions.md`, the menu guards, passwordless sudo; the unused lifecycle dispatcher's doc and step are gone, and the upstream boot splash is marked as not used yet.
- [x] Replace the Arch-mapped package lists (`packages/omarchy-4.6*.map`) with native Debian manifests; keep the mapping only for third-party plugin dependencies (2F shim).
  - [x] The image installs [packages/kaizian-desktop.list](packages/kaizian-desktop.list) (149 Debian names); the core list moves out of `chroot/image.sh` with 2D.
  - [x] On demand, everything resolves through [packages/kaizian-catalog.list](packages/kaizian-catalog.list) (344 names, Debian's where one package does it); [packages/upstream-names.list](packages/upstream-names.list) translates 135 upstream names for third-party plugins. Kaizian's menu and commands use catalog names only (the audit checks).
- [x] Replace skills/import.py, which generates skills from the upstream tree, with standalone Kaizian skills for `kaizian-*` commands, Debian paths, plugins and Floating Mode.
  - [x] The generator and its overlay are gone; `skills/kaizian-*` is edited directly.
  - [x] Rewritten as Kaizian's own: no "Omarchy 4.6 on Debian" framing or not-ported lists (every command works with apt), `kaizian update`/`channel`/`reinstall` described as they are, and `kaizian-contribute` reports to Kaizian's repository. Command and path names follow 2F; Floating Mode joins with 4A.

### 2D Split the Image Build into Reusable Functions
- [x] Turn [chroot/image.sh](chroot/image.sh) into sourceable functions (APT sources, kernel, NVIDIA, Limine, Snapper, desktop, defaults, sealing), the way [chroot/desktop.sh](chroot/desktop.sh) and [chroot/defaults.sh](chroot/defaults.sh) already work, so the image build, the install on Debian (7A) and [tests/live-target.sh](tests/live-target.sh) call the same code.
- [x] No change in behavior: the image built before and after must list the same packages and files. *(Checked statically: expanded, the new `image.sh` runs the same commands in the same order; confirm with the next image build.)* *(Confirmed 2026-12-13 against the last image from before the split (12-10): nothing lost once `system_nvidia` names the NVIDIA userspace again (the backports pin had let apt drop CUDA, NVENC, Vulkan and the 550 `libnvidia-cfg1`), and only intended additions: the 16 extras as packages and Debian's connectivity check.)*

### 2E Third-Party Packages
Package what [extras/build.sh](extras/build.sh) builds as `.deb`s in the signed repo (`debian/control`, real `Depends:`, maintainer scripts), so installed machines receive updates. Package names are Kaizian's from the first build, so no rename follows later:
- [x] **First:** `ghostty` (default terminal; heavy Zig build; needs security updates), `xdg-terminal-exec` (`0.14.4`, newer than Debian's `0.12.3`, replacing today's `dpkg-divert`), `gpu-screen-recorder` (its `cap_sys_admin` capability set in `postinst`). [debs/pack-extras.sh](debs/pack-extras.sh) packs every built piece by [debs/extras.list](debs/extras.list); the image installs the packages, so dpkg owns their files.
- [x] **The image uses kaizian-core's pin** (Hyprland's stack by source package) and plain apt, no `-t`, as a machine installed from packages does: kitty, foot, NetworkManager and PipeWire's tools now come from trixie. NVIDIA and an opt-in backports kernel keep `-t`. Files copied from the checkout lose group and other write. *(Resolved in a Debian 13 container; the next ISO build confirms.)*
- [x] Limine as a package (pinned, replacing the git clone in the image build; its EFI binary moves out of `/usr/local`, so `limine-snapper-sync` and the installer change with it: VM test). *(Pinned to `v11.4.1-binary` in `debs/versions.env` (commit and binary sha256); `system_limine` installs it to `/usr/lib/kaizian/limine`, which `kaizian-boot-limine` ships; `limine-snapper-sync` reads it there, and from `/usr/local` on alpha installs. VM: installed, the ESP's loaders recopied from the new path, rebooted and unlocked.)*
- [x] **Then:** `qtengine`, `capitaine-cursors`, `herdr`, `tzupdate`, `kaizian-disktree`.
- [x] **Migrated apps**, from pinned upstream plus Kaizian's patches as `kaizian-hyprbars` is built (their sources move to Kaizian forks in 2H): `kaizian-snap` (screenshot and annotation), `kaizian-plain`, `kaizian-calc`, `kaizian-write`, `kaizian-aether`, `kaizian-screensaver` (with `ttfx`). Forking is 2H's job. Packed as named; `ttfx` is its own package.
- [x] Publish: `debs/publish.sh build dev` with the packed extras (then test, stable), so `kaizian-update` updates them on installed machines (alpha installs are not migrated: see 3A). *(dev published 2026-12-12 (`kaizian-pkg` `2f67494`), test the same day; on 2026-12-13 Aether 4.33.0+kaizian.7, Plain 0.4.2+kaizian.2 and Disktree 0.11.0+kaizian.1 were rebuilt and all 18 packages went dev → test → stable (`kaizian-pkg` `f906765`), on the owner's go-ahead.)*
- [x] **Ferricone Player in Kaizian's repository** (2026-12-19, at the owner's word): `ferricone` is an extras piece made from the release's own .deb (`deb+` sources in [extras/build.sh](extras/build.sh): pinned by sha256, files as released, the dependencies resolved to Debian 13's, t64 libraries included), packed by [debs/pack-extras.sh](debs/pack-extras.sh) as `<version>-0kaizian1`. It is not in the image: the catalog lists it as `deb`, a package installed on demand from Kaizian's repository (`kaizian-pkg-add ferricone`), and `desktop_extras` leaves such packages out. Ferricone's dev branch (`44f1bea`) follows Kaizian's theme, leaves window buttons to Kaizian, and leaves a `-0kaizianN` copy's updates to kaizian-update. Pinned to Ferricone 1.4.0 (released 2026-12-19 with that support; 1.3.0 was the first pin, built, smoke-tested and installed on the laptop).
- [x] **CI builds the packages** (2026-12-13): `.github/workflows/packages.yml` builds, smoke-tests and packs the extras pieces whose pin changed on dev (`debs/ci-pieces.sh`), as the run's `debs` artifact; `debs/publish.sh --run <id>` promotes that artifact. Signing stays on the key's host. `checks.yml` (ShellCheck, Settings, menu audit, dock tests) runs on every push, `package-lists.yml` when the package lists change. The ISO is not built in CI.
- [x] **Not packaged:** AI agent installers and `openclaw` (fast-moving; AI is optional), Helix and hex (upstream ships `.deb`s), Zen (fast releases; keep the verified installer), vendor apt repositories (Brave, Chrome, Edge, Vivaldi, Firefox, mise, Sublime Text) kept pinned with verified keyrings. The Zed and Emacs presets are scripts only and fold into `kaizian-desktop` (3A). `kaizian-quickshell` stays on demand only.

### 2F Rename Omarchy to Kaizian *(One Owner, Freeze Windows)*
Scripted, one commit per area, tests and a VM install after each step:
- [x] **Step 1, on-screen text:** menus, notifications, Settings and Welcome text, translations, About. The audit fails on Omarchy in any translation, menu label or alias. Paths shown on screen (`~/.config/omarchy/...`) change with step 3.
- [x] **Step 2, commands:** `omarchy-*` becomes `kaizian-*`; the old names stay as links in the compatibility shim. 625 commands and the router ([tools/rename-commands.py](tools/rename-commands.py)); [compat/commands.list](compat/commands.list) names the old ones, which the image links. Wayland layer names, window classes and unit names that look like commands wait for steps 3 and 4; plugins keep working through the links.
- [x ] **Step 3, paths:** `/usr/share/omarchy` → `/usr/share/kaizian`, `~/.config/omarchy` → `~/.config/kaizian`, `~/.local/state/omarchy` → `~/.local/state/kaizian` (and the share and cache folders), with an idempotent migration for alpha installs and links in the shim. Also systemd units, polkit policies, the glyph font (`kaizian.ttf`) and the Hyprland Lua framework. *(Done 2026-12-11 with step 4: [tools/rename-names.py](tools/rename-names.py); booted and checked in a VM.)*
- [x ] **Step 4, shell identifiers:** `omarchy.*` widget and plugin IDs become `org.kaizian.*` (bar, Pocket, dock, runner, lock screen, notifications, OSD, polkit prompt, wallpaper and idle services, Theme Sync), rewritten in existing `shell.json` layouts by the migration.
- [x ] **Compatibility shim, minimal:** old command names, paths and the `qs.Commons`/`qs.Ui` QML imports that unchanged third-party plugins expect. One removable folder; packaged as `kaizian-compat` in 4B. *(Old command names, `/usr/share/omarchy` and `~/.config/omarchy` links, `OMARCHY_PATH`, manifests' `"omarchy"` metadata; `compat/commands.list`. Packaging as `kaizian-compat` waits for 4B.)*
- [x] **Prose pass:** "Omarchy" stays only where it must: credits and fork notes, upstream issue references, the compatibility code and its tests, the upstream-name map, upstream-version test fixtures and the plugin-conversion skill (391 mentions to 256, most in the audit's own checks, the compatibility code and the convert-plugin skill). Comments that meant the project Kaizian came from say "upstream"; ones that described Kaizian say Kaizian. Stale facts fixed on the way: the nonexistent `omarchy-settings` package (one message users see, in `kaizian-sudo-passwordless`), the manual's per-language sites, the themes' intro and loop packages, and the app skill's "no package repository".
- [x] **Names left after the prose pass** (2G checks them): ~~the lockscreen plugin's boot-splash feature builds on upstream's stock Plymouth theme, still named `omarchy.plymouth` in `base/default/plymouth`~~ *(done: `base/default/plymouth` is Kaizian's own splash, `kaizian.plymouth`, with its pieces drawn by `kaizian-art`; the plugin reads the installed one first)*; ~~the Emacs preset installs scottjones's `omarchy-emacs` under its own `omarchy-*` command names~~ *(done: forked as `NobleDoodle/kaizian-emacs` `v1.10.1-kaizian.1` with Kaizian's commands and paths; its colors now follow the theme, since upstream looked for the current theme under `omarchy/` and never found it on Kaizian)*
- [x] **LocalSend controller:** *(Kaizian builds its own; see 2H.)* its released binary (`controller-v2.0.4`) still keeps its identity in `~/.local/state/omarchy/localsend-controller`; the next controller release moves it to `kaizian/` (the source stays matched to the pinned release until then).
- [x] The final paths are settled here, before Kaizian's own packages (3A), so installed machines switch paths once. *(Settled by steps 3 and 4: `/usr/share/kaizian`, `~/.config/kaizian`, `~/.local/state/kaizian`, `~/.local/share/kaizian`, `~/.cache/kaizian`, `org.kaizian.*`.)*

### 2G Full Menu and Settings Walk, Then Bare Metal *(Gate)*
- [ ] Walk every System Menu route, submenu, toggle, installer and helper on the renamed tree and fix everything still broken on Debian 13. *(2026-12-13: the menu walk ran in the test VM (274 conditions, 41 Settings pages and 114 actions ok; the HANGs were pickers and prompts) and the Settings walk on a laptop (every control on 41 pages). Fixed from them: Reset Shell gave upstream's bar; a bar plugin switched to live lost its built-in widgets; Share collided with Kaizian's LocalSend receiver; pactl was never installed; the AI switch flickered; stale extras doubled launchers and replaced Aether; Welcome drew Omarchy's logo. Left: the menu walk on the laptop, where Wi-Fi, Bluetooth, brightness and power rows do real work.)* *(2026-12-18: the menu walk ran on the laptop (`WALK_ON_HARDWARE=1`): 316 conditions, 123 actions and 42 Settings pages ok, 48 hangs that are pickers, terminals and windows that stay, no failures; 66 rows left to a person (radios, display, DNS, updates, channel, the shell's restart). Its journal check found the speaker-tuning service restarting every two seconds with no tuning, and the camera relay unit templates installed unrendered; both fixed. The Settings walk ran keyboard-driven in a headless sway while the session was locked (every page but Displays), then the Network page with a pointer. Still by hand: the radios, display scale and text size rows, the Displays page, and the hardware checks of 2B.)*
- [ ] Expand [tests/menu-settings-audit.sh](tests/menu-settings-audit.sh) and [apps/settings/tests/run.sh](apps/settings/tests/run.sh) to cover what the walk found. *(Added 2026-12-13: the shipped shell.json is the bar a new install has; a bar plugin's widget snapshot is assigned, not passed to createObject; every tool Settings depends on is installed by the image; the Settings walk fails a control whose write failed and runs where polkit treats it as the desktop session.)*
- [ ] Install from a cache-backed ISO on bare metal and verify cleanly.

### 2H Cut Every Dependency on Omarchy *(Gate)*
Goal: Kaizian builds, installs and runs with nothing fetched from, called on or named after Omarchy's projects, servers or repositories. Upstream credit stays in [NOTICE](NOTICE) (the MIT license requires it), and the compatibility shim stays for third-party plugins (it is Kaizian's code, not a dependency). Inventory taken on `dev` at `5dac118`:
- [x] **Apps built from Omarchy's repositories:** [extras/build.sh](extras/build.sh) fetches pinned tarballs from `omacom/*`: `omarchy-screensaver`, `ttfx`, `omacalc` (`omacom-io`), `omasnap`, `plain`, `omawrite`, `aether` (plus the prebuilt `aether` binary from its releases). For each: fork into a Kaizian repository under its Kaizian name (`kaizian-screensaver`, `kaizian-snap`, `kaizian-plain`, `kaizian-calc`, `kaizian-write`, `kaizian-aether`; `ttfx` keeps its name), build from the fork, or replace or drop the app. A fork carries Kaizian's names throughout (see 4C) and keeps upstream's license and credit. Third-party sources (`scottjones/omarchy-emacs`) are fine as upstream but get the same review. *(2026-12-11: forked with full history at the pinned tags to `NobleDoodle/kaizian-screensaver`, `ttfx`, `kaizian-calc`, `kaizian-snap`, `kaizian-plain`, `kaizian-write`, `kaizian-aether` (with upstream's v4.33.0 binary as a release asset); [extras/build.sh](extras/build.sh) builds from them, sources checked identical to upstream's tarballs.)*
- [x] **Kaizian names inside the forks** (binaries, desktop entries, window and layer names, icons, theme, language and settings paths; each fork's `v<upstream>-kaizian.1` tag pinned in `extras/build.sh`, build pieces named after their packages): `kaizian-screensaver`, `kaizian-calc`, `kaizian-write`, `kaizian-snap` (with its Debian 13 fixes), `plain` (paths only; the program keeps its name). Since the 2F rename, Calculator, Write, Plain and Snap read Omarchy's theme path and the screensaver mapped `org.omarchy.screensaver`: the forks fix both. `ttfx` needs no change (no Omarchy at runtime).
- [x] **Aether:** `NobleDoodle/kaizian-aether` `v4.33.0-kaizian.1` themes Kaizian (`internal/kaizian`: Kaizian's theme folders, `kaizian-theme-set`, `kaizian-shell`; updates through `kaizian-update`) and is built from source by `extras/build.sh` (Go 1.25.14, Node 22.24.0, Wails 2.16.0, pinned): its Go, update and frontend tests pass on Debian 13. *(2026-12-12, `v4.33.0-kaizian.2`: an install still ran upstream's Aether because a stale `out/extras/aether` piece was laid over the package (the image side is fixed separately). The fork follows a theme switch made elsewhere by `theme.name` (its Kaizian tab's Current badge too), `aether --current-theme` reads Kaizian's theme, and it reports its own version. Checked in Debian 13 with headless sway: Aether shows the current theme, and switches from Aether reach `kaizian-theme-set`. `v4.33.0-kaizian.3`: users see it as **Theme Maker** (launcher entry, window title, header, About, dialogs, notices) with Kaizian's katakana-ka mark in the theme's accent; the `aether` command, `kaizian-aether` package, `aether.desktop` and `Icon=aether` keep their names, and About credits Aether. `v4.33.0-kaizian.4`: a theme it saves gets Kaizian's modes (0755 folders, 0644 files), not a downloaded wallpaper's 0600. `v4.33.0-kaizian.5`: a **Remake preview** button on the user's themes takes the theme's preview.png with `kaizian theme preview`, the same photographed desktop as every built-in preview; `v4.33.0-kaizian.6` says why one failed. `v4.33.0-kaizian.7` offers the preview after a new theme is saved and applied, saying it takes about three minutes. `kaizian theme preview` itself had been broken since the rename (its tiled windows' classes became floated ones) and stopped on root-only files in `/etc/skel`.)*
- [x] **Zed preset:** `kaizian-install-editor-zed` ran aps's `omazed`, which wrote its hook through the compatibility shim and looked for the theme under `omarchy/`, so Zed never followed Kaizian's theme. Forked as `NobleDoodle/kaizian-zed` `v2.3.0-kaizian.3` (MIT, full history): command `kaizian-zed`, hooks in `~/.config/kaizian/hooks/<name>.d/`, the theme read from `~/.local/state/kaizian/current`; built by [extras/build.sh](extras/build.sh). Migration 0003 moves accounts set up with `omazed`. The fork also fixes what kept Zed untouched on Debian whatever the paths: the generator needed gawk's `strtonum` and Debian's `awk` is mawk. *(Checked in a Debian 13 container: the piece built by the recipe, real `kaizian-theme-set` switches move Zed's colors, and 0003 moves an `omazed` account; a VM check with Zed open is left for 2G.)*
- [x] **disktree** (not an Omarchy app, but it themed itself through `gpui-omarchy`, which reads only Omarchy's theme folders, so it ignored Kaizian's theme): [NobleDoodle/kaizian-disktree](https://github.com/NobleDoodle/kaizian-disktree) `v0.11.0-kaizian.1` (fork of `tobi/disktree`, MIT) builds with [NobleDoodle/gpui-kaizian](https://github.com/NobleDoodle/gpui-kaizian) `v0.1.3-kaizian.1` (fork of `huacnlee/gpui-omarchy`, MIT) through `[patch.crates-io]`; it reads and follows `~/.local/state/kaizian/current`, with no Omarchy in its messages. [extras/build.sh](extras/build.sh) builds it from source with Debian 13's `rustc-web` (1.96) instead of upstream's release binary; still the `kaizian-disktree` package, program `disktree`. Both forks' tests pass on Debian 13; under headless sway it took a theme's colors and followed a switch.
- [x] **Optional file managers, Flea and Strata:** both read the theme under `omarchy/` and called `omarchy-*` commands, so on Kaizian neither took the theme nor followed a switch, and both showed Omarchy in their text. Forked with full history as `NobleDoodle/kaizian-flea` `v0.4.3-kaizian.2` (of `thisisgm/flea`) and `NobleDoodle/kaizian-strata` `v1.3.1-kaizian.1` (of `lgse/strata`, built without its in-app updater): Kaizian's theme, toggle, language, plugin and catalog paths and commands, Kaizian in every catalog, Arch packaging and release workflows gone. They stay optional, so they are not `extras/build.sh` pieces (every extra goes into the image): each fork's `packaging/kaizian-release` builds a release tarball in a Debian 13 container, and `pkg/install/flea.sh` / `strata.sh` install it pinned by tag and SHA-256 (packages still `kaizian-flea`, `kaizian-strata`). Migration 0004 moves Flea's shelf pile, Flea's own key block and Strata's saved "Follow" mode. Installed from the pinned releases on test hardware, both repaint live on every `kaizian-theme-set` switch. *(Left as upstream drew it: Flea's activity and empty-folder mark is a square spiral redrawn from Omarchy's logo; the `omarchyPlugin` key of Flea plugin manifests stays so third-party Flea plugins load.)*
- [x] **Wallpapers:** [chroot/desktop.sh](chroot/desktop.sh) downloads `omacom/omarchy-themes-backgrounds` and deletes the Omarchy-branded images. Host Kaizian's own wallpaper set (licenses checked per image) and build from it; drop the clean-themes deletion list once nothing Omarchy-branded can arrive. *([NobleDoodle/kaizian-wallpapers](https://github.com/NobleDoodle/kaizian-wallpapers) `v2026.12.11`: upstream's `v2026.12.01` without the 24 branded wallpapers and Anduril Bluechip, 74 wallpapers; `clean-themes.sh` now only checks.)*
- [x] **Themes in-tree:** review `base/themes` (upstream's themes, MIT): keep, re-credit in NOTICE or replace; no theme names or `authorUrl` pointing at Omarchy (`kaizian-theme-set-obsidian`). *(Credited in NOTICE with every fork; Lumon's Neovim colors no longer load the unlicensed `omacom-io/lumon.nvim`, generated themes load `NobleDoodle/aether.nvim`.)*
- [x] **Omarchy's servers, called at runtime:**
  - [x] Geolocation `geo.omarchy.org`: weather location ([base/bin/kaizian-weather-location](base/bin/kaizian-weather-location), the weather panel) and the timezone guess in [base/install/provisioning/setup-form.sh](base/install/provisioning/setup-form.sh). Move to a neutral provider or Kaizian's own endpoint. *(One helper, `kaizian-geolocate`, asks ipinfo.io's free tier; the provider is chosen there only. The weather panel's "Use automatic location" names ipinfo.io.)*
  - [x] Connectivity check `ping.omacom.io` in NetworkManager's config and the network panel's captive-portal URL: use Debian's or a Kaizian endpoint. *(Debian's `network-manager-config-connectivity-debian` is now in the desktop list, so NetworkManager checks `network-test.debian.org` (the image installed no check before); the panel's sign-in link uses the same URL; the unused Omarchy config is gone.)*
- [x] **Links to Omarchy's sites:** `omarchy.org/themes` in `kaizian-theme-install`, about 40 `*.omarchy.org` and country-domain links in `base/default/i18n/locales.json`, polkit `vendor_url`s. Point them at Kaizian's pages or remove them. *(The language list's `site` links were unused and are gone; the theme catalog pointer is dropped; polkit, Obsidian and plugin README links go to Kaizian's repository.)*
- [x] **Kaizian's own Omarchy-named repositories:** the LocalSend controller comes from the `omarchy-localsend` repository; rename it (GitHub redirects old URLs) along with its next release (2F item). *(Resolved without touching that repository, which stays the Omarchy plugin: Kaizian builds the controller from the plugin's own `controller/` as `kaizian-localsend-controller` (`extras/build.sh`, `repo:` source), with Kaizian's state and socket paths; the plugin downloads nothing.)*
- [x] **Examples and help text** that suggest `omarchy-*` repository names (`kaizian-plugin-add`, `kaizian-theme-install`, `kaizian-games-vibes-install`): Kaizian names.
- [x] **Old experiment:** `tests/kaizian-trial*.sh` (and `server-run.sh --trial`) cloned Omarchy 4.6 to stage it on Debian: removed.
- [x] **Agent skill prose:** [skills/kaizian/kaizian.md](skills/kaizian/kaizian.md) still says everything underneath keeps Omarchy's names, which the rename made untrue; rewrite with the 2F prose pass.
- [x] **Speed test:** the panel ran `/usr/lib/kaizian/speedtest`, which nothing shipped (upstream's client measured against `speed.omarchy.org`). Kaizian's own client, [files/kaizian-speedtest](files/kaizian-speedtest), measures against Cloudflare's public speed test with parallel streams (2 s warm-up, 5 s window); the image installs it. Package it with the desktop pieces in 3A.
- [x] **Time servers:** the unused `timesyncd` drop-in naming `ntp.omarchy.org` is gone; Debian's own pool is the fallback.
- [x] **Guard:** check 9 of [tests/menu-settings-audit.sh](tests/menu-settings-audit.sh) fails on any Omarchy host or GitHub account (omacom, omacom-io, basecamp) outside Markdown, NOTICE, the roadmap and comment lines. Its `url_pending` list named what 2H still had to replace and failed on stale entries; it is empty now.

**2H is done when** a clean ISO build, run with outbound access limited to Debian, Kaizian's repositories and the pinned third-party sources, succeeds, and an installed system makes no request to an Omarchy host (checked with a VM's DNS log over a full menu and Settings walk). *(Met 2026-12-13: `tests/fenced-build.sh` built the ISO with every build container behind an allow-list proxy (the report lists every host reached; nothing outside the list was needed), and the VM's packet trace over the full menu walk showed no lookup of an Omarchy, omacom or Basecamp host.)*

**Phase 2 is done when** Omarchy appears only in NOTICE, the shim and the code that keeps Omarchy's plugins, web apps, commands and settings working on Kaizian (compatibility is allowed: owner, 2026-12-13), nothing is fetched from or called on Omarchy's projects or servers (2H), no Arch tooling remains, every menu and Settings route works, and a bare-metal install passes.

---

## Phase 3 — Kaizian's Own Packages *(Next)*

### 3A Kaizian's Own Packages
Kaizian's own files become packages in the signed repo, so updates and the install on Debian (Phase 7) deliver them. The image installs them from the channel's repository (below), and [debs/check-system.sh](debs/check-system.sh) checks that the packages install exactly what the image's own steps produce.

| Package | Contents |
|---|---|
| `kaizian-core` | `kaizian-update`, `-channel`, `-version`, `-last-update`, `-debug`; the package layer, menu guards, browser wrapper, apt periodic settings |
| `kaizian-desktop` | The desktop tree, `kaizian-layout`, `kaizian-window`, fonts, uwsm environment, polkit policies, user units, `/etc/skel` defaults; `Depends:` on the desktop package set, `kaizian-settings` and `kaizian-welcome` |
| `kaizian-settings`, `kaizian-welcome` | The Settings and Welcome apps, each its own package (recipes in `debs/recipes/`, checked by [debs/check-apps.sh](debs/check-apps.sh); plan in [debs/PACKAGES.md](debs/PACKAGES.md)) |
| `kaizian-plugins` | Buoybar, dock, lock screen, Workspaces, runner, Pocket, LocalSend, Theme Sync |
| `kaizian-themes` | `themes/` without the backgrounds; each theme's backgrounds are their own `kaizian-wallpapers-<theme>` package (25), which `kaizian-themes` depends on (GitHub refuses files over 100 MB) |
| `kaizian-icon-themes` | The GTK 3 theme and icon sets Theme Sync switches between |
| `kaizian-boot-limine` | Pinned Limine, kernel hooks, `limine-snapper-sync`, the boot look |
| `kaizian-snapshots` | Snapper configuration, the apt snapshot hook, snapshot restore; `Recommends: kaizian-boot-limine` |
| `kaizian` | Metapackage: core, desktop, plugins, themes |

- [x] **System-wide plugin folder:** the shell loads plugins from a system folder, with a user folder taking precedence. *(2026-12-13: Kaizian's plugins install into `$KAIZIAN_PATH/plugins` (`defaults_plugins`, the `kaizian-plugins` package); the shell, `kaizian plugin` and Settings read both folders and a user's copy wins; `kaizian plugin remove` and `update` leave the packaged ones to Kaizian. New accounts get an empty `~/.config/kaizian/plugins`. Checked on the test laptop with its copies moved aside: all eight load from the system folder, a user copy overrides and stepping back works.)*
- [x] **Nothing in `/usr/local`:** packages install to `/usr`. *(2026-12-14: the sources and the image use `/usr` (`/usr/bin`, `/usr/sbin`, `/usr/lib/kaizian`), so `debs/relocated.list` is empty and the build rewrites nothing; the five tree wrappers that only ran the `/usr/local` commands are gone, their help text now in the commands. No migration, as decided on 2026-12-11 (below): `kaizian-core` does not remove the copies alpha installs carry in `/usr/local`; they are reinstalled from a later ISO.)*
- [x] **Kaizian's own software as packages** (old 5.3; on dev 2026-12-14): `kaizian-settings` and `kaizian-welcome`; Theme Sync with `hyprchroma` in `kaizian-plugins` (planned as `kaizian-chroma`), beside Buoybar, the dock, the lock screen, msn-ctrl, the runner, Pocket and LocalSend; `kaizian-layout` in `kaizian-desktop`; the planned `kaizian-core` / `kaizian-shell` / `kaizian-defaults` as `kaizian-core` (`kaizian-update`, `-channel`, `-debug`, the package layer) and `kaizian-desktop` (shell, Hyprland defaults, fontconfig, `kaizian-art`, migrations); the Plymouth and Limine look in `kaizian-boot-limine` and the desktop. [debs/check-system.sh](debs/check-system.sh) finds nothing in the image that no package installs. The window-snapping helper in that list is not written yet: it is 4A's `kaizian-zones`.
- [ ] Channel-neutral versions and zero-rebuild `dev` → `test` → `stable` promotion, as for `kaizian-hyprbars`. *(The versions carry no channel and `debs/promote.sh dev test` moves the same files; left: the first promotion to test, signed by the owner.)*

- **The image is built from the channel's repository** (decided 2026-12-14, evening, correcting the morning's reading): the image build installs Kaizian's packages from the channel it is built for (dev, test or stable), exactly as that channel holds them, and builds or copies nothing of Kaizian's. Installing from the ISO copies that finished image to disk, offline. Publishing to the channel comes first, then the ISO.
- [x] **The image installs Kaizian's packages from the channel** (2026-12-14): `chroot/image.sh` installs every package in `debs/own.list` and `kaizian-hyprbars` at the channel's version (`system_kaizian_boot`, `system_kaizian_packages`); `kaizian-desktop`'s Depends now include every Debian package the image's own steps installed (`step-depends`). `debs/register.py` (recording copied files as installed) is gone, and the ISO build no longer builds packages. Still to check: an image built this way, installed, then updated.
- [x] **Kaizian's own packages on the dev channel** (2026-12-14, `kaizian-pkg` `0a5281a`): the 10 packages plus one wallpaper package per theme (`73b5c94`: GitHub refuses files over 100 MB, and `kaizian-themes` with every wallpaper was 162 MB). A clean Debian 13 container installs `kaizian` from the live channel. Test and stable on the owner's go-ahead.
- [x] **Republishing a rebuilt package whose version did not change** (2026-12-14, `0122c00`): each package records the commit its version comes from, so a rebuild is the same file (checked: 37 of 37 identical from a later commit) and the publish keeps the archive's copy.
- **Alpha installs are not migrated** (decided 2026-12-11): 0.1.x alpha installs keep their copied files and are reinstalled from a 1.0-era ISO; no migration installs the first packages on them.

### 3B Wallpapers Without Generative AI Art *(Done)*
Decided by the owner on 2026-12-13: `kaizian-themes` ships no wallpaper made with generative AI.
- [x] Review every background in `themes/` and record where each came from: artist or photographer, source and license.
- [x] Remove every image that was made with generative AI or whose origin cannot be confirmed. Replace it with human-made art or photography under a license that allows redistribution, or ship the theme with fewer backgrounds.
- [x] Credit each remaining image's artist and license. *(In each theme's `backgrounds/CREDITS.md` and in kaizian-wallpapers' `CREDITS.md`, not in NOTICE.)*
- *(2026-12-14: removed as AI-generated: kaizian's five (made with an image generator,
  kaizian_assets/wallpapers/prompt.txt), verdant's and scotch's Gemini images and scotch's
  "Amber-Green Painting on Woven Linen". Added from Wikimedia Commons, credited in each theme's
  backgrounds/CREDITS.md: a magenta aurora (kaizian), the Fanal laurel forest (verdant), Kilchurn
  Castle and Loch Morlich (scotch); eleven night photographs from Unsplash join the aurora in
  kaizian, chosen and ordered by the owner. Verdant's other 21 traced to Commons by
  image (2026-12-14): 20 credited, verdant-13-mossy-cascade removed as untraceable. Still open:
  the 74 in kaizian-wallpapers, and retaking the kaizian and verdant previews, which show the old
  images.)*
- *(2026-12-18: kaizian-wallpapers `v2026.12.17`: every one of Omarchy's uncredited or AI-generated
  wallpapers replaced with credited photographs, paintings and prints, each credited in its
  `CREDITS.md` (`408ae55`…`97d2bf8`); tokyo-night's and starship's removed with those themes
  (`b6b045f`); lumon became b-suite and jade-horse became jade. Kaizian pins the release in
  `chroot/desktop.sh` (`4814ed9`).)*
- Follow-up: retake the kaizian and verdant previews, which still show the old images.

**Phase 3 is done when** every Kaizian file is installed by a package, `kaizian-update` updates every Kaizian file, and no wallpaper Kaizian ships is generative AI art.

---

## Phase 4 — Planned Features *(After Phase 3)*

### 4A First-Class Floating Mode
Floating Mode as intentional and polished as tiling, for people coming from Windows and macOS, without losing Hyprland's keyboard speed. Already done: theme-aware `kaizian-hyprbars` window headers, Settings › Windows, blurred rounded corners, Close/Maximize/Minimize buttons, and minimize to the dock and taskbar.
- [x] **`kaizian-zones`**, the window-zones helper: records each floating window's size and position before it snaps or maximizes, so restoring returns it exactly; reads usable monitor areas from `hyprctl monitors -j` reserved insets on Hyprland 0.55, and from Lua `monitor.reserved` once 0.57+ is in `trixie-backports`. *(2026-12-17: [bin/kaizian-zones](bin/kaizian-zones); the zone and the saved geometry are window tags, so a reload keeps them and a window dragged out of its zone counts as unzoned; tiling's gaps and the title bar are accounted for; [tests/zones.sh](tests/zones.sh).)*
- [x] **Keyboard zones** (floating windows only; tiling bindings unchanged): *(2026-12-17: [base/default/hypr/zones.lua](base/default/hypr/zones.lua); only where the workspace layout is Floating, as decided by the owner; checked on the laptop, the monitor move against the stand-in only.)*
  - `Super+Left` / `Super+Right`: left or right half of the usable area (bar, dock and gaps accounted for).
  - `Super+Left/Right` then `Super+Up/Down`: quarters.
  - `Super+Up`: maximize; `Super+Down`: restore, then minimize on a second press.
  - `Super+Shift+Left` / `Super+Shift+Right`: move to the next monitor, keeping the zone.
- [x] **Header gestures:** double-click to maximize or restore; dragging a maximized or zoned window by its header restores its size under the cursor. *(2026-12-17: the title bar's maximize and double-click run `kaizian-zones toggle-maximize` (migration 0005 refreshes existing homes); the drag out of a zone is kaizian-hyprbars `1kaizian4` (`kaizian-zones-drag.patch`), which a running session takes on its next sign-in.)*
- [x] **Edge and corner dragging** with a translucent zone preview, snapping on release. *(2026-12-17: a drag by the title bar; kaizian-hyprbars runs `kaizian-zones drag-watch` and `drop`, the outline is [plugins/org.kaizian.zones](plugins/org.kaizian.zones) (migration 0006 adds it to existing accounts). The left and right edges are the halves, their top and bottom ends the quarters, the top edge maximize; Super + drag is Hyprland's own and does not snap.)*
- [ ] **Zone layouts picker** (`Super+Z`, or hovering the maximize button): 50/50, 60/40, three columns, quarters, one-plus-two; optionally offer the other open windows for the remaining zones. *(2026-12-17: `Super+Z` opens it (org.kaizian.zones), with halves, 60/40, thirds, two thirds, quarters, one-and-two and maximized; keyboard and mouse. Left: the other open windows for the remaining zones; the maximize button has no hover hook in kaizian-hyprbars.)*
- [x] **Alt-Tab as on Windows 11:** every window, as live previews. *(2026-12-18, the owner; [plugins/kaizian.msn-ctrl](plugins/kaizian.msn-ctrl) 1.3.0: a grid of live window captures that wraps, title and application under each, the selection framed in the theme's accent; every window on every workspace and monitor and the minimized ones, most recently used first (a minimized pick is restored, another workspace's is gone to); Settings › Windows › Alt-Tab › Only this workspace narrows it to the active workspace plus the minimized ones (`altTabOnlyThisWorkspace` on the plugin's bar entry). Corners follow `decoration:rounding`, the panel `active_opacity` and `blur:enabled` (see-through and blurred behind, or nearly opaque), re-read at every opening. Tab, Shift+Tab, the arrows, release Alt, Esc, hover and click. On the laptop: first frame 35 to 50 ms after the call, all previews by 40 to 95 ms, with 4 and 12 windows; other workspaces' and minimized windows capture like visible ones. Hyprland 0.55 has no `stableid:` selector, so picks (and a click on a window in the overview) had been doing nothing there: both now focus by address. Left for the owner's hands: the real Alt+Tab keys and the Settings row on screen, which scripts could not press or open. The same evening, plugin 1.4.0: a second switch, Scratchpad windows (on; `altTabScratchpads`), leaves windows on special workspaces out when off; and the switcher's layer surface is kept between uses, parked empty on the background layer, so the first frame is up 23 to 31 ms after the call. 2026-12-19, the owner: it stayed open after Alt was released. Hyprland 0.55 has no `hl.is_key_down`, the only release check upstream had; release binds on Alt in the switcher's submap (`transparent`, or they skip a release after Tab) close it about 50 ms after the release, and Esc, Enter and the arrows now work with Alt held. Checked with real key events on the laptop (ydotool): hold and release, quick taps, Tab twice, Shift+Tab, the arrows, Enter, Esc.)*
- [x] **The overview fans out a floating space's overlapping windows.** *(2026-12-19, the owner: on a workspace in Floating mode, Workspaces' overview spreads overlapping windows apart and shrinks them only as far as the stage needs, with the opening hand-over carrying each from its real place; a pile goes into centred rows. Windows opening or closing while it is up glide the rest to new places, keeping their order. Tiled spaces are drawn as before. [plugins/kaizian.msn-ctrl](plugins/kaizian.msn-ctrl) 1.5.0, `WindowModel.fanOutRects`. Checked on the laptop: a cascade of four becomes a 2x2 grid with no overlap; closing one with the overview open glides the rest in 240 ms without crossing; a tiled space is unchanged. Seen twice, not reproduced in seven later tries: right after new plugin files were deployed, the first screenshot after a close with the overview open stalled.)*
- [x] Mode switching (Tiling, Floating, Scrolling) in `kaizian-layout` and Settings › Windows; tune the `win11`, `macos` and `cinnamon` presets so they arrive complete. *(`kaizian-layout window-mode` and Settings › Windows switch the mode. Decided by the owner on 2026-12-18: the presets stay as they are and do not change the window mode; the mode is a separate choice in Settings › Windows.)*
- [x] **Saved layouts:** the layout on screen saved under a name and loaded again, beside the presets in Settings › System Layout. *(2026-12-19: `kaizian-layout save|load|saved|delete|rename` ([bin/kaizian-layout](bin/kaizian-layout)), one versioned file each in `~/.config/kaizian/layouts`: the preset it started from, the bar with every widget entry in order (Pockets and widget options included), where the menu opens, the dock and its pins, the taskbar, the default window mode and the title bar buttons; not the theme, wallpaper or fonts. A widget installed nowhere is left off and named; a name already saved is only replaced with `--force` (Settings asks). `state` says what is on screen: the saved layout last loaded or saved until anything changes, else the preset the bar, dock and taskbar match by arrangement, else Custom, which Settings shows as a card. The System Menu's System Layout lists them under Saved Layouts. [tests/saved-layouts.sh](tests/saved-layouts.sh) and apps/settings/tests/run.sh. On the laptop: saved, replaced, loaded, renamed and deleted from Settings with a real pointer, loaded from the menu, and the owner's own layout put back byte for byte.)*
- [x] **Title bar buttons:** Settings › Windows › Title bars sets which corner the buttons sit in, which of close, minimize, maximize and tile show, and their style: Kaizian (the symbols alone), Circles (macOS) or GNOME (round, a faint fill, symbols always); the macOS preset puts them at the left as Circles, and Welcome's Layout page offers the style and corner. *(2026-12-19: [files/defaults/hypr/kaizian-titlebars.lua](files/defaults/hypr/kaizian-titlebars.lua) is the one place title bars are configured (workspace-modes.lua's second setup, for a plugin no package installs, is gone); all three styles use kaizian-hyprbars' existing options, so no package rebuild. On the left the order is close, minimize, maximize from the corner, as on macOS; on the right close, maximize, minimize. Circles show their symbols on hover and go gray on an unfocused window, in the theme's red, yellow and green or, as the owner asked, in the theme's own tones (the accent's hue turned 30 degrees each way: Kaizian's purples). Close can be hidden only through a warning naming Super + W. A live preview on the page, the title centered or at the left. Presets: macOS left and Circles, elementary left and GNOME, Ubuntu right and GNOME, the rest right and Kaizian; a change by hand stays until the next preset; `kaizian-layout titlebar`, and saved layouts keep them. Migration 0014 refreshes the title bar file in existing homes. Checked on the laptop with every style, both corners and the joyful theme's colors from a scratch copy; [tests/titlebars-lua.sh](tests/titlebars-lua.sh), [tests/layout-titlebar.sh](tests/layout-titlebar.sh), Settings' tests.)*

### 4B Plugin Manager (`kaizian plugin`) *(After 1.0)*
Decided by the owner on 2026-12-18: the plugin manager ships after Kaizian 1.0, not before it. Its items are under [After 1.0](#after-10--plugin-manager-post-release); the system-wide plugin folder (3A) and the compatibility shim (2F) it builds on are done.

### 4C App Forks, Only Where Needed
- [x] Apps from Omarchy's repositories are forked (or replaced) in 2H. For other upstream apps, fork into a Kaizian repository only when its Debian or Qt 6.8 patches cannot go upstream, or Kaizian needs features upstream will not take; until then the 2E packages build pinned upstream releases with Kaizian's patches. *(Evaluated 2026-12-18: every Omarchy app the image ships is a Kaizian fork built from a pinned tag in [extras/build.sh](extras/build.sh): screensaver `1.3.1-kaizian.1`, Snap `1.27.0-kaizian.1`, Plain `0.4.2-kaizian.2`, Calculator `0.4.2-kaizian.1`, Write `0.7.9-kaizian.1`, Aether `4.33.0-kaizian.7`, disktree `0.11.0-kaizian.1` with `gpui-kaizian`; Flea and Strata as optional installs. The other extras (ttfx, herdr, qtengine, tzupdate, capitaine-cursors, xdg-terminal-exec, ghostty, gpu-screen-recorder) build upstream releases, qtengine and capitaine with build-time patches only: no fork needed.)*
- [x] A fork carries Kaizian's names throughout: binaries, `.desktop` files, window titles, icons, About. Names: `kaizian-snap` (screenshot and annotation), `kaizian-plain`, `kaizian-calc`, `kaizian-write`, `kaizian-aether`, `kaizian-screensaver`, `kaizian-disktree`. *(Evaluated 2026-12-18: packages all carry the `kaizian-` names. Programs: `kaizian-snap`, `kaizian-calc`, `kaizian-write`, `kaizian-screensaver`; `plain`, `aether` and `disktree` keep their program names by the 2H decisions, shown in the launcher as Screenshot, Calculator, Write, Text Editor and Theme Maker; disktree alone still appears under its program name (`Name=disktree`, generic name "Disk space treemap"), the one naming gap left. A code search of each fork finds no Omarchy left in its sources; window titles and About were checked per fork in 2H, not re-walked here.)*
- [x] **Forks are frozen** (decided by the owner on 2026-12-18): a fork stays at its pinned upstream version and takes security fixes only, backported as `-kaizian.N` tags; feature releases upstream are not followed. State on 2026-12-18: Plain upstream `0.4.3`, Aether `5.1.0`, disktree `1.5.0` (tag only) are past the forks; Snap, Write, Calculator, the screensaver and ttfx are at upstream's latest. 6.4 watches upstream for security fixes to backport.
- [x] **Aether security backport** (found 2026-12-18 with govulncheck on `v4.33.0-kaizian.7`): `golang.org/x/image v0.41.0` carries five WebP decoder advisories (GO-2026-6222, -5061, -4961 reachable from `wallpaper.DecodeImage` and the GitHub thumbnail download; -5066 and -5062 in the module only), fixed in `v0.45.0`; upstream `5.1.0` still ships `v0.41.0`. Trial in a Go 1.26 container: `go get golang.org/x/image@v0.45.0` (brings `x/sys v0.47.0`, `x/text v0.41.0`; needs Go 1.25.0, the recipe's 1.25.14 is fine) builds with `-tags webkit2_41`, every internal package's tests pass as a non-root user, and govulncheck is clean. To ship: commit the bump in `kaizian-aether`, tag `v4.33.0-kaizian.8`, bump the pin and sha256 in [extras/build.sh](extras/build.sh), rebuild and publish. The rest of the 4.33.0 → 5.1.0 diff is features (Omarchy 4.5 redesign, translations, large images, Wallhaven thumbnail cache) and carries no security fix to take; the frontend's six `npm audit` findings are all in build tooling (vite, vitest), the app has no runtime npm dependency. *(Done 2026-12-18: fork tags `v4.33.0-kaizian.8` (the bump) and `v4.33.0-kaizian.9` (the same with the footer's version right), pinned in `extras/build.sh`; `kaizian-aether 4.33.0+kaizian.9-0kaizian1` built and packed in lane kz-aether, staged beside the kz-p2 set (37 packages, dry run clean) and installed on the laptop, where WebP decoding and Theme Maker were checked.)*

### 4D Human-Written Copy for the README and Landing Pages
Decided by the owner on 2026-12-13: significant portions of the copy in the README and on the landing pages (`docs/`, the GitHub Pages site) are reworked with human-written copy.
- [ ] Rewrite the README's introduction, feature descriptions and project story by hand.
- [ ] Rewrite the landing pages' headlines, feature sections and calls to action by hand.
- [ ] Keep the technical reference (install commands, requirements, links) accurate while the prose changes.

**4D is done when** the README and landing pages' main copy is human-written and the owner has signed it off.

---

## Phase 5 — New Ways In: Live Session, ISO from the Repo *(Planned)*

The install on an existing Debian 13, first planned here as 5A, is now [Phase 7](#phase-7--install-on-an-existing-debian-13-alpha-to-revisit).

### 5B Live Test Session with a Switch to the Installer
Today the ISO boots straight into the installer (root signs in on tty1), and carries two systems: a minimal live system plus the installed system as an image on the medium.
- [x] **Spike first:** boot the same system image as the live system, with a small second squashfs stacked on top for the live-only parts (live-boot, a live user, greetd autologin, the install launcher). The installer keeps unpacking only the untouched image, so nothing live-only gets installed, and the ISO carries one system instead of two. *(Done: built into every ISO since 2026-12-14 (`LIVE_SESSION=0` leaves it out), [iso/LIVE-SESSION.md](iso/LIVE-SESSION.md); boots from the ISO to the live desktop, 2026-12-11.)*
- [ ] **Boot menu:** "Try Kaizian" (default), "Install Kaizian" (today's direct path), and a safe-graphics entry for NVIDIA machines. *(All three entries are in; "Install Kaizian" is still the default until the switch below is solid.)*
- [ ] **Switch to the installer** from the session: an "Install Kaizian" launcher and a Welcome page that open the installer full screen.
  - [x] **UX issue (reported 2026-12-11):** the only visible way to start the install is the "Try Kaizian" notification's button; once that toast is gone, the live session offers no obvious way back to the installer. Give it a lasting entry point: a launcher entry users can find, a System Menu row (System > Install Kaizian), a Welcome page, and/or a bar or desktop button, all opening the same full-screen installer. *(Fixed 2026-12-12: Install Kaizian is the first row of the menu for the whole live session (`when` the live marker `/etc/kaizian/live`), beside the launcher entry the live layer already had; both run `kaizian-live-install`. Checked on the test VM with the marker set; a live boot from the next ISO confirms it.)*
- [ ] **Live-session rules:** no Factory Restore, snapshots or channel changes; a clear note that changes are lost at shutdown; enough memory checked at boot, with a warning on small VMs.

### 5C ISO Built from the Signed Repo *(Done)*
- [x] **Sources** (decided 2026-12-14): the image build pulls from Debian and Kaizian's repository; from upstream only what Kaizian does not change, pinned (checksum, commit or key fingerprint): Brave Origin, Mozilla and mise from their repositories, LocalSend's `.deb`, fonts, icon sets, Limine, Voxtype. Kaizian's own packages are installed from the channel's repository (3A). Installing from the ISO stays offline.
  - [x] The extras install from Kaizian's repository at the versions the tree pins; the ISO build no longer compiles them (`extras/build.sh`, `pack-extras.sh`) or copies `out/extras`. *(2026-12-14, `09b4eb2`.)*
  - [x] Publish `kaizian-zed` and `kaizian-emacs` (the Zed and Emacs presets, until now only copied in). *(2026-12-14, dev: `kaizian-pkg` `bf6159a`.)*
  - [x] Kaizian's own packages from the repository too: the ISO build builds nothing (decided 2026-12-14; see 3A).
  - [x] An image built from the dev channel on the server, then installed and updated. *(Built 2026-12-14: `kaizian-20261214.1.iso`, from `d37fecf`, every Kaizian package at dev's version; installed on a laptop and updated by `kaizian-update` from the next dev publish (`kaizian-pkg` `ed9f804`).)*

**Phase 5 is done when** the ISO install and the live session (including the switch to the installer) install the same system and pass their tests.

---

## Phase 6 — Hardware Validation, 1.0 and Maintenance *(Release Gate)*

### 6.1 Test Matrix for Both Ways In
- [ ] [tests/vm-test.sh](tests/vm-test.sh): unattended UEFI + LUKS2 + Btrfs + Limine install from the ISO, unlock and boot.
- [ ] The live session: boot, sign in, open the installer, install, boot the result.
- [ ] [tests/installers-test.sh](tests/installers-test.sh), [tests/pkg-layer.sh](tests/pkg-layer.sh), [tests/check-packages.sh](tests/check-packages.sh), [tests/term-art.sh](tests/term-art.sh), [tests/menu-settings-audit.sh](tests/menu-settings-audit.sh), [apps/settings/tests/run.sh](apps/settings/tests/run.sh).
- [ ] Theme Sync and Floating Mode (`kaizian-zones` with `kaizian-hyprbars`) end to end.
- [ ] Snapshot before and after an `apt` run, and booting a snapshot from Limine.

### 6.2 NVIDIA 550
- [ ] `nvidia-driver` 550 (`trixie-backports`) on kernel 6.12 on real hardware: detection and the keep/remove decision at install, the live session's safe-graphics entry, Hyprland and Quickshell rendering, external monitors, suspend and resume, lock before suspend, and hardware encoding in `gpu-screen-recorder`.

### 6.3 Kaizian 1.0 Freeze and Maintenance
- [ ] Tag `kaizian-1.0` and freeze `trixie-kaizian-stable` (read-only); from then on `stable` takes only `trixie-kaizian-security` (CVE fixes, critical bug fixes, `kaizian-hyprbars` ABI rebuilds) plus Debian's `trixie-security` and `trixie-backports`.
- [ ] Keep post-1.0 feature proposals open on `dev` under heavy scrutiny: real UX value, configurable and straightforward operation, no bloat or stability risk, mature software only (AI-coded apps are scrutinized, not refused outright).
- [ ] Remove temporary test accounts, SSH test drop-ins and test firewall rules from every development and test machine before shipping.

### 6.4 Upstream Watch *(Ongoing)*
- [ ] When `trixie-backports` reaches Hyprland 0.57+, retire Kaizian's 0.55 compatibility code (`qconsole.lua`, `monitor-workspaces.lua`, `monitor-settings.lua` fixes) and move the two-modifier Voxtype release chords in [files/defaults/hypr/bindings.lua](files/defaults/hypr/bindings.lua) to `hl.on("input.keyboard.key", ...)`; retire the `IpcRegistry.qml` fix and the IPC handlers' `Component.onDestruction: enabled = false` ([tests/ipc-handlers.sh](tests/ipc-handlers.sh); Quickshell 0.3.0 can leave a destroyed handler registered, which crashed the shell on the laptop walk, fixed upstream in `28771c7c7`) once Quickshell 0.3.2+ arrives.
- [ ] Keep the 18-package Hyprland 0.57.2 + Quickshell 0.3.2 self-hosting plan archived as an escape hatch in case `trixie-backports` stalls.
- [ ] The daily `kaizian-hyprbars` backports check ([debs/check-hyprland-bp.sh](debs/check-hyprland-bp.sh)) keeps rebuilding it against new backports Hyprland releases.

## After 1.0 — Plugin Manager *(Post-Release)*

Moved out of Phase 4 on 2026-12-18 at the owner's word: third-party plugins install by hand until 1.0 is out; the manager, its conversion and its crash guard follow.

### 4B Plugin Manager (`kaizian plugin`)
- [ ] `kaizian plugin install <git-url | folder>`: fetch into a staging folder (never straight into the live plugin folder), scan, convert, check offscreen, install.
- [ ] `scan`, `test`, `enable`, `disable`, `remove`, `list`, `update`, `rollback`, and `safe-mode` (turn off every third-party plugin for recovery).
- [ ] **Conversion:** Qt 6.9+ QML that Qt 6.8.2 lacks (`native` identifier clashes, `Qt.labs.qmlmodels` for `DelegateChooser`, `RectangularShadow`, `SearchField`), bash 5.3 syntax, Hyprland 0.57+ Lua calls guarded while backports is on 0.55, `pacman` calls mapped to `apt`/`dpkg-query` where unambiguous; a conversion record (`.kaizian-compat.json`) so updates convert again cleanly.
- [ ] **Stops and asks** when a plugin ships `sudo` or root helpers, or unknown network or binary installers.
- [ ] **Crash guard:** a plugin that makes the shell restart repeatedly within 15 seconds is turned off, kept for inspection, and reported once the desktop is back.
- [ ] Package 2F's shim as the optional, removable `kaizian-compat`.

---

## Phase 7 — Install on an Existing Debian 13 *(Alpha, to Revisit)*

Moved here from 5A on 2026-12-11. A partial implementation is in the tree and ships as **alpha**; it does not yet meet the goals below, and this phase reopens only when the owner revisits it.

**Goals:**
1. **One `apt install`.** A single `apt install kaizian` (after adding the signed repo) puts Kaizian on a Debian 13 system as a desktop session to choose at sign-in, beside the desktops already there: no install script, no takeover of the boot loader, the display manager or the existing desktop.
2. **Nothing the user set is overridden.** Everything they configured before the install stays as it is: dot files and settings in their home, `/etc`, the display manager, sign-in, boot, firewall, network, shell, default apps, groups and the other desktops. Kaizian's defaults apply only inside a Kaizian session and only where the user has set nothing.

Until then:
- **It stays alpha, whatever else ships.** `install-debian/kaizian-install` and `kaizian-uninstall` carry `STAGE=alpha` in the script itself, not from Kaizian's release stage: every plan says so, and the marker records it. A Kaizian beta, 1.0 or later release does not promote them.
- **Fixes only:** bugs and safety fixes in `install-debian/`, no new features. It is not part of the Phase 6 test matrix or the 1.0 gate.

### 7A What the Alpha Does Today
- [x] `kaizian-install`: detection first, `--dry-run`; refuses anything not Debian 13 amd64; reuses 2D's functions on the running system; `--boot keep` (GRUB, Kaizian's Plymouth splash), `--snapshots auto|off`, `--replace-dm` (greetd), autologin only on an encrypted disk. See [install-debian/DESIGN.md](install-debian/DESIGN.md).
- [x] `kaizian-uninstall`: from a record taken before the install, back to the Debian system that was there; **Uninstall Kaizian** in the menu and the launcher, on these installs only.
- [x] Tested: Debian 13 cloud image (ext4, GRUB) in a VM; a laptop with Debian GNOME on LUKS (install, uninstall back to GNOME, reinstall). [install-debian/REPORT-5A.md](install-debian/REPORT-5A.md).
- [ ] Not done: `--boot limine`, Btrfs and snapshots, the rest of the matrix (Btrfs + GRUB, Btrfs + Limine, small ESP, unencrypted), `--source repo` on 3A's packages.

### 7B To Revisit
- [ ] Rebuild toward the goals: today's alpha is a script that takes the system over (greetd instead of the display manager, `/etc` and dot files rewritten, os-release diverted, a firewall, a splash), which is why it needs a record-based uninstall. The goals make the uninstall `apt purge kaizian`.
- [ ] What the packages need for that (with 3A): a session entry (`/usr/share/wayland-sessions/`) any display manager shows; per-user setup done on first sign-in to a Kaizian session, writing only files the user does not have; no maintainer script that changes `/etc` outside Kaizian's own files, or the boot, sign-in or firewall setup; system-wide pieces (greetd, Plymouth, ufw, Snapper, os-release) left to the ISO or to separate, opt-in packages.
- [ ] Known limits to weigh: GRUB's text password prompt when `/boot` is inside LUKS (Debian's live installer layout); upgraded packages and the newer kernel stay after an uninstall; the owner findings in the report (`look_recommends`, `desktop_wire`, `kaizian-art-sync`). *(The backports pin: decided 2026-12-11, kaizian-core pins only Hyprland and its stack by name, so an existing system's other packages stay on trixie; 3A implements.)*

The original 5A plan, kept for reference:

#### Original 5A Plan
A script (`kaizian-install`) that turns a plain Debian 13 install into Kaizian: add the signed repo and keyring, `apt install kaizian`, then optional boot and snapshot packages and per-user setup.
- [ ] **Choices:** `--boot limine|keep` (keep GRUB) and `--snapshots auto|off`.
- [ ] **Detect, don't assume:**
  - Root not on Btrfs (Debian's default is ext4): no snapshots, and say why.
  - ESP size: Kaizian's ISO makes a 3 GiB ESP because Limine reads a kernel copy per snapshot from FAT. On a small ESP, offer snapshots without boot entries (roll back with `snapper undochange`) or keep GRUB.
  - Disk encryption: the automatic first sign-in assumes the disk password identified the owner, so it stays off on an unencrypted disk.
  - Existing desktops and display managers: hand over to greetd cleanly, or stop and explain.
- [ ] Reuses 2D's functions and installs 3A's packages; the per-user steps are the ones the image runs.
- [ ] **Test matrix (throwaway VMs):** ext4 + GRUB; Btrfs + GRUB; Btrfs + Limine; small ESP; encrypted and unencrypted.

---

## Done

Release notes for each prerelease are on the [releases page](https://github.com/NobleDoodle/kaizian/releases).

- **Community and positioning:** README and site rewritten for Kaizian on its own merits; `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md` with private vulnerability reporting; issue and PR forms; `dev`/`test`/`main` branches; a public [user guide](https://nobledoodle.github.io/kaizian/guide/).
- **Lean app set:** unmigrated upstream apps, webapps and vendor installers dropped; `disktree` built and tested.
- **Debian port:** Arch updaters, AUR, mirror, Secure Boot and factory-reset scripts replaced by `kaizian-update`, `kaizian-channel`, `kaizian-debug`, `kaizian-version` and `kaizian-last-update`; Debian PAM for fingerprint and FIDO2; `initramfs-tools`, Limine and Snapper boot, snapshot and hibernation helpers; Steam and GPU multiarch installers.
- **Settings and menus, first pass:** every Settings backend ported to Debian (channel, packages, security, storage and snapshots), external news and plugin-catalog feeds removed, menu rows guarded by package checks, and a static audit gate.
- **In-tree base system:** the patched desktop tree lives in [base/](base/); the clone-and-patch scripts are gone.
- **Build cache:** `KAIZIAN_CACHE` and `APT_PROXY` serve every pinned download, Limine and packages for image and ISO builds.
- **Signed APT repository:** `https://nobledoodle.github.io/kaizian-pkg/apt` with `trixie-kaizian-{dev,test,stable,security}`, `kaizian-archive-keyring`, offline-key signing, tamper tests, and zero-rebuild promotion ([debs/promote.sh](debs/promote.sh)).
- **`kaizian-hyprbars`:** ABI-locked to `trixie-backports` Hyprland 0.55.2, with blurred rounded corners, a nested-Hyprland smoke test and a daily rebuild check; an on-demand `kaizian-quickshell` recipe on Qt 6.8.2.
- **Image fixes:** `gir1.2-atk-1.0` from backports; Podman's bridge allowed through UFW; silent installer boot.
- **`kaizian-0.1.0-alpha` and `kaizian-0.1.1-alpha`:** Welcome as the first-login greeting, No AI by default, msn-ctrl Pills with Dynamic spaces, Effects › Gradient with a flat pinned bar, the Icons page, the coverflow theme picker, native Theme Sync, Factory Restore, Brave Origin ready on first start, VirtualBox software rendering.

---

## Old Numbering

Earlier versions of this roadmap used different phase numbers; commits and issues may refer to them.

| Old | Now |
|---|---|
| 0.1–0.6, 0.8 | Done |
| 0.7 hardware checks and polish | 2B |
| 1.1, 1.2, 1.4 | Done |
| 1.3 retire Hyprland 0.55 compatibility code | 6.4 |
| 2.1–2.5 | Done |
| 2.6 menu and Settings bugs, bare metal | 2B and 2G |
| 3.1 native paths and identifiers | 2F |
| 3.2 Debian manifests and standalone skills | 2C |
| 3.3 user migrations | 2F |
| 4.1–4.3 Floating Mode (window snapping helper, then called `kaizian-snap`) | 4A (`kaizian-zones`) |
| 5.1 signed repository | Done |
| 5.2 third-party packages | 2E |
| 5.3 Kaizian's own packages | Done (3A), except the window-snapping helper: 4A (`kaizian-zones`) |
| 6 app forks | 4C (`kaizian-snap` is now the screenshot app) |
| 7.1–7.3 plugin manager | 4B |
| 7.4 compatibility shim | 2F (minimal shim) and 4B (`kaizian-compat` package) |
| 8.1 NVIDIA | 6.2 |
| 8.2 reproducible ISO | 5C |
| 8.3, 8.4 release gate and maintenance | 6.1, 6.3 |
| — (new) install on an existing Debian 13, then 5A | 7A (alpha) |
| — (new) live test session | 5B |
