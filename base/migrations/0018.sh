echo "Themes a fresh install doesn't have are gone: Starship, Tokyo Night, Jade Horse and Lumon"
# Starship and Tokyo Night were removed and Jade Horse and Lumon renamed (Jade, B-Suite) in 3B.
# kaizian-themes now breaks their wallpaper packages, so an update removes them; this takes
# away what the account kept of them: the folder in ~/.config/kaizian/themes the icon picker
# made for each theme, holding only icons.theme. A folder with anything else in it (a theme
# the user made or changed under that name) stays.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
themes=$config_home/kaizian/themes
[[ -d $themes ]] || exit 0
for name in starship tokyo-night jade-horse lumon; do
  dir=$themes/$name
  [[ -d $dir && ! -L $dir ]] || continue
  extra=$(find "$dir" -mindepth 1 ! -name icons.theme -print -quit 2>/dev/null)
  [[ -z $extra ]] || continue
  rm -rf -- "$dir"
done
exit 0
