# shellcheck shell=bash
#
# Icons: the icon set every theme uses, its folder color and covers, drawn by
# Theme Sync's service (kaizian-theme-sync). The page shows each set from its own files
# (icon_previews.py), with the icons Theme Sync recolors drawn in the current
# theme's colors (kaizian-theme-sync icons preview).
#
#   icons poll                 the service's icon status and a preview of each set
#   icons set <set>            reversal | yaru | adwaita | whitesur, drawn at once
#   icons folders <mode>       background | accent | border | yaru
#   icons covers on|off        plates for app icons Reversal lacks
#   icons apply                draw the icons again

ICONS_BIN=/usr/bin/kaizian-theme-sync

icons_poll() {
  local status previews drawn
  status=$(timeout 15 "$ICONS_BIN" icons status 2>/dev/null)
  jq -e 'type == "object"' >/dev/null 2>&1 <<<"$status" || status='{}'
  # Theme Sync draws each set's folders in this theme's colors into ~/.cache;
  # the previews pick its files up, and the rest of each set from its own.
  drawn=$(timeout 15 "$ICONS_BIN" icons preview 2>/dev/null)
  jq -e 'type == "object"' >/dev/null 2>&1 <<<"$drawn" || drawn='{}'
  previews=$(timeout 20 /usr/bin/python3 -I "$KAIZIAN_SETTINGS_LIB/icon_previews.py" 2>/dev/null <<<"$drawn")
  jq -e 'type == "object"' >/dev/null 2>&1 <<<"$previews" || previews='{}'
  local enabled
  enabled=$(jq -r 'if .frameworks.icons == false then "false" else "true" end' \
    "${XDG_STATE_HOME:-$HOME/.local/state}/kaizian/theme-sync/settings.json" 2>/dev/null || echo true)
  jq -nc --argjson status "$status" --argjson previews "$previews" --argjson enabled "${enabled:-true}" \
    '{status: $status, previews: $previews, enabled: $enabled}'
}

icons_cmd() {
  case ${1:-} in
    poll) icons_poll ;;
    set)
      [[ ${2:-} =~ ^(reversal|yaru|adwaita|whitesur)$ ]] || { echo "icons: no icon set ${2:-}" >&2; return 2; }
      "$ICONS_BIN" icons set "$2" && "$ICONS_BIN" icons apply
      ;;
    folders)
      [[ ${2:-} =~ ^(background|accent|border|yaru)$ ]] || { echo "icons: no folder color ${2:-}" >&2; return 2; }
      "$ICONS_BIN" icons folders "$2"
      ;;
    covers)
      [[ ${2:-} =~ ^(on|off)$ ]] || { echo "icons: on or off" >&2; return 2; }
      "$ICONS_BIN" icons covers "$2" && "$ICONS_BIN" icons apply
      ;;
    apply) "$ICONS_BIN" icons apply ;;
    *) echo "Usage: settings-helper icons poll|set|folders|covers|apply" >&2; return 2 ;;
  esac
}
