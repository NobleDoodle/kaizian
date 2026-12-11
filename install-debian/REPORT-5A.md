# Lane 5A Report: Install on an Existing Debian 13 (Interim)

Branch `lane/5a-install-debian`, based on `80fbf40`. Only `install-debian/` changed; no frozen
folder was touched. `tests/menu-settings-audit.sh` passes (this folder has no upstream or Arch
words, so its counts are 0).

**State:** design, script and dry run done; every install stage ran end to end in a container.
No VM or hardware install yet: the server VM waits for the owner's go-ahead, and a Latitude
with Debian 13 on encrypted LVM is being prepared by the user.

## What Was Built

- `DESIGN.md`: stages, detection and what each finding decides, the 2D functions reused (and
  the ones not reused, with reasons), ten owner items (functions that need a parameter or a
  split), the move to 3A's packages, risks, the test matrix.
- `kaizian-install`: detection first; refuses anything not Debian 13 amd64 (and containers,
  Kaizian ISO installs, non-root runs); `--dry-run` reports and exits. Options `--boot keep|limine`
  (Limine stops with its reasons: not implemented yet), `--snapshots auto|off`,
  `--source local|repo`, `--channel`, `--user`, `--replace-dm`, `--yes`. A marker in
  `/etc/kaizian/install-debian` lets a stopped run start again.
- `vm-run.sh`: one memory-capped QEMU/KVM VM from Debian 13's cloud image (ext4, GRUB, small
  ESP, UEFI), SSH on a localhost port, `destroy` deletes it.

## Commits

`c10e6b4` script · `360a4d5` DESIGN.md, vm-run.sh, rerun marker · `972bc53` vm-run fix ·
`62d1dc4` per-app packages, SSH socket · `b14b514` `KZ_INSTALL_TEST_CONTAINER` (tests only) ·
`888b62a` APT Signed-By · `ea2f653` Hyprland before the repository · `c71fcff` version from a
foreign-owned checkout.

## How It Was Tested

1. **Refusals (dry run, containers on the laptop):** the laptop itself (not Debian, no dpkg),
   Debian 12 (arm64), Ubuntu 24.04 (arm64), Debian 13 in a container: each refused with its
   reason, exit 3. `--boot limine` in a container stops with BIOS, ext4 and no-ESP reasons.
2. **Install stages, Debian 13 container (2 GB cap, `KZ_INSTALL_TEST_CONTAINER=1 --yes`):**
   - Run 1: apt refused the added sources: Debian 13 signs with `debian-archive-keyring.pgp`,
     the script wrote `.gpg`. Fixed (`888b62a`): reuse the owner's Signed-By and security mirror.
   - Run 2: `kaizian-hyprbars` could not install: it needs the backports Hyprland, which the
     image installs first. Fixed (`ea2f653`): same order as `chroot/image.sh`.
   - Run 3: every stage, exit 0, about 12 minutes: APT, Hyprland, repository, desktop (625
     kaizian commands linked), identity, greetd (no autologin: unencrypted), the account
     (wheel because it was in sudo, skel merged with `.bashrc.pre-kaizian-*` kept, theme
     kaizian, browser color set), `/etc/kaizian/image`. `system_check` reported `cryptsetup`
     and `gpu-screen-recorder` missing (the second comes with the extras, absent here).
3. **Not tested yet:** booting the result (greetd, Hyprland start), Btrfs and snapshots, an
   encrypted disk, an existing display manager, the GRUB ESP sizes of a real install.

## Findings for the Owner (Outside My Folder)

- **`system_desktop_extras` fails partly on a fresh trixie** (probably in the ISO build too):
  `gnome-sushi`, `gstreamer1.0-libav`, `gstreamer1.0-plugins-bad`, `libgtk-4-media-gstreamer`,
  `lm-sensors`, `libnss-systemd`, `qt6-gtk-platformtheme` are skipped as one failed set. The
  backports Hyprland pulls `libatk1.0-0t64` 2.62 from backports; Debian's `gir1.2-atk-1.0`
  wants 2.56 exactly. Installing that set with `-t trixie-backports` (or one by one) should fix it.
- `localsearch` is not in trixie (only in backports or later): `system_desktop_extras` names it.
- The ten function items in `DESIGN.md` §3 (APT add-only mode, qemu-guest-agent, ROOT_DEV and
  `@rootfs` in the boot hooks, `rootfstype`, SSH through the firewall, machine.sh as functions,
  dropping the app copies once packaged, `cryptsetup` in `system_check`, the hyprbars order,
  the snapshot list without Limine).
- This lane is based on `80fbf40`, without `cfef7f9` (Hyprland start fix): machine tests need a
  tree that has it.

## Next

1. Server VM (row A, ext4 + GRUB) when the owner says the server is free.
2. Latitude (row E, LUKS + LVM + ext4, real UEFI) when the user hands it over.
3. Then rows B (Btrfs) and F (gdm3) on throwaway VMs; Limine (row C) after the owner items 3, 4, 6.
