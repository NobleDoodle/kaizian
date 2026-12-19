echo "Glassy is gone: see-through windows, the bar and the menu follow Settings > Effects > Blur"
# Glassy Windows and the Glassy Bar were toggle files that turned Hyprland's blur on with
# them. They are gone: how see-through windows are is Window Opacity, and whether what shows
# through is blurred is the Blur switch (Settings > Effects, or Blur On / Off in the menu).
# An account that had them loses the toggle files; a glassy bar becomes a clear one; the blur
# requests Glassy wrote into the current theme's terminal files and gtk.css come out.
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
toggles=$state_home/kaizian/toggles/hypr
shell_json=$config_home/kaizian/shell.json
reload=false

if [[ -f $shell_json && ! -L $shell_json ]] && jq -e '.bar.background == "glassy"' "$shell_json" >/dev/null 2>&1; then
  tmp=$(mktemp "$shell_json.XXXXXX") &&
    jq '.bar.background = "none"' "$shell_json" >"$tmp" && mv -f "$tmp" "$shell_json" || rm -f "$tmp"
fi

if [[ -f $toggles/bar-glassy.lua ]]; then
  rm -f "$toggles/bar-glassy.lua"
  reload=true
fi

if [[ -f $toggles/window-glassy.lua ]]; then
  rm -f "$toggles/window-glassy.lua"
  reload=true
  # With the toggle gone this only takes blocks out, then terminals pick that up.
  kaizian-theme-set-glass >/dev/null 2>&1 || true
  kaizian-theme-set-foot >/dev/null 2>&1 || true
fi

if [[ $reload == true && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  hyprctl reload >/dev/null 2>&1
fi
exit 0
