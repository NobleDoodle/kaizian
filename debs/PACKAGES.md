# Kaizian's Own Packages

Kaizian's own files are Debian packages in the signed repo, built from the image's own steps
(`chroot/desktop.sh`, `defaults.sh`, `look.sh`, `system.sh`, run by `debs/harvest.sh`), so
`kaizian-update` (`apt dist-upgrade`) delivers them and the install on Debian (`install-debian/`)
can use them. The image build installs them from the channel's repository and builds nothing
itself (section 5b); section 10 checks that the packages install exactly what
those steps make.

**Notation.** `$TREE` is the desktop tree, `/usr/share/kaizian` since rename step 3 (the first
variable in `chroot/desktop.sh`; the build reads it there). `<old>` and `$OLD` stand for the
upstream name the compatibility shim keeps (read from `compat/commands.list`); debs/ never
spells it, so the upstream-name ratchet in `tests/menu-settings-audit.sh` stays put.

---

## 1. How They Are Built: the Image's Own Steps, Harvested

The packages do not copy the image's logic. `debs/build.sh system` runs, in its throwaway,
memory-capped Debian 13 container:

1. **`debs/harvest.sh`** installs the tools the steps call, records every path of the
   container, then runs the image's own functions from `chroot/*.sh` in `image.sh`'s order
   (`system_boot_hooks`, `system_limine`, `desktop_tree`, `desktop_wire`, `desktop_skills`,
   `desktop_system_config`, `desktop_fetched`, `desktop_skel`, `defaults_system`,
   `system_snapper`, and a few lines of steps that need a real machine) and records again.
2. **`debs/harvest.py`** sorts every new path that no Debian package owns into a package by
   **`debs/packages.map`** (first matching glob wins). It fails the build on a path no rule
   takes, and on any change to an existing file that the map does not list as an `edit:`
   (the package's postinst makes it) or a `divert:` (the package ships the image's version and
   diverts the other aside). Links that `systemctl enable/mask` made become `units.list`,
   turned into the packages' maintainer scripts.
3. **Nothing in `/usr/local`:** the image's steps put Kaizian's commands in `/usr/bin`,
   `/usr/sbin` and `/usr/lib/kaizian`, and the build fails on any packaged `/usr/local` path.
   (`debs/relocated.list` could move one and rewrite the references to it; it is empty.)
4. Each recipe (`debs/recipes/kaizian-*/debian`, shared rules in `recipes/harvested.mk`) takes
   its staging root as is: the image's modes, nothing stripped or compressed, `/etc` files as
   conffiles.

