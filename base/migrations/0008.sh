echo "Workspaces: the overview, bar spaces and Alt-Tab plugin is now kaizian.msn-ctrl"

# The plugin that was org.kaizian.msn-ctrl is named Workspaces and carries the id
# kaizian.msn-ctrl. New accounts get the id from the shipped shell.json; an existing account's
# shell.json names its bar widgets and plugins itself, so the old id is renamed here wherever
# it stands: plugins[], every bar layout entry, the lists a Pocket keeps (`members`, a comma
# string or an array), disabledPlugins and the bar's center anchor. The shell watches the
# file and loads the plugin under its new id at once.
#
# The plugin's own state files (saved spaces, their names, the bar style) are not named after the
# id, so this migration leaves them; 0023 gives them the plugin's name.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
shell_json=$config_home/kaizian/shell.json
if [[ -f $shell_json && ! -L $shell_json ]]; then
  python3 - "$shell_json" <<'PY'
import json, os, sys, tempfile
OLD, NEW = "org.kaizian.msn-ctrl", "kaizian.msn-ctrl"
path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
except (OSError, ValueError):
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)

changed = False

def renamed(text):
    # An id on its own, or one of a comma list of ids (a Pocket's members).
    parts = text.split(",")
    if not any(p.strip() == OLD for p in parts):
        return text
    return ",".join(p.replace(OLD, NEW) if p.strip() == OLD else p for p in parts)

def walk(value):
    global changed
    if isinstance(value, dict):
        for key in list(value):
            item = value[key]
            if isinstance(item, str):
                new = renamed(item)
                if new != item:
                    value[key] = new
                    changed = True
            else:
                walk(item)
    elif isinstance(value, list):
        for i, item in enumerate(value):
            if isinstance(item, str):
                new = renamed(item)
                if new != item:
                    value[i] = new
                    changed = True
            else:
                walk(item)

walk(d)
if not changed:
    sys.exit(0)

def entry_id(entry):
    if isinstance(entry, str):
        return entry
    return entry.get("id") if isinstance(entry, dict) else None

def once(entries, seen):
    # A file that already named the new id beside the old one keeps one of them: the first.
    out = []
    for entry in entries:
        if entry_id(entry) == NEW:
            if seen[0]:
                continue
            seen[0] = True
        out.append(entry)
    return out

bar = d.get("bar")
layout = bar.get("layout") if isinstance(bar, dict) else None
if isinstance(layout, dict):
    seen = [False]
    for section, entries in layout.items():
        if isinstance(entries, list):
            layout[section] = once(entries, seen)
            for entry in layout[section]:
                if isinstance(entry, dict) and isinstance(entry.get("members"), list):
                    entry["members"] = once(entry["members"], [False])
for key in ("plugins", "disabledPlugins", "cloneSourceRestores"):
    if isinstance(d.get(key), list):
        d[key] = once(d[key], [False])

fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".shell.json.")
with os.fdopen(fd, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.chmod(tmp, os.stat(path).st_mode & 0o777)
os.replace(tmp, path)
PY
fi

# A copy of the plugin in the account's own plugins folder still carries the old id, which
# nothing names any more: the packaged plugin is the one that runs. It is left for its owner.
old_copy=$config_home/kaizian/plugins/org.kaizian.msn-ctrl
if [[ -d $old_copy ]]; then
  echo "  $old_copy is a copy under the old id and is no longer loaded; remove it, or move it to kaizian.msn-ctrl with the new id in its manifest.json, to keep using it"
fi
