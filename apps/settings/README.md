# Settings

One window for every Kaizian setting and the machine underneath it: Hyprland,
keybindings, themes and the lock screen, alongside Wi-Fi, Bluetooth, disks,
processes and packages. Open it from the launcher (Settings) or with
`kaizian-settings`; `kaizian-settings <page>` opens it on a page (`pointer`,
`displays`, `lockscreen`, ...), or turns the open window to it.

It is an ordinary application, not part of the shell: its own Quickshell
instance (`qs -p /usr/share/kaizian/settings`), drawn in the shell's theme
through links to the shell's Commons and Ui modules, in a window Hyprland
decorates like any other. Kaizian floats and centers it with a window rule in
`~/.config/hypr/kaizian-look.lua`; change or remove it there.

It is OmaControl by Tobias Wiking (<https://github.com/twiking/omacontrol>, MIT),
renamed for Kaizian and adapted to Debian: the Packages page runs on dpkg and apt,
Apps removes with `apt purge`, updates go through `kaizian-update`, and the news
feed and the online plugin catalog are gone.

- **Find anything.** Type "blur" or "border" and every setting that touches it
  appears with its current value, whatever file it normally lives in.
- **Undo.** Anything you changed is marked, and goes back one setting at a time
  or all at once.
- **Keyboard first.** Arrows or `j`/`k` move, `h`/`l` change a value,
  `Alt`+arrows change page, `/` searches, `Esc` closes.

## Lockscreen

The Lockscreen pages are where Kaizian's lock screen (the `org.kaizian.lockscreen`
plugin) is set: the design, favorites and rotation, the unlock animation, clock,
wallpaper blur and dim, size and motion, clips and the unlock clip, the password
field, screen blanking and power buttons, fingerprint and security-key sign-in, the
boot screen, and how Lockscreen Settings opens. Lockscreen Settings, the lock
screen's own window, is for the parts that are drawn: browsing designs with live
previews, the visual designer, the code editor and boot screen designs. The lock
screen keeps its settings on its own `shell.json` entry, so both always agree.

## Everything in the menu

The sections below follow the sidebar, top to bottom.

<table>
<tr>
<td width="50%" valign="top">
<b>Overview</b><br>
Opens on what needs you: a partition filling up, a peripheral about to run
out of battery. The switches you reach for daily — night light, do not
disturb, stay awake, dictation. And what is waiting to update.
</td>
<td width="50%" valign="top">
<b>Network</b><br>
The connection you are on and how it is doing: addresses, signal, channel,
traffic, ping to the router, and a warning when something else is crowding
the channel. Join another network, share this one as a QR code, run a speed
test, pick the Wi-Fi band and DNS provider, and see the hosts file.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Bluetooth</b><br>
Connected devices with their battery, the ones you have paired, and
everything nearby. Connect, pair and forget, and let other devices find
this one.
</td>
<td width="50%" valign="top"></td>
</tr>
</table>

### Experience

<table>
<tr>
<td width="50%" valign="top">
<b>Appearance</b><br>
Theme, font and text size, and wallpaper, each picked from previews. Plus
branding: the text or image on the screensaver and the About screen.
</td>
<td width="50%" valign="top">
<b>Effects</b><br>
Blur, shadows and the glow around the focused window, down to every knob
Hyprland has for them.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Bar</b><br>
Position, transparency, which widget the centre is anchored on, and which
widgets sit left, centre and right — moved, added, disabled and spaced out.
Pocket: which widgets the bar's drawer holds behind its mark, and which of
the icons applications put on the bar are hidden.
</td>
<td width="50%" valign="top">
<b>Windows</b><br>
Gaps, borders, rounding, snapping, opacity, dimming and animations. The
tiling layout — dwindle, master or scrolling — and how each one splits. And
window groups: the tab bar's height, titles, rounding and gradients.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Workspaces</b><br>
Bind an application to a workspace or a display, open it there in the
background, floating, pinned or fullscreen, start it when you log in, keep
the screen awake or hide it from screen sharing. And set up the workspaces
themselves: name, display, layout, kept when empty, borderless.
</td>
<td width="50%" valign="top">
<b>Keyboard</b><br>
Layouts, variant, options and repeat rate, with one keyboard allowed to
differ from the rest. Browse every keybinding you have, add your own, turn
Kaizian's off and put them back, with no Lua. And your <code>~/.XCompose</code>
sequences as a list you can add to and remove from.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Mouse & touchpad</b><br>
Sensitivity, acceleration, focus follows mouse, natural scrolling, tap to
click, two-finger right click, disable while typing and scroll speed — and
one device can differ from the rest.
</td>
<td width="50%" valign="top">
<b>Sound</b><br>
Volume and mute for output and input, and which device each one uses.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Displays</b><br>
Resolution, refresh rate, scale, rotation, variable refresh, HDR where the
display supports it, mirroring, brightness, and which screens are on — plus
the arrangement, dragged into the shape they are on the desk. Settings follow
the screen rather than the socket, so a display you have configured keeps
what it was given when you plug it back in.
</td>
<td width="50%" valign="top"></td>
</tr>
</table>

