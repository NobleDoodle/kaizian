# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.

# ------------------------------------------------------------- window zones
#
# Settings > Windows > Zones. kaizian-zones keeps its settings in
# ~/.config/kaizian/zones.json and is the only thing that writes it: this page
# reads and writes them through `kaizian-zones settings`, as the tmux page goes
# through tmux. The keys are zones:<setting>; a list (layouts) is written and
# remembered as its ids joined with commas.

# Whether any workspace is in Floating mode, saved as the default or its own:
# the files Super + L and Settings > System Layout leave, which kaizian-zones
# reads too.
zones_floating_in_use() {
  local dir="${XDG_STATE_HOME:-$HOME_DIR/.local/state}/kaizian/workspace-layouts"
  grep -qsE '(mode|default) = "floating"' "$dir"/*.lua && echo true || echo false
}

# kaizian-zones ships with the desktop (bin/, in kaizian-desktop), like kaizian-layout.
zones_state() {
  local settings
  settings=$(capture kaizian-zones settings 2>/dev/null) || settings=""
  jq -cn --argjson floating "$(zones_floating_in_use)" --argjson values "${settings:-null}" \
    '{ floatingInUse: $floating, values: ($values // {}) }'
}

# The value as the window remembers it: a word, never JSON.
zones_get() {
  local value
  value=$(capture kaizian-zones settings get "$1") || return 1
  jq -r 'if type == "array" then join(",") else tostring end' <<<"$value"
}

zones_set() {
  local name=$1 value=$2 error
  error=$(kaizian-zones settings set "$name" "$value" 2>&1 >/dev/null) || die "${error#kaizian-zones: }"
}
