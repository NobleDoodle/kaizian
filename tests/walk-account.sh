#!/usr/bin/env bash
# The walks' snapshot and restore of the account (tests/walk/account.sh), in a scratch home: after
# a file changed, a file and a folder added, a file removed, a unit masked and the default apps
# changed, the restore leaves the home exactly as the snapshot found it.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
scratch=$(mktemp -d -t kz-walk-account.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
test_home "$scratch"
fail=0; pass=0
is() { if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else echo "FAIL  $1: got [$3], want [$2]"; fail=$((fail + 1)); fi; }
# shellcheck source=walk/account.sh
source "$REPO/tests/walk/account.sh"
systemctl() { :; }   # no user manager here

mkdir -p "$HOME/.config/kaizian" "$HOME/.config/hypr" "$HOME/.config/systemd/user" "$HOME/.local/state/kaizian/workspace-layouts"
echo '{"bar":1}' >"$HOME/.config/kaizian/shell.json"
echo 'kaizian_titlebars = { style = "circles" }' >"$HOME/.config/hypr/kaizian-settings.lua"
echo 'one' >"$HOME/.local/state/kaizian/workspace-layouts/1.lua"
printf '[Default Applications]\ntext/plain=plain.desktop\n' >"$HOME/.config/mimeapps.list"
before=$(cd "$HOME" && find . -path ./.cache -prune -o -print0 | sort -z | xargs -0 ls -ld --time-style=+ 2>/dev/null | awk '{$6=""; print}' | md5sum)

account_snapshot "$scratch/snap"
echo '{"bar":2}' >"$HOME/.config/kaizian/shell.json"                    # changed
echo menu >"$HOME/.config/kaizian/super-key"                            # added
mkdir -p "$HOME/.config/foot" && echo 'font=x' >"$HOME/.config/foot/foot.ini"   # a whole folder added
rm "$HOME/.local/state/kaizian/workspace-layouts/1.lua"                 # removed
ln -s /dev/null "$HOME/.config/systemd/user/voxtype.service"            # a unit masked
echo 'text/plain=other.desktop' >>"$HOME/.config/mimeapps.list"         # default apps changed
account_restore "$scratch/snap" "$scratch/restore.log"

after=$(cd "$HOME" && find . -path ./.cache -prune -o -print0 | sort -z | xargs -0 ls -ld --time-style=+ 2>/dev/null | awk '{$6=""; print}' | md5sum)
is "the home lists the same files after the restore" "$before" "$after"
is "a changed file is back" '{"bar":1}' "$(cat "$HOME/.config/kaizian/shell.json")"
is "a removed file is back" one "$(cat "$HOME/.local/state/kaizian/workspace-layouts/1.lua" 2>/dev/null)"
is "an added file is gone" no "$([[ -e $HOME/.config/kaizian/super-key ]] && echo yes || echo no)"
is "an added folder is gone" no "$([[ -e $HOME/.config/foot ]] && echo yes || echo no)"
is "a masked unit is unmasked" no "$([[ -L $HOME/.config/systemd/user/voxtype.service ]] && echo yes || echo no)"
is "the default apps are back" plain.desktop "$(sed -n 's/^text\/plain=//p' "$HOME/.config/mimeapps.list")"

echo "walk-account: $pass passed, $fail failed"
((fail == 0))
