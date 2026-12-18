# Boot splash and login screen

> **Kaizian's boot flow is the first section below.** The Quickshell splash and greeter the rest
> of this page describes are upstream's; their initramfs hook was written for mkinitcpio, which
> Debian does not use. They stay in the tree for the startup cover's logo and for a later
> Kaizian login screen.

## Kaizian: Plymouth, greetd and the handoff

Kaizian boots with Plymouth: the stock theme (`files/plymouth/kaizian`, drawn for the display by
`kaizian-art-sync`) or the lock screen's twin of a lock design (`kaizian-boot`, from
`plugins/org.kaizian.lockscreen/plymouth`). The disk password is the only prompt at boot: greetd's
`initial_session` signs the owner in. After a logout, and at a boot without autologin, greetd runs
**`kaizian-greeter`** (root, because plymouthd answers root alone, as GDM's daemon drives it): it
starts plymouthd again under `plymouth-start.service` when none is up, asks for the password in the
splash with `plymouth ask-for-password`, the same field the disk unlock uses, in whichever theme the
machine boots with, checks the answer with greetd over its socket, and starts the session. A wrong
password is said in the splash and the field comes back.

**One picture from the splash into the desktop.** Nothing may show between the splash's last frame
and the desktop's first: not the text console, not a black frame, not a second progress screen.

- The splash's last frame is a picture the rest of the chain can show too. The stock theme's
  `quit_callback` leaves the mark and the bar full; `kaizian-art plymouth` renders that frame as
  `startup.png`, and `kaizian-art-sync` installs it as Hyprland's default wallpaper
  (`/usr/share/hypr/wall0.png`: `looknfeel.lua` sets `disable_hyprland_logo = false`,
  `force_default_wallpaper = 0`, and as `background_color` the frame's average color from
  `/var/lib/kaizian/login/hold-color`, for the frame or two before the texture is decoded) and as
  `/var/lib/kaizian/login/startup.png`, which the shell's startup cover (`shell/startup-cover.qml`)
  shows until the shell is ready and then fades into the desktop. A lock screen boot theme makes
  its own `hold.png` (every generator), its script leaves that at quit, and `install-root.sh` puts
  it in the same two places with its color; `stock` puts Kaizian's back.
- The handoff itself is **`kaizian-splash-handoff`**. Three things would show between the splash
  and the desktop, and each has its answer:
  - *The text console.* fbcon puts it on the display whenever the console is drawn to, blanked or
    set to text mode while no one holds the DRM device's master, and greetd does all of that to the
    session's terminal as it starts a session, which also makes plymouthd reopen its own terminal
    and let go of the master for a frame. So `console off` (greetd's `ExecStartPre`, and the
    greeter once its splash is up) unbinds fbcon from the console while a splash is up: unbound,
    it draws nothing, whoever holds the master. A text login (`getty@.service`, `rescue.service`
    and `emergency.service` drop-ins) binds it again with `console on`. `wait` (the session,
    `ExecStartPre` of `wayland-wm@hyprland.desktop.service`) also puts its console in graphics
    mode, writes the starting marker and waits for the released one.
  - *The master.* The compositor cannot take the device while plymouthd holds the master, and
    plymouthd must hold it until then. `release` (root; a transient unit from greetd's unit at
    boot and from the greeter after a logout) waits for the starting marker, has plymouthd drop
    the master (`plymouth deactivate`) and answers with the released marker.
  - *The splash's frame going with plymouthd.* That frame is plymouthd's framebuffer: when a
    program ends, the kernel takes its framebuffers off the planes they are on, and a plane with
    none shows black. `--retain-splash` cannot keep it. So `release` ends the splash only once
    the display shows a frame of someone else's: after the compositor's Wayland socket (Hyprland
    starts its backend before it listens) it reads the DRM state debugfs publishes
    (`/sys/kernel/debug/dri/*/state`, who allocated the framebuffer on each plane of a CRTC) until
    no plane shows plymouthd's and one shows another's, then `plymouth quit --retain-splash`.
    Without debugfs it waits two seconds after the socket.
  - And for the way back: when the compositor closes the device at a logout, the kernel puts the
    fbdev framebuffer on the display, where it stays until plymouthd draws the splash again (a
    second on a laptop). With fbcon unbound that buffer keeps what is written to it, so `release`
    ends by painting the splash's frame into `/dev/fb0`: a logout shows the frame, then the
    splash with its password field.
  Hyprland's own first frame shows `background_color` for a frame or two, then the picture.
- The desktop's shutdown cover fades into Plymouth's title card the other way round
  (`shell/services/ShutdownCover.qml`, `shutdown.png`).

Measured in the test VM (frames at about 14 a second, `tests/vbox-test.sh` and QEMU) and on a
laptop with i915 (what each plane shows, from i915's debugfs, at 10 ms): before, a logout dropped to
agreety's text login and the password led to 2 to 5 s of black, then a cover with an empty bar;
after, the splash with its password field, the password, the frame held until the compositor's
first, the desktop. See `kaizian_assets/phase2-reports/boot-flow.md` for the frame lists.

Kaizian draws the drive-unlock prompt at boot, and the login screen after it, with the same Quickshell window: the logo, the password field and a progress bar, in the theme's colors. The boot splash replaces Plymouth in a busybox initramfs; the login screen replaces SDDM and runs under greetd.

## The boot splash

`etc/initcpio/install/kaizian-splash` builds it into the initramfs from `default/splash/` (installed at `/usr/share/kaizian/default/splash/`): sway, seatd and Quickshell, the Qt and QML modules Quickshell loads, the XKB data and compose tables, touchpad and pointer kernel modules (I2C HID, Intel THC, PS/2 and I2C mice/touchpads, Synaptics RMI4, Intel LPSS/idma64 and laptop I2C/SMBus controllers, and Intel pinctrl GPIO IRQ drivers), the font a shown password is drawn in (Noto Sans Mono, from `noto-fonts`) and the pointer's arrow (Adwaita's, from `adwaita-cursors`, in each of its sizes), both at their own paths, and the scripts and `ui/*.qml` (all but `greeter.qml`) under `/usr/lib/kaizian-splash/`. There is no Mesa or NVIDIA userspace in the image: sway draws with wlroots' pixman renderer on the kernel's KMS drivers, and Qt Quick with its software backend. Nor is ICU's 32 MiB data library: Qt links ICU, but the splash runs in the C locale and never reads its collation, locale or codec tables, so the hook builds an empty data package under the same soname with ICU's `icupkg` and `genccode` and gcc, as ICU's own stubdata does, and the real library comes along only when those are missing. On a stock x86 install that leaves the image at about 135 MiB uncompressed rather than 166 MiB (#21107); the rest is Qt, Quickshell and sway's own libraries, which the dynamic loader needs whole. The baseline in `etc/mkinitcpio.conf.d/00-kaizian-hooks.conf` names the hook in place of `plymouth` on the busybox line once sway, seatd and Quickshell are installed, and Plymouth until then.

The hook's `run_hook` (with `splash` on the kernel command line, and not `plymouth.enable=0`, which turns off Plymouth's shutdown screens too) starts `session` in the background:

