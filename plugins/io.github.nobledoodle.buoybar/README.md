# Buoybar

A floating Kaizian bar. It is a clone of the built-in `kaizian.bar` that sits
off every screen edge like a window does:

- **Gap**: Hyprland's `general:gaps_out` on every anchored edge. The exclusive
  zone covers only the bar itself, so windows sit the same gap below it.
- **Rounding**: `decoration:rounding` + `general:border_size`, the radius
  Hyprland gives a window's outer border edge.
- **Border**: `general:border_size` wide, in the theme's `[hyprland]
  active-border` color (gradients included).
- **Opacity and blur**: filled like an inactive window. Its opacity is
  `decoration:inactive_opacity` x the inactive value of Kaizian's
  `default-opacity` window rule (read off a tagged window, 0.96 until one
  exists), so `[bar] background-alpha` no longer applies. Blur uses the same
  `decoration:blur` settings Hyprland uses for windows. The bar's transparent
  toggle still works.

Gap, border width, rounding and opacity are re-read on every Hyprland
`configreloaded`.

## Toasts and panels follow the window gap

Notification toasts, the panels bar widgets open (clock, audio, network,
power, plugin panels) and popup cards (so.den, tray menus) sit exactly where
windows do: `general:gaps_out` below the bar, and toasts `gaps_out` from the
right edge, flush with the bar and window borders. Two things make that work:

- The bar window is flush with its screen edges, like `kaizian.bar`'s, and the
  card sits `gaps_out` inside it (the gap stays click-through). Shell panels
  drop from the bar window's far edge, so they now clear the card.
- Buoybar sets the shell's `Style.gapsOut`, which Kaizian keeps at half of
  `gaps_out`, to the full value, and re-applies it after theme switches and
  Hyprland reloads. Every shell surface that keeps that gap from the screen
  edges (menus, pickers) uses the full value too. Switching to another bar
  gives the shell its own value back.

Popup cards (xdg-popups) measure from the bar's content strip, so Buoybar adds
the border width to the margin of each card that opens on it.

Buoybar runs with the same host access as the built-in bar: it does not
declare a `shell` property, so the host skips the sandboxed facade it gives
replacement bars and `shell` resolves to the real shell root. Widgets that
need the full host (so.den's tucked widgets, first-party panels) behave as
they do under `kaizian.bar`. First-party widgets get a `bar` facade that
forwards every host member (aliases and calls) except `barSize`.

Shell-level readers of `shell.bar.barSize` (notification toasts, keyboard
panel) get the bar's full footprint so they clear it; widgets still see the
content height through their `bar` object.

Blur stays inside the rounded card with this layer rule in
`~/.config/hypr/looknfeel.lua`:

```lua
hl.layer_rule({ match = { namespace = "kaizian-bar" }, ignore_alpha = 0 })
```

## Install

```
cp -a ~/Work/buoybar ~/.config/kaizian/plugins/io.github.nobledoodle.buoybar
kaizian-shell shell rescanPlugins
kaizian plugin enable io.github.nobledoodle.buoybar
kaizian-restart-shell
```

Restart the shell after switching bars: a hot swap to a replacement bar can
leave it empty until the next shell start.

The diff against the stock bar lives in
`~/Work/buoybar_assets/buoybar-vs-kaizian-bar.patch`; re-apply it after Kaizian
updates `shell/plugins/bar/Bar.qml`.
