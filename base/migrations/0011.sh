echo "Keys: a tap of Super opens the Kaizian menu, Super+Space the runner"
# Kaizian's default bindings now give the Super tap and Super+Space to the menu and the runner,
# one each, swapped with `kaizian menu keys swap` (Settings > Keyboard). The shipped
# ~/.config/hypr/kaizian-runner.lua bound the tap to the runner on top of them; a copy that is
# still the shipped one is replaced with the new one, which binds nothing. A copy the account
# changed is left as it is, with a note.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
file=$config_home/hypr/kaizian-runner.lua
new=/etc/skel/.config/hypr/kaizian-runner.lua
shipped=(
  c57dc118e0314ef7f3ceb330ee8787c82ff8f5d50b2d45f2faba77ecd2a40475
)

[[ -f $new && -f $file && ! -L $file ]] || exit 0
sum=$(sha256sum "$file" | cut -d' ' -f1)
[[ $sum == "$(sha256sum "$new" | cut -d' ' -f1)" ]] && exit 0
for s in "${shipped[@]}"; do
  if [[ $s == "$sum" ]]; then
    install -m 0644 "$new" "$file"
    [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl reload >/dev/null 2>&1
    exit 0
  fi
done
echo "  $file was changed by hand and is left as it is: its binds come after Kaizian's Super tap and Super+Space"
