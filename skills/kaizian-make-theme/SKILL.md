---
name: kaizian-make-theme
description: >
  Make a new Kaizian theme from a look, mood, or inspiration: a colors.toml palette that every app's colors are generated from, and two to four wallpapers downloaded (never drawn), in ~/.config/kaizian/themes/<slug>/, checked with kaizian agent look theme and then applied. Also covers what a theme shared as a git repo may ship. Use when asked to make, create, or design a theme or color scheme. Switching to, tweaking, or forking an existing theme, backgrounds for one, and fonts belong to the kaizian skill. Triggers: make a theme, new theme, custom theme, color scheme, palette, theme inspired by, publish a theme.
---

# Making a Kaizian Theme

A theme is a directory in `~/.config/kaizian/themes/<slug>/` (the slug becomes the name: `tea-house` shows as "Tea House") with two things in it:

- `colors.toml`, the palette. Kaizian generates every app's colors from it when the theme is applied: terminals, btop, Hyprland borders, Neovim, VS Code, the shell, the keyboard backlight, and the rest (from `$KAIZIAN_PATH/default/themed/*.tpl`). Don't write those files; a file the theme ships replaces the generated one, so write one only to override it. (Stock themes ship `neovim.lua` and `vscode.json` because each names a published Neovim or VS Code color scheme of the same name, and `preview.png`, its picture in the theme picker. A new theme leaves the first two out; the picture is the optional step 5, never drawn by hand. The boot splash and the login screen take their colors from `colors.toml`, with nothing to ship.)
- `backgrounds/`, two to four wallpapers named `1-<name>.jpg`, `2-<name>.jpg`, and so on, each at least 1920x1080.

1. Copy the `colors.toml` of a stock theme with the same `mode` (dark or light) from `/usr/share/kaizian/themes/` and change its values. It must keep every key: `mode`, `accent`, `selection`, `muted`, `background`, `dark_background`, `darker_background`, `lighter_background`, `foreground`, `dark_foreground`, `light_foreground`, `bright_foreground`, `red`, `yellow`, `green`, `cyan`, `blue`, `magenta`, `orange`, `brown`, and `bright_` versions of red through magenta. Keep body text readable: `foreground` on `background` at 7:1 contrast or more, `accent` and the colors at 3:1 or more.
2. Download photographs or artwork for the backgrounds. Never draw them with ImageMagick or code: generated scenes come out as blurry blobs. Wallhaven's API searches wallpapers by short tag and needs no key; `categories=100` keeps to general images (no anime), and `+` joins words:

   ```bash
   mkdir -p /tmp/candidates && cd /tmp/candidates
   for q in lantern+night misty+temple paper+lantern; do
     curl -s "https://wallhaven.cc/api/v1/search?q=$q&categories=100&purity=100&atleast=1920x1080&ratios=landscape&sorting=relevance" \
       | jq -r '.data[:4][].path'
   done | while read -r url; do curl -sLO "$url"; done
   ```

   Use one or two words per query, and change the queries until the results fit. Then look at all the candidates at once, with each file's name under it, and pick by eye. Numbers like brightness can't tell a lantern from a cartoon:

   ```bash
   magick montage -font "$(fc-match -f '%{file}' sans)" -label '%f' /tmp/candidates/* -resize 480x270^ -gravity center -extent 480x270 -geometry +4+4 -tile 4x -depth 8 -quality 85 /tmp/candidates.jpg
   ```

   Open `/tmp/candidates.jpg` and look at it (a JPEG, so a sheet of thirty stays small enough to view). Copy the two to four that fit the theme's mood and colors into `backgrounds/` as `1-<name>.jpg`, `2-<name>.jpg`, and so on.
3. Look at the result before calling it done. `kaizian agent look theme ~/.config/kaizian/themes/<slug>` draws the theme as a desktop (the first background, the bar, a terminal and a window in its colors) without applying it, checks the palette's keys and contrast and the backgrounds' size, and prints the image's path. Open the image, fix every problem it lists and any color that clashes with the background, and run it again until it's clean.
4. When done with the theme, run `kaizian theme set "Name of new theme"`.
5. Optional: the theme's picture. Without one the theme picker and Settings show its first background, which is fine for a theme of one's own. Take it when the user asks for a preview or is going to share the theme; otherwise offer it in one line once the theme is done, and leave it out if they don't want it.

   ```bash
   kaizian theme preview <slug>
   ```

   This starts a new account's real Kaizian desktop in a sandbox, out of sight, with the same four windows every built-in theme's picture has (editor, btop, terminal, Files), and writes `preview.png` (1920x1080) into the theme, replacing one that is there. It doesn't touch the running desktop, its theme or the user's files, and nothing of theirs is in the picture but btop's name for the processor. It takes about three minutes, so give the command a timeout of ten. Open the picture and look at it: text that is hard to read there is hard to read on the desktop, so fix `colors.toml` and take it again. Take it again too after any later change to the palette or the first background.

   If it fails, it says why and where its logs are (it needs a GPU with an open driver, so not NVIDIA's alone). Tell the user and leave `preview.png` out. Don't put a screenshot of their desktop, a picture from `kaizian agent look theme` or a drawn one in its place.

## What a Theme Installed From a Repo May Not Contain

A theme the user wrote by hand in `~/.config/kaizian/themes` is unrestricted, as
are Kaizian's own themes. From a theme cloned by `kaizian theme install`, Kaizian
drops only what runs code: any `*.lua` (Hyprland requires a theme's
`hyprland.lua` and `gum_env.lua` at login, Neovim loads `neovim.lua` at startup),
the terminal configs `alacritty.toml`, `foot.ini`, `ghostty.conf` and
`kitty.conf` (each names the program the terminal launches), and `vscode.json`
(names a VS Code extension to install). Those are regenerated from `colors.toml`
through `$KAIZIAN_PATH/default/themed/*.tpl`, and named on stderr.

Everything else a cloned theme ships is kept, including `btop.theme`,
`chromium.theme`, `helix.toml`, `keyboard.rgb` and `shell.toml`.
Kaizian tells a cloned theme from the user's own by the `.git` directory a clone
leaves behind.

## On Kaizian

Themes use the same format as Omarchy's, with two additions to check after `kaizian theme set <slug>`:
Theme Sync carries the palette into browsers, GTK and Qt apps (look at one, such as
Nautilus), and the lock screen (Lockscreen Settings, Poster by default) follows the theme's
colors. Kaizian's own themes (`kaizian`, `joyful`, `verdant`, `scotch`) are good models
alongside the built-in ones.
