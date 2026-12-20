# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.
#
# What apt has, what it is costing, and what it is waiting to do (Kaizian is Debian
# underneath, so this reads dpkg and apt). Read-only apart from the housekeeping the
# page offers, each of which is handed to a terminal where apt asks before it acts.
#
# The split that matters here is cheap-vs-network. What is installed, how much room it
# takes and why each package is here is one read of dpkg's database and costs nothing.
# Knowing what is *available* means fetching the package lists, which is a network
# round trip -- so it is cached, stamped, and never made because someone opened a page.

PACKAGES_CACHE="${OMACONTROL_PACKAGES_CACHE:-${XDG_CACHE_HOME:-$HOME_DIR/.cache}/kaizian/omacontrol/updates.json}"
PACKAGES_MAX_AGE=${OMACONTROL_PACKAGES_MAX_AGE:-3600}
# How long a check may stand before the page makes one itself.
PACKAGES_AUTO_AGE=${OMACONTROL_PACKAGES_AUTO_AGE:-86400}
# A private copy of apt's package lists, refreshed without root and without apt's lock
# so asking "what is waiting" never touches the
# system's own lists.
PACKAGES_LISTS="${OMACONTROL_PACKAGES_LISTS:-${XDG_CACHE_HOME:-$HOME_DIR/.cache}/kaizian/omacontrol/apt-lists}"
APT_LOG=/var/log/apt/history.log

# -------------------------------------------------------------- what is here

