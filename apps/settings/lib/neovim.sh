# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.

# -------------------------------------------------------------------- neovim

# Kaizian ships Neovim without a preset, so which file holds the options is the
# reader's own setup to say:
#
#   LazyVim             lua/config/options.lua, which LazyVim loads itself
#   their own Lua       the same file if init.lua loads it, otherwise init.lua
#   nothing yet         init.lua, made on the first change
#   init.vim            not editable here: it is not Lua, and an init.lua beside
#                       it makes Neovim refuse both
#
# Same rule as the other hand-written files: replace in place, append when absent.
NVIM_DIR="${KAIZIAN_SETTINGS_NVIM_DIR:-$HOME_DIR/.config/nvim}"

nvim_is_lazyvim() {
  grep -qsE '^[^-]*LazyVim/LazyVim' "$NVIM_DIR/init.lua" "$NVIM_DIR/lua/config/lazy.lua"
}

if [[ -n ${KAIZIAN_SETTINGS_NVIM_OPTIONS:-} ]]; then
  NVIM_OPTIONS=$KAIZIAN_SETTINGS_NVIM_OPTIONS
elif nvim_is_lazyvim || { [[ -f $NVIM_DIR/lua/config/options.lua ]] \
     && grep -qsE '^[^-]*require.*config[./]options' "$NVIM_DIR/init.lua"; }; then
  NVIM_OPTIONS=$NVIM_DIR/lua/config/options.lua
else
  NVIM_OPTIONS=$NVIM_DIR/init.lua
fi

nvim_editable() { [[ ! -e $NVIM_DIR/init.vim || -e $NVIM_DIR/init.lua ]]; }

# Key, type, and what it is when the file does not say: Neovim's own default, or
# LazyVim's where LazyVim is what sets it.
nvim_schema() {
  if nvim_is_lazyvim; then
    cat <<'SCHEMA'
number	bool	true
relativenumber	bool	true
wrap	bool	false
cursorline	bool	true
expandtab	bool	true
spell	bool	false
scrolloff	int	4
tabstop	int	2
shiftwidth	int	2
conceallevel	int	2
colorcolumn	string	
signcolumn	string	yes
SCHEMA
  else
    cat <<'SCHEMA'
number	bool	false
relativenumber	bool	false
wrap	bool	true
cursorline	bool	false
expandtab	bool	false
spell	bool	false
scrolloff	int	0
tabstop	int	8
shiftwidth	int	8
conceallevel	int	0
colorcolumn	string	
signcolumn	string	auto
SCHEMA
  fi
}

nvim_read() {
  [[ -f $NVIM_OPTIONS ]] || return 0
  awk '
    function trim(v) { gsub(/^[ \t]+|[ \t]+$/, "", v); return v }
    /^[ \t]*--/ { next }
    /^[ \t]*vim\.(opt|o)\.[A-Za-z_]+[ \t]*=/ {
      key = $0
      sub(/^[ \t]*vim\.(opt|o)\./, "", key)
      sub(/[ \t]*=.*$/, "", key)
      value = $0
      sub(/^[^=]*=[ \t]*/, "", value)
      sub(/[ \t]*--.*$/, "", value)
      value = trim(value)
      printf "%s\t%s\n", trim(key), value
    }
  ' <(read_file "$NVIM_OPTIONS")
}

