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

1. **Backports: decided and revised, kaizian-core pins Hyprland's stack by source package**
   (round 5; the file is `debs/recipes/kaizian-core/debian/kaizian-backports`, written by
   `debs/backports-stack.sh`). For all three ways in to match:
   - **chroot/ (the image):** until the image installs kaizian-core, copy that file to
     `/etc/apt/preferences.d/kaizian-backports` in `system_apt`, before the first backports
     install. With it, plain installs get the stack from backports and everything else from
     trixie. Measured in the 2026-12-11 image (its dpkg status): 116 packages from backports,
     34 sources. Outside the pin's stack they are (a) deliberate hardware choices:
     nvidia-graphics-drivers (NVIDIA 550 exists only in backports), firmware-nonfree, fwupd,
     alsa-ucm-conf; and (b) incidental: samba's libraries, liblouis, ocl-icd and passt, pulled in
     only because they install inside a `-t` transaction (`look_recommends`). (Earlier I named
     kitty, foot, NetworkManager and PipeWire's tools: wrong, backports has no newer version of
     them.) **Decided (2026-12-12): the desktop steps become plain installs, the hardware steps
     keep `-t`.** The image's desktop then matches a machine installed from packages; hardware
     packages, once installed from backports, keep updating from there without a pin. The
     changes, at `a5d0c3e`'s line numbers:
     - `chroot/system.sh` `system_apt`: install
       `debs/recipes/kaizian-core/debian/kaizian-backports` as
       `/etc/apt/preferences.d/kaizian-backports`, before the first install.
     - Plain from now on (drop `-t` / `APT_TARGET`): `system.sh:188` (`system_desktop_base`),
       `desktop.sh:54` (`desktop_packages`, its backports set), `look.sh:94,96`
       (`look_recommends`), `system.sh:255,257` (the desktop extras: the comment above them says
       they needed backports because Hyprland pulls newer Mesa and xkbcommon; the pin covers both,
       `src:mesa`, `src:libxkbcommon`).
     - Keep `-t`: `system.sh:164` (backports kernel, opt-in), `system.sh:174` (NVIDIA 550),
       `system.sh:241` (fwupd; xdg-desktop-portal-gtk can go plain), `system.sh:246`: split it,
       `-t` for `alsa-ucm-conf alsa-topology-conf firmware-intel-graphics firmware-intel-misc`,
       plain for `librsvg2-common adwaita-icon-theme-legacy`.
     - Then one VM install, comparing the package list with today's (expected: samba's
       libraries, liblouis, ocl-icd and passt move to trixie, nothing else).
     Once the image installs the packages, the pin file comes with kaizian-core and the
     `system_apt` lines go.
   - **5A's installer:** add the Kaizian source and keyring, install `kaizian-core` first (its
     Depends are trixie's; it brings the pin), then `apt-get install kaizian` with plain apt, no
     `-t`. On an existing Debian only the stack's 29 source packages move to backports. That is
     what `debs/check-system.sh` does.
   - **5C (ISO from the repo):** the same as 5A.
   - **When the list may need a rerun of `debs/backports-stack.sh`:** a new backports name in
     `packages/kaizian-desktop.list`, or backports adding a dependency to the stack. The build
     fails if a backports Depends is not covered, `check-system.sh` if anything installed from
     backports is not, and `backports-stack.sh --check` if the file is out of date.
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
6. **kaizian-themes is still 239 MB**, almost all of it wallpapers: about 146 MB from Kaizian's
   own verdant, scotch and joyful (`themes/`), about 83 MB from kaizian-wallpapers (round 7).
   The icon sets are their own package (71 MB, round 3). Resizing or recompressing the three
   own themes' pictures is the next step if downloads matter.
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

## Round 5: the Pin by Name

Owner's revision (from 5A): a blanket 500 pin would move every installed package backports
carries on an existing Debian. Now (`3446414`):

- **`debs/backports-stack.sh`** derives the stack: it installs the names
  `packages/kaizian-desktop.list` takes from backports with `-t`, as the image does (Hyprland's
  libraries cover kaizian-hyprbars), and writes the source package of everything that came from
  backports into kaizian-core's pin: 29 sources (`src:hyprland`, `src:quickshell`,
  `src:elfutils`, `src:mesa`, `src:pipewire`...), at 500. By source, because binaries built from
  one source go together (libdw1t64 and libelf1t64 are both elfutils; that was the bluez clash).
  The pin file is the one place the list lives.
- **Guards:** `debs/harvest.sh` fails the build when kaizian-desktop depends on a backports
  version whose source the pin lacks; `debs/check-system.sh` fails when anything installed from
  backports is not covered, or when backports as a whole is raised;
  `debs/backports-stack.sh --check` fails when the file is out of date.
- **Results on the server** (2 GB, official image, `3446414`): the build passed its new guard;
  `debs/check-backports.sh`:

  ```
  nopin:   plain apt installs bluez next to backports' Hyprland: NO (libelf1t64 0.192 vs 0.196)
  pin:     plain apt installs bluez next to backports' Hyprland: yes (libdw1t64 0.196 from backports)
  pinfull: plain apt installs every package (no -t): yes
  pinfull: packages from backports: 57 of 1093 (80 with the blanket pin)
  pinfull: the pin covers every package installed from backports
  pinfull: a plain dist-upgrade afterwards would move 1 package
  ```

  `debs/check-system.sh` (kaizian-core first, then everything with plain apt):

  ```
  ok    the packages install what the image installs (491824 paths: type, mode, content, link)
  ok    the pin covers all 57 packages installed from backports (kaizian-core)
  ok    trixie-backports as a whole keeps its default priority
  ok    sudo rules parse / wheel group / umask 022 / the 6 masks / hyprchromad.service
  ok    purge leaves none of their files or links
  ```

  `debs/backports-stack.sh --check`: the pin covers the stack (29 source packages).

