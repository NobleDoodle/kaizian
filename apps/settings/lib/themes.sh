# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.

# --------------------------------------------------------------------- themes
#
# The pictures, not the names. A theme is a look, and a list of twenty-five
# words is the one description of a look that helps nobody.
#
# Which picture stands for a theme is Kaizian's own rule, lifted from
# `kaizian-theme-switcher`: a preview file at the theme's root, in any of the
# formats it accepts, and failing that the first of its backgrounds. A second
# rule here would show a different picture for the same theme in two places.
theme_preview() {
  local dir=$1 name

  for name in preview.png preview.jpg preview.jpeg preview.webp preview.gif preview.bmp; do
    local found
    found=$(find -L "$dir" -maxdepth 1 -type f -iname "$name" -print -quit 2>/dev/null)
    [[ -n $found ]] && { printf '%s\n' "$found"; return; }
  done

  [[ -d $dir/backgrounds ]] || return
  find -L "$dir/backgrounds" -maxdepth 1 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' \
       -o -iname '*.bmp' -o -iname '*.webp' \) 2>/dev/null | sort | head -n1
}

# `kaizian-theme-list` prints display names — "Catppuccin Latte" — while every
# path is the slug the directory is actually called. The list command builds
# one from the other with a sed; this is that transformation run backwards.
theme_slug() {
  printf '%s\n' "${1,,}" | tr ' ' '-'
}

# Both homes of a theme, user first. `kaizian-theme-dir` answers with one or
# the other, and on this machine the user's copy of Catppuccin holds a single
# neovim.lua — a partial override — so asking it alone finds a theme with no
# colours and no backgrounds. Everything here reads the pair.
theme_dirs() {
  local slug=$1
  [[ -d $HOME_DIR/.config/kaizian/themes/$slug ]] && printf '%s\n' "$HOME_DIR/.config/kaizian/themes/$slug"
  [[ -d ${KAIZIAN_PATH:-/usr/share/kaizian}/themes/$slug ]] && printf '%s\n' "${KAIZIAN_PATH:-/usr/share/kaizian}/themes/$slug"
  return 0
}

themes_list() {
  local current names name slug dir dirs preview rows=""
  current=$(capture kaizian-theme-current)
  # Read the whole list before looping. Commands run inside a `while read`
  # loop share its stdin and eat the rest of the list — which is why the first
  # version returned exactly one theme.
  names=$(capture kaizian-theme-list)

  while IFS= read -r name; do
    [[ -n $name ]] || continue
    slug=$(theme_slug "$name")
    dirs=$(theme_dirs "$slug")
    [[ -n $dirs ]] || continue

    preview=""
    local isTheme=false first=""
    while IFS= read -r dir; do
      [[ -n $dir ]] || continue
      [[ -z $first ]] && first=$dir
      [[ -f $dir/colors.toml ]] && isTheme=true
      [[ -z $preview ]] && preview=$(theme_preview "$dir")
    done <<<"$dirs"

    # A directory in the themes folder is not a theme unless it says what the
    # colours are; both folders collect other things.
    [[ $isTheme == true ]] || continue
    rows+="$name"$'\t'"$first"$'\t'"$preview"$'\n'
  done <<<"$names"

  jq -R -s -c --arg current "$current" 'split("\n")
    | map(select(length > 0) | split("\t")
      | { name: .[0], dir: .[1], preview: (.[2] // ""),
          current: (.[0] == $current) })' <<<"$rows"
}

# Exactly the two places `kaizian-theme-bg-next` looks, in its order: the
# wallpapers you dropped in for this theme, then the theme's own. And the one
# in force is read off the symlink rather than matched by name —
# `kaizian-theme-bg-current` prints a prettified title, which is a string to
# show a person, not a key to compare paths against.
# The theme's slug (gruvbox), as kaizian-theme-bg-next and kaizian-theme-bg-install name its
# folder; kaizian-theme-current prints the name for people (Gruvbox), and the folders read
# by it were never the ones those commands use.
theme_slug() {
  local name
  name=$(cat "$HOME_DIR/.local/state/kaizian/current/theme.name" 2>/dev/null)
  [[ $name =~ ^[a-z0-9][a-z0-9._-]*$ ]] && printf '%s\n' "$name"
}

themes_backgrounds() {
  local theme mine theirs current files
  theme=$(theme_slug)
  mine="$HOME_DIR/.config/kaizian/backgrounds/$theme"
  theirs="$HOME_DIR/.local/state/kaizian/current/theme/backgrounds"
  current=$(readlink -f "$HOME_DIR/.local/state/kaizian/current/background" 2>/dev/null)

  files=$(find -L "$mine" "$theirs" -maxdepth 1 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' \
       -o -iname '*.bmp' -o -iname '*.webp' \) 2>/dev/null | sort)

  jq -R -s -c --arg current "${current:-}" 'split("\n") | map(select(length > 0))
    | map({ path: .,
            title: (. | split("/") | last | sub("\\.[^.]+$"; "")
                      | sub("^[0-9]+[-_ ]*"; "") | gsub("[-_]"; " ")
                      | split(" ") | map(select(length > 0)
                      | (.[0:1] | ascii_upcase) + .[1:]) | join(" ")),
            current: (. == $current) })'  <<<"$files"
}

themes_cmd() {
  local action=${1:-}
  case $action in
    list) themes_list ;;
    backgrounds) themes_backgrounds ;;
    bg)
      [[ -n ${2:-} ]] || die "no background given"
      [[ -f $2 ]] || die "no such image"
      kaizian-theme-bg-set "$2" >/dev/null 2>&1 || die "could not set the background" ;;
    # Picks an image (Kaizian's file menu, over Pictures and Downloads) and prints its path;
    # prints nothing when the pick is cancelled or there is nothing to pick.
    bg-pick)
      local where=() d
      for d in "$HOME_DIR/Pictures" "$HOME_DIR/Downloads"; do [[ -d $d ]] && where+=("$d"); done
      ((${#where[@]})) || exit 0
      kaizian-menu-file "Add a wallpaper to this theme" "$(IFS=:; echo "${where[*]}")" "jpg jpeg png webp gif bmp" 2>/dev/null || true ;;
    # Copies an image into this theme's own wallpaper folder (~/.config/kaizian/backgrounds/
    # <theme>, which the theme's wallpaper list and "next background" read) and sets it.
    bg-add)
      [[ -n ${2:-} && -f $2 ]] || die "no such image"
      local theme dir name dest n=1
      theme=$(theme_slug)
      [[ -n $theme ]] || die "no theme in force"
      dir="$HOME_DIR/.config/kaizian/backgrounds/$theme"
      mkdir -p "$dir" || die "could not make $dir"
      name=$(basename -- "$2")
      dest="$dir/$name"
      if [[ -e $dest ]] && ! cmp -s "$2" "$dest"; then
        while [[ -e $dir/${name%.*}-$n.${name##*.} ]]; do n=$((n + 1)); done
        dest="$dir/${name%.*}-$n.${name##*.}"
      fi
      [[ -e $dest ]] || cp -- "$2" "$dest" || die "could not copy the image"
      kaizian-theme-bg-set "$dest" >/dev/null 2>&1 || die "could not set the background" ;;
    # Opens this theme's own wallpaper folder in the file manager.
    bg-folder) setsid -f kaizian-theme-bg-install >/dev/null 2>&1 ;;
    *) die "unknown theme action '$action'" ;;
  esac
}