packages_inventory() {
  par_begin || { echo '{}'; return; }
  par_run rows packages_rows
  par_run orphans packages_orphans
  par_run kernels packages_kernels
  par_wait
  local rows orphans kernels
  rows=$(par_get rows '')
  orphans=$(par_get orphans '[]')
  kernels=$(par_get kernels '[]')
  par_end

  emit_json "$(jq -Rc -s --argjson orphans "${orphans:-[]}" \
    --argjson kernels "${kernels:-[]}" '
    [ split("\n")[] | select(length > 0) | split("\t")
      | { bytes: (.[0] | tonumber? // 0), name: .[2] } ] as $all
    | { installed: ($all | length),
        orphans: ($orphans | length),
        kernels: $kernels,
        diskBytes: ([ $all[] | .bytes ] | add // 0) }' \
    <<<"$rows")" '{}'
}

# Size (bytes), install reason, name and version for every installed package.
# dpkg reports Installed-Size in KiB; the reason is "explicit" for what apt-mark
# lists as manually installed and "dependency" for the rest, as the page expects.
packages_rows() {
  local manual
  manual=$(capture apt-mark showmanual)
  capture dpkg-query -W -f='${db:Status-Abbrev}\t${Installed-Size}\t${Package}\t${Version}\n' \
    | awk -F'\t' -v OFS='\t' '
        NR == FNR { if ($0 != "") manual[$0] = 1; next }
        $1 ~ /^ii/ { print ($2 + 0) * 1024, ($3 in manual ? "explicit" : "dependency"), $3, $4 }' \
      <(printf '%s\n' "$manual") -
}

# What apt would remove as no longer needed.
packages_orphans() {
  emit_json "$(capture apt-get -s -o Debug::NoLocking=1 autoremove \
    | awk '$1 == "Remv" { print $2 }' \
    | jq -Rc -s '[ split("\n")[] | select(length > 0) ]')" '[]'
}

# ------------------------------------------------------------- all of them

packages_all() {
  par_begin || { echo '[]'; return; }
  par_run rows packages_rows
  par_run sources packages_sources
  par_wait
  local rows sources
  rows=$(par_get rows '')
  sources=$(par_get sources '')
  par_end

  # sources: name <TAB> suite ("local" when no configured repository has it).
  emit_json "$(awk -F'\t' -v OFS='\t' '
      NR == FNR { repo[$1] = $2; next }
      { print $1, $2, $3, $4, ($3 in repo ? repo[$3] : "") }' \
      <(printf '%s\n' "$sources") <(printf '%s\n' "$rows") \
    | jq -Rc -s '
      [ split("\n")[] | select(length > 0) | split("\t")
        | { bytes: (.[0] | tonumber? // 0), reason: .[1], name: .[2],
            version: (.[3] // ""),
            repo: (if (.[4] // "") == "" or .[4] == "local" then null else .[4] end),
            foreign: ((.[4] // "") == "local") } ]')" '[]'
}

# Where each installed package comes from: the suite apt lists it under
# (trixie, trixie-backports, mozilla...), or "local" when no repository has it.
packages_sources() {
  capture apt list --installed 2>/dev/null \
    | awk -F'[/ ]' '/\// {
        split($2, s, ",")
        name = $1
        if ($0 ~ /\[installed,local\]/) print name "\tlocal"
        else print name "\t" s[1]
      }'
}

# Which installed packages are kernels: what owns each /boot/vmlinuz-*.
packages_kernels() {
  local images=(/boot/vmlinuz-*)
  [[ -e ${images[0]} ]] || { echo '[]'; return; }
  emit_json "$(capture dpkg-query -S "${images[@]}" \
    | cut -d: -f1 | jq -Rc -s '[ split("\n")[] | select(length > 0) ] | unique')" '[]'
}

# ---------------------------------------------------------------- what is due

packages_pending_cached() {
  [[ -f $PACKAGES_CACHE ]] || { echo '{}'; return; }
  emit_json "$(read_file "$PACKAGES_CACHE")" '{}'
}

packages_stale() {
  [[ ! -f $PACKAGES_CACHE ]] && return 0
  local at
  at=$(packages_pending_cached | jq -r '.checkedAt // 0' 2>/dev/null)
  (( $(date +%s) - ${at:-0} > PACKAGES_MAX_AGE ))
}

packages_fetch() {
  local at
  at=$(packages_pending_cached | jq -r '.checkedAt // 0' 2>/dev/null)
  if (( $(date +%s) - ${at:-0} > PACKAGES_AUTO_AGE )); then
    packages_refresh
  else
    packages_pending_cached
  fi
}

# apt's options for the private lists: its own lists and caches, no lock.
packages_apt_opts() {
  printf '%s\n' -o "Dir::State::Lists=$PACKAGES_LISTS" -o "Dir::Cache=$PACKAGES_LISTS/cache" \
    -o Debug::NoLocking=1 -o APT::Sandbox::User="$(id -un)"
}

packages_refresh() {
  local opts
  mapfile -t opts < <(packages_apt_opts)
  mkdir -p "$PACKAGES_LISTS/partial" "$PACKAGES_LISTS/cache/archives/partial"
  # A longer bound than the other readers get: this is a network fetch.
  timeout 120 apt-get -qq "${opts[@]}" update >/dev/null 2>&1

  local items
  # "name/suite new arch [upgradable from: old]"
  items=$(capture apt "${opts[@]}" list --upgradable 2>/dev/null \
    | awk -F'[/ ]' '/\[upgradable from: / {
        old = $0; sub(/.*\[upgradable from: /, "", old); sub(/\].*/, "", old)
        split($2, s, ",")
        printf "%s\t%s\t%s\t%s\n", $1, old, $3, s[1]
      }' \
    | jq -Rc -s '[ split("\n")[] | select(length > 0) | split("\t")
                   | { name: .[0], installed: .[1], available: .[2], repo: .[3] } ]
                 | unique_by(.name)')

  local explicit sizes
  explicit=$(capture apt-mark showmanual | jq -Rc -s '[ split("\n")[] | select(length > 0) ]')
  sizes=$(packages_sizes "$items")

  local next
  next=$(jq -cn --argjson items "${items:-[]}" \
    --argjson explicit "${explicit:-[]}" --argjson sizes "${sizes:-{\}}" \
    --argjson at "$(date +%s)" '
    { checkedAt: $at,
      items: [ $items[] | . as $row
               | $row + { # Kaizian is several packages: its own by name, and
                          # whatever else its repository carries.
                          kaizian: (($row.name | startswith("kaizian"))
                                    or ($row.repo | contains("-kaizian-"))),
                          explicit: ($explicit | index($row.name) != null),
                          bytes: ($sizes[$row.name] // null) } ] }')
  mkdir -p "$(dirname "$PACKAGES_CACHE")"
  printf '%s\n' "$next" >"$PACKAGES_CACHE" 2>/dev/null
  printf '%s' "$next"
}

# Download size per package, keyed by name, from the candidate version in the
# private lists.
packages_sizes() {
  local names opts
  names=$(jq -r '[ .[] | .name ] | join(" ")' <<<"${1:-[]}" 2>/dev/null)
  [[ -n ${names// /} ]] || { echo '{}'; return; }
  mapfile -t opts < <(packages_apt_opts)
  # shellcheck disable=SC2086
  emit_json "$(capture apt-cache "${opts[@]}" show --no-all-versions $names 2>/dev/null \
    | awk '/^Package: / { p = $2 } /^Size: / && p != "" { print p "\t" $2; p = "" }' \
    | jq -Rc -s '[ split("\n")[] | select(length > 0) | split("\t")
                   | { key: .[0], value: (.[1] | tonumber? // null) } ] | from_entries')" '{}'
}

# ---------------------------------------------------------------- housekeeping

packages_housekeeping() {
  par_begin || { echo '{}'; return; }
  par_run cache du_bytes /var/cache/apt/archives
  par_run conffiles packages_conffiles
  par_wait
  local cache conffiles
  cache=$(par_get cache null)
  conffiles=$(par_get conffiles 0)
  par_end

  jq -cn --argjson cache "${cache:-null}" --argjson conffiles "${conffiles:-0}" \
    '{ cacheBytes: $cache, conffiles: $conffiles }'
}

# Configuration a package update wanted to change and did not: dpkg and ucf leave
# the new version beside yours (.dpkg-dist, .dpkg-new, .ucf-dist).
packages_conffiles() {
  local n
  n=$(capture find /etc -maxdepth 3 \( -name '*.dpkg-dist' -o -name '*.dpkg-new' -o -name '*.ucf-dist' \) | wc -l)
  printf '%s' "${n:-0}"
}

# What apt did, one line per transaction and kind, newest first (twelve at most).
packages_history() {
  [[ -r $APT_LOG ]] || { echo '[]'; return; }
  emit_json "$(capture tail -c 400000 "$APT_LOG" \
    | awk '
      /^Start-Date: / { stamp = $2 "T" substr($3, 1, 5) }
      /^(Install|Upgrade|Remove|Purge|Downgrade): / {
        verb = $1; sub(/:$/, "", verb)
        v = (verb == "Install") ? "installed" : (verb == "Upgrade") ? "upgraded" \
          : (verb == "Downgrade") ? "downgraded" : "removed"
        line = $0; sub(/^[A-Za-z]+: /, "", line)
        # "a:amd64 (1.0), b:amd64 (2.0, 2.1)": packages are what is outside parentheses
        n = 0; first = ""; depth = 0; word = ""
        for (i = 1; i <= length(line); i++) {
          c = substr(line, i, 1)
          if (c == "(") depth++
          else if (c == ")") depth--
          else if (depth == 0 && c == ",") { }
          if (depth == 0 && c ~ /[^ ,()]/) word = word c
          if ((depth > 0 || c == " " || c == "," || i == length(line)) && word != "") {
            n++; if (first == "") { first = word; sub(/:.*/, "", first) }; word = ""
          }
        }
        key = stamp "\t" v
        if (!(key in count)) { order[++m] = key; name[key] = first }
        count[key] += n
      }
      END {
        for (i = m; i >= 1 && i > m - 12; i--) {
          split(order[i], part, "\t")
          printf "%s\t%s\t%s\t%s\n", part[1], part[2], count[order[i]], name[order[i]]
        }
      }' \
    | jq -Rc -s '
      [ split("\n")[] | select(length > 0) | split("\t")
        | { at: .[0], verb: .[1], count: (.[2] | tonumber? // 1), name: .[3] } ]' 2>/dev/null)" '[]'
}

# When the machine was last brought up to date, as an instant. kaizian-last-update
# owns the answer, as epoch seconds or ISO 8601; apt's log is for a machine where
# it has none. The About page reads this too, so the two cannot disagree.
packages_last_update() {
  local said
  said=$(capture kaizian-last-update | head -n1)
  [[ $said =~ ^[0-9]+$ ]] && said=@$said
  if [[ -n $said ]] && said=$(date -d "$said" +%s 2>/dev/null) && (( said > 0 )); then
    echo "$said"
    return
  fi
  [[ -r $APT_LOG ]] || { echo 0; return; }
  local stamp
  stamp=$(capture tail -c 400000 "$APT_LOG" \
    | awk '/^Start-Date: / { s = $2 " " $3 } /^Upgrade: / { last = s } END { print last }')
  [[ -n $stamp ]] || { echo 0; return; }
  date -d "$stamp" +%s 2>/dev/null || echo 0
}

packages_state() {
  par_begin || { echo '{}'; return; }
  par_run inventory packages_inventory
  par_run housekeeping packages_housekeeping
  par_run history packages_history
  par_run updated packages_last_update
  par_run live live_session
  par_wait
  local inventory housekeeping history updated pending live
  inventory=$(par_get inventory '{}')
  housekeeping=$(par_get housekeeping '{}')
  history=$(par_get history '[]')
  updated=$(par_get updated 0)
  live=$(par_get live false)
  par_end
  pending=$(packages_pending_cached)

  jq -cn \
    --argjson inventory "${inventory:-{\}}" \
    --argjson housekeeping "${housekeeping:-{\}}" \
    --argjson history "${history:-[]}" \
    --argjson updated "${updated:-0}" \
    --argjson pending "${pending:-{\}}" \
    --argjson live "${live:-false}" \
    '$inventory + $housekeeping + { history: $history,
                                    live: $live,
                                    updatedAt: $updated,
                                    pending: ($pending.items // []),
                                    checkedAt: ($pending.checkedAt // 0) }'
}

# ------------------------------------------------------------- one of them

packages_info() {
  local name=${1:-}
  [[ -n $name ]] || { echo '{}'; return; }
  local row
  row=$(capture dpkg-query -W -f='${Package}\t${Version}\t${Installed-Size}\t${Homepage}\t${binary:Summary}\n' -- "$name" | head -n1)
  [[ -n $row ]] || { echo '{}'; return; }

  local reason=dependency manual installed required repo
  manual=$(capture apt-mark showmanual)
  grep -Fxq -- "$name" <<<"$manual" && reason=explicit
  # Installed: when dpkg last wrote the package's file list.
  installed=$(date -d "@$(stat -c %Y "/var/lib/dpkg/info/$name.list" 2>/dev/null || stat -c %Y "/var/lib/dpkg/info/$name:amd64.list" 2>/dev/null || echo 0)" +%Y-%m-%d 2>/dev/null)
  required=$(capture apt-cache rdepends --installed --no-recommends --no-suggests --no-enhances "$name" 2>/dev/null \
    | awk 'NR > 2 { gsub(/^[ |]+/, ""); print }' | sort -u | tr '\n' ' ')
  repo=$(packages_sources | awk -F'\t' -v n="$name" '$1 == n { print $2; exit }')

  emit_json "$(jq -Rc --arg reason "$reason" --arg installed "$installed" \
    --arg required "$required" --arg repo "${repo:-}" '
    split("\t") as $f
    | { name: $f[0], version: $f[1], bytes: (($f[2] | tonumber? // 0) * 1024),
        reason: $reason, installed: $installed, url: $f[3],
        requiredBy: ($required | split(" ") | map(select(length > 0))),
        description: ($f[4:] | join("\t")),
        repo: (if $repo == "" or $repo == "local" then null else $repo end),
        foreign: ($repo == "local") }' <<<"$row")" '{}'
}

packages_cmd() {
  case ${1:-state} in
    state|poll) packages_state ;;
    list) packages_all ;;
    refresh) packages_refresh ;;
    fetch) packages_fetch ;;
    stale) packages_stale && echo true || echo false ;;
    info) shift; packages_info "${1:-}" ;;
    # Each of these happens in a terminal, where it says what it will do and asks.
    # kaizian-update and not apt: it takes one snapshot pair around the whole
    # update and refreshes the Limine entries afterwards.
    update) live_refuse update
      setsid -f kaizian-launch-floating-terminal-with-presentation \
      kaizian-update >/dev/null 2>&1 ;;
    clean) setsid -f kaizian-launch-floating-terminal-with-presentation \
      "sudo apt clean" >/dev/null 2>&1 ;;
    orphans) setsid -f kaizian-launch-floating-terminal-with-presentation \
      "sudo apt autoremove --purge" >/dev/null 2>&1 ;;
    # The configuration updates waiting beside yours, each shown as a diff.
    conffiles) setsid -f kaizian-launch-floating-terminal-with-presentation \
      "find /etc -maxdepth 3 \\( -name '*.dpkg-dist' -o -name '*.dpkg-new' -o -name '*.ucf-dist' \\) -print -exec sh -c 'diff -u \"\${1%.*}\" \"\$1\"' _ {} \\; | less -R" >/dev/null 2>&1 ;;
    remove) shift
      [[ -n ${1:-} ]] || die "usage: omacontrol packages remove <name>"
      setsid -f kaizian-launch-floating-terminal-with-presentation \
        "sudo apt purge $(printf '%q' "$1")" >/dev/null 2>&1 ;;
    # Pick from the packages that were asked for (a dependency is not one to remove
    # on its own), Tab for more than one; then apt shows what goes with them.
    pick) setsid -f kaizian-launch-floating-terminal-with-presentation \
      "apt-mark showmanual | fzf -m --prompt='Remove> ' | xargs -r -o sudo apt purge" >/dev/null 2>&1 ;;
    site) shift
      [[ -n ${1:-} ]] || die "usage: omacontrol packages site <name>"
      local url
      url=$(capture dpkg-query -W -f='${Homepage}' -- "$1" | head -n1)
      [[ $url == http://* || $url == https://* ]] || die "no web page for $1"
      setsid -f xdg-open "$url" >/dev/null 2>&1 ;;
    log) setsid -f kaizian-launch-tui "less +G $APT_LOG" >/dev/null 2>&1 ;;
    *) die "usage: omacontrol packages poll|list|refresh|fetch|stale|info <name>|update|clean|orphans|conffiles|remove <name>|pick|site <name>|log" ;;
  esac
}
