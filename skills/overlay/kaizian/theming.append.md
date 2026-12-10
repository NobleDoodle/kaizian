## On Kaizian

- Kaizian's themes are `kaizian` (the default), `joyful`, `verdant` and `scotch`, beside
  Omarchy's; `kaizian theme list` shows them all.
- Theme Sync (`org.kaizian.chroma`, the `hyprchroma` service; no bar icon) carries the theme
  into apps Omarchy's templates don't reach: browsers, GTK and Qt apps, and more. Its options,
  and the apps still on the old theme, are in `kaizian-settings themesync`.
- `kaizian font set <name>` changes the monospace font everywhere: Kaizian patches Omarchy's
  fontconfig rule so the chosen font wins on Debian's fontconfig.
- The boot screen is Kaizian's own Plymouth splash. Lockscreen Settings can switch it to one
  of its designs; any Plymouth change is rebuilt into the initramfs with
  `sudo update-initramfs -u -k all` (there is no mkinitcpio).
