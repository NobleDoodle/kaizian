# Live session (ROADMAP 5B spike)

A "Try Kaizian" boot entry starts the real desktop from the ISO, without touching a disk,
with "Install Kaizian" one click away. It is opt-in for now: build with
`LIVE_SESSION=1 iso/build.sh`. An ISO built without it is the same as before, and the boot
menu hides the Try entries when their files are not on the medium.

## How it boots

```
ISO medium
├── live/filesystem.squashfs         live-build's small system: "Install Kaizian" (unchanged)
└── kaizian/
    ├── rootfs.squashfs              the system image (image/build.sh), untouched
    ├── live.squashfs                the live layer (iso/live/build-layer.sh)
    ├── filesystem.module            "rootfs.squashfs, live.squashfs": live-boot's stacking order
    └── live/vmlinuz, live/initrd.img   the image's own kernel, initramfs with live-boot
```

1. GRUB's "Try Kaizian" boots `kaizian/live/vmlinuz` with `boot=live live-media-path=/kaizian`.
   The kernel is the image's own, so its modules (NVIDIA's included) match.
2. live-boot in the initramfs finds the medium, mounts `rootfs.squashfs` and `live.squashfs`
   read-only, in the order of `filesystem.module`, and puts a tmpfs on top (the writable
   overlay, in RAM). `/run/live/medium` is the medium, as on the install path.
3. systemd starts the image as installed, plus the layer: greetd's `initial_session` signs
   the user `live` in and starts Hyprland through uwsm, the same command an install writes.
4. A user unit (`kaizian-live-hello`) shows a notification: changes are lost at shutdown,
   a warning under ~3.5 GiB of RAM, and an "Install Kaizian" action.

The layer is built at ISO build time: `rootfs.squashfs` is loop-mounted with an overlay on
top, `iso/live/layer.sh` runs in a chroot of it, and only the overlay's upper folder is packed.
The layer holds: live-boot, gdisk, parted, squashfs-tools, psmisc (installer tools the image
lacks); the `live` user (empty password, sudo without a password) with the desktop's
per-user setup (`desktop_user`, as at install); the greetd config; the launcher and its
helpers; masked units; the installer at `/opt/kaizian-installer` (without themes/previews).

## Switching to the installer

- **Boot menu:** "Install Kaizian" stays first and the default (today's path, unchanged);
  "Try Kaizian" and "Try Kaizian (safe graphics)" follow (hotkeys `i`, `t`, `s`).
- **Desktop launcher:** "Install Kaizian" in the app launcher (`kaizian-install.desktop`)
  runs `kaizian-live-install`: kitty full screen (foot, then xdg-terminal-exec as fallbacks)
  runs the ISO's own `install.sh` as root, with the same screens as on tty1 (`KAIZIAN_QUIET=1`).
- **Notification:** the sign-in notice carries the same "Install Kaizian" action.
- The installer unpacks `rootfs.squashfs` alone, so nothing from the live layer or the
  session (the live user, its files, packages installed live) reaches the installed system.
- The session's keyboard layout is passed to the installer (`KB_LAYOUT`), which then skips
  its keyboard question: the disk password is typed in the layout the disk will ask for.

### Waits for the rename (2F), outside iso/

| What | Where | Why it waits |
|---|---|---|
| A Welcome page "You are in a live session: Install Kaizian" as its first page in live | `apps/welcome` | Welcome's commands and texts are being renamed |
| An "Install Kaizian" row in the system menu when `/etc/kaizian/live` exists | `base/` menu | menu rows name renamed commands |
| Live guards: Factory Restore, snapshots, channel change and updates refuse in live (`/etc/kaizian/live` or `/run/live/medium`) | `base/bin`, `files/` | the commands are being renamed |
| Skip Welcome's first-run steps that make no sense live (default apps, AI agent, fingerprint) | `base/` first-run | same |
| Hide Settings > Storage snapshot size and update notices in live | `apps/settings`, `base/` | same |
| A test that boots "Try Kaizian" in QEMU and waits for `KAIZIAN-LIVE-SESSION-UP` | `tests/vm-test.sh` | `tests/` is frozen |

Until then the session shows Welcome on first sign-in as an install does, and these
commands fail on their own (no `@factory-root`, no Btrfs root for snapper) instead of
refusing with a clear message.

## What differs from an installed system

| Installed | Live |
|---|---|
| Disk unlocked at boot (Plymouth asks), owner signed in | No disk; `live` signed in without a password |
| Btrfs root, snapper snapshots, Limine menu, Factory Restore | Overlay root in RAM: no snapshots, no Limine, `snapper-*` timers masked |
| Boot artwork drawn onto the ESP (`kaizian-art.service`) | Masked: no ESP; the image's 1920x1080 art stays |
| NVIDIA driver removed when there is no NVIDIA GPU | The driver stays (one image for all machines); its options are set, the module loads only on NVIDIA |
| Hostname and keyboard from the installer's questions | `kaizian-live`, `us`, UTC, en_US.UTF-8 |
| Everything kept | Everything lost at shutdown; installs with apt fill RAM |

Also in the layer: a udev rule hides the installer's partitions (`ESP`, `kaizian-root`,
`/dev/mapper/root`) from udisks, so the session's automounter never grabs them mid-install.
In a VM, `kaizian-live-vm` copies the journal to the serial port (as installed VMs do) and
prints `KAIZIAN-LIVE-BOOTED`; the session logs `KAIZIAN-LIVE-SESSION-UP`.

