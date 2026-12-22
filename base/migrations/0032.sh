echo "Screen sharing asks the portal's own picker which screen or window to share"
# ~/.config/hypr/xdph.conf named hyprland-preview-share-picker, which Kaizian does not
# install, so the screen-sharing portal had no picker to ask. The line goes while that
# picker is missing; the portal then uses its own (hyprland-share-picker). A picker you
# named yourself, or the preview picker once installed, stays. The portal reads the file
# when it starts again, at the next login.
conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/xdph.conf
[[ -f $conf ]] || exit 0
kaizian-cmd-present hyprland-preview-share-picker && exit 0
line='^[[:space:]]*custom_picker_binary[[:space:]]*=[[:space:]]*hyprland-preview-share-picker[[:space:]]*$'
grep -qE "$line" "$conf" || exit 0
target=$(realpath -- "$conf")
tmp=$target.kaizian-migrate
grep -vE "$line" "$target" >"$tmp" || true
chmod --reference="$target" "$tmp"
mv -f -- "$tmp" "$target"
exit 0
