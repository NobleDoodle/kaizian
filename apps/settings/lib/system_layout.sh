# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.

system_layout_state() {
  local raw
  if raw=$(capture kaizian-layout state) && [[ -n $raw ]] && jq -e . <<<"$raw" >/dev/null 2>&1; then
    printf '%s\n' "$raw"
  else
    echo '{"preset":"kaizian","windowMode":"dwindle","dock":{"enabled":false,"position":"bottom","mode":"floating","visibility":"intellihide","iconSize":44,"showLauncher":true,"pinned":[]},"taskbar":{"showLabels":false,"iconSize":22},"bar":{"floating":true,"position":"top","compact":false,"iconSize":"compact"},"presets":[],"active":{"kind":"preset","id":"kaizian"},"saved":[]}'
  fi
}

system_layout_cmd() {
  local sub=${1:-state}
  shift || true
  case $sub in
    state) system_layout_state ;;
    apply|pin|unpin)
      [[ -n ${1:-} ]] || die "usage: settings-helper layout $sub <value>"
      kaizian-layout "$sub" "$1" || die "failed to run kaizian-layout $sub $1"
      ;;
    # --all gives every workspace the mode at once, as Welcome does; without it the
    # workspaces with windows keep theirs.
    window-mode)
      [[ -n ${1:-} && ( -z ${2:-} || ${2:-} == --all ) ]] || die "usage: settings-helper layout window-mode <mode> [--all]"
      kaizian-layout window-mode "$1" ${2:+"$2"} || die "failed to run kaizian-layout window-mode $1${2:+ $2}"
      ;;
    # The workspaces with windows whose layout is not <mode>, as a JSON list of ids, read
    # when Window mode is picked: with none, the page sets every workspace without asking.
    window-mode-others)
      [[ ${1:-} =~ ^(dwindle|floating|scrolling)$ ]] || die "usage: settings-helper layout window-mode-others <mode>"
      local ids
      ids=$(kaizian-hyprland-workspace-layout-default --others "$1") || die "could not read the workspaces"
      jq -cn --arg ids "$ids" '$ids | split("\n") | map(select(test("^[0-9]+$")) | tonumber)'
      ;;
    # Saved layouts (System Layout > Custom). kaizian-layout checks the names; a name
    # already saved is only replaced with --force, which the page adds once it has asked.
    save)
      [[ -n ${1:-} ]] || die "usage: settings-helper layout save <name> [--force]"
      [[ -z ${2:-} || ${2:-} == --force ]] || die "usage: settings-helper layout save <name> [--force]"
      kaizian-layout save "$1" ${2:+"$2"} >/dev/null || die "could not save the layout '$1'"
      ;;
    load|delete)
      [[ -n ${1:-} ]] || die "usage: settings-helper layout $sub <name>"
      kaizian-layout "$sub" "$1" || die "could not $sub the layout '$1'"
      ;;
    rename)
      [[ -n ${1:-} && -n ${2:-} ]] || die "usage: settings-helper layout rename <old> <new>"
      kaizian-layout rename "$1" "$2" >/dev/null || die "could not rename the layout '$1'"
      ;;
    saved) kaizian-layout saved ;;
    dock|taskbar|bar)
      [[ -n ${1:-} && -n ${2:-} ]] || die "usage: settings-helper layout $sub <key> <value>"
      kaizian-layout "$sub" "$1" "$2" || die "failed to update $sub $1"
      ;;
    *) die "unknown layout command '$sub'" ;;
  esac
}
