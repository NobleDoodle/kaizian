#!/bin/bash
# Loads the lock screen service in Quickshell on a headless sway and prints
# its LOCKSCREEN_OFFSCREEN lines (shell.qml). Everything is a scratch copy:
# HOME, XDG folders and the runtime dir are new, so the compositor's socket
# and Quickshell's IPC live only there; X, D-Bus and Hyprland are unset; and
# PATH holds only harmless tools plus recorders for the commands the service
# would send to the desktop (hyprctl, notify-send, kaizian-*), so nothing
# reaches the session this runs in. Quickshell resolves a Process' bare
# command with its own PATH, which is this one.
#   tests/offscreen/run.sh [log]
set -u
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
plugin=$(cd -- "$here/../.." && pwd)
repo=$(cd -- "$plugin/../.." && pwd)
quickshell=$(command -v quickshell || command -v qs) || { echo "offscreen: quickshell not found" >&2; exit 77; }

tmp=$(mktemp -d -t kz-lockscreen.XXXXXX) || exit 1
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/.config/kaizian" "$tmp/home/.local/state/kaizian" "$tmp/runtime" "$tmp/bin" "$tmp/root" "$tmp/tmp"
chmod 700 "$tmp/home" "$tmp/runtime"

for tool in bash sh env cat head tail cut tr sed awk grep find ls stat readlink realpath dirname basename \
            mkdir mktemp rm mv cp ln chmod touch date sleep uname id printf echo test true false sort uniq \
            wc tee jq python3 timeout setpriv setsid stdbuf od base64 sha256sum xargs comm; do
  path=$(command -v "$tool") && ln -s "$path" "$tmp/bin/$tool"
done
for cmd in hyprctl notify-send kaizian-shell kaizian-system kaizian-settings kaizian-launch-floating-terminal-with-presentation kaizian-file-select kaizian-launch-editor \
           kaizian-theme-bg-set kaizian-theme-color kaizian-pkg-add udevadm systemctl loginctl pkexec sudo \
           fprintd-list brightnessctl wlr-randr magick ffmpeg ffprobe xdg-open; do
  # One line a call, written at once (recorders run side by side); an
  # argument with a line break in it (a notification's text) is folded.
  cat > "$tmp/bin/$cmd" <<RECORDER
#!/bin/sh
line=\$(printf '%s %s' "$cmd" "\$*" | tr '\\n' ' ')
printf '%s\\n' "\$line" >> "$tmp/calls"
exit 1
RECORDER
  chmod +x "$tmp/bin/$cmd"
done
# magick succeeds without drawing, so a boot screen apply gets as far as pkexec.
sed -i 's/^exit 1$/exit 0/' "$tmp/bin/magick"

# The session's language is Danish; a fixture catalog stands in for Kaizian's
# own (the explorer reads Kaizian's, base/default/i18n/da/lockscreen.json).
printf 'da\n' > "$tmp/language"
mkdir -p "$tmp/i18n/da"
mkdir -p "$tmp/home/.config/kaizian/lock-designs"
cp "$plugin/extras/lock-designs/MyDesign.qml" "$tmp/home/.config/kaizian/lock-designs/"
printf '{ "Locked": "Låst", "Esc clears input": "Esc rydder feltet" }\n' > "$tmp/i18n/da/lockscreen.json"

ln -s "$repo/base/shell/Commons" "$tmp/root/Commons"
ln -s "$repo/base/shell/Ui" "$tmp/root/Ui"
ln -s "$plugin" "$tmp/root/plugin"
cp "$here/shell.qml" "$tmp/root/shell.qml"

sway=$(command -v sway) || { echo "offscreen: sway not found" >&2; exit 77; }
scene=(env -i PATH="$tmp/bin" HOME="$tmp/home" USER="${USER:-tester}" LANG=C.UTF-8
  XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state"
  XDG_DATA_HOME="$tmp/home/.local/share" XDG_CACHE_HOME="$tmp/home/.cache" XDG_RUNTIME_DIR="$tmp/runtime" TMPDIR="$tmp/tmp")
: > "$tmp/sway.conf"
"${scene[@]}" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
  timeout -k 5 60 "$sway" -c "$tmp/sway.conf" > "$tmp/sway.log" 2>&1 &
sway_pid=$!
trap 'kill "$sway_pid" 2>/dev/null; wait "$sway_pid" 2>/dev/null; rm -rf "$tmp"' EXIT
socket=""
for _ in $(seq 50); do
  for s in "$tmp"/runtime/wayland-*; do
    [[ -S $s ]] && socket=${s##*/}
  done
  [[ -n $socket ]] && break
  sleep 0.1
done
[[ -n $socket ]] || { cat "$tmp/sway.log"; echo "offscreen: headless sway did not start" >&2; exit 1; }

"${scene[@]}" WAYLAND_DISPLAY="$socket" QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1 \
  KAIZIAN_PATH="$repo/base" KAIZIAN_LANGUAGE_FILE="$tmp/language" LOCKSCREEN_FIXTURE_I18N="$tmp/i18n" timeout -k 5 45 "$quickshell" -p "$tmp/root/shell.qml" --no-color > "$tmp/log" 2>&1
status=$?
cat "$tmp/log"
[[ -f $tmp/calls ]] && sed 's/^/LOCKSCREEN_OFFSCREEN_CALL /' "$tmp/calls"
grep -q "LOCKSCREEN_OFFSCREEN done" "$tmp/log" || { echo "offscreen: the service did not come up (status $status)" >&2; exit 1; }