## Round 6: Reusing the Harvest

`e53d899`: `debs/build.sh system` keeps its harvest in `out/harvest/` with `KEY`, a hash of every
source the harvest reads. `KAIZIAN_REUSE_HARVEST=1` packs from it instead of running the image's
steps again, and `KAIZIAN_SYSTEM_ONLY="kaizian-core ..."` packs only the named packages. Reuse is
refused when `KEY` does not match the sources (or they have uncommitted changes), so nothing is
packed from a stale harvest; recipes are not among the inputs, so a recipe-only change (a pin, a
maintainer script, a control field) reuses. The pin check runs either way
(`harvest.sh --check-pin`). PACKAGES.md §1 has the command.

On the server (2 GB, official image): the full build took 646 s (about 11 minutes: my earlier
"about an hour" was the build plus the checks); the reuse build of kaizian-core took **25 s**
and gave a byte-identical package (sha256 `c3c7e3fc9b2cc92b...` both times). Refusals tested with
a stub podman: no kept harvest, a stale key, uncommitted sources, an unknown package name.
`debs/check-system.sh` on the result passed as before (491,824 paths identical, the pin covers all
57 packages from backports, backports as a whole at its default priority, scripts, clean purge).

## Round 7: the Wallpaper and App Forks (dev `09bb3ec`)

Merged dev (fast-forward). The wallpapers now come from `NobleDoodle/kaizian-wallpapers`
(`BG_VER` 2026.12.11), so the harvest's fetch no longer touches upstream's repository; one map
change: their license is at `/usr/share/doc/kaizian-wallpapers` (`86bc98b`). On the server
(2 GB, official image): full build 560 s; check-system and check-apps pass as before (491,824
paths identical, the pin covers all 57 backports packages, clean purge; Settings and Welcome 159
paths).

**kaizian-themes did not shrink** (238,955,700 bytes, 314 paths, as before): `clean-themes.sh`
already removed the branded wallpapers right after the download, so the package never had them;
the fork removes them at the source, and the same 74 fetched wallpapers remain. The 229 MB of
themes is 144 wallpapers: 70 from Kaizian's own themes in the repo (`themes/`: verdant 73 MB,
scotch 43 MB, joyful 28 MB; about 146 MB) and 74 from kaizian-wallpapers (about 83 MB). The
lever for a smaller package is Kaizian's own three themes (resized or recompressed pictures),
not the fork.

## Round 8: Wallpapers at q80, 5K Cap

Owner's task, then decision: q80 at a 5120 cap. Measured first: the ~42 dB rule saves only about
5% (the stills are already lossy at 42-47 dB; re-encoding them, or the fork's JPEGs, toward
42 dB against their own decode comes out as large or larger), while q80 shows no difference at
100%, or side by side at 2x, on detailed photographs.

- **kaizian-wallpapers** (`~/Work/kaizian-forks/kaizian-wallpapers`, `main`, not pushed or
  tagged): `deb52cf` makes `prepare` encode at q80 with sharp YUV after a linear-light Lanczos3
  downscale to 5120, re-encode within the cap on request keeping only smaller results, and skip
  the protected gradient stills; `check` enforces 5120; AGENTS.md and README describe it.
  `cf9834c` re-encodes: 63 stills, ten JPEGs now WebP (kanagawa/1 and nord/1 stay JPEG, WebP not
  being smaller), seven protected stills untouched. 77.6 MB -> 61.3 MB; `check`: 74 pass.
- **themes/** (`56b3fde`): the 68 wallpapers re-encoded with the same `prepare`, all smaller:
  joyful 28.2 -> 16.6 MB, scotch 42.2 -> 28.0, verdant 76.0 -> 51.5, kaizian 1.6 -> 0.6;
  148.0 -> 96.8 MB. The fork's `check` passes on them; scotch's CREDITS named its files `.jpg`.
- **Nothing in Kaizian names a wallpaper file**; every background lister accepts `.webp`.
- **kaizian-themes estimate:** about 171 MB, from 239 MB (wallpapers 225.6 -> 158.1 MB). The
  server build and check were skipped (owner's call); the package is measured at the next build.
- **Tagged and pinned** (at the user's request): the fork's `main` and tag `v2026.12.12`
  (`cf9834c`) pushed to GitHub; `chroot/desktop.sh` pins `BG_VER=2026.12.12` and GitHub's
  tarball checksum (`b2491c72...`, the same on two downloads; 74 stills, 59 MB). `image/cache-prime.sh`
  reads both from there. The next image or package build fetches the new set.
- **The theme previews stay PNG** (decided): 27 files, about 12 MB.

## What's Left

- To rerun: `PODMAN=podman debs/build.sh system settings welcome`, put the keyring and 2E's
  xdg-terminal-exec packages into `out/debs`, then `PODMAN=podman debs/check-system.sh`.
- A VM install from packages, once the image installs them (I'd need a throwaway QEMU VM; the
  owner's VirtualBox VMs were not touched).