nvim_state() {
  local present installed editable
  # A double-quoted string is decoded, or a quote written from here comes back
  # as \" and is written back doubled by the next edit, or by a reset. Lua
  # escapes JSON has no word for fall back to the text between quotes.
  present=$(nvim_read | jq -R -s -c '
    def unquote: ([39] | implode) as $sq
      | if test("^\".*\"$") then (fromjson? // .[1:-1])
        elif length >= 2 and startswith($sq) and endswith($sq) then .[1:-1]
        else . end;
    split("\n")
    | map(select(length > 0) | split("\t") | { key: .[0], value: (.[1] // "" | unquote) })
    | from_entries')
  installed=$(command -v nvim >/dev/null 2>&1 && echo true || echo false)
  editable=$(nvim_editable && echo true || echo false)

  nvim_schema | jq -R -s -c --argjson present "${present:-{\}}" --argjson installed "$installed" \
    --argjson editable "$editable" --arg path "$NVIM_OPTIONS" '
    def cast(v; t):
      if t == "bool" then (v == "true")
      elif t == "int" then (v | tonumber? // 0)
      else v end;
    { installed: $installed,
      editable: $editable,
      path: $path,
      values: (split("\n")
        | map(select(length > 0) | split("\t"))
        | map({ key: .[0], value: cast(($present[.[0]] // (.[2] // "")); .[1]) })
        | from_entries) }'
}

nvim_write() {
  local key=$1 raw=$2 type=$3 formatted

  nvim_editable || die "Neovim is set up in init.vim, which this cannot edit"

  case $type in
    bool)
      [[ $raw == true || $raw == false ]] || die "'$raw' is not true or false"
      formatted=$raw ;;
    int)
      [[ $raw =~ ^[0-9]+$ ]] || die "'$raw' is not a whole number"
      formatted=$raw ;;
    *)
      formatted=$(jq -Rn --arg v "$raw" '$v') ;;
  esac

  ensure_regular_file "$NVIM_OPTIONS" || die "$NVIM_OPTIONS is not a file this can write"
  backup_once "$NVIM_OPTIONS"

  local previous
  previous=$(read_file "$NVIM_OPTIONS")

  # The line arrives through the environment: `awk -v` runs escape sequences,
  # so the \" jq just wrote came back out as a bare quote and broke the Lua.
  KAIZIAN_SETTINGS_LINE="vim.opt.$key = $formatted" awk -v key="$key" '
    BEGIN { line = ENVIRON["KAIZIAN_SETTINGS_LINE"] }
    {
      lines[NR] = $0
      if ($0 !~ /^[ \t]*--/ && $0 ~ "^[ \t]*vim\\.(opt|o)\\." key "[ \t]*=") last = NR
    }
    END {
      if (last) {
        for (i = 1; i <= NR; i++) print (i == last ? line : lines[i])
      } else {
        for (i = 1; i <= NR; i++) print lines[i]
        print line
      }
    }
  ' <(read_file "$NVIM_OPTIONS") | write_file "$NVIM_OPTIONS" managed

  # Lua that does not parse would break every future nvim start, so the file
  # is compiled before it is left in place.
  if command -v nvim >/dev/null 2>&1; then
    local report
    if ! report=$(capture_err nvim --headless --clean \
      -c "lua local fn, err = loadfile('$NVIM_OPTIONS'); if not fn then io.stderr:write(err) ; vim.cmd('cq') end" \
      -c "qa"); then
      printf '%s' "$previous" | write_file "$NVIM_OPTIONS" managed
      die "that would not parse, so it was rolled back: $report"
    fi
  fi
}

app_cmd() {
  local app=${1:-} action=${2:-} key=${3:-} value=${4:-}
  case $app/$action in
    tmux/state) tmux_state ;;
    tmux/set)
      local spec type scope
      # Matched as typed, not through `awk -v`, whose escapes would let a
      # backslashed key pass for one it is not.
      spec=$(tmux_schema | KAIZIAN_SETTINGS_KEY=$key awk -F'\t' '$1 == ENVIRON["KAIZIAN_SETTINGS_KEY"] { print $2 "\t" $4 }')
      [[ -n $spec ]] || die "unknown tmux setting '$key'"
      type=${spec%%$'\t'*}
      scope=${spec##*$'\t'}
      # Read before the write: afterwards it would say what it has become.
      local before_tmux
      before_tmux=$(setting_value_now "tmux:$key")
      tmux_write "$key" "$value" "$type" "$scope"
      # Written from the window, so the window can say so and put it back.
      [[ ${KAIZIAN_SETTINGS_TRACKING:-1} == 1 ]] && track_write "tmux:$key" "$value" "$before_tmux"
      true ;;
    nvim/state) nvim_state ;;
    nvim/set)
      local type
      type=$(nvim_schema | KAIZIAN_SETTINGS_KEY=$key awk -F'\t' '$1 == ENVIRON["KAIZIAN_SETTINGS_KEY"] { print $2 }')
      [[ -n $type ]] || die "unknown neovim setting '$key'"
      local before_nvim
      before_nvim=$(setting_value_now "nvim:$key")
      nvim_write "$key" "$value" "$type"
      [[ ${KAIZIAN_SETTINGS_TRACKING:-1} == 1 ]] && track_write "nvim:$key" "$value" "$before_nvim"
      true ;;
    *) die "unknown app command '$app $action'" ;;
  esac
}
