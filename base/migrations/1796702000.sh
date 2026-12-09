echo "Move file manager keys off Theme Sync and retire Folio defaults"

config_home=${XDG_CONFIG_HOME:-$HOME/.config}
data_home=${XDG_DATA_HOME:-$HOME/.local/share}

bindings="$config_home/hypr/bindings.lua"
if [[ -f $bindings ]]; then
  python3 - "$bindings" <<'PY'
import os
import sys
import tempfile

path = os.path.realpath(sys.argv[1])
if not os.path.isfile(path):
    sys.exit(0)

text = open(path, encoding="utf-8").read()
begin = "-- >>> filemanager-switch >>>"
end = "-- <<< filemanager-switch <<<"
if begin not in text:
    sys.exit(0)

out = []
in_block = False
block = []
changed = False
for line in text.splitlines(keepends=True):
    stripped = line.rstrip("\r\n")
    if not in_block and stripped == begin:
        in_block = True
        block = [line]
        continue
    if in_block:
        block.append(line)
        if stripped == end:
            in_block = False
            if any("hyprchroma file-manager" in b for b in block):
                changed = True
            else:
                out.extend(block)
            block = []
        continue
    out.append(line)

if in_block:
    out.extend(block)

if not changed:
    sys.exit(0)

joined = "".join(out).rstrip("\r\n")
if joined:
    joined += "\n"

d = os.path.dirname(path)
fd, tmp = tempfile.mkstemp(prefix=".bindings.", dir=d)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(joined)
    os.chmod(tmp, os.stat(path).st_mode & 0o777)
    os.replace(tmp, path)
except Exception:
    if os.path.exists(tmp):
        os.unlink(tmp)
    raise
PY
fi

portals="$config_home/xdg-desktop-portal/hyprland-portals.conf"
if [[ -f $portals ]] && grep -q '^org\.freedesktop\.impl\.portal\.FileChooser=folio;gtk$' "$portals"; then
  python3 - "$portals" <<'PY'
import os
import sys
import tempfile

path = os.path.realpath(sys.argv[1])
text = open(path, encoding="utf-8").read()
new_text = "\n".join(
    "org.freedesktop.impl.portal.FileChooser=gtk"
    if line == "org.freedesktop.impl.portal.FileChooser=folio;gtk"
    else line
    for line in text.splitlines()
) + ("\n" if text.endswith("\n") else "")

d = os.path.dirname(path)
fd, tmp = tempfile.mkstemp(prefix=".portals.", dir=d)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(new_text)
    os.chmod(tmp, os.stat(path).st_mode & 0o777)
    os.replace(tmp, path)
except Exception:
    if os.path.exists(tmp):
        os.unlink(tmp)
    raise
PY
fi

mime_default=$(xdg-mime query default inode/directory 2>/dev/null || true)
dbus_override="$data_home/dbus-1/services/org.freedesktop.FileManager1.service"
folio_dbus=false
if [[ -f $dbus_override ]] && grep -qE '^Exec=/usr/bin/folio([[:space:]]|$)' "$dbus_override" 2>/dev/null; then
  folio_dbus=true
fi

if [[ $mime_default == "folio.desktop" ]] || { $folio_dbus && [[ -z $mime_default || $mime_default == "org.gnome.Nautilus.desktop" ]]; }; then
  default_files_cmd=$(command -v omarchy-default-files 2>/dev/null || echo "${OMARCHY_PATH:-/usr/share/omarchy}/bin/omarchy-default-files")
  if [[ -x $default_files_cmd ]] && command -v nautilus >/dev/null 2>&1; then
    "$default_files_cmd" nautilus >/dev/null 2>&1 || true
  fi
fi
