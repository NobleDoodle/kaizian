# Lane 3A Report, Round 2: Kaizian's Own Packages

Branch `lane/3a-packages`, started on dev at `80fbf40`; dev with rename steps 3 and 4 (`5dac118`)
merged in at `76c15cd` (no conflicts). Only `debs/` changed. `tests/menu-settings-audit.sh`
passes; no file in debs/ adds an upstream-name mention.

## What Was Built

Every remaining package of `debs/PACKAGES.md`, built by **`debs/build.sh system`** (with
`settings` and `welcome`): `kaizian-core`, `kaizian-desktop`, `kaizian-themes`, `kaizian-plugins`,
`kaizian-snapshots`, `kaizian-boot-limine` and the `kaizian` metapackage.

**How:** the packages are filled by the image's own steps, not by a second copy of them.
`debs/harvest.sh` runs `chroot/*.sh`'s functions in image.sh's order inside the build container;
`debs/harvest.py` sorts every new path into a package by **`debs/packages.map`** and fails the
build on any path or change to the system the map does not account for. Units the steps enable
or mask, other packages' files they replace (`/etc/skel/.bashrc`, diverted) and edits they make
(`login.defs`, `pam_env.conf`, `/etc/default/snapper`...) become maintainer-script steps, each
quoting the image function it mirrors. So when chroot/ changes (rename steps 3 and 4 included),
the packages follow at the next build; a new kind of file fails the build until the map says
where it goes.

- **Nothing in `/usr/local`:** `debs/relocated.list` moves the 16 `/usr/local` paths to `/usr` and
  rewrites references to them in 24 packaged files (whole paths only). Where a moved command
  lands on the tree's `/usr/bin` link of the same name (`kaizian-update` and four more), the
  command wins and the wrapper's link goes.
- **Limine pinned** as the image takes it (a `vX.x-binary` branch): `LIMINE_BRANCH`, `LIMINE_COMMIT`
  and `LIMINE_SHA256` in `debs/versions.env` (`v11.x-binary` at `5be26a7`); the build fails if
  the branch moved or the binary differs.
- **Depends** of kaizian-desktop are generated from `packages/kaizian-desktop.list`, with
  `>= <backports version>` where the image takes backports.
- **Versions** are stamped per package from the sources its files come from, so a desktop fix
  does not re-download the themes (239 MB) or icon sets (71 MB).
- **Settings and Welcome:** the alpha `preinst` is gone (alpha installs are not migrated); both
  get the same `/usr` rewrite (Settings calls `limine-snapper-sync`).
- **`debs/check-system.sh`** (new) and **`debs/check-apps.sh`** (alpha step removed).
- **`debs/PACKAGES.md`** rewritten: the harvest, the split with sizes, maintainer scripts, section 5
  is now the decision (no alpha migration), section 8 lists per package what rename step 3 and a
  system-wide plugin folder must give it, section 9 the owner's items.

Sizes: core 90 KB, desktop 8.6 MB, themes 239 MB, icon-themes 71 MB, plugins 13 MB, snapshots
6 KB, boot-limine 126 KB, metapackage 2 KB.

## Commits

`fc32de4` Settings/Welcome: no alpha preinst, /usr paths · `89b2add` the harvest · `3d60620` the
recipes and build target · `90f9510` check-system.sh · `8109cf9` check-apps.sh without alpha ·
`6e8cc33` moved commands win over tree links · `a9a570f` PACKAGES.md · `417803f` diverted files
outside /etc, the check installs as the image does · `8b2e190` no SIGPIPE in the Depends step ·
`7e2946d` faster check, docs installed · `76c15cd` merge of dev (rename steps 3 and 4) · `846b7cb`
the shim's old paths through `$OLD` · `1abf1a2` two xz threads (2 GB cap) · and this report.

## How It Was Tested

Built locally (rootless podman, Debian 13 amd64 `trixie-slim`, 3 GB cap) from a clone, then
`debs/check-system.sh` in a clean Debian 13 container (3 GB cap), with `kaizian-archive-keyring`
and 2E's `xdg-terminal-exec` 0.14.4 copied from the server's ISO build output. Twice: before the
rename merge (`417803f`, 491,829 paths) and after it (`846b7cb`, the renamed tree, 491,827
paths); both times every check passed:

