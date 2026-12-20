# kaizian-install: Kaizian on an Existing Debian 13 (ROADMAP 7A, Alpha)

> **Alpha, on purpose.** Planned as 5A; moved to ROADMAP Phase 7 on 2026-12-11 with this
> partial implementation kept as alpha. `kaizian-install` and `kaizian-uninstall` stay alpha
> (`STAGE=alpha`, shown in every plan and written to the marker) whatever Kaizian's own release
> stage is, until Phase 7 is revisited. The ISO is the supported install.
>
> **Phase 7's goals** (ROADMAP): one `apt install kaizian` that adds Kaizian as a desktop
> session beside the existing ones, and nothing the user configured before is overridden. This
> script does not meet them: it takes the system over. See ROADMAP 7B.

`install-debian/kaizian-install` turns a plain Debian 13 (trixie, amd64) install into Kaizian.
It reads the machine first, prints what it found and what it will do, and only then changes
anything. `--dry-run` stops after the report and needs no root.

```
sudo install-debian/kaizian-install --dry-run
sudo install-debian/kaizian-install [--boot keep|limine] [--snapshots auto|off]
     [--source local|repo] [--channel stable|test|dev] [--user NAME]... [--replace-dm] [--yes]
```

It runs from a checkout of this repository (it sources `chroot/*.sh` and `lib/common.sh`).
Exit codes: 0 done (or dry run), 1 declined or failed, 3 refused, 4 stopped on a choice.

**Notation.** `<old>` is the upstream name that rename step 3 (2F) removes from paths; this
folder avoids the word, so the upstream-name ratchet in `tests/menu-settings-audit.sh` stays
at 0 here. The desktop tree's path comes from `debs/paths.env` (`KAIZIAN_TREE`), else from
the first `/usr/share/<name>` variable in `chroot/desktop.sh`, as the 3A packages read it.

## 1. Stages

| # | Stage | What runs | Changes the system |
|---|---|---|---|
| 0 | Detect | `detect_*` in the script | no |
| 1 | Decide | refusals, stops (a choice is needed), notes | no |
| 2 | Report | the table, the plan, the notes; `--dry-run` ends here | no |
| 3 | Confirm | `[y/N]` unless `--yes`; log to `/var/log/kaizian-install.log` from here | no |
| 4 | APT | `run_apt`: backports and missing components in `sources.list.d/kaizian-debian.sources`, beside the owner's sources; update; full-upgrade | yes |
| 5 | Snapshot before | Btrfs only: `snapper create-config /`, `system_snapper`, snapshot "Before kaizian-install" | yes |
| 6 | Hyprland, then repository | `look_art_tools`, `system_desktop_base` (Hyprland from backports), then `system_kaizian_repo` (key fingerprint against `debs/versions.env`, channel, `kaizian-hyprbars`, which depends on exactly that Hyprland) | yes |
| 7 | Desktop | `--source local`: the image's steps (section 3); `--source repo`: `apt install kaizian` | yes |
| 8 | Identity, services | `system_identity`, `system_services` | yes |
| 9 | Sign-in | the old display manager disabled (only with `--replace-dm`), `system_greetd`, `/etc/greetd/config.toml` | yes |
| 10 | Accounts | per account: groups, `/etc/skel` merged into the home, `desktop_user` | yes |
| 11 | Snapshot after | Btrfs only: the apt hook `80-kaizian-snapper`, snapshot "After kaizian-install" | yes |
| 12 | Check | `system_check` (reported, not fatal); `/etc/kaizian/image` with `base=debian-install` | yes |

A run that stops part way can be started again: `/etc/kaizian/install-debian` marks a machine
this script touched, so the second run reads Debian's own os-release (moved aside by
`system_identity`) and goes through every stage again. Every reused function is idempotent
(the live tests already run them twice).

## 1b. Uninstall: Back to the Debian System from Before

Only on systems this script converted; an ISO install has neither the command nor the menu row.

- **Record first.** Before stage 4 changes anything, `record_before` writes
  `/var/lib/kaizian-install/before/` (root only): the installed packages with versions and
  manual marks, the diversions, a tar of `/etc` with its file list, the file and folder lists of
  `/usr` and `/opt`, the groups, each set-up account's groups, and a tar of each account's
  settings (dot folders and files, without caches and app data such as browser profiles). A
  rerun keeps the first record.
