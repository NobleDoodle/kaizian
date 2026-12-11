# Lane 5A Report: Install on an Existing Debian 13 (Interim)

Branch `lane/5a-install-debian`, based on `80fbf40`, with `dev` merged in at `e3f04c9` (brings
`cfef7f9`, the Hyprland start fix, and `2cc19ae`, desktop extras from backports). Only
`install-debian/` changed; no frozen folder was touched. `tests/menu-settings-audit.sh` passes
(this folder has no upstream or Arch words, so its counts are 0).

**State:** design, script and dry run done; every install stage ran in a container and on a
throwaway VM (row A, ext4 + GRUB), where the Kaizian desktop started after the kernel fix. The
final clean rerun of row A was stopped half way at the owner's request (one hypervisor at a time
on the server, see below). Next: the Latitude (row E, encrypted LVM, real hardware).

## What Was Built

- `DESIGN.md`: stages, detection and what each finding decides, the 2D functions reused (and
  the ones not reused, with reasons), ten owner items (functions that need a parameter or a
  split), the move to 3A's packages, risks, the test matrix.
- `kaizian-install`: detection first; refuses anything not Debian 13 amd64 (and containers,
  Kaizian ISO installs, non-root runs); `--dry-run` reports and exits. Options `--boot keep|limine`
  (Limine stops with its reasons: not implemented yet), `--snapshots auto|off`,
  `--source local|repo`, `--channel`, `--user`, `--replace-dm`, `--yes`. A marker in
  `/etc/kaizian/install-debian` lets a stopped run start again. Debian's cloud kernel is
  replaced by the generic one.
- `vm-run.sh`: one memory-capped QEMU/KVM VM from Debian 13's cloud image (ext4, GRUB, 127 MiB
  ESP, UEFI), SSH on a localhost port, screenshots and key presses through the QEMU monitor,
  `destroy` deletes it. It refuses to boot while VirtualBox runs on the host.

## Commits

`c10e6b4` script · `360a4d5` DESIGN.md, vm-run.sh, rerun marker · `972bc53` vm-run fix ·
`62d1dc4` per-app packages, SSH socket · `b14b514` `KZ_INSTALL_TEST_CONTAINER` (tests only) ·
`888b62a` APT Signed-By · `ea2f653` Hyprland before the repository · `c71fcff` version from a
foreign-owned checkout · `f03768c` interim report · `e3f04c9` merge of dev · `a702612` vm-run
stdin · `4bfeeb2` GRUB from -bin/-signed · `4b61808` SSH rule before ufw is on · `625d16d`
vm-run start/screenshot · `57cdad4` generic kernel over the cloud kernel, kaizian-art off with
`--boot keep` · then this report and the vm-run hypervisor guard.

## How It Was Tested

1. **Refusals (dry run, containers on the laptop):** the laptop itself (not Debian, no dpkg),
   Debian 12 (arm64), Ubuntu 24.04 (arm64), Debian 13 in a container: each refused with its
   reason, exit 3. `--boot limine` in a container stops with BIOS, ext4 and no-ESP reasons.
2. **Install stages, Debian 13 container (2 GB cap, `KZ_INSTALL_TEST_CONTAINER=1 --yes`):**
   - Run 1: apt refused the added sources: Debian 13 signs with `debian-archive-keyring.pgp`,
     the script wrote `.gpg`. Fixed (`888b62a`).
   - Run 2: `kaizian-hyprbars` could not install: it needs the backports Hyprland, which the
     image installs first. Fixed (`ea2f653`): same order as `chroot/image.sh`.
   - Run 3: every stage, exit 0, about 12 minutes (625 kaizian commands linked; the account in
     wheel because it was in sudo; skel merged, `.bashrc.pre-kaizian-*` kept; theme kaizian).
3. **Row A, server VM (Debian 13 cloud image: ext4, GRUB, 127 MiB ESP, UEFI, Secure Boot off,
   systemd-networkd, SSH server; 3 GB, 4 CPUs):**
   - The dry run read the machine correctly (after `4bfeeb2`: GRUB was "none" because the cloud
     image has only `grub-efi-amd64-bin`/`-signed`).
   - First install stopped at the firewall: the script added its SSH rule after
     `desktop_system_config` set ufw to enabled, and ufw tried to load it into a firewall that
     was not running ("ERROR: problem running"). Fixed (`4b61808`); the rerun (the marker)
     finished.
   - After the reboot: greetd's agreety on tty1, ufw active with 22/tcp allowed (SSH kept
     working), `os-release` says Kaizian, `/etc/kaizian/image` written, no failed unit but
     `kaizian-art`.
   - Signing in (typed through the QEMU monitor): Hyprland aborted, `CBackend::create() failed`:
     no `/dev/dri`, because Debian's cloud kernel has no display drivers. By hand: generic
     kernel installed, cloud kernel purged, reboot: `/dev/dri/card0` present, and the session
     started: Hyprland, the desktop shell with the bar, Welcome ("Welcome, Test Account",
     Layout Kaizian, Browser Brave Origin, Files Nautilus, Terminal Foot (no extras), Shell Bash
     (the account's own shell is kept), Dictation Voxtype). Fixed in the script (`57cdad4`).
   - `kaizian-art.service` failed at boot: it draws the Plymouth splash and the Limine
     background, neither installed with `--boot keep`. Fixed (`57cdad4`): disabled with keep.
   - The clean rerun of row A on a fresh VM with `57cdad4` got through APT, the kernel swap and
     Hyprland, then was stopped at the owner's request. **Not yet verified from a clean
     start:** the scripted kernel swap and the disabled `kaizian-art`.
4. **Not tested yet:** Btrfs and snapshots, an encrypted disk, an existing display manager,
   real hardware.

## Findings for the Owner (Outside My Folder)

- **Hypervisors:** with KVM and VirtualBox both running on the server's AMD CPU, a VirtualBox
  guest triple-faulted (owner's finding). `vm-run.sh` now refuses to boot beside VirtualBox.
- **Console noise:** with GRUB kept there is no `look_plymouth`, so `kernel.printk` stays at
  Debian's default and UFW BLOCK lines and kernel messages print over the greeter on tty1.
  `look_plymouth` could be split: the console sysctl apart from the splash.
- **`kaizian-art-sync`** fails (exit 1) when the Plymouth theme is missing; it could skip what
  is not installed instead of failing the unit.
- `localsearch` is not in trixie (only in backports or later): `system_desktop_extras` names it.
- The ten function items in `DESIGN.md` §3 (APT add-only mode, qemu-guest-agent, ROOT_DEV and
  `@rootfs` in the boot hooks, `rootfstype`, SSH through the firewall, machine.sh as functions,
  dropping the app copies once packaged, `cryptsetup` in `system_check`, the hyprbars order,
  the snapshot list without Limine).
- The `libatk` conflict in `system_desktop_extras` reported earlier is fixed on dev (`2cc19ae`).

## Next

1. The Latitude (row E: Debian 13 on encrypted LVM, real UEFI, Intel graphics): dry run, install,
   reboot, unlock, automatic first sign-in, the desktop. Its address and account stay out of
   files and commits.
2. Row A once more from a clean start (when a VM is allowed again), to confirm `57cdad4`.
3. Rows B (Btrfs) and F (gdm3); Limine (row C) after the owner items 3, 4, 6.
