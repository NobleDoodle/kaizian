#!/bin/bash
# "Theme colors" boot screen: the stock Kaizian splash layout (logo, entry,
# progress bar), recolored from the active theme the same way
# kaizian-plymouth-set does, with the theme's unlock.png as the logo. For when
# you want the boot screen themed but not tied to a lock design. Stages the
# theme into the directory given as $1.
set -euo pipefail
source "$(dirname "$(realpath "$0")")/../common.sh"

staging="${1:?usage: generate.sh <staging-dir>}"
mkdir -p "$staging"

# The installed splash's pieces are drawn for this display; the packaged copy is the fallback.
stock_dir=/usr/share/plymouth/themes/kaizian
[[ -f $stock_dir/kaizian.script ]] || stock_dir="${KAIZIAN_PATH:-$HOME/.local/share/kaizian}/default/plymouth"
theme_dir="$HOME/.local/state/kaizian/current/theme"

if [[ ! -f $stock_dir/kaizian.script ]]; then
  echo "Cannot find the stock Kaizian plymouth theme at $stock_dir" >&2
  exit 1
fi

bg=$(theme_color background)
fg=$(theme_color foreground)
bg_f=$(hex_floats "$bg")

# Only the images and the script: root refuses a theme with anything else.
find "$stock_dir" -maxdepth 1 -type f -name '*.png' -exec cp -t "$staging/" {} +
cp "$stock_dir/kaizian.script" "$staging/kaizian-boot.script"

# The script sets its background in one line, background(r, g, b), at the top.
sed -i "s/^background(.*/background($bg_f);/" "$staging/kaizian-boot.script"   # sec-ok: bg_f is numeric hex_floats output
grep -qx "background($bg_f);" "$staging/kaizian-boot.script" || { echo "The stock script has no background line" >&2; exit 1; }

for asset in bullet.png entry.png lock.png progress_bar.png; do
  [[ -f $staging/$asset ]] && magick "$staging/$asset" -channel RGB +level-colors "#$fg","#$fg" "$staging/$asset"
done

# The script sizes every piece from the logo's height, so the theme's picture takes the
# stock logo's height.
logo_px=$(magick identify -format '%h' "$stock_dir/logo.png")
if src=$(image_in "$theme_dir/unlock.png"); then magick "${src}[0]" -resize "x$logo_px" "png:$staging/logo.png"; fi

cat > "$staging/kaizian-boot.plymouth" <<EOF
[Plymouth Theme]
Name=Kaizian Boot (Lockscreen Settings)
Description=The stock Kaizian splash in the active theme's colors.
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/kaizian-boot
ScriptFile=/usr/share/plymouth/themes/kaizian-boot/kaizian-boot.script
ConsoleLogBackgroundColor=0x$bg
Font=Cantarell 11
MonospaceFont=Cantarell 11
EOF
echo theme > "$staging/design"

# Thumbnail for the explorer's boot panel: logo over the background with the
# entry box under it, the same composition the real splash uses.
logo_h=$(magick identify -format '%h' "$staging/logo.png" 2>/dev/null || echo 100)
logo_scaled=$((logo_h > 120 ? 120 : logo_h))
magick -size 720x405 "xc:#$bg" \
  \( "$staging/logo.png" -resize x$logo_scaled \) -gravity center -geometry +0-30 -composite \
  \( "$staging/entry.png" -resize x26 \) -gravity center -geometry +0+60 -composite \
  "$staging/preview.png"
