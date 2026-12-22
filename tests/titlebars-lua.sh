#!/usr/bin/env bash
# The title bars' Lua (files/defaults/hypr/kaizian-titlebars.lua) run outside Hyprland: hl and o
# are stubbed, and every option and button it hands kaizian-hyprbars is recorded. Checks each
# style, both corners, the button switches and the colors Circles takes from a theme's
# colors.toml, for more than one theme, without switching any theme. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LUA=$(command -v lua lua5.4 lua5.5 | head -n1)
[[ -n $LUA ]] || { echo "skip  titlebars-lua (no lua)"; exit 0; }
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$work"

# run <theme dir> <can minimize: true|false> <options as a Lua table>: one line per option set
# ("opt key value") and per button ("button icon bg fg size icon_maximized action", "-" for no
# icon_maximized), in the order given.
run() {
    # A home of its own each time: with a reused one, ln would put the link inside the last theme.
    local home
    home=$(mktemp -d "$work/home.XXXXXX")
    mkdir -p "$home/.local/state/kaizian/current"
    ln -sfnT "$1" "$home/.local/state/kaizian/current/theme"
    HOME=$home "$LUA" -E - "$REPO/files/defaults/hypr/kaizian-titlebars.lua" "$2" "$3" <<'LUA'
local file, can_minimize, options = arg[1], arg[2] == "true", arg[3]
kaizian_titlebars = load("return " .. options)()
local real_open = io.open
io.open = function(path, mode)
  if path:match("hyprbars%.so$") then return { close = function() end } end
  return real_open(path, mode)
end
local config = { ["decoration.blur.enabled"] = true, ["decoration.inactive_opacity"] = 0.9, ["plugin.hyprbars.on_drag_end"] = "" }
local out = {}
hl = {
  get_config = function(key) return config[key] end,
  plugin = {
    load = function()
      hl.plugin.hyprbars = { add_button = function(b)
        out[#out + 1] = string.format("button %s %s %s %d %s %s", b.icon, b.bg_color, b.fg_color, b.size, b.icon_maximized or "-", b.action)
      end }
    end,
  },
  config = function(t)
    local keys = {}
    for k in pairs(t.plugin.hyprbars) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
      local v = t.plugin.hyprbars[k]
      if type(v) ~= "table" then out[#out + 1] = "opt " .. k .. " " .. tostring(v) end
    end
  end,
  window_rule = function() end,
}
o = { shell_succeeds = function() return can_minimize end }
dofile(file)
print(table.concat(out, "\n"))
LUA
}
opt() { awk -v k="$1" '$1 == "opt" && $2 == k { print $3 }' <<<"$2"; }
buttons() { # each button's kind, from its action
    awk '$1 == "button" { print /toggle-maximize/ ? "maximize" : /kaizian-window minimize/ ? "minimize" : /window-tile/ ? "tile" : /window.close/ ? "close" : "?" }' <<<"$1" | paste -sd' '
}
# Each button's icon and its icon while maximized, "kind:icon/maximized".
icons() { awk '$1 == "button" { k = /toggle-maximize/ ? "maximize" : /kaizian-window minimize/ ? "minimize" : /window-tile/ ? "tile" : /window.close/ ? "close" : "?"; print k ":" $2 "/" $6 }' <<<"$1" | paste -sd' '; }
fills() { awk '$1 == "button" { print $3 }' <<<"$1" | paste -sd' '; }
field() { awk -v n="$1" '$1 == "button" { print $n }' <<<"$2" | sort -u | paste -sd' '; }

kaizian=$REPO/themes/kaizian joyful=$REPO/themes/joyful

out=$(run "$kaizian" true '{}')
is "Kaizian, by default: close, maximize, minimize from the right" "close maximize minimize" "$(buttons "$out")"
is "Kaizian: the corner, no symbols on hover, no inactive color, the title centered" "right false rgba(00000000) center" \
    "$(opt bar_buttons_alignment "$out") $(opt icon_on_hover "$out") $(opt inactive_button_color "$out") $(opt bar_text_align "$out")"
is "Kaizian: buttons as tall as the bar, unfilled, in the title's color" "30 rgba(00000000) rgb(d9cee8)" \
    "$(field 5 "$out") $(field 3 "$out") $(field 4 "$out")"

is "Kaizian: maximize shows window-restore while the window is maximized, the others nothing else" "close:󰖭/- maximize:󰖯/󰖲 minimize:󰖰/-" "$(icons "$out")"

out=$(run "$kaizian" true '{ buttons = "left", style = "circles" }')
is "Circles: plus, and two rounded squares while maximized" "close:󰅖/- minimize:󰍴/- maximize:󰐕/󰄷" "$(icons "$out")"
is "Circles at the left: close, minimize, maximize from the corner, as on macOS" "close minimize maximize" "$(buttons "$out")"
is "Circles, by default in the theme's tones: Kaizian's purples (close, minimize, maximize)" "rgb(d67bec) rgb(9d7bec) rgb(7b92ec)" "$(fills "$out")"
out=$(run "$kaizian" true '{ buttons = "left", style = "circles", circles = "classic" }')
is "Circles in red, yellow and green: the theme's own" "rgb(ff5c7a) rgb(ffd479) rgb(7ee0a0)" "$(fills "$out")"
is "Circles: small, symbols on hover, gray when unfocused" "14 left true rgba(d9cee840)" \
    "$(field 5 "$out") $(opt bar_buttons_alignment "$out") $(opt icon_on_hover "$out") $(opt inactive_button_color "$out")"
is "Circles: a dark symbol on these light circles" "rgba(000000a0)" "$(field 4 "$out")"

out=$(run "$joyful" true '{ buttons = "left", style = "circles", circles = "classic", tile = true }')
is "Circles in a second theme (joyful): its own red, yellow, green, and blue for tile" "rgb(cb626b) rgb(e2b85f) rgb(8fc077) rgb(82a5c8)" "$(fills "$out")"
is "the same theme: unfocused gray from its own title color" "rgba(ece3cf40)" "$(opt inactive_button_color "$out")"

out=$(run "$kaizian" true '{ buttons = "left", style = "circles", circles = "theme" }')
is "Circles in the theme's tones, chosen: the same purples" "rgb(d67bec) rgb(9d7bec) rgb(7b92ec)" "$(fills "$out")"
out=$(run "$joyful" true '{ buttons = "left", style = "circles", circles = "theme", tile = true }')
is "and joyful's warm reds, kept light enough for its dark bar" "rgb(c48255) rgb(c4555f) rgb(c45597) rgb(b955c4)" "$(fills "$out")"
mkdir -p "$work/light"
printf 'background = "#fafafa"\nforeground = "#202020"\naccent = "#a8c8ff"\n' >"$work/light/colors.toml"
out=$(run "$work/light" true '{ style = "circles", circles = "theme" }')
is "on a light bar a pale accent's tones are darkened to show (close, maximize, minimize)" "rgb(381aff) rgb(1ae1ff) rgb(1a6eff)" "$(fills "$out")"
out=$(run "$kaizian" true '{ style = "circles", circles = "purple" }')
is "unknown circle colors are the theme's tones (close, maximize, minimize)" "rgb(d67bec) rgb(7b92ec) rgb(9d7bec)" "$(fills "$out")"

mkdir -p "$work/base16"
printf 'background = "#fafafa"\nforeground = "#202020"\ncolor1 = "#202020"\ncolor2 = "#00aa00"\n' >"$work/base16/colors.toml"
out=$(run "$work/base16" true '{ style = "circles", circles = "classic" }')
is "a theme with Base16 slots only: those, then a stock yellow (right: close, maximize, minimize)" "rgb(202020) rgb(00aa00) rgb(e2b04a)" "$(fills "$out")"
is "a light symbol on a dark circle" "rgba(ffffffd0)" "$(awk '$1 == "button" { print $4; exit }' <<<"$out")"

out=$(run "$kaizian" true '{ style = "gnome", title = "left" }')
is "GNOME: round, a faint fill of the title's color, symbols always" "22 rgba(d9cee81f) rgb(d9cee8) false" \
    "$(field 5 "$out") $(field 3 "$out") $(field 4 "$out") $(opt icon_on_hover "$out")"
is "the title at the left" "left" "$(opt bar_text_align "$out")"
is "GNOME: a rounded square, and two while maximized" "maximize:󰄱/󰄷" "$(icons "$out" | grep -o 'maximize:[^ ]*')"

out=$(run "$kaizian" false '{ close = false, tile = true }')
is "close off, tile on, a layout with nowhere to minimize to" "maximize tile" "$(buttons "$out")"
out=$(run "$kaizian" true '{ close = false, minimize = false, maximize = false }')
is "every button off: a bar with the title alone" "" "$(buttons "$out")"
out=$(run "$kaizian" true '{ height = 40, style = "circles" }')
is "Circles grow with the bar, to a point" "18 11" "$(field 5 "$out") $(opt bar_padding "$out")"
out=$(run "$kaizian" true '{ style = "windows" }')
is "an unknown style is Kaizian's" "30" "$(field 5 "$out")"
out=$(run "$kaizian" true '{ show = "never", style = "circles" }')
is "never: no buttons" "" "$(buttons "$out")"

echo
((failures == 0)) && echo "titlebars-lua: all passed" || { echo "titlebars-lua: $failures failed" >&2; exit 1; }
