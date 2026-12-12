#!/bin/bash
# Muse (upstream package: muse-code) for the desktop user: the stable channel's release from Meta's
# manifest, checked against the SHA-256 the manifest gives. Into ~/.local.
set -euo pipefail
[[ ${1:-} == install ]] || { echo "usage: $0 install" >&2; exit 2; }
manifest=$(curl -fsSL --retry 3 https://api.meta.ai/muse-code/channels/muse-stable |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["manifest_url"])')
read -r url sum < <(curl -fsSL --retry 3 "$manifest" |
    python3 -c 'import json,sys; a=json.load(sys.stdin)["artifacts"]["x86_linux"]; print(a["url"], a["checksum"])')
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/muse" "$url"
echo "$sum  $tmp/muse" | sha256sum -c --quiet -
dir=${XDG_DATA_HOME:-$HOME/.local/share}/kaizian/agents/muse
mkdir -p "$dir" "$HOME/.local/bin"
install -m 0755 "$tmp/muse" "$dir/muse"
ln -sfn "$dir/muse" "$HOME/.local/bin/muse"