```
ok    the packages install what the image installs (491827 paths: type, mode, content, link)
ok    sudo rules parse / wheel group / umask 022 (login.defs)
ok    masked NetworkManager-wait-online, hypridle, hyprpaper, hyprpolkitagent, mako, swayosd-server
ok    enabled hyprchromad.service
ok    purge leaves none of their files or links
```

The whole desktop package set installs through kaizian-desktop's Depends. "Same content"
means byte-identical to what the image's steps wrote, after the `/usr` rewrite; one file is
excluded because postinst redraws it (below).

After the merge the packages carry the new names: `/usr/share/kaizian` as the tree with
Kaizian's own pieces beside it, `KAIZIAN_PATH` in the scripts, the shim's old command names,
`/usr/share/<old>` and `~/.config/<old>` (in `/etc/skel`) as links in kaizian-desktop, as the
image installs them. Nothing in debs/ needed a change but one map rule (`$OLD`, read from
`compat/commands.list`).

**On the server** (rootless podman, 2 GB cap, the official `debian:trixie`, in
`/var/tmp/kz-3a/`), at `1abf1a2` plus `check-system.sh` from the last commit:

- `PODMAN=podman debs/build.sh system settings welcome`: all nine packages built.
- `PODMAN=podman debs/check-system.sh`: every check passed, 491,824 paths identical to the image
  (the same lines as above).
- `PODMAN=podman debs/check-apps.sh`: Settings and Welcome install the 159 paths desktop.sh does,
  all owned, removal clean.

Getting there took three fixes the 2 GB cap and the full image exposed: SIGPIPE in the Depends
step (`8b2e190`), xz killed packing kaizian-themes (`1abf1a2`), and the check stopping silently
on an image without dpkg exclude rules (last commit). Two runs were not started or were stopped
because an ISO build was running; nothing else of mine ran there.

Not tested: a boot. The packages install and purge cleanly in a container, but the desktop
from packages has not been started in a VM; that needs the image to install the packages first.

## For the Owner (Outside debs/)

1. **Backports: decided, the pin ships in kaizian-core** (round 4). For all three ways in to match:
   - **chroot/ (the image):** until the image installs kaizian-core, write the same file in
     `system_apt`, before the first backports install: `/etc/apt/preferences.d/kaizian-backports`
     with `Package: *`, `Pin: release n=trixie-backports`, `Pin-Priority: 500` (the exact text is
     `debs/recipes/kaizian-core/debian/kaizian-backports`; installing kaizian-core later replaces
     it with dpkg's copy). Then `install_backports` and `APT_TARGET=...-backports` can become
     plain installs, as the packages need. Once the image installs the packages, the file comes
     with kaizian-core and the `system_apt` lines go.
   - **5A's installer:** add the Kaizian source and keyring, install `kaizian-core` first (its
     Depends are trixie's; it brings the pin), then `apt-get install kaizian` with plain apt, no
     `-t`. That is exactly what `debs/check-system.sh` does.
   - **5C (ISO from the repo):** the same as 5A.
2. **`kaizian-art-sync` writes into the tree** (`$TREE/default/plymouth/shutdown.png`, and
   `/var/lib/<old>/login/`). In a package that file is dpkg's: an upgrade puts the static one
   back, and art-sync redraws only when the display size changes. It should write to `/var/lib`
   only (files/kaizian-art-sync, base/).
3. **Sources naming `/usr/local`:** the list is in PACKAGES.md section 9. Once they name `/usr`
   (with step 3), the build-time rewrite finds nothing and the five tree wrappers that only `exec`
   the core command can go.
4. **The image switching to packages** (a chroot/ change): `apt-get install kaizian
   kaizian-snapshots kaizian-boot-limine` in place of `desktop_system`, `defaults_system` and the
   boot and snapshot steps, keeping the steps of PACKAGES.md section 7; `machine.sh` then reads
   Limine from `/usr/lib/kaizian/limine`.
5. **`yaru-theme-icon` 26.10** (Ubuntu's, for Theme Sync's Yaru colors) is a Recommends until
   Kaizian's repository carries it.
6. **kaizian-themes is still 239 MB**, almost all of it the wallpapers (314 files). The icon sets
   are their own package now (71 MB, round 3). Smaller wallpapers or a per-theme split would be
   the next step if downloads matter.
7. **The shim is in kaizian-desktop** (as the image installs it); moving it into `kaizian-compat`
   (4B) is one section of `packages.map` and a recipe.
8. **Group-writable files in the image:** `desktop_tree` and friends use `cp -a` and keep the
   checkout's modes; on the server (umask 002) that gives 0775/0664 files under
   `/usr/share/kaizian`. `chmod -R go-w` after the copies (chroot/) fixes it; the packages are
   already right.
9. **System-wide plugin folder** (shell change): until it exists, kaizian-plugins puts the plugins
   into `/etc/skel` only, so existing accounts never get plugin updates from apt.

## Round 3 (Asked For After the Report)

**Icon sets split** (`57edb1a`): adw-gtk3, Reversal and WhiteSur moved from kaizian-themes into
`kaizian-icon-themes` (71 MB), which kaizian-plugins (Theme Sync) depends on. My earlier estimate
was wrong: the icon sets were not most of the 310 MB; the themes' wallpapers are (239 MB in 314
files). Each system package is now stamped only from its own sources and the `chroot/` files
whose steps install it, so a `chroot/` change no longer bumps every package. On the server
(2 GB, official image): all ten packages build, and `check-system.sh` passes again (491,824
paths identical, scripts, clean purge).

