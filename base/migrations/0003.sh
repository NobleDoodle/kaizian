echo "Zed: theme and font sync from Kaizian's own kaizian-zed"

# The Zed preset ran omazed, which looked for the current theme in upstream's folders,
# found none on Kaizian and left Zed in its stale colors (every theme change warned
# "Could not determine current ... theme"). It is now kaizian-zed, with Kaizian's
# names and paths. An account that set up the old one moves over: its hook (a block in
# hooks/theme-set, or drop-ins in theme-set.d and font-set.d), its theme file and state
# go, a Zed theme setting of "Omazed" becomes "Kaizian", and the new setup runs.
# Accounts that never set up Zed are left alone.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
hooks=$config_home/kaizian/hooks
theme_hook=$hooks/theme-set
zed_dir=$HOME/.config/zed
old_state=$HOME/.local/share/omazed
start='# >>> omazed hook - do not edit >>>'
end='# <<< omazed hook - do not edit <<<'

if ! grep -qsF "$start" "$theme_hook" && [[ ! -e $hooks/theme-set.d/omazed && ! -e $hooks/font-set.d/omazed \
  && ! -e $old_state && ! -e $zed_dir/themes/omazed.json ]]; then
  exit 0
fi

if ! command -v kaizian-zed >/dev/null 2>&1; then
  echo "Waiting for kaizian-zed to be installed"
  exit 75
fi

# The hook block omazed appended, and the file itself when omazed created it and nothing
# else was added (its two header lines are all that is left).
if grep -qsF "$start" "$theme_hook"; then
  [[ -L $theme_hook ]] && theme_hook=$(realpath -- "$theme_hook")
  sed -i "\\|^$start\$|,\\|^$end\$|d" "$theme_hook"
  if [[ -z $(grep -vE '^[[:space:]]*$|^#!/bin/bash$|^# This hook is called with the snake-cased name of the theme that has just been set\.$' "$theme_hook") ]]; then
    rm -f "$theme_hook"
  fi
fi
rm -f "$hooks/theme-set.d/omazed" "$hooks/font-set.d/omazed" "$zed_dir/themes/omazed.json"

# The theme the old one selected keeps being selected, under its new name; kaizian-zed's
# first-run marker is set so it never overrides a theme the user chose.
settings=$zed_dir/settings.json
[[ -L $settings ]] && settings=$(realpath -- "$settings")
if [[ -f $settings ]]; then
  sed -i -E 's/("(theme|light|dark)"[[:space:]]*:[[:space:]]*)"Omazed"/\1"Kaizian"/g' "$settings"
fi
mkdir -p "$HOME/.local/share/kaizian-zed"
touch "$HOME/.local/share/kaizian-zed/initialized"
rm -rf -- "$old_state"

# Hooks and a first sync; a theme that cannot be read yet is synced on the next change.
kaizian-zed setup </dev/null >/dev/null 2>&1 || true
[[ -f $hooks/theme-set.d/kaizian-zed ]] || { echo "kaizian-zed setup did not install its theme hook"; exit 1; }
