# Joyful

![Joyful Theme Preview](preview.png)

**A cozy Christmas palette for Kaizian.**

Deep pine-green surfaces (`#12281d`) with a deep maroon accent (`#842e36`),
plus tinsel gold, eggnog cream, holly green and a little sugar-plum pink.
Dark mode, warm and soft, no neon.

## Install

```bash
kaizian theme install https://github.com/NobleDoodle/omarchy-joyful-theme
```

## Contents

| Path           | What it is                                                      |
| -------------- | --------------------------------------------------------------- |
| `colors.toml`  | The palette Kaizian compiles into every app template            |
| `icons.theme`  | Icon theme name (`Yaru-red`)                                    |
| `hyprland.lua` | Joyful's Hyprland look (see below)                              |
| `backgrounds/` | Twenty-three Christmas wallpapers, 3840x2160 WebP              |
| `preview.png`  | Theme-switcher preview                                          |

## Palette

| Role       | Hex       | Role           | Hex       |
| ---------- | --------- | -------------- | --------- |
| background | `#12281d` | accent         | `#842e36` |
| foreground | `#ece3cf` | red            | `#cb626b` |
| selection  | `#2e4a3a` | yellow (gold)  | `#e2b85f` |
| muted      | `#617b6a` | green (holly)  | `#8fc077` |
| orange     | `#d68a54` | magenta (plum) | `#cf7f9c` |

Foreground on background is 12:1; every ANSI text color clears 4:1 on the background.

## Hyprland look

`hyprland.lua` gives Joyful its own window look while the theme is active:
maroon gradient borders, 3/6 px gaps, 12 px rounded corners, a light
translucency with blur (also behind the bar, menu and Apps grid), and soft
pop-in animations. Switching to another theme drops it again.

Kaizian never runs Lua from a theme it cloned, so after `kaizian theme install`
this file is left out and your own look stays. To use it, read it first, then
install a local copy without the git metadata:

```bash
cp -r ~/.config/kaizian/themes/joyful ~/.config/kaizian/themes/joyful-local
rm -rf ~/.config/kaizian/themes/joyful-local/.git
kaizian theme set joyful-local
```

## Boot splash

```bash
kaizian plymouth set-by-theme joyful   # needs sudo
```

## Wallpapers

Twenty-three wallpapers. Five photos: pinecones and bells with maroon baubles (the
default), a candle on the tree, a holly sprig, tree lights and holly berries.
Viggo Johansen's painting *Glade jul* ("Joyful Christmas", 1891). Four
vintage Christmas postcards from the early 1900s, filling the screen: Ellen
Clapsaddle's holly sled, Santa at his workbench, a red motorcar loaded with
Christmas trees (1908) and "A Joyous Christmas" holly. And thirteen more
photos of trees, from close-ups of baubles, bows, pinecones and string
lights to whole trees in a fireside living room, a hotel lounge and beside a
red sofa. They are public domain or under CC0, CC BY, CC BY-SA or the
Unsplash License, from Wikimedia Commons, publicdomainpictures.net (the last
two postcards) and Unsplash (11–23).
Originals smaller than 4K are upscaled with
[Omascayl](https://github.com/NobleDoodle/omascayl)'s backend (remacri-4x)
rather than stretched. Authors and licenses are in
`backgrounds/CREDITS.md`; credit them if you share the images.

## Suggested Wallpaper Additions

Anything with pine, holly, candlelight or a little gilt, and if you want to stay
in period, more postcards from great-grandma's shoebox. Fruitcake optional.

## License

The theme files (`colors.toml`, `icons.theme`, `hyprland.lua`, `unlock.png`, this README)
are MIT. The wallpapers `01`–`23` are not; each keeps its own license, listed in
`backgrounds/CREDITS.md`.
