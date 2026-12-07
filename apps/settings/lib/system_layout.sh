# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.

system_layout_state() {
  local raw
  if raw=$(capture kaizian-layout state) && [[ -n $raw ]] && jq -e . <<<"$raw" >/dev/null 2>&1; then
    printf '%s\n' "$raw"
  else
    echo '{"preset":"kaizian","windowMode":"dwindle","dock":{"enabled":false,"position":"bottom","mode":"floating","visibility":"intellihide","iconSize":44,"showLauncher":true,"pinned":[]},"taskbar":{"showLabels":false,"iconSize":22},"bar":{"floating":true,"position":"top","compact":false,"iconSize":"compact"},"presets":[]}'
  fi
}

system_layout_cmd() {
  local sub=${1:-state}
  shift || true
  case $sub in
    state) system_layout_state ;;
    apply|window-mode|pin|unpin)
      [[ -n ${1:-} ]] || die "usage: omacontrol layout $sub <value>"
      kaizian-layout "$sub" "$1" || die "failed to run kaizian-layout $sub $1"
      ;;
    dock|taskbar|bar)
      [[ -n ${1:-} && -n ${2:-} ]] || die "usage: omacontrol layout $sub <key> <value>"
      kaizian-layout "$sub" "$1" "$2" || die "failed to update $sub $1"
      ;;
    *) die "unknown layout command '$sub'" ;;
  esac
}
