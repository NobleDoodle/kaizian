echo "LocalSend: the plugin is kaizian.localsend"

# Kaizian's LocalSend plugin was io.github.nobledoodle.localsend, a third-party id from before
# it was Kaizian's own; it is now kaizian.localsend, in the namespace of Kaizian's own plugins.
# New accounts get the id from the shipped shell.json; an existing account's shell.json names
# it itself, wherever the old id stands: the bar layout (its own entry, or inside a Pocket's
# members), plugins, disabledPlugins. The shell watches the file and mounts the renamed plugin
# at once. Its state (~/.local/state/kaizian/localsend-*) never carried the id, so it stays.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
old_id=io.github.nobledoodle.localsend
new_id=kaizian.localsend

shell_json=$config_home/kaizian/shell.json
if [[ -f $shell_json && ! -L $shell_json ]]; then
  python3 - "$shell_json" "$old_id" "$new_id" <<'PY'
import json, os, sys, tempfile
path, old, new = sys.argv[1:4]
try:
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
except (OSError, ValueError):
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)

def rename(node):
    # Every string equal to the old id, wherever it stands: an entry's "id", a Pocket's
    # members, disabledPlugins, cloneSourceRestores, the bar's centerAnchor.
    if isinstance(node, dict):
        return {k: rename(v) for k, v in node.items()}
    if isinstance(node, list):
        return [rename(v) for v in node]
    return new if node == old else node

renamed = rename(d)
if renamed == d:
    sys.exit(0)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".shell.json.")
with os.fdopen(fd, "w", encoding="utf-8") as f:
    json.dump(renamed, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, path)
PY
fi

# A plain copy of the plugin under its old id in the account's own plugin folder is the
# shipped plugin as Kaizian installed it before (a copy of a packaged plugin in the home;
# chroot/defaults.sh removes those too). Left there it would run a second receiver on
# LocalSend's port beside the renamed one, so it goes. A symlink, a development checkout,
# stays and is named.
old_copy=$config_home/kaizian/plugins/$old_id
if [[ -L $old_copy ]]; then
  echo "  $old_copy is a link and is left alone: the plugin is now $new_id, so rename or remove it"
elif [[ -d $old_copy ]]; then
  rm -rf -- "$old_copy"
fi