- It waits up to 8 seconds for a GPU's own KMS driver with a `connected` output, as plymouthd does, then settles for the firmware framebuffer (simpledrm), or any native GPU if no firmware framebuffer remains. Once a native connector is connected, the splash draws on every native GPU with display connectors, the firmware's boot display first; a render-only GPU (a Raspberry Pi's v3d) neither counts nor ends the wait. While on a firmware framebuffer (which reports no EDID physical size), it writes `output * scale 2` to `/run/kaizian-splash/output.conf` for HiDPI laptop/tablet panels (shorter side >1440 px, from DMI or device-tree chassis type) and 5K/6K displays (shorter side >=2560 px), and records `W H SCALE` in `/run/kaizian-splash-scale` so `shell/startup-cover.qml` matches it on monitors at that mode; both are cleared on native KMS so sway and the cover use each output's EDID.
- It keeps those GPUs out of runtime power management while the splash is up, since amdgpu powers a GPU with no display connected down, and it then misses a display plugged in.
- It writes sway's keyboard from what `layouts` made of `/etc/vconsole.conf` as the hook built the image (`/usr/lib/kaizian-splash/vconsole.conf`): its XKB settings with a plain US among the machine's layouts where they lack one (after them, or in front of a non-Latin one, below), and without layout shortcuts (`grp:` and `grp_led:` options), or libxkbcommon's defaults (US) when it names neither `XKBLAYOUT` nor a `KEYMAP` other than `us`. Passwords typed at Plymouth, non-ASCII ones included, type the same here, but for control characters, which the field drops (below).
- Plymouth read a `KEYMAP` without `XKBLAYOUT` from the tty, through the kernel keymap; the splash has no layout to type with for one. Setup and the ISO write the XKB layout kmscon types the password with at install: `kbd-model-map`'s, or for the keymaps that table lacks the lines `kaizian_keymap_xkb_settings` prints (`install/provisioning/setup-form.sh`). The splash's migration writes those on older installs before the first image, so the desktop, lock and login screens type that layout too from the next login. For any other `KEYMAP` without `XKBLAYOUT` the splash stays up but the password is asked on the console, where the keymap hook loaded the keymap.
- A first layout that types no Latin letters (`ru`, `ua`, `gr`, `rs` Cyrillic, ..., the list in `kaizian_hooks.conf`, #6229) starts in US instead: `layouts` moves the machine's US to the front, or puts a plain one there, and `vconsole.conf` itself stays out of the image (`kaizian_vconsole.conf`). For those, kmscon starts the password step in US too, with the other layout a Shift+Shift away (`kaizian_keymap_xkb`), as the console's own keymaps start in Latin and the login screen and the desktop in US. Serbian Latin (`rs` with a `latin` variant other than `latinunicode*`, which replaces Q/W/X) types ASCII Latin letters and stays native across kmscon, the unlock and login screens (with US a click or Shift+Tab away), and the desktop. A password typed as kmscon starts then types here too.
- It runs `seatd-launch sway`, whose one client is `ui-launch` running Quickshell on `ui/shell.qml`. When the firmware framebuffer goes away under it (the GPU's own driver bound late), it starts again on that GPU. After switch_root it can't, as its root is the emptied initramfs, so it ends with its sway.

The encrypt hook, and the other hooks that talk to Plymouth, talk to `/usr/bin/plymouth`, which in this image is `default/splash/plymouth`:

- `--ping` answers whether the session is up, and `ask-for-password --command=...` writes a request that the splash shows. The splash runs the command with the password on its stdin through `answer`, which reports the exit status back, and a wrong password brings the field back in the error color.
- The attempt runs apart from Quickshell, so an unlock under way outlives the splash: `ask-for-password` waits for it, and a splash started again on another GPU shows its progress.
- `display-message --text=...`, as `kaizian-restore` sends while it restores a snapshot, shows the text under the field or the bar, the latest one only. Anything else is accepted and does nothing.
- The field shows dots, or the password itself when toggled with the eye inside its right edge or Tab (automatically hiding again after 15 seconds of inactivity, on submit or when the field hides), or while Alt+F8 is held. Keys follow Plymouth's line editing (`ui/Password.qml`), but control characters never go into the password, since a shown password can't show them. The pointer shows only once it moves with the field up.
- Where the machine has a layout other than plain US, a keyboard in the bottom-right corner names the layout being typed in, with its variant where two share a layout (Colemak and US), and a click, tap or Shift+Tab switches to the next, through sway's IPC (`xkb_switch_layout`). XKB layout shortcuts stay stripped so the corner always names the one typed in.
- Escape, at any point, or the session ending, moves the prompt to the console, where cryptsetup asks as it does without Plymouth. A volume that another unlock agent (a remote SSH unlock, a key file helper) opens in the meantime ends the wait on the splash, which then shows its bar as after its own unlock, and the boot goes on. On the console, a prompt already showing still waits for its input, and the console stops retrying once it sees the volume open. The power button powers the machine off while the splash is up in the initramfs (`power-button`); from the real root on, logind answers it.

As Plymouth does, the splash stays up while the real root boots. The late hook leaves it running and writes `kaizian-splash-stop.service` into `/run/systemd/system`, which the real root's systemd runs just before the login screen, a console login or an emergency shell. The stop unit omits normal boot dependencies so emergency mode does not discard it; a boot-only `emergency.service` drop-in resets the console's text and keyboard modes before the maintenance prompt, since the console stays in graphics mode after the stop (see [The handoff to the desktop](#the-handoff-to-the-desktop)). `stop` ends only the splash's own processes, those systemd didn't start: in the root cgroup in the initramfs, and in `init.scope` in the real root, where systemd moves them as it starts. A `seatd.service` of the system's own, in its unit's cgroup, is left alone. The hook also masks Plymouth's boot splash in the real root for that boot (`plymouth-start.service`), since the plymouth package stays installed. When the real root's crypttab lists a volume that asks for its passphrase at boot (one without a key file, and not `noauto`), whose prompt the splash would cover, the late hook takes the splash down instead.

The splash's output goes to `/run/kaizian-splash/session.log` and `ui.log`, which survive into the real root; `kaizian.splash.debug` on the kernel command line adds sway's debug log to the first.

### Updating the boot image

The image carries copies of the hook's scripts and QML, and of the programs and libraries it runs, and mkinitcpio's pacman hook rebuilds it only for kernels, firmware and `/usr/lib/initcpio`. The splash's own files, `/etc/initcpio/*/kaizian-splash` and `/usr/share/kaizian/default/splash/`, are among the inputs `kaizian-boot-sync-initcpio` hashes after an update of Kaizian's system files (`91-kaizian-initcpio-rebuild.hook`), so every boot image is rebuilt when one of them changed. The real root's `stop` and the image it stops therefore come from the same release. Kaizian's own pacman hook, `default/libalpm/hooks/90-kaizian-boot-splash.hook` (shipped by the kaizian package), runs `kaizian-update-boot-splash` after an upgrade of a program the image copies from another package, sway, seatd or Quickshell, or of the `/usr/lib/libwlroots-0.20.so*` sway draws with, so Kaizian's build of it (below) reaches the image whenever it lands. The real root's `stop` asks the image's Quickshell where its progress bar is with the real root's `quickshell ipc`, so the two stay the same version. The libraries these programs load trigger no rebuild, as Plymouth's didn't; Kaizian rebuilds Quickshell for each Qt update, which brings Qt's changes along. Where the HOOKS baseline names `kaizian-splash`, `kaizian-update-boot-splash` rebuilds every boot image through `kaizian-boot-rebuild` (`mkinitcpio -P` where Kaizian manages no boot loader), and nothing elsewhere. The migration that brings the splash in builds the first image, once the splash's runtime is installed.

### Multiple GPUs

Stock wlroots 0.20 draws with pixman only on the first GPU in `WLR_DRM_DEVICES`: the copy to another GPU's displays needs a renderer that imports DMA-BUFs. Kaizian's `wlroots0.20` package carries the copy patch: pixman renders into shared memory, and every GPU copies only what changed into dumb buffers of its own, so nothing is read back from device memory. The runtime depends on that package and the migration installs it before switching login or rebuilding boot images.

## The login screen

greetd runs `default/splash/greeter` as the `greeter` user: Hyprland with `default/splash/greeter.lua`, which runs Quickshell on `ui/greeter.qml`. It runs Hyprland itself, not `start-hyprland`, whose restart after a crash comes up in safe mode without the greeter; greetd starts a new greeter instead. `ui/greeter.qml` draws the splash's window for one user, the eye, Alt+F8 and Tab, and the layout keyboard and Shift+Tab included, sends the password to greetd, which checks it through PAM, and asks greetd to start `default/splash/login-session` (Kaizian's Hyprland under uwsm, with its output in the journal) before Hyprland exits.

The keyboard layouts come from `layouts`, as at the boot splash (`greeter` exports them), and the layout keyboard switches them with `hyprctl switchxkblayout`. Left Alt + Right Alt, which switched a non-Latin layout at SDDM's greeter, switches only on the desktop now. As at the boot splash, the pointer shows only once it moves with the field up.

`kaizian-system-login` writes all of `/etc/greetd/config.toml`: the user the login screen signs in, and autologin (greetd's `initial_session`, run once a boot). Both kinds of session run under the `kaizian-login` PAM service (`etc/pam.d/kaizian-login`; `kaizian-system-login` names it only once it is installed, since greetd won't start if the service it names is missing), which sets `XDG_SESSION_TYPE=wayland` and `XDG_SESSION_DESKTOP=Hyprland` (`default/splash/login-session.env`) before `pam_systemd` registers the session, as SDDM did: greetd sets neither, and logind would record a `tty` session, whose idle state it takes from the VT. The installer turns autologin on for an encrypted install, where the LUKS prompt is the sign-in, and first-boot setup does so for one boot on an unencrypted one. `--from-sddm` carries SDDM's settings over on a machine that ran it; a pending first-boot autologin cleanup instead leaves greetd asking for login on the next boot.

Before greetd starts, `kaizian-system-wait-drm` (`etc/systemd/system/greetd.service.d/10-kaizian-wait-drm.conf`) waits for a GPU's own driver to replace simpledrm where it binds late, so neither kind of session starts Hyprland on a card that goes away under it.

After sleep, `kaizian-system-login-recover` (from drop-ins on systemd's sleep services) restarts the display manager when no session holds a local seat: a greeter or autologin that couldn't start while the sleep froze `user.slice` leaves greetd failed once systemd stops restarting it; SDDM stayed up without either (#19271).

## The handoff to the desktop

From the drive unlock to the desktop, the screen goes from the splash's last frame to the startup cover (`shell/startup-cover.qml`), which draws the splash's logo and bar where the splash did, without the console or a blank screen between them. Without autologin, the splash hands over to the login screen's window the same way; from there to the desktop the console still shows (see [Limits](#limits)).

First-boot setup (`kaizian-provision-owner`) ends on its own last frame instead, the finished icon in kmscon, and the first login keeps that on screen the same way. As setup finishes, `record_finished_icon` writes where kmscon drew the icon, in the console's pixels (`progress_icon_pixels`, with the cell kmscon logs that its font makes, since the console's size alone gives it only while the space left over is less than the rows), to `/run/kaizian-provision-owner/finished-icon`. `show_finished_icon` runs beside kmscon, gets the picture ready once that file appears, and the moment kmscon hands the console back (text mode, which comes well before kmscon exits) puts it in graphics mode again and paints the icon onto `/dev/fb0` in kmscon's colours, without the text beneath it; greetd leaves that mode as it is. It then saves the same picture as the new owner's `~/.local/state/kaizian/setup-cover.png`. While that file exists, in the boot setup ran in, uwsm's `env.d/10-kaizian` sets `AQ_SPLASH_ADOPT`, so the owner's Hyprland adopts the painted picture and holds it as below, and `kaizian-launch-shell` moves the file into the session's runtime directory and has the startup cover show it in place of the logo and bar, then reveal the desktop as usual. The launcher takes the file at the session's first shell, so later logins adopt nothing and get the ordinary cover. Without a 32-bit `/dev/fb0` the size of kmscon's console, as on a first boot with displays of different sizes, nothing is painted, saved or adopted: the console shows until Hyprland's first frame, and the cover is the ordinary one.

### Progress

After Enter, the splash's bar eases out towards 70% over 4.4 seconds. Once the unlock succeeds it slows from its pace to rest at 65%, or where it already is after a slow unlock, over 1.1 seconds, so it is at rest when the splash stops about a second later. Before ending the splash, `stop` asks its Quickshell where the bar is, through Quickshell's IPC (`IpcHandler` `splash`, `progress()`, whose socket is in the splash's runtime directory under `/run/kaizian-splash`, so the real root can reach it), and writes the answer to `/run/kaizian-splash-progress`: the bar's value, or `none` where the splash showed no bar, as when nothing was unlocked. That costs about 0.1 seconds of the stop, a cold `quickshell` client, while the splash still draws; in the initramfs, whose busybox has no `timeout`, it can't ask. Quickshell's IPC has no version check, so a real root's `quickshell` from another build can fail to ask, which leaves no value.

The startup cover reads the file once. Its bar starts at rest at that value and runs on towards 95%, which only the reveal passes: when the shell is ready it fills the bar, fades out and quits. With `none` it shows no bar, and without the file it starts empty, as the splash's bar does after Enter. The login screen's PAM service (`etc/pam.d/greetd-greeter`) removes the file, since a login from there has no splash bar to continue; `/run` goes at reboot.

### The picture

- **The console stays in graphics mode.** In the real root, the splash's seatd keeps the initramfs as its root, whose `/dev` switch_root moved away, so as sway goes it most likely cannot reopen `/dev/tty1` to put the console back in text mode: the console stays in graphics mode, with its keyboard off. With `text_mode = false` in `[terminal]`, which `kaizian-system-login` writes, Kaizian's greetd leaves the console in that mode for the greeter and every session instead of switching it to text (a greetd without the key ignores it). It still clears the console, so whatever shows of it is blank, and the greeter's output goes to the journal (`kaizian-greeter`), as the session's does, rather than onto it. A console login (`getty`) and the emergency shell reset the console through `TTYReset=yes`; the greeter's and the desktop's Hyprland take it through logind.
- **The display stays lit.** The last close of a DRM device puts the kernel console's picture back (`drm_lastclose`), and the stop closes the splash's. `kaizian-splash-hold.service` (`default/splash/hold`), which the late hook pulls in from `graphical.target` alone, opens every non-NVIDIA card the splash's sway has open just before the stop, drops DRM master if its own open made it the master, and lets go once logind holds them all for a session, whose compositor keeps them open from there: the greeter's or the desktop's Hyprland, a second or two after the stop. It skips NVIDIA DRM devices so sway's exit runs `drm_lastclose` cleanly before Hyprland modesets. It lets go 20 seconds after the stop at the latest, and at once when the display manager stops or isn't there (`BindsTo=display-manager.service`); a console login, rescue or emergency boot doesn't start it. It logs to the journal as `kaizian-splash-hold`.
- **Hyprland takes over the last frame without a modeset.** Kaizian's aquamarine, with `AQ_SPLASH_ADOPT=1` in the compositor's environment, adopts a display that is already lit in the mode Hyprland wants, picture and all. It also sends no empty (SDR) HDR metadata where the kernel holds none, as Hyprland commits on displays that support HDR, since i915 and amdgpu modeset for it. It adopts whatever is lit, so the variable is set, for the greeter's Hyprland and for the desktop session, only while the holder still holds, when the picture is the splash's: `/run/kaizian-splash-hold/adopt` exists from the stop until the first session takes a display, and `greeter` and uwsm's `env.d/10-kaizian` set the variable only while it does, so the splash's last frame goes to whichever comes first, the login screen or the desktop. A session started from the login screen doesn't get it: the console is back by then. The first login after first-boot setup gets it too, for the picture setup paints (above).
- **Hyprland keeps it until the next window is up.** On a display it adopted, Hyprland holds the adopted picture until a layer with the namespace `misc:startup_hold_layer` names is opaque, for 5 seconds at most: the startup cover's (`overlay:kaizian-background`, `default/hypr/looknfeel.lua`) in the desktop session, the greeter's window (`overlay:kaizian-splash`, `greeter.lua`) at the login screen. Displays it didn't adopt start as usual.
- **No cursor.** Hyprland shows its own cursor as soon as it starts, over the held picture, so the desktop session sets `cursor:hide_at_startup`: no cursor until the client under the pointer sets one or the pointer moves. The startup cover sets a blank one before its window shows (Quickshell's `WlrLayershell.cursorShape`), so the cursor first shows on the desktop. The greeter starts with `cursor:invisible` instead.
- **No zoom.** Hyprland's `monitorAdded` animation would zoom a display's first frames in over the held picture, so the desktop session turns it off, for displays plugged in later too; the greeter has no animations.

## Limits

- **The splash's root.** After switch_root the splash's processes keep the deleted initramfs as their root until the stop, and with it the image's sway, Qt and Quickshell in memory. The console-free handoff relies on that, so it stays as it is for now; giving the splash the real root needs the console's mode handled another way first.
- **From the login screen to the desktop.** When the greeter's Hyprland exits, logind switches the console back to text mode and the kernel's console takes the display, before greetd starts the session, so a blank console shows briefly between the two. The holder covers only the splash's handoff, to the desktop or to the login screen.
- **10-bit and wide-gamut monitor rules.** The splash's sway draws 8-bit SDR, so it leaves `max bpc` at 8 and the colorspace at its default. A monitor rule with `bitdepth = 10` or `cm = "wide"` changes them, which the kernel applies only with a modeset, so that display goes black once at the handoff.
- **A key file that can't be read.** systemd-cryptsetup asks for the passphrase on the console when a volume's key file can't be read (a USB stick that isn't plugged in), and the late hook can't foresee that, so the prompt is hidden under the splash and the boot waits there; Escape doesn't help in the real root, where the console keeps its keyboard off. Plymouth showed such prompts. A boot-only drop-in that orders `kaizian-splash-stop.service` before `systemd-ask-password-console.service` and pulls it in, with `TTYReset=yes` as `emergency.service` has, would fix it, once tested on hardware.

## Colors

The boot splash, the login screen, and the shutdown icon take only their colors from the theme. `kaizian-theme-set` runs `kaizian-theme-set-splash`, which resolves `splash_background`, `splash_foreground`, `splash_accent` and `splash_error` from `colors.toml` (falling back to `background`, `foreground`, `accent` and `red`) and hands them to `kaizian-theme-set-splash-colors`. That runs as root under a passwordless sudoers rule for `wheel` and exactly four six-digit hex arguments (`etc/sudoers.d/kaizian-theme-splash`), and writes the credential on the ESP for the boot splash (`loader/credentials/kaizian-splash.cred`, which systemd-stub hands the initramfs as `/.extra/global_credentials/kaizian-splash.cred`), then `/var/lib/kaizian/login/shutdown.png` (rendered by `kaizian-theme-set-splash-icon` as the 180×180 Kaizian mark shaded in five horizontal bands from the accent on black) and `/var/lib/kaizian/login/colors` for the login screen. The ESP credential is unauthenticated on purpose — including under Secure Boot — because the initramfs caps the read at 4 KiB and parses only those four `#rrggbb` color keys, with Tokyo Night's defaults standing in for anything else. `kaizian-theme-set-splash` skips the write when that file already holds the colors and the shutdown icon is in place, so the writer adds a line to `colors` when the ESP's copy or the shutdown icon did not take them, and the next theme change tries again. A user outside `wheel` changes none of them. The root image sets its theme before there is an ESP to write to, so a new install's first boot draws the splash's default colors and `kaizian-provision-first-run` writes the theme's at the first login.

## Where Plymouth still runs

Plymouth draws the shutdown splash, the Kaizian icon on black shaded from the theme's `splash_accent` (`/var/lib/kaizian/login/shutdown.png`, falling back to `default/plymouth/shutdown.png`), from its own shutdown units: they start it as the login screen stops, it takes the display once the desktop session lets go of it, and it follows the shutdown into the initramfs. `shell/services/ShutdownCover.qml` fades into that same file before handing displays over so the transition to Plymouth has no color shift or icon jump.

A systemd initramfs has no `run_hook`, so the hook cannot run in one: Apple Silicon's baseline keeps Plymouth, in that same look, for the unlock prompt, and no theme changes it. The ISO builds no pre-built UKI for an image with the hook, so a new install shows the splash from its first boot.

Plymouth's progress bar keeps its own pace: 90% in 4 seconds, filling to 100% as it quits. The splash's comes to rest at 65% for the startup cover to go on from ([Progress](#progress)), so the two differ by platform.