**Backports answered** (`debs/check-backports.sh`, server, 2 GB): without a pin, plain apt cannot
add bluez next to backports' Hyprland (it would need trixie's older libelf1t64), so the first
kaizian-desktop update that adds such a Depends would break `kaizian-update`; `-t
trixie-backports` at install does not prevent that. With trixie-backports pinned at 500, the same
works, and every Kaizian package installs with plain apt, no `-t` (80 of 1,090 packages from
backports; a later dist-upgrade moves one). Recommendation in PACKAGES.md §6: kaizian-core ships
the pin and installers drop `-t`. Not shipped: it changes apt policy on every machine and the
image has no pin today, so it is the owner's decision (item 1 above).

## Round 4: the Backports Pin, the Dev Merge, Modes

- **Pin shipped** (`5e3f495`, owner's decision): kaizian-core installs
  `/etc/apt/preferences.d/kaizian-backports` (trixie-backports at 500, a conffile), checked with
  apt itself. `debs/check-system.sh` now installs as an installer will (kaizian-core first, then
  everything with plain apt, no `-t`), checks the pin and that purge removes it. PACKAGES.md §6
  records the decision and its cost. What chroot/ and 5A change: item 1 above.
- **Dev merged** (`0010a2a`): `files/kaizian-speedtest` lands at `/usr/lib/kaizian/speedtest` and
  `kaizian-geolocate` in the tree with its `/usr/bin` link, both in kaizian-desktop through the
  existing rules (no map change); build and check passed on the server. Neither file names
  `/usr/local` or an upstream host. Audit check 9 (2H): debs/ names no upstream host; the harvest
  still downloads the wallpapers from upstream's repository because `desktop_fetched` does
  (`chroot/desktop.sh`, already on check 9's 2H list); when 2H changes that, the packages follow
  at the next build with no change in debs/.
- **No group-writable files** (`a95c9b7`): the image's `cp -a` keeps the checkout's modes, so the
  server's checkout (umask 002) made `kaizian-geolocate` 0775 in the image, and the packages
  depended on the build host's umask. The harvest drops group and other write bits. The image
  still has the problem (item 8).
- **Tested on the server** (rootless, 2 GB, official `debian:trixie`, at `a95c9b7`): all ten
  packages build (0 group- or other-writable paths); `debs/check-system.sh`, installing with
  plain apt and no `-t`:

  ```
  ok    the packages install what the image installs (491824 paths: type, mode, content, link)
  ok    trixie-backports pinned at 500 (kaizian-core)
  ok    sudo rules parse / wheel group / umask 022 (login.defs)
  ok    masked NetworkManager-wait-online, hypridle, hyprpaper, hyprpolkitagent, mako, swayosd-server
  ok    enabled hyprchromad.service
  ok    purge leaves none of their files or links (the pin included)
  ```

## What's Left

- To rerun: `PODMAN=podman debs/build.sh system settings welcome`, put the keyring and 2E's
  xdg-terminal-exec packages into `out/debs`, then `PODMAN=podman debs/check-system.sh`.
- A VM install from packages, once the image installs them (I'd need a throwaway QEMU VM; the
  owner's VirtualBox VMs were not touched).
