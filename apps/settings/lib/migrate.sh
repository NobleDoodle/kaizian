# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.
#
# Carrying an OmaSettings install over, from inside the window. The work is
# bin/omacontrol-migrate's; this decides when to offer it and runs it where the
# window cannot kill it.

OMASETTINGS_STORE_PATH="$(dirname "$STORE")/omasettings.json"
OMASETTINGS_LUA_PATH="$HYPR_DIR/omasettings.lua"
MIGRATE_SCRIPT="$(dirname "$OMACONTROL_BIN")/omacontrol-migrate"
# In the state directory beside the rollbacks, not the cache: a cache
# directory made for a log is one the migration then cannot move the old
# cache into.
MIGRATE_LOG="$HOME_DIR/.local/state/omacontrol/migrate.log"
MIGRATE_LAST="$HOME_DIR/.local/state/omacontrol/migrate-last.json"

# Offered only while there is something to bring and nothing it would land on,
# and not while a run is under way. Once a setting has been changed in
# Kaizian Settings the script refuses without --force, and a button that can only
# fail is worse than no button: that case is the README's, by hand. The script
# answers, so the two cannot disagree.
#
# A run that failed leaves the offer up with what went wrong under it, since
# from the window a failure would otherwise look like a button that did
# nothing.
migrate_pending() {
  # OmaSettings never existed on Kaizian: there is nothing to bring across.
  echo null
}

migrate_cmd() {
  local action=${1:-check}
  case $action in
    check) bash "$MIGRATE_SCRIPT" ;;
    apply) shift; bash "$MIGRATE_SCRIPT" --apply "$@" ;;
    # Detached, because the migration rewrites shell.json, and the shell may
    # answer by reloading its plugins — this window among them — part-way
    # through. Whether to come back is decided now, while there is still a
    # window to ask.
    start)
      local reopen=0
      window_open && reopen=1
      setsid bash "$OMACONTROL_BIN" migrate run "$reopen" >/dev/null 2>&1 &
      disown 2>/dev/null || true ;;
    run)
      local reopen=${2:-0} status message
      mkdir -p "$(dirname "$MIGRATE_LOG")"
      bash "$MIGRATE_SCRIPT" --apply >"$MIGRATE_LOG" 2>&1
      status=$?
      # The script's first complaint is the reason; it leads with its own
      # name, which the notice does not need.
      message=$(grep -m1 '^omacontrol-migrate: ' "$MIGRATE_LOG" | sed 's/^omacontrol-migrate: //')
      jq -cn --argjson ok "$([[ $status -eq 0 ]] && echo true || echo false)" \
        --arg message "${message:-it exited with $status}" --argjson at "$(date +%s)" \
        '{ ok: $ok, message: $message, at: $at }' >"$MIGRATE_LAST"
      (( reopen == 1 )) && reopen_window overview ;;
    *) die "usage: omacontrol migrate check|apply|start|run" ;;
  esac
}
