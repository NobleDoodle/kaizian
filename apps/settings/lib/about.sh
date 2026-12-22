# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.
#
# What this machine is. Every line of it is a reading; the page writes nothing
# except the release channel, which is Kaizian's own command.
#
# `fastfetch --format json` answers most of it in one call, and it is already
# on every Kaizian machine because the About screen uses it. Preferring it to
# reading a dozen files under /sys is the same rule as everywhere else here:
# where a tool already knows, ask the tool. It also knows things a naive read
# gets wrong — that a laptop's "model" is the DMI product *family* plus its
# SKU, that a machine can have two GPUs.

about_fastfetch() {
  emit_json "$(capture fastfetch --format json \
    -s OS:Kernel:Host:CPU:GPU:Memory:Uptime)" '[]'
}

about_state() {
  par_begin || { echo '{}'; return; }
  par_run fetch about_fastfetch
  par_run version kaizian_version
  par_run channel kaizian_channel
  par_run updated packages_last_update
  par_run packages about_package_count
  par_run compositor about_compositor
  par_run disk about_disk
  par_run chassis about_chassis
  par_run waiting about_waiting
  par_run age about_os_age
  par_run branding about_branding
  par_run live live_session
  par_wait

  local fetch version channel updated compositor disk age branding chassis waiting packages live
  fetch=$(par_get fetch '[]')
  version=$(par_get version '')
  channel=$(par_get channel '')
  updated=$(par_get updated 0)
  packages=$(par_get packages null)
  compositor=$(par_get compositor '')
  disk=$(emit_json "$(par_get disk '{}')" '{}')
  chassis=$(par_get chassis '')
  waiting=$(emit_json "$(par_get waiting '{}')" '{}')
  age=$(par_get age null)
  branding=$(par_get branding '')
  live=$(par_get live false)
  par_end

  jq -cn \
    --argjson fetch "${fetch:-[]}" \
    --arg version "$version" \
    --arg channel "$channel" \
    --arg updated "$(about_when "$updated")" \
    --arg compositor "$compositor" \
    --argjson disk "${disk:-{\}}" \
    --argjson age "${age:-null}" \
    --arg branding "$branding" \
    --arg chassis "$chassis" \
    --argjson waiting "$waiting" \
    --argjson packages "${packages:-null}" \
    --argjson updatedAt "${updated:-0}" \
    --argjson live "${live:-false}" '''
    # fastfetch answers as a list of modules; keyed by type it reads like a
    # record, which is what every line below wants.
    ( reduce $fetch[] as $m ({}; .[$m.type] = $m.result) ) as $f
    | {
        model: ([ $f.Host.family // $f.Host.name // "", $f.Host.version // "" ]
                | map(select(. != "")) | join(" ")),
        sku: ($f.Host.sku // ""),
        cpu: ($f.CPU.cpu // ""),
        cpuCores: ($f.CPU.cores.physical // null),
        cpuThreads: ($f.CPU.cores.online // $f.CPU.cores.logical // null),
        cpuFrequency: ($f.CPU.frequency.max // null),
        # Two integrated GPUs is a real answer on this hardware, so they are
        # all named rather than the first one being called "the" GPU.
        gpus: [ $f.GPU[]? | .name // "" | select(. != "") ],
        memoryBytes: ($f.Memory.total // null),
        kernel: ([ $f.Kernel.name // "", $f.Kernel.release // "" ]
                 | map(select(. != "")) | join(" ")),
        packages: $packages,
        uptimeSeconds: (if $f.Uptime.uptime then ($f.Uptime.uptime / 1000 | floor) else null end),
        disk: { model: ($disk.model // ""), size: ($disk.size // null) },
        version: $version,
        channel: $channel,
        live: $live,
        lastUpdate: $updated,
        lastUpdateAt: (if $updatedAt > 0 then $updatedAt else null end),
        chassis: $chassis,
        waiting: $waiting,
        compositor: $compositor,
        osAgeDays: $age,
        branding: $branding
      }'''
}

# The drive the system is on, by the name its maker gave it. The Storage page
# measures every drive; this is the one line a bug report wants.
about_disk() {
  local device
  device=$(disk_backing_device "$(disk_root_source)")
  [[ -n $device ]] || { echo '{}'; return; }
  capture lsblk -dn --json --bytes -o MODEL,SIZE "/dev/$device" \
    | jq -c '.blockdevices[0] // {} | { model: ((.model // "") | gsub("^\\s+|\\s+$"; "")), size: (.size // null) }'
}

