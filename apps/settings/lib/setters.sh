# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.

# ------------------------------------------------------------------- setters

# ------------------------------------------------- settings we can put back
#
# A Hyprland setting has an unset state: dropping our key hands it back to
# whatever Kaizian, the theme or the user's own config says. These do not.
# They are written into Kaizian's own config by Kaizian's own commands, so the
# only way to put one back is to remember what it was before the first write
# and write that. The window says "changed" for both, because from the outside
# they are the same thing: you changed it, and it can go back.
#
# The live pages are deliberately absent — audio, network, bluetooth, power
# move on their own, so "changed" would mean nothing there.
# The gear's own switches, by setting key. They are keys of its layout entry
# beside the id, which is where the bar hands a widget its settings.
gear_field() {
  case ${1:-} in
    bar-active-switch-count) echo showActiveSwitchCount ;;
    bar-network-warning) echo showNetworkWarning ;;
    bar-battery-warnings) echo showBatteryWarnings ;;
    *) return 1 ;;
  esac
}

setting_current() {
  local cfg
  case ${1:-} in
    theme) kaizian-theme-current 2>/dev/null | head -n1 ;;
    font) kaizian font current 2>/dev/null | head -n1 ;;
    text-scale) kaizian display text size 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)?' | head -n1 ;;
    nightlight) nightlight_enabled ;;
    bar-position) jq -r '.bar.position // "top"' <<<"$(read_shell_json)" ;;
    bar-floating) jq -r '(.bar.floating != false) | tostring' <<<"$(read_shell_json)" ;;
    bar-icon-size) jq -r '.bar.iconSize // "compact"' <<<"$(read_shell_json)" ;;
    # As kaizian-bar reads it: the background, with the old transparent key as the
    # fallback (kaizian bar transparent writes background and drops that key).
    bar-transparent) jq -r '((.bar.background // (if .bar.transparent == false then "opaque" else "none" end)) == "none") | tostring' <<<"$(read_shell_json)" ;;
    # As kaizian-bar look reads it: transparent, or an opaque background with
    # the bar's fade on (gradient) or off (solid).
    bar-look) jq -r 'if (.bar.background // (if .bar.transparent == false then "opaque" else "none" end)) != "opaque" then "transparent"
                     elif (.appearance.gradient == true) and (.appearance.gradientBar != false) then "gradient"
                     else "solid" end' <<<"$(read_shell_json)" ;;
    bar-gradient) jq -r '((.appearance.gradient // false) | tostring)' <<<"$(read_shell_json)" ;;
    bar-gradient-pinned) jq -r '((.appearance.gradientPinned == true) | tostring)' <<<"$(read_shell_json)" ;;
    gradient-bar) jq -r '((.appearance.gradientBar != false) | tostring)' <<<"$(read_shell_json)" ;;
    gradient-dock) jq -r '((.appearance.gradientDock != false) | tostring)' <<<"$(read_shell_json)" ;;
    gradient-accent) jq -r '((.appearance.gradientAccent == true) | tostring)' <<<"$(read_shell_json)" ;;
    bar-center-anchor) jq -r '.bar.centerAnchor // ""' <<<"$(read_shell_json)" ;;
    # The same switch as the menu's Animations On / Off (kaizian-toggle-animations).
    animations) kaizian-hyprland-animations-off >/dev/null 2>&1 && echo false || echo true ;;
    menu-follow-button) jq -r '(.menu.followButton != false) | tostring' <<<"$(read_shell_json)" ;;
    menu-hotkey-centered) jq -r '(.menu.hotkeyCentered != false) | tostring' <<<"$(read_shell_json)" ;;
    menu-super-key) super_key_choice ;;
    menu-align) jq -r 'if .menu.align == "bar" then "bar" else "button" end' <<<"$(read_shell_json)" ;;
    bar-active-switch-count|bar-network-warning|bar-battery-warnings)
      jq -r --arg field "$(gear_field "$1")" '[ (.bar.layout // {})[][]?
        | select(.id == "org.kaizian.settings") | .[$field] ] | first | . != false' \
        <<<"$(read_shell_json)" ;;
    # Alt-Tab's switches: keys of the Workspaces plugin's layout entry (its manifest schema).
    # Only this workspace is off unless set; scratchpad windows are on unless set off.
    alttab-this-workspace)
      jq -r '[ (.bar.layout // {})[][]? | objects | select(.id == "kaizian.msn-ctrl")
        | .altTabOnlyThisWorkspace ] | first | . == true' <<<"$(read_shell_json)" ;;
    alttab-scratchpads)
      jq -r '[ (.bar.layout // {})[][]? | objects | select(.id == "kaizian.msn-ctrl")
        | .altTabScratchpads ] | first | . != false' <<<"$(read_shell_json)" ;;
    idle-screensaver) jq -r '.idle.screensaver // empty' <<<"$(read_shell_json)" ;;
    idle-lock) jq -r '.idle.lock // empty' <<<"$(read_shell_json)" ;;
    *) return 1 ;;
  esac
}

