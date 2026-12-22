#!/usr/bin/env bash
# The picture session: runs inside the sandbox base/bin/kaizian-theme-preview makes of a Kaizian
# system, on a private D-Bus, as a new account. Opens the same four windows once, then for every
# theme: sets it the way the theme picker does, lets Theme Sync follow, reopens Files (GTK
# reads its colors at start) in the same tile, checks that every window is where it was for
# the first theme, and takes the picture.
#
#   session.sh <theme>...        pictures land in /run/session/out/<theme>.png
set -Eeuo pipefail
S=/run/session
trap 'echo "session.sh: stopped at line $LINENO" >&2' ERR
say() { echo "  $*"; }
fail() { echo "session.sh: $*" >&2; exit 1; }

# Refuse to go on if the sandbox shows any of the machine it runs on.
[[ ! -e /dev/input && -z $(find /dev/dri -name 'card*') ]] || fail "this sandbox sees the real input or display devices"
[[ $(wc -l < /proc/net/dev) -le 3 ]] || fail "this sandbox has a network"

# A system installed in another language may not have this one; the dates look the same.
grep -qix 'en_US\.utf-\?8' <<< "$(locale -a)" || export LANG=C.UTF-8

# until_ok <seconds> <what> <command...>
until_ok() {
    local end=$((SECONDS + $1)) what=$2; shift 2
    until "$@" >/dev/null 2>&1; do
        ((SECONDS < end)) || fail "$what did not happen"
        sleep 0.2
    done
}

# ---- compositor: Kaizian's Hyprland, inside a headless sway ------------------------------
# Hyprland on its own wants a display device, the real one. sway runs on a render node alone.
if [[ ${1:-} != --inside ]]; then
printf 'output HEADLESS-1 resolution 1280x720\nxwayland disable\n' > /tmp/sway.conf
LD_PRELOAD=$S/shim.so WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_LIBINPUT_NO_DEVICES=1 \
    WLR_RENDER_DRM_DEVICE=$(echo /dev/dri/renderD*) sway -c /tmp/sway.conf > $S/log/sway.log 2>&1 &
until_ok 15 "sway's start" test -S "$XDG_RUNTIME_DIR/wayland-1"
# The desktop gets its own process list, without sway and this script: btop shows it.
exec unshare --user --map-current-user --pid --fork --mount-proc --kill-child bash "$0" --inside "$@"
fi
shift
WAYLAND_DISPLAY=wayland-1 Hyprland -c $S/src/hyprland.lua > $S/log/hyprland.log 2>&1 &
until_ok 20 "Hyprland's start" eval 'compgen -G "$XDG_RUNTIME_DIR/hypr/*/.socket.sock"'
HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$(compgen -G "$XDG_RUNTIME_DIR/hypr/*/.socket.sock")")")
export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY=wayland-2 QT_QPA_PLATFORM=wayland GDK_BACKEND=wayland
until_ok 10 "the Hyprland socket" hyprctl -j monitors
hyprctl output create headless >/dev/null
until_ok 10 "the headless output" eval 'hyprctl -j monitors | jq -e "any(.[]; .width == 1920)"'
[[ -z $(hyprctl configerrors | tr -d '[:space:]') ]] || { hyprctl configerrors; fail "Hyprland's config has errors"; }

# ---- the desktop -------------------------------------------------------------------------
# A new account's first steps (chroot/desktop.sh desktop_user).
mkdir -p ~/.local/state/kaizian/migrations
for f in "$KAIZIAN_PATH"/migrations/*.sh; do touch ~/.local/state/kaizian/migrations/"${f##*/}"; done
kaizian-done mark first-run-user
mkdir -p ~/.config/kaizian/themes ~/.config/btop/themes
ln -snf ~/.local/state/kaizian/current/theme/btop.theme ~/.config/btop/themes/current.theme
# Start on another theme than the first: setting a theme that is set already means its next
# wallpaper, and the picture shows the first one.
before=kaizian
if [[ $1 == "$before" ]]; then
    for t in "$KAIZIAN_PATH"/themes/*/; do t=${t%/}; t=${t##*/}; [[ $t == kaizian ]] || { before=$t; break; }; done
fi
KAIZIAN_THEME_HEADLESS=1 kaizian-theme-set "$before" > $S/log/theme.log 2>&1
hyprctl reload >/dev/null

# The shell as kaizian-launch-shell starts it, with a clock that stands still.
clock=$(date -d '2026-06-09 10:08' +%s)
LD_PRELOAD=$S/shim.so PREVIEW_CLOCK=$clock KAIZIAN_SESSION_ID=preview \
    KAIZIAN_STARTUP_BACKGROUND=$(readlink -f ~/.local/state/kaizian/current/background) \
    QS_DISABLE_FILE_WATCHER=1 QS_NO_RELOAD_POPUP=1 QS_DISABLE_CRASH_HANDLER=1 \
    quickshell -n -p "$KAIZIAN_PATH/shell" > $S/log/shell.log 2>&1 &
until_ok 30 "the shell's start" kaizian-shell shell ping
sleep 3