- **`/usr/local/sbin/kaizian-uninstall`** (from `install-debian/kaizian-uninstall`), and a
  **System > Uninstall Kaizian** row in each converted account's menu extension (the
  extension file is found through `/etc/skel`, so its path follows the rename). The row opens
  the command in a terminal; it asks for sudo, shows what it will undo, and asks again. The
  app launcher has the same row (`/usr/local/share/applications/kaizian-uninstall.desktop`,
  `OnlyShowIn=Hyprland`), which the uninstall removes with Kaizian's other files.
- **What it undoes, in order:** Kaizian's apt hooks; packages: everything from before is held
  (marked manual for the run), everything new is marked auto, `apt-get autoremove --purge`
  removes what nothing from before needs, then the old marks come back; diversions
  (os-release, issue, xdg-terminal-exec); files in `/usr` and `/opt` that are new and owned by
  no package (never module indexes, caches, compiled Python, the MIME database: those are
  rebuilt); `/etc` file by file as it was (not passwd, shadow, group, gshadow); packages that
  were removed (the cloud kernel) come back; groups added to accounts and new groups; each
  account's settings as they were; Kaizian's caches, the Flathub remote if it was new; caches,
  `daemon-reload`, `update-grub`.
- **Nothing is deleted that someone made:** a file in `/etc` or a home that is new or changed
  since the record is moved to `/var/lib/kaizian-install/leftovers-<time>/` (the home ones are
  given back to the account), so Wi-Fi networks or app settings made while on Kaizian are kept.
- **What stays:** packages kaizian-install *upgraded* (full-upgrade, backports pulled in by
  Hyprland) stay at the newer version, listed in `upgraded-<time>`; the running kernel stays.

## 2. Detection, and What Each Finding Decides

| Finding | How | Decides |
|---|---|---|
| OS | `/etc/os-release`: `ID=debian`, `VERSION_ID=13`, `VERSION_CODENAME=trixie` | anything else is **refused** (Ubuntu, Debian 12, testing, sid) |
| Already Kaizian | `ID=kaizian` or `/etc/kaizian/image` without this script's marker | **refused**: alpha installs are reinstalled from a later ISO, never converted |
| Architecture | `dpkg --print-architecture` = amd64 and `uname -m` = x86_64 | **refused** otherwise (an i386 userland on a 64-bit kernel too) |
| Container | `systemd-detect-virt -c`, `/.dockerenv`, `/run/.containerenv` | **refused** (nothing in it boots); the dry run still reads the rest |
| Root | not root | **refused** unless `--dry-run` |
| Firmware | `/sys/firmware/efi`; Secure Boot from efivars or `mokutil` | Limine needs UEFI with Secure Boot off |
| Boot loader | `grub-efi-amd64`, `grub-pc`, `systemd-boot` installed | reported; `--boot keep` leaves it alone |
| Root filesystem | `findmnt /`: type, device, `subvol=` | snapshots only on Btrfs in a subvolume; otherwise off, with the reason |
| Separate /boot | `findmnt /boot` | note: on Btrfs a rollback leaves kernels on `/boot` as they are |
| ESP | the vfat one of `/boot/efi`, `/efi`, `/boot`; size from `lsblk`, free from `df` | Limine: under 1 GiB stops, under 3 GiB warns (few snapshot entries) |
| Encryption | a `crypt` device under the root (`lsblk -s`), so LUKS on LVM counts | automatic first sign-in only behind a disk password, and only for one account |
| Display manager | `display-manager.service` target; installed gdm3, sddm, lightdm, lxdm, slim, xdm, nodm, greetd, ly | another one **stops** the run until `--replace-dm` |
| Desktops | `/usr/share/{xsessions,wayland-sessions}`, `task-*-desktop` | note: they stay, but Kaizian's system-wide settings reach them (section 5) |
| Network | NetworkManager, systemd-networkd, ifupdown interfaces | notes: ifupdown interfaces stay outside the network panel; networkd would compete |
| SSH server | `ssh.service` enabled, `SSH_CONNECTION` | adds `ufw allow 22/tcp` after the firewall turns on |
| NVIDIA | PCI vendor 0x10de, class 0x03 | note: no proprietary driver in this version |
| Kernel | `uname -r` ends in `-cloud-amd64`, or `linux-image-cloud-amd64` installed | the cloud kernel has no display drivers: `system_kernel` installs the generic one, the cloud one is purged last |
| APT | `apt-get indextargets`: backports, the four components | what `run_apt` adds; read again after the first `apt-get update` |
| Room | `df /` against 12 GiB; memory against 2 GiB | under 12 GiB **stops** |
| Accounts | uid 1000–59999 with a home and a login shell; `--user`, else `SUDO_USER`, else the only one | none found **stops** until `--user` |
| Local pieces | `out/debs/kaizian-*.deb` | which copies are replaced by packages; what is missing |
| The functions | sources `chroot/*.sh` in a subshell and checks every name in `REUSED` | a missing one **refuses**: the script is out of step with 2D |

