echo "Desktop commands: bindings move off removed command names, and the intro toggle's file goes"
# The old names of five commands are gone. An account's own Hyprland config and menu extensions
# that still run one run the current name instead:
#   toggle-hybrid-gpu -> device-gpu-hybrid, toggle-touchpad -> device-touchpad,
#   toggle-touchscreen -> device-touchscreen, launch-nautilus -> launch-files,
#   launch-nautilus-cwd -> launch-files-cwd.
# Only whole names change, and only in regular files that name one. A symlink is left for its
# owner. Takes effect at the next Hyprland config reload or menu open.
files=()
for dir in "$HOME/.config/hypr" "$HOME/.config/kaizian/extensions"; do
  [[ -d $dir ]] || continue
  while IFS= read -r -d '' file; do
    files+=("$file")
  done < <(grep -rlZE --include='*.lua' --include='*.conf' --include='*.jsonc' --include='*.json' \
    'kaizian-(toggle-(hybrid-gpu|touchpad|touchscreen)|launch-nautilus)' "$dir" 2>/dev/null)
done
for file in "${files[@]}"; do
  [[ -f $file && ! -L $file ]] || continue
  perl -pi -e '
    s/\bkaizian-toggle-hybrid-gpu(?![\w-])/kaizian-device-gpu-hybrid/g;
    s/\bkaizian-toggle-touchpad(?![\w-])/kaizian-device-touchpad/g;
    s/\bkaizian-toggle-touchscreen(?![\w-])/kaizian-device-touchscreen/g;
    s/\bkaizian-launch-nautilus-cwd(?![\w-])/kaizian-launch-files-cwd/g;
    s/\bkaizian-launch-nautilus(?![\w-])/kaizian-launch-files/g;
  ' "$file"
done

# Background intros are gone, and with them their on/off toggle.
rm -f "$HOME/.local/state/kaizian/toggles/background-intros-off"
exit 0
