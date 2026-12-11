# Kaizian's Own Packages (Phase 3A): the Plan

Today the image copies Kaizian's own files into place (`chroot/desktop.sh`, `defaults.sh`,
`look.sh`, `system.sh`), so an installed machine gets a fix only by reinstalling. Phase 3A
turns each of those copies into a Debian package in the signed repo, so `kaizian-update`
(`apt dist-upgrade`) delivers them, and the image, the install on Debian (5A) and the ISO from
the repo (5C) all install the same packages.

**State:** `kaizian-settings` and `kaizian-welcome` are built (`debs/build.sh settings welcome`)
and checked (`debs/check-apps.sh`). Everything else here is the plan.

**Notation.** `<old>` stands for the upstream name that rename step 3 (2F) removes from paths;
this file avoids the word so the upstream-name ratchet in `tests/menu-settings-audit.sh` stays put.
`$TREE` is the desktop tree: today `/usr/share/<old>` (the first variable in
`chroot/desktop.sh`), `/usr/share/kaizian` after step 3. Command names are the kaizian-* names
of rename step 2; the old names stay links in the compatibility shim.

---

## 1. Rules for Every Package

- **Built as `debs/build.sh` builds:** a fresh, memory-capped Debian 13 container (`PODMAN=podman`
  runs it rootless), `debian/` in `debs/recipes/<package>/`, `XB-Kaizian-Git-Commit` and
  `XB-Kaizian-Build-Branch` from the commit, `out/debs/` with `SHA256SUMS` and `ABI.env` from
  `debs/manifest.sh`, so `debs/promote.sh` moves one build `dev` → `test` → `stable` unchanged.
- **Versions** carry no channel: `KAIZIAN_UPSTREAM+git<YYYYMMDD>.<sha>-1kaizian<rev>~deb13`
  (`debs/versions.env`), where the commit is the last one that touched the package's source
  folders or its recipe. A package whose files did not change keeps its version, so apt
  downloads nothing for it.
- **Paths are variables until rename step 3:** `debs/paths.env` holds the install paths, and
  `KAIZIAN_TREE` defaults to whatever `chroot/desktop.sh` sets. Step 3 changes that file once;
  the recipes never spell a path with `<old>` in it.
- **Nothing in `/usr/local`** (ROADMAP 3A): `/usr/bin`, `/usr/sbin`, `/usr/lib/kaizian`,
  `/usr/share/kaizian`. Units go to `/usr/lib/systemd/{system,user}`, not `/etc/systemd`.
- **dpkg owns links too.** What `desktop_wire` creates with `ln -s` at image time (command
  links in `/usr/bin`, the fontconfig link) the packages ship as symlinks, so removal and
  upgrades handle them. Only what depends on the machine stays in maintainer scripts.
- **Maintainer scripts are idempotent** (`postinst configure` runs again on every upgrade and
  on `dpkg-reconfigure`), never prompt, and never touch a home folder.
- **Conffiles:** everything under `/etc` (debhelper compat 13 marks them). `kaizian-update` runs
  apt with `--force-confdef --force-confold`, so an edited conffile is kept and the new one lands
  as `.dpkg-dist`. Kaizian keeps `/etc` small: defaults live in `/usr` where the program reads
  them from there (`/usr/share/uwsm/env.d`, `/usr/lib/environment.d`, `/usr/share/polkit-1`).

## 2. The Split

The ROADMAP 3A table, with Settings and Welcome as packages of their own (they change often,
are small, and have their own tests); `kaizian-desktop` depends on both.

