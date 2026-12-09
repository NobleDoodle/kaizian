echo "Move off the Anduril Bluechip theme and the wallpapers Kaizian no longer ships"

current=$HOME/.local/state/omarchy/current
themes=$HOME/.config/omarchy/themes
theme=$(cat "$current/theme.name" 2>/dev/null || true)
gone=anduril-bluechip

# Theme Sync keeps an icons.theme for every theme in the user's themes folder. On its own it
# would still be listed as a theme, one without colors. A copy of the theme someone made
# themselves has its colors, and stays, in use or not.
if [[ ! -f $themes/$gone/colors.toml && ! -f $themes/$gone/alacritty.toml ]]; then
  if [[ -d $themes/$gone && ! -L $themes/$gone ]]; then
    rm -f "$themes/$gone/icons.theme"
    rmdir "$themes/$gone" 2>/dev/null || true
  fi
  if [[ $theme == "$gone" ]]; then
    omarchy-theme-set "$(omarchy-theme-default)"
    theme=$(cat "$current/theme.name")
  fi
fi

# The theme in use is a copy, so its removed wallpapers are still there, and would go at its
# next refresh, from under the desktop showing one.
for wallpaper in "$current"/theme/backgrounds/*; do
  name=${wallpaper##*/}
  case $theme/$name in
    */omarchy.webp | flexoki-light/2-omarchy.webp | lupine/06-omarchy.webp | rose-pine/3-omarchy-plants.webp | \
      lumon/02-opinions-equally.webp | tokyo-night/6-oma-cityscape.jpg | tokyo-night/7-oma.webp) ;;
    *) continue ;;
  esac
  # Still in the theme, or in the user's own version of it: not one of the removed.
  if [[ ! -e $OMARCHY_PATH/themes/$theme/backgrounds/$name && ! -e $themes/$theme/backgrounds/$name ]]; then
    rm -f "$wallpaper"
  fi
done

if [[ -L $current/background && ! -e $current/background ]]; then
  omarchy-theme-bg-next
fi
