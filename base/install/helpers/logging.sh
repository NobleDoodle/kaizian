# run_logged <leaf>: runs one of kaizian-provision-user's install leaves in its own bash with
# errexit. Its output, and a Starting, Completed or Failed line, go to KAIZIAN_INSTALL_LOG_FILE
# (the first-run log), or to stdout when that is unset. A failed leaf doesn't stop the ones after
# it: it is counted in KAIZIAN_INSTALL_FAILURES, and the caller decides what that means.

KAIZIAN_INSTALL_FAILURES=0

kaizian_log_line() {
  local line
  printf -v line '[%(%Y-%m-%d %H:%M:%S)T] %s' -1 "$1"
  if [[ -n ${KAIZIAN_INSTALL_LOG_FILE:-} ]]; then
    printf '%s\n' "$line" >>"$KAIZIAN_INSTALL_LOG_FILE"
  else
    printf '%s\n' "$line"
  fi
}

run_logged() {
  local script=$1 status=0
  local name=${script#"${KAIZIAN_INSTALL%/}/"}

  kaizian_log_line "Starting: $name"
  if [[ -n ${KAIZIAN_INSTALL_LOG_FILE:-} ]]; then
    bash -eE -c 'source "$1"' bash "$script" </dev/null >>"$KAIZIAN_INSTALL_LOG_FILE" 2>&1 || status=$?
  else
    bash -eE -c 'source "$1"' bash "$script" </dev/null 2>&1 || status=$?
  fi

  if (( status == 0 )); then
    kaizian_log_line "Completed: $name"
  else
    kaizian_log_line "Failed: $name (exit code: $status)"
    KAIZIAN_INSTALL_FAILURES=$((KAIZIAN_INSTALL_FAILURES + 1))
  fi
}
