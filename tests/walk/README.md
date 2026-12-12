# The 2G walk

Every System Menu row and Settings page, on a fresh install of the current tree in a
throwaway VM. Never on a real desktop: `run.sh` runs every safe menu action and restores
the account's settings between them.

## Automated part

1. Build the ISO from the commit under test and install it in the throwaway VM
   (`tests/vbox-test.sh install`, then sign in once).
2. On the server, serve the repo tarball as for the VM checks and start the receiver:
   `tests/walk/receive.py /var/tmp/kz-walk` (port 8766; the VM reaches it as 10.0.2.2).
3. In the VM, from a console logged in as the desktop user, with the session's environment
   (`pid=$(pgrep -n -f kaizian/shell)`, then `env -i $(tr '\0' '\n' < /proc/$pid/environ | grep -E '^(HOME|USER|PATH|XDG_|WAYLAND_|HYPRLAND_|DBUS_|KAIZIAN_)')`):
   `WALK_IN_THROWAWAY_VM=1 WALK_UPLOAD=http://10.0.2.2:8766/ tests/walk/run.sh all`

`inventory.py` sorts the 416 menu rows: `conditions` evaluates every `when`, `checked` and
`disabled` (a missing command or a syntax error is a bug even when the row looks right);
`actions` runs the 181 action, toggle and launch rows (never one that ends, locks or suspends the session) with a screenshot each; `settings`
opens the 41 Settings pages. Results: `results.tsv`, one line per check, verdict `ok`,
`WARN` (new journal errors), `HANG` (still running after the timeout; often a window that
stays, so check the shot) or `FAIL`.

## By hand

What the script cannot judge or must not run:

- the screenshots: does each panel, page and app look right, in the current theme;
- the 8 power rows (lock, screensaver, suspend, hibernate, log out, reboot, firmware, shut down);
- the 80 install and 69 remove rows: a sample of each kind (apt, backports, vendor repo,
  release file, agent, web app) per run, then remove it again;
- the 4 provider submenus and the 74 submenus: open each and see it fill;
- anything that needs hardware the VM lacks (Wi-Fi, Bluetooth, fingerprint, brightness,
  battery, a second display), which moves to the bare-metal install.
