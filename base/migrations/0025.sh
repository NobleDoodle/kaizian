echo "Lock screen: drop settings and menu entries it no longer has"

# The lock screen now follows Kaizian's language and has no face sign-in, so
# its `language` and `faceStart` settings mean nothing: they come off its
# entry in shell.json and off its copy in lockscreen.json. Its old opt-in put
# a Style > Lock Screen row in the user's menu extension and a second
# Lockscreen Settings launcher entry; both go (Appearance > Lock Screen and the
# launcher entry Kaizian ships remain). Everything else in those files stays.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
data_home=${XDG_DATA_HOME:-$HOME/.local/share}

# jq_edit <file> <filter>: rewrite a JSON file in place when the filter
# changes it; a link (a dotfile manager's) is followed, never replaced.
jq_edit() {
  local file=$1 tmp
  [[ -L $file ]] && file=$(realpath -- "$file")
  [[ -s $file ]] && jq -e 'type == "object"' "$file" >/dev/null 2>&1 || return 0
  tmp=$(mktemp "$file.XXXXXX") || return 1
  if jq "$2" "$file" >"$tmp" && [[ -s $tmp ]] && ! cmp -s "$tmp" "$file"; then
    chmod --reference="$file" "$tmp" 2>/dev/null
    mv -f -- "$tmp" "$file"
  else
    rm -f -- "$tmp"
  fi
}

jq_edit "$config_home/kaizian/shell.json" '
  if (.plugins | type) == "array" then
    .plugins |= map(if type == "object" and .id == "org.kaizian.lockscreen" then del(.language, .faceStart) end)
  end'
jq_edit "$config_home/kaizian/lockscreen.json" 'del(.language, .faceStart)'

# The menu row: its own line in the user's extension file, written by the
# opt-in; the entry before it loses a trailing comma if it is now the last.
menu=$config_home/kaizian/extensions/kaizian-menu.jsonc
[[ -L $menu ]] && menu=$(realpath -- "$menu")
if [[ -f $menu ]] && grep -q '"style.lockscreen"' "$menu"; then
  tmp=$(mktemp "$menu.XXXXXX")
  awk '
    index($0, "\"style.lockscreen\"") == 0 { out[++n] = $0 }
    END {
      last = n; while (last > 0 && out[last] !~ /}/) last--
      prev = last - 1
      while (prev > 0 && (out[prev] ~ /^[[:space:]]*$/ || out[prev] ~ /^[[:space:]]*\/\//)) prev--
      if (prev > 0) sub(/,[[:space:]]*$/, "", out[prev])
      for (i = 1; i <= n; i++) print out[i]
    }' "$menu" >"$tmp" && mv -f -- "$tmp" "$menu" || rm -f -- "$tmp"
fi

# The second launcher entry and its icon, when they are the ones the opt-in
# wrote (they run kaizian-shell lock explore).
entry=$data_home/applications/lock-screen-explorer.desktop
if [[ -f $entry && ! -L $entry ]] && grep -qx 'Exec=kaizian-shell lock explore' "$entry"; then
  rm -f -- "$entry" "$data_home/icons/hicolor/scalable/apps/lock-screen-explorer.svg"
  update-desktop-database "$data_home/applications" >/dev/null 2>&1 || true
fi
exit 0
