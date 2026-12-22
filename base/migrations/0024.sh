echo "The bar's id is kaizian.bar"
# The floating bar was a plugin of its own, io.github.nobledoodle.buoybar; it is now Kaizian's
# bar, kaizian.bar, and the old id names nothing. shell.json's bar.id moves to the new id, the old
# id leaves plugins[], disabledPlugins and cloneSourceRestores, and saved layouts (kaizian-layout)
# record the new id. The bar's settings and widgets are under bar.*, unchanged. A file without the
# old id is not touched.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
old=io.github.nobledoodle.buoybar

rewrite() {
  local file=$1 filter=$2 tmp
  # Written where a dotfile manager's link points, not over the link.
  [[ -L $file ]] && file=$(realpath -- "$file")
  [[ -s $file ]] || return 0
  grep -qF "$old" "$file" || return 0
  jq -e 'type == "object"' "$file" >/dev/null 2>&1 || return 0
  tmp=$(mktemp "$file.XXXXXX")
  if jq --arg old "$old" "$filter" "$file" >"$tmp" && [[ -s $tmp ]]; then
    mv -f -- "$tmp" "$file"
  else
    rm -f -- "$tmp"
  fi
}

rewrite "$config_home/kaizian/shell.json" '
  if (.bar | type) == "object" and .bar.id == $old then .bar.id = "kaizian.bar" end
  | if (.plugins | type) == "array"
      then .plugins |= map(select((type == "object" and .id == $old) | not)) end
  | reduce ("disabledPlugins", "cloneSourceRestores") as $key (.;
      if (.[$key] | type) == "array" then
        .[$key] |= map(select(. != $old))
        | if (.[$key] | length) == 0 then del(.[$key]) end
      end)'

for layout in "$config_home"/kaizian/layouts/*.json; do
  [[ -e $layout ]] || continue
  rewrite "$layout" 'if (.bar | type) == "object" and .bar.id == $old then .bar.id = "kaizian.bar" end'
done
exit 0
