echo "Tokyo Night and Starship are no longer built-in themes"

# Both themes were removed: neither had a wallpaper that could stay (roadmap 3B). An
# account still on one moves to the theme a new account starts on. A copy the user keeps
# in ~/.config/kaizian/themes is still theirs, and is left in use.
name_file=${XDG_STATE_HOME:-$HOME/.local/state}/kaizian/current/theme.name
[[ -f $name_file ]] || exit 0
current=$(<"$name_file")
case $current in
  tokyo-night|starship) ;;
  *) exit 0 ;;
esac
[[ -d $HOME/.config/kaizian/themes/$current || -d $KAIZIAN_PATH/themes/$current ]] && exit 0

kaizian-theme-set "$(kaizian-theme-default)"
