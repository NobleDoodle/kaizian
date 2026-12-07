# System: Environment, Toggles, Hardware, and Updates

Read this before setting environment variables or changing idle, power, language, network, audio, security, or update behavior.

## Environment Variables and Shell Setup

- Shell aliases, functions, and exports for terminals go in `~/.bashrc`. Updates never overwrite it.
- Variables the whole desktop should see go in a file in `~/.config/uwsm/env.d/` (e.g. `~/.config/uwsm/env.d/20-mine`, with `export NAME=value` lines). They take effect at the next login. These files run before the desktop starts, so a shell error in one sends the user back to the login screen: keep the syntax plain, and tell the user that moving the file out of `env.d` undoes it.
- Kaizian's own session defaults (`TERMINAL=xdg-terminal-exec`, `EDITOR="omarchy-launch-editor --inline"`, and so on) are in `$OMARCHY_PATH/default/uwsm/default`; override them in `env.d` rather than editing `~/.config/uwsm/default`.

## Toggles

```bash
kaizian toggle idle [stay-awake|allow-idle|status]   # Keep the machine awake (Super+Ctrl+I)
kaizian toggle notification silencing                # Do not disturb
kaizian toggle nightlight                            # Warm the screen now
kaizian toggle screensaver                           # Screensaver on idle
kaizian toggle suspend                               # Suspend in the system menu
kaizian toggle crash-capture                         # "Process crashed" notifications
kaizian crash mute <program> [on|off]                # ...for one program only
```

A scheduled night light needs hyprsunset running from login: set the profiles in `~/.config/hypr/hyprsunset.conf`, add `o.launch_on_start("hyprsunset")` to `~/.config/hypr/autostart.lua`, then `kaizian restart hyprsunset` to start it now.

## Language, Region, and Time

```bash
kaizian language [<code>|list]     # Display language of Kaizian and its apps
kaizian region formats [<code>|list|default]  # How dates, times, numbers, and units are written
kaizian menu timezone              # Pick the timezone
kaizian weather location --set <place>
```

## Power and Sleep

```bash
kaizian powerprofiles list
kaizian powerprofiles set [autodetect|ac|battery] [power-saver|balanced|performance]  # Remembered per power source
kaizian hibernation setup          # Or: kaizian hibernation remove
```

Idle and lock timing is in [`shell.md`](shell.md).

## Network, Bluetooth, and Audio

Network and Bluetooth panels are on Super+Ctrl+N and Super+Ctrl+B, and `nmtui` works for anything they don't cover.

```bash
kaizian dns [Cloudflare|Google|DHCP|Custom]
kaizian network band [auto|2.4|5|6]          # Pin the Wi-Fi band
kaizian network password <interface>         # Print the Wi-Fi password
kaizian network speedtest [down|up]
kaizian bluetooth power <on|off|toggle>
kaizian audio output switch                  # Next output, keeping mute
kaizian audio input mute
kaizian restart audio|bluetooth|wifi|trackpad   # When one gets stuck
```

## Security

```bash
kaizian setup security fingerprint     # Fingerprint for sudo, polkit and the lock screen (not ported yet: it installs with pacman)
kaizian setup security fido2           # Security key for sudo and polkit
kaizian setup security sshd            # SSH server, firewall, and an authorized key
kaizian setup security ssh-agent
kaizian remove security <fingerprint|fido2|sshd|sudoless-docker>
kaizian sudo passwordless [MINUTES|permanent|--disable]
kaizian drive password                 # Change the disk encryption password
```

These are interactive: run them in a terminal the user can see.

## Updates, Snapshots, and Recovery

Kaizian updates with apt. `omarchy update` and `omarchy channel` are Omarchy's pacman flow and are not ported: don't run them. Every apt run takes a Snapper snapshot before and after and adds it to the Limine menu, so a bad update boots back from there. The desktop itself (`/usr/share/omarchy`) comes with the Kaizian image.

```bash
sudo apt update && sudo apt full-upgrade   # System update, in a terminal the user can see
kaizian snapshot create               # Or: kaizian snapshot restore
kaizian kernel [list|set <kernel>]    # Kernel Limine boots by default
kaizian update firmware
kaizian setup factory reset           # Back to a fresh install (destructive; confirm with the user first)
```

## AI Agents and Dictation

- `kaizian default agent <name>` picks the coding agent that `kaizian agent` and the bar's agents panel use. Personal rules for every agent go in `~/.agents/AGENTS.md` (`kaizian agent instructions --edit`).
- `kaizian agent account list|add|use` manages Claude, Codex and Grok subscription accounts; `kaizian models use best <text|image|video|music>` runs the recommended open model of that kind on this machine.
- `kaizian agent resume set [--agent <name>] [--session <id>|--continue] [--dir <path>] [--prompt <text>|--prompt-file <path>]` arms a one-shot resume that reopens the coding agent on the next login and disarms itself automatically (`status` inspects it, `off` cancels it). Pass `--session <id>` when you know your current session/conversation ID, `--continue` to rejoin the latest session in `--dir` (supported for `agy`, `claude`, `codex`, `pi`, `opencode`, and `kilo`), or omit both to open a fresh session with a concrete handoff prompt; if the agent needs another reboot, arm it again. On encrypted disks, unattended reboots also need Passwordless Login (`omarchy-setup-security-passwordless-login --active` checks it; never enable it without the user's go-ahead).
- Dictation is Alt+Space, or hold Right Alt to talk; `kaizian default dictation <superwhisper|voxtype|hex>` picks the backend. Superwhisper installs a `superwhisper` skill of its own for its settings.
