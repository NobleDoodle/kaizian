#!/usr/bin/env bash
# kaizian-tui-install, kaizian-tui-remove and kaizian-tui-remove-all in a scratch HOME: a launcher
# and its icon go in, and the remove commands take out exactly the launchers kaizian-tui-install
# made, with whatever icon it copied, and nothing else. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %s\n      got:      %s\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-cmd-agents.XXXXXX); trap 'rm -rf "$work"' EXIT
stubs=$work/bin
mkdir -p "$stubs"
for s in kaizian-notification-send gtk-update-icon-cache update-desktop-database kaizian-i18n; do
  printf '#!/bin/sh\nexit 0\n' >"$stubs/$s"
done
chmod +x "$stubs"/*
export LC_ALL=C.UTF-8 HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run PATH=$stubs:$REPO/base/bin:/usr/bin:/bin KAIZIAN_PATH=$REPO/base
apps=$HOME/.local/share/applications
mkdir -p "$apps" "$HOME/src" "$XDG_RUNTIME_DIR"
printf '<svg/>' >"$HOME/src/logo.svg"
printf 'PNG' >"$HOME/src/logo.png"
state() { (cd "$HOME/.local/share" && find applications icons -type f 2>/dev/null | LC_ALL=C sort | tr '\n' ' '); }

kaizian-tui-install "Lazy Docker" "lazydocker" float "$HOME/src/logo.svg"
kaizian-tui-install "+++" "btop" tile "$HOME/src/logo.png"
kaizian-tui-install "Disk" "dust" tile utilities-terminal
hash=tui-$(printf '%s' "+++" | sha256sum | cut -c1-12)
is "install writes launchers and copies icons" \
  "applications/+++.desktop applications/Disk.desktop applications/Lazy Docker.desktop icons/hicolor/256x256/apps/lazy-docker.svg icons/hicolor/256x256/apps/$hash.png " "$(state)"
is "the launcher runs the command in a TUI window" "Exec=xdg-terminal-exec --app-id=TUI.float -e lazydocker" "$(grep '^Exec=' "$apps/Lazy Docker.desktop")"
kaizian-tui-install "Two Lines" $'top\nExec=evil' tile utilities-terminal
is "a newline in the command stays inside one Exec value" 'Exec=xdg-terminal-exec --app-id=TUI.tile -e top\nExec=evil' "$(grep '^Exec=' "$apps/Two Lines.desktop")"
rm "$apps/Two Lines.desktop"
is "a bundled icon is named, not copied" "Icon=utilities-terminal" "$(grep '^Icon=' "$apps/Disk.desktop")"

# Launchers that are not kaizian-tui-install's: a web app, and a terminal launcher made by hand.
printf '[Desktop Entry]\nName=Mail\nExec=kaizian-launch-webapp https://mail.example\n' >"$apps/Mail.desktop"
printf '[Desktop Entry]\nName=Own\nExec=xdg-terminal-exec -e htop\n' >"$apps/Own.desktop"

kaizian-tui-remove "Lazy Docker"
is "remove takes the launcher and its copied icon" \
  "applications/+++.desktop applications/Disk.desktop applications/Mail.desktop applications/Own.desktop icons/hicolor/256x256/apps/$hash.png " "$(state)"

kaizian-tui-install "Lazy Docker" "lazydocker" float "$HOME/src/logo.svg"
kaizian-tui-remove-all >/dev/null
is "remove-all takes every TUI launcher and icon, and nothing else" "applications/Mail.desktop applications/Own.desktop " "$(state)"
is "remove-all with none left" "No TUIs found." "$(kaizian-tui-remove-all | tail -1)"

((failures == 0)) && echo "all passed" || { echo "$failures failed" >&2; exit 1; }
