# Automation Hooks

Read this before setting up scripts that run on system events (theme changes,
updates, boot, low battery, etc.).

Hooks live in `~/.config/kaizian/hooks/<name>.d/` — one directory per event,
holding any number of independent scripts. Install with
`kaizian hook install <name> <script>` (copies the script in and makes it
executable). The runner also executes a flat `~/.config/kaizian/hooks/<name>`
file first, if one exists.

```
~/.config/kaizian/hooks/
├── battery-low.d/          # Low battery (percentage in $1)
├── font-set.d/             # After font change (font name in $1)
├── post-boot.d/            # After the desktop starts
└── theme-set.d/            # After theme change (theme slug in $1)
```

Example hook script:
```bash
#!/bin/bash
THEME_NAME=$1
echo "Theme changed to: $THEME_NAME"
# Add custom actions here
```

Omarchy's two package hooks, `post-update.d` and `pre-refresh-pacman.d`, belong to its pacman update and never run on Kaizian. To run something after every apt transaction, that is an apt hook: a `DPkg::Post-Invoke` line in a file in `/etc/apt/apt.conf.d/` (root's: show the user the file and ask first; Kaizian's own snapshot hook is `/etc/apt/apt.conf.d/` too).
