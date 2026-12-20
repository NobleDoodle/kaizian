echo "The clock on a side bar is one block: hour over minutes, a small AM/PM under them"
# A vertical clock was a column of icon-sized lines with an em dash between hour and minutes
# ("8 / — / 47"), which read as a range, and the 12-hour one had no AM/PM. The formats are now
# "HH\nmm" and "h\nmm\nAP", drawn as one tight block. A clock on an old dashed format moves to
# the new one with the same hours (12-hour ones gain AM/PM); one set by hand to anything else
# stays. Saved layouts (~/.config/kaizian/layouts) carry the clock too, so they move as well.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
command -v jq >/dev/null 2>&1 || exit 0

modernize() {
  local file=$1 tmp
  [[ -f $file && ! -L $file ]] || return 0
  jq -e '[.. | objects | select(.id? == "kaizian.clock") | .verticalFormat? // empty
          | select(type == "string" and (test("—") or test("mm AP")))] | length > 0' "$file" >/dev/null 2>&1 || return 0
  tmp=$(mktemp "$file.XXXXXX") || return 0
  if jq 'def modern: if type == "string" and (test("—") or test("mm AP"))
                     then (if test("^h|AP|ap") then "h\nmm\nAP" else "HH\nmm" end) else . end;
         walk(if type == "object" and .id? == "kaizian.clock" and has("verticalFormat")
              then .verticalFormat |= modern else . end)' "$file" >"$tmp"; then
    chmod --reference="$file" "$tmp" 2>/dev/null
    mv -f "$tmp" "$file"
  else
    rm -f "$tmp"
  fi
}

modernize "$config_home/kaizian/shell.json"
for saved in "$config_home"/kaizian/layouts/*.json; do
  modernize "$saved"
done
exit 0