### System

<table>
<tr>
<td width="50%" valign="top">
<b>Power</b><br>
The battery's charge, health and charge cycles, and the power profile to run
at on battery and plugged in.
</td>
<td width="50%" valign="top">
<b>Idle & Lock</b><br>
How long before the screensaver starts and the screen locks, and the
animation shown at start-up and while unlocking.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Security</b><br>
Which incoming connections the firewall lets in, from where, and what is
listening behind them. Set up a fingerprint reader, a FIDO2 key or the SSH
server.
</td>
<td width="50%" valign="top">
<b>Storage</b><br>
What is holding the space, every mount and how full it is, swap, the drive's
SMART health, and your snapshots. Mount a stick, or take a snapshot.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Processes</b><br>
Per-core CPU, memory, load, what is heaviest right now, and every process as
a tree. End something without leaving for a terminal.
</td>
<td width="50%" valign="top">
<b>Date & Time</b><br>
The timezone, and whether the clock is synchronised — with a resync when it
is not.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>About</b><br>
What this machine is — model, CPU, GPU, memory, disk, kernel, compositor —
as one block you can copy into a bug report. When it was last updated, and
the release channel it follows: stable, test or dev.
</td>
<td width="50%" valign="top"></td>
</tr>
</table>

### Apps & Packages

<table>
<tr>
<td width="50%" valign="top">
<b>Default Apps</b><br>
The browser, file manager, terminal, editor and coding agent everything else opens. One
you have not installed yet is set up the first time you pick it.
</td>
<td width="50%" valign="top">
<b>Apps</b><br>
Every application in the launcher, with its version, the workspace it opens
on, whether it starts at login and what it is the default for. Make a new
web app or terminal app, or uninstall one.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Packages</b><br>
What is installed, what is waiting, and how much it weighs — Debian,
backports and local packages together. Open a package for why it is here and what needs it,
remove one or several at once, and update everything in one press.
</td>
<td width="50%" valign="top">
<b>Plugins</b><br>
Your shell plugins and the ones built into Kaizian: switch them on and off,
update them, remove them, and add one from a git URL.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<b>Usage</b><br>
Where your coding agent's rate limits stand, what it spent over the last
week, and which models it went to.
</td>
<td width="50%" valign="top">
<b>Configs</b><br>
Settings for Herdr, tmux and Neovim, written into their real configs, with a
way into the rest of each file for anything the page does not cover.
</td>
</tr>
</table>

## How it writes

Your config files are never parsed and rewritten, since that is how a settings
app eats someone's setup. Instead:

- **Hyprland settings** are applied live with `hyprctl eval` and written where your
  own files set them: the value is changed on that line, comment and all, and a
  setting none of your files has goes into a marked block at the end of `input.lua`
  or `looknfeel.lua`. Window rules, devices and displays go to a file of Settings'
  own, `~/.config/hypr/kaizian-settings.lua`, loaded by one `require` line in your
  `hyprland.lua`.
- **Keybindings** live in a marked block in `bindings.lua`. Everything outside
  the markers is copied through untouched.
- **Everything else**, meaning Herdr, tmux and Neovim, is edited one value at a
  time, in place, keeping the comment attached to the line it belongs to.

Overview, Storage and Processes write nothing at all. They report, and where
there is something to *do* they hand off to the command that owns it — the same
`kaizian-toggle-nightlight` the bar uses, `udisksctl` for a mount, `kaizian-snapshot`
for a snapshot. Wi-Fi, the default output and moving bar widgets go through
`kaizian-network-wifi`, `kaizian-audio-output-set-default` and `kaizian-bar` the
same way. That is why those pages cannot disagree with the bar.

Before the first write to any file you could have written yourself, a copy is
kept beside it as `<file>.kaizian-settings.bak`. Every write is checked in the
format's own terms, with `herdr config check`, by compiling the Lua, or by
applying the tmux option, and rolled back if it fails.

## Requirements

`jq` is required; everything else is part of Kaizian. A page whose tool is
missing says so instead of failing. Nothing here needs root, and nothing is
installed on your behalf.

## License

MIT, see [LICENSE](LICENSE).