## Risks

- **RAM:** the session runs from the medium plus a tmpfs. Expect ~2 GiB used at the desktop;
  4 GiB is the practical minimum (the VBox test VM's size), and apt installs or downloads
  grow the overlay. zram (half of RAM) helps. Under ~3.5 GiB the notice warns. A future
  `toram` entry would need RAM for the whole 4+ GiB image and is not offered.
- **NVIDIA:** the 550 driver is built for the image's kernel, so the live boot can use it,
  but it loads late (not in the initramfs) and blacklists nouveau. Cards it does not support
  get no driver: "safe graphics" boots with `nomodeset` and the NVIDIA modules blacklisted,
  on the firmware framebuffer with software rendering. Untested.
- **First-run steps:** the desktop's first sign-in runs live (user units, GTK settings,
  Welcome). Coloring the boot splash and login screen needs the ESP and fails, logged only.
  Nothing writes to a disk. Updates, channel changes and Factory Restore have no live guard
  yet (table above).
- **The installer in a terminal:** install.sh was written for tty1; in kitty it runs under
  sudo's pty. Window size and the final "press Enter to restart" need checking in the VM.
- **Two Kaizian media plugged in:** the live initramfs has no medium UUID, so live-boot takes
  the first medium with `kaizian/*.squashfs`.
- **Size and build time:** the layer adds the kernel, an initramfs (~100 MB) and a layer of
  roughly 50–100 MB; building it adds a few minutes and needs the network (apt) once.
- **Secure Boot:** not handled by the ISO today either.
- **Small screens:** the GRUB theme's menu area fits five rows at 1080 p; at 768 p the last
  row ("UEFI Firmware Settings") may scroll.

## Build and check (for the owner, when the VM is free)

On the server, in a checkout of this branch (or after the merge into dev):

```
LIVE_SESSION=1 ROOTFS_REUSE=1 iso/build.sh      # reuses out/rootfs.squashfs; look for "live layer:" in the output
xorriso -indev out/kaizian-$(date +%Y%m%d).iso -find /kaizian -exec lsdl
```

The listing must show `live.squashfs`, `filesystem.module`, `live/vmlinuz`, `live/initrd.img`.

In the VM (EFI, 4 GiB), booting that ISO:

1. Boot menu: "Install Kaizian" highlighted, then "Try Kaizian", "Try Kaizian (safe graphics)".
   Let the timeout run: the installer starts as before (regression check).
2. Reboot, pick "Try Kaizian". Serial log: `KAIZIAN-LIVE-BOOTED`, then `KAIZIAN-LIVE-SESSION-UP`.
   Screen: Plymouth splash, then the desktop with no password prompt, the live notice.
3. In the session: `findmnt /` (overlay), `cat /etc/kaizian/live`, `systemctl --failed`,
   `journalctl -b -p warning`; the bar, launcher, a terminal and Firefox open.
4. Launcher > "Install Kaizian": kitty full screen, the installer's screens (keyboard
   question skipped), install to the VM disk. Serial: `KAIZIAN-INSTALL-DONE`.
   While it runs, no new drive appears in the session.
5. Reboot without the ISO: the installed system has no `live` user, no `/etc/kaizian/live`,
   no `/etc/sudoers.d/kaizian-live`, no live-boot (`dpkg -l live-boot`), and boots as usual.
6. Optional: "Try Kaizian (safe graphics)" reaches a (slow) desktop; with 2 GiB RAM the
   notice warns about memory.
