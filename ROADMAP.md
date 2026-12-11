# Kaizian Roadmap — Toward an Independent, Refined Hyprland Desktop on Debian 13

## North Star Vision

**Kaizian** is evolving into a completely independent, self-hosted, fully Kaizian-branded Hyprland desktop distribution on Debian 13 (trixie) — welcoming for Linux newcomers and deeply configurable for power users (**"your choice, not chef's choice"**). Phase 2 is **In Progress**: the de-Arch cleanup, vendor/feed removal, native `kaizian-update`/`kaizian-channel`/`kaizian-debug` tools, Settings fixes, the **intact in-tree base system (`2.4`)** and the **persistent build-server cache (`2.5`)** have all landed, and `kaizian-0.1.1-alpha` is out. The final Phase 2 gate, menu/migration bug-squashing and bare-metal verification (`2.6`), comes before Phases 3–8.

Six core pillars guide this roadmap:

1. **Intact In-Tree Base System & Local Build-Server Cache (Zero Runtime or Build-Time Patch-on-Clone)** — Hold the complete, already-patched, cleaned base desktop files directly inside the Kaizian repository (`/usr/share/kaizian/`, `~/.config/kaizian/`) so every change builds directly on intact first-party files instead of cloning an upstream tarball and patching it every build — backed by a persistent cache on the build server of all required packages, container bases, and third-party build inputs.
2. **Signed Kaizian APT Repository & Proper `.deb` Packages** — Rely on Debian `trixie` and `trixie-backports` for Hyprland, Quickshell, and system Qt 6.8.2 (inheriting Debian's CVE and security maintenance), while replacing raw binary drops (`extras/build.sh`) and curl-to-root scripts with signed `.deb` packages (`kaizian-hyprbars`, Kaizian-native components, migrated apps, and extras) hosted in Kaizian's own APT repository (`trixie-kaizian-{dev,test,stable,security}`). Once the Kaizian 1.0 baseline freezes, `stable` updates shift strictly to **security patches and critical bugfixes**; new features can still be requested after 1.0 for `dev`/future releases, under heavy scrutiny for real UX value, maturity, and system stability.
3. **Focused First-Party App Suite** — Keep unmigrated upstream apps off Kaizian permanently, and convert the migrated apps (`omasnap`, `plain`, `omacalc`, `omawrite`, `aether`, Wayland screensaver, `disktree`) into independent, Kaizian-branded forks so Debian/Qt fixes become clean upstream commits and features can be refined directly.
4. **Drop-In Plugin Compatibility (`kaizian plugin`)** — Provide a single, safe CLI tool that imports, scans, converts, validates offscreen, and installs third-party Quickshell/Hyprland plugins with an isolated legacy compatibility shim (`kaizian-compat`) and automatic crash-quarantine protection.
5. **First-Class Floating Mode** — Bring back dynamic window headers (`hyprbars` synced to the active theme) and deliver Windows 11-style window snapping, pre-snap geometry restore, mouse edge-drag zone previews, and Snap Layouts hotkeys alongside tiling mode.
6. **Independent Public Positioning** — Present Kaizian on its own merits in `README.md` and `docs/` as a refined, approachable Hyprland experience on Debian 13, while keeping full upstream attributions cleanly documented in [NOTICE](NOTICE).

---

## At-a-Glance Phase Matrix

| Phase | Status | Focus | Complexity | Easy Wins / Quick Targets | Key Dependencies | Definition of Done |
|---|---|---|---|---|---|---|
| **0** | **Mostly Done** | Immediate Stabilizers & Public Repositioning | **Low** | `README.md` + `docs/` rewrite; `CONTRIBUTING.md` + `CODE_OF_CONDUCT.md` + `SECURITY.md` + GitHub forms + public roadmap; prune unmigrated upstream apps; migrate `disktree-bin`; `gir1.2-atk-1.0` backports fix; UFW/Podman policy; silent installer boot; `0.1.0-alpha` and `0.1.1-alpha` prereleases | None | Clean public messaging & contributor templates, public roadmap live, clean package maps, `disktree` built & tested, zero-error image `apt` pass *(remaining: interactive hardware QA + 3 Welcome/Settings polish items)* |
| **1** | **Complete** | ABI-Locked `hyprbars` & Channel Packaging Baseline | **Low–Medium** | Built `kaizian-hyprbars` (`1kaizian3`) against `trixie-backports` `hyprland-dev` + daily backports check timer; live on `stable` + wired into installer on `dev` | Phase 0 | `kaizian-hyprbars` `.deb` ABI-locked to `trixie-backports` Hyprland (+ optional on-demand `kaizian-quickshell` recipe on Qt 6.8.2); channel-neutral `dev`/`test`/`stable` packaging & 1.0 freeze policy defined |
| **2** | **In Progress *(Active Gate)*** | Strip Clutter, De-Arch, In-Tree Base, Build Cache & Fix Menus/Settings | **High** | **2.1–2.5 landed:** initial vendor/feed strip, Arch replacement CLIs, Settings audit, `2.4` intact `base/`, and `2.5` persistent `KAIZIAN_CACHE` + `APT_PROXY`; **`2.6` started** (first-run, Theme Sync, Brave and VirtualBox fixes in `0.1.1-alpha`); **Next:** full menu/Settings walk + bare-metal check | Phases 0, 1 | Zero unnecessary upstream/37signals/vendor clutter, zero `pacman`/`yay`/`paru`/`mkinitcpio`/`.pacnew` or `UPSTREAM_SRC`/`patches/` patching, persistent build-server cache active, every remaining broken menu & migration fixed and verified on bare metal |
| **3** | **Planned** | Native Kaizian Paths, Manifests & Standalone Skills | **Medium–High** | Replace `skills/import.py` generator with standalone Kaizian skills | Phases 0, 1, 2 | Runtime paths native under `/usr/share/kaizian/` & `~/.config/kaizian/`, pure Debian base manifests, standalone first-party skills, and idempotent user migrations |
| **4** | **In Progress** | First-Class Floating Mode & Snap Management | **Medium–High** | **Milestone B largely complete** (`kaizian-hyprbars`, Settings > Windows, Theme Sync/blur corners, minimize to dock/taskbar); **Next (after Phase 2):** Milestone A keyboard snapping + `kaizian-snap` | Phases 1, 2 | Dynamic theme-aware `kaizian-hyprbars` titlebars, keyboard & mouse edge snapping, ghost previews, Snap Layouts overlay built on `trixie-backports` Hyprland + `kaizian-hyprbars` |
| **5** | **In Progress** | Signed APT Repository & `.deb` Packaging | **Medium** | **5.1 complete** (`https://nobledoodle.github.io/kaizian-pkg/apt` live across `dev`/`test`/`stable`/`security` + `kaizian-archive-keyring`); **Next (after Phase 4):** convert `extras/build.sh` & first-party tools to `.deb`s | Phases 1, 2, 3 | Signed `dev`/`test`/`stable`/`security` APT repo live hosting `kaizian-hyprbars`, every `extras/build.sh`, `pkg/install/*.sh`, and Kaizian-native component as a `.deb` |
| **6** | **Planned** | Kaizian App Forks | **Medium** *(parallelizable)* | Fork small Qt apps (`omacalc`, `plain`) | Phases 2, 5 | All 7 migrated apps live in Kaizian forks with `.deb` packages and clean upstream Debian fixes; helper tools audited |
| **7** | **Planned** | Drop-In Plugin CLI & Compat Shim | **Medium–High** | Wrap existing `skills/kaizian-convert-plugin/scan.sh` in `kaizian plugin scan` | Phases 1, 2, 3, 5 | `kaizian plugin install <url\|path>` safely stages, converts (Qt 6.8.2 + Hyprland 0.55 guards), smoke-tests, and crash-guards plugins |
| **8** | **Planned *(Release Gate)*** | Hardware Validation, 1.0 Release & Maintenance | **Release Gate** | Automated KVM & installer smoke gates (`tests/vm-test.sh`, `tests/installers-test.sh`) | Phases 0–7 | NVIDIA 550 verified; reproducible cache-backed ISO; 1.0 baseline frozen for security-only maintenance (`trixie-kaizian-security` + Debian security/backports) |

---

## Phase 0 — Immediate Stabilizers & Easy Wins *(Low Complexity)*

Low-risk cleanups that remove upstream clutter, fix known image-build rough edges, and complete pending interactive verification.

### 0.1 Public Repositioning *(Easy Win)*
- [x] Rewrite [README.md](README.md) and the GitHub Pages site ([docs/index.html](docs/index.html), [docs/app.js](docs/app.js)) to lead with Kaizian as an independent, refined Hyprland desktop on Debian 13 built for both technical users and Linux newcomers.
- [x] Remove upstream comparisons from headlines and feature copy, keeping upstream attributions and licenses consolidated in [NOTICE](NOTICE).

### 0.2 Community & Contributor Foundations *(Easy Win)*
- [x] Write `CONTRIBUTING.md` covering code style, Debian-first packaging rules, running `tests/` safely (isolated/containerized), commit guidelines, and project scope boundaries (keeping unmigrated upstream apps out and adhering to the post-1.0 security-only baseline).
- [x] Write `CODE_OF_CONDUCT.md` focused on civil, collaborative, on-topic technical conversation — no insults, no politics, no grandstanding, and zero tolerance for harassment, sexism, racism, or discrimination of any kind.
- [x] Add GitHub issue and PR forms under `.github/` (`.github/ISSUE_TEMPLATE/bug_report.yml`, `feature_request.yml`, `config.yml`, and `.github/PULL_REQUEST_TEMPLATE.md`) so bug reports capture environment/`kaizian-debug` details and PRs carry a clear testing checklist.
- [x] Publish the public roadmap (`ROADMAP.md`), and link it prominently alongside `CONTRIBUTING.md` and `CODE_OF_CONDUCT.md` from [README.md](README.md) and the GitHub Pages site ([docs/index.html](docs/index.html)).
- [x] Establish `dev`, `test`, and `main` branches in the repository (active development on `dev`, staging/verification on `test`, frozen stable release baselines on `main`).
- [x] Enable GitHub Private Vulnerability Reporting and add `SECURITY.md` for anonymous/private security disclosure.

### 0.3 Prune Non-Migrated Upstream Apps *(Easy Win)*
- [x] Formally drop unmigrated upstream apps from `packages/` manifests, Setup menus, and agent skills — keeping Kaizian lean rather than carrying dead `later` stubs:
  - `folio` *(already dropped in favor of user-selectable file managers)*
  - `omaview`, `omacut`, `hype`, `monologue`, `signed`, `fantasi`, `flowtunes`, `gliff`, `owe`, `cliamp`
  - legacy Neovim preset, local AI model preset, theme intros/loops, `hermes-desktop`
- [x] Remove any stale references in `apps/settings/` (e.g., simplified [NvimSection.qml](apps/settings/sections/NvimSection.qml) / `neovim.sh` to handle standalone `init.lua`, removed external news/plugin catalog feeds, removed dead Plymouth unlock switcher and local-model toggles).

### 0.4 Migrate `disktree-bin` *(Easy Win)*
- [x] Build `disktree` (`disktree-bin`, terminal disk usage TUI) in [extras/build.sh](extras/build.sh) inside a clean Debian 13 container from its pinned upstream release.
- [x] Promote `disktree-bin` from `later` to `build` in the package map, add a binary/smoke verification check in [tests/extras-smoke.sh](tests/extras-smoke.sh), and remove it from "not on Kaizian" lists in `skills/`.

### 0.5 Fix `gir1.2-atk-1.0` Backports Dependency Mismatch *(Easy Win)*
- [x] Resolve the image-build skew where `trixie-backports` brings `libatk1.0-0t64` (`2.62.2-1~bpo13+1`) while `gir1.2-atk-1.0` pulls from `trixie` (`2.56.2`), which currently breaks `system-config-printer` and causes errors in the group (`gstreamer1.0-libav`, `gstreamer1.0-plugins-bad`, `libgtk-4-media-gstreamer`, `gnome-sushi`, `lm-sensors`, `libnss-systemd`, `qt6-gtk-platformtheme`).
- [x] Install `gir1.2-atk-1.0` from `trixie-backports` before the desktop package transaction in [chroot/desktop.sh](chroot/desktop.sh) and audit every package in that group with `dpkg -l` inside the built VM image.

### 0.6 Resolve UFW + Podman Bridge Policy *(Easy Win)*
- [x] Because Kaizian's `ufw` defaults deny routed traffic, bridged Podman containers lack outbound network access unless run with `--network host`.
- [x] Decide between adding a narrowly scoped `ufw route allow` rule for Podman's bridge interface (matching how Docker DNS rules are handled in [chroot/desktop.sh](chroot/desktop.sh)) or documenting `--network host` cleanly in Kaizian's docs and developer skills.
- [x] Silence GRUB boot beep and live console PC speaker in [iso/build.sh](iso/build.sh) (`fa6c199`) and publish the `kaizian-0.1.0-alpha` prerelease on `main`.
- [x] Keep `fcitx5-mozc` Setup hidden from the application launcher (`3597b0a`) and refresh Theme Sync app icons when Kaizian's drawn icon set updates (`73f1143`).

### 0.7 Finish Interactive Verification & Small UX Polish
- [ ] Complete hands-on hardware checks for Omasnap (`Print` / region drag, window pick, editor, OCR, pin, scroll capture), Plain (`kaizian-launch-editor`), Voxtype dictation, lock-before-suspend, and the Welcome AI switch + floating rule.
- [ ] Finish polish items in `apps/welcome/` and `apps/settings/`:
  - [ ] Keyboard arrow/tab navigation between choice cards in `kaizian-welcome`.
  - [ ] Install progress feedback beyond simple polling in `kaizian-welcome`.
  - [ ] Tray-icon list/visibility management page in `kaizian-settings`.
  - [x] Raise and focus an already-open `kaizian-settings` window when invoked from another workspace.

### 0.8 `kaizian-0.1.1-alpha`: First Login, Defaults & Look *(Complete)*
- [x] Publish the [`kaizian-0.1.1-alpha`](https://github.com/NobleDoodle/kaizian/releases/tag/kaizian-0.1.1-alpha) prerelease (`8519a57`), built from the cache-backed pipeline.
- [x] **User guide** at [nobledoodle.github.io/kaizian/guide](https://nobledoodle.github.io/kaizian/guide/) (keybindings, defaults, Settings map, themes, snapshots), opened full screen from **Learn › Kaizian User Guide** with a "Press Super + Q to close" hint.
- [x] **Welcome replaces the first-login toasts:** a guide link, an offline notice with Connect, and next steps (keybindings, theme, Wi-Fi, fingerprint, Settings) on its last page.
- [x] **New-install defaults:** No AI (kept off across System Layout changes), msn-ctrl Pill style with Dynamic spaces, Effects › Gradient on with a flat pinned bar.
- [x] **Look:** Effects › Gradient (the bar and dock fade top to bottom), a separate **Icons** page previewing each set in the theme's colors (WhiteSur added as a fourth set), and a coverflow theme and background picker over the dimmed desktop, rounded like Hyprland's windows.

---

## Phase 1 — Streamlined Wayland Plugin & Channel Packaging Baseline *(Complete)*

Stay on Debian `trixie` + `trixie-backports` for Hyprland (`0.55.2`), its ecosystem libraries, Quickshell (`0.3.0`), and system **Qt 6.8.2** so Debian's maintainers carry upstream CVE and security tracking, while packaging only what Debian lacks or ships out-of-ABI (`kaizian-hyprbars`, plus optional on-demand `kaizian-quickshell`). The resulting `.deb` packages use channel-neutral versions in `out/debs/` for immediate local/image testing and zero-rebuild promotion across `dev`, `test`, and `stable`.

### 1.1 ABI-Locked `kaizian-hyprbars` `.deb` Against `trixie-backports`
- [x] Build `kaizian-hyprbars` (`0.55.2+git20260512.3aa21f2-1kaizian3~deb13`) in a clean Debian 13 container directly against `trixie-backports`'s `hyprland-dev` (`0.55.2+ds-1~bpo13+1`), fixing Debian's ABI-mismatched `hyprland-plugin-hyprbars 0.53.0` package and unblocking Floating Mode dynamic headers:
  - Pinned matching upstream `hyprwm/hyprland-plugins` commit (`3aa21f2e0ca72412f1b434c3126f8f1fec3c716c` for `0.55.2`) with backports/fixes (`stencil-mask.patch`, `fg-color-lua.patch`, and `zz-round-blur.patch` for clean blurred rounded corners), declaring `Depends: hyprland (= <exact-bp-version>), ${hyprland:ABI}`.
  - Built on the `trixie-backports` snapshot (`20260604T204126Z`) that Hyprland was built on so `hyprutils`, `aquamarine`, and `hyprgraphics` headers match exactly.
  - Added automated daily backports check/rebuild tooling (`debs/check-hyprland-bp.sh` + `debs/systemd/kaizian-hyprbars-check@.{service,timer}`), nested-Hyprland container smoke test (`tests/debs-smoke.sh`, 20/20 passing), and hardware verification.
  - Wired `kaizian-archive-keyring` + `kaizian-hyprbars` installation into [chroot/image.sh](chroot/image.sh), [image/build.sh](image/build.sh), and the package map (`147333a` on `dev`), and published `1kaizian3` live to `trixie-kaizian-{dev,test,stable}` (pending ISO rebuild & VM verification).

### 1.2 Optional On-Demand `kaizian-quickshell` `.deb` (System Qt 6.8.2)
- [x] Keep `trixie-backports`'s `quickshell` (`0.3.0`) as the default and stage the ready-to-build on-demand `kaizian-quickshell` `.deb` recipe (`debs/recipes/quickshell/`, `0.3.2+git20261017.9b0f339`) compiled against Debian 13's system **Qt 6.8.2** — built and shipped **only if** a Quickshell `0.3.0` bug blocks Kaizian before `trixie-backports` picks up `0.3.2`.
- [x] **Architectural rule**: Keep Debian 13's system Qt 6.8.2 rather than bundling or replacing Qt 6.9/6.10 system-wide — preserving binary compatibility with Debian's KDE Frameworks (`libkf6*`), `qtengine`, `qt6-gtk-platformtheme`, `Plain`, `Omasnap`, and automatic Debian Qt security updates.

### 1.3 Hyprland 0.55 Compatibility Patches & Backports Upgrade Path
- [x] Keep the existing Hyprland `0.55` compatibility patches in [patches/apply.sh](patches/apply.sh) (#3 `qconsole.lua`, #8 `monitor-workspaces.lua` / `qconsole.lua`, #10 `monitor-settings.lua`), the `IpcRegistry.qml` Quickshell `0.3.0` patch, and [files/defaults/hypr/bindings.lua](files/defaults/hypr/bindings.lua)'s two-modifier Voxtype release chords while `trixie-backports` remains on `0.55.2` / `0.3.0`.
- [ ] Retire #3, #8, #10 (and migrate `bindings.lua` two-modifier release chords to `hl.on("input.keyboard.key", ...)`) cleanly once `trixie-backports` advances to Hyprland `0.57+` (and retire `IpcRegistry.qml` once `0.3.2+` lands). Keep the verified 18-package Hyprland `0.57.2` + Quickshell `0.3.2` self-hosting plan archived as a deferred escape hatch if `trixie-backports` ever stalls permanently.

### 1.4 Channel-Neutral Packaging & 1.0 Security-Only Maintenance Policy
- [x] Defined channel-neutral `.deb` versioning (`<upstream>-1kaizian<rev>~deb13`), `XB-Kaizian-*` provenance metadata, and zero-rebuild `dev` &rarr; `test` &rarr; `stable` promotion (`debs/promote.sh`, including the `conf/stable.frozen` 1.0 freeze lock).
- [x] Defined the post-1.0 **Baseline Freeze Protocol** and feature-request gate: pin `trixie-kaizian-stable` read-only at 1.0, rely on Debian `trixie-security`/`trixie-backports` for OS/Qt/Hyprland/Quickshell CVEs, route Kaizian security/ABI fixes through `trixie-kaizian-security`, and scrutinize post-1.0 feature requests heavily for UX value, configurable/straightforward operations, zero bloat, and software maturity (closely scrutinizing AI-coded apps).

---

## Phase 2 — Strip Vendor/Upstream Clutter, Remove All Arch Specifics, In-Tree Base & Fix Settings/Menus *(In Progress — Active Gate)*

**Active blocking gate before Phases 3–8:** The initial pass (`2.1`–`2.3`) stripped 37signals / vendor feeds, replaced Arch tooling with native `kaizian-*` CLIs, and updated `apps/settings/`. Before final Phase 2 bug-squashing, `2.4` moves the **intact, already-patched base desktop files directly into the repository** (retiring clone-and-patch scripts) and `2.5` sets up a **persistent build-server cache**, so remaining broken System Menu entries and unmigrated helpers (`2.6`) are fixed directly in intact first-party files.

### 2.1 Strip Unnecessary Vendor & Upstream-Specific Clutter *(Initial Pass Done)*
- [x] **Remove 37signals / Omacom Webapps & Installers:** Dropped `Basecamp.desktop`, `HEY.desktop`, the HEY webapp handler, `once-bin`, the Basecamp/HEY CLI installers, mislabeled `Grok Build`/`cursor-bin` entries, and stale references from installed desktop applications, menus, and setup scripts (`patches/debian.sh`, `patches/debian.py`, `patches/menu.py`).
- [x] **Remove Hardware/Distro-Specific Upstream Scripts Not Applicable to Kaizian:** Stripped unrelated hardware/migration scripts (`upgrade-to-quattro`, Apple/legacy-Mac graphics & hardware checks, Qualcomm/Snapdragon device-tree/ARM speaker/power tunings, upstream dev notification demos, and unused dropbox service removal stubs) plus upstream `boot` Secure Boot CA files where Kaizian boots via Limine without Secure Boot.
- [x] **Remove External Upstream Feeds & Stale Links in `apps/settings/`:**
  - Removed the external news fetcher (`apps/settings/lib/news.sh`) and the external news block in [OverviewSection.qml](apps/settings/sections/OverviewSection.qml).
  - Removed hardcoded third-party plugin catalog network calls and labels from [apps/settings/lib/plugins.sh](apps/settings/lib/plugins.sh), [PluginsSection.qml](apps/settings/sections/PluginsSection.qml), [SettingsWindow.qml](apps/settings/SettingsWindow.qml), and [apps/settings/README.md](apps/settings/README.md).
  - Cleaned stale references to dropped upstream presets (reworked [NvimSection.qml](apps/settings/sections/NvimSection.qml) / [neovim.sh](apps/settings/lib/neovim.sh) for standalone `init.lua`, wired `editConfig` to `omarchy-launch-editor`, removed the dead `omarchy-plymouth-*` unlock switcher, and removed dead local-model plugin toggles in [bin/omarchy-ai](bin/omarchy-ai)).

### 2.2 Remove All Arch Linux Specifics & Port Needed Helpers to Debian 13
- [x] **Retire All Arch-Only Tooling (62-script audit):** Stripped from the installed image every upstream script invoking `pacman`, `yay`, `paru`, `makepkg`, `expac`, `mkinitcpio`, `pacman-mirrors`, `reflector`, `paccache`, or `arch-chroot` (retiring Arch updaters/AUR/mirror/Secure Boot/factory-reset scripts and shipping Debian replacements under `bin/debian/`).
- [x] **Ship Native Debian Replacements:**
  - **`kaizian-update`, `kaizian-channel`, and `kaizian-debug`:** Replaced Arch `pacman`-blocked updater/channel/debug scripts with native Debian tools (`kaizian-channel [current|list|set <stable|test|dev>]` managing `/etc/kaizian/channel`, `/etc/apt/sources.list.d/kaizian.sources`, and APT pins; `kaizian-update` wrapping `apt-get dist-upgrade` with outer Snapper pre/post snapshots via `KAIZIAN_SNAPPER_OUTER=1` + [files/apt-snapper](files/apt-snapper) and `limine-snapper-sync`; `kaizian-debug` collecting scrubbed `dpkg`, channel, `journalctl`, and `hyprctl` diagnostics).
  - **Debian Package Maintenance Helpers:** Shipped `kaizian-version`, `kaizian-last-update`, [bin/debian/omarchy-reinstall-pkgs](bin/debian/omarchy-reinstall-pkgs), [bin/debian/omarchy-launch-versions](bin/debian/omarchy-launch-versions), [bin/debian/omarchy-update-available](bin/debian/omarchy-update-available), [bin/debian/omarchy-update-restart](bin/debian/omarchy-update-restart), and Debian `conffiles` (`.dpkg-dist` / `.ucf-dist`) inspection.
  - **Native Debian Security & PAM:** Ported `fprintd` and `libpam-u2f` enrollment/removal scripts and `pam-auth-update` profiles ([files/pam-configs/kaizian-fingerprint](files/pam-configs/kaizian-fingerprint), [files/pam-configs/kaizian-fido2](files/pam-configs/kaizian-fido2)) to Debian `/etc/pam.d/common-auth`, fixed `ssh.service`, and ported passwordless sudo and `crypttab`+keyscript passwordless unlock ([files/passwordless-unlock](files/passwordless-unlock)).
  - **Native Debian Boot, Hibernation & Gaming Helpers:** Ported boot/cmdline/kernel/snapshot/hibernation scripts (`initramfs-tools`, `/etc/kaizian/cmdline.d/`, `/etc/kaizian/kernel`, [files/kaizian-snapshot-restore](files/kaizian-snapshot-restore), [files/limine-snapper-sync](files/limine-snapper-sync)) and Debian multiarch `i386` Steam / GPU lib32 / RetroArch installers.

### 2.3 Full End-to-End Audit & Fix of Kaizian Settings & System Menus
- [x] **Fix Every Broken Settings Backend & Section (`apps/settings/`):**
  - Updated [apps/settings/lib/about.sh](apps/settings/lib/about.sh) and [AboutSection.qml](apps/settings/sections/AboutSection.qml) (`channel` wired to `kaizian-channel` with `stable`/`test`/`dev` only, `dpkg-query` package counts, `kaizian-version` / `kaizian-last-update` / `/etc/kaizian/image`).
  - Updated [apps/settings/lib/packages.sh](apps/settings/lib/packages.sh) and [PackagesSection.qml](apps/settings/sections/PackagesSection.qml) (wired `Update all` to `kaizian-update`, replaced `.pacnew` with Debian `conffiles`, fixed multi-select removal).
  - Updated [apps/settings/lib/security.sh](apps/settings/lib/security.sh), [disk.sh](apps/settings/lib/disk.sh) (`Snapshot now` via `snapper` + `limine-snapper-sync`), [SettingsWindow.qml](apps/settings/SettingsWindow.qml) (prevented window close from killing launched commands, fixed `editConfig`), and added [apps/settings/tests/run.sh](apps/settings/tests/run.sh) (34/34 passing + 38 QML pages verified offscreen).
- [x] **Audit Every Route in the System Menu & Runner:** Filtered `omarchy-menu.jsonc` via [patches/menu.py](patches/menu.py) and fast dpkg guard helper [files/menu-guards.sh](files/menu-guards.sh) (`415` menu rows, `183` commands verified), updated `learn.kaizian` / `update.kaizian` / `update.channel.{stable,test,dev}` / Limine `system.snapshots`, and audited `plugins/org.kaizian.runner/`.
- [x] **Automated De-Arch & Settings/Menu Gate ([tests/menu-settings-audit.sh](tests/menu-settings-audit.sh)):** Initial static gate verifying Menu/Runner/Settings commands and `pacman`/`systemd-boot`/`rc`/`edge`/37signals removals *(remaining live menu & migration bugs tracked in `2.6`)*.

### 2.4 Commit the Intact, Already-Patched Base System In-Tree *(Complete)*
- [x] Materialized the cleaned, Debian-adapted, patched desktop system tree directly into [base/](base/) so the repository holds the complete, buildable base system (everything except Debian packages) rather than a sparse overlay on top of an external clone.
- [x] Retired `UPSTREAM_REPO` / `UPSTREAM_REF` shallow cloning, `desktop_tree()` tarball fetching, `patches/apply.sh`, `patches/debian.sh`, `patches/debian.py`, `patches/menu.py`, and `patches/rebrand.sh` from [chroot/image.sh](chroot/image.sh), [chroot/desktop.sh](chroot/desktop.sh), [tests/live-target.sh](tests/live-target.sh), [tests/installers-test.sh](tests/installers-test.sh), [previews/refresh.sh](previews/refresh.sh), and [tests/menu-settings-audit.sh](tests/menu-settings-audit.sh).
- [x] All subsequent fixes and improvements (`2.6` onward) edit the committed first-party files in [base/](base/) directly instead of adding patch-on-patch layers.

### 2.5 Persistent Build-Server Component & Package Cache *(Complete)*
- [x] Wired `KAIZIAN_CACHE` and optional `APT_PROXY` persistent caching into [image/build.sh](image/build.sh), [iso/build.sh](iso/build.sh), [chroot/image.sh](chroot/image.sh), and [chroot/desktop.sh](chroot/desktop.sh), plus [image/cache-prime.sh](image/cache-prime.sh) to pre-populate external pinned downloads, Limine, `xdg-terminal-exec`, `debootstrap`, `apt`, `live-build`, and container base images.
- [x] Verified persistent local cache and APT proxy end-to-end across a full image and ISO build on the build server (all pinned downloads & Limine served from cache, `2.4G` build cache + `1.9G` APT proxy cache populated cleanly for subsequent runs).

### 2.6 Remaining Menu/Settings Bug-Squashing & Bare-Metal Verification *(Final Phase 2 Gate — Started)*
- [x] **Fixed in `0.1.1-alpha`:**
  - VirtualBox login loop: software rendering when the VM has no usable GPU (`553510f`).
  - Kaizian's default apps registered by file type (`2813f08`), so Welcome no longer shows `disktree` as the file manager.
  - **Factory Restore** (System menu): back to the fresh install, system and home, after two confirmations.
  - **Theme Sync is native:** no setup, uninstall or bar icon; every option lives in Settings › Appearance › Theme Sync, with a restart notification after theme changes.
  - **Brave Origin opens ready:** themed from the first start (the color policy a headless theme set skipped), Dark Reader preinstalled, no Origin, first-run or welcome pages, and Dark Reader kept off Kaizian's own site.
- [ ] Walk every live System Menu route, submenu, toggle, installer, and remaining helper script against the intact in-tree files from `2.4` and fix everything still broken or unmigrated on Debian 13.
- [ ] Fix any remaining edge cases uncovered in `apps/settings/` during live desktop testing and expand `tests/menu-settings-audit.sh` + `apps/settings/tests/run.sh` to cover them.
- [ ] Verify cleanly on bare metal from a cache-backed ISO before closing Phase 2.

---

## Phase 3 — Native Kaizian Paths, Manifests, Standalone Skills & User Migrations *(Planned)*

Decouple legacy runtime directory names, base OS manifests, and skill generators once the intact base system (`2.4`) and remaining menu/migration fixes (`2.6`) are settled.

### 3.1 Native Paths & Core Shell Identifiers
- [ ] Own the Quickshell desktop shell (`shell/`) cleanly in-tree with native `org.kaizian.*` identifiers across bar, Pocket, dock, runner, lockscreen, notifications, OSD, polkit prompt, wallpaper/idle services, and Theme Sync.
- [ ] Move all runtime paths natively to `/usr/share/kaizian/`, `~/.config/kaizian/`, and `~/.local/state/kaizian/` (replacing legacy systemd units, polkit policies, glyph font naming &rarr; `kaizian.ttf`, and Hyprland `kaizian-hypr` Lua framework), leaving compatibility links only where `kaizian-compat` (Phase 7) needs them.

### 3.2 Native Debian Manifests & Standalone Skills
- [ ] Replace legacy Arch-mapped package lists in the base OS build with native Debian package manifests (`packages/kaizian-base.list`, `packages/kaizian-desktop.list`), keeping legacy mappings only inside `kaizian-compat`.
- [ ] Replace [skills/import.py](skills/import.py) (which depends on reading an external tree) with standalone first-party Kaizian skills documenting native `kaizian-*` commands, Debian paths, `kaizian plugin`, and Floating Mode workflows.

### 3.3 Seamless In-Place User Migrations
- [ ] Ship idempotent `files/migrations/` scripts that migrate existing user config/state directories into `~/.config/kaizian/` and `~/.local/state/kaizian/` while preserving compatibility links when `kaizian-compat` is installed.

---

## Phase 4 — First-Class Floating Mode: Dynamic Window Headers & Windows 11-Style Window Management *(In Progress — Resumes After Phase 2)*

Built on Debian `trixie-backports` Hyprland + Phase 1's ABI-locked `kaizian-hyprbars`, making Floating Mode feel as intentional, fast, and polished as Tiling Mode — welcoming Windows/macOS switchers while keeping Hyprland's speed and keyboard muscle memory. *(Milestone B is largely complete; Milestones A & C resume after Phase 2.)*

### 4.1 Milestone A — Keyboard Snapping & Pre-Snap Geometry Memory *(Easy–Medium Win — Next After Phase 2)*
- [ ] Build a lightweight window-management helper (`kaizian-snap`, Lua + `hyprctl` IPC daemon/script reading usable monitor workareas via `hyprctl monitors -j` reserved insets on `0.55.2`, seamlessly adopting native Lua `monitor.reserved` when `0.57+` lands) that records each floating window's **pre-snap geometry** (`x, y, w, h`) before snapping or maximizing so restoring returns the window to its exact previous size and position.
- [ ] Implement Windows 11-style floating hotkeys (active when a window is floating or workspace default is `floating`, without breaking tiling bindings):
  - `Super+Left` / `Super+Right` — snap to left/right 50% workarea (accounting for Buoybar/Dock reserved area and `gaps_in`/`gaps_out`).
  - Chained `Super+Left/Right` then `Super+Up/Down` — snap to top-left, top-right, bottom-left, or bottom-right quarter (quadrants).
  - `Super+Up` — maximize within usable workarea (from unsnapped, or promote bottom half to full); `Super+Down` — restore from maximized/snapped to pre-snap geometry, and on a second press minimize/hide to the taskbar or dock.
  - `Super+Shift+Left` / `Super+Shift+Right` — move floating/snapped window across monitors while preserving snap proportions or relative position.
- [ ] Expose mode switching (`Tiling` / `Floating` / `Scrolling`) cleanly in `kaizian-layout` and [WindowsSection.qml](apps/settings/sections/WindowsSection.qml).

### 4.2 Milestone B — Dynamic Window Headers (`kaizian-hyprbars` + Theme Sync)
- [x] Enable `kaizian-hyprbars` with dynamic per-window titlebar visibility ([files/defaults/hypr/kaizian-titlebars.lua](files/defaults/hypr/kaizian-titlebars.lua), `dc3b7a4`–`cb8031d`):
  - Shows headers on floating windows by default across all windows including browsers (`76643bc`), wired into **Settings > Windows** ([WindowsSection.qml](apps/settings/sections/WindowsSection.qml)): `Floating windows only` / `Always` / `Never`, header height (`28` default), and button side (Right/Left).
- [x] Integrate `kaizian-hyprbars` styling into **Theme Sync**:
  - Syncs bar background, title text color, Nerd Font button icons, light/dark icon contrast (`9104919`, `3cd9461`), blurred translucent bar rendering (`96ed70a`), clean rounded blurred corners (`cb8031d` / `zz-round-blur.patch`), and floating-workspace inactive opacity floor (`18a56b0`).
- [x] Ship Close, Maximize/Restore, and Minimize header buttons + `Super+M` (`bin/kaizian-window`, `74a6e89`), minimizing cleanly to `org.kaizian.dock` and Buoybar taskbar (with auto-show while any window is minimized and Settings option for floating workspaces).
- [ ] Remaining Milestone B ergonomics: double-click titlebar to maximize/restore, and dragging a maximized or snapped window by its header to restore its pre-snap size centered proportionally under the cursor (paired with Milestone A pre-snap memory).

### 4.3 Milestone C — Mouse Edge-Drag Snapping, Ghost Previews & Snap Layouts Overlay
- [ ] **Edge & Corner Drag Snapping**: Monitor pointer + window drag state (`hyprctl` cursor/window events) so dragging a floating window to the top edge (maximize), left/right edges (50% halves), or screen corners (25% quadrants) renders a translucent **Quickshell layer-shell ghost zone preview** and snaps on mouse release.
- [ ] **Snap Layouts Picker (`Super+Z` or hover over maximize button)**:
  - Pop up a theme-styled layout grid (50/50 split, 60/40 asymmetric, 3-column ultrawide, 2x2 quadrants, 1+2 priority split) for picking a target slot in one click or arrow-key press.
  - Optional **Snap Assist**: after snapping the primary window into a layout zone, offer thumbnails/list of other open windows on that workspace to fill the remaining zone.
- [ ] Tune the `win11`, `macos`, and `cinnamon` presets in [bin/kaizian-layout](bin/kaizian-layout) so new users choosing a desktop-familiar preset get a complete, cohesive floating desktop immediately.

---

## Phase 5 — Signed Kaizian APT Repository & `.deb` Packaging Foundation *(In Progress — 5.1 Live, Resumes After Phase 4)*

Eliminate raw root-tree copies (`extras/build.sh` writing straight into `/usr`) and unmanaged install scripts so `dpkg`/`apt` owns every file on disk and every upgrade/rollback is atomic and reversible via Snapper. *(5.1 signed APT repo is live, and `kaizian-update`/`channel`/`debug` landed in Phase 2; remaining `.deb` migrations in 5.2–5.3 resume after Phase 4.)*

### 5.1 Signed APT Repository Infrastructure
- [x] Stood up the live static signed APT repository at `https://nobledoodle.github.io/kaizian-pkg/apt` (`reprepro`, shared `pool/`, `Acquire-By-Hash: yes`, zero-rebuild promotion via [debs/promote.sh](debs/promote.sh)) publishing `kaizian-archive-keyring` (`2026.12-1kaizian1~deb13`) and `kaizian-hyprbars` (`0.55.2+git20260512.3aa21f2-1kaizian3~deb13`):
  - `trixie-kaizian-dev` — active development builds from `dev` *(populated)*.
  - `trixie-kaizian-test` — staging/release-candidate packages promoted from `dev` *(populated)*.
  - `trixie-kaizian-stable` — pinned release baseline packages promoted from `test` *(populated)*.
  - `trixie-kaizian-security` — post-1.0 security-only and critical-bugfix updates *(ready & signed)*.
- [x] Created [debs/recipes/kaizian-archive-keyring/](debs/recipes/kaizian-archive-keyring/) (`/usr/share/keyrings/kaizian-archive-keyring.gpg`) and wired DEB822 `/etc/apt/sources.list.d/kaizian.sources`, `/etc/kaizian/channel`, and `/etc/apt/preferences.d/kaizian-channel` (pinning Kaizian at `990` and `hyprland-plugin-hyprbars` at `-10`) into [chroot/image.sh](chroot/image.sh) (`147333a` on `dev`).
- [x] Automated offline-key GPG signing, signature verification, and `tests/archive-test.sh` tamper/HTTP tests in [debs/publish.sh](debs/publish.sh).

### 5.2 Convert All `extras/build.sh` Binaries & Scripted Installs to `.deb` Packages
- [ ] Package every binary currently built into `out/extras/<name>/root/` in [extras/build.sh](extras/build.sh) as a proper `.deb` (with `debian/control`, accurate `Depends:`, `Provides:`, `Replaces:`, and maintainer scripts):
  - **Core desktop & Wayland tooling**: `ghostty` (`1.4.0`), `qtengine` (`0.2.4`), `gpu-screen-recorder` (`6.2.1`, with `postinst` setting `cap_sys_admin` on `gsr-kms-server`), `capitaine-cursors` (`4`), `xdg-terminal-exec` (`0.14.4`, packaged cleanly to supersede Debian's `0.12.3` without fragile `dpkg-divert` hacks).
  - **Utilities & CLI tools**: `herdr` (`0.9.5`), `tzupdate` (`3.1.0`), `ttfx` (`0.5.1`).
  - **Migrated apps (bridged to Phase 6 forks)**: Wayland screensaver (`1.3.1`), `omacalc` (`0.4.2`), `omasnap` (`1.27.0`), `omawrite` (`0.7.9`), `plain` (`0.4.2`), `aether` (`4.33.0`), `disktree` (added in Phase 0).
  - **Optional curated tools**: Zed & Emacs presets (`2.3.0` / `1.10.1`), `openclaw` (`2026.12.3`).
- [ ] Convert [pkg/install/](pkg/install/) release packagers (`flea.sh`, `strata.sh`, `yazi.sh`, `helix.sh`, `hex.sh`, plus `kaizian-zen-browser` wrapper/package where redistribution allows) into repo-hosted `.deb` packages updated via CI/check scripts rather than ad-hoc tarball fetches at install time. Keep vendor apt repos (`brave-origin`, `brave-browser`, `google-chrome`, `microsoft-edge`, `vivaldi`, `firefox`, `mise`, `sublime-text`) pinned with verified keyrings.

### 5.3 Package Kaizian's First-Party Components as `.deb`s
- [ ] Package Kaizian's own software cleanly into the APT repo:
  - `kaizian-settings` (`apps/settings/`)
  - `kaizian-welcome` (`apps/welcome/`)
  - `kaizian-chroma` (`plugins/org.kaizian.chroma/` — Theme Sync + `hyprchromad`)
  - `kaizian-layout` (`bin/kaizian-layout` + layout state)
  - `kaizian-themes` (`themes/` + curated theme assets)
  - `kaizian-plugins` (Buoybar, `org.kaizian.dock`, `org.kaizian.lockscreen`, `org.kaizian.msn-ctrl`, `org.kaizian.runner`, `jrmmhm.pocket`, `io.github.nobledoodle.localsend`)
  - `kaizian-core` / `kaizian-shell` / `kaizian-defaults` (Phase 2.4's intact in-tree base system, Phase 3's native paths, shell configs, Hyprland defaults, Plymouth/Limine look, fontconfig, `kaizian-art`, migrations)
  - `kaizian-snap` (Phase 4's window-snapping helper)
  - `kaizian-update`, `kaizian-channel`, and `kaizian-debug` (Phase 2's native Debian CLI tools)

---

## Phase 6 — Kaizian-Specific App Forks *(Medium Complexity, Parallelizable)*

Replace patch-on-tarball builds with first-party Kaizian forks for every migrated app *(Arch script cleanup and Debian PAM ports now complete earlier in Phase 2)*.

### 6.1 Fork & Rebrand Migrated Apps
- [ ] Create Kaizian-owned repositories and `.deb` packages for all seven migrated apps, folding all Qt 6.8 / `layer-shell-qt` / Debian patches cleanly into source and updating icons, `.desktop` metadata, window titles, and About dialogs to Kaizian branding:
  - `omasnap` &rarr; **`kaizian-snap`** *(screenshot, annotation, OCR, pin, scroll capture)*
  - `plain` &rarr; **`kaizian-plain`** *(default lightweight text editor)*
  - `omacalc` &rarr; **`kaizian-calc`** *(desktop calculator)*
  - `omawrite` &rarr; **`kaizian-write`** *(distraction-free markdown/prose editor)*
  - `aether` &rarr; **`kaizian-aether`** *(theme generator & live preview)*
  - Wayland screensaver (`1.3.1`) &rarr; **`kaizian-screensaver`** *(Wayland screensaver)*
  - `disktree` &rarr; **`kaizian-disktree`** *(terminal disk usage analyzer)*
- [ ] Audit neutral/helper tools in `extras/build.sh` (`ttfx`, `herdr`, `tzupdate`, `openclaw`, and optional Zed/Emacs presets): keep neutral upstream packages (`tzupdate`, `herdr`) clean in the APT repo, and fork or drop the remaining named extras (`ttfx` &rarr; `kaizian-ttfx` or bundled in `kaizian-screensaver`; evaluate bundled editor presets vs. standard Debian configs).

---

## Phase 7 — Drop-In Plugin Compatibility CLI (`kaizian-plugin`) *(Medium–High Complexity)*

Allow users to install third-party Quickshell/Hyprland plugins with a single command while automatically adapting Arch/Qt 6.9+ assumptions and protecting desktop stability.

### 7.1 Single-Command Plugin Manager (`kaizian plugin`)
- [ ] Replace ad-hoc manual conversion steps with a first-class CLI (`kaizian plugin` / `kaizian-plugin`):
  - `kaizian plugin install <git-url | local-dir>` — fetch, scan, convert, validate offscreen, and install atomically.
  - `kaizian plugin scan <path>` — run static compatibility report without modifying anything.
  - `kaizian plugin test <id|path>` — render widget/panel offscreen on Kaizian's Qt 6.8 + Quickshell and print QML warnings/errors.
  - `kaizian plugin enable|disable|remove|list|update|rollback <id>` — manage plugin state cleanly with pre/post snapshots of `~/.config/kaizian/plugins/`.
  - `kaizian plugin safe-mode` — temporarily disable all third-party plugins for recovery.

### 7.2 Automated Conversion & Staging Pipeline
- [ ] Always clone or copy into an isolated staging directory (`~/.cache/kaizian/plugin-staging/<id>`), never straight into the live plugin directory (preventing partial hot-reloads and stale `IpcHandler` failures).
- [ ] Upgrade [skills/kaizian-convert-plugin/](skills/kaizian-convert-plugin/) (`scan.sh` + conversion rules) into an automated transformer that:
  - Rewrites Qt 6.9+ QML incompatibilities (`native` identifier collisions, missing `import Qt.labs.qmlmodels` for `DelegateChooser`, `RectangularShadow` &rarr; `RectangularGlow`/`MultiEffect` runtime shim, `SearchField` compatibility, bash 5.3 `${ ...; }` syntax &rarr; `$(...)`) — addressing the primary plugin friction on Qt `6.8.2`.
  - Automatically guards newer Hyprland 0.57+ Lua calls (`workspace.change_id`, `monitor.reserved`, `workspace.special_active`) alongside the Qt 6.8.2 transforms while `trixie-backports` sits at `0.55.2`, and maps `hyprctl keyword` cleanly.
  - Translates Debian multiarch PAM/Qt paths and common `pacman -S` / `pacman -Q` calls to `kaizian pkg` / `dpkg-query` where unambiguous, and **halts with a clear security prompt** if a plugin ships `sudo`/root helper scripts or unrecognized network/binary installers.
  - Records a conversion manifest (`.kaizian-compat.json`) inside the plugin directory so future updates re-apply cleanly.

### 7.3 Preflight Offscreen Validation & Runtime Stability Guard
- [ ] Run Qt 6.8 `qmlformat` syntax checks and headless Quickshell component loading before activating any plugin; refuse activation on QML parse/type errors and show exact line numbers.
- [ ] Add a **watch/quarantine guard** in the shell launcher: if enabling a third-party plugin causes repeated Quickshell restarts within 15 seconds, automatically disable that plugin, preserve its files for inspection, notify the user on desktop recovery, and keep the bar running.

### 7.4 Isolated Compatibility Shim (`kaizian-compat`)
- [ ] Isolate all backwards compatibility into one optional, cleanly removable `.deb` package (`kaizian-compat`):
  - Provides legacy environment paths and CLI wrapper symlinks forwarding to `kaizian-*`.
  - Bridges legacy user config and state directories for unmodified third-party plugins.
  - Exposes `qs.Commons` / `qs.Ui` QML compatibility shims matching upstream plugin contracts.
  - Retains the legacy Arch-to-Debian package mapper strictly for plugin dependency resolution.

---

## Phase 8 — Hardware Validation, Kaizian 1.0 Release & Long-Term Maintenance *(Release Gate)*

Final verification gate before tagging **Kaizian 1.0** and locking the baseline to security-only maintenance.

### 8.1 NVIDIA 550 Validation *(Final Hardware Milestone)*
- [ ] Validate `nvidia-driver` 550 (`trixie-backports`) on kernel `6.12` end-to-end on real NVIDIA hardware:
  - Live ISO hardware detection and `chroot/machine.sh` driver keep/purge logic.
  - Hyprland (`trixie-backports` + `kaizian-hyprbars`) + Quickshell rendering, external monitors, suspend/resume, lock-before-suspend, and `gpu-screen-recorder` hardware encoding.

### 8.2 Reproducible Repo-Backed ISO Build
- [ ] Build `out/rootfs.squashfs` ([image/build.sh](image/build.sh)) and `out/kaizian-YYYYMMDD.iso` ([iso/build.sh](iso/build.sh)) purely from the intact in-tree base system, Debian 13 (`trixie` + `trixie-backports`), Kaizian's signed APT repository, and the persistent local build-server cache — zero live external GitHub clones or unpinned curl downloads during ISO generation.

### 8.3 Automated Release Gate
- [ ] Pass the full automated test suite against the 1.0 candidate ISO:
  - [tests/vm-test.sh](tests/vm-test.sh) — unattended UEFI + LUKS2 + Btrfs + Limine offline VM install, unlock, and boot verification.
  - [tests/installers-test.sh](tests/installers-test.sh) — all selectable browsers, file managers, terminals, shells, editors, agents, and dictation installers.
  - [tests/pkg-layer.sh](tests/pkg-layer.sh), [tests/check-packages.sh](tests/check-packages.sh), [tests/term-art.sh](tests/term-art.sh), `tests/menu-settings-audit.sh`.
  - Theme Sync (`org.kaizian.chroma`) + Floating Mode (`kaizian-snap` + `hyprbars`) end-to-end smoke test.
  - Snapper pre/post `apt` snapshot and Limine bootable rollback verification.

### 8.4 Kaizian 1.0 Freeze & Maintenance Cadence
- [ ] Tag `kaizian-1.0`, freeze `trixie-kaizian-stable` package versions (read-only), and switch ongoing `stable` operations exclusively to `trixie-kaizian-security` (CVE patches, critical bugfixes, and automated `kaizian-hyprbars` ABI rebuilds) plus Debian 13 `trixie-security` and `trixie-backports` updates.
- [ ] Keep post-1.0 feature proposals open on `dev` under heavy scrutiny: accept only changes that improve overall UX without breaking Kaizian's foundations, keep system operations configurable and straightforward, avoid unnecessary bloat or stability risks, and exclude immature projects or poorly supported AI-coded applications (AI-coded apps are scrutinized rather than blanket-denied).
- [ ] Remove temporary test accounts, SSH test drop-ins, and test firewall rules from all development/test machines before shipping.
