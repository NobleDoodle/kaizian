# Kaizian's shared helpers for bash commands, loaded from beside the command's own real path (the
# /usr/bin links lead into /usr/share/kaizian/bin, a dev checkout's into its base/bin):
#
#   source "$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")/../lib/kaizian.sh"
#
# Functions only: sourcing it sets no shell options and runs nothing. tests/kaizian-lib.sh covers
# every function.

# ---- Privileges --------------------------------------------------------------------------------

# as_root <command...>: runs it as root, through sudo unless already root.
as_root() {
  if (( EUID == 0 )); then
    "$@"
  else
    sudo "$@"
  fi
}

# sudo_grants_passwordless <program> [args...]: true when sudo would run exactly this command
# without asking for a password. `sudo -l` alone says only whether a command is permitted, which
# the blanket %wheel rule answers yes to; the long listing prints the matched entry's tags, so
# !authenticate is a grant and nothing else. Under -n it prompts for nothing. The listing is read
# whole: `grep -q` at the end of a pipe can exit before sudo is done writing, and under pipefail
# sudo's SIGPIPE would turn a match into a failure.
sudo_grants_passwordless() {
  local listing
  listing=$(sudo -n -l -l "$@" 2>/dev/null) || return 1
  [[ $listing == *'!authenticate'* ]]
}

# run_privileged <program> [args...]: runs it as root with the fewest prompts: directly when
# already root, through sudo where a sudoers grant needs no password, through sudo's own prompt
# on a terminal, and otherwise through polkit, which shows its prompt on screen for a command
# started from a key binding or the menu.
run_privileged() {
  if (( EUID == 0 )); then
    "$@"
  elif sudo_grants_passwordless "$@"; then
    sudo -n "$@"
  elif [[ -t 0 ]]; then
    sudo "$@"
  else
    pkexec "$@"
  fi
}

# sudo_keepalive: asks for the sudo password once, then keeps the credential fresh in the
# background for as long as this shell runs, for a script with several sudo steps. It sets this
# shell's EXIT trap to stop the refresher; the refresher also stops once the credential is gone.
sudo_keepalive() {
  sudo -v || return
  (
    trap 'kill "$nap" 2>/dev/null; exit' TERM
    while sudo -n true; do
      sleep 60 &
      nap=$!
      wait "$nap"
    done
  ) </dev/null >/dev/null 2>&1 &
  _kaizian_sudo_keepalive_pid=$!
  trap 'kill "$_kaizian_sudo_keepalive_pid" 2>/dev/null' EXIT
}

# notify_seats <title key> <body key> [args...]: a critical notification, in each person's own
# language (cli.json keys, through kaizian-i18n), to everyone signed in at a seat. For what runs
# as root without a session (a system-sleep hook, a system service), whose failures would
# otherwise show nowhere. Never fails.
notify_seats() {
  local uid user home
  while read -r uid user; do
    home=$(getent passwd "$user" | cut -d: -f6)
    [[ -n $home ]] || continue
    runuser -u "$user" -- env HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_RUNTIME_DIR="/run/user/$uid" \
      DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" KAIZIAN_PATH="${KAIZIAN_PATH:-/usr/share/kaizian}" \
      bash -c 'kaizian-notification-send -u critical "$(kaizian-i18n "$1")" "$(kaizian-i18n "$2" "${@:3}")"' _ "$@" \
      </dev/null >/dev/null 2>&1 || true
  done < <(loginctl list-sessions --no-legend 2>/dev/null | awk '$4 ~ /^seat/ { print $2, $3 }' | sort -u)
}

# ---- Hyprland ----------------------------------------------------------------------------------

# Hyprland's socket answers "ok" or an error message, and hyprctl exits 0 either way, so these
# go by the answer. A failure's message goes to stderr.

# hypr_dispatch <lua>: runs a dispatcher expression, such as
# 'hl.dsp.window.pin({ window = "address:0x1" })'.
hypr_dispatch() {
  _hypr_ask dispatch "$1"
}

