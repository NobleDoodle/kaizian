echo "Flea and Strata: Kaizian's own forks, which follow the theme"

# Flea and Strata were upstream's builds, which read the theme under omarchy/ and never
# found Kaizian's. They are now kaizian-flea and kaizian-strata, with Kaizian's paths. What an
# account kept under the old names moves over; accounts that never used either are untouched.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
state_home=${XDG_STATE_HOME:-$HOME/.local/state}

# Flea's bar shelf kept its pile in omarchy/flea-shelf. (Its plugin copy already sits in
# ~/.config/kaizian/plugins, where ~/.config/omarchy points; Flea refreshes it on the next start.)
old_shelf=$state_home/omarchy/flea-shelf
new_shelf=$state_home/kaizian/flea-shelf
if [[ -d $old_shelf && ! -L $old_shelf && ! -e $new_shelf ]]; then
  mkdir -p "$state_home/kaizian"
  mv -- "$old_shelf" "$new_shelf"
  rmdir --ignore-fail-on-non-empty "$state_home/omarchy"
fi

# `flea --default` wrote its two keys with the old command name; only its own block changes.
bindings=$config_home/hypr/bindings.lua
[[ -L $bindings ]] && bindings=$(realpath -- "$bindings")
if [[ -f $bindings ]] && grep -q '^-- flea --default: begin' "$bindings"; then
  sed -i '/^-- flea --default: begin/,/^-- flea --default: end/s/omarchy-cmd-terminal-cwd/kaizian-cmd-terminal-cwd/' "$bindings"
fi

# Strata saved "Follow Omarchy" as mode "omarchy", with its palette choices per theme.
settings=$config_home/strata/settings.toml
[[ -L $settings ]] && settings=$(realpath -- "$settings")
if [[ -f $settings ]]; then
  sed -i -e 's/^mode = "omarchy"$/mode = "kaizian"/' \
    -e 's/^\[omarchy_variants\]$/[kaizian_variants]/' \
    -e 's/^omarchy_variant = /kaizian_variant = /' "$settings"
fi
