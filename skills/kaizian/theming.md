# Themes, Backgrounds, and Fonts

Read this before changing themes, backgrounds, fonts, theme colors, app icons, or the boot screen.
Making a new theme follows the kaizian-make-theme skill.

## Theme Commands

```bash
kaizian theme list              # Show available themes
kaizian theme current           # Show current theme
kaizian theme set <name>        # Apply theme ("Rose Pine" and "rose-pine" both work)
kaizian theme bg next           # Cycle background
kaizian theme bg set <path>     # Use any image or video as the background
kaizian theme bg intro <enable|disable>  # Background intros
kaizian theme install <url>     # Install from git repo
kaizian theme preview <name>    # Take the preview.png of a theme of your own (in a sandbox, 3 minutes)
```

Additional user backgrounds for any theme (stock or custom) go in
`~/.config/kaizian/backgrounds/<theme-slug>/`.

A theme installed from a git repo keeps everything but what runs code: its
`*.lua`, terminal configs, and `vscode.json` are regenerated from its
`colors.toml` instead, and named on stderr.

To change how Kaizian themes an app for every theme, write the template rather
than the theme: `~/.config/kaizian/themed/<config-name>.tpl` overrides the
built-in one. See `/usr/share/kaizian/docs/theming.md`.

## Customizing a Stock Theme

Never edit stock themes under `/usr/share/kaizian/themes/` — changes are lost
on update. Two safe options:

**Overlay (preferred for small tweaks):** create a user theme directory with
the SAME slug containing only the files you want to change. When the theme is
applied, the stock theme is copied first and your files win on top:

```bash
mkdir -p ~/.config/kaizian/themes/catppuccin
cp /usr/share/kaizian/themes/catppuccin/colors.toml ~/.config/kaizian/themes/catppuccin/
# Edit the copied colors.toml, then re-apply:
kaizian theme set catppuccin
```

**Fork:** copy the whole stock theme under a new name for a fully independent
variant:

```bash
cp -r /usr/share/kaizian/themes/catppuccin ~/.config/kaizian/themes/catppuccin-custom
# Edit ~/.config/kaizian/themes/catppuccin-custom/, then:
kaizian theme set catppuccin-custom
```

## Fonts

```bash
kaizian font list               # Available fonts
kaizian font current            # Current font
kaizian font set <name>         # Change the monospace font used everywhere
kaizian font cjk [jp|kr|sc|tc|hk|default]  # Glyph forms for Chinese, Japanese, and Korean text
```

`kaizian font list` shows installed Nerd Fonts; a new one comes from the menu's Install > Style > Font, or `kaizian install font <display-name> <package> <family>`.

## App Icons

Icon sets are chosen apart from themes:

```bash
kaizian icons list
kaizian icons set <name>
kaizian icons install <git-repo-url>
```

## Branding

The boot splash, its disk-unlock prompt and the shutdown card are Kaizian's own artwork, drawn for the display by kaizian-art-sync, and don't change with the theme. Lockscreen Settings can replace the boot screen with one of its designs.

```bash
kaizian branding about <image|text|reset> # The logo shown by About (kaizian launch about)
kaizian branding screensaver <image|text|reset>
```

## On Kaizian

- Kaizian's themes are `kaizian` (the default), `joyful`, `verdant` and `scotch`, beside
  the built-in ones that came from upstream; `kaizian theme list` shows them all.
- Theme Sync (`org.kaizian.theme-sync`, the `kaizian-theme-sync` service; no bar icon) carries the theme
  into apps the theme templates don't reach: browsers, GTK and Qt apps, and more. Its options,
  and the apps still on the old theme, are in `kaizian-settings themesync`.
- `kaizian font set <name>` changes the monospace font everywhere: Kaizian patches the desktop's
  fontconfig rule so the chosen font wins on Debian's fontconfig.
- The boot screen is Kaizian's own Plymouth splash. Lockscreen Settings can switch it to one
  of its designs; any Plymouth change is rebuilt into the initramfs with
  `sudo update-initramfs -u -k all` (there is no mkinitcpio).