# The pages that keep their settings in someone else's config file. Same shape
# as the block above — read the value, write it back to undo — but the keys
# are named by what they configure, so they carry a prefix.
setting_current_prefixed() {
  local key=${1:-}
  local name=${key#*:}
  case $key in
    # A display carries which of its settings the key means, since it has
    # more than one that can be put back. The bare form is what earlier
    # versions wrote, when scale was the only one.
    monitor:*:*) monitor_value_now "${name%:*}" "${name##*:}" ;;
    monitor:*) monitor_value_now "$name" scale ;;
    tmux:*) jq -r --arg k "$name" '.values | if has($k) then .[$k] | tostring else empty end' <<<"$(tmux_state)" ;;
    nvim:*) jq -r --arg k "$name" '.values | if has($k) then .[$k] | tostring else empty end' <<<"$(nvim_state)" ;;
    herdr:*) jq -r --arg k "$name" '.values | if has($k) then .[$k] | tostring else empty end' <<<"$(herdr_state)" ;;
    zones:*) zones_get "$name" ;;
    *) return 1 ;;
  esac
}

setting_tracked() {
  setting_current "$1" >/dev/null 2>&1 && return 0
  case ${1:-} in
    monitor:*) [[ -n $(setting_current_prefixed "$1" 2>/dev/null) ]] && return 0 || return 1 ;;
    tmux:*|nvim:*|herdr:*|zones:*) return 0 ;;
  esac
  return 1
}

# Whatever a key is, this is what it is set to now.
setting_value_now() {
  setting_current "$1" 2>/dev/null || setting_current_prefixed "$1" 2>/dev/null
}

# Writing a prefixed key means handing it back to the page that owns it.
setting_write() {
  local key=${1:-} value=${2:-}
  local name=${key#*:}
  # The page's own command records for itself; this call is the mechanism, not
  # a change of its own.
  local OMACONTROL_TRACKING=0
  case $key in
    monitor:*:*) monitor_set "${name%:*}" "${name##*:}" "$value" ;;
    monitor:*) monitor_set "$name" scale "$value" ;;
    tmux:*) app_cmd tmux set "$name" "$value" ;;
    nvim:*) app_cmd nvim set "$name" "$value" ;;
    herdr:*) herdr_cmd set "$name" "$value" ;;
    zones:*) zones_set "$name" "$value" ;;
    *) set_key_apply "$key" "$value" ;;
  esac
}

# Remember what a key was before this window first wrote it, and forget it
# again the moment it is written back to that. Every page that writes through
# its own command calls this rather than reimplementing it.
# $3 is what the setting was *before* the write that prompted this. Reading it
# here instead would read what it has just become, and record the new value as
# the thing to go back to.
track_write() {
  local key=${1:-} value=${2:-} before=${3:-} store original
  store=$(read_store)
  if jq -e --arg k "$key" '(.written // {}) | has($k)' <<<"$store" >/dev/null; then
    original=$(jq -r --arg k "$key" '.written[$k]' <<<"$store")
  else
    original=$before
  fi

  if [[ $value == "$original" ]]; then
    edit_store 'if .written then .written |= del(.[$k]) else . end' --arg k "$key"
  else
    edit_store '.written = ((.written // {}) | (if has($k) then . else .[$k] = $o end))' \
      --arg k "$key" --arg o "$original"
  fi
}

# The keys this window has written and what they were before it did.
written_changed() {
  jq -c '(.written // {}) | keys' <<<"$(read_store)"
}

set_key() {
  local key=${1:-} value=${2:-}

  if setting_tracked "$key"; then
    # Unlike a Hyprland key there is nothing to delete — the value has to be
    # written either way. What goes is only the record that it differs.
    local before after
    before=$(setting_value_now "$key")
    setting_write "$key" "$value"
    # What took, not what was asked for: Hyprland snaps a scale it cannot do
    # exactly, and a mark saying "changed" beside the value it already had is
    # a mark that cannot be cleared.
    after=$(setting_value_now "$key")
    track_write "$key" "${after:-$value}" "$before"
    return
  fi

  set_key_apply "$key" "$value"
}

