echo "Title bars: the maximize button shows restore while a window is maximized"
# kaizian-hyprbars 1kaizian6 draws a button's icon_maximized while its window is maximized (the
# max zone of kaizian-zones, or Hyprland's own maximize); ~/.config/hypr/kaizian-titlebars.lua
# gives the maximize button two overlapping squares there, in each style. A copy that is still
# one Kaizian shipped is replaced with the new one (the one new accounts get); a copy the account
# changed is left as it is, with a note. Shipped: every version before this one, among them
# what 0015 and 0016 leave, so that 0015, 0016 then 0019 end with all three changes (circles in
# the theme's tones, the hover on maximize, the restore icon) whichever copy an account had.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
file=$config_home/hypr/kaizian-titlebars.lua
new=/etc/skel/.config/hypr/kaizian-titlebars.lua
shipped=(
  0396f35cf135f4414899efeb9ba1a445282302e2c0aa5857314652d6aedeb731
  0a2d77871bbcfe68773f7cf2510bbe0dc1bc81a158623f6e8c818bfb40fe2f52
  0e96c214039f74e9f9e3f3911248dbf7b29ed997473e195283a43333b7462183
  229a4008fd58c64518e7735d8e2054ec85386b8117ffd6963bfd0a6013468589
  259580d8799a34e7d119ce330f2f785ccf5221655268ada0acba2be0c089b6f9
  2a4f21e4cf91e045b356ca3dcbbcfb31fbfe012269e2e0c4f29ab46cf5552b96
  3744bedc4cf2702b04bede053cd1efeff11bc28ee137425fa01b564c4dcf2853
  42e317ce9b08bc98fb68065cf16c0b4a713e6d10af079cbbd765289f6ef078f8
  4971c2d649bf921004b82ebfa3285493ad0c93be59e6d581a24acd463acb7192
  5d487daceefcb81d5df050f0ce7a506b7cd67e19ade38c2096397437acb66d61
  64d53638d426c18d0ce7464ceb1bc807bfdf943a9a453e0d8c612b5a6ded7b31
  82dcd1f2586542147816d0e7460258517bacf550005dde260d3cbe2dd50ff8be
  86c0c00895561db124fc54306d0ddb15060141cb474b65bdf9ab080cc3f0406e
  a407752d72d1cc44591e07328ee3c4cc70f54564795a44e506e7db2a20ba0bd0
  ad3606c5ef7d4d7fdc956853f541641dc919f97ebd7e1feb9789b8b090bc9574
  caa184f4ad3f6056737d84d3cb7b2f7a688962605958b386b689d2d04d92653c
  eecb8b5db8474dcbaaf42a5a327484824f3ac059953dcdaba30101b94dd2a2c5
  f4d7598c474eaee6b2064a664d41f1f9f0bf1d067eaadfda0066c3fa1ca82502
  f944ee94ac4fd354a5b1de9d05b368ee6e88d2529a024e49a00795ce70848eaa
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
echo "  $file was changed by hand and is left as it is: the maximize button shows restore on a maximized window only with the new one, at $new"
