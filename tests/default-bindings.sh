#!/usr/bin/env bash
# Kaizian's default key bindings, as a new account loads them: the user's hyprland.lua template
# (base/config/hypr) with Kaizian's defaults (base/default/hypr), run outside Hyprland with `hl`
# stubbed. Checks that the defaults hold Kaizian's bindings and the user's template none (so a
# reset or `kaizian refresh config` keeps them), and that every key the web guide lists is bound
# as it says. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LUA=$(command -v lua5.4 lua lua5.5 | head -n1)
[[ -n $LUA ]] || { echo "skip  default-bindings (no lua)"; exit 0; }
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-defaults.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"

# bindings <dictation: yes|no>: the binds left once the whole config has loaded, one per line,
# "<KEYS>\t<description>\t<command or Lua>", keys upper-cased with single spaces around "+".
bindings() {
    local home=$work/home-$1 stubs=$work/stubs-$1
    rm -rf "$home" "$stubs"
    mkdir -p "$home/.config/hypr" "$home/.config/kaizian/defaults" "$home/.local/state" "$stubs"
    cp "$REPO"/base/config/hypr/*.lua "$home/.config/hypr/"
    if [[ $1 == yes ]]; then
        echo voxtype >"$home/.config/kaizian/defaults/dictation"
        printf '#!/bin/sh\nexit 0\n' >"$stubs/voxtype" && chmod +x "$stubs/voxtype"
    fi
    HOME=$home XDG_CONFIG_HOME=$home/.config XDG_STATE_HOME=$home/.local/state \
        KAIZIAN_PATH=$REPO/base KAIZIAN_REGION_FILE=$work/no-region PATH=$stubs \
        HYPRLAND_INSTANCE_SIGNATURE='' "$LUA" -E - <<'LUA'
local function norm(keys)
  local parts = {}
  for part in tostring(keys):gmatch("[^+]+") do
    parts[#parts + 1] = part:gsub("^%s+", ""):gsub("%s+$", "")
  end
  -- Hyprland reads key names in any case: compare them upper-cased.
  for i = 1, #parts do parts[i] = parts[i]:upper() end
  return table.concat(parts, " + ")
end
local function literal(v)
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end
local function dsp(path)
  return setmetatable({ path = path }, {
    __index = function(self, key) return dsp(self.path .. "." .. key) end,
    __call = function(self, arg)
      if self.path == "hl.dsp.exec_cmd" then return { cmd = arg } end
      local text = self.path
      if type(arg) == "table" then
        local keys = {}
        for k in pairs(arg) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do text = text .. " " .. k .. "=" .. literal(arg[k]) end
      elseif arg ~= nil then text = text .. " " .. literal(arg) end
      return { cmd = text }
    end,
  })
end
local noop
noop = setmetatable({}, {
  __index = function(_, key) if type(key) == "number" and key > 1 then return nil end return noop end,
  __call = function() return noop end, __len = function() return 0 end,
  __concat = function(a, b) return rawequal(a, noop) and tostring(b) or tostring(a) end,
  __tostring = function() return "" end,
  __lt = function() return false end, __le = function() return false end,
  __unm = function() return 0 end, __add = function() return 0 end, __sub = function() return 0 end,
  __mul = function() return 0 end, __div = function() return 0 end, __mod = function() return 0 end,
  __idiv = function() return 0 end, __pow = function() return 0 end,
})
local raw_ipairs = ipairs
function ipairs(t) if rawequal(t, noop) then return function() end, t, 0 end return raw_ipairs(t) end

local order, listed, binds = {}, {}, {}
hl = setmetatable({
  dsp = dsp("hl.dsp"),
  bind = function(keys, dispatcher, opts)
    local key = norm(keys)
    opts = opts or {}
    local cmd = ""
    if type(dispatcher) == "table" then cmd = dispatcher.cmd or ""
    elseif type(dispatcher) == "function" then cmd = (o.bind_commands or {})[dispatcher] or (o.bind_expressions or {})[dispatcher] or "<lua>"
    elseif dispatcher ~= nil then cmd = tostring(dispatcher) end
    if not listed[key] then order[#order + 1] = key; listed[key] = true end
    binds[key] = binds[key] or {}
    table.insert(binds[key], { description = opts.description or "", cmd = cmd })
    return noop
  end,
  unbind = function(keys) binds[norm(keys)] = nil end,
  get_config = function() return nil end,
}, { __index = function() return noop end })

dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")
for _, key in ipairs(order) do
  for _, b in ipairs(binds[key] or {}) do
    print(key .. "\t" .. b.description .. "\t" .. b.cmd)
  end
end
LUA
}
# bound <list> <keys>: each bind of those keys, "<description>\t<command>", one per line.
bound() { awk -F'\t' -v k="$2" '$1 == k { print $2 "\t" $3 }' <<<"$1"; }
described() { bound "$1" "$2" | cut -f1 | grep -v '^$' | paste -sd'|'; }

with=$(bindings yes)
without=$(bindings no)
is "the whole config loads (dozens of binds)" yes "$( (( $(wc -l <<<"$without") > 100 )) && echo yes || echo no)"

# The defaults themselves.
is "Super+Q closes the window" "Close window" "$(described "$without" "SUPER + Q")"
is "Super+W is not bound (Super+Q closes)" "" "$(bound "$without" "SUPER + W")"
# What Settings tells a user about closing windows names the key that does it.
is "Settings names Super + Q as the close key, never Super + W" "" \
    "$(grep -rnE 'Super ?\+ ?W\b' "$REPO/apps/settings" --include=*.qml | grep -iE 'clos' || true)"
is "Super+[ moves the window to the previous workspace" "Move window to previous workspace" \
    "$(described "$without" "SUPER + BRACKETLEFT")"
is "Super+] moves the window to the next workspace" "Move window to next workspace" \
    "$(described "$without" "SUPER + BRACKETRIGHT")"
is "Super+Shift+A opens Claude in a new web-app window" \
    "Claude	kaizian-launch-webapp 'https://claude.ai/new'" "$(bound "$without" "SUPER + SHIFT + A")"

# A launch that focuses an open window instead hands the command over as words after "--", for
# bash to run, not as one string of shell code.
is "launch or focus: the -- form" "Obsidian	kaizian-launch-or-focus '^obsidian\$' -- uwsm-app -- bash -c 'obsidian'" \
    "$(bound "$without" "SUPER + SHIFT + O")"

# Dictation: a Super+Ctrl or right Ctrl+Alt tap, Super+Ctrl+X, and F9 held; Alt+Space and Right
# Alt stay the apps'.
is "dictation: Alt+Space is not bound" "" "$(bound "$with" "ALT + SPACE")"
is "dictation: Right Alt is not bound" "" "$(bound "$with" "ALT + ALT_R")"
is "dictation: AltGr is not bound" "" "$(bound "$with" "ISO_LEVEL3_SHIFT")"
is "dictation: Super+Ctrl, released, toggles it" "Dictation (Super+Ctrl / right Ctrl+Alt)	kaizian-dictation toggle" \
    "$(bound "$with" "SUPER + CTRL + CONTROL_L")"
is "dictation: either key let go first, on either side" "kaizian-dictation toggle|kaizian-dictation toggle|kaizian-dictation toggle" \
    "$(bound "$with" "SUPER + CTRL + SUPER_L" | cut -f2)|$(bound "$with" "CTRL + ALT + CONTROL_R" | cut -f2)|$(bound "$with" "CTRL + ALT + ALT_R" | cut -f2)"
is "dictation: Super+Ctrl+X toggles it" "Toggle dictation" "$(described "$with" "SUPER + CTRL + X")"
is "dictation: F9 held talks" "Start dictation (push-to-talk)|Stop dictation (push-to-talk)" "$(described "$with" "F9")"
is "no dictation: Super+Ctrl+X is the Agents panel" "Agents" "$(described "$without" "SUPER + CTRL + X")"
is "no dictation: no chord and no F9" "" "$(bound "$without" "SUPER + CTRL + CONTROL_L")$(bound "$without" "F9")"

# The template a new account gets, which a reset restores, binds nothing: Kaizian's bindings are
# all in the defaults. One template: the image adds no copy of its own.
is "the user's bindings.lua template binds nothing" "" \
    "$(grep -nE '^[[:space:]]*(hl\.(bind|unbind)|o\.(bind|rebind|bind_hold))\(' "$REPO/base/config/hypr/bindings.lua")"
is "the image installs no other bindings.lua" "" \
    "$(grep -n 'hypr/bindings.lua' "$REPO/chroot/defaults.sh"; ls "$REPO/files/defaults/hypr/bindings.lua" 2>/dev/null)"

# The web guide's keyboard section: each key it lists is bound (with dictation installed, as a
# new install has it). Rows that name ranges, arrows, a drag or a held modifier are skipped.
guide_keys() {
    python3 -I - "$REPO/docs/guide/index.html" <<'PY'
import html, re, sys
names = {"super": "SUPER", "shift": "SHIFT", "ctrl": "CTRL", "alt": "ALT", "tab": "TAB",
         "print": "PRINT", "enter": "RETURN", "return": "RETURN", "space": "SPACE",
         ",": "COMMA", "[": "BRACKETLEFT", "]": "BRACKETRIGHT", "/": "SLASH", "esc": "ESCAPE",
         "`": "CODE:49",
         "\u2190": "LEFT", "\u2192": "RIGHT", "\u2191": "UP", "\u2193": "DOWN"}
mods = ("SUPER", "SHIFT", "CTRL", "ALT")
text = open(sys.argv[1], encoding="utf-8").read()
# The keybindings section only: other sections list keys that work inside one window
# (Settings' own), which are not desktop bindings.
start = text.index('<section id="keys"')
text = text[start:text.index("<section", start + 1)]
for dt in re.findall(r"<dt>(.*?)</dt>", text, re.S):
    plain = html.unescape(dt)
    if re.search(r"<span>(?!hold)|\u2013|drag|Arrows", plain):
        continue
    plain = re.sub(r"<span>.*?</span>", "", plain)
    # "A / B / C" after a shared prefix: one row per alternative.
    groups, current = [], []
    for token in re.findall(r"<kbd>(.*?)</kbd>|(?<=\s)(/)(?=\s)", plain):
        kbd, slash = token
        if slash:
            groups.append(current); current = []
        else:
            current.append(kbd)
    groups.append(current)
    prefix = groups[0][:-1]
    for group in [groups[0]] + [prefix + g for g in groups[1:]]:
        keys = [names.get(k.lower(), k.upper()) for k in group]
        if sum(k not in mods for k in keys) != 1:
            continue  # several keys at once (the arrows): not one bind
        keys = [k for k in mods if k in keys] + [k for k in keys if k not in mods]
        print(" + ".join(keys) + "\t" + html.unescape(re.sub(r"<.*?>", "", dt)).strip())
PY
}
missing=""
while IFS=$'\t' read -r keys row; do
    [[ -n $keys ]] || continue
    [[ -n $(bound "$with" "$keys") ]] || missing+="$keys ($row); "
done < <(guide_keys)
is "every key the guide lists is bound" "" "$missing"
is "the guide's dictation chord is the default's" "yes" \
    "$(grep -q 'press and release</span></dt><dd>Dictate' "$REPO/docs/guide/index.html" && [[ -n $(bound "$with" "SUPER + CTRL + CONTROL_L") ]] && echo yes)"

echo "default-bindings: $failures failure(s)"
(( failures == 0 ))
