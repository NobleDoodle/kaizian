# The walk

Every System Menu row and Settings page, on a test machine: a fresh install of the ISO on
real hardware, not a desktop someone uses. `run.sh` runs every safe menu action and restores
the account's settings between them; `settings-walk.py` drives every Settings control and
puts each back. Changes that outlive a restore are skipped and walked by hand.

## Automated part

1. Install the ISO from the commit under test on the test machine, sign in once, and copy
   the tree there: `KAIZIAN_LIVE=user@host tests/live-apply.sh` (or apply the stages you
   changed: see `tests/live-target.sh`). Snapper takes a snapshot before every stage.
2. Back up `~/.config` and `~/.local/state/kaizian` there, to a folder of the account's own.
3. On the test machine, as the desktop user (its console or SSH):
   - the menu walk: `bash ~/kaizian/tests/walk/walk.sh`
   - the Settings walk: `bash ~/kaizian/tests/walk/settings-walk.sh` (needs ydotoold:
     `systemctl --user start ydotool`)

   Each runs detached in the session's environment. Put the backup back after each.

`inventory.py` sorts the menu rows: `conditions` evaluates every `when`, `checked` and
`disabled` (a missing command or a syntax error is a bug even when the row looks right);
`actions` runs the action, toggle and launch rows (never one that ends, locks or suspends
the session) with a screenshot each; `settings` opens the Settings pages. `settings-walk.py`
drives every control on them with a real pointer and keyboard (its docstring says what it
checks); the Displays page stays by hand. Results: `results.tsv` in `~/walk` and
`~/settings-walk`, one line per check, verdict `ok`, `WARN` (new journal errors), `HANG`
(still running after the timeout; often a window that stays, so check the shot) or `FAIL`.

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
- the power rows (lock, screensaver, suspend, hibernate, log out, reboot, firmware, shut down);
- the rows `run.sh` skips on hardware (`hardware_skip`: updates, restores, the radios, DNS,
  the display scale, ...);
- the install and remove rows: a sample of each kind (apt, backports, vendor repo, release
  file, agent, web app) per run, then remove it again;
- the provider submenus and the other submenus: open each and see it fill.
