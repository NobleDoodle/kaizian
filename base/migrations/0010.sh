echo "Bar: the built-in workspace numbers give way to Workspaces"

# The shell's built-in kaizian.workspaces bar widget is gone (the owner, 2026-12-18): Workspaces
# (kaizian.msn-ctrl) is Kaizian's workspace indicator, and the bar editor listed both under one
# name. A bar that still names the old widget gets Workspaces in its place, or just loses the
# entry where Workspaces is already on the bar; the lists a Pocket keeps follow, as do the bar's
# center anchor and disabledPlugins. A clone of the old widget is the account's own plugin and
# stays.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
shell_json=$config_home/kaizian/shell.json
[[ -f $shell_json && ! -L $shell_json ]] || exit 0
python3 - "$shell_json" <<'PY'
import json, os, sys, tempfile
OLD, NEW = "kaizian.workspaces", "kaizian.msn-ctrl"
path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
except (OSError, ValueError):
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
before = json.dumps(d, sort_keys=True)

def entry_id(entry):
    if isinstance(entry, str):
        return entry
    return entry.get("id") if isinstance(entry, dict) else None

def ids(tokens):
    # A list of ids where NEW takes OLD's place, once.
    out = []
    for token in tokens:
        name = NEW if token.strip() == OLD else token
        if name.strip() == NEW and any(t.strip() == NEW for t in out):
            continue
        out.append(name)
    return out

bar = d.get("bar")
layout = bar.get("layout") if isinstance(bar, dict) else None
if isinstance(layout, dict):
    sections = [v for v in layout.values() if isinstance(v, list)]
    placed = any(entry_id(e) == NEW for entries in sections for e in entries)
    for section, entries in layout.items():
        if not isinstance(entries, list):
            continue
        out = []
        for entry in entries:
            if entry_id(entry) == OLD:
                # The old widget's own settings mean nothing to the new one.
                if placed:
                    continue
                placed = True
                entry = {"id": NEW}
            elif isinstance(entry, dict):
                members = entry.get("members")
                if isinstance(members, list):
                    entry["members"] = ids([m for m in members if isinstance(m, str)])
                elif isinstance(members, str) and members:
                    entry["members"] = ",".join(ids(members.split(",")))
            out.append(entry)
        layout[section] = out
if isinstance(bar, dict) and bar.get("centerAnchor") == OLD:
    bar["centerAnchor"] = NEW
if isinstance(d.get("disabledPlugins"), list):
    d["disabledPlugins"] = [p for p in d["disabledPlugins"] if p != OLD]

if json.dumps(d, sort_keys=True) == before:
    sys.exit(0)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".shell.json.")
with os.fdopen(fd, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.chmod(tmp, os.stat(path).st_mode & 0o777)
os.replace(tmp, path)
PY
