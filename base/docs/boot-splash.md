# Boot splash and login screen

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

## greetd: the session, and getting back to it

`kaizian-system-login` writes all of `/etc/greetd/config.toml`: the user the greeter signs in,
and autologin (greetd's `initial_session`, run once a boot). Both kinds of session run under the
`kaizian-login` PAM service (`etc/pam.d/kaizian-login`; `kaizian-system-login` names it only once
it is installed, since greetd won't start if the service it names is missing), which sets
`XDG_SESSION_TYPE=wayland` and `XDG_SESSION_DESKTOP=Hyprland` (`default/splash/login-session.env`)
before `pam_systemd` registers the session: greetd sets neither, and logind would record a `tty`
session, whose idle state it takes from the VT. The installer turns autologin on for an encrypted
install, where the disk password is the sign-in, and first-boot setup does so for one boot on an
unencrypted one.

Before greetd starts, `kaizian-system-wait-drm` (`etc/systemd/system/greetd.service.d/10-kaizian-wait-drm.conf`)
waits for a GPU's own driver to replace simpledrm where it binds late, so neither kind of session
starts Hyprland on a card that goes away under it.

After sleep, `kaizian-system-login-recover` (from drop-ins on systemd's sleep services) restarts
the display manager when no session holds a local seat: a greeter or autologin that couldn't
start while the sleep froze `user.slice` leaves greetd failed once systemd stops restarting it.
