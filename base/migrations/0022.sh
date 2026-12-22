echo "Pocket, Theme Sync and the runner take their Kaizian names"
# Kaizian's own plugins drop the names they came with. Each section below moves one name in
# this account: its plugin entries, folders and the keys bound to its IPC. Takes effect at the
# next shell start. Every section can run again: what has moved is left as it is.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
data_home=${XDG_DATA_HOME:-$HOME/.local/share}
# Where the packages' files are; a test points it at a scratch copy.
root=${KAIZIAN_MIGRATION_ROOT:-}

# A JSON file with every string and key that is exactly an old plugin id replaced by the new
# one: bar entries, Pocket members, plugins[], disabledPlugins and the like. Written where a
# dotfile manager's link points, and only when something changed.
rename_ids_in() {
  local file=$1 old=$2 new=$3 tmp
  [[ -L $file ]] && file=$(realpath -- "$file")
  [[ -f $file && -s $file ]] || return 0
  jq -e 'type == "object"' "$file" >/dev/null 2>&1 || return 0
  tmp=$(mktemp "$file.XXXXXX")
  if jq --arg old "$old" --arg new "$new" 'walk(if type == "object" then with_entries(if .key == $old then .key = $new end)
                                   elif . == $old then $new end)' "$file" >"$tmp" \
      && [[ -s $tmp ]] && ! cmp -s "$tmp" "$file"; then
    chmod --reference="$file" "$tmp" 2>/dev/null || true
    mv -- "$tmp" "$file"
  else
    rm -f -- "$tmp"
  fi
}

