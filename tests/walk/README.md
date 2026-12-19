# The 2G walk

Every System Menu row and Settings page, on a fresh install of the current tree in a
throwaway VM. Never on a real desktop: `run.sh` runs every safe menu action and restores
the account's settings between them.

## Automated part

1. Build the ISO from the commit under test and install it in the throwaway VM
   (`tests/vbox-test.sh install`, then sign in once).
2. On the server, serve the tree and the start scripts (`git archive` as
   `kaizian-walk.tgz`, with `walk.sh` and `settings-walk.sh`, on 127.0.0.1:8765) and start
   the receiver: `tests/walk/receive.py /var/tmp/kz-walk` (port 8766). The VM reaches both
   as 10.0.2.2 (`vbox-test.sh install` turns that on).
3. In the VM, on a console logged in as the desktop user (Ctrl+Alt+F2), with the desktop
   session running on the first:
   - the menu walk: `curl -fsS http://10.0.2.2:8765/walk.sh | bash`
   - the Settings walk: `curl -fsS http://10.0.2.2:8765/settings-walk.sh | bash`

   Each runs detached in the session's environment and uploads its results when done.
   Reset the VM to its fresh install between the two (`vbox-test.sh reset`).

`inventory.py` sorts the 487 menu rows: `conditions` evaluates every `when`, `checked` and
`disabled` (a missing command or a syntax error is a bug even when the row looks right);
`actions` runs the 241 action, toggle and launch rows (never one that ends, locks or suspends the session) with a screenshot each; `settings`
opens the 42 Settings pages. `settings-walk.py` drives every control on them with a real
pointer and keyboard (its docstring says what it checks); the Displays page stays by hand. Results: `results.tsv`, one line per check, verdict `ok`,
`WARN` (new journal errors), `HANG` (still running after the timeout; often a window that
stays, so check the shot) or `FAIL`.

## On a desktop whose session is locked or in use

`sway-walk.sh [page...]` runs the Settings walk on the machine it is on, in a headless sway
that hosts Settings (from the tree the script sits in), with a virtual keyboard held open
and the controls driven from the keyboard (`WALK_INPUT=keys`: Space, Left and Right on the
focused row; drags and the wheel are skipped). Settings still writes to the account and its
live Hyprland changes still reach the running session, so back up `~/.config` and
`~/.local/state/kaizian` first and put them back after. `WALK_LEAVE_ALONE="overview:Stay awake"`
names controls the walk must not touch. Results land in `~/settings-walk` as above.

## By hand

What the script cannot judge or must not run:

- the screenshots: does each panel, page and app look right, in the current theme;
- the 8 power rows (lock, screensaver, suspend, hibernate, log out, reboot, firmware, shut down);
- the 80 install and 69 remove rows: a sample of each kind (apt, backports, vendor repo,
  release file, agent, web app) per run, then remove it again;
- the 5 provider submenus and the 84 submenus: open each and see it fill;
- anything that needs hardware the VM lacks (Wi-Fi, Bluetooth, fingerprint, brightness,
  battery, a second display), which moves to the bare-metal install.
