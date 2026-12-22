# Lockscreen Settings

Kaizian's lock screen: dozens of designs, from minimal to animated, typing-reactive and
video clips that play as you unlock; Lockscreen Settings to preview and switch between them; a
visual designer and a code editor for designs of your own; unlock animations; a matching
boot screen for the disk unlock prompt. Unlock with your password, a fingerprint
or a FIDO2 security key. Colors and fonts follow the Kaizian theme. Poster is the design out
of the box.

Its settings are on the **Lockscreen** page of Kaizian's Settings window (`kaizian-settings
lockscreen`); Lockscreen Settings is for picking and making designs and the boot screen.

Lockscreen Settings, with the designer and the code editor, is an application
window of its own (`kaizian-lockscreen`, in the app launcher): it tiles, floats with a title
bar, minimizes to the dock and is in Alt-Tab. The side panel stays a panel over the desktop.
Both look the way Hyprland makes windows look: its corner rounding, border, window opacity
and blur, as Settings > Windows and Effects set them.

It is Lock Screen Explorer by SirJul1337
(<https://github.com/SirJul1337/omarchy-lock-explorer>, MIT), renamed for Kaizian and
adapted to Debian. It is Kaizian's lock screen: the shell trusts it with the session lock
and sign-in (`capabilities` in `manifest.json`) because Kaizian's packages install it.

## Commands

```sh
kaizian-lockscreen [page]           # Lockscreen Settings, on a page: styling, animation, boot, designer...
kaizian-shell lock explore          # the side panel or Lockscreen Settings (Opens as)
kaizian-shell lock explorePanel     # the side panel
kaizian-shell lock exploreFull      # Lockscreen Settings
kaizian-shell lock openDesigner     # the visual designer, in Lockscreen Settings
kaizian-shell lock designs          # every design, as JSON
kaizian-shell lock setDesign poster
kaizian-shell lock previewDesign split
kaizian-shell lock status           # everything the lock screen knows, as JSON
```

In Lockscreen Settings, `?` lists every key it takes; `O` switches between Lockscreen Settings and the side
panel, on the same design. The window is laid out as Settings is, and follows its size: up to three
columns of designs (the size slider in the key bar, or Ctrl with + and - or the wheel, sets how big
they are), and where it is narrow the preview column and then the page rail fold to tabs at its
edges (`[` and `]` bring them in). The settings are saved on this plugin's entry
in `~/.config/kaizian/shell.json`, with a copy in `~/.config/kaizian/lockscreen.json`.

## Sign-in methods

- **Fingerprint**: enroll with `fprintd-enroll`; the lock screen listens as soon as it comes up.
- **Security key**: install `libpam-u2f`, enroll a key, then run `bash extras/setup-fido2.sh`
  from this folder. It writes `/etc/pam.d/kaizian-lock-fido2`, the only part that needs root;
  `--remove` takes it out again.

## Boot screen

The boot screen stays Kaizian's own until you pick another in Lockscreen Settings (`B`) or on the
Settings page. Picking one rebuilds the initramfs with `update-initramfs` after a password
prompt; picking Kaizian again restores Kaizian's splash.

## Something wrong?

```sh
bash ~/.config/kaizian/plugins/org.kaizian.lockscreen/extras/doctor.sh
```

checks the install: that this plugin is enabled and answers `kaizian-shell lock`, the
packages the designs use, and the sign-in PAM files.