Versions follow `KAIZIAN_UPSTREAM+git<YYYYMMDDhhmmss>.<sha>-1kaizian<rev>~deb13` (the commit's time in UTC, so two builds of one day stay in order), where the commit is the
last one touching that package's sources: its own folders, the `chroot/` files whose steps
install it, and the harvest itself (`SYSTEM_SRC` in build.sh). So a desktop fix does not make
every machine download the themes or icon sets again. A wallpaper package is stamped from its
wallpapers alone (the theme's `themes/<theme>/backgrounds`, or the release pin `BG_VER`/`BG_SHA`)
and its recipe, not from the harvest's sources. Should a list miss a source, a changed
package would keep its version; `debs/promote.sh` then fails (reprepro refuses a file of the
same name with other checksums), so the list shows its gap at promotion, not on machines. `Kaizian-Git-Commit` is that same
commit, not the one the build ran from, so rebuilding an unchanged package gives the same
file, which the archive already holds. When the packaging changes files without a source change,
`KAIZIAN_APPS_REV` in `versions.env` goes up. Provenance fields, `SHA256SUMS` and `ABI.env` are
as for every other package, so `debs/promote.sh` moves one build through the channels.

**Provenance of the others** (`debs/lib.sh`). No package records the branch it was built on.
`kaizian-hyprbars`, `kaizian-quickshell` and the keyring record the last change to the
`versions.env` lines their version is made of (`<NAME>_UPSTREAM`, `_DATE`, `_COMMIT`, `_REV`);
`build.sh` refuses one whose recipe (patches included) or other pins changed after them, with
the `_REV` to raise. An extras package records the last change to its pin in
`extras/build.sh`, its line in `extras.list` or, for the LocalSend controller (built from this
checkout), its sources, whose last change is also in its version
(`<version>+kaizian.git<time>.<commit>`). `tests/debs-stamps.sh` checks these rules.

**Retiring a package.** A package in none of `own.list`, `extras.list` and the pinned ones
leaves dev and test at their next promotion; stable keeps it, with a warning, until
`promote.sh test stable --retire` (`publish.sh --retire`). `tests/promote-retire.sh` walks it.

**Faster rebuilds.** A full `build.sh system` takes about 11 minutes on the build server (the
image's steps, then packing every package). Measured there (rootless podman): `build.sh settings welcome system` 612 s, `check-apps.sh` 23 s,
`check-system.sh` 201 s, about 14 minutes in all. `build.sh system` keeps it in `out/harvest/` (`KAIZIAN_HARVEST_OUT`) with `KEY`, a
hash of every source it reads (`HARVEST_INPUTS` in build.sh: the tree, `chroot/`, `files/`,
the harvest scripts, the map, `versions.env`...). For a change to the recipes alone (a control
field, a maintainer script, kaizian-core's pin):

```
KAIZIAN_REUSE_HARVEST=1 KAIZIAN_SYSTEM_ONLY="kaizian-core" debs/build.sh system
```

packs from the kept harvest in seconds (25 s for kaizian-core, byte-identical to the full
build's), and only the named packages (the others in `out/debs` stay; the
manifest covers them all). It is refused when `KEY` does not match the sources now or they have
uncommitted changes, so a package is never packed from a stale harvest; the pin check runs
either way (`harvest.sh --check-pin`). Kaizian-desktop's generated Depends come from the
harvest too, so after a change in `packages/` (a harvest input) the full build runs anyway.

What the harvest leaves out stays an image step (section 7).

## 2. The Split

Sizes from the first build (`.deb`, xz).

| Package | Size | Holds | Depends |
|---|---|---|---|
| `kaizian-core` | 90 KB | `kaizian-update`, `-channel`, `-version`, `-last-update`, `-debug` (now `/usr/bin`); the package layer (`/usr/share/kaizian/pkg`), menu guards, browser wrapper and its apt hook, apt periodic settings, the pin for Hyprland's stack from backports (§6), `hw-report.sh`, the logo | `kaizian-archive-keyring`, apt, gpg, python3 |
| `kaizian-desktop` | 8.6 MB | the tree (`$TREE`, minus themes), its commands linked into `/usr/bin` with the shim's old names as links (and `/usr/share/<old>`, `~/.config/<old>` in `/etc/skel`), fonts, uwsm environment, polkit, sudo rules, user units, PAM lock service, browser policies, SSH settings, Brave's repository and policies, the boot splash theme and art tools, greetd's unit, `/etc/skel` | the desktop package set (generated from `packages/kaizian-desktop.list`), `kaizian-core`, `-settings`, `-welcome`, `-themes`, `xdg-terminal-exec (>= 0.14.4)` |
| `kaizian-settings`, `kaizian-welcome` | 270 KB, 33 KB | the two apps | `quickshell`, Qt Quick modules |
| `kaizian-themes` | about 17 MB | `$TREE/themes`, without the wallpapers | every `kaizian-wallpapers-<theme>` |
| `kaizian-wallpapers-<theme>` | 44 KB to 49 MB | one theme's wallpapers: one package per theme (25, named in `own.list`), since GitHub, which serves the archive, refuses files over 100 MB and a whole-set package was 162 MB; a changed theme then downloads only its own | none |
| `kaizian-icon-themes` | 71 MB | Theme Sync's GTK 3 theme and icon sets: adw-gtk3, Reversal (every color), WhiteSur | none |
| `kaizian-plugins` | 13 MB | the default plugins in `/etc/skel`, Theme Sync's engine (`kaizian-theme-sync`) and user service, `kaizian-runner` | `kaizian-desktop`, `kaizian-icon-themes`, Theme Sync's Python packages |
| `kaizian-snapshots` | 6 KB | Snapper's root config, `apt-snapper`, snapshot and factory restore | `snapper`, `btrfs-progs` |
| `kaizian-boot-limine` | 126 KB | Limine's EFI binary (pinned: `LIMINE_*` in versions.env), the kernel and initramfs hooks, `limine-snapper-sync`, the menu's look, `/etc/default/kaizian-limine` | `kaizian-core` |
| `kaizian` | 2 KB | metapackage | core, desktop, plugins, themes; recommends snapshots, boot-limine |

`packages.map` is the file-by-file answer to "which file goes where"; `image.list`, written
next to the `.deb`s by every build, lists each packaged path with its package, mode and checksum.

## 3. Maintainer Scripts

Each step quotes the image function it mirrors (`recipes/kaizian-*/debian/*.in`). All are
idempotent. Units, the firewall, the login manager and the splash are set on first install
only (`$2` empty), so an upgrade keeps what the owner changed since.

| Package | Script | Does (image function) |
|---|---|---|
| core | postinst | `kaizian-browser-wrap --all` (desktop_wire) |
| desktop | preinst / postrm purge | diverts `/etc/skel/.bashrc` (bash's) for the image's (desktop_skel) |
| desktop | postinst | `wheel` group and `visudo -cq` (desktop_wire); `awk` → gawk (desktop_packages); umask 022 in `login.defs` and `pam_umask` (defaults_system); the tree's `ssh-command-path.sh` (desktop_system_config) |
| desktop | postinst, first install | foot-server off (desktop_wire); ufw rules, service list, NetworkManager-wait-online masked (desktop_system_config); `kaizian-art.service` (system_services); greetd enabled, graphical target (look_greetd, system_greetd); splash drawn and set at scale 1 (look_plymouth); the five `--global` masks (desktop_wire, from units.list) |
| desktop | postrm purge | units back; the artwork `kaizian-art-sync` drew |
| desktop | triggers | `update-initramfs` (the splash is in the initramfs) |
| plugins | postinst, first install / postrm purge | `kaizian-theme-sync.service` on for every account (defaults_chroma_deps) / off |
| snapshots | postinst | `SNAPPER_CONFIGS="root"`, Debian's apt snapshot hook off (system_snapper); on first install snapper-cleanup on, timeline off (system_services) |
| boot-limine | none | the hooks act at the next kernel or initramfs change |

Edits to other packages' conffiles (`login.defs`, `common-session*`, `pam_env.conf`,
`/etc/default/snapper`) are what the image does today; Debian prefers drop-ins
(pam-auth-update profiles and the like), a later cleanup.

## 4. Conffiles

Everything under `/etc` (debhelper compat 13): apt hooks, sudo rules, profile and environment
files, xkb, fastfetch, PAM lock service, browser policies, SSH, `/etc/skel` (only seeds new
accounts), the units in `/etc/systemd/system`, Limine's look and defaults, Snapper's config.
`kaizian-update` runs apt with `--force-confold`, so an owner's edit stays and the new version
lands as `.dpkg-dist`.

## 5. Alpha Installs: Not Migrated *(Decided)*

Alpha (0.1.x) installs are reinstalled from a later ISO; they are not moved onto packages.
The packages have no migration code: no `preinst` that clears copied folders, no removal of
`/usr/local` copies, no checksum lists for `/etc` files. Installing a package over an alpha
copy is unsupported.

## 5b. The Image Installs the Packages From the Channel

The image build installs every package in `debs/own.list`, and `kaizian-hyprbars`, from the
repository of the channel it is built for (`KAIZIAN_CHANNEL`: dev, test or stable), each at the
version that channel holds (`chroot/system.sh` `system_kaizian_boot` and `system_kaizian_packages`).
Nothing of Kaizian's is built or copied by the ISO build: publish to the channel first, then
build the ISO for it. `kaizian-desktop`'s Depends bring the desktop's Debian package set and
every Debian package the image's own steps installed (`step-depends`, written by the harvest);
the maintainer scripts do what those steps did. Beside the packages the image adds only what
vendors provide (`defaults_image`: Yaru's icons, Brave Origin and its first run, dictation;
`desktop_vendor`: mise, Mozilla, LocalSend). `/etc/kaizian/image` records each installed
package's version. Installing from the ISO copies that image to disk, offline.

## 6. Depends

- **The desktop package set:** `harvest.sh` turns `packages/kaizian-desktop.list` into
  kaizian-desktop's `Depends`, with `>= <backports version>` where the image takes backports
  (Hyprland, Quickshell, uwsm...), so apt cannot settle for trixie's. A
  name no archive has is left out and logged, as `install_available` skips it.
- **Backports: kaizian-core pins Hyprland's stack by source package** *(decided, revised)*, at
  500 from trixie-backports, in `/etc/apt/preferences.d/kaizian-backports` (a conffile;
  `debs/recipes/kaizian-core/debian/kaizian-backports`). Every other package stays on trixie,
  so on an existing Debian (`install-debian/`) nothing else moves to backports.
  - *Why a pin* (`debs/check-backports.sh`): with Hyprland's stack from backports, plain apt
    cannot add a package whose trixie version needs older libraries (bluez needs trixie's
    libelf1t64; apt will not downgrade backports' 0.196), so the first kaizian-desktop update
    adding such a Depends would break `kaizian-update`; `-t trixie-backports` at install does not
    prevent it.
  - *Why by source*: binaries built from one source go together (bluez needs libdw1t64, which
    must match backports' libelf1t64: both `src:elfutils`).
  - *The list is derived, not typed*: `debs/backports-stack.sh` installs the names
    `packages/kaizian-desktop.list` takes from backports (Hyprland, Quickshell, uwsm, ...;
    kaizian-hyprbars needs Hyprland and its libraries) with `-t`, as the image does, and writes
    the source of every package that came from backports: 29 sources today. Rerun it when that
    list or backports change; `--check` fails if the file differs.
  - *Two guards*: `debs/harvest.sh` fails the build when kaizian-desktop depends on a backports
    version whose source the pin lacks; `debs/check-system.sh` fails when anything installed from
    backports is not covered, or when backports as a whole is raised.
- **Installing:** kaizian-core first (it brings the pin; its own Depends are trixie's), then
  `apt-get install kaizian` with plain apt, no `-t`. `debs/check-system.sh` installs this way.
- **Outside Debian:** `kaizian-archive-keyring` (build.sh keyring), `xdg-terminal-exec` 0.14.4
  (an extras package, pack-extras), and `yaru-theme-icon >= 26.10` for Theme Sync (Ubuntu's; Debian's is older).
  Yaru is a `Recommends` until Kaizian's repository carries it (section 9).
- **Between Kaizian's packages:** unversioned for now; `>=` the version that introduced what is
  used, once two releases exist.

## 7. Image Steps the Packages Leave Out

Not harvested, because they need a real machine, a vendor's binary, or the network at install:
the Debian package set itself (kaizian-desktop's Depends), kernel, firmware, NVIDIA, initramfs
settings, Plymouth's packages, Kaizian's version and image markers (`/etc/kaizian/version`,
`/etc/kaizian/image`; the OS identity stays Debian's, and `kaizian-core`'s postinst undoes the
os-release diversion earlier images made), the Kaizian apt source and channel, vendor repositories other than Brave's
(mise, Mozilla, Flathub), LocalSend's vendor `.deb`, the extras packages, dictation (Voxtype
and its model), Brave Origin itself and its first-run profile with Dark Reader,
systemd-resolved, `look_recommends`. Per machine (`chroot/machine.sh`): greetd's `config.toml`,
the ESP and UEFI entry, the apt snapshot hook (`80-kaizian-snapper`, written last), the first
snapshot, per-user setup.

## 8. What Each Package Needs Before It Can Be Final

Rename steps 3 and 4 have landed (dev `126507a`, `f29f66f`, `5dac118`): the packages build from
the renamed tree with no change in debs/ but one map rule for the shim's old folder name, and
install identically to the image (section 10). What is left:

| Package | Still needed |
|---|---|
| kaizian-core, -settings, -welcome, -themes, -snapshots, -boot-limine | nothing: the sources name `/usr`, not `/usr/local` |
| kaizian-desktop | nothing. The shim (old command names, `/usr/share/<old>`, `~/.config/<old>` in `/etc/skel`, the old path variable) ships in it, as the image installs it; moving it to its own package would take one map section |
| kaizian-plugins | nothing: the plugins install into `$TREE/plugins`, which the shell reads beside `~/.config/kaizian/plugins` (the user's copy wins), so `kaizian-update` updates them for every account |

## 9. For the Owner (Outside debs/)

- **`yaru-theme-icon` 26.10** in Kaizian's repository (an `all` package from Ubuntu), or Theme
  Sync without the Yaru colors Debian lacks.

## 10. Checks

- `debs/check-apps.sh`: Settings and Welcome against `desktop_settings_app`/`desktop_welcome_app`.
- `debs/check-system.sh`: installs every package in a clean Debian 13 container (the whole
  desktop set comes in through Depends), compares every packaged path with the image's
  (`image.list`: type, mode, checksum, link target), checks the maintainer scripts' effects,
  records the packages as the image does (section 5b) and upgrades from those records, then
  purges and checks nothing is left.