clients() { hyprctl -j clients | jq -c '[.[] | select(.mapped)]'; }
count() { clients | jq length; }
focus() {   # focus <class>
    local a; a=$(clients | jq -r --arg c "$1" 'map(select(.class == $c))[0].address')
    [[ $a == 0x* ]] || fail "no window of class $1 to focus"
    hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"address:$a\" }))" >/dev/null
    until_ok 5 "focus on $1" eval "[[ \$(hyprctl -j activewindow | jq -r .address) == $a ]]"
}
start() {   # start <class> <command...>: one more window, of that class
    local class=$1 n; n=$(count); shift
    setsid "$@" > "$S/log/$class.log" 2>&1 < /dev/null &
    until_ok 30 "a window of $class" eval "((\$(count) > $n))"
    clients | jq -e --arg c "$class" 'any(.[]; .class == $c)' >/dev/null || { clients | jq -r '.[].class'; fail "no window of class $class"; }
    sleep 1
}
term() { exec ghostty --gtk-single-instance=false --class="$1" --title="$2" -e "${@:3}"; }
export -f term
files() { start org.gnome.Nautilus nautilus --new-window "$HOME"; }

# btop: processor and processes. The rest is the machine the picture is made on: its
# memory, disks, battery, temperature, uptime and addresses.
btop_set() { sed -i "s/^$1 = .*/$1 = $2/" ~/.config/btop/btop.conf; grep -q "^$1 = $2\$" ~/.config/btop/btop.conf || fail "btop has no $1"; }
btop_set shown_boxes '"cpu proc"'
btop_set update_ms 1000
btop_set proc_sorting '"memory"'
btop_set proc_cpu_graphs false
btop_set check_temp false
btop_set show_battery false
btop_set show_uptime false
btop_set clock_format '""'

# Editor over terminal, then btop beside the editor and Files beside the terminal: when Files
# closes for a new theme only the terminal grows. btop hangs if it is resized with its clock
# stopped.
cd ~/Projects/tides
find ~ -xdev \( -path ~/Projects -o -path "$HOME/Projects/*" \) -exec touch -d '2026-06-09 09:41' {} +
start plain plain -- "$HOME/Projects/tides/tides.sh"
hyprctl eval 'hl.dispatch(hl.dsp.layout("preselect d"))' >/dev/null
# (The listing runs with the stopped clock too: eza writes dates of another year differently.)
echo "status is-interactive; and ./tides.sh; and LD_PRELOAD=$S/shim.so PREVIEW_CLOCK=$clock ls" > ~/.config/fish/config.fish
# Classes of their own: Kaizian floats its org.kaizian.terminal and org.kaizian.btop windows,
# and these two are tiled.
start org.kaizian.preview-terminal bash -c 'term org.kaizian.preview-terminal Terminal fish'
focus plain
start org.kaizian.preview-btop bash -c 'term org.kaizian.preview-btop btop btop' $S
focus org.kaizian.preview-terminal
files
say "windows: $(count)"

# Let btop fill its graphs, then keep them: it reads the processor once a day from here on.
# (Stopping its clock instead hung it at the first theme switch, so every picture kept the
# first theme's btop.)
sleep 80
btop_set update_ms 86400000
pkill -SIGUSR2 -x btop || true
sleep 2

# ---- the pictures ------------------------------------------------------------------------
geometry() { clients | jq -c 'map({class, at, size, floating}) | sort_by(.class)'; }
want=$(geometry)
echo "$want" | jq . > $S/log/geometry.json
# settled <theme>: the screen has not changed for three looks in a row
settled() {
    local last="" now same=0 end=$((SECONDS + 60))
    while ((same < 3)); do
        ((SECONDS < end)) || fail "$1: the screen keeps changing"
        now=$(grim -t ppm -o HEADLESS-2 - | md5sum)
        [[ $now == "$last" ]] && same=$((same + 1)) || same=0
        last=$now
        sleep 1
    done
}
icons_follow() { kaizian-theme-sync icons status | jq -e --arg t "$1" '.active and .last_apply.slug == $t and .error == ""' >/dev/null; }
first_wallpaper() { grep -iEm1 '\.(jpe?g|png|gif|bmp|webp|mp4|m4v|mov|webm|mkv|avi)$' < <(
    find -L ~/.local/state/kaizian/current/theme/backgrounds -maxdepth 1 -type f | sort); }
for theme in "$@"; do
    began=$SECONDS
    KAIZIAN_THEME_WAIT=1 kaizian-theme-set "$theme" >> $S/log/theme.log 2>&1 || fail "kaizian-theme-set $theme failed"
    [[ $(< ~/.local/state/kaizian/current/theme.name) == "$theme" ]] || fail "the theme is not $theme"
    [[ $(readlink ~/.local/state/kaizian/current/background) == "$(first_wallpaper)" ]] || fail "$theme: not its first wallpaper"
    kaizian-theme-sync >> $S/log/chroma.log 2>&1 || fail "Theme Sync failed on $theme"
    # On a busy machine its icon step can give up; the folders belong in the theme's color.
    for _ in 1 2 3; do
        icons_follow "$theme" && break
        kaizian-theme-sync icons apply >> $S/log/chroma.log 2>&1 || true
    done
    icons_follow "$theme" || fail "$theme: Theme Sync's icons did not follow"
    n=$(count)
    nautilus -q 2>/dev/null || true
    until_ok 15 "Files' exit" eval "((\$(count) < $n))"
    focus org.kaizian.preview-terminal
    files
    focus org.kaizian.preview-terminal      # its cursor does not blink
    sleep 4                         # the wallpaper's fade, the folder icons
    settled "$theme"
    [[ $(geometry) == "$want" ]] || { geometry; fail "$theme: the windows are not where they were"; }
    grim -o HEADLESS-2 "$S/out/$theme.png"
    say "$theme ($((SECONDS - began)) s)"
done
