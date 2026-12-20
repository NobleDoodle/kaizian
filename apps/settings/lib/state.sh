# Part of Kaizian Settings. Sourced by bin/omacontrol; not run on its own.

# ------------------------------------------------------------------- state

# Kaizian: the shell's nightlight service decides what "on" means. Kaizian's
# toggle calls anything under 6000 K on, so a warm everyday base temperature
# in hyprsunset.conf (5800 K here) read as night light; the night light service only
# counts its own night temperature or warmer.
nightlight_status() {
  local status
  status=$(capture kaizian-shell nightlight status)
  if [[ -n $status ]] && jq -e 'has("enabled")' <<<"$status" >/dev/null 2>&1; then
    printf '%s\n' "$status"; return
  fi
  capture kaizian-toggle-nightlight --status
}

nightlight_enabled() {
  local status
  status=$(nightlight_status)
  [[ -n $status ]] && jq -r '.enabled == true' <<<"$status" 2>/dev/null && return
  echo false
}

# The handful of answers that are a pipeline rather than a single call. They
# are functions so they can be handed to par_run whole, arguments and all.
#
# kaizian-theme-list finds every directory under the theme folders, dotted ones
# included, so anything a stray tool left behind there shows up as a theme. A
# theme is never hidden; drop those.
state_themes() { capture kaizian-theme-list | grep -v '^\.' | lines_to_array; }
state_fonts() { capture kaizian font list | lines_to_array; }
state_theme() { capture kaizian-theme-current | head -n1; }
state_font() { capture kaizian font current | head -n1; }
state_textscale() { capture kaizian display text size | grep -oE '[0-9]+(\.[0-9]+)?' | head -n1; }
state_monitors() { monitor_state 2>/dev/null || echo '[]'; }

# Speed, full opacity and title bars are not keywords, so they ride along with the ones
# that are: the window asks for them the same way and does not have to know
# the difference.
# Whether this session has the lighter look for a screen drawn without a GPU
# (default/hypr/software-rendering.lua, o.software_rendering_defaults): blur and
# shadows are kept off there, so their switches cannot turn them on.
software_rendering_look() {
  local marker=${XDG_RUNTIME_DIR:-}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/kaizian-software-rendering
  if [[ -n ${XDG_RUNTIME_DIR:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && -e $marker &&
    ! -e $HOME/.local/state/kaizian/toggles/animations-without-gpu ]]; then
    echo true
  else
    echo false
  fi
}

state_hypr() {
  jq -c --argjson software "$(software_rendering_look)" \
    --argjson speed "$(extras_get animation-speed 1)" \
    --argjson opaque "$(extras_get opaque-windows false)" \
    --argjson swipe "$(extras_get workspace-swipe-reversed false)" \
    --arg bars "$(extras_get title-bars floating)" \
    --argjson height "$(extras_get title-bar-height 30)" \
    --arg buttons "$(extras_get title-bar-buttons right)" \
    --arg style "$(extras_get title-bar-style kaizian)" \
    --arg circles "$(extras_get title-bar-circle-colors theme)" \
    --argjson close "$(extras_get title-bar-close true)" \
    --argjson minimize "$(extras_get title-bar-minimize true)" \
    --argjson maximize "$(extras_get title-bar-maximize true)" \
    --argjson tile "$(extras_get title-bar-tile false)" \
    --arg align "$(extras_get title-bar-title-align center)" \
    --argjson colors "$(title_bar_colors)" \
    --argjson canmin "$(kaizian-window can-minimize >/dev/null 2>&1 && echo true || echo false)" \
    --argjson installed "$(title_bars_installed)" \
    '. + { "animation-speed": $speed, "opaque-windows": $opaque, "title-bars": $bars,
      "title-bar-height": $height, "title-bar-buttons": $buttons, "title-bar-style": $style,
      "title-bar-circle-colors": $circles,
      "title-bar-close": $close, "title-bar-minimize": $minimize, "title-bar-maximize": $maximize,
      "title-bar-tile": $tile, "title-bar-title-align": $align, "title-bar-colors": $colors,
      "title-bar-can-minimize": $canmin,
      "title-bars-installed": $installed, "software-rendering": $software,
      "workspace-swipe-reversed": $swipe }' <<<"$(hypr_state)"
}

