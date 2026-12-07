## On Kaizian

Kaizian runs Hyprland 0.55.2 (Debian trixie-backports) on the same Lua config. What that
changes is in [`kaizian.md`](kaizian.md) under *Hyprland 0.55*: `hyprctl keyword` doesn't
work on a Lua config (use `hyprctl eval 'hl.config({...})'`), dispatch takes a Lua
dispatcher (`hyprctl dispatch 'hl.dsp.focus({ direction = "l" })'`), a partial
`hl.monitor({...})` resets the fields it leaves out, and options added after 0.55 don't
exist (`hyprctl getoption` says "no such option").

- Kaizian's own look (gaps, border, corners) and the Settings window's float rule are in
  `~/.config/hypr/kaizian-look.lua`, required from `hyprland.lua` after Kaizian's defaults;
  the Super tap for kaizian-runner is `~/.config/hypr/kaizian-runner.lua`.
- The Settings window (`kaizian-settings`) changes Hyprland settings in your own
  `input.lua` and `looknfeel.lua` (inside a marked block when the key wasn't set yet), and
  writes window rules, devices and displays to `~/.config/hypr/omacontrol.lua`. Edits by
  hand and from Settings don't fight: Settings reads the live value.
- A resolution or scale chosen in Settings' Displays page is also saved in the monitor
  panel's store (`~/.local/state/omarchy/monitors/settings`), so both agree after a reload.
