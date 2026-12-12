# Lane 5A Report: Install on an Existing Debian 13

> **Moved to ROADMAP Phase 7 (7A) on 2026-12-11**, kept as alpha until it is revisited; see
> the note at the top of `DESIGN.md`. This report is the record of the 5A lane as it ran.

Branch `lane/5a-install-debian`, based on `80fbf40`, with `dev` merged in twice: `e3f04c9`
(`cfef7f9` Hyprland start, `2cc19ae` extras from backports) and `8235338` (rename steps 3 and 4:
`126507a`, `f29f66f`, `5dac118`). Only `install-debian/` changed; no frozen folder was touched.
`tests/menu-settings-audit.sh` passes (this folder has no upstream or Arch words, so its counts
are 0). `shellcheck -S warning` is clean on the three scripts.

**State:** done for GRUB installs on ext4. `kaizian-install` turned a real laptop with Debian 13
(GNOME, gdm3, LUKS, encrypted swap) into Kaizian; `kaizian-uninstall` turned it back into that
Debian GNOME system, and a reinstall after the rename merge works and boots. Not done: Limine
(stops with its reasons), Btrfs and snapshots (row B), a clean rerun of row A.

## What Was Built

- `DESIGN.md`: stages, detection and what each finding decides, the uninstall (§1b), the 2D
  functions reused and the ones not reused with reasons, ten owner items, the move to 3A's
  packages, risks, the test matrix.
