echo "Take Theme Sync off the bar: its options are in Settings > Appearance > Theme Sync"

# Theme Sync is now a service plugin with no bar widget. The account's copy of
# it is refreshed from the one new accounts get, once that carries Service.qml;
# a copy that is a link (a development checkout) is left alone. An older copy
# left in place is harmless: off the bar, its widget never loads.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
skel_plugin=/etc/skel/.config/omarchy/plugins/org.kaizian.chroma
user_plugin=$config_home/omarchy/plugins/org.kaizian.chroma

if [[ -f $skel_plugin/Service.qml && -d $user_plugin && ! -L $user_plugin ]]; then
  tmp_plugin=$(mktemp -d "$config_home/omarchy/plugins/.org.kaizian.chroma.XXXXXX")
  cp -R "$skel_plugin/." "$tmp_plugin/"
  rm -rf -- "$user_plugin"
  mv -- "$tmp_plugin" "$user_plugin"
  chmod 755 "$user_plugin"
fi

# Off the bar (any section, and out of a Pocket's members), and into plugins[]
# so the service loads, unless the user switched Theme Sync off.
config_file=$config_home/omarchy/shell.json
# Written where a dotfile manager's link points, not over the link.
[[ -L $config_file ]] && config_file=$(realpath -- "$config_file")
if [[ -s $config_file ]] && jq -e 'type == "object"' "$config_file" >/dev/null 2>&1; then
  tmp=$(mktemp "$config_file.XXXXXX")
  if jq '
    def chroma: . == "org.kaizian.chroma" or (type == "object" and .id == "org.kaizian.chroma");
    def unpocket: if type == "object" and (.members | type) == "array"
      then .members |= map(select(. != "org.kaizian.chroma")) end;

    if (.bar.layout | type) == "object"
      then .bar.layout |= map_values(if type == "array" then map(select(chroma | not) | unpocket) end)
    end
    | if ((.disabledPlugins // []) | index("org.kaizian.chroma")) == null then
        .plugins = (if (.plugins | type) == "array" then .plugins else [] end)
        | if any(.plugins[]; chroma) then . else .plugins += [{id: "org.kaizian.chroma"}] end
      end
  ' "$config_file" >"$tmp" && [[ -s $tmp ]]; then
    if cmp -s "$tmp" "$config_file"; then
      rm -f "$tmp"
    else
      chmod --reference="$config_file" "$tmp" 2>/dev/null || true
      mv "$tmp" "$config_file"
    fi
  else
    rm -f "$tmp"
  fi
fi

kaizian-shell -q shell rescanPlugins 2>/dev/null || true