## 3. What Is Reused from 2D (`chroot/system.sh`, `desktop.sh`, `defaults.sh`, `look.sh`)

The order follows `chroot/image.sh`. "As is" means the function runs unchanged on a running
system.

| Function | Used | Notes |
|---|---|---|
| `system_no_initramfs`, `system_seal` | **no** | image-only; `system_seal` deletes machine-id, host keys and resolv.conf |
| `system_apt` | **no** | rewrites every source and resets the locale; `run_apt` adds instead (owner item 1) |
| `system_cmdline`, `system_boot_hooks`, `system_limine` | not yet | `--boot limine` (owner items 3, 4) |
| `system_firmware` | **no** | the machine already has its firmware; it also disables `qemu-guest-agent` (owner item 2) |
| `system_plymouth`, `system_cmdline` | with `--splash on` (the default) | Kaizian's splash under GRUB: `system_plymouth`, the desktop's kernel line (`BASE_CMDLINE`) and a hidden GRUB menu in `/etc/default/grub.d/kaizian.cfg`, `update-initramfs`, `look_check_initramfs`, `update-grub` |
| `system_initramfs_config` | not yet | only with Limine (`MODULES=most` is for snapshot boots) |
| `system_kernel` | cloud kernel only | Debian's generic kernel is usually installed already |
| `system_nvidia` | not yet | needs machine.sh's GPU section as a function (owner item 6) |
| `system_desktop_base`, `system_desktop_extras` | as is | |
| `system_kaizian_repo` | as is | |
| `desktop_packages`, `desktop_tree`, `desktop_wire`, `desktop_skills` | as is | |
| `desktop_settings_app`, `desktop_welcome_app` | only without packages | with `out/debs` they are replaced by the 3A packages |
| `desktop_system_config` | as is | then the SSH rule (owner item 5) |
| `desktop_fetched`, `desktop_extras`, `desktop_vendor`, `desktop_skel` | as is | the extras from Kaizian's repository (since 2026-12-14) |
| `desktop_system` | **no** | called step by step to swap two of them for packages (owner item 7) |
| `defaults_system` | as is | themes, plugins, `/etc/skel` |
| `look_art_tools` | as is | `system_identity` needs `kaizian-art` |
| `look_recommends` | **no** | it installs the Recommends of *everything* installed; on a Debian live install that is every language task's (Thunderbird, input methods, dictionaries). `recommends_of_new` does the same for the packages Kaizian added only (owner item: a parameter for the package set) |
| `desktop_resolved` | as is | restarts NetworkManager: the network drops for a moment |
| `system_greetd` (`look_greetd`) | as is | after the old display manager is disabled |
| `system_snapper` | after `snapper create-config /` | it writes the config by hand for a chroot; a running system needs the `.snapshots` subvolume first (owner item 3) |
| `system_identity`, `system_services` | as is | `system_services` needs snapper installed even on ext4; with `--boot keep`, `kaizian-art.service` is disabled after it (it draws Limine and Plymouth artwork that is not installed) |
| `system_check` | in a subshell, reported | its list names `cryptsetup`, which an unencrypted Debian may lack (owner item 8) |
| `desktop_user` | as is | with `USERNAME`, `FULL_NAME` (GECOS), `EMAIL` (git), `LOCALE` (`/etc/default/locale`) |

Duplicated in the script until `chroot/machine.sh` has functions (owner item 6): the greetd
`config.toml`, the apt snapshot hook, the account's groups, and the `/etc/kaizian/image` record.

