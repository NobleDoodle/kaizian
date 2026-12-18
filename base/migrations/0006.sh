echo "Window zones: the snap preview and the layouts picker join the shell"

# plugins/org.kaizian.zones is a service of the shell (roadmap 4A): the outline of the zone a
# window dragged by its title bar will snap into, and the zone layouts picker on Super + Z.
# New accounts get it from the shipped shell.json; an existing account's shell.json lists its
# plugins itself, so the entry is added here. The shell watches the file and mounts the
# service at once.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
shell_json=$config_home/kaizian/shell.json
[[ -f $shell_json && ! -L $shell_json ]] || exit 0
python3 - "$shell_json" <<'PY'
import json, os, sys, tempfile
path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
except (OSError, ValueError):
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
plugins = d.setdefault("plugins", [])
if not isinstance(plugins, list) or any(isinstance(p, dict) and p.get("id") == "org.kaizian.zones" for p in plugins):
    sys.exit(0)
if "org.kaizian.zones" in (d.get("disabledPlugins") or []):
    sys.exit(0)
plugins.append({"id": "org.kaizian.zones"})
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".shell.json.")
with os.fdopen(fd, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, path)
PY