| Package | Arch | Contents (from) | Depends |
|---|---|---|---|
| `kaizian-core` | all | system commands, package layer, apt hooks (`bin/`, `pkg/`, `files/`, `packages/*.list`) | Debian base tools; `kaizian-archive-keyring` |
| `kaizian-desktop` | all | the desktop tree (`base/` → `$TREE`), what `desktop_wire` puts into the system, `/etc/skel`, agent skills, presets | `kaizian-core`, `kaizian-settings`, `kaizian-welcome`, the desktop package set |
| `kaizian-settings` | all | Settings (`apps/settings`) | `quickshell`, Qt Quick modules, `hyprland`, `jq`, `python3` |
| `kaizian-welcome` | all | Welcome (`apps/welcome`) | `quickshell`, Qt Quick modules, `jq` |
| `kaizian-plugins` | all | Buoybar, dock, lock screen, msn-ctrl, runner, Pocket, LocalSend, Theme Sync (`plugins/`) | `kaizian-desktop`, Theme Sync's engine dependencies |
| `kaizian-themes` | all | `themes/`, the theme pictures (`previews/themes`), the pinned wallpaper set | none (`kaizian-desktop` depends on it) |
| `kaizian-boot-limine` | amd64 | pinned Limine (2E), kernel hooks, `limine-snapper-sync`, the boot look | `kaizian-core` |
| `kaizian-snapshots` | all | Snapper configuration, the apt snapshot hook, snapshot and factory restore | `snapper`, `btrfs-progs`; `Recommends: kaizian-boot-limine` |
| `kaizian` | all | metapackage | `kaizian-core`, `-desktop`, `-plugins`, `-themes` |
| `kaizian-compat` | all | the 2F shim (old command names, paths, QML imports) | 4B |

`kaizian-defaults` (skel and themes in one package) was considered and dropped: `/etc/skel` is
built from the tree's `config/` and changes with it, so it belongs to `kaizian-desktop`, and the
themes are large and rarely change, so they stay apart (ROADMAP).

## 3. Which File Goes Where

From `chroot/*.sh` on this branch. "Today" is where the image puts it; "Package" is the
package and its path when it differs.

### kaizian-core
| From | Today | Package |
|---|---|---|
| `bin/kaizian-{update,channel,version,last-update,debug}` | `/usr/local/bin/` | `/usr/bin/` |
| `bin/kaizian-browser-wrap` | `/usr/local/sbin/` | `/usr/sbin/`; its apt hook names the new path |
| generated `DPkg::Post-Invoke` hook | `/etc/apt/apt.conf.d/80kaizian-browser-wrap` | same (conffile, shipped as a file) |
| `files/apt-periodic` | `/etc/apt/apt.conf.d/20kaizian-periodic` | same (conffile) |
| `files/menu-guards.sh` | `/usr/share/kaizian/menu-guards.sh` | same |
| `pkg/lib.sh`, `packages/{kaizian-catalog,upstream-names,kaizian-desktop}.list` | `/usr/share/kaizian/pkg/` | same |
| `pkg/repos/*`, `pkg/install/*.sh` | `/usr/share/kaizian/pkg/{repos,install}` | same |
| `pkg/bin/kaizian-pkg-*` | `$TREE/bin/` (links in `/usr/bin`) | `/usr/bin/` as files; `kaizian-pkg-add-curated` stays a real file (pkexec matches its path) |
| `files/hw-report.sh` | `/usr/share/kaizian/hw-report.sh` | same |
| generated `kaizian-sbin.sh` | `/etc/profile.d/` | same (conffile) |
| `/var/lib/kaizian` | created | `debian/dirs` |

