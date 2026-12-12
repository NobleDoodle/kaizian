#!/bin/bash
# Grok CLI (upstream package: grok-cli) for the desktop user: the stable release xAI names at
# x.ai/cli/stable. xAI publishes no checksum for it, so it is fetched over HTTPS from xAI's
# own bucket only, as its own installer does. Into ~/.local.
set -euo pipefail
[[ ${1:-} == install ]] || { echo "usage: $0 install" >&2; exit 2; }
ver=$(curl -fsSL --retry 3 https://x.ai/cli/stable | tr -d '[:space:]')
[[ $ver =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "unexpected Grok version '$ver'" >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 --proto '=https' -o "$tmp/grok" \
    "https://storage.googleapis.com/grok-build-public-artifacts/cli/grok-$ver-linux-x86_64"
[[ $(head -c4 "$tmp/grok" | od -An -c | tr -d ' ') == 177ELF ]] || { echo "the Grok download is not a program" >&2; exit 1; }
dir=${XDG_DATA_HOME:-$HOME/.local/share}/kaizian/agents/grok
mkdir -p "$dir" "$HOME/.local/bin"
install -m 0755 "$tmp/grok" "$dir/grok"
ln -sfn "$dir/grok" "$HOME/.local/bin/grok"
