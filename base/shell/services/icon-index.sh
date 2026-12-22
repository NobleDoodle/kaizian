#!/bin/bash
# The shell's icon index (AppLibrary): one winning app or device icon per
# basename, as "<path>" lines, SVGs first.
#   icon-index.sh [fallback dir]
# Searched in order: ~/.icons, the XDG icon dirs, /usr/share/pixmaps, then the
# fallback dir (Kaizian's own app icons, $KAIZIAN_PATH/applications/icons,
# which no icon theme carries). Some desktop entries, such as Print Settings,
# use device icons like "printer" instead of app icons, and the generic
# application-x-executable fallback PNG lives under mimetypes (where Qt's
# Adwaita lookup otherwise picks the 16x16 PNG, and Adwaita's scalable SVG uses
# nested clipPaths that QtSvg misrenders). Deduplicating in awk keeps SVG ahead
# of PNG, preserves directory precedence, prefers Adwaita/AdwaitaLegacy/hicolor
# over unrelated themes within a directory, picks the largest PNG size, and
# avoids streaming thousands of shadowed duplicates into QML.
fallback=${1:-}
dirs=("$HOME/.icons" "${XDG_DATA_HOME:-$HOME/.local/share}/icons")
IFS=":" read -ra xdg_dirs <<<"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for d in "${xdg_dirs[@]}"; do [[ -n $d ]] && dirs+=("$d/icons"); done
{
  for base in "${dirs[@]}"; do
    [[ -d $base ]] && find "$base" \( \( -path "*/apps/*" -o -path "*/devices/*" \) \( -name "*.svg" -o -name "*.png" \) \
      -o \( -path "*/mimetypes/*" -name "application-x-executable.png" \) \) 2>/dev/null
    echo
  done
  find /usr/share/pixmaps -maxdepth 1 \( -name "*.svg" -o -name "*.png" \) 2>/dev/null
  echo
  [[ -n $fallback && -d $fallback ]] && find "$fallback" -maxdepth 1 \( -name "*.svg" -o -name "*.png" \) 2>/dev/null
} | awk '
!length { dir++; next }
{
  name = $0; sub(/^.*\//, "", name); sub(/\.[^.]+$/, "", name);
  if (!length(name)) next;
  is_png = !/\.svg$/;
  tier = ($0 ~ /\/(Adwaita|AdwaitaLegacy|hicolor)\//) ? 0 : ($0 ~ /\/HighContrast\//) ? 2 : 1;
  sz = is_png && match($0, /\/[0-9]+x[0-9]+[@\/]/) ? substr($0, RSTART + 1) + 0 : 0;
  if (!(name in best)) {
    order[++count] = name;
    best[name] = $0; best_png[name] = is_png; best_dir[name] = dir; best_tier[name] = tier; best_sz[name] = sz;
  } else if (!is_png) {
    if (best_png[name] || (dir == best_dir[name] && tier < best_tier[name])) { best[name] = $0; best_png[name] = 0; best_dir[name] = dir; best_tier[name] = tier; best_sz[name] = 0 }
  } else if (best_png[name] && (dir < best_dir[name] || (dir == best_dir[name] && (tier < best_tier[name] || (tier == best_tier[name] && sz > best_sz[name]))))) {
    best[name] = $0; best_dir[name] = dir; best_tier[name] = tier; best_sz[name] = sz;
  }
}
END {
  for (i = 1; i <= count; i++) if (!best_png[order[i]]) print best[order[i]];
  for (i = 1; i <= count; i++) if (best_png[order[i]]) print best[order[i]];
}'