# The SMBIOS chassis type, which the kernel leaves readable to everyone: a
# laptop is pictured as one. The types are the ones the spec calls portable.
about_chassis() {
  local type
  type=$(cat /sys/class/dmi/id/chassis_type 2>/dev/null)
  case $type in
    8 | 9 | 10 | 11 | 14 | 30 | 31 | 32) printf laptop ;;
    "") ;;
    *) printf desktop ;;
  esac
}

# The same cached count the Packages page shows, so the two pages can never
# give two answers. Never a check of its own: that is a sync over the network.
about_waiting() {
  packages_pending_cached | jq -c '{ count: ((.items // []) | length), checkedAt: (.checkedAt // 0) }'
}

# The last update as a date for people; the page says how long ago beside it.
about_when() {
  (( ${1:-0} > 0 )) || return 0
  LC_TIME=C date -d "@$1" '+%A, %B %-d %Y at %H:%M' 2>/dev/null
}

# Installed packages only, as the Packages page counts them: dpkg also lists
# the ones that were removed and left their configuration behind.
about_package_count() {
  capture dpkg-query -W -f='${db:Status-Abbrev}\n' \
    | awk '/^ii/ { n++ } END { if (n) print n; else print "null" }'
}

kaizian_version() { capture kaizian-version | head -n1; }
kaizian_channel() { capture kaizian-channel current | head -n1; }

about_compositor() {
  local version
  version=$(capture hyprctl version | awk 'NR == 1 { for (i = 1; i <= NF; i++) if ($i ~ /^v?[0-9]+\./) { print $i; exit } }')
  [[ -n ${version:-} ]] && printf 'Hyprland %s (Wayland)' "${version#v}" || printf 'Hyprland (Wayland)'
}

# How long this install has been an install: Kaizian's installer keeps its log on
# the new system (/var/log/kaizian-install.log), written once, at install. A
# filesystem's own creation date is often a later bootloader reinstall.
about_os_age() {
  local birth now
  birth=$(stat -c %Y /var/log/kaizian-install.log 2>/dev/null) || birth=""
  [[ -n $birth ]] || birth=$(stat -c %Y /etc/kaizian/image 2>/dev/null) || { printf 'null'; return; }
  now=$(date +%s)
  printf '%s' $(( (now - birth) / 86400 ))
}

# The ASCII the About screen draws, if the user has set one. Shown as the page's
# mark rather than a logo we chose for them.
about_branding() {
  local file="$HOME_DIR/.config/kaizian/branding/about.txt"
  [[ -r $file ]] && read_file "$file" || true
}

about_cmd() {
  case ${1:-state} in
    state|poll) about_state ;;
    channel) shift
      case ${1:-} in
        stable|test|dev) ;;
        *) die "usage: settings-helper about channel <stable|test|dev>" ;;
      esac
      live_refuse channel
      # Changing channel changes what every future update pulls, so it goes
      # through Kaizian's own command and its confirmation.
      setsid -f kaizian-launch-floating-terminal-with-presentation \
        "kaizian-channel set $1" >/dev/null 2>&1 ;;
    # One block of text, the way a bug report wants it.
    copy) about_text | wl-copy 2>/dev/null || die "could not copy" ;;
    *) die "usage: settings-helper about state|poll|channel <name>|copy" ;;
  esac
}

about_text() {
  about_state | jq -r '''
    def line(k; v): if (v // "") == "" then empty else "\(k): \(v)" end;
    [ line("Model"; .model + (if .sku != "" then " (" + .sku + ")" else "" end)),
      line("CPU"; .cpu),
      line("GPU"; (.gpus | join(", "))),
      line("Memory"; (if .memoryBytes then ((.memoryBytes / 1000000000) | round | tostring) + " GB" else "" end)),
      line("Disk"; (.disk.model + (if .disk.size then " · " + ((.disk.size / 1000000000) | round | tostring) + " GB" else "" end))),
      line("OS"; "Kaizian " + .version + (if .channel != "" then " (" + .channel + " channel)" else "" end)),
      line("Kernel"; .kernel),
      line("Compositor"; .compositor),
      line("Packages"; (if .packages then (.packages | tostring) + " (dpkg)" else "" end)),
      line("OS age"; (if .osAgeDays then (.osAgeDays | tostring) + " days" else "" end))
    ] | join("\n")'''
}