### kaizian-desktop
| From | Today | Package |
|---|---|---|
| `base/` | `$TREE` (rsync) | same; `themes/` and `default/agents/skills` excluded (own packages or below) |
| `$TREE/bin/*` | links `/usr/bin/<name>` | dpkg-owned links, generated at build time from the tree, never over a Debian file (the build fails if a Debian package in the desktop set ships the same path) |
| `bin/kaizian-{layout,window}` | `/usr/bin/` | same |
| `bin/yazi-filemanager1`, `files/defaults/ai-off.lua`, `files/shell/kaizian.{fish,zsh}` | `/usr/share/kaizian/` | same |
| `previews/{session.sh,hyprland.lua,shim.c,home}` | `/usr/share/kaizian/previews` | same |
| `skills/kaizian*` | `$TREE/default/agents/skills/` | same |
| `default/polkit/*.policy` | `/usr/share/polkit-1/actions/` | same |
| `default/fonts/<old>/<old>.ttf`, `50-<old>.conf` | `/usr/share/fonts/...`, `/usr/share/fontconfig/conf.avail/` | same; the `/etc/fonts/conf.d` link shipped; the glyph font is renamed `kaizian.ttf` in step 3 |
| `etc/profile.d/<old>.sh`, `90-<old>.conf` (the tree's path variable) | `/etc/profile.d/`, `/etc/environment.d/` | same until step 3 (conffiles) |
| `default/uwsm/env.d/10-<old>` | `/usr/share/uwsm/env.d/` | same |
| `default/xdg-terminal-exec/*.list`, `default/applications/mimeapps.list` | `/usr/share/...` | same |
| `default/environment.d/*.conf`, `default/systemd/user/*` | `/usr/lib/environment.d`, `/usr/lib/systemd/user` | same |
| `etc/xkb/*` | `/etc/xkb/` | same (conffiles) |
| `etc/sudoers.d/*` | `/etc/sudoers.d/` (0440) | same, 0440, checked with `visudo -cf` at build time and in `postinst` |
| `etc/tmpfiles.d/<old>-nopasswd-sudo.conf` | `/etc/tmpfiles.d/` | `/usr/lib/tmpfiles.d/` |
| `etc/fastfetch/config.jsonc` | `/etc/fastfetch/` | same (conffile) |
| `files/pam-configs/kaizian-{fingerprint,fido2}` | `/usr/share/pam-configs/` | same; off until set up, as today |
| `files/passwordless-unlock` | `/usr/local/lib/kaizian/` | `/usr/lib/kaizian/` |
| `branding/kaizian-art`, `files/kaizian-art-sync`, `kaizian-art.service` | `/usr/lib/kaizian/`, `/usr/local/sbin/`, `/etc/systemd/system/` | `/usr/lib/kaizian/`, `/usr/sbin/`, `/usr/lib/systemd/system/` |
| `files/plymouth/kaizian/*` | `/usr/share/plymouth/themes/kaizian/` | same |
| `files/greetd.service` | `/etc/systemd/system/greetd.service` | a drop-in `/usr/lib/systemd/system/greetd.service.d/kaizian.conf` instead of replacing Debian's unit (needs a VM check) |
| generated `kaizian-runner` | `/usr/local/bin/` | `/usr/bin/` (moves to `kaizian-plugins` once plugins are system-wide) |
| generated `90_kaizian.gschema.override` | `/usr/share/glib-2.0/schemas/` | same; Debian's trigger recompiles the schemas |
| `fd`, `bat` links to `fdfind`, `batcat` | `/usr/local/bin/` | `/usr/lib/kaizian/bin/` on the session `PATH` (`/usr/bin/fd` could clash with a future Debian package) |
| `config/` → `/etc/skel/.config`, `bashrc`, toggles, branding, `defaults_home /etc/skel` | `/etc/skel` | same (conffiles: they only seed new accounts) |
| Zed and Emacs presets (2E) | scripts | `/usr/share/kaizian/presets/` |

### kaizian-settings and kaizian-welcome *(built)*
| From | Today and package |
|---|---|
| `apps/settings/` (minus launcher and desktop entry) | `$KAIZIAN_SETTINGS_DIR` = `/usr/share/kaizian/settings`, with `Commons` and `Ui` linked to `$TREE/shell/` |
| `apps/settings/kaizian-settings`, `.desktop`, `icon.png` | `/usr/bin/kaizian-settings`, `/usr/share/applications/`, `/usr/share/icons/hicolor/256x256/apps/kaizian-settings.png` |
| `apps/welcome/` (minus launcher and desktop entry) | `$KAIZIAN_WELCOME_DIR` = `/usr/share/kaizian/welcome`, `Commons` linked to `$TREE/shell/Commons` |
| `apps/welcome/kaizian-welcome`, `.desktop` | `/usr/bin/kaizian-welcome`, `/usr/share/applications/` |

The packages install exactly these paths (`debs/check-apps.sh`), with two deliberate
differences: modes are always 0755/0644 (the image's `cp -a` keeps a group-writable checkout's
modes), and the `Commons`/`Ui` links are relative (Debian policy; same target).

### kaizian-plugins, kaizian-themes
- `plugins/*` → a system plugin folder (`$TREE/plugins` or `/usr/share/kaizian/plugins`, after
  the shell loads plugins from a system folder with the user's folder first: the 3A blocker).
  Until then `defaults_home` keeps copying them into each account.
- Theme Sync's engine (`make -C plugins/org.kaizian.chroma install PREFIX=/usr`) → files in the
  package; `systemctl --global enable hyprchromad.service` in `postinst`.
- `themes/*`, `previews/themes/*.png` → `$TREE/themes/`; the regions' default theme files.
- The wallpaper set (`BG_VER`, pinned sha256) is fetched in the build container, not at install.

### kaizian-boot-limine, kaizian-snapshots
- `files/limine-snapper-sync`, `files/limine-kernel-hook` (as `/etc/kernel/postinst.d/zz-kaizian-limine`,
  `postrm.d`, `/etc/initramfs/post-update.d`), `files/limine/look.conf` (`/etc/kaizian/limine-look.conf`),
  pinned Limine from 2E: `kaizian-boot-limine`. Its EFI binary leaves `/usr/local` with 2E.
- `files/apt-snapper`, `files/kaizian-snapshot-restore`, `files/kaizian-factory-restore`, the
  Snapper configuration from `system_snapper`: `kaizian-snapshots`.

## 4. Maintainer Scripts

What `desktop_wire` and its neighbors do today that cannot be a plain file:

| Step | Package, script | Idempotent how |
|---|---|---|
| `wheel` group (Debian has none) | desktop `postinst` | `getent group wheel \|\| addgroup --system wheel`; never removed (users may be in it) |
| sudoers rules | desktop `postinst` | `visudo -cq` after unpack; on failure the rule files are moved aside and `postinst` fails, so sudo keeps working |
| `systemctl --global mask` hypridle, hyprpaper, mako, hyprpolkitagent, swayosd-server; `--global disable` foot-server | desktop `postinst`; `postrm purge` unmasks | masking twice is a no-op |
| `systemctl --global enable hyprchromad.service` | plugins `postinst` (`deb-systemd-helper --user`) | helper tracks state |
| `kaizian-browser-wrap --all` | core `postinst`, then its own apt hook | already rerun after every apt run |
| `update-alternatives --set awk /usr/bin/gawk` (`desktop_packages`) | desktop `postinst` | sets the same value again |
| umask 022 (`/etc/login.defs`, `pam_umask`) | desktop: a `pam-auth-update` profile for `pam_umask`; `login.defs` stays an image step (another package's conffile) | profile is declarative |
| `kaizian-art-sync`, Plymouth theme selection, `update-initramfs` | boot package `postinst`, through the `initramfs-tools` trigger | trigger runs once per apt run |
| `glib-compile-schemas`, icon caches, fontconfig cache | none: Debian's dpkg triggers do it | |
| Leftover links from older trees in `/usr/bin` | desktop `postinst`: remove dangling `kaizian-*` and old-name links dpkg does not own | only dangling, only unowned |

Never in maintainer scripts: anything in a home folder (migrations and `kaizian-update`'s per-user
step do that), network access, or questions.

## 5. Moving Alpha Installs onto Packages

An alpha install has every file above, copied and owned by no package. Three things go wrong
if a package just lands on top, and each has a fix:

1. **Stale files in copied folders.** dpkg replaces an unowned file silently, but files the new
   version no longer has stay. Fix: `preinst install` removes the copied folder when dpkg owns
   none of it (`kaizian-settings`, `kaizian-welcome` do this now). For `$TREE` the same, keeping
   `themes/*/backgrounds` until `kaizian-themes` owns them.
2. **Old copies in `/usr/local` win.** `/usr/local/bin` comes before `/usr/bin` in `PATH`.
   Fix: `kaizian-core` `postinst` removes the `/usr/local` paths of section 3 when dpkg owns
   none of them and they are Kaizian's (a regular file whose name is on the list, or a link
   into `$TREE`). Logged to `/var/log/kaizian-migrate.log`.
3. **`/etc` files the image wrote become conffiles.** With `--force-confold` dpkg keeps a file
   that is already there, so the packaged version would never land. Fix: each package lists the
   sha256 of every alpha version of its `/etc` files (`debian/alpha-etc.sha256`, from the
   released images); `preinst install` removes an unowned file whose sum is on the list, so the
   package's version installs. An edited one stays, and the new one lands as `.dpkg-dist`.

**How an alpha install starts (open):** `apt dist-upgrade` installs no new package unless
something installed depends on it, and alpha installs own no Kaizian package that could. Either
`kaizian-update` learns to `apt install kaizian` once (it is updated by the image copy, so this
needs one last copied fix or a reinstall), or the keyring package, if alpha installs carry it,
gains a `Depends` for one release. The same question holds for 2E's packages; decide once for
both. The test is a VM installed from `kaizian-0.1.1-alpha`, updated, then
`debs/check-apps.sh`-style lists compared with a fresh install from packages.

## 6. Depends

- **Between Kaizian's packages:** exact `(= ${binary:Version})` only where files must match
  (none today); otherwise `>=` the version that introduced what is used. `kaizian-settings`
  and `kaizian-welcome` will add `Depends: kaizian-desktop (>= <first packaged version>)` once
  that package exists (they need `$TREE/shell` and its commands). Until then they install,
  but do not start, without the tree.
- **On Debian:** `kaizian-desktop`'s `Depends` are generated from `packages/kaizian-desktop.list`
  at build time (backports ones with a `>=` of the backports version); what the menu installs
  on demand stays out. Extras from 2E are `Recommends`, so the install on Debian can leave
  them out.
- **Replaces/Breaks:** none needed for alpha (no package owned these files). When 2F step 3
  moves paths, the packages with the new paths `Breaks/Replaces` their own older versions.

## 7. What Waits for 2F

- **Step 2 (commands, running now):** the `/usr/bin` link list for `kaizian-desktop` is
  generated from the renamed tree; old names belong to the shim (`kaizian-compat`).
- **Step 3 (paths):** `debs/paths.env` changes once (`KAIZIAN_TREE=/usr/share/kaizian`); the
  tree's own `settings` and `welcome` names must not clash with the app folders (check before
  step 3 picks the layout). Profile and environment files, units, polkit policies and the glyph
  font get their final names; the alpha migration in section 5 then also removes the old-path
  copies.
- **Step 4 (shell identifiers):** affects `kaizian-plugins` only.
- **System-wide plugin folder:** blocks `kaizian-plugins`.

## 8. Order of Work

1. `kaizian-settings`, `kaizian-welcome`: built and checked. *(done)*
2. `kaizian-core`: small, no 2F dependency once step 2 has landed; includes the `/usr/local`
   cleanup.
3. `kaizian-themes`: no 2F dependency beyond `$TREE`.
4. `kaizian-desktop` after step 3, then `kaizian-plugins` after the system plugin folder.
5. `kaizian-boot-limine` with 2E's Limine package; `kaizian-snapshots`.
6. The image installs the packages instead of copying (`chroot/` change, its owner's lane), and
   `debs/check-apps.sh` grows into a check per package.
