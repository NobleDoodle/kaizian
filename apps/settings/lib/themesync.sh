# shellcheck shell=bash
#
# Theme Sync: everything its old bar panel offered, for the Theme Sync page.
# The work is kaizian-theme-sync's (the org.kaizian.theme-sync plugin's service); this
# only reads what it keeps and calls it, with the same arguments the panel did.
#
#   themesync poll                       state of the service, frameworks, icons
#   themesync framework <target> on|off  switch one framework (a sync follows)
#   themesync refresh [target]           synchronize again, all or one
#   themesync restart-mode confirm|off   ask to restart apps after a theme change
#   themesync restart-stale | dismiss-stale

THEMESYNC_BIN=/usr/bin/kaizian-theme-sync
THEMESYNC_TARGETS=" gtk qt-kde dark-reader pear flatpak browsers thunderbird vesktop icons "

themesync_state_dir() { printf '%s' "${XDG_STATE_HOME:-$HOME/.local/state}/kaizian/theme-sync"; }

# The user's copy of the plugin if they have one, else Kaizian's packaged one.
themesync_plugin_dir() {
  local user="$HOME/.config/kaizian/plugins/org.kaizian.theme-sync"
  if [[ -d $user ]]; then printf '%s' "$user"; else printf '%s' "${KAIZIAN_PATH:-/usr/share/kaizian}/plugins/org.kaizian.theme-sync"; fi
}

# A JSON file of the service's, or {} when it is missing, unreadable or not
# JSON: the page shows what it can rather than nothing.
themesync_json_file() {
  local file=$1
  if [[ -f $file && ! -L $file ]] && jq -e 'type == "object"' "$file" >/dev/null 2>&1; then
    jq -c . "$file"
  else
    echo '{}'
  fi
}

themesync_poll() {
  if [[ ! -x $THEMESYNC_BIN ]]; then
    jq -nc --argjson plugin "$([[ -d $(themesync_plugin_dir) ]] && echo true || echo false)" \
      '{installed: false, plugin: $plugin}'
    return
  fi
  local dir version service qt_locked icons
  dir=$(themesync_state_dir)
  version=$(timeout 5 "$THEMESYNC_BIN" --version 2>/dev/null | awk '{ print $NF; exit }')
  systemctl --user is-active --quiet kaizian-theme-sync.service && service=true || service=false
  # Kaizian themes Qt itself (qtengine), so Qt/KDE is locked off there.
  qt_locked=false
  [[ -e ${KAIZIAN_PATH:-/usr/share/kaizian}/bin/kaizian-theme-set-qt ]] && qt_locked=true
  icons=$(timeout 15 "$THEMESYNC_BIN" icons status 2>/dev/null)
  jq -e 'type == "object"' >/dev/null 2>&1 <<<"$icons" || icons='{}'
  jq -nc --arg version "$version" --argjson service "$service" --argjson qtLocked "$qt_locked" \
    --argjson settings "$(themesync_json_file "$dir/settings.json")" \
    --argjson status "$(themesync_json_file "$dir/status.json")" \
    --argjson icons "$icons" \
    --argjson plugin "$([[ -d $(themesync_plugin_dir) ]] && echo true || echo false)" \
    '{installed: true, plugin: $plugin, version: $version, service: $service, qtLocked: $qtLocked,
      settings: $settings, status: $status, icons: $icons}'
}

themesync_cmd() {
  case ${1:-} in
    poll) themesync_poll ;;
    framework)
      [[ $THEMESYNC_TARGETS == *" ${2:-} "* ]] || { echo "themesync: no framework ${2:-}" >&2; return 2; }
      case ${3:-} in on) on=true ;; off) on=false ;; *) echo "themesync: on or off" >&2; return 2 ;; esac
      "$THEMESYNC_BIN" --target="$2" --set-enabled="$on"
      ;;
    refresh)
      local target=${2:-all}
      [[ $target == all || $THEMESYNC_TARGETS == *" $target "* ]] || { echo "themesync: no framework $target" >&2; return 2; }
      "$THEMESYNC_BIN" --target="$target" --force
      ;;
    restart-mode)
      [[ ${2:-} == confirm || ${2:-} == off ]] || { echo "themesync: confirm or off" >&2; return 2; }
      "$THEMESYNC_BIN" --restart-mode="$2"
      ;;
    restart-stale) "$THEMESYNC_BIN" restart-stale ;;
    dismiss-stale) "$THEMESYNC_BIN" dismiss-stale ;;
    *) echo "Usage: omacontrol themesync poll|framework|refresh|restart-mode|restart-stale|dismiss-stale" >&2; return 2 ;;
  esac
}
