echo "Title bars: none on the screenshot tool's previews or the file chooser"
# The snap tool's capture preview and pinned shots are small floating thumbnails with pin and
# edit buttons of their own; with the title bars every one came up under minimize, maximize
# and close. ~/.config/hypr/kaizian-titlebars.lua gains a no_bar rule for them: a copy that is
# still one of the 11 versions Kaizian shipped is replaced with the new one (the one new
# accounts get); a copy the account changed is left as it is, with a note on the line to add.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
file=$config_home/hypr/kaizian-titlebars.lua
new=/etc/skel/.config/hypr/kaizian-titlebars.lua
shipped=(
  0396f35cf135f4414899efeb9ba1a445282302e2c0aa5857314652d6aedeb731
  0e96c214039f74e9f9e3f3911248dbf7b29ed997473e195283a43333b7462183
  229a4008fd58c64518e7735d8e2054ec85386b8117ffd6963bfd0a6013468589
  2a4f21e4cf91e045b356ca3dcbbcfb31fbfe012269e2e0c4f29ab46cf5552b96
  42e317ce9b08bc98fb68065cf16c0b4a713e6d10af079cbbd765289f6ef078f8
  64d53638d426c18d0ce7464ceb1bc807bfdf943a9a453e0d8c612b5a6ded7b31
  82dcd1f2586542147816d0e7460258517bacf550005dde260d3cbe2dd50ff8be
  86c0c00895561db124fc54306d0ddb15060141cb474b65bdf9ab080cc3f0406e
  eecb8b5db8474dcbaaf42a5a327484824f3ac059953dcdaba30101b94dd2a2c5
  f4d7598c474eaee6b2064a664d41f1f9f0bf1d067eaadfda0066c3fa1ca82502
  a407752d72d1cc44591e07328ee3c4cc70f54564795a44e506e7db2a20ba0bd0
)

[[ -f $new ]] || exit 0
[[ -L $file ]] && exit 0
if [[ ! -e $file ]]; then
  install -m 0644 "$new" "$file"
  exit 0
fi
sum=$(sha256sum "$file" | cut -d' ' -f1)
[[ $sum == "$(sha256sum "$new" | cut -d' ' -f1)" ]] && exit 0
for s in "${shipped[@]}"; do
  if [[ $s == "$sum" ]]; then
    install -m 0644 "$new" "$file"
    # Hyprland reads the file on its next reload; the running session gets it now.
    [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl reload >/dev/null 2>&1
    exit 0
  fi
done
echo "  $file was changed by hand and is left as it is: for bare screenshot previews, add hl.window_rule({ match = { class = \"^kaizian-snap$\" }, [\"hyprbars:no_bar\"] = true })"