set_key_apply() {
  local key=${1:-} value=${2:-}
  case $key in
    monitor:*:*) local rest=${key#monitor:}; monitor_set "${rest%:*}" "${rest##*:}" "$value" ;;
    animation-speed)
      [[ $value =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "'$value' is not a speed"
      extras_set animation-speed "$value" 1 ;;
    opaque-windows)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      extras_set opaque-windows "$value" false ;;
    workspace-swipe-reversed)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      extras_set workspace-swipe-reversed "$value" false ;;
    title-bars)
      [[ $value =~ ^(floating|always|never)$ ]] || die "'$value' is not floating, always or never"
      extras_set title-bars "$value" floating ;;
    title-bar-height)
      [[ $value =~ ^[0-9]{2}$ ]] && ((10#$value >= 20 && 10#$value <= 48)) || die "'$value' is not a height from 20 to 48"
      extras_set title-bar-height "$value" 30 ;;
    title-bar-buttons)
      [[ $value == right || $value == left ]] || die "'$value' is not right or left"
      extras_set title-bar-buttons "$value" right ;;
    title-bar-style)
      [[ $value =~ ^(kaizian|circles|gnome)$ ]] || die "'$value' is not kaizian, circles or gnome"
      extras_set title-bar-style "$value" kaizian ;;
    title-bar-circle-colors)
      [[ $value == theme || $value == classic ]] || die "'$value' is not theme or classic"
      extras_set title-bar-circle-colors "$value" theme ;;
    title-bar-close | title-bar-minimize | title-bar-maximize | title-bar-tile)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      extras_set "$key" "$value" "$(extras_default "$key")" ;;
    title-bar-title-align)
      [[ $value == center || $value == left ]] || die "'$value' is not center or left"
      extras_set title-bar-title-align "$value" center ;;
    theme) [[ -n $value ]] || die "no theme given"; kaizian-theme-set "$value" ;;
    font) [[ -n $value ]] || die "no font given"; kaizian font set "$value" ;;
    text-scale) [[ -n $value ]] || die "no text size given"; kaizian display text size "$value" ;;
    nightlight)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      [[ $(nightlight_enabled) == "$value" ]] && return 0
      # Kaizian: the shell's nightlight service owns the temperature. Its
      # off restores the hyprsunset.conf profile in force (the warm base),
      # where the toggle's off would clear the screen to neutral.
      if [[ $(capture kaizian-shell nightlight status) == *enabled* ]]; then
        if [[ $value == true ]]; then kaizian-shell nightlight enable >/dev/null 2>&1
        else kaizian-shell nightlight disable >/dev/null 2>&1; fi
      elif [[ $value == false ]]; then
        # Off is not the toggle's off: 6500 is still a matrix on the screen,
        # and --status reads the last temperature set, so 6500 then identity.
        hyprctl hyprsunset temperature 6500 >/dev/null 2>&1
        hyprctl hyprsunset identity >/dev/null 2>&1
        kaizian-shell -q nightlight refresh >/dev/null 2>&1
      else
        # The toggle starts hyprsunset without redirecting it, and a daemon
        # left holding our stdout keeps bin/omacontrol's output open for ever.
        kaizian-toggle-nightlight >/dev/null 2>&1
      fi ;;
    bar-position)
      case $value in
        top|bottom|left|right) kaizian bar position "$value" ;;
        *) die "bad bar position '$value'" ;;
      esac ;;
    bar-gradient)
      [[ $value == true || $value == false ]] || die "bad gradient '$value'"
      edit_shell_json '.appearance = ((.appearance // {}) | .gradient = $enabled)' --argjson enabled "$value" ;;
    bar-gradient-pinned)
      [[ $value == true || $value == false ]] || die "bad gradient pinned '$value'"
      edit_shell_json '.appearance = ((.appearance // {}) | .gradientPinned = $enabled)' --argjson enabled "$value" ;;
    gradient-bar|gradient-dock|gradient-accent)
      [[ $value == true || $value == false ]] || die "bad gradient '$value'"
      local gradient_key=gradientBar; [[ $key == gradient-dock ]] && gradient_key=gradientDock
      [[ $key == gradient-accent ]] && gradient_key=gradientAccent
      edit_shell_json '.appearance = ((.appearance // {}) | .[$k] = $enabled)' --arg k "$gradient_key" --argjson enabled "$value" ;;
    bar-floating)
      [[ $value == true || $value == false ]] || die "bad bar floating '$value'"
      edit_shell_json '.bar = ((.bar // {}) | .floating = $enabled | if $enabled == false then .compact = false else . end)' --argjson enabled "$value" ;;
    bar-icon-size)
      case $value in
        compact|medium|large) edit_shell_json '.bar = ((.bar // {}) | .iconSize = $size)' --arg size "$value" ;;
        *) die "bad bar icon size '$value'" ;;
      esac ;;
    bar-transparent)
      case $value in
        true|false|toggle) kaizian bar transparent "$value" ;;
        *) die "bad bar transparency '$value'" ;;
      esac ;;
    # Through kaizian-bar, which keeps Hyprland's blur behind a glassy bar in
    # step when the background changes.
    bar-look)
      case $value in
        transparent|gradient|solid) kaizian bar look "$value" ;;
        *) die "bad bar look '$value'" ;;
      esac ;;
    bar-center-anchor)
      [[ -n $value ]] || die "no widget id given"
      edit_shell_json '.bar = ((.bar // {}) | .centerAnchor = $id)' --arg id "$value" ;;
    animations)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      # Earlier versions of this window set animations:enabled itself, which then
      # outranked the toggle: that override goes first.
      if jq -e '(.hyprOriginal // {}) | has("animations")' <<<"$(read_store)" >/dev/null 2>&1; then
        hypr_reset animations
      fi
      if [[ $value == true ]]; then kaizian-toggle-animations on >/dev/null 2>&1
      else kaizian-toggle-animations off >/dev/null 2>&1; fi ;;
    menu-follow-button|menu-hotkey-centered)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      local menu_key=followButton; [[ $key == menu-hotkey-centered ]] && menu_key=hotkeyCentered
      edit_shell_json '.menu = ((.menu // {}) | .[$k] = $enabled)' --arg k "$menu_key" --argjson enabled "$value" ;;
    menu-align)
      case $value in
        bar) edit_shell_json '.menu = ((.menu // {}) | .align = "bar")' ;;
        button) edit_shell_json 'if (.menu | type) == "object" then .menu |= del(.align) else . end' ;;
        *) die "'$value' is not button or bar" ;;
      esac ;;
    menu-super-key)
      [[ $value == menu || $value == runner ]] || die "'$value' is not menu or runner"
      kaizian-menu-keys "$value" >/dev/null ;;
    bar-active-switch-count|bar-network-warning|bar-battery-warnings)
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      edit_shell_json '(.bar.layout[]?[]? | select(.id == "org.kaizian.settings"))
        |= (.[$field] = $enabled)' --arg field "$(gear_field "$key")" --argjson enabled "$value" ;;
    alttab-this-workspace|alttab-scratchpads)
      local alttab_field=altTabOnlyThisWorkspace; [[ $key == alttab-scratchpads ]] && alttab_field=altTabScratchpads
      [[ $value == true || $value == false ]] || die "'$value' is not true or false"
      jq -e '[ (.bar.layout // {})[][]? | objects | select(.id == "kaizian.msn-ctrl") ] | length > 0' \
        <<<"$(read_shell_json)" >/dev/null || die "Workspaces is not on the bar, so there is nowhere to keep this"
      edit_shell_json '(.bar.layout[]?[]? | objects | select(.id == "kaizian.msn-ctrl"))
        |= (.[$field] = $enabled)' --arg field "$alttab_field" --argjson enabled "$value" ;;
    idle-screensaver|idle-lock)
      local field=${key#idle-}
      [[ $value =~ ^[0-9]+$ ]] || die "'$value' is not a number of seconds"
      edit_shell_json '.idle = ((.idle // {}) | .[$field] = ($seconds | tonumber))' \
        --arg field "$field" --arg seconds "$value" ;;
    # "<output>=<value>": both are per display, and the window sends the one
    # the user picked rather than assuming a single screen.
    monitor-scale|monitor-mode)
      local output=${value%%=*} setting=${value#*=}
      [[ -n $output && $output != "$value" ]] || die "expected <output>=<value>"
      monitor_set "$output" "${key#monitor-}" "$setting" ;;
    monitor-forget) monitor_forget "$value" ;;
    layout)
      hypr_set "$key" "$value" || die "unknown key '$key'"
      hypr_layout_default_follow "$value" ;;
    *)
      hypr_set "$key" "$value" || die "unknown key '$key'" ;;
  esac
}

