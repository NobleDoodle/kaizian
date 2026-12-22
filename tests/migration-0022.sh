#!/usr/bin/env bash
# Migration 0022 in a scratch home, run as kaizian-migrate runs it (bash -euo pipefail): Pocket,
# Theme Sync and the runner move to their Kaizian names, and a second run changes nothing.
set -uo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
migration=$repo/base/migrations/0022.sh
scratch=$(mktemp -d -t kz-plugins-a.XXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
pass=0 fail=0
is() { if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'not ok - %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"; fi; }
# A fresh home under the scratch folder, one per case.
new_home() { home=$(mktemp -d "$scratch/home.XXXXXX"); }
run() { env -i PATH=/usr/bin:/bin HOME="$home" bash -euo pipefail "$migration" >/dev/null 2>"$scratch/err" || { cat "$scratch/err"; return 1; }; }

new_home
mkdir -p "$home/.config/kaizian/layouts" "$home/dotfiles"
cat >"$home/dotfiles/shell.json" <<'JSON'
{"bar":{"layout":{"right":[{"id":"kaizian.tray"},{"id":"jrmmhm.pocket","members":["kaizian.tray"],"pinned":"eDP-1"},"jrmmhm.pocket"]}},
 "plugins":[{"id":"org.kaizian.chroma"},{"id":"org.kaizian.runner"}],"disabledPlugins":["kaizian.lock"],
 "note":"jrmmhm.pocket is the drawer"}
JSON
chmod 600 "$home/dotfiles/shell.json"
ln -s ../../dotfiles/shell.json "$home/.config/kaizian/shell.json"
echo '{"version":1,"bar":{"layout":{"right":[{"id":"jrmmhm.pocket","members":[]}]}}}' >"$home/.config/kaizian/layouts/work.json"

run; is "the migration succeeds" 0 $?
sj=$home/dotfiles/shell.json
is "shell.json stays a link to the dotfile" yes "$([[ -L $home/.config/kaizian/shell.json ]] && echo yes)"
is "its mode is kept" 600 "$(stat -c %a "$sj")"
is "Pocket's entries, bare and object" '[{"id":"kaizian.tray"},{"id":"org.kaizian.pocket","members":["kaizian.tray"],"pinned":"eDP-1"},"org.kaizian.pocket"]' "$(jq -c '.bar.layout.right' "$sj")"
is "text that only mentions the id stays" "jrmmhm.pocket is the drawer" "$(jq -r '.note' "$sj")"
is "a saved layout's Pocket" org.kaizian.pocket "$(jq -r '.bar.layout.right[0].id' "$home/.config/kaizian/layouts/work.json")"

before=$(md5sum "$sj" "$home/.config/kaizian/layouts/work.json")
run; is "a second run succeeds" 0 $?
is "a second run changes nothing" "$before" "$(md5sum "$sj" "$home/.config/kaizian/layouts/work.json")"

new_home
run; is "an account with no Kaizian config is left alone" 0 $?

echo "migration-0022: $pass passed, $fail failed"
((fail == 0))
