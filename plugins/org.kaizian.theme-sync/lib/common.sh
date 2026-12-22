# shellcheck shell=bash
# Theme Sync's shared bash: the trusted PATH and the palette. Sourced by absolute path, before
# PATH is pinned, by bin/kaizian-theme-sync, lib/sync-gtk-theme and the theme hook.

# Commands come only from root-owned directories nobody else can write, never from the inherited
# PATH: these scripts run unattended from a user service and theme hooks (see lib/safe_io.py).
# /usr/bin/stat is named absolutely because it is the trust root the check rests on. The overflow
# uid stands in for root under systemd's sandboxing, where /usr's owner is not mapped; where it is
# mapped it is the nobody account, and trusted with nothing.
trusted_path() {
  local directory owner mode trusted="" unmapped="" overflow inside count
  if [[ -r /proc/self/uid_map ]] && overflow=$(</proc/sys/kernel/overflowuid); then
    unmapped=$overflow
    while read -r inside _ count; do
      (( overflow >= inside && overflow < inside + count )) && unmapped=""
    done < /proc/self/uid_map
  fi
  for directory in /usr/bin /usr/share/kaizian/bin; do
    [[ -d $directory ]] || continue
    read -r owner mode < <(/usr/bin/stat -Lc '%u %a' "$directory" 2>/dev/null) || continue
    [[ $owner == 0 || ( -n $unmapped && $owner == "$unmapped" ) ]] || continue
    (( (8#$mode & 8#022) == 0 )) || continue
    trusted="${trusted:+$trusted:}$directory"
  done
  # With stat unavailable there is nothing to check against: the same fixed set, never the
  # inherited PATH.
  printf '%s' "${trusted:-/usr/bin:/usr/share/kaizian/bin}"
}

# The palette, read once into PALETTE from "key<TAB>value" lines: each resolver run costs a
# process start, and a sync reads more than fifty keys.
declare -A PALETTE
palette_read() {
  local key value
  while IFS=$'\t' read -r key value; do
    [[ -n $key ]] && PALETTE[$key]=$value
  done
}

# A palette color, checked as #rrggbb, so what reaches a stylesheet can choose colors and nothing
# else. It never loads: every caller is $(color x), a subshell that would discard what it read.
color() {
  local value=${PALETTE[$1]:-}
  if [[ ! $value =~ ^#[0-9A-Fa-f]{6}$ ]]; then
    printf '%s: invalid palette color %s: %s\n' "${0##*/}" "$1" "$value" >&2
    exit 1
  fi
  printf '%s' "$value"
}

palette_mode() {
  if [[ ${PALETTE[mode]:-dark} == light ]]; then printf 'light'; else printf 'dark'; fi
}