# hypr_eval <lua>: runs a chunk of Lua in Hyprland's config state, such as 'hl.env("A", "b")'.
hypr_eval() {
  _hypr_ask eval "$1"
}

_hypr_ask() {
  local answer
  answer=$(hyprctl "$1" "$2" 2>&1) || { printf '%s\n' "$answer" >&2; return 1; }
  [[ -z $answer || $answer == ok ]] && return 0
  printf '%s\n' "$answer" >&2
  return 1
}

# lua_quote <value>: prints the value as a Lua string literal, quotes included, for any value put
# into Lua for hypr_dispatch or hypr_eval. Backslash and quote are escaped, and every other
# control character is written as an escape, so no value can end the string or the line.
lua_quote() {
  local value=$1 bs='\' code char escape
  value=${value//"$bs"/"$bs$bs"}
  value=${value//'"'/"$bs\""}
  value=${value//$'\n'/"${bs}n"}
  value=${value//$'\r'/"${bs}r"}
  value=${value//$'\t'/"${bs}t"}
  for code in {1..8} 11 12 {14..31} 127; do
    printf -v char "\\$(printf '%03o' "$code")"
    [[ $value == *"$char"* ]] || continue
    printf -v escape '%s%03d' "$bs" "$code"
    value=${value//"$char"/"$escape"}
  done
  printf '"%s"' "$value"
}

# ---- Chromium-family browsers ------------------------------------------------------------------

# chromium_profile_roots: prints the configuration folder of each Chromium-family browser Kaizian
# supports, one per line, whether it is installed or not.
chromium_profile_roots() {
  local config=${XDG_CONFIG_HOME:-$HOME/.config} browser
  for browser in chromium google-chrome google-chrome-beta google-chrome-unstable \
    BraveSoftware/Brave-Browser BraveSoftware/Brave-Browser-Beta BraveSoftware/Brave-Browser-Nightly \
    BraveSoftware/Brave-Origin BraveSoftware/Brave-Origin-Beta BraveSoftware/Brave-Origin-Nightly \
    microsoft-edge microsoft-edge-dev; do
    printf '%s\n' "$config/$browser"
  done
}

# install_chromium_native_host <host name> <host program>: registers a native messaging host with
# every Chromium-family browser, from default/chromium/native-messaging-hosts/<host name>.json.
# A browser installed later finds it at its first start.
install_chromium_native_host() {
  local name=$1 program=$2 manifest dir
  manifest=$(sed "s|__HOST_PATH__|$program|g" \
    "${KAIZIAN_PATH:-/usr/share/kaizian}/default/chromium/native-messaging-hosts/$name.json") || return
  while IFS= read -r dir; do
    mkdir -p "$dir/NativeMessagingHosts" || return
    printf '%s\n' "$manifest" >"$dir/NativeMessagingHosts/$name.json" || return
  done < <(chromium_profile_roots)
}

# ---- Desktop entries ---------------------------------------------------------------------------

# desktop_escape <value>: prints the value as a Desktop Entry string value (freedesktop Desktop
# Entry Specification, "Value types"). A raw newline would start a new key line, so a value could
# add a second Exec=; backslash goes first, then tab, CR, newline and a leading space.
desktop_escape() {
  local value=$1 bs='\'
  value=${value//"$bs"/"$bs$bs"}
  value=${value//$'\t'/"${bs}t"}
  value=${value//$'\r'/"${bs}r"}
  value=${value//$'\n'/"${bs}n"}
  [[ $value == " "* ]] && value="${bs}s${value# }"
  printf '%s' "$value"
}

# desktop_exec_arg <argument>: prints one Exec argument, double-quoted by the Exec key's rules:
# inside the quotes " ` $ and \ take a backslash, and a literal % becomes %%. The Exec line it
# goes into is then a string value, so it passes through desktop_escape too.
desktop_exec_arg() {
  local value=$1 bs='\'
  value=${value//"$bs"/"$bs$bs"}
  value=${value//'"'/"$bs\""}
  value=${value//'`'/"$bs\`"}
  value=${value//'$'/"$bs\$"}
  value=${value//'%'/%%}
  printf '"%s"' "$value"
}