search_cmd() { search_index; }

plugin_cmd() {
  local action=${1:-} id=${2:-}
  # The update sweep is about every plugin at once, so it is the one action
  # that takes no id.
  [[ $action == updates ]] && { plugin_updates; return; }
  [[ $action == updates-cached ]] && { plugin_updates_cache; return; }
  # Everything the page reads.
  [[ $action == poll ]] && { plugins_report; return; }
  [[ $action == self ]] && { self_update_state; return; }
  [[ $action == self-check ]] && { self_check; return; }
  # Adding is the one action whose argument is a git URL rather than an id:
  # there is no id until the clone has been read and validated. `add-run` is
  # the detached half, re-entering after the shell's rescan has torn the
  # caller down. See plugin_add_start.
  [[ $action == add ]] && { plugin_add_start "${2:-}" "${3:-}"; return; }
  [[ $action == add-run ]] && { plugin_add_run "${2:-}" "${3:-}" "${4:-0}"; return; }
  [[ $action == add-clear ]] && { plugin_add_clear; return; }
  [[ -n $id ]] || die "no plugin id given"
  case $action in
    enable) kaizian plugin enable "$id" ;;
    disable) kaizian plugin disable "$id" ;;
    # Removal asks for confirmation and prints what it deleted, so it belongs
    # in a terminal of its own — and one that outlives this window.
    remove)
      setsid bash -lc "kaizian-launch-floating-terminal-with-presentation $(printf '%q' "kaizian-plugin-remove $(printf '%q' "$id")")" >/dev/null 2>&1 &
      disown 2>/dev/null || true ;;
    # Updating asks nothing this window has not already asked — the row says
    # how many commits are coming and what they say — so no terminal. It does
    # detach, because upstream's last act reloads every plugin's QML and would
    # otherwise kill the update it started. See plugin_update_start.
    update) plugin_update_start "$id" ;;
    site) plugin_site "$id" ;;
    # Not for the window to call: this is the detached half, re-entering to do
    # the work after rescanPlugins has torn the caller down.
    update-run) plugin_update_run "$id" "${3:-0}" ;;
    *) die "unknown plugin action '$action'" ;;
  esac
}

