echo "The lock screen is no longer a clone of a built-in lock"
# The shell's built-in lock, kaizian.lock, is gone: the lock screen is the packaged
# org.kaizian.lockscreen, trusted with authentication on its own rather than as a clone of it.
# shell.json's kaizian.lock entries (in disabledPlugins, where new accounts had it, or plugins[])
# and the lock screen's clone-restore mark go; an emptied list goes. The lock screen's own
# settings are untouched, and a file naming neither is not.
config_file=${XDG_CONFIG_HOME:-$HOME/.config}/kaizian/shell.json
# Written where a dotfile manager's link points, not over the link.
[[ -L $config_file ]] && config_file=$(realpath -- "$config_file")
[[ -s $config_file ]] || exit 0
grep -qE '"kaizian\.lock"|cloneSourceRestores' "$config_file" || exit 0
jq -e 'type == "object"' "$config_file" >/dev/null 2>&1 || exit 0
tmp=$(mktemp "$config_file.XXXXXX")
if jq '
  if (.plugins | type) == "array"
    then .plugins |= map(select((type == "object" and .id == "kaizian.lock") | not)) end
  | if (.disabledPlugins | type) == "array" then .disabledPlugins |= map(select(. != "kaizian.lock")) end
  | if (.cloneSourceRestores | type) == "array"
    then .cloneSourceRestores |= map(select(. != "org.kaizian.lockscreen")) end
  | reduce ("disabledPlugins", "cloneSourceRestores") as $key (.;
      if (.[$key] | type) == "array" and (.[$key] | length) == 0 then del(.[$key]) end)
' "$config_file" >"$tmp" && [[ -s $tmp ]]; then
  if cmp -s "$tmp" "$config_file"; then rm -f -- "$tmp"; else mv -f -- "$tmp" "$config_file"; fi
else
  rm -f -- "$tmp"
fi
exit 0
