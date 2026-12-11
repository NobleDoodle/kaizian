# Lane 3A Report: Kaizian's Own Packages (Build Setup and First Recipes)

Branch `lane/3a-packages`, based on `0d3dd84`. Only `debs/` and this file changed; no frozen
folder was touched. `tests/menu-settings-audit.sh` passes (the debs/ upstream-name count stays
at its baseline of 1).

## What Was Built

- **`debs/PACKAGES.md`:** the plan. It covers the package split, a file-by-file map from
  `chroot/*.sh`, maintainer scripts (what `desktop_wire` does and how each step stays
  idempotent), conffiles, Depends, how alpha installs move onto packages, what waits for 2F,
  and the order of work.
- **Recipes:** `debs/recipes/kaizian-settings/debian`, `debs/recipes/kaizian-welcome/debian`
  (debhelper 13, arch all). They install what `desktop_settings_app` and `desktop_welcome_app`
  install. A `preinst` removes the unowned copy an alpha install carries.
- **`debs/build.sh settings welcome`:** new targets, built only when named. They use the same
  container, provenance fields (`XB-Kaizian-Git-Commit`, `XB-Kaizian-Build-Branch`) and
  `manifest.sh`. The version is `KAIZIAN_UPSTREAM+git<date>.<sha>-1kaizian<rev>~deb13`, from
  the last commit that touched the app or its recipe. Pins are in `debs/versions.env`.
- **`debs/paths.env`:** the install paths, kept as variables until rename step 3. The desktop
  tree path is read from `chroot/desktop.sh`, so the packages follow whatever the image uses.
- **`PODMAN` override in `debs/build.sh`:** `PODMAN=podman` builds rootless with the same
  memory caps. The server has no passwordless sudo, so this is how I built there. The default
  is still `sudo podman`.
- **`debs/check-apps.sh`:** the check described below; it can be run again.

## Commits

`64a9b90` recipes and build targets · `7d083b1` check-apps.sh · `f97b9d7` PODMAN override ·
`59df71d`, `cc7039e` check fixes · `c154e17` plan · `8e434fa` plan wording for the ratchet.

## How It Was Tested

On the build server, in `/var/tmp/kz-3a/` (a clone of a bundle of this branch at `cc7039e`).
I waited until the ISO build had finished and you had said the server was free.

1. `PODMAN=podman debs/build.sh settings welcome` (rootless, 2 GB cap) built:
   - `kaizian-settings_0.1.1~alpha+git20261211.64a9b90-1kaizian1~deb13_all.deb`
     (sha256 `9bfe5eb6…2c7e797`)
   - `kaizian-welcome_0.1.1~alpha+git20261211.64a9b90-1kaizian1~deb13_all.deb`
     (sha256 `1be81b1a…23292c7a`)
2. `PODMAN=podman debs/check-apps.sh` ran in clean Debian 13 containers, capped at 2 GB, with
   all checks passing:
   - `ok` the packages install what desktop.sh installs (159 paths: type, mode, owner, where
     links lead)
   - `ok` every path is owned by a package
   - `ok` an alpha install (desktop.sh copy plus a stale file) moves onto the packages, and the
     stale files are gone
   - `ok` removal (purge) leaves nothing, both fresh and after an alpha install
   - Depends resolve with trixie-backports enabled, with Hyprland and Quickshell taken from
     backports first, as the image does.
3. Not tested: starting the apps from the packages. That needs the desktop tree and a session,
   which means the VM.

## Findings for the Owner (Outside My Folders)

- **The image installs group-writable files.** `desktop_tree`, `desktop_settings_app` and
  `desktop_welcome_app` use `cp -a` and `chmod a+rX`, so they keep the checkout's modes. The
  server's checkout has 141 group-writable files under `apps/` and `base/` (umask 002). An ISO
  built there probably ships them group-writable under `/usr/share`. They are root-owned with
  group root, so the risk is low, but it's wrong. The fix in `chroot/desktop.sh` is
  `chmod -R go-w` after each copy. It needs the frozen `chroot/` folder. The packages already
  install 0755/0644.
- **Settings and Welcome are separate packages,** where the ROADMAP 3A table puts them inside
  `kaizian-desktop`. `kaizian-desktop` will depend on both. The ROADMAP table needs one line
  changed if you agree.
- **Open: how alpha installs get the first package.** `apt dist-upgrade` installs no new
  package, and alpha installs own nothing that could pull in `kaizian`. 2E's packages have the
  same problem. The options are in PACKAGES.md section 5; this is a decision for you.
- **The image keeps copying for now.** Switching `desktop_settings_app` and
  `desktop_welcome_app` to `apt-get install` of these packages is a `chroot/` change, for
  after the freeze. Until then the packages are built only when named and are not published.

## What's Left (Plan Section 8)

`kaizian-core` next, after rename step 2 merges (its package commands are now `kaizian-pkg-*`).
Then `kaizian-themes`, and `kaizian-desktop` after step 3. `kaizian-plugins` needs the
system-wide plugin folder. The boot and snapshot packages come with 2E's Limine package.
`check-apps.sh` should grow into a check per package. A VM test of an alpha install updated
onto packages needs the VM; it is not needed yet.

## Merging

No conflicts expected with rename step 2 (`543fac4`): the recipes name no upstream-named
command. They take `apps/` as it is at build time, so after the merge the packages carry the
renamed apps. The `Commons`/`Ui` links follow `KAIZIAN_TREE` from `chroot/desktop.sh`. Nothing
was pushed or published.
