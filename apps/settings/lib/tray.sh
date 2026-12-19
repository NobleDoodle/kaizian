# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.

# ------------------------------------------------------------------- tray
#
# The bar's tray (kaizian.tray) keeps the icons it hides and pins on its own
# layout entry in shell.json, where the shell's updateEntryInline writes them.
# The Tray page lists the icons themselves from the session (Quickshell's
# SystemTray, in QML) and changes only these lists; the bar follows shell.json
# as soon as it is written.

TRAY_STATE_JQ='{
  onBar: ([ ($cfg.bar.layout // {})[][]? | select(.id == "kaizian.tray") ] | length > 0),
  hidden: ([ ($cfg.bar.layout // {})[][]? | select(.id == "kaizian.tray") ] | first // {} | .hidden // [] | map(tostring)),
  pinned: ([ ($cfg.bar.layout // {})[][]? | select(.id == "kaizian.tray") ] | first // {} | .pinned // [] | map(tostring))
}'

tray_state() {
  jq -cn --argjson cfg "$(read_shell_json)" "$TRAY_STATE_JQ"
}

# tray hide|show <id>: moves an icon between the tray's shown and hidden lists.
tray_cmd() {
  local action=${1:-} id=${2:-}
  [[ -n $id ]] || die "usage: omacontrol tray hide|show <id>"
  [[ $(tray_state | jq -r .onBar) == true ]] || die "the tray is not on the bar"
  case $action in
    hide) edit_shell_json '(.bar.layout[]?[]? | select(.id == "kaizian.tray"))
        |= (.hidden = (((.hidden // []) | map(tostring)) + [$id] | unique) | .pinned = ((.pinned // []) - [$id]))' --arg id "$id" ;;
    show) edit_shell_json '(.bar.layout[]?[]? | select(.id == "kaizian.tray"))
        |= (.hidden = ((.hidden // []) | map(tostring) - [$id]))' --arg id "$id" ;;
    *) die "usage: omacontrol tray hide|show <id>" ;;
  esac
}
