#!/bin/bash
# Devin CLI (upstream package: devin-cli) for the desktop user: the current release from Cognition's
# manifest, checked against the SHA-256 the manifest gives. Into ~/.local, like other agents.
set -euo pipefail
[[ ${1:-} == install ]] || { echo "usage: $0 install" >&2; exit 2; }
read -r url sum < <(curl -fsSL --retry 3 https://static.devin.ai/cli/current/manifest.json |
    python3 -c 'import json,sys; p=json.load(sys.stdin)["platforms"]["x86_64-unknown-linux"]; print(p["url"], p["sha256"])')
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/devin.tar.gz" "$url"
echo "$sum  $tmp/devin.tar.gz" | sha256sum -c --quiet -
dir=${XDG_DATA_HOME:-$HOME/.local/share}/kaizian/agents/devin
rm -rf "$dir"; mkdir -p "$dir" "$HOME/.local/bin"
tar -xzf "$tmp/devin.tar.gz" -C "$dir"
bin=$(find "$dir" -type f -name devin | head -1)
[[ -n $bin ]] || { echo "no devin in the release" >&2; exit 1; }
chmod 0755 "$bin"; ln -sfn "$bin" "$HOME/.local/bin/devin"