# Everything this window has a hand in: the Hyprland keys it overrides, the
# values it wrote into other people's config, and the per-device overrides,
# which are their own kind of override again.
state_changed() {
  jq -c -s 'add' <(hypr_changed) <(written_changed) <(devices_changed) <(extras_changed)
}

# Each group asks the system which of its entries is current, by running the
# check each entry carries — so the four of them together were the longest
# thing in a state read, and asking them one after another inside a single
# producer made that the critical path. They are four questions, so they are
# four producers.

# What the Bar page reads, as one expression, because it is read two ways: as
# part of the whole document, and alone when a bar edit needs nothing else
# re-read. Written out twice it would drift, and the page would show one shape
# or the other depending on which read answered last.
# What a tap of Super opens: menu or runner, as kaizian-menu-keys reads it.
super_key_choice() {
  local value=""
  [[ -r $HOME_DIR/.config/kaizian/defaults/super-key ]] && read -r value <"$HOME_DIR/.config/kaizian/defaults/super-key"
  [[ $value == runner ]] && echo runner || echo menu
}

BAR_STATE_JQ='{
  position: (($cfg.bar.position // "top") | tostring),
  floating: ($cfg.bar.floating != false),
  iconSize: (($cfg.bar.iconSize // "compact") | tostring),
  # As kaizian-bar reads it: transparent is a background of none. Setting it
  # writes .bar.background and drops .bar.transparent, so reading that key
  # alone left the switch off for ever.
  transparent: (($cfg.bar.background // (if $cfg.bar.transparent == false then "opaque" else "none" end)) == "none"),
  # Effects > Gradient: in shell.json beside the bar, as it styles the dock too.
  # Unset reads as off for both: a new install has them written (gradient on,
  # pinned off, chroot/defaults.sh), so off is what a pinned bar gets there too.
  gradient: (($cfg.appearance.gradient // false) == true),
  gradientPinned: (($cfg.appearance.gradientPinned // false) == true),
  # The bar and the dock each have a switch under the global one: unset is on, so the global switch
  # alone still does what it did.
  gradientBar: ($cfg.appearance.gradientBar != false),
  gradientDock: ($cfg.appearance.gradientDock != false),
  # Off (unset) the top of the fade is a lighter shade of the theme background; on, the accent tint.
  gradientAccent: ($cfg.appearance.gradientAccent == true),
  centerAnchor: (($cfg.bar.centerAnchor // "") | tostring),
  # The Kaizian menu (shell.json menu): out of the button it was opened from,
  # and in the middle of the screen from the hotkey; both on unless set false.
  # superKey is what a tap of Super opens (kaizian-menu-keys), passed in.
  menu: {
    followButton: ($cfg.menu.followButton != false),
    hotkeyCentered: ($cfg.menu.hotkeyCentered != false),
    align: (if $cfg.menu.align == "bar" then "bar" else "button" end),
    superKey: $superKey
  },
  # The gear absent from the bar has no entry, and reads as every default.
  gear: ([ ($cfg.bar.layout // {})[][]? | select(.id == "org.kaizian.settings") ]
    | (first // {}) | {
      activeSwitchCount: (.showActiveSwitchCount != false),
      networkWarning: (.showNetworkWarning != false),
      batteryWarnings: (.showBatteryWarnings != false)
    }),
  # Workspaces (kaizian.msn-ctrl): the switches of Alt-Tab are keys of its layout entry. Off the
  # bar it has no entry, so they have nowhere to be kept.
  workspaces: ([ ($cfg.bar.layout // {})[][]? | objects | select(.id == "kaizian.msn-ctrl") ]
    | { onBar: (length > 0),
        altTabOnlyThisWorkspace: ((first // {}).altTabOnlyThisWorkspace == true),
        altTabScratchpads: ((first // {}).altTabScratchpads != false) }),
  # Just the ids, in bar order: the window pairs them with the plugin
  # list for names. Settings needed by this page are read separately;
  # the rest stay in shell.json for the widget to read.
  layout: {
    left: [($cfg.bar.layout.left // [])[] | .id],
    center: [($cfg.bar.layout.center // [])[] | .id],
    right: [($cfg.bar.layout.right // [])[] | .id]
  },
  # A spacer is nothing but its width, so a row cannot describe itself
  # without it. Null for every other widget, and in step with the ids
  # above, since a spacer is named by its place rather than by an id.
  # The settings of a widget are the keys of its layout entry beside the
  # id, so the width is read from there and not from a nested object.
  # (No apostrophes in here: this whole filter is one single-quoted
  # string, and one would end it.)
  sizes: {
    left: [($cfg.bar.layout.left // [])[] | if .id == "kaizian.spacer" then ((.size // 12) | tonumber? // 12) else null end],
    center: [($cfg.bar.layout.center // [])[] | if .id == "kaizian.spacer" then ((.size // 12) | tonumber? // 12) else null end],
    right: [($cfg.bar.layout.right // [])[] | if .id == "kaizian.spacer" then ((.size // 12) | tonumber? // 12) else null end]
  }
}'

# A scoped read. The window answers a click with one of these: a bar edit
# waits on shell.json and nothing else, where the whole document waits on
# bluetoothctl, the battery daemon and the default-browser check — none of
# which the page being refreshed shows.
#
# It is a fast path and never the only one: whatever asks for a slice asks for
# the whole document a moment behind it, so a page that names too few slices
# updates late rather than showing something untrue.
# A scoped read: the same producers as the whole document, but only the ones
# named. The window answers a click with one of these — a bar edit waits on
# shell.json alone, a tmux edit on the tmux server, where the whole document
# waits on bluetoothctl, the battery daemon and the default-browser check no
# matter which page asked.
#
# Every name here is a key of the document, and every value comes from the
# same producer the full read uses, so a slice cannot say something the whole
# read would not.
#
# It is a fast path and never the only one: whatever asks for slices asks for
# the whole document a moment behind them, so a caller that names too few
# leaves the window a moment late rather than wrong.
state_slice() {
  local name=${1:-}
  case $name in
    # Straight from shell.json, and the only two that need no producer at all.
    bar) jq -cn --argjson cfg "$(read_shell_json)" --arg superKey "$(super_key_choice)" "{ bar: $BAR_STATE_JQ }" ;;
    idle) jq -cn --argjson cfg "$(read_shell_json)" \
      '{ idle: { screensaver: (($cfg.idle.screensaver // 150) | tonumber? // 150),
                 lock: (($cfg.idle.lock // 300) | tonumber? // 300) } }' ;;
    pocket) jq -cn --argjson cfg "$(read_shell_json)" "{ pocket: ($POCKET_STATE_JQ) }" ;;

    # Words rather than documents, so they are quoted as words.
    theme) jq -cn --arg v "$(state_theme)" '{ theme: $v }' ;;
    font) jq -cn --arg v "$(state_font)" '{ font: $v }' ;;
    textScale) jq -cn --arg v "$(state_textscale)" '{ textScale: (($v | tonumber?) // 1) }' ;;

    themes) jq -cn --argjson v "$(state_themes)" '{ themes: $v }' ;;
    fonts) jq -cn --argjson v "$(state_fonts)" '{ fonts: $v }' ;;
    nightlight) jq -cn --argjson v "$(nightlight_enabled)" '{ nightlight: $v }' ;;

    hypr) jq -cn --argjson v "$(state_hypr)" '{ hypr: $v }' ;;
    hyprChanged) jq -cn --argjson v "$(state_changed)" '{ hyprChanged: $v }' ;;
    monitors) jq -cn --argjson v "$(state_monitors)" '{ monitors: $v }' ;;
    compose) jq -cn --argjson v "$(compose_entries)" '{ compose: $v }' ;;
    plugins) jq -cn --argjson v "$(plugins_state)" '{ plugins: $v }' ;;
    pluginUpdates) jq -cn --argjson v "$(plugin_updates_cache)" '{ pluginUpdates: $v }' ;;
    selfUpdate) jq -cn --argjson v "$(self_update_state)" '{ selfUpdate: $v }' ;;
    agents) jq -cn --argjson v "$(agents_state)" '{ agents: $v }' ;;
    iconFonts) jq -cn --argjson v "$(icon_font_state)" '{ iconFonts: $v }' ;;
    branding) jq -cn --argjson v "$(branding_state)" '{ branding: $v }' ;;
    systemLayout) jq -cn --argjson v "$(system_layout_state)" '{ systemLayout: $v }' ;;
    datetime) jq -cn --argjson v "$(datetime_state)" '{ datetime: $v }' ;;
    herdr) jq -cn --argjson v "$(herdr_state)" '{ herdr: $v }' ;;
    tmux) jq -cn --argjson v "$(tmux_state)" '{ tmux: $v }' ;;
    zones) jq -cn --argjson v "$(zones_state)" '{ zones: $v }' ;;
    nvim) jq -cn --argjson v "$(nvim_state)" '{ nvim: $v }' ;;
    bindings) jq -cn --argjson v "$(bindings_state)" '{ bindings: $v }' ;;
    workspaces) jq -cn --argjson v "$(workspaces_state)" '{ workspaces: $v }' ;;
    devices) jq -cn --argjson v "$(devices_state)" '{ devices: $v }' ;;
    wifi) jq -cn --argjson v "$(wifi_state)" '{ wifi: $v }' ;;
    bluetooth) jq -cn --argjson v "$(bluetooth_state)" '{ bluetooth: $v }' ;;
    power) jq -cn --argjson v "$(power_state)" '{ power: $v }' ;;
    audio) jq -cn --argjson v "$(audio_state)" '{ audio: $v }' ;;
    groups) jq -cn \
      --argjson browser "$(menu_group_state setup.default.browser)" \
      --argjson files "$(menu_group_state setup.default.files)" \
      --argjson terminal "$(menu_group_state setup.default.terminal)" \
      --argjson editor "$(menu_group_state setup.default.editor)" \
      --argjson media "$(menu_group_state setup.default.media)" \
      --argjson image "$(menu_group_state setup.default.image)" \
      --argjson dictation "$(dictation_state)" \
      --argjson dns "$(menu_group_state setup.network.dns)" \
      '{ groups: { browser: $browser, files: $files, terminal: $terminal, editor: $editor, media: $media, image: $image, dictation: $dictation, dns: $dns } }' ;;

    # searchIndex is deliberately absent: half of it is the rest of the
    # document, so it is only ever as fresh as a whole read.
    *) die "unknown state slice '$name'" ;;
  esac
}

# Settings > Defaults > Dictation: the menu's Default Dictation list, and whether Voxtype's
# files (the package, its Parakeet model, this account's data) are on disk to be deleted.
dictation_state() {
  local files=() bytes=0 f
  for f in /usr/lib/voxtype /usr/share/voxtype "${XDG_DATA_HOME:-$HOME/.local/share}/voxtype"; do
    [[ -e $f ]] && files+=("$f")
  done
  ((${#files[@]})) && bytes=$(du -scb "${files[@]}" 2>/dev/null | tail -n1 | cut -f1)
  menu_group_state setup.default.dictation | jq -c \
    --argjson installed "$(command -v voxtype >/dev/null 2>&1 && echo true || echo false)" \
    --argjson bytes "${bytes:-0}" '. + { voxtype: { installed: $installed, bytes: $bytes } }'
}

# Asked together, like the whole document is, since two slices are two
# independent questions as much as two producers are.
state_slices() {
  local name out
  par_begin
  for name in "$@"; do
    par_run "$name" state_slice "$name"
  done
  par_wait

  # An answer is expected from every name asked for. A producer runs in the
  # background, where its own `die` can only end the subshell it is in, so a
  # name that is not a slice — or one whose producer failed — would otherwise
  # be reported as success with that key quietly missing, which is exactly the
  # shape of bug a fast path must not have.
  out='{}'
  local answer
  for name in "$@"; do
    answer=$(par_get "$name" '')
    [[ -n $answer ]] || { par_end; die "state slice '$name' answered nothing"; }
    out=$(jq -c -s '.[0] * .[1]' <(printf '%s' "$out") <(printf '%s' "$answer")) \
      || { par_end; return 1; }
  done
  par_end
  printf '%s\n' "$out"
}

# The layout is not this window's alone: the System Menu loads presets and saved layouts,
# kaizian-layout and kaizian bar change it from a terminal, and the window-buttons settings
# are written by whoever sets them. While the window is open this follows the files they
# write and prints, for each burst of changes, the slices worth reading again, as one line of
# names. Directories are watched rather than the files, since a file replaced whole (written
# beside and renamed over) is a new file that a watch on the old one never hears about.
# This window's own writes come through too; the window knows them and leaves them be.
state_watch() {
  command -v inotifywait >/dev/null 2>&1 || return 0
  local saved="${XDG_CONFIG_HOME:-$HOME_DIR/.config}/kaizian/layouts"
  local layout_state="${XDG_STATE_HOME:-$HOME_DIR/.local/state}/kaizian"
  local modes=$layout_state/workspace-layouts
  local dirs=() dir reader=$$
  for dir in "${SHELL_JSON%/*}" "${STORE%/*}" "$layout_state" "$saved" "$modes"; do
    [[ " ${dirs[*]} " == *" $dir "* ]] || dirs+=("$dir")
  done

  {
    local pid="" watching present missed=0
    trap 'kill $pid 2>/dev/null' EXIT
    while kill -0 "$reader" 2>/dev/null; do
      # The ones there now. Saved layouts and the window mode have no folder until the
      # first is written, so the list is made again when one appears.
      watching=()
      for dir in "${dirs[@]}"; do [[ -d $dir ]] && watching+=("$dir"); done
      inotifywait -q -m -e close_write,moved_to,moved_from,create,delete --format '%w%f' \
        "${watching[@]}" 2>/dev/null &
      pid=$!
      # Nothing here notices the window going until the next event, which may be hours
      # off, so the reader is watched instead. A watch that could not start is tried again
      # on the same beat, not at once: inotify allows each user 128 watchers, and a desktop
      # that leaves some behind runs out. Whatever changed while none was up is read once
      # one is.
      while sleep 2; kill -0 "$reader" 2>/dev/null && kill -0 "$pid" 2>/dev/null; do
        (( missed )) && { missed=0; echo '*'; }
        present=0
        for dir in "${dirs[@]}"; do [[ -d $dir ]] && present=$((present + 1)); done
        (( present == ${#watching[@]} )) || break
      done
      kill "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      pid="" missed=1
    done
  } | {
    local path want
    state_watch_wants() {
      local name names=()
      case ${1//\/\//\/} in
        "*") names=(bar pocket idle systemLayout hypr hyprChanged) ;;
        "$SHELL_JSON") names=(bar pocket idle systemLayout) ;;
        "$STORE") names=(hypr hyprChanged systemLayout) ;;
        "$layout_state/layout.json" | "$saved" | "$saved"/*.json | "$modes" | "$modes/default.lua")
          names=(systemLayout) ;;
      esac
      for name in "${names[@]}"; do [[ " $want " == *" $name "* ]] || want+=" $name"; done
    }
    while IFS= read -r path; do
      want=""
      state_watch_wants "$path"
      # A load writes two files and a save one, each written beside and renamed over:
      # the burst is drained so it costs one read.
      while IFS= read -r -t 0.2 path; do state_watch_wants "$path"; done
      [[ -n $want ]] && printf '%s\n' "${want# }"
    done
  }
}

state() {
  [[ ${1:-} == watch ]] && { watch_run state_watch; return; }
  # Named slices answer on their own; with nothing named, the whole document.
  if (( $# > 0 )); then state_slices "$@"; return; fi

  local cfg themes fonts theme font nightlight hypr hyprchanged searchindex monitors compose plugins pluginupdates selfupdate agents groups iconfonts datetime herdr textscale workspaces branding systemlayout
  cfg=$(read_shell_json)

  # Before the block, both of them: this is the one part of a state read that
  # writes, and the menu cache is filled here so that every producer inherits
  # it rather than each subshell parsing the menu again and losing it.
  heal_managed_lua
  menu_entries >/dev/null

  par_begin
  par_run themes state_themes
  par_run fonts state_fonts
  par_run theme state_theme
  par_run font state_font
  par_run textscale state_textscale
  par_run nightlight nightlight_enabled
  par_run hypr state_hypr
  par_run hyprchanged state_changed
  par_run monitors state_monitors
  par_run compose compose_entries
  par_run plugins plugins_state
  par_run pluginupdates plugin_updates_cache
  par_run selfupdate self_update_state
  par_run agents agents_state
  par_run browser menu_group_state setup.default.browser
  par_run files menu_group_state setup.default.files
  par_run terminal menu_group_state setup.default.terminal
  par_run editor menu_group_state setup.default.editor
  par_run media menu_group_state setup.default.media
  par_run image menu_group_state setup.default.image
  par_run dictation dictation_state
  par_run dns menu_group_state setup.network.dns
  par_run iconfonts icon_font_state
  par_run branding branding_state
  par_run systemlayout system_layout_state
  par_run datetime datetime_state
  par_run herdr herdr_state
  par_run tmuxstate tmux_state
  par_run zonesstate zones_state
  par_run nvimstate nvim_state
  par_run bindings bindings_state
  par_run workspaces workspaces_state
  par_run devices devices_state
  par_run power power_state
  par_run audio audio_state
  # The half of the search index that comes from the section sources. The
  # other half is the state itself, and is put together once it is all in.
  par_run searchsources search_index
  par_wait

  themes=$(par_get themes '[]')
  fonts=$(par_get fonts '[]')
  theme=$(par_get theme)
  font=$(par_get font)
  textscale=$(par_get textscale)
  nightlight=$(par_get nightlight false)
  hypr=$(par_get hypr '{}')
  hyprchanged=$(par_get hyprchanged '[]')
  monitors=$(par_get monitors '[]')
  compose=$(par_get compose '[]')
  plugins=$(par_get plugins '[]')
  pluginupdates=$(par_get pluginupdates '{}')
  selfupdate=$(par_get selfupdate '{}')
  agents=$(par_get agents null)
  groups=$(jq -cn \
    --argjson browser "$(par_get browser '{}')" \
    --argjson files "$(par_get files '{}')" \
    --argjson terminal "$(par_get terminal '{}')" \
    --argjson editor "$(par_get editor '{}')" \
    --argjson media "$(par_get media '{}')" \
    --argjson image "$(par_get image '{}')" \
    --argjson dictation "$(par_get dictation '{}')" \
    --argjson dns "$(par_get dns '{}')" \
    '{ browser: $browser, files: $files, terminal: $terminal, editor: $editor, media: $media, image: $image, dictation: $dictation, dns: $dns }')
  iconfonts=$(par_get iconfonts '{}')
  branding=$(par_get branding '{}')
  systemlayout=$(par_get systemlayout '{}')
  datetime=$(par_get datetime '{}')
  herdr=$(par_get herdr '{}')
  tmuxstate=$(par_get tmuxstate '{}')
  zonesstate=$(par_get zonesstate '{}')
  nvimstate=$(par_get nvimstate '{}')
  bindings=$(par_get bindings '{}')
  workspaces=$(par_get workspaces '{}')
  devices=$(par_get devices '{}')
  power=$(par_get power '{}')
  audio=$(par_get audio '{}')
  local searchsources
  searchsources=$(par_get searchsources '{}')
  par_end
  # What a search can find. The section sources give the settings each page
  # declares; the rest of the state gives the things a page is a list of —
  # this keyboard, your bindings, the plugins you have — which no source can
  # know.
  #
  # Networks and Bluetooth devices are deliberately not among them. The search
  # box is for finding a setting, not for finding the coffee shop you are
  # sitting in — and putting them here meant every write anywhere in this
  # window waited on NetworkManager and bluetoothctl to answer. Their pages
  # poll for themselves and nothing else asks.
  searchindex=$(jq -c -s '.[0] * .[1]' <(printf '%s' "$searchsources") <(jq -cn \
    --argjson audio "${audio:-{\}}" \
    --argjson bindings "${bindings:-{\}}" \
    --argjson workspaces "${workspaces:-{\}}" \
    --argjson plugins "${plugins:-[]}" \
    --argjson monitors "${monitors:-[]}" '''
    def entries(list; groupName; labelKey; descKey):
      [ list[]? | { group: groupName,
                    label: (.[labelKey] // "" | tostring),
                    description: (.[descKey] // "" | tostring) }
        | select(.label != "") ];
    { audio: (entries($audio.outputs; "Output"; "description"; "name")
              + entries($audio.inputs; "Input"; "description"; "name")),
      bindings: entries($bindings.items; "Keybindings"; "keys"; "description"),
      workspaces: (entries($workspaces.rules; "Applications"; "name"; "class")
                   + entries($workspaces.setups; "Workspaces"; "label"; "name")),
      plugins: entries($plugins; "Plugins"; "name"; "id"),
      displays: entries($monitors; "Displays"; "label"; "name") }'''))

  jq -cn \
    --argjson cfg "$cfg" \
    --arg superKey "$(super_key_choice)" \
    --argjson themes "${themes:-[]}" \
    --argjson fonts "${fonts:-[]}" \
    --arg theme "$theme" \
    --arg font "$font" \
    --argjson nightlight "${nightlight:-false}" \
    --argjson hypr "${hypr:-{\}}" \
    --argjson hyprChanged "${hyprchanged:-[]}" \
    --argjson searchIndex "${searchindex:-{\}}" \
    --argjson monitors "${monitors:-[]}" \
    --argjson compose "${compose:-[]}" \
    --argjson plugins "${plugins:-[]}" \
    --argjson pluginUpdates "${pluginupdates:-{\}}" \
    --argjson selfUpdate "${selfupdate:-{\}}" \
    --argjson agents "${agents:-null}" \
    --argjson iconFonts "${iconfonts:-{\}}" \
    --argjson branding "${branding:-{\}}" \
    --argjson systemLayout "${systemlayout:-{\}}" \
    --argjson datetime "${datetime:-{\}}" \
    --argjson groups "${groups:-{\}}" \
    --argjson herdr "${herdr:-{\}}" \
    --argjson tmux "${tmuxstate:-{\}}" \
    --argjson zones "${zonesstate:-{\}}" \
    --argjson nvim "${nvimstate:-{\}}" \
    --argjson bindings "${bindings:-{\}}" \
    --argjson workspaces "${workspaces:-{\}}" \
    --argjson devices "${devices:-{\}}" \
    --argjson power "${power:-{\}}" \
    --argjson audio "${audio:-{\}}" \
    --arg textScale "${textscale:-1}" \
    '{
      theme: $theme,
      themes: $themes,
      font: $font,
      fonts: $fonts,
      nightlight: $nightlight,
      textScale: (($textScale | tonumber?) // 1),
      bar: '"$BAR_STATE_JQ"',
      pocket: ('"$POCKET_STATE_JQ"'),
      idle: {
        screensaver: (($cfg.idle.screensaver // 150) | tonumber? // 150),
        lock: (($cfg.idle.lock // 300) | tonumber? // 300)
      },
      hypr: $hypr,
      # The settings this window has written, so a page can say which of its
      # values were chosen here rather than supplied by the system.
      hyprChanged: $hyprChanged,
      searchIndex: $searchIndex,
      monitors: $monitors,
      compose: $compose,
      plugins: $plugins,
      pluginUpdates: $pluginUpdates,
      selfUpdate: $selfUpdate,
      agents: $agents,
      groups: $groups,
      datetime: $datetime,
      herdr: $herdr,
      tmux: $tmux,
      zones: $zones,
      nvim: $nvim,
      bindings: $bindings,
      workspaces: $workspaces,
      devices: $devices,
      power: $power,
      audio: $audio,
      iconFonts: $iconFonts,
      branding: $branding,
      systemLayout: $systemLayout
    }'
}
