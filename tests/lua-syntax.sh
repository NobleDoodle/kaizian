#!/usr/bin/env bash
# Every tracked Lua file (the Hyprland config, themes, defaults) compiles: `luac -p` catches a
# syntax error before Hyprland reads the file at sign-in. Prefers luac5.4, the version Debian 13's
# Hyprland links; any luac otherwise.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

luac=$(command -v luac5.4 || command -v luac) || { echo "lua-syntax: needs luac (Debian: lua5.4)" >&2; exit 1; }
mapfile -t files < <(git ls-files '*.lua')
((${#files[@]})) || { echo "lua-syntax: no Lua files found" >&2; exit 1; }

fails=0
for f in "${files[@]}"; do
    "$luac" -p -- "$f" || fails=$((fails + 1))
done
((fails == 0)) || { echo "lua-syntax: $fails of ${#files[@]} files do not compile" >&2; exit 1; }
echo "ok: ${#files[@]} Lua files compile ($("$luac" -v 2>&1 | cut -d' ' -f1-2))"
