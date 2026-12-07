# Kaizian Welcome (alpha)

The first-login walk through the default apps: browser, terminal, shell, editor, AI agent
and dictation. A standalone Quickshell app like Settings (`qs -p /usr/share/kaizian/welcome`,
started by `kaizian-welcome`), with a launcher entry and no bar widget.

- `bin/welcome-state` reads the current defaults and what is installed (read-only JSON).
- Every choice runs the same command the Setup menu uses (`omarchy-default-browser`,
  `-terminal`, `-shell`, `-editor`, `-agent`, `-dictation`); one that needs installing
  opens a terminal for the password, and Welcome waits until the choice has taken.
- First login opens it once (Omarchy's first-run welcome step, patch 18); finishing writes
  `~/.local/state/kaizian/welcome-done`. `kaizian-welcome` opens it any time.