# shell.json and every saved layout (~/.config/kaizian/layouts, kaizian-layout save).
rename_plugin_id() {
  local layout
  rename_ids_in "$config_home/kaizian/shell.json" "$1" "$2"
  for layout in "$config_home"/kaizian/layouts/*.json; do
    [[ -e $layout ]] && rename_ids_in "$layout" "$1" "$2"
  done
  return 0
}

# The user's own Hyprland files (~/.config/hypr, keys bound to a plugin's IPC or command):
# every whole word that is $1 becomes $2. Written where a link points, mode kept, and only a
# file that names it.
rename_in_hypr() {
  local file target
  while IFS= read -r -d '' file; do
    target=$file
    [[ -L $target ]] && target=$(realpath -- "$target")
    [[ -f $target ]] && grep -qF -- "$1" "$target" || continue
    OLD=$1 NEW=$2 perl -pi -e 's/(?<![A-Za-z0-9_.-])\Q$ENV{OLD}\E(?![A-Za-z0-9_.-])/$ENV{NEW}/g' -- "$target"
  done < <(find "$config_home/hypr" -name '*.lua' \( -type f -o -type l \) -print0 2>/dev/null)
  return 0
}

# Whether this account's user manager can be asked (no bus outside a session).
user_manager() { systemctl --user show-environment >/dev/null 2>&1; }

# Pocket: jrmmhm.pocket becomes org.kaizian.pocket.
rename_plugin_id jrmmhm.pocket org.kaizian.pocket

# Theme Sync: org.kaizian.chroma becomes org.kaizian.theme-sync, its IPC target too.
rename_plugin_id org.kaizian.chroma org.kaizian.theme-sync
rename_in_hypr org.kaizian.chroma org.kaizian.theme-sync

# The rest waits for the package that ships the new names (kaizian-plugins): 75 leaves this
# migration pending until it has landed.
hook_list=$root/usr/share/kaizian-theme-sync/hooks/kaizian-theme-sync.sha256
[[ -f $hook_list ]] || exit 75

# The runner: its folders move from noblerunner to kaizian/runner (a folder the new runner made
# before this ran, from nothing, is kept beside the old one's, which wins); keys bound to its IPC
# target and global shortcut take the new names. The old runtime folder is left: it goes with
# the session.
move_folder() {
  local old=$1 new=$2
  [[ -d $old && ! -L $old ]] || return 0
  mkdir -p -- "${new%/*}"
  if [[ -e $new || -L $new ]]; then
    mv -T -- "$new" "$new.before-0022"
  fi
  mv -T -- "$old" "$new"
}
move_folder "$config_home/noblerunner" "$config_home/kaizian/runner"
move_folder "$data_home/noblerunner" "$data_home/kaizian/runner"
move_folder "$state_home/noblerunner" "$state_home/kaizian/runner"
move_folder "${XDG_CACHE_HOME:-$HOME/.cache}/noblerunner" "${XDG_CACHE_HOME:-$HOME/.cache}/kaizian/runner"
rename_in_hypr "kaizian-shell noblerunner" "kaizian-shell org.kaizian.runner"
rename_in_hypr noblerunner:toggle org.kaizian.runner:toggle

# Theme Sync's engine: hyprchroma becomes kaizian-theme-sync.
# Neither service may write while its folders move: the old one runs on in a session that
# started before the update, and the new one may have started since.
if user_manager; then
  systemctl --user stop hyprchromad.service kaizian-theme-sync.service >/dev/null 2>&1 || true
fi
# The theme hooks: one a Kaizian release installed goes (the service installs the new one when
# it starts); one of the user's own under that name is kept in the state folder, not run.
for hook in theme-set font-set; do
  file=$config_home/kaizian/hooks/$hook.d/hyprchroma
  [[ -e $file || -L $file ]] || continue
  if [[ -f $file && ! -L $file ]] && grep -qxF -- "$(sha256sum <"$file" | cut -d' ' -f1)" "$hook_list"; then
    rm -f -- "$file"
  else
    (umask 077 && mkdir -p -- "$state_home/hyprchroma/replaced-hooks")
    mv -- "$file" "$state_home/hyprchroma/replaced-hooks/$hook-$EPOCHSECONDS"
  fi
done
# The state and data folders move under kaizian/, and what Theme Sync wrote into apps' own
# configs takes the new names. A browser or Thunderbird profile in use is left as it is until
# the app is closed: this migration then exits 75 and runs again at the next update.
status=0
python3 -I - "$state_home" "$data_home" "$config_home" "$HOME" <<'MOVE' || status=$?
import json, os, re, sys
from pathlib import Path

state_home, data_home, config_home, home = map(Path, sys.argv[1:5])
OLD_STATE, NEW_STATE = state_home / "hyprchroma", state_home / "kaizian" / "theme-sync"
OLD_DATA, NEW_DATA = data_home / "hyprchroma", data_home / "kaizian" / "theme-sync"
NAMES = [("gtk3_hyprchroma_css", "gtk3_theme_sync_css"), ("gtk4_hyprchroma_css", "gtk4_theme_sync_css"),
         ("hyprchroma-content.css", "kaizian-theme-sync-content.css"), ("hyprchroma.css", "kaizian-theme-sync.css")]


def renamed(text):
    for old, new in ((str(OLD_STATE), str(NEW_STATE)), (str(OLD_DATA), str(NEW_DATA)), *NAMES):
        text = text.replace(old, new)
    return text


def edit(path, change):
    """A text file changed in place: through a link, its target's text; mode kept."""
    try:
        if not path.is_file():
            return
        real = Path(os.path.realpath(path))
        text = real.read_text()
    except (OSError, UnicodeDecodeError):
        return
    new = change(text)
    if new == text:
        return
    temporary = real.with_name(f".{real.name}.0022")
    temporary.write_text(new)
    os.chmod(temporary, real.stat().st_mode & 0o7777)
    os.replace(temporary, real)


def move_folder(old, new):
    """old becomes new. A new folder already there was made by the new service before this ran,
    from nothing: the old one wins, and the new one is kept beside it."""
    if not old.is_dir() or old.is_symlink():
        return False
    new.parent.mkdir(parents=True, exist_ok=True)
    if new.exists() or new.is_symlink():
        new.rename(new.with_name(new.name + ".before-0022"))
    old.rename(new)
    return True


def links(top):
    for directory, folders, files in os.walk(top):
        for name in folders + files:
            path = Path(directory) / name
            if path.is_symlink():
                yield path


def relink(link, was_in):
    """Point link at the file it pointed at before the data folder moved: a target inside the
    old folder is now inside the new one, and a relative target is measured from where the link
    is now. was_in is the folder the link itself was in."""
    target = os.readlink(link)
    pointed = Path(target) if os.path.isabs(target) else Path(os.path.normpath(was_in / target))
    if pointed == OLD_DATA or OLD_DATA in pointed.parents:
        pointed = NEW_DATA / pointed.relative_to(OLD_DATA)
    new_target = str(pointed) if os.path.isabs(target) else os.path.relpath(pointed, link.parent)
    if new_target != target:
        os.unlink(link)
        os.symlink(new_target, link)


if move_folder(OLD_DATA, NEW_DATA):
    for link in list(links(NEW_DATA)):
        relink(link, OLD_DATA / link.parent.relative_to(NEW_DATA))
for top in (home / ".icons", data_home / "icons"):
    if top.is_dir():
        for link in list(links(top)):
            relink(link, link.parent)


def rewrite_json(path):
    def change(text):
        try:
            data = json.loads(text)
        except ValueError:
            return text

        def walk(value):
            if isinstance(value, dict):
                return {renamed(k): walk(v) for k, v in value.items()}
            if isinstance(value, list):
                return [walk(v) for v in value]
            return renamed(value) if isinstance(value, str) else value
        data = walk(data)
        if path.name == "status.json" and isinstance(data, dict):
            data.pop("fingerprint", None)  # so the next sync rewrites everything under the new names
        return json.dumps(data, indent=2) + "\n"
    edit(path, change)


move_folder(OLD_STATE, NEW_STATE)
if NEW_STATE.is_dir():
    captured = NEW_STATE / "original" / "files"
    for old, new in NAMES[:2]:
        if (captured / old).is_file() and not (captured / new).exists():
            (captured / old).rename(captured / new)
    for path in NEW_STATE.rglob("*.json"):
        rewrite_json(path)


def rename_file(directory, old, new):
    path = directory / old
    if path.is_file() and not path.is_symlink():
        if (directory / new).exists():
            path.unlink()
        else:
            path.rename(directory / new)


IMPORT = re.compile(r'^@import url\("hyprchroma(-content)?\.css"\);$', re.M)


def import_renamed(text):
    return IMPORT.sub(lambda m: f'@import url("kaizian-theme-sync{m.group(1) or ""}.css");', text)


for version in ("gtk-3.0", "gtk-4.0"):
    rename_file(config_home / version, "hyprchroma.css", "kaizian-theme-sync.css")
    edit(config_home / version / "gtk.css", import_renamed)

pear = config_home / "YouTube Music"
rename_file(pear, "hyprchroma.css", "kaizian-theme-sync.css")
edit(pear / "config.json", lambda text: text.replace("/hyprchroma.css", "/kaizian-theme-sync.css"))

for quick in (config_home / "vesktop/settings/quickCss.css",
              home / ".var/app/dev.vencord.Vesktop/config/vesktop/settings/quickCss.css"):
    edit(quick, lambda text: text.replace("/* kaizian-chroma: begin.", "/* kaizian-theme-sync: begin.")
         .replace("/* kaizian-chroma: end */", "/* kaizian-theme-sync: end */"))

applications = data_home / "applications"
if applications.is_dir():
    for entry in applications.glob("*.desktop"):
        if not entry.is_symlink():
            edit(entry, lambda text: re.sub(r"^X-kaizian-chroma-Original-Icon=",
                                            "X-Kaizian-Theme-Sync-Original-Icon=", text, flags=re.M))


def in_use(profile):
    """A process has the profile's lock open: the browser runs on it (the lock symlink a crash
    leaves behind says nothing)."""
    lock = os.path.join(profile, ".parentlock")
    for entry in Path("/proc").iterdir():
        if entry.name.isdigit():
            try:
                if any(os.readlink(entry / "fd" / fd) == lock for fd in os.listdir(entry / "fd")):
                    return True
            except OSError:
                continue
    return False


try:
    manifest = json.loads((NEW_STATE / "original" / "manifest.json").read_text())
except (OSError, ValueError):
    manifest = {}
profiles = [*((manifest.get("browsers") or {}).get("firefox") or {}),
            *((manifest.get("thunderbird") or {}).get("profiles") or {})]
waiting = False
for profile in profiles:
    chrome = Path(profile) / "chrome"
    if not chrome.is_dir() or chrome.is_symlink():
        continue
    if in_use(profile):
        waiting = True
        continue
    rename_file(chrome, "hyprchroma.css", "kaizian-theme-sync.css")
    rename_file(chrome, "hyprchroma-content.css", "kaizian-theme-sync-content.css")
    edit(chrome / "userChrome.css", import_renamed)
    edit(chrome / "userContent.css", import_renamed)
sys.exit(75 if waiting else 0)
MOVE
if user_manager; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  systemctl --user start kaizian-theme-sync.service >/dev/null 2>&1 || true
fi
((status == 0 || status == 75)) || exit "$status"

kaizian-shell -q shell rescanPlugins 2>/dev/null || true
((status == 0)) || exit 75
exit 0
