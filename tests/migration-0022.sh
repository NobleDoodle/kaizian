#!/usr/bin/env bash
# Migration 0022 in a scratch home, run as kaizian-migrate runs it (bash -euo pipefail): Pocket,
# Theme Sync and the runner move to their Kaizian names, and a second run changes nothing.
# HOME, every XDG folder and the packages' root are inside the scratch folder; there is no user
# bus there, so no service is touched.
set -uo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
migration=$repo/base/migrations/0022.sh
scratch=$(mktemp -d -t kz-plugins-a.XXXXXX)
trap 'exec 7<&- 2>/dev/null; rm -rf -- "$scratch"' EXIT
pass=0 fail=0
is() { if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'not ok - %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"; fi; }
# A fresh home under the scratch folder, one per case.
new_home() { home=$(mktemp -d "$scratch/home.XXXXXX"); mkdir -m 700 "$home/run"; }
packages=$scratch/root
mkdir -p "$packages/usr/share/kaizian-theme-sync/hooks"
cp "$repo/plugins/org.kaizian.theme-sync/share/hooks/kaizian-theme-sync.sha256" "$packages/usr/share/kaizian-theme-sync/hooks/"
run() {
  env -i PATH=/usr/bin:/bin HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
    XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_RUNTIME_DIR="$home/run" \
    KAIZIAN_MIGRATION_ROOT="$packages" bash -euo pipefail "$migration" >/dev/null 2>"$scratch/err"
  local status=$?
  ((status == 0 || status == 75)) || cat "$scratch/err"
  return $status
}

# ---------------------------------------------------------------- plugin ids
new_home
mkdir -p "$home/.config/kaizian/layouts" "$home/dotfiles"
cat >"$home/dotfiles/shell.json" <<'JSON'
{"bar":{"layout":{"right":[{"id":"kaizian.tray"},{"id":"jrmmhm.pocket","members":["kaizian.tray"],"pinned":"eDP-1"},"jrmmhm.pocket"]}},
 "plugins":[{"id":"org.kaizian.chroma"},{"id":"org.kaizian.runner"}],"disabledPlugins":["kaizian.lock"],
 "note":"jrmmhm.pocket is the drawer"}
JSON
chmod 600 "$home/dotfiles/shell.json"
ln -s ../../dotfiles/shell.json "$home/.config/kaizian/shell.json"
echo '{"version":1,"bar":{"layout":{"right":[{"id":"jrmmhm.pocket","members":[]}]}}}' >"$home/.config/kaizian/layouts/work.json"
mkdir -p "$home/.config/hypr"
cat >"$home/dotfiles/bindings.lua" <<'LUA'
local om = "kaizian-shell org.kaizian.chroma"
o.bind("SUPER + ALT + G", "Theme Sync: GTK", om .. " toggleGtk")
o.bind("SUPER + ALT + R", "refresh", "kaizian-shell org.kaizian.chroma refresh; kaizian-shell org.kaizian.chroma open")
-- org.kaizian.chromatic is someone else's
LUA
chmod 640 "$home/dotfiles/bindings.lua"
ln -s ../../dotfiles/bindings.lua "$home/.config/hypr/bindings.lua"

run; is "the migration succeeds" 0 $?
sj=$home/dotfiles/shell.json
is "shell.json stays a link to the dotfile" yes "$([[ -L $home/.config/kaizian/shell.json ]] && echo yes)"
is "its mode is kept" 600 "$(stat -c %a "$sj")"
is "Pocket's entries, bare and object" '[{"id":"kaizian.tray"},{"id":"org.kaizian.pocket","members":["kaizian.tray"],"pinned":"eDP-1"},"org.kaizian.pocket"]' "$(jq -c '.bar.layout.right' "$sj")"
is "text that only mentions the id stays" "jrmmhm.pocket is the drawer" "$(jq -r '.note' "$sj")"
is "Theme Sync's plugin entry" '["org.kaizian.theme-sync","org.kaizian.runner"]' "$(jq -c '[.plugins[].id]' "$sj")"
bl=$home/dotfiles/bindings.lua
is "keys bound to Theme Sync's IPC" 3 "$(grep -o 'org\.kaizian\.theme-sync' "$bl" | wc -l)"
is "every one, side by side too" 0 "$(grep -c 'org\.kaizian\.chroma[^t]' "$bl")"
is "a longer name is someone else's" 1 "$(grep -c 'org\.kaizian\.chromatic' "$bl")"
is "the Lua file stays a link, its mode kept" "yes 640" "$([[ -L $home/.config/hypr/bindings.lua ]] && echo yes) $(stat -c %a "$bl")"
is "a saved layout's Pocket" org.kaizian.pocket "$(jq -r '.bar.layout.right[0].id' "$home/.config/kaizian/layouts/work.json")"

before=$(md5sum "$sj" "$bl" "$home/.config/kaizian/layouts/work.json")
run; is "a second run succeeds" 0 $?
is "a second run changes nothing" "$before" "$(md5sum "$sj" "$bl" "$home/.config/kaizian/layouts/work.json")"

new_home
run; is "an account with no Kaizian config is left alone" 0 $?

# ---------------------------------------------------------- Theme Sync's engine
new_home
st=$home/.local/state/hyprchroma
dt=$home/.local/share/hyprchroma
profile=$home/.mozilla/firefox/abc.default
open_profile=$home/.mozilla/firefox/open.default
mkdir -p "$st/original/files" "$st/icons" "$dt/icons/apps" "$home/.icons/Kaizian-Icons/apps" \
  "$home/.config/gtk-3.0" "$home/.config/gtk-4.0" "$home/.config/YouTube Music" "$home/.config/vesktop/settings" \
  "$home/.local/share/applications" "$profile/chrome" "$open_profile/chrome" "$home/.config/kaizian/hooks/theme-set.d" \
  "$home/.config/kaizian/hooks/font-set.d"
echo '{"frameworks":{"gtk":true},"restartMode":"confirm"}' >"$st/settings.json"
echo '{"fingerprint":"abc","theme":"tokyo-night"}' >"$st/status.json"
cat >"$st/original/manifest.json" <<JSON
{"files":{"gtk3_hyprchroma_css":{"existed":false},"gtk3_css":{"existed":true}},
 "browsers":{"firefox":{"$profile":{"existed":{"chrome":false}},"$open_profile":{"existed":{"chrome":true,"userChrome":true}}}}}
JSON
echo "user css" >"$st/original/files/gtk3_css"
echo "{\"icon\":\"$dt/icons/apps/x.svg\"}" >"$st/icons/settings.json"
echo '<svg/>' >"$dt/icons/apps/x.svg"
ln -s x.svg "$dt/icons/apps/inside.svg"
ln -s "$(realpath --relative-to="$dt/icons/apps" "$repo/README.md")" "$dt/icons/apps/outside.svg"
ln -s ../../../.local/share/hyprchroma/icons/apps/x.svg "$home/.icons/Kaizian-Icons/apps/firefox.svg"
for v in gtk-3.0 gtk-4.0; do
  echo '/* Generated by Hyprchroma */' >"$home/.config/$v/hyprchroma.css"
  printf '@import url("hyprchroma.css");\nwindow { padding: 1px; }\n' >"$home/.config/$v/gtk.css"
done
echo 'pear' >"$home/.config/YouTube Music/hyprchroma.css"
echo "{\"options\":{\"themes\":[\"$home/.config/YouTube Music/hyprchroma.css\"]}}" >"$home/.config/YouTube Music/config.json"
printf '/* kaizian-chroma: begin. Written from your Kaizian theme at every theme change; edits between these two lines are replaced. */\n:root{}\n/* kaizian-chroma: end */\nmine {}\n' \
  >"$home/.config/vesktop/settings/quickCss.css"
printf '[Desktop Entry]\nIcon=kaizian-covers-x\nX-kaizian-chroma-Original-Icon=/opt/x.png\n' >"$home/.local/share/applications/x.desktop"
echo 'firefox' >"$profile/chrome/hyprchroma.css"
printf '@import url("hyprchroma.css");\n#nav-bar {}\n' >"$profile/chrome/userChrome.css"
: >"$profile/.parentlock"
echo 'open' >"$open_profile/chrome/hyprchroma.css"
printf '@import url("hyprchroma.css");\n#tabs {}\n' >"$open_profile/chrome/userChrome.css"
: >"$open_profile/.parentlock"
# The hook Kaizian installed as hyprchroma (a45e03dd in the list).
git -C "$repo" show 126507a:plugins/org.kaizian.chroma/share/hooks/hyprchroma >"$home/.config/kaizian/hooks/theme-set.d/hyprchroma"
echo '# mine' >"$home/.config/kaizian/hooks/font-set.d/hyprchroma"

# One browser holds its profile's lock open: that profile is left to Theme Sync, everything else
# moves, and the migration is done.
exec 7<"$open_profile/.parentlock"
run; is "a profile in use does not hold the migration" 0 $?
ns=$home/.local/state/kaizian/theme-sync
nd=$home/.local/share/kaizian/theme-sync
is "the state folder moved under kaizian/" "yes no" "$([[ -d $ns ]] && echo yes) $([[ -e $st ]] && echo yes || echo no)"
is "the data folder moved under kaizian/" "yes no" "$([[ -d $nd ]] && echo yes) $([[ -e $dt ]] && echo yes || echo no)"
is "the profile in use is left as it was" 'open @import url("hyprchroma.css");' "$(cat "$open_profile/chrome/hyprchroma.css") $(head -1 "$open_profile/chrome/userChrome.css")"

is "a shipped hook goes" no "$([[ -e $home/.config/kaizian/hooks/theme-set.d/hyprchroma ]] && echo yes || echo no)"
is "the user's own hook is kept, not run" "# mine" "$(cat "$ns"/replaced-hooks/font-set-* 2>/dev/null)"
is "manifest keys take the new names" '["gtk3_css","gtk3_theme_sync_css"]' "$(jq -c '.files | keys' "$ns/original/manifest.json")"
is "the profile record keeps its path" true "$(jq --arg p "$profile" '.browsers.firefox | has($p)' "$ns/original/manifest.json")"
is "the captured gtk.css stays" "user css" "$(cat "$ns/original/files/gtk3_css")"
is "paths recorded in state point at the new data folder" "$nd/icons/apps/x.svg" "$(jq -r .icon "$ns/icons/settings.json")"
is "the next sync rewrites everything" null "$(jq .fingerprint "$ns/status.json")"
is "settings are kept" confirm "$(jq -r .restartMode "$ns/settings.json")"
is "a link inside the data folder still resolves" '<svg/>' "$(cat "$nd/icons/apps/inside.svg")"
is "a link out of the data folder still resolves" yes "$([[ -f $nd/icons/apps/outside.svg ]] && echo yes)"
is "the icon theme's link into it still resolves" '<svg/>' "$(cat "$home/.icons/Kaizian-Icons/apps/firefox.svg")"
for v in gtk-3.0 gtk-4.0; do
  is "$v: the stylesheet is renamed" "yes no" "$([[ -f $home/.config/$v/kaizian-theme-sync.css ]] && echo yes) $([[ -e $home/.config/$v/hyprchroma.css ]] && echo yes || echo no)"
  is "$v: gtk.css imports it, the user's rules kept" '@import url("kaizian-theme-sync.css");|window { padding: 1px; }' "$(paste -sd'|' "$home/.config/$v/gtk.css")"
done
is "Pear's stylesheet and its config" "yes $home/.config/YouTube Music/kaizian-theme-sync.css" \
  "$([[ -f $home/.config/YouTube\ Music/kaizian-theme-sync.css ]] && echo yes) $(jq -r '.options.themes[0]' "$home/.config/YouTube Music/config.json")"
is "Vesktop's block markers" 2 "$(grep -c 'kaizian-theme-sync: ' "$home/.config/vesktop/settings/quickCss.css")"
is "a desktop entry's recorded icon" "X-Kaizian-Theme-Sync-Original-Icon=/opt/x.png" "$(grep Original "$home/.local/share/applications/x.desktop")"
is "the profile's stylesheet and import" 'firefox @import url("kaizian-theme-sync.css");' "$(cat "$profile/chrome/kaizian-theme-sync.css") $(head -1 "$profile/chrome/userChrome.css")"

before=$(find "$home" -type f -exec md5sum {} + | sort)
run; is "a second run succeeds" 0 $?
is "a second run changes nothing" "$before" "$(find "$home" -type f -exec md5sum {} + | sort)"

# The browser closes; Theme Sync's next write of that profile (sync_firefox_profile, as
# sync-browsers runs it) takes the old names out and writes the new ones.
exec 7<&-
env -i PATH=/usr/bin:/bin HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
  XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_RUNTIME_DIR="$home/run" \
  python3 -I -B - "$repo/plugins/org.kaizian.theme-sync/lib/theme-sync-state" "$open_profile" "$ns" <<'PY' 2>"$scratch/err" || cat "$scratch/err"
import json, os, sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("theme_sync_state", sys.argv[1])
state = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(state)
profile = state.BrowserProfile(os.path.dirname(sys.argv[2]), (os.path.basename(sys.argv[2]),))
manifest = json.load(open(os.path.join(sys.argv[3], "original/manifest.json")))
assert state.sync_firefox_profile(profile, "new", manifest) == []
PY
is "the later sync takes the old names out" "no" "$([[ -e $open_profile/chrome/hyprchroma.css ]] && echo yes || echo no)"
is "and writes the new ones, the user's rules kept" 'new|@import url("kaizian-theme-sync.css");|#tabs {}' \
  "$(cat "$open_profile/chrome/kaizian-theme-sync.css")|$(paste -sd'|' "$open_profile/chrome/userChrome.css")"

# ------------------------------------------------------------------ the runner
new_home
(umask 077 && for base in .config .local/share .local/state .cache; do mkdir -p "$home/$base/noblerunner"; done &&
  mkdir -p "$home/.local/share/noblerunner/db")
echo '{"items":{"app:firefox":{}}}' >"$home/.local/share/noblerunner/db/frecency.json"
chmod 600 "$home/.local/share/noblerunner/db/frecency.json"
echo '{"currencyRates":true}' >"$home/.config/noblerunner/config.json"
mkdir -p "$home/.config/kaizian/runner"   # made by a runner that started before this ran
echo '{}' >"$home/.config/kaizian/runner/config.json"
mkdir -p "$home/.config/hypr"
cat >"$home/.config/hypr/noblerunner.lua" <<'LUA'
o.bind("ALT + SPACE", "launcher", hl.dsp.global("noblerunner:toggle"))
o.bind("SUPER + R", "launcher", "kaizian-shell noblerunner toggle")
require("hypr.noblerunner")
LUA
run; is "the runner's part succeeds" 0 $?
is "its data moved under kaizian/, private" '600 {"items":{"app:firefox":{}}}' \
  "$(stat -c %a "$home/.local/share/kaizian/runner/db/frecency.json") $(cat "$home/.local/share/kaizian/runner/db/frecency.json")"
is "the old config wins over one made before the migration" '{"currencyRates":true} {}' \
  "$(cat "$home/.config/kaizian/runner/config.json") $(cat "$home/.config/kaizian/runner.before-0022/config.json")"
is "state and cache moved" "yes yes" "$([[ -d $home/.local/state/kaizian/runner ]] && echo yes) $([[ -d $home/.cache/kaizian/runner ]] && echo yes)"
is "no noblerunner folder is left" 0 "$(find "$home" -name noblerunner -type d | wc -l)"
is "keys bound to its shortcut and IPC" 'hl.dsp.global("org.kaizian.runner:toggle"))|"kaizian-shell org.kaizian.runner toggle")|require("hypr.noblerunner")' \
  "$(grep -o 'hl.dsp.global.*\|"kaizian-shell.*\|require.*' "$home/.config/hypr/noblerunner.lua" | paste -sd'|')"
before=$(find "$home" -type f -exec md5sum {} + | sort)
run; is "a second run changes nothing" "$before" "$(find "$home" -type f -exec md5sum {} + | sort)"

# A package that has not landed yet: the ids move, the engine's part waits.
new_home
mkdir -p "$home/.local/state/hyprchroma"
KAIZIAN_MIGRATION_ROOT_SAVED=$packages packages=$scratch/empty
run; is "before the package lands it stays pending" 75 $?
is "and moves nothing of the engine's" yes "$([[ -d $home/.local/state/hyprchroma ]] && echo yes)"
packages=$KAIZIAN_MIGRATION_ROOT_SAVED

echo "migration-0022: $pass passed, $fail failed"
((fail == 0))
