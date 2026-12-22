# Kaizian Shell: Bar, Widgets, and Idle

Read this before changing the status bar layout, notifications, built-in
widgets, or idle/lock behavior. Writing a new plugin or widget, or the QML of
a cloned one, follows the kaizian-make-plugin skill.

The bar, dock, notification daemon, settings panel, and assorted overlays all
run inside a single long-running Quickshell process (logged in the journal as
`kaizian-shell`). The `kaizian-shell` command is its IPC client.

```
~/.config/kaizian/shell.json             # User overrides: bar, plugins, idle
~/.config/kaizian/plugins/<plugin-id>/   # User-owned shell plugins
$KAIZIAN_PATH/config/kaizian/shell.json  # Canonical defaults
```

The shell hot-reloads `shell.json` on save — no restart needed for layout
changes. `idle.screensaver` and `idle.lock` are seconds since user idle began.

**Commands:** `kaizian restart shell`, `kaizian refresh shell`

## Bar Layout

Use the `kaizian bar` group to move and manage widgets:

```bash
kaizian bar position [top|bottom|left|right]
kaizian bar background [opaque|none|cycle]
kaizian bar move kaizian.clock --section right
kaizian bar put kaizian.keyboard-layout --after kaizian.clock   # Add a widget
kaizian bar set kaizian.clock format "dddd h:mm AP"             # A widget's own option (here a 12-hour clock)
kaizian bar get kaizian.clock format
kaizian bar reset                                               # Back to the built-in bar
kaizian toggle bar [on|off]                                     # Hide or show it (on hides)
```

For layout edits beyond what the commands cover, edit the bar configuration
in `~/.config/kaizian/shell.json`; it hot-reloads on save.

`bar.layout` has five sections, in the order they run along the bar: `left`,
`centerBegin`, `center`, `centerEnd`, and `right`, plus `tray`, drawn inside
the tray's drawer. `center` is a box in the middle of the bar whose widgets
are centered as one group; `centerBegin` and `centerEnd` hang off its two
edges. Put a widget beside the clock in `centerBegin` or `centerEnd`, not in
`center`, or the clock moves off center.

## Dock

The dock shows on every workspace. As it comes (`first-app`), it is out while the workspace is empty and hidden until the pointer reaches its edge once the workspace has a window; `always` keeps it out and `hidden` keeps it hidden. `off` turns it off. Its pinned apps are desktop ids (`dock.pinned` in `shell.json`):

```bash
kaizian dock position [top|bottom|left|right]
kaizian dock visibility [always|first-app|hidden|off]
kaizian dock pin org.gnome.Nautilus
kaizian dock unpin org.gnome.Nautilus
kaizian refresh dock                 # back to the default settings and pinned apps
```

## Customizing Built-In Plugins and Widgets

To customize a built-in bar widget, never edit `$KAIZIAN_PATH/shell/plugins/`.
Clone it into the user plugin directory instead:

```bash
kaizian plugin clone kaizian.clock
# Edit ~/.config/kaizian/plugins/<username>.clock/; saved changes reload automatically.
```

Cloning switches the bar to the cloned copy (e.g. `<username>.workspaces`),
which is yours to edit and survives updates. Follow the kaizian-make-plugin
skill for the QML you write in it.

Saving a file anywhere under `~/.config/kaizian/plugins/` reloads plugin code
automatically. If a change somehow fails to apply, force a reload with
`kaizian-shell shell reloadPlugins`.

## Idle and Lock

Set `idle.screensaver` and `idle.lock` in `~/.config/kaizian/shell.json`,
in seconds since user idle began. Example: "lock after ten minutes" means
setting `idle.lock` to `600`.

## On Kaizian

- The bar is **Buoybar** (`io.github.nobledoodle.buoybar`), a floating bar; `kaizian bar ...`
  edits its layout like the stock bar's. `kaizian bar reset` goes back to Kaizian's built-in
  bar, not Kaizian's; Kaizian's layout is in the Kaizian repository's `chroot/defaults.sh`.
- **Pocket** (`org.kaizian.pocket`) is the bar's one drawer: the widgets in its `members` stay
  hidden until the pointer is on it. Tuck a widget away by dragging it onto Pocket, or with
  `kaizian bar set org.kaizian.pocket members '["kaizian.tray","kaizian.tailscale"]' --json`.
  The tray has no chevron drawer here: every tray icon shows in the tray, and the tray sits
  in Pocket. Hide one icon with `kaizian bar set kaizian.tray hidden '["<item id>"]' --json`.
- **Settings** is an application, not a bar widget: `kaizian-settings` opens it,
  `kaizian-settings <page>` opens a page (`displays`, `pointer`, `lockscreen`, `idle`, ...).
- The **lock screen** is Lockscreen Settings (`org.kaizian.lockscreen`, a clone of
  `kaizian.lock`, design Poster): `kaizian-shell lock status`, `kaizian-shell lock designs`,
  `kaizian-shell lock setDesign <id>`, and its page in Settings.
- Other Kaizian plugins: `org.kaizian.runner` (Super+Space, or a Super tap after `kaizian menu keys swap`), `kaizian.msn-ctrl` (mission
  control), `org.kaizian.theme-sync` (app theming), `kaizian.localsend`.
- Ids beginning `kaizian.` are reserved for Kaizian's own plugins (the built-ins and the
  packaged ones under `$KAIZIAN_PATH/plugins`); the shell rejects any other plugin that uses one.
- If a plugin answers "Function not found" after its files changed, `kaizian restart shell`.
