echo "Kaizian's default key bindings come from Kaizian, not your bindings.lua"
# The image wrote Kaizian's own bindings (Claude on Super+Shift+A, Super+W free, the dictation
# chord, Super+[ and ]) into a marked block in ~/.config/hypr/bindings.lua. They are Kaizian's
# defaults now, so the block goes; kept, it would bind the dictation chord twice, and each tap
# would start and stop dictation at once. A block you changed is kept beside the file, in
# bindings.lua.kaizian-defaults.bak, to copy back what you want. Nothing else in the file
# changes; a file linked into a dotfiles folder is changed where the link points.
file=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/bindings.lua
[[ -f $file ]] || exit 0
grep -qxF -- "-- >>> Kaizian's default bindings >>>" "$file" || exit 0

python3 -I - "$file" <<'PY'
import hashlib, os, sys
path = os.path.realpath(sys.argv[1])
begin, end = "-- >>> Kaizian's default bindings >>>\n", "-- <<< Kaizian's default bindings <<<\n"
# The block exactly as the image wrote it.
shipped = "1433741eae43219a3a246db3b7a867d7850037f67e50d9a8485ffbf20a36e1fc"
lines = open(path, encoding="utf-8").read().splitlines(keepends=True)
lines = [l if l.endswith("\n") else l + "\n" for l in lines]
if begin not in lines or end not in lines[lines.index(begin):]:
    sys.exit(0)  # an unfinished block is not taken apart
first = lines.index(begin)
last = lines.index(end, first)
block = "".join(lines[first:last + 1])
rest = lines[:first] + lines[last + 1:]
# The blank lines the block stood between become one.
while first > 0 and first <= len(rest) and rest[first - 1].strip() == "" and \
        (first == len(rest) or rest[first].strip() == ""):
    del rest[first - 1]
    first -= 1
if hashlib.sha256(block.encode()).hexdigest() != shipped:
    with open(sys.argv[1] + ".kaizian-defaults.bak", "w", encoding="utf-8") as f:
        f.write(block)
    print("Your changed copy of the block is in " + sys.argv[1] + ".kaizian-defaults.bak")
tmp = path + ".kaizian-migrate"
with open(tmp, "w", encoding="utf-8") as f:
    f.write("".join(rest))
os.chmod(tmp, os.stat(path).st_mode & 0o7777)
os.replace(tmp, path)
PY

hyprctl reload >/dev/null 2>&1 || true
exit 0
