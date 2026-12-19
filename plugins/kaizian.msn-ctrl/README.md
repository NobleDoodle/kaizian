# Workspaces

![Workspaces: your wallpaper, a frosted strip of spaces, and the current space's windows laid out as they are tiled](preview.png)

A macOS-style overview for [Kaizian](https://github.com/NobleDoodle/kaizian). Open it and your desktop becomes your own wallpaper, a frosted strip of spaces along the top, and the windows of the current space laid out exactly as they are tiled. Hover a window to see its title; click one to go to it. It runs inside the existing `kaizian-shell` process as a third-party plugin: no separate daemon, privileged installer, or Hyprland plugin to compile.

Workspaces is a redesigned fork of [Mission Control](https://github.com/rmacy/omarchy-mission-control) by Ryan Macy (MIT), whose window model, space management, bar widget, and Alt-Tab switcher it builds on. See [What is different from Mission Control](#what-is-different-from-mission-control) and [Credits](#credits).

## Features

- **Your wallpaper is the backdrop.** Nothing of the desktop or the bar shows through.
- **A full-width frosted strip of spaces** over a blurred copy of the wallpaper, in your theme's background color, with each space drawn as a small picture of that desktop.
- **Windows drawn as they are tiled.** The selected space appears at its real layout, scaled to fit: every window bare, at its real position and size, with Hyprland's rounding. A tall terminal stays tall; a floating window stays where you put it.
- **Overlapping windows fan out on a floating space.** On a workspace in Floating mode, windows that overlap are spread apart so each is seen whole, shrunk only as much as the stage needs; the opening hand-over carries each one from its real place to its fanned one. A few overlaps are pushed apart from where the windows stand; a pile (a cascade of new windows) goes into centred rows in the order the windows stand, whichever leaves them larger. A window that opens or closes while the overview is up makes the others glide (240 ms) to their new places, keeping the order they stand in. Tiled spaces, and floating ones where nothing overlaps, are drawn exactly as they are.
- **Titles on hover.** A window's title appears in the same bar the space cards use, on hover or when you select it with the keyboard.
- **A hand-over, not a fade.** Opening keeps the overlay invisible until every window has a capture and the wallpaper has decoded, then stands each card exactly on its window (wearing Hyprland's own border) and shrinks it into place. Closing reverses it. The whole motion takes about 190 ms in and 130 ms out.
- **Outlines that match your windows.** The focused space and the selected window wear Hyprland's own active-window border: its `border_size`, every color stop and the angle of a gradient `col.active_border`, and corners on the same `rounding` / `rounding_power` curve, laid out with Hyprland's own gradient and corner formulas. Unfocused space cards use its inactive border color. All of it is read from Hyprland, so it follows theme switches.
- **Space switches animate like your desktop.** Changing the shown space in the overview moves the stage with Hyprland's own `workspacesIn` / `workspacesOut` animation: the same style (slide, slidevert, fade, slidefade, with any direction or percentage), speed, bezier curve, `gaps_workspaces`, and `workspace_wraparound` direction rule, re-read on every config reload. A disabled animation is an instant switch here too.
- **Previews on a 30 fps beat** instead of running live, which keeps the overlay from redrawing the whole screen every frame.
- **Space management.** Drag to reorder, create, remove, and rename spaces; drag a window onto a space card to send it there.
- **A bar spaces widget** that shows exactly the spaces that exist, in one of four styles (numbers, dots, pills, or lines) or hidden, chosen from a settings panel in the overview, plus an **Alt-Tab switcher** with a live preview of every window you have (all workspaces, all monitors, the minimized ones), ordered by Hyprland focus history.
- Uses Kaizian's active colors, typography, and application icons, and restores your normal Hyprland configuration when disabled or removed.

## What is different from Mission Control

- The window grid is gone. The selected space is drawn at its real tiled layout instead, and arrow keys move between windows by position.
- The backdrop is your wallpaper rather than a dimmed copy of the desktop, and the strip is full width and frosted.
- Opening and closing are a hand-over from and back to the real windows, about 20% faster than Mission Control's motion.
- Three-finger swipe **down** goes to the space the overview is showing, like `Enter`, instead of just closing.
- The overview follows the desktop's workspace: if it changes while the overview is open (for example with your own three-finger sideways swipe binding), the overview shows the new space.
- Five upstream bugs are fixed: the wallpaper missing from the space cards on Kaizian 4.0.4, a white flash when closing, a Hyprland crash from the Alt-Tab script calling methods on expired keybind handles, window activation being undone when the overlay closed, and generic icons in Alt-Tab and the overview (a plugin without the `menu` kind never receives the shell's app library, so desktop entries are now read directly).
- It has its own identity (`kaizian.msn-ctrl`), IPC targets, layer namespaces, and state files, so it never shares state with Mission Control.

## Requirements

- Kaizian 4.0 or newer (developed and tested on 4.0.4)
- Hyprland 0.55 or newer with Lua configuration (tested with 0.55.2 and 0.56.2), including the `hyprctl` client that ships with Hyprland
- Quickshell 0.3 or newer (Kaizian's `kaizian-shell` host process; tested with 0.3.1)
- Hyprland support for `hyprland-toplevel-export-v1` and foreign-toplevel management; both are present in stock Kaizian
- Qt Multimedia (`qt6-multimedia`) for shared video wallpaper frames, and Qt Quick Effects (part of `qt6-declarative`) for the blurred strip; both ship with Kaizian
- Bash and coreutils `realpath`, used by the bundled `bin/background-source` wallpaper helper
- A POSIX `sh`, used only by the serialized teardown command chain
- `notify-send`, used only on the binding-registration failure path

No build step, downloaded artifact, native binary, Node package, Python package, or runtime setup is required. Every dependency above ships with a stock Kaizian installation.

## Install

Workspaces ships with Kaizian, in the `kaizian-plugins` package, and the shipped bar layouts place its widget. There is nothing to install.

Its id, `kaizian.msn-ctrl`, is in the `kaizian.*` namespace the shell reserves for Kaizian's own plugins: the shell accepts it from the packaged plugins folder, and from a copy of the same plugin in `~/.config/kaizian/plugins/kaizian.msn-ctrl/`, which then takes the packaged one's place (the way to try a development checkout). `kaizian plugin add` refuses the namespace, so the plugin cannot be added from a URL under this id.

The plugin ships no install hooks, requires no elevated privileges, and never edits shell configuration itself. If it was disabled, `kaizian plugin enable kaizian.msn-ctrl` turns it back on; Kaizian records the plugin and optional bar-widget placement in your shell configuration. It delivers the overview, the bar spaces widget, and the Alt-Tab switcher together.

The single overlay entry point, `Overlay.qml`, hosts both surfaces. They are mutually exclusive: opening the overview dismisses the Alt-Tab switcher, and starting an Alt-Tab switch closes the overview.

## Use: the overview

Open the overview with:

- `Control + Up`
- Three-finger swipe up

Go to the space it is showing with a three-finger swipe **down**. `Control + Down`, `Escape`, or `Q` close it and return you to the space you opened it from.

| Input | Action |
|---|---|
| Mouse hover, arrow keys, **H/J/K/L** | Select a window (the arrow keys move by position in the layout) |
| Click or `Enter` | Focus the selected window |
| Click a space | Preview that space |
| Double-click a space | Switch to that space |
| Drag a space | Reorder spaces; Hyprland IDs are renumbered to match |
| Space `+` button | Create and switch to a persistent space |
| Space `×` button | Remove a space and move its windows to its neighbor (with three spaces or more) |
| Space `Edit` button | Edit the space name inline; `Enter` saves and `Escape` cancels |
| `Control + Left` / `Control + Right` | Preview the adjacent space while the overview stays open |
| `Shift + Left` / `Shift + Right` | Reorder the selected space |
| Drag a window onto a space card | Move only that window to the space; the view and focus stay put |
| `Shift + 1` through `Shift + 9` | Move the selected window to that space |
| `1` through `9` | Preview that numbered space when present |
| `Tab` / `Shift + Tab` | Select next / previous window |
| Window close button | Ask the application to close that window |
| Gear at the top left, or `S` | Open the bar settings panel (below) |

The plugin registers its shortcuts and gestures at runtime. If any of them replaced one of yours, disabling or removing the plugin reloads Hyprland so your own mapping returns.

**Sideways swipes.** Workspaces does not bind three-finger *sideways* swipes itself. If your own Hyprland config switches workspaces with them, the overview follows the desktop: it shows whichever space becomes active while it is open, and a swipe down then stays there.

**Closing returns you to where you opened it.** `Escape`, `Q`, and `Control + Down` restore the window that was focused when the overview opened, which is Hyprland's behavior when a layer surface closes. Use a swipe down, `Enter`, or a double-click to go somewhere else.

Workspaces remembers managed spaces in `~/.local/state/kaizian/omission-spaces.json` and custom names in `~/.local/state/kaizian/omission-space-names.json`. Names follow their space when positions are reordered and appear in the dynamic Kaizian bar. It supports ten spaces on each monitor, numbered 1 through 10, matching Kaizian's workspace conventions (Hyprland's own IDs are 11 through 20 on the second monitor, and so on).

**There are always at least two spaces on every monitor.** When only one is in use, the lowest free one is kept beside it, empty. It is a real Hyprland workspace, so `Super + Tab`, `Super + 2`, a sideways swipe, and a click on the bar all reach it. It goes away when two other spaces are in use or saved, and comes back when they are not. With two spaces left, the `×` button is hidden. There is nothing to turn on, and no window is moved or renumbered to make room.

### Desktop thumbnails and wallpapers

Each space card composes Hyprland's real window geometry with captured client surfaces, so tiled and floating windows appear where they actually live. Space cards take a snapshot when the overview opens, and the selected space's windows refresh on a shared 30 fps beat. At most 12 windows of the selected space are captured.

Wayland's toplevel export omits compositor-only decorations and layer-shell surfaces, so the cards include wallpaper, window placement, sizes, and content, but not the Kaizian bar, shadows, or notification layers.

Static wallpaper paths come from Kaizian's current-background state link. When `mpvpaper` is active, the plugin reads its local `/proc` command line, selects the process targeting the overview monitor (or `*`), and uses that existing local video file for the space cards through one shared, muted, looping Qt Multimedia decoder. With a video wallpaper the overview's backdrop is a plain theme-colored ground and it fades in instead of handing over, since there is no still image to stand the windows on. Remote, relative, missing, and non-regular wallpaper paths are rejected. No frame is downloaded, transcoded, or written to disk.

## Bar widget

The plugin also ships a bar widget, `Workspaces`. Instead of always painting workspaces 1-5, it renders the union of the overview's saved spaces and the workspaces Hyprland currently has (up to space 10), and never fewer than two, so the bar grows and shrinks with the overview. Each bar shows its own monitor's spaces. Occupied and focused spaces keep the stock styling, vertical bars are supported, and clicking a space focuses it.

The plugin service is the single owner of `~/.local/state/kaizian/omission-spaces.json`. The overview and every bar instance bind directly to that service's normalized ID array, so create, remove, or reorder updates are synchronous and cannot diverge across independent file watchers.

### Placing the widget

The plugin never edits `~/.config/kaizian/shell.json` or `bar.layout` itself. Bar-widget placement is explicit and user-controlled, and it is performed by Kaizian's own plugin commands:

```bash
kaizian plugin enable kaizian.msn-ctrl --section left --after kaizian.menu
```

`--section` accepts `left`, `center`, or `right`, and the position can be pinned with `--index N`, `--before <widget-id>`, or `--after <widget-id>`. Equivalent shell IPC calls also exist:

```bash
kaizian-shell shell putBarWidget kaizian.msn-ctrl '{"section":"left"}'
kaizian-shell shell moveBarWidget kaizian.msn-ctrl '{"section":"right"}'
```

This is Kaizian's workspace indicator. The built-in `kaizian.workspaces` widget it once sat beside is gone; a bar that still named it is given this one in its place (migration 0010).

### Styles and hiding

Open the overview and click the gear at the top left of the strip, or press `S`. The panel sets, for every bar at once:

- **Show on the bar.** Turn it off to hide the indicator; the overview and the Alt-Tab switcher keep running. The hidden widget takes no space on the bar.
- **Style.** Each tile previews its style with your theme's colors:
  - **Numbers**: the original look, numbers with the focused space as a glyph, custom names in place of numbers.
  - **Dots**: 8 px dots; the focused space grows into a 16 px accent pill over 90 ms. This is the design of [Workspace Dots](https://github.com/voyagen/oma-dots) by Voyagen.
  - **Pills**: numbers (or names) in rounded badges; the focused badge is filled with the accent color, empty spaces are outlined.
  - **Lines**: short bars; the focused one is longer and accent colored, empty spaces fainter.
- **Spaces.** **1–5** always shows at least five, **1–10** always ten, **Dynamic** from 1 to the highest space in use.

A new install starts on **Pills** and **Dynamic**, shown; a missing or unknown value falls back to the same.

With the panel open, `1` to `4` or the arrow keys pick a style, `Space` or `Enter` shows or hides the indicator, and `S`, `Q`, or `Escape` close the panel. A click outside the panel closes it too. Dots and lines show custom names as tooltips.

The choice is saved by the plugin service in `~/.local/state/kaizian/omission-settings.json` (`{"barStyle": "dots", "showBarSpaces": true}`) and applied to every bar immediately. It can also be set from a script:

```bash
kaizian-shell kaizian.msn-ctrl-state barStyle lines
kaizian-shell kaizian.msn-ctrl-state showBarSpaces false
```

## Use: the Alt-Tab switcher

The switcher is bound to the two chords it intentionally replaces:

- `Alt+Tab`: open the switcher and select the next window
- `Alt+Shift+Tab`: open the switcher and select the previous window

| Input | Action |
| --- | --- |
| `Tab` / `Right` | Advance to the next window |
| `Shift + Tab` / `Left` | Move backward |
| `Up` / `Down` | The nearest window in the row above or below |
| `Enter` | Go to the selection |
| `Escape` | Cancel |
| Release `Alt` | Go to the selection (the panel is gone about 50 ms later) |
| Move the pointer over a card | Select it (a pointer that only rests there does not) |
| Click a card | Go to that window |
| Click outside the panel | Cancel |

**What it shows.** Every window you have, most recently used first, so the current window leads and one `Alt+Tab` reaches the one before it: windows on every workspace of every monitor, on special workspaces (labeled Scratchpad), and the minimized ones (labeled Minimized). Picking a window on another workspace or monitor takes you there; picking a minimized one restores it to the workspace it left, focused and on top, through `kaizian-window restore`. Hidden (grouped behind another), unmapped, and non-input clients are left out. At most 256 are presented.

**Only this workspace.** The setting `altTabOnlyThisWorkspace` (off by default) narrows the switcher to the windows of the workspace you are on plus the minimized ones. It is a key of the plugin's entry on the bar in `~/.config/kaizian/shell.json`, declared in the manifest's schema, so the bar's widget settings show it; Settings > Windows > Alt-Tab has the same switch (`kaizian-settings` setting `alttab-this-workspace`). With the widget off the bar there is no entry to keep it in, and it reads as off.

**Scratchpad windows.** The setting `altTabScratchpads` (on by default), kept and declared the same way, with its switch beside the other in Settings (`alttab-scratchpads`): off, windows on special workspaces are left out, the minimized ones apart. Opened from a scratchpad, the switcher still shows that scratchpad's own windows.

**Previews.** Each card is a capture of its window through Hyprland's toplevel export, refreshed 15 times a second while the switcher is up, over the window's title, its application's name and icon. Cards wrap into centered rows, each preview as wide as its window is; with many windows the previews shrink, and past that the grid scrolls. Windows on other workspaces and minimized windows capture like visible ones (checked on Hyprland 0.55.2). A window Hyprland cannot export shows its application icon instead, after 150 ms without a frame. The selected card is framed in the theme's accent color.

**It looks as your windows do.** The panel's and the cards' corners are Hyprland's `decoration:rounding`. The panel's background is the theme's menu background at Hyprland's `decoration:active_opacity`, times 0.72 when `decoration:blur:enabled` is on (Hyprland then blurs behind the panel, through a layer rule the plugin registers) and 0.96 when it is off. The selected card is drawn at the active window opacity and the others at `decoration:inactive_opacity`. All four are read again after every config reload and each time the switcher opens, so a change made with `hyprctl` or in Settings shows the next time it comes up.

The selected client is found again by its stable ID before it is focused, so a window that dies mid-switch is skipped. Client-controlled titles are rendered as plain text, and class-based fallback icons accept theme-icon identifiers only. Client shortcut inhibitors are respected, so Alt-Tab stays inside a VM, remote desktop, or game while it owns shortcuts.

**It goes as soon as Alt does.** Releasing Alt picks the selection and closes the switcher, about 50 ms later on the laptop: release binds on `Alt_L` and `Alt_R` in the switcher's submap see it. They are `transparent`, which in Hyprland 0.55 is what lets a release bind fire after another key (Tab) was pressed while Alt was held; Hyprland 0.55 also has no `hl.is_key_down` to poll, which is all the upstream switcher relied on, so there it stayed open. A quick tap of Alt+Tab switches to the previous window and leaves nothing open, also when the release reaches the shell before the opening does. Inside the submap Esc, Enter and the arrow keys ignore modifiers, since Alt is down the whole time.

**It is up at once.** The switcher's layer surface is kept between uses rather than made for each one: parked on the background layer, under every window, empty and taking no input, it moves to the overlay layer when Alt-Tab opens. (It is first made a moment after the shell starts, and again when the switcher opens on another monitor.) Measured on a 1920x1080 laptop (Hyprland 0.55.2, Quickshell 0.3.0), from the IPC call that opens it: the first frame after 23 to 31 ms and every preview in after 45 to 75 ms, where making the surface each time took 35 to 50 ms and 40 to 95 ms. `kaizian-shell shell call kaizian.msn-ctrl switcherStatus x` reports the last opening's figures under `timing`.

## Capability disclosure

Kaizian shell plugins are unsandboxed. This plugin loads a persistent `service`, a single `overlay` (which hosts both the overview and the Alt-Tab switcher), and a `bar-widget` inside `kaizian-shell`.

The service:

- Owns `~/.local/state/kaizian/omission-spaces.json`, `~/.local/state/kaizian/omission-space-names.json`, and `~/.local/state/kaizian/omission-settings.json`, and renumbers Hyprland workspace IDs to match managed spaces. It never writes to `~/.config/kaizian/shell.json` or `bar.layout`; bar-widget placement happens only through Kaizian's own plugin commands when you run them.
- Registers the `Control+Up` and `Control+Down` shortcuts and the three-finger swipe-up and swipe-down gestures at runtime through `hyprctl eval`. The bindings run fixed `kaizian-shell -q shell …` command lines through Hyprland's `exec_cmd`. This replaces any three-finger vertical gestures you configured, until the plugin is disabled.
- Registers one Hyprland layer rule (`hl.layer_rule`) that turns off Hyprland's fade for the overview's own layer namespace, `omission`, so the hand-over is not washed out by a second animation, and one for the Alt-Tab switcher's namespace, `omission-switcher`, that turns the fade off and asks for blur behind what it paints above 0.3 alpha.
- Reads `decoration:active_opacity`, `decoration:inactive_opacity`, and `decoration:blur:enabled` with one read-only `hyprctl -j --batch` at start, after a config reload, and when the switcher opens.
- Reads `~/.config/kaizian/shell.json` (and watches it) for two keys on its own bar entry, `altTabOnlyThisWorkspace` and `altTabScratchpads`. It never writes the file.
- Keeps saved spaces, and the spare ones that make two on every monitor, alive while they are empty, with persistent `hl.workspace_rule` entries set at runtime through `hyprctl eval`. They are built only from workspace numbers and validated connector names, withdrawn when a space is no longer kept, and cleared by the reload when the plugin is disabled.
- Intentionally replaces the configured `Alt+Tab` and `Alt+Shift+Tab` chords while enabled, with owner-guarded Hyprland Lua callbacks and a temporary switcher submap, release binds on `Alt_L` and `Alt_R` inside that submap only (plus bounded Alt-state polling where Hyprland offers `hl.is_key_down`, from 0.56), and coalesced navigation.
- Invokes fixed `kaizian-shell` IPC methods on `kaizian.msn-ctrl`: `advance`, `move`, `commit`, and `cancel` (Alt-Tab), and `activateDisplayed` (the swipe-down gesture).
- Tears down through one serialized `sh -c` chain (Alt-Tab cleanup, then host cleanup, then exactly one final `hyprctl reload` that restores configured bindings), with no fixed sleep and no independent second cleanup process.
- Uses `notify-send` only if binding registration fails after bounded retries.

The overlay reads Quickshell's native Hyprland toplevel model and drives workspace renumbering and window moves with `hyprctl eval`. After you activate a window or space it sends a fixed `hl.dsp.focus(...)` expression, built only from a validated hexadecimal window address or a workspace number, over Hyprland's IPC socket through Quickshell's own `Hyprland.dispatch`, once Hyprland reports the overlay's layer closed. On startup and after a config reload it runs one read-only `hyprctl --batch` to read `general:border_size`, `general:col.active_border`, `general:col.inactive_border`, `decoration:rounding`, `decoration:rounding_power`, `general:gaps_workspaces`, and `animations:workspace_wraparound` for the outlines, corners, and space-switch motion, and one read-only `hyprctl -j animations` for the workspace animation's style, speed, and curve. For desktop thumbnails it executes the bundled `bin/background-source` helper, a read-only Bash script that inspects local process metadata under `/proc` and the Kaizian current-background state link and canonicalizes wallpaper candidates with coreutils `realpath`. It also loads the current wallpaper image file. Neither the overlay nor the helper performs network requests, privileged commands, package installation, or filesystem writes.

The bar widget renders from the same in-process service and writes nothing. Clicking a space sends one `hl.dsp.focus(...)` expression (two when the bar is on a monitor without focus), built only from a workspace number and the monitor's validated connector name, through Quickshell's `Hyprland.dispatch`; no shell is involved.

Runtime commands, exactly as shipped: `hyprctl` (`eval`, `reload`, read-only `--batch`es of `getoption` calls, and read-only `-j animations`); `kaizian-window restore <address>` (a minimized window picked in Alt-Tab, its address checked to be hexadecimal); `kaizian-shell` (invoked by the registered Hyprland bindings and by the generated Alt-Tab Lua); the bundled `bin/background-source` script (Bash through `/usr/bin/env`, using coreutils `realpath`); `sh -c` (the serialized teardown chain only); and optional failure-path `notify-send`. All of them ship with a stock Kaizian installation, and none requires root privileges, downloads, or network access. Every one is launched with `PATH` pinned to the root-owned `/usr/local/bin:/usr/bin:/bin`, so a directory earlier in the `PATH` the shell inherited cannot stand in for any of them.

## Limits

- Developed and tested on one 1920x1080 laptop display at scale 1. Fractional scaling and multi-monitor setups have not been exercised beyond what the code path allows.
- The overview targets the monitor that was focused when it opened.
- Scrolling layouts, where windows can sit off-screen, have not been tried.
- Closing with `Escape`, `Q`, or `Control + Down` returns you to the space you opened from (see above).

## Recovery

If a compositor or shell crash interrupts a switch or leaves the temporary submap engaged:

```bash
hyprctl dispatch 'hl.dsp.submap("reset")'
hyprctl reload
kaizian restart shell
```

Inspect configuration errors with `hyprctl configerrors`.

## Update or remove

```bash
kaizian plugin update kaizian.msn-ctrl
kaizian plugin remove kaizian.msn-ctrl
```

Updating replaces the whole plugin: overview, bar widget, and Alt-Tab switcher together. Disabling or removing reloads Hyprland, so your configured `Control+Up` mapping, the swipe gestures, and the original `Alt+Tab` and `Alt+Shift+Tab` chords all return. Kaizian removes this plugin's bar-widget entry while leaving every other widget and layout entry untouched. The two state files under `~/.local/state/kaizian/` remain so a reinstall preserves spaces and names; remove them yourself only if you want to discard that state.

## Development and verification

Repository tasks use [mise](https://mise.jdx.dev/):

```bash
mise run check
```

`check` is fully noninteractive: the model and generated-Lua tests, the QML security tests, strict QML diagnostics, an isolated invisible Quickshell construction smoke, manifest validation, and coverage gates (at least 90% line, branch, and function coverage on the executable model logic). It never changes the active desktop.

The suites under `tests/live/` are inherited from Mission Control 4.0.0 and **inject real key and pointer events into your running session**, so they need explicit opt-in and must not be run while you use the desktop. The Alt-Tab smoke is unchanged. The overview's visual suite predates Workspaces's redesign and has not been re-run against it, so treat it as a starting point rather than a guarantee.

```bash
WINDOW_SWITCHER_LIVE_TEST=1 mise run test-live
OMISSION_VISUAL_ALLOW_ACTIVE_SESSION=1 mise run visual-test   # inherited; not re-verified
```

Install a local checkout through the same plugin path used in production:

```bash
kaizian plugin add "file://$PWD" --enable --yes
```

Live window pixels are provided directly by Hyprland's capture protocol to Quickshell. The plugin does not save previews to disk or send them over the network.

## Credits

Workspaces is derived from [Mission Control](https://github.com/rmacy/omarchy-mission-control) by Ryan Macy (MIT), taken at commit `cca9ad6`. The window model, space management, bar widget, wallpaper helper, and Alt-Tab switcher are his work, and the fixes listed above were found while building on it. Thank you.

The bar's Dots style follows [Workspace Dots](https://github.com/voyagen/oma-dots) by Voyagen (MIT): its dot and pill sizes, spacing, and 90 ms motion.

## License

[MIT](LICENSE). Copyright © 2026 NobleDoodle, © 2026 Ryan Macy for the code this derives from, and © 2026 Voyagen for the Dots style.
