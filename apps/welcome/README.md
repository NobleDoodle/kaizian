# Kaizian Welcome (alpha)

The first-login walk through the default apps: browser, file manager, terminal, shell, editor, media
player, image viewer, AI agent and dictation, then Tailscale (set up or removed with `kaizian-setup-tailscale`). A standalone Quickshell app like Settings (`qs -p /usr/share/kaizian/welcome`,
started by `kaizian-welcome`), with a launcher entry and no bar widget.

- `bin/welcome-state` reads the current defaults and what is installed (read-only JSON). The
  default apps the Setup menu has a group for are that group's entries, read through Settings'
  helper as the Settings window reads them; a new entry in the menu is a new card here.
- Every choice runs the same command the Setup menu uses (`kaizian-default-browser`,
  `-files`, `-terminal`, `-shell`, `-editor`, `-agent`, `-dictation`); one that needs installing
  opens a terminal for the password, and Welcome waits until the choice has taken.
- First login opens it once (the first-run welcome step, `install/user/first-run/welcome.sh`); finishing writes
  `~/.local/state/kaizian/welcome-done`. `kaizian-welcome` opens it any time.
- `LockupStacked.qml` and `LockupRow.qml` are the Kaizian mark with the full wordmark, in the
  active theme's accent and text colors. They are generated: after changing the artwork, run
  `branding/kaizian-art qml-lockup stacked > apps/welcome/LockupStacked.qml` and
  `branding/kaizian-art qml-lockup row > apps/welcome/LockupRow.qml`.
