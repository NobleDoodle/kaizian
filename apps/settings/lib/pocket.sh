# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.

# ----------------------------------------------------------------- pocket
#
# The pocket (org.kaizian.pocket) is the bar's drawer: the widgets it holds sit
# behind one mark and slide out while the pointer is on it. What it holds is
# its own `members` list, on its own layout entry in shell.json; the shell
# hands the entry to the running pocket as soon as the file changes. The
# Pocket page toggles widgets in and out of that list, nothing finer: which
# screens the pocket stays open or shut on is set on the pocket itself.
#
# The application icons (status notifier items) sit in the bar's icon strip
# (kaizian.tray), which the pocket usually holds; the strip keeps the icons it
# hides on its own entry. The page shows those icons too, named for what they
# are to the user: icons applications put on the bar.

POCKET_ID="org.kaizian.pocket"
POCKET_ICONS_ID="kaizian.tray"

# A layout entry is an id or an object with one; a list setting is an array of
# ids (or of objects with ids), or a comma or space separated string, as the
# pocket itself reads them.
POCKET_STATE_JQ='
  def entries: ($cfg.bar.layout // {})[][]? | if type == "object" then . else {id: .} end;
  def ids: if type == "string" then split("[,[:space:]]+"; "")
           elif type == "array" then map(if type == "object" then .id else . end)
           else [] end | map(select(type == "string" and . != "")) | unique;
  ([entries | select(.id == "'"$POCKET_ID"'")] | first) as $pocket
  | ([entries | select(.id == "'"$POCKET_ICONS_ID"'")] | first) as $icons
  | {
      onBar: ($pocket != null),
      members: (($pocket // {}).members // [] | ids),
      icons: {
        onBar: ($icons != null),
        hidden: (($icons // {}).hidden // [] | ids)
      }
    }'

pocket_state() {
  jq -cn --argjson cfg "$(read_shell_json)" "$POCKET_STATE_JQ"
}

# The pocket's entry as an object, so a bare id can take a members list.
pocket_entry_objects() {
  edit_shell_json '(.bar.layout[]?) |= (if type == "array" then map(if . == $id then {id: .} else . end) else . end)' --arg id "$POCKET_ID"
}

# pocket tuck|free <id>: puts a widget behind the pocket's mark, or takes it out.
# pocket icon hide|show <id>: hides an application's icon, or shows it again.
pocket_cmd() {
  local action=${1:-} id=${2:-}
  case $action in
    tuck|free)
      [[ -n $id ]] || die "usage: settings-helper pocket tuck|free <widget id>"
      [[ $id != "$POCKET_ID" ]] || die "the pocket cannot hold itself"
      [[ $(pocket_state | jq -r .onBar) == true ]] || die "the pocket is not on the bar"
      pocket_entry_objects
      case $action in
        tuck) edit_shell_json '(.bar.layout[]?[]? | objects | select(.id == $pocket))
            |= (.members = ((.members // []) | (if type == "string" then split("[,[:space:]]+"; "") else map(if type == "object" then .id else . end) end)
                              | map(select(type == "string" and . != "")) + [$id] | unique))' --arg pocket "$POCKET_ID" --arg id "$id" ;;
        free) edit_shell_json '(.bar.layout[]?[]? | objects | select(.id == $pocket))
            |= (.members = ((.members // []) | (if type == "string" then split("[,[:space:]]+"; "") else map(if type == "object" then .id else . end) end)
                              | map(select(type == "string" and . != "")) - [$id]))' --arg pocket "$POCKET_ID" --arg id "$id" ;;
      esac ;;
    icon)
      local which=${2:-} icon=${3:-}
      [[ -n $icon ]] || die "usage: settings-helper pocket icon hide|show <icon id>"
      [[ $(pocket_state | jq -r .icons.onBar) == true ]] || die "the application icons are not on the bar"
      case $which in
        hide) edit_shell_json '(.bar.layout[]?[]? | objects | select(.id == $strip))
            |= (.hidden = (((.hidden // []) | map(tostring)) + [$id] | unique) | .pinned = ((.pinned // []) - [$id]))' --arg strip "$POCKET_ICONS_ID" --arg id "$icon" ;;
        show) edit_shell_json '(.bar.layout[]?[]? | objects | select(.id == $strip))
            |= (.hidden = ((.hidden // []) | map(tostring) - [$id]))' --arg strip "$POCKET_ICONS_ID" --arg id "$icon" ;;
        *) die "usage: settings-helper pocket icon hide|show <icon id>" ;;
      esac ;;
    *) die "usage: settings-helper pocket tuck|free <widget id> | pocket icon hide|show <icon id>" ;;
  esac
}