### Functions that need a parameter or a split (for the owner)

1. **`system_apt`**: split into sources (replace, for the image) and an add-only mode (backports
   and missing components beside the owner's sources), and the default locale apart.
2. **`system_firmware`**: keep `qemu-guest-agent` as it was, or move the disable into the image only.
3. **`system_boot_hooks`**: split snapper and `apt-snapper` from the Limine hooks; take
   `ROOT_DEV` (not `/dev/mapper/$MAPPER`), `ROOT_SUBVOL` and `ESP` as parameters. Debian's
   installer names the root subvolume `@rootfs`, not `@`. `system_snapper` should create the
   config with `snapper create-config` when it runs on a live system.
4. **`system_cmdline`**: `rootfstype=btrfs` is hard-coded; take the root filesystem type.
5. **`desktop_system_config`**: the firewall shuts out SSH. Take an "allow SSH" switch (the live
   tests pass `KZ_SSH_FROM` for the same reason) instead of the script adding a rule after it.
6. **`chroot/machine.sh`**: sections 3 to 6 as functions (`machine_gpu`, `machine_account_groups`,
   `machine_greetd <user> <autologin>`, `machine_boot_limine`, `machine_snapshot_hook`), so this
   script and the ISO write the same files.
7. **`desktop_system`**: once 3A ships `kaizian-settings` and `kaizian-welcome`, drop
   `desktop_settings_app`/`desktop_welcome_app` from it, so all three ways in install the packages.
8. **`system_check`**: name `cryptsetup` only when the root is encrypted, or install it everywhere.
9. **`system_kaizian_repo`** only works after `system_desktop_base`: `kaizian-hyprbars` depends on
   the backports Hyprland, and a plain `apt-get install` does not take backports (the container
   run failed on `libxkbcommon0`). Say so in its comment, or install with `-t ${SUITE}-backports`.
10. **`limine-snapper-sync`** writes Settings' snapshot list (`/var/lib/kaizian/snapshots`) only
   after it finds a mounted ESP at `/boot` and a `ROOT_DEV`. With GRUB kept it exits first, so
   Settings > Storage shows no snapshots. Split the list from the boot menu.

## 4. Before and After 3A's Packages Are Published

**Now (`--source local`, the default):** stage 7 runs the image's copy steps from the checkout
and installs whatever `debs/build.sh` left in `out/debs` (today `kaizian-settings`,
`kaizian-welcome`) instead of their copies. Fonts, wallpapers, Brave Origin, LocalSend and the
vendor repositories are downloaded as the image build downloads them (pinned checksums).
Ghostty, the screensaver and the other extras come from Kaizian's repository, as in the image.

**After 3A (`--source repo`):** stage 7 is `apt install kaizian` from the channel, and the
machine-dependent steps stay: APT, repository, snapshots, sign-in, accounts. The checkout is
then needed only for the script itself, which can ship in `kaizian-core` (or as a small
`kaizian-install` package downloaded with the keyring). `--boot limine` installs
`kaizian-boot-limine`, `--snapshots auto` installs `kaizian-snapshots` (3A table), so their
maintainer scripts, not this script, own the hooks.

**The backports pin (3A, owner's note 2026-12-11):** `kaizian-core` will ship an APT pin of
500 for `trixie-backports`, and the installers drop `-t trixie-backports` once it lands. For
this script that means: `APT_TARGET="${SUITE}-backports"` in `recommends_of_new` and the
"Hyprland from backports first" stage go (the reused 2D functions drop theirs with the
installers). On an existing Debian system the pin has a wider effect than on the ISO: at 500,
backports ranks with trixie, so the next `apt upgrade` moves *every* installed package that
backports carries, the user's own desktop and apps included, not only Kaizian's. That runs
against Phase 7's second goal (nothing the user set is overridden). Options for the revisit:
pin only Kaizian's dependencies (Hyprland and its stack) by package name, or keep the pin in a
package the ISO installs and an install on Debian leaves out. Until then the alpha keeps
`-t`, and a dry run should say what the pin will upgrade once `kaizian-core` carries it.

## 5. Risks

| Risk | What happens | What the script does |
|---|---|---|
| **An existing desktop** | `desktop_wire` sets system-wide defaults: `/usr/share/applications/mimeapps.list`, `/etc/environment.d`, fontconfig, `systemctl --global mask` of mako, swayosd, hyprpolkitagent, hypridle, hyprpaper, foot-server. A Sway or GNOME session on the same machine gets them too; greetd starts only Kaizian | stops until `--replace-dm`; the old display manager stays installed, disabled (undo: `systemctl enable -f <dm>.service`) |
| **A small ESP** | Limine reads kernels from FAT: one copy per bootable snapshot. Debian's cloud images make about 127 MiB, its installer about 512 MiB–1 GiB; the ISO makes 3 GiB | `--boot keep` is the default; snapshots still work, rolled back with `snapper undochange` |
| **GRUB vs Limine** | Switching means moving the ESP to `/boot`, kernels onto it, removing GRUB packages, a new firmware entry. Secure Boot blocks Limine (unsigned). A failure leaves a machine that does not boot | not implemented in this version: `--boot limine` reports what it would need and stops |
| **No Btrfs** | No snapshots, no rollback of the install itself | says so; with Btrfs, a snapshot "Before kaizian-install" comes first |
| **Remote machine** | ufw denies incoming connections; `desktop_resolved` restarts NetworkManager | allows 22/tcp when an SSH server is enabled; note about the restart |
| **ifupdown networks** | NetworkManager leaves interfaces in `/etc/network/interfaces` alone | note; moving them is left to the owner |
| **NVIDIA** | Hyprland on nouveau is slow; DKMS modules need signing under Secure Boot | note; driver left out until `machine_gpu` exists |
| **Existing homes** | `/etc/skel` carries Kaizian's Hyprland, shell and app configs | merged: a file that differs is kept as `*.pre-kaizian-<time>`; the login shell is not changed (`kaizian default shell`) |
| **Privileges** | the `wheel` group gets passwordless sudo rules for menu actions | `wheel` only for accounts already in `sudo` |
| **OS identity** | Debian's own: `system_identity` only records Kaizian's version in `/etc/kaizian/version`; Kaizian is the desktop (`XDG_CURRENT_DESKTOP=Kaizian:Hyprland`) | as the ISO does since 2026-12-20; earlier runs diverted os-release, which `kaizian-core`'s postinst and the uninstall put back |
| **Downloads** | no `out/debs` or extras on the machine: pieces are missing | notes in the report |

## 6. Test Plan

Throwaway QEMU/KVM VMs on the build server, one at a time and never beside a running VirtualBox
guest (one hypervisor at a time on its AMD CPU), memory-capped (`-m 3072`), in
`/var/tmp/kz-5a/`, deleted afterwards. The VM reaches the server's apt cache through QEMU's
user network. `install-debian/vm-run.sh` (section 7) has the recipe.

| Row | Disk | Boot | Expected |
|---|---|---|---|
| A | ext4, unencrypted, small ESP (cloud image, `-cloud` kernel) | GRUB, `--boot keep` | snapshots off (ext4), generic kernel replaces the cloud one, no autologin, greetd, desktop starts |
| B | Btrfs in `@rootfs`, unencrypted | GRUB, `--boot keep` | snapshots on, before/after snapshots, apt pairs, no boot entries |
| C | Btrfs, 3 GiB ESP | `--boot limine` | stops (not implemented); later: Limine menu with snapshots |
| D | ext4, 127 MiB ESP | `--boot limine` | stops: ESP too small, BIOS or ext4 named |
| E | LUKS + ext4 (or Btrfs) | GRUB | encryption found, autologin for one account |
| F | Debian 13 with GNOME (gdm3) | GRUB | stops without `--replace-dm`; with it, gdm3 disabled, greetd at boot |
| R | Debian 12, Ubuntu, arm64, i386, a container, a Kaizian ISO install | — | refused, with the reason |

Every row: the dry run first (its report is the row's record), then the install, a reboot, and
checks: `systemctl is-active greetd`, `kaizian-version`, `snapper list` (B), `ufw status`
(SSH still reachable), `/etc/kaizian/image`, a headless Hyprland start as the account.

## 7. Files

- `kaizian-install`: the script.
- `kaizian-uninstall`: back to the system from before (section 1b); installed by the script.
- `vm-run.sh`: one throwaway VM from Debian's cloud image (row A), driven over SSH.
- `REPORT-5A.md`: what was run, and what is left.
