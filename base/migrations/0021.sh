echo "Kaizian Settings keeps its files under its own name"
# Settings' store, generated Hyprland file, caches and the markers it writes in your Hyprland
# files take Kaizian Settings' name:
#   ~/.config/kaizian/omacontrol.json -> settings.json
#   ~/.config/hypr/omacontrol.lua     -> kaizian-settings.lua, and hyprland.lua's require of it
#   ~/.cache/kaizian/omacontrol/      -> ~/.cache/kaizian/settings/
#   <file>.omacontrol.bak             -> <file>.kaizian-settings.bak (the copy kept before
#                                        Settings first changed a file of yours)
# Only the marker lines, the require and kaizian-titlebars.lua's note of the file change in
# your files; a file of the new name that is already there is left as it is. Waits for the
# Settings package that reads the new names.
settings=${KAIZIAN_PATH:-/usr/share/kaizian}/settings
[[ -f $settings/bin/settings-helper ]] || exit 75

config=${XDG_CONFIG_HOME:-$HOME/.config}
cache=${XDG_CACHE_HOME:-$HOME/.cache}
state=${XDG_STATE_HOME:-$HOME/.local/state}
hypr=$config/hypr

move() { # <old> <new>: the old one goes either way; an existing new one wins
  [[ -e $1 || -L $1 ]] || return 0
  if [[ -e $2 || -L $2 ]]; then rm -rf "$1"; else mv "$1" "$2"; fi
}

move "$config/kaizian/omacontrol.json" "$config/kaizian/settings.json"

# The new file goes in before hyprland.lua requires it, and the old one goes after, so a
# reload in between always finds the file it is told to load.
if [[ -f $hypr/omacontrol.lua && ! -e $hypr/kaizian-settings.lua ]]; then
  cp -p "$hypr/omacontrol.lua" "$hypr/kaizian-settings.lua"
fi

# The exact lines Settings wrote, in the files they are in; nothing else is touched. A file
# symlinked into a dotfiles repository is changed where the link points.
for file in "$hypr"/*.lua; do
  [[ -f $file ]] || continue
  python3 -I - "$file" <<'PY'
import os, re, sys
path = os.path.realpath(sys.argv[1])
text = open(path, encoding="utf-8").read()
new = text
for old, rep in (
    ('require("hypr.omacontrol")', 'require("hypr.kaizian-settings")'),
    ("(omacontrol:managed)", "(kaizian-settings:managed)"),
    ("-- >>> omacontrol settings >>>", "-- >>> kaizian-settings >>>"),
    ("-- <<< omacontrol settings <<<", "-- <<< kaizian-settings <<<"),
    ("-- >>> omacontrol bindings (generated; edit them in Kaizian Settings)",
     "-- >>> kaizian-settings bindings (generated; edit them in Kaizian Settings)"),
    ("-- <<< omacontrol bindings", "-- <<< kaizian-settings bindings"),
    # kaizian-titlebars.lua as Kaizian shipped it names the generated file in a comment:
    # with it renamed, the copy is the one new accounts get.
    ("-- sets kaizian_titlebars in omacontrol.lua:", "-- sets kaizian_titlebars in kaizian-settings.lua:"),
):
    new = new.replace(old, rep)
# A display's scale kept for the clamshell watcher (monitors.lua): its comment lines start
# with the marker and its rule ends with it.
new = re.sub(r"(?m)^-- omacontrol:", "-- kaizian-settings:", new)
new = re.sub(r"(?m)  -- omacontrol$", "  -- kaizian-settings", new)
if new != text:
    tmp = path + ".kaizian-migrate"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(new)
    os.chmod(tmp, os.stat(path).st_mode & 0o7777)
    os.replace(tmp, path)
PY
done
rm -f "$hypr/omacontrol.lua"

move "$cache/kaizian/omacontrol" "$cache/kaizian/settings"

# The first-touch copies: beside the files Settings writes in your home and ~/.config.
while IFS= read -r -d '' bak; do
  move "$bak" "${bak%.omacontrol.bak}.kaizian-settings.bak"
done < <(find "$HOME" -maxdepth 1 -name '*.omacontrol.bak' -print0 2>/dev/null
         find "$config" -xdev -name '*.omacontrol.bak' -print0 2>/dev/null)

# What an OmaSettings migration once logged; nothing reads it.
rm -f "$state/omacontrol/migrate.log" "$state/omacontrol/migrate-last.json"
rmdir "$state/omacontrol" 2>/dev/null || true

hyprctl reload >/dev/null 2>&1 || true
exit 0
