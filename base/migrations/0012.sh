echo "Animations Off: blur and shadows stay as Settings > Effects has them"
# The Animations Off toggle used to turn blur and shadows off too, so turning animations off
# took the blur from every glassy window. It now turns off animations alone; only a session
# that renders on the CPU drops blur and shadows as well. The toggle is a copy in
# ~/.local/state/kaizian/toggles/hypr; a copy that is still the old shipped one is replaced.
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
file=$state_home/kaizian/toggles/hypr/no-animations.lua
new=${KAIZIAN_PATH:-/usr/share/kaizian}/default/hypr/toggles/no-animations.lua
old=2ff210d9d1eaf5ed5009e618968ca6490894d423dbbb8acf231ea4683a437486

[[ -f $new && -f $file && ! -L $file ]] || exit 0
[[ $(sha256sum "$file" | cut -d' ' -f1) == "$old" ]] || exit 0
install -m 0644 "$new" "$file"
[[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl reload >/dev/null 2>&1
exit 0
