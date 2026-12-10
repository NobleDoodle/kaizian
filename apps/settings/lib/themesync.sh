# shellcheck shell=bash
#
# Theme Sync: everything its bar panel used to offer, for the Theme Sync page.
# The work is hyprchroma's (the org.kaizian.chroma plugin's service); this
# only reads what it keeps and calls it, with the same arguments the panel did.
#
#   themesync poll                       state of the service, frameworks, icons
#   themesync framework <target> on|off  switch one framework (a sync follows)
#   themesync refresh [target]           synchronize again, all or one
#   themesync restart-mode confirm|off   ask to restart apps after a theme change
#   themesync icons set <set>            reversal | yaru | adwaita | whitesur
#   themesync icons folders <mode>       background | accent | border | yaru | next
#   themesync icons covers on|off        plates for app icons Reversal lacks
#   themesync icons apply                draw the icons again
#   themesync restart-stale | dismiss-stale
#   themesync setup [--reversal|--yaru] | uninstall   (in a terminal)

THEMESYNC_BIN=/usr/bin/hyprchroma
THEMESYNC_TARGETS=" gtk qt-kde dark-reader pear flatpak browsers thunderbird vesktop icons "

themesync_state_dir() { printf '%s' "${XDG_STATE_HOME:-$HOME/.local/state}/hyprchroma"; }

themesync_plugin_dir() { printf '%s' "$HOME/.config/omarchy/plugins/org.kaizian.chroma"; }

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
  systemctl --user is-active --quiet hyprchromad.service && service=true || service=false
  # Kaizian themes Qt itself (qtengine), so Qt/KDE is locked off there.
  qt_locked=false
  [[ -e ${OMARCHY_PATH:-/usr/share/omarchy}/bin/omarchy-theme-set-qt ]] && qt_locked=true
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

themesync_terminal() {
  local script
  script="$(themesync_plugin_dir)/bin/$1"
  shift
  [[ -x $script ]] || { echo "themesync: $script is missing" >&2; return 1; }
  setsid omarchy-launch-floating-terminal-with-presentation "$script" "$@" >/dev/null 2>&1 &
}

themesync_cmd() {
  case ${1:-} in
    poll) themesync_poll ;;
    framework)
      [[ $THEMESYNC_TARGETS == *" ${2:-} "* ]] || { echo "themesync: no framework ${2:-}" >&2; return 2; }
      case ${3:-} in on) on=true ;; off) on=false ;; *) echo "themesync: on or off" >&2; return 2 ;; esac
      "$THEMESYNC_BIN" --target="$2" --set-enabled="$on" --notify
      ;;
    refresh)
      local target=${2:-all}
      [[ $target == all || $THEMESYNC_TARGETS == *" $target "* ]] || { echo "themesync: no framework $target" >&2; return 2; }
      "$THEMESYNC_BIN" --target="$target" --force --notify
      ;;
    restart-mode)
      [[ ${2:-} == confirm || ${2:-} == off ]] || { echo "themesync: confirm or off" >&2; return 2; }
      "$THEMESYNC_BIN" --restart-mode="$2"
      ;;
    icons)
      case ${2:-} in
        set) [[ ${3:-} =~ ^(reversal|yaru|adwaita|whitesur)$ ]] || { echo "themesync: no icon set ${3:-}" >&2; return 2; } ;;
        folders) [[ ${3:-} =~ ^(background|accent|border|yaru|next)$ ]] || { echo "themesync: no folder mode ${3:-}" >&2; return 2; } ;;
        covers) [[ ${3:-} =~ ^(on|off)$ ]] || { echo "themesync: on or off" >&2; return 2; } ;;
        apply) ;;
        *) echo "themesync: icons set|folders|covers|apply" >&2; return 2 ;;
      esac
      "$THEMESYNC_BIN" icons "${@:2:2}"
      ;;
    restart-stale) "$THEMESYNC_BIN" restart-stale --notify ;;
    dismiss-stale) "$THEMESYNC_BIN" dismiss-stale ;;
    setup)
      case ${2:-} in ""|--reversal|--yaru) ;; *) echo "themesync: setup [--reversal|--yaru]" >&2; return 2 ;; esac
      themesync_terminal hyprchroma-setup ${2:+"$2"}
      ;;
    uninstall) themesync_terminal hyprchroma-uninstall ;;
    *) echo "Usage: omacontrol themesync poll|framework|refresh|restart-mode|icons|restart-stale|dismiss-stale|setup|uninstall" >&2; return 2 ;;
  esac
}
