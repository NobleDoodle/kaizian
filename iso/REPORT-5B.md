# 5B lane report: live session spike

Branch `lane/5b-live-session`. Changes are in `iso/` only, plus this report.

## What was built

- `iso/LIVE-SESSION.md`: the design note covers how it boots, how it differs from an
  install, the switch to the installer, what waits for the rename, the risks, and the
  build-and-check plan.
- `iso/live/build-layer.sh`: runs inside the ISO build container. It loop-mounts
  `rootfs.squashfs` with an overlay on top, runs `layer.sh` in a chroot and packs only the
  upper folder as `kaizian/live.squashfs` (54 MB). It also writes `kaizian/filesystem.module`
  (stacking order) and `kaizian/live/{vmlinuz,initrd.img}`: the image's own kernel, with an
  initramfs that has live-boot (93 MB).
- `iso/live/layer.sh`: adds live-boot and the installer tools the image lacks (gdisk, parted,
  squashfs-tools, psmisc). It also creates the `live` user (no password, NOPASSWD sudo) and
  runs the desktop's per-user setup, writes the greetd autologin and sets hostname and
  locale. It empties `/etc/machine-id`, masks the art and snapper units, makes NVIDIA
  loading conditional and adds a udev rule that keeps udisks off the installer's
  partitions. Finally it adds the launcher and the helpers.
- `iso/live/kaizian-live-install` + `kaizian-install.desktop`: the "Install Kaizian"
  launcher. It opens the ISO's `install.sh` full screen in kitty, as root, with the
  session's keyboard layout.
- `iso/live/kaizian-live-hello` (+ user unit): notification on sign-in that changes are lost
  at shutdown, a low-memory warning and an "Install Kaizian" action.
- `iso/live/kaizian-live-vm` (+ unit): in a VM, sends the journal to the serial port and
  prints `KAIZIAN-LIVE-BOOTED`.
- `iso/grub/grub.cfg`: "Try Kaizian" and "Try Kaizian (safe graphics)" appear only when
  `/kaizian/live/vmlinuz` is on the medium. "Install Kaizian" stays first and the default.
- `iso/build.sh`: opt-in with `LIVE_SESSION=1`. Without it the ISO build is unchanged.

## Commits

- `08805a0` Live session spike: a layer on the system image, "Try Kaizian" boot entries
- `6bb3aa3` Live layer: fixes from the first boot test
- (this report; see `git log`)

## How it was tested (server, scratch `/var/tmp/kz-5b/`, server checkout untouched)

- Layer build in a `debian:trixie` container (`--memory=1536m`) against the server's
  current `out/rootfs.squashfs` (built 2026-12-11, kernel 6.12.121+deb13-amd64): passes.
  Stacked on the image, the layer has the user, sudoers, greetd config, launcher, masks and
  tools, and no whiteouts. The initrd has `scripts/live`, isofs, squashfs and overlayfs.
- Boot test in a throwaway QEMU/KVM VM (2 GiB, not the owner's `kaizian-vbox`). It boots the
  layer's kernel and initrd directly, with the medium as an ext4 disk holding `kaizian/`:
  live-boot stacked both layers and greetd signed `live` in. Hyprland, the bar, Welcome and
  the "Try Kaizian" notice with its "Install Kaizian" button came up, and
  `KAIZIAN-LIVE-SESSION-UP` reached the serial log 18 s after boot. The low-memory warning
  fired at 2 GiB. After the fixes, `systemctl --failed` was empty, `/` was the overlay and
  1.1 GiB was in use at the desktop.
- Install from inside the live session (unattended, `TEST_HOST=1`, onto a second virtual
  disk): the ISO's
  `install.sh` ran from the live root with the layer's tools and unpacked the untouched
  `rootfs.squashfs` from `/run/live/medium`. It finished with `KZ-RESULT-0` in 3 min 11 s
  in the 2 GiB VM. The installed `@` subvolume has user `test` and no `live` user, no
  `/etc/kaizian/live`, no `/etc/sudoers.d/kaizian-live`, no launcher and no live-boot files.
  greetd signs in `test` and the hostname is `kaizian`. The VM was stopped and its disks
  deleted afterwards.
- `tests/menu-settings-audit.sh`: all passed (`iso/` mentions no upstream or Arch tool names).

Not tested: GRUB and the ISO itself (no ISO was built, to save the server's RAM and disk),
UEFI, the launcher's kitty screen (needs a mouse/keyboard session), safe graphics, NVIDIA
hardware, and booting the system installed from the live session.

## What's left / needs the owner

1. **VM run when `kaizian-vbox` is free:** `LIVE_SESSION=1 ROOTFS_REUSE=1 iso/build.sh` on
   the server, then the checklist in `iso/LIVE-SESSION.md` ("Build and check"). It covers
   the boot menu regression (the default still installs), Try Kaizian, the launcher-driven
   install in kitty, and the installed system carrying nothing from the live session.
2. **After the rename (2F), outside `iso/`:** the table in `iso/LIVE-SESSION.md`. That means
   a Welcome live page, a menu row, live guards for Factory Restore, snapshots, channel and
   update, skipping some first-run steps live, and a QEMU test in `tests/vm-test.sh`.
3. **Rename coupling:** `iso/live/layer.sh` calls `desktop_user` from `chroot/desktop.sh` (as
   `chroot/machine.sh` does) and `hyprctl`, `kitty` and `notify-send` directly. It names none of
   the commands being renamed, so the rename does not touch it. If 2F renames
   `desktop_user` or its inputs (`USERNAME`, `FULL_NAME`, `EMAIL`, `LOCALE`), change
   `layer.sh` the same way.
4. **Image-side finding (chroot/, frozen):** the image loads `nvidia-drm` at every boot
   (`/etc/modules-load.d/nvidia.conf`). That fails on non-NVIDIA machines, and installs only
   avoid it because `machine.sh` removes the driver. The live layer works around it. If the
   image ever keeps the driver everywhere, the same udev/softdep approach belongs in
   `chroot/`.
5. **Decision for later:** ROADMAP 5B wants "Try Kaizian" as the default entry. This spike
   keeps "Install Kaizian" as the default, as the lane brief asked. Changing it is one line
   in `iso/grub/grub.cfg` once the VM run passes.