- `kaizian-install`: detection first; refuses anything not Debian 13 amd64 (and containers,
  Kaizian ISO installs, non-root runs); `--dry-run` reports and exits. Options `--boot keep|limine`
  (Limine stops: not implemented yet), `--splash on|off` (default on: Kaizian's Plymouth splash
  under GRUB, GRUB's menu hidden), `--snapshots auto|off`, `--source local|repo`, `--channel`,
  `--user`, `--replace-dm`, `--yes`. Before changing anything it records the system in
  `/var/lib/kaizian-install/before/` (packages, manual marks, diversions, `/etc` as a tar, the
  file lists of `/usr` and `/opt`, groups, and each home's dot files). A marker in
  `/etc/kaizian/install-debian` lets a stopped run start again. Debian's cloud kernel is
  replaced by the generic one. Recommends are installed only for packages the install added.
- `kaizian-uninstall` (installed to `/usr/local/sbin`, only by `kaizian-install`, never on an ISO
  install): **Uninstall Kaizian** in the Kaizian menu (an entry in the user's menu extension) and
  in the app launcher (Hyprland only). It shows what it will do and asks; `--dry-run`, `--yes`.
  It removes the packages the install added (autoremove without Recommends, then a simulated
  purge per leftover), undoes diversions, deletes only Kaizian's files from an allowlist of
  places, puts `/etc` back from the record (accounts and machine id stay), puts back packages the
  install removed, takes accounts out of groups they were added to, puts each home's dot files
  back (new ones are moved to `/var/lib/kaizian-install/leftovers-<time>/`, not deleted), and
  rebuilds caches, the initramfs and GRUB. The display manager from before comes back with `/etc`.
  Without a record from `kaizian-install` it refuses to run.
- `vm-run.sh`: one memory-capped QEMU/KVM VM from Debian 13's cloud image, SSH on a localhost
  port, screenshots and key presses through the QEMU monitor, `destroy` deletes it. It refuses to
  boot while VirtualBox runs on the host.

## Commits Since the Interim Report

`57cdad4` generic kernel · `0e2cfa0`, `ca16363` desktop detection · `40fd072` the uninstaller
and its menu and launcher entries · `6c1fad6` sources.list-only systems · `476a56c`, `882f1ad`
uninstall removes only Kaizian's files, groups and packages · `b507bd0` the splash under GRUB,
a faster, talkative uninstall · `8235338` merge of dev · `0e6cd1e`, `dcdaf4b` the tree's
compatibility links · `dd8a250` dot files stay files, second package pass · `e4c9af1`, `67bf03e`
empty folders · `345bcee`, `17cf9c6` a new record after an uninstall, Recommends of new packages
only · `1dcc246` the dry run says when GRUB asks for the disk password.

## How It Was Tested

1. **Refusals (dry run, containers):** a non-Debian laptop, Debian 12, Ubuntu 24.04, Debian 13
   in a container: each refused with its reason, exit 3.
2. **Install stages, Debian 13 container (2 GB cap):** three runs; APT Signed-By (`888b62a`) and
   the Hyprland-from-backports order (`ea2f653`) fixed; run 3 exit 0.
3. **Row A, server VM (cloud image: ext4, GRUB, 127 MiB ESP, UEFI):** install finished after the
   firewall order fix (`4b61808`); after the reboot greetd, ufw with 22/tcp, Kaizian os-release;
   the session needed the generic kernel (cloud kernel: no `/dev/dri`), then Hyprland, the bar
   and Welcome started (`57cdad4`). The clean rerun was stopped at the owner's request.
4. **Row E, real laptop (Debian 13 from the GNOME live image: LUKS, ext4, encrypted swap,
   `/boot` inside LUKS, GNOME and gdm3, Intel graphics, UEFI):**
   - Install 1 with `--replace-dm`: finished. Found on the way: `sources.list` without any
     `.sources` file stopped the run (`6c1fad6`); `look_recommends` pulled in hundreds of
     packages (Thunderbird, input-method conflicts) because it takes the Recommends of
     everything installed, GNOME's included: replaced by `recommends_of_new` (`345bcee`).
   - Uninstall, from the menu: at first it said nothing for two minutes (`b507bd0`). A container
     rehearsal first caught two bugs (it deleted every new group, and icon themes swamped the
     file count: `476a56c`, `882f1ad`). On the laptop it brought back Debian's os-release, gdm3,
     the groups, and no Kaizian package was left. Bugs found and fixed: two top-level dot files
     (a file and a link) came back as folders (`dd8a250`; repaired from the record, checksum
     identical); 17 packages kept by virtual providers (`dd8a250`); empty folder skeletons left
     in `/usr/share` and the home (`e4c9af1`, `67bf03e`, `0e6cd1e`). The second run was
     idempotent; the owner rebooted into GNOME and it looked right. Kept on purpose:
     `libcamera0.7` (the upgraded PipeWire needs it), 59 upgraded packages, the newer kernel.
   - Install 2, after the rename merge, `--replace-dm`: a new record (the old one kept as
     `before-<time>`), 65 + 9 Recommends instead of hundreds, the tree at `/usr/share/kaizian`,
     `~/.config/kaizian`, the menu entry; `system_check` missed only `gpu-screen-recorder`
     (extras). Rebooted: GRUB asked for the disk password, then autologin went straight into
     Hyprland (bar, Welcome, dictation), greetd active, ufw active, `kaizian-art` succeeded, no
     failed unit.
   - The disk password prompt is GRUB's text prompt, not the splash: the live image put `/boot`
     inside LUKS (`GRUB_ENABLE_CRYPTODISK=y`) and a key file in the initramfs, so the disk is
     open before Plymouth starts. Same as before the install; the dry run now says so (`1dcc246`).
     Moving `/boot` out would mean repartitioning, which the script does not do.
   - One hand fix: the first, buggy uninstall left `/usr/share/<old>` as empty folders, and on
     the reinstall `desktop_wire` skipped the compatibility link because the path existed.
     Empty folders replaced with the link by hand; the fixed uninstaller no longer leaves them.

## Findings for the Owner (Outside My Folder)

- **`look_recommends`** installs the Recommends of every installed package. On an existing
  desktop that is hundreds of packages and real conflicts. It could take a package list (the
  ISO passes all, 5A passes the new ones); 5A uses its own `recommends_of_new` meanwhile.
- **`desktop_wire`** skips the compatibility link when `/usr/share/<old>` exists as a folder.
  It could replace an empty folder tree, or fail loudly when the folder has files.
- **`kaizian-art-sync`** fails (exit 1) when the Plymouth theme is missing; with
  `--splash off` 5A disables the unit. It could skip what is not installed.
- **Console noise:** with GRUB kept and `--splash off`, `kernel.printk` stays at Debian's
  default and kernel and UFW lines print over the greeter on tty1. The console sysctl could be
  split from the splash.
- **Hypervisors:** KVM beside VirtualBox on the server's AMD CPU triple-faulted a VirtualBox
  guest; `vm-run.sh` refuses to boot beside VirtualBox.
- `localsearch` is not in trixie: `system_desktop_extras` names it.
- The ten function items in `DESIGN.md` §3 (APT add-only mode, qemu-guest-agent, ROOT_DEV and
  `@rootfs` in the boot hooks, `rootfstype`, SSH through the firewall, machine.sh as functions,
  dropping the app copies once packaged, `cryptsetup` in `system_check`, the hyprbars order,
  the snapshot list without Limine).
- Alpha installs are not covered (decided: reinstalled from a later ISO).

## Next (For Whoever Picks It Up)

1. Row A once more from a clean start, to confirm the scripted kernel swap end to end.
2. Row B (Btrfs on `@`, snapshots) and Limine (row C) after owner items 3, 4 and 6.
3. When 3A's packages exist: `--source repo` replaces the copied tree, and the uninstall's
   file allowlist shrinks to what dpkg does not own.