compose_cmd() {
  local action=${1:-}
  shift || true
  case $action in
    list) compose_entries ;;
    add) compose_add "${1:-}" "${2:-}" ;;
    remove) compose_remove "${1:-}" ;;
    *) die "unknown compose action '$action'" ;;
  esac
}

# Putting one back: write what it was before, and forget it was ever changed.
# A Hyprland key goes the other way — see hypr_reset, which drops the key and
# lets the value come from wherever it came from before.
setting_reset() {
  local key=${1:-}
  [[ -n $key ]] || die "no setting given"

  # Everything this window has a hand in, each by its own way back. The
  # per-device overrides go through the same door as the rest rather than
  # being cleared behind their backs.
  if [[ $key == --all ]]; then
    local k
    while read -r k; do
      [[ -n $k ]] || continue
      setting_reset "$k"
    done < <(jq -r '(.written // {}) | keys[]' <<<"$(read_store)")
    while read -r k; do
      [[ -n $k ]] || continue
      setting_reset "$k"
    done < <(devices_changed | jq -r '.[]')
    while read -r k; do
      [[ -n $k ]] || continue
      setting_reset "$k"
    done < <(extras_changed | jq -r '.[]')
    hypr_reset --all
    return
  fi

  # A per-device setting is an override like a Hyprland key: clearing it hands
  # the device back to the global setting, so there is nothing to write back.
  local default
  if default=$(extras_default "$key"); then extras_set "$key" "$default" "$default"; return; fi

  if [[ $key == device:* ]]; then
    local rest=${key#device:} name option
    name=${rest%:*}
    option=${rest##*:}
    device_clear "$name" "$option"
    return
  fi

  if setting_tracked "$key"; then
    local original
    original=$(jq -r --arg k "$key" '(.written // {}) | if has($k) then .[$k] else empty end' <<<"$(read_store)")
    [[ -n $original ]] || return 0
    setting_write "$key" "$original"
    edit_store 'if .written then .written |= del(.[$k]) else . end' --arg k "$key"
    # A display keeps no record of its own once it is back to what it was. The
    # rule goes with the last setting on it, and not before: what is left in
    # there is the mode or scale filled in to keep the rule complete, which
    # nobody asked for and which would go on overriding their config.
    if [[ $key == monitor:*:* ]]; then
      local rest=${key#monitor:} display
      display=${rest%:*}
      if jq -e --arg n "$display" '(.written // {}) | keys | any(startswith("monitor:" + $n + ":"))' \
           <<<"$(read_store)" >/dev/null; then
        monitor_unset "$display" "${rest##*:}"
      else
        monitor_forget "$display"
      fi
    fi
    return
  fi

  hypr_reset "$key"
}
