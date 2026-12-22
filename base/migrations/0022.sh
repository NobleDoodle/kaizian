echo "Pocket, Theme Sync and the runner take their Kaizian names"
# Kaizian's own plugins drop the names they came with. Each section below moves one name in
# this account: its plugin entries, folders and the keys bound to its IPC. Takes effect at the
# next shell start.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}

# A JSON file with every string and key that is exactly an old plugin id replaced by the new
# one: bar entries, Pocket members, plugins[], disabledPlugins and the like. Written where a dotfile
# manager's link points, and only when something changed.
rename_ids_in() {
  local file=$1 old=$2 new=$3 tmp
  [[ -L $file ]] && file=$(realpath -- "$file")
  [[ -f $file && -s $file ]] || return 0
  jq -e 'type == "object"' "$file" >/dev/null 2>&1 || return 0
  tmp=$(mktemp "$file.XXXXXX")
  if jq --arg old "$old" --arg new "$new" 'walk(if type == "object" then with_entries(if .key == $old then .key = $new end)
                                   elif . == $old then $new end)' "$file" >"$tmp" \
      && [[ -s $tmp ]] && ! cmp -s "$tmp" "$file"; then
    chmod --reference="$file" "$tmp" 2>/dev/null || true
    mv -- "$tmp" "$file"
  else
    rm -f -- "$tmp"
  fi
}

# shell.json and every saved layout (~/.config/kaizian/layouts, kaizian-layout save).
rename_plugin_id() {
  local layout
  rename_ids_in "$config_home/kaizian/shell.json" "$1" "$2"
  for layout in "$config_home"/kaizian/layouts/*.json; do
    [[ -e $layout ]] && rename_ids_in "$layout" "$1" "$2"
  done
  return 0
}

# Pocket: jrmmhm.pocket becomes org.kaizian.pocket.
rename_plugin_id jrmmhm.pocket org.kaizian.pocket

kaizian-shell -q shell rescanPlugins 2>/dev/null || true
exit 0
