#!/bin/bash
# tests/run.sh: checks Settings' reader (bin/settings-helper) against the Kaizian commands
# and Debian paths it relies on. Everything runs in a scratch HOME with a PATH of
# stand-ins, so nothing on this machine is read, launched or changed.
set -u
APP=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d -t kz-apps.XXXXXX) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T"/{bin,home,run,tmp,pam.d,kaizian/default/kaizian}
chmod 700 "$T/run"
fails=0 count=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
om() {
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" TMPDIR="$T/tmp" XDG_RUNTIME_DIR="$T/run" \
    LANG=C.UTF-8 TZ=UTC USER=tester KAIZIAN_PATH="$T/kaizian" KAIZIAN_SETTINGS_PAM_DIR="$T/pam.d" \
    KAIZIAN_SNAPSHOT_LIST="$T/snapshots" KAIZIAN_SNAPSHOT_BYTES="$T/snapshots-bytes" KAIZIAN_SETTINGS_READ_DRAIN=0.2 bash "$APP/bin/settings-helper" "$@"
}
# Runs bash code with the backend's modules sourced as bin/settings-helper sources them, in the same
# scratch environment: for the functions no subcommand reaches with arguments of its own.
lib_run() {
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" TMPDIR="$T/tmp" XDG_RUNTIME_DIR="$T/run" \
    LANG=C.UTF-8 TZ=UTC USER=tester KAIZIAN_PATH="$T/kaizian" APP="$APP" bash -c '
    set -uo pipefail
    KAIZIAN_SETTINGS_LIB=$APP/lib KAIZIAN_SETTINGS_BIN=$APP/bin/settings-helper
    for module in $(sed -n "s/^for module in \(.*\); do$/\1/p" "$APP/bin/settings-helper"); do
      source "$APP/lib/$module.sh"
    done
    '"$1"
}
is() { # <what> <expected> <actual>
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}
# What the last action handed to a terminal or a browser. It is detached, so wait for it.
launched() {
  local i
  for i in {1..40}; do [[ -s $T/launched ]] && break; sleep 0.05; done
  cat "$T/launched" 2>/dev/null; rm -f "$T/launched"
}

for c in kaizian-launch-floating-terminal-with-presentation xdg-open; do
  stub "$c" "printf '%s' \"\$*\" >'$T/launched'"
done
for c in kaizian kaizian kaizian-shell kaizian-default-browser hyprctl upower nmcli voxtype kaizian-toggle-idle \
         kaizian-cmd-present kaizian-toggle-nightlight ss ufw docker lsblk findmnt sudo curl; do
  stub "$c" 'exit 1'
done
stub fastfetch "echo '[]'"
stub kaizian-version 'echo 0.1.0-alpha'
stub kaizian-channel '[[ ${1:-current} == current ]] && echo test'
stub kaizian-last-update 'echo 1790000000'
stub dpkg-query 'case "$*" in
  *Installed-Size*) printf "ii \t10\tkaizian-hyprbars\t1\nii \t20\tbash\t5\nrc \t5\tgone\t1\n" ;;
  *Status-Abbrev*) printf "ii \nii \nrc \n" ;;
esac'
stub apt-mark 'echo bash'
stub apt-get 'exit 0'
stub apt-cache 'exit 0'
stub apt 'case "$*" in *--upgradable*)
  echo "kaizian-hyprbars/trixie-kaizian-stable 2 amd64 [upgradable from: 1]"
  echo "hyprland/trixie-kaizian-stable 3 amd64 [upgradable from: 2]"
  echo "bash/stable-updates 6 amd64 [upgradable from: 5]" ;;
esac'
stub systemctl '[[ $* == "is-active ssh.service" && -e '"$T"'/ssh-on ]] && echo active || echo inactive'
cat >"$T/kaizian/default/kaizian/kaizian-menu.jsonc" <<'MENU'
{ "setup.security.fingerprint": {"label":"Fingerprint","when":"true","action":"true"},
  "setup.security.fido2": {"label":"Fido2","action":"true"},
  "setup.security.sshd": {"label":"SSHD","action":"true"},
  "remove.security.sshd": {"label":"SSHD","when":"false","action":"true"} }
MENU

echo "== About"
about=$(om about poll)
is "version, channel and package count" '["0.1.0-alpha","test",2]' "$(jq -c '[.version, .channel, .packages]' <<<"$about")"
is "last update from epoch seconds" 1790000000 "$(jq .lastUpdateAt <<<"$about")"
is "last update in words" "Monday, September 21 2026 at 14:13" "$(jq -r .lastUpdate <<<"$about")"
stub kaizian-last-update 'echo 2026-09-21T14:13:20+00:00'
is "last update from ISO 8601" 1790000000 "$(om about poll | jq .lastUpdateAt)"
for ch in stable test dev; do
  om about channel "$ch"; is "channel $ch" "kaizian-channel set $ch" "$(launched)"
done
for ch in rc edge "" "dev; id"; do
  om about channel "$ch" 2>/dev/null
  is "channel '$ch' is refused" "" "$(sleep 0.2; cat "$T/launched" 2>/dev/null)"
done

echo "== The Try Kaizian live session: no channel, snapshot or update from here"
is "installed: About, Storage and Packages say so" "false false false" \
  "$(om about poll | jq .live) $(om disk poll | jq .live) $(om packages poll | jq .live)"
stub kaizian-live-session 'case $1 in
  check) exit 0 ;;
  refuse) echo "No $2 in the live session." >&2; echo "Install Kaizian first." >&2; exit 0 ;;
esac; exit 1'
is "live: About, Storage and Packages say so" "true true true" \
  "$(om about poll | jq .live) $(om disk poll | jq .live) $(om packages poll | jq .live)"
for args in "about channel test:channel" "disk snapshot:snapshots" "packages update:update"; do
  err=$(om ${args%%:*} 2>&1 >/dev/null); code=$?
  is "live: ${args%%:*} refuses in the command's words" "1 kaizian-settings: No ${args##*:} in the live session. " \
    "$code $err $(sleep 0.2; cat "$T/launched" 2>/dev/null; rm -f "$T/launched")"
done
rm -f "$T/bin/kaizian-live-session"
om packages update; is "installed: Update all opens kaizian-update" "kaizian-update" "$(launched)"

echo "== Packages and Overview"
om packages refresh >/dev/null
pk=$(om packages poll)
is "Kaizian's waiting packages" '["hyprland","kaizian-hyprbars"]' "$(jq -c '[.pending[] | select(.kaizian) | .name]' <<<"$pk")"
is "conffiles is counted" number "$(jq -r '.conffiles | type' <<<"$pk")"
is "one last update for both pages" 1790000000 "$(jq .updatedAt <<<"$pk")"
is "Overview's updates" '["0.1.0-alpha","test",3,["hyprland","kaizian-hyprbars"]]' \
  "$(om overview poll | jq -c '.updates | [.version, .channel, .packages, .kaizian]')"
om packages update; is "update runs kaizian-update" "kaizian-update" "$(launched)"
# Overview's Dictation tile: voxtype installed but its daemon stopped (no backend chosen, or
# the service down) is no tile, since `voxtype record toggle` would do nothing; running, it is.
stub kaizian-cmd-present '[[ $1 == voxtype ]]'
stub voxtype 'echo "{\"class\":\"stopped\",\"model\":\"/usr/share/voxtype/models/m.gguf\"}"'
is "a stopped voxtype offers no Dictation tile" 0 "$(om overview poll | jq '[.toggles[] | select(.id == "dictation")] | length')"
stub voxtype 'echo "{\"class\":\"idle\",\"model\":\"/usr/share/voxtype/models/m.gguf\"}"'
is "a running one, off and Ready" '[false,"Ready · /usr/share/voxtype/models/m.gguf"]' "$(om overview poll | jq -c '[.toggles[] | select(.id == "dictation")][0] | [.on, .note]')"
stub kaizian-cmd-present 'exit 1'; stub voxtype 'exit 1'
om disk snapshot; is "snapshot through kaizian-snapshot, in a terminal" "kaizian-snapshot create 'Taken from Settings'" "$(launched)"
# Snapper's own list needs root: Settings reads limine-snapper-sync's list, old or new form.
printf '12\tSnapshot 12 (apt transaction \xc2\xb7 2026-12-08 10:11)\t2026-12-08 10:11:12\tpre\tapt transaction\n1\tSnapshot 1 (Fresh install \xc2\xb7 2026-12-07 09:00)\n' >"$T/snapshots"
is "snapshots from limine-snapper-sync's list" '[["12","pre","2026-12-08 10:11:12","apt transaction"],["1","","2026-12-07 09:00","Fresh install"]]' \
  "$(om disk poll | jq -c '[.snapshots[] | [.number, .kind, .date, .description]]')"
echo 3221225472 >"$T/snapshots-bytes"
is "snapshot size from limine-snapper-sync's count, without root" 3221225472 \
  "$(om disk breakdown | jq -r '.[] | select(.label == "Snapshots") | .bytes')"

echo "== Security"
signin() { om security poll | jq -c '.signIn | [.fingerprint.active, .fido2.active, .sshd.active]'; }
printf '@include common-auth\n' >"$T/pam.d/sudo"
printf '#auth sufficient pam_fprintd.so\nauth required pam_unix.so\n' >"$T/pam.d/common-auth"
is "nothing set up" '[false,false,false]' "$(signin)"
printf 'auth [success=2 default=ignore] pam_fprintd.so max-tries=1\nauth sufficient pam_u2f.so cue\n' >"$T/pam.d/common-auth"
touch "$T/ssh-on"
is "common-auth and ssh.service" '[true,true,true]' "$(signin)"

echo "== Neovim"
nv="$T/home/.config/nvim"
field() { om nvim state | jq -c "[(.path | ltrimstr(\"$nv/\")), .editable, .values.number, .values.tabstop]"; }
is "no config: init.lua, Neovim's defaults" '["init.lua",true,false,8]' "$(field)"
om nvim set number true
is "a change makes init.lua" "vim.opt.number = true" "$(cat "$nv/init.lua")"
is "and is read back" '["init.lua",true,true,8]' "$(field)"
mkdir -p "$nv/lua/config"; echo 'vim.opt.tabstop = 3' >"$nv/lua/config/options.lua"
is "options.lua nothing loads is left alone" '["init.lua",true,true,8]' "$(field)"
echo 'require("config.options")' >"$nv/init.lua"
is "options.lua init.lua loads" '["lua/config/options.lua",true,false,3]' "$(field)"
echo 'require("config.lazy")' >"$nv/init.lua"
echo '{ "LazyVim/LazyVim", import = "lazyvim.plugins" },' >"$nv/lua/config/lazy.lua"
is "LazyVim: its file and its defaults" '["lua/config/options.lua",true,true,3]' "$(field)"
rm -rf "$nv"; mkdir -p "$nv"; echo 'set number' >"$nv/init.vim"
is "init.vim is not editable" false "$(om nvim state | jq .editable)"
om nvim set number true 2>/dev/null
is "and no init.lua is put beside it" init.vim "$(ls "$nv")"

echo "== Plugins"
stub kaizian 'echo "[{\"id\":\"a.one\",\"name\":\"One\",\"enabled\":true},{\"id\":\"b.two\",\"name\":\"Two\"}]"'
p="$T/home/.config/kaizian/plugins"
for pair in "a.one git@github.com:acme/one.git" "b.two https://user:secret@example.com/acme/two.git"; do
  d=$p/${pair%% *}; mkdir -p "$d"
  echo "{\"id\":\"${pair%% *}\",\"version\":\"1.2\",\"author\":\"Acme\"}" >"$d/manifest.json"
  env -i PATH=/usr/bin:/bin HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" git init -q "$d"
  env -i PATH=/usr/bin:/bin HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" git -C "$d" remote add origin "${pair#* }"
done
is "local report, sign-in left out" \
  '[["a.one","1.2","Acme","https://github.com/acme/one"],["b.two","1.2","Acme","https://example.com/acme/two"]]' \
  "$(om plugin poll | jq -c '[.items[] | [.id, .version, .author, .repo]]')"
is "no packaged plugins folder: the user's, without an error" '["a.one","b.two"] ' \
  "$(lib_run plugin_local 2>"$T/err" | jq -c keys) $(cat "$T/err")"
mkdir -p "$T/kaizian/plugins/c.three"; echo '{"id":"c.three","version":"2"}' >"$T/kaizian/plugins/c.three/manifest.json"
mv "$p" "$p.away"
is "no plugins of the user's: the packaged ones, without an error" '[["c.three","2",true]] ' \
  "$(lib_run plugin_local 2>"$T/err" | jq -c '[.[] | [.id, .version, .system]]') $(cat "$T/err")"
mv "$p.away" "$p"; rm -rf "$T/kaizian/plugins"
om plugin site a.one; is "site opens the repository" "https://github.com/acme/one" "$(launched)"
om plugin remove "a.one"; is "remove asks in a terminal" "kaizian-plugin-remove a.one" "$(launched)"

echo "== Plugins: an update or an add runs detached and leaves its verdict in the cache"
cached() { om plugin updates-cached | jq -c "$1"; }
stub kaizian-plugin-update 'echo "fetching"; echo "Updated $1."'
om plugin update-run a.one
is "update: the last line, ok, and nothing behind" '[{"ok":true,"message":"Updated a.one."},0,false]' \
  "$(cached '[(.last["a.one"] | {ok, message}), .results["a.one"], (.running | has("a.one"))]')"
stub kaizian-plugin-update 'echo "kaizian-plugin-update: a.one has local changes" >&2; exit 1'
om plugin update-run a.one
is "update refused: its reason, not ok" '{"ok":false,"message":"kaizian-plugin-update: a.one has local changes"}' \
  "$(cached '.last["a.one"] | {ok, message}')"
stub kaizian-plugin-update 'sleep 0.3; echo "b.two is up to date."'
is "update started: running at once" true "$(om plugin update b.two | jq -c '.running | has("b.two")')"
for _ in {1..40}; do [[ $(cached '.last["b.two"].ok') == true ]] && break; sleep 0.1; done
is "and its verdict once it is done" '["b.two is up to date.",false]' "$(cached '[.last["b.two"].message, (.running | has("b.two"))]')"
stub kaizian-plugin-add 'echo "Cloning"; echo "Added c.three into ~/.config/kaizian/plugins/c.three"; echo "$*" >'"'$T/added'"
om plugin add-run https://example.com/c/three.git leave
is "add, left off: the page's own sentence" '[{"ok":true,"message":"Added c.three. It stays off until you switch it on."},null]' \
  "$(om plugin updates-cached | jq -c '[(.lastAdd | {ok, message}), .adding]')"
om plugin add-run https://example.com/c/three.git enable
is "add and switch on: --enable passed" '["Added c.three and switched it on.","https://example.com/c/three.git --yes --enable"]' \
  "$(om plugin updates-cached | jq -c --arg a "$(cat "$T/added")" '[.lastAdd.message, $a]')"
stub kaizian-plugin-add 'echo "kaizian-plugin-add: no manifest.json in that repository" >&2; exit 1'
om plugin add-run https://example.com/c/three.git leave
is "add refused: the reason without the command's name" '{"ok":false,"message":"no manifest.json in that repository"}' \
  "$(om plugin updates-cached | jq -c '.lastAdd | {ok, message}')"
is "add with a sign-in in the address is refused" 1 "$(om plugin add https://me:tok@example.com/x.git >/dev/null 2>&1; echo $?)"
is "and the cleared verdict is gone" null "$(om plugin add-clear | jq -c .lastAdd)"
rm -f "$T/bin/kaizian-plugin-update" "$T/bin/kaizian-plugin-add" "$T/added"

echo "== Applications: what owns each one"
cp "$T/bin/dpkg-query" "$T/dpkg-query.keep"
stub dpkg-query '[[ $1 == -S ]] && { shift; [[ $1 == -- ]] && shift; for p in "$@"; do echo "pkg-$#: $p"; done; }; [[ $1 == -W ]] && cat >/dev/null && printf "pkg-2\t1.0\n"; true'
is "paths with spaces reach dpkg-query whole: two paths, one owner each" '{"a":["pkg-2","1.0"],"b c":["pkg-2","1.0"]}' \
  "$(lib_run 'app_entry_candidates() { printf "a\t/usr/share/applications/a.desktop\nb c\t/opt/My Apps/b c.desktop\n"; }; apps_owners' | jq -cS 'map_values([.package, .version])' 2>/dev/null)"
mv "$T/dpkg-query.keep" "$T/bin/dpkg-query"

echo "== Icon previews"
# A Reversal of two icons, and Theme Sync's recolored folder for it: the card
# takes the recolored folder and the rest from the set; without Theme Sync's
# list, the set's own folder.
ic=$T/share/icons/Reversal
mkdir -p "$ic/places/scalable" "$ic/apps/scalable" "$T/drawn"
printf '[Icon Theme]\nName=Reversal\n' >"$ic/index.theme"
touch "$ic/places/scalable/folder.svg" "$ic/apps/scalable/firefox.svg" "$T/drawn/folder.svg"
pv() { # <Theme Sync's preview JSON>: the Reversal card's folder
  env -i PATH=/usr/bin:/bin HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" XDG_DATA_DIRS="$T/share" \
    /usr/bin/python3 -I "$APP/lib/icon_previews.py" <<<"$1" | jq -r '.reversal.icons[0]'
}
is "the folder Theme Sync recolored" "$T/drawn/folder.svg" \
  "$(pv "{\"sets\":{\"reversal\":{\"base\":\"Reversal\",\"icons\":{\"places/folder\":\"$T/drawn/folder.svg\"}}}}")"
is "the set's own without Theme Sync's list" "$ic/places/scalable/folder.svg" "$(pv '{}')"

echo "== Drawn without a GPU"
# The Effects page grays out Blur and Shadow while the session has the lighter look.
# The flag itself (state hypr needs a compositor to answer at all).
sw() {
  env -i PATH=/usr/bin:/bin HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" XDG_RUNTIME_DIR="$T/run" HYPRLAND_INSTANCE_SIGNATURE=test-sig \
    bash -c 'source "$1/lib/state.sh"; software_rendering_look' _ "$APP"
}
is "the flag is in the hypr slice" yes "$(grep -q '"software-rendering": $software' "$APP/lib/state.sh" && echo yes)"
is "a GPU session" false "$(sw)"
mkdir -p "$T/run/hypr/test-sig" && touch "$T/run/hypr/test-sig/kaizian-software-rendering"
is "a session drawn on the CPU" true "$(sw)"
mkdir -p "$T/home/.local/state/kaizian/toggles" && touch "$T/home/.local/state/kaizian/toggles/animations-without-gpu"
is "animations turned back on lifts it" false "$(sw)"
rm -rf "$T/run/hypr" "$T/home/.local/state/kaizian/toggles"

echo "== The layout and a saved workspace default"
# A tiled default (Super + L's, loaded after looknfeel) follows the Layout row; a
# floating one is left alone.
follow() {
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" TMPDIR="$T/tmp" \
    bash -c 'KAIZIAN_SETTINGS_LIB=$1/lib; source "$1/lib/core.sh"; source "$1/lib/hypr.sh"; hypr_layout_default_follow "$2"' _ "$APP" "$1"
  cat "$T/home/.local/state/kaizian/workspace-layouts/default.lua"
}
mkdir -p "$T/home/.local/state/kaizian/workspace-layouts"
echo 'o.workspace_mode({ default = "dwindle" })' >"$T/home/.local/state/kaizian/workspace-layouts/default.lua"
is "a tiled default follows" 'o.workspace_mode({ default = "master" })' "$(follow master)"
echo 'o.workspace_mode({ default = "floating" })' >"$T/home/.local/state/kaizian/workspace-layouts/default.lua"
is "a floating default stays" 'o.workspace_mode({ default = "floating" })' "$(follow scrolling)"
rm -rf "$T/home/.local/state/kaizian/workspace-layouts"

echo "== System Layout: saved layouts"
# The real kaizian-layout in the scratch HOME; the window mode in a file instead of Hyprland.
ln -s "$APP/../../bin/kaizian-layout" "$T/bin/kaizian-layout"
stub kaizian-hyprland-workspace-layout-default "if [[ \$1 == --others ]]; then cat '$T/others' 2>/dev/null; exit; fi; if ((\$#)); then echo \"\${@: -1}\" >'$T/wsmode'; echo \"\$*\" >'$T/wsmode-call'; else cat '$T/wsmode' 2>/dev/null || echo dwindle; fi"
saved_dir="$T/home/.config/kaizian/layouts"
om layout apply macos
om layout save 'Desk' >/dev/null 2>&1
is "save writes the layout" '["Desk","macos"]' "$(jq -c '[.name, .preset]' "$saved_dir/desk.json")"
is "and it is the active one" '["saved","desk"]' "$(om state systemLayout | jq -c '.systemLayout.active | [.kind, .id]')"
is "the cards' list" '[["desk","Desk","macOS"]]' "$(om state systemLayout | jq -c '[.systemLayout.saved[] | [.id, .name, .presetName]]')"
om layout save 'desk' >/dev/null 2>"$T/err"; rc=$?
is "an existing name is refused without --force" "1 yes" "$rc $(grep -q -- '--force' "$T/err" && echo yes)"
om layout save 'desk' --force >/dev/null 2>&1; is "--force replaces it" "0 desk" "$? $(jq -r .name "$saved_dir/desk.json")"
om layout save 'desk' --bogus >/dev/null 2>&1; is "anything else after the name is refused" 1 "$?"
for bad in "" "macOS" "!!!"; do
  om layout save "$bad" >/dev/null 2>&1; is "the name '$bad' is refused" 1 "$?"
done
om layout window-mode scrolling >/dev/null 2>&1
om layout apply win11
is "a preset replaces it" '["preset","win11"]' "$(om state systemLayout | jq -c '.systemLayout.active | [.kind, .id]')"
om layout load desk >/dev/null 2>&1; is "load puts it back" "0 top" "$? $(jq -r .bar.position "$T/home/.config/kaizian/shell.json")"
is "the window mode with it" dwindle "$(cat "$T/wsmode")"
is "to every workspace" "--all dwindle" "$(cat "$T/wsmode-call")"
om layout window-mode floating >/dev/null 2>&1
is "Window mode sets the default alone" floating "$(cat "$T/wsmode-call")"
om layout window-mode scrolling --all >/dev/null 2>&1
is "and with --all every workspace, as Welcome does" "--all scrolling" "$(cat "$T/wsmode-call")"
om layout window-mode dwindle --every >/dev/null 2>&1
is "another flag is refused" "1 scrolling" "$? $(cat "$T/wsmode")"
om layout window-mode >/dev/null 2>&1
is "so is no mode" 1 "$?"
# What the page reads as a mode is picked, to know whether to ask.
printf '2\n4\n' >"$T/others"
is "the workspaces with another layout, as JSON" "[2,4]" "$(om layout window-mode-others floating)"
: >"$T/others"
is "none" "[]" "$(om layout window-mode-others floating)"
om layout window-mode-others sideways >/dev/null 2>&1
is "another mode is refused" 1 "$?"
rm -f "$T/others"
om layout load desk >/dev/null 2>&1
om layout rename desk 'Den' >/dev/null 2>&1; is "rename" "0 den" "$? $(om state systemLayout | jq -r '.systemLayout.active.id')"
om layout rename den >/dev/null 2>&1; is "rename needs two names" 1 "$?"
om layout delete den >/dev/null 2>&1; is "delete" "0 []" "$? $(om state systemLayout | jq -c '.systemLayout.saved')"
om layout delete den >/dev/null 2>&1; is "deleting it again fails" 1 "$?"
om layout load den >/dev/null 2>&1; is "so does loading it" 1 "$?"

echo "== Settings follows layout changes made elsewhere"
# `settings-helper state watch` is what the window runs while it is open: a line of slice names
# for each burst of changes to the files the layout lives in. Each check makes a change the
# way the System Menu or a terminal would, then reads what the window would read next.
if command -v inotifywait >/dev/null 2>&1; then
  modes="$T/home/.local/state/kaizian/workspace-layouts"
  mkdir -p "$modes" "$T/home/.config/kaizian"
  : >"$T/watch"
  om state watch >>"$T/watch" 2>/dev/null &
  sleep 0.2
  # om's own subshell; the helper itself is its child, and is what the window would stop.
  watcher=$(pgrep -P $! -f 'settings-helper state watch')
  sleep 0.3
  # The slice names the last change was worth, one each, in order.
  heard() { sleep 0.6; tr ' ' '\n' <"$T/watch" | sed '/^$/d' | sort -u | paste -sd' '; : >"$T/watch"; }
  om layout save 'Elsewhere' >/dev/null 2>&1
  is "a layout saved elsewhere: the System Layout page reads again" "systemLayout" "$(heard)"
  is "and finds it" '["Elsewhere"]' "$(om state systemLayout | jq -c '[.systemLayout.saved[].name]')"
  om layout apply macos >/dev/null 2>&1; heard >/dev/null
  om layout load elsewhere >/dev/null 2>&1
  is "a layout loaded from the menu: the bar and the layout read again" "bar idle pocket systemLayout" "$(heard)"
  is "and it reads as the one in use" '["saved","elsewhere"]' "$(om state systemLayout | jq -c '.systemLayout.active | [.kind, .id]')"
  om layout rename elsewhere 'Away' >/dev/null 2>&1
  is "renamed elsewhere" "systemLayout Away" "$(printf '%s ' "$(heard)"; om state systemLayout | jq -r '.systemLayout.saved[0].name')"
  echo 'o.workspace_defaults({ default = "scrolling" })' >"$modes/default.lua"
  is "the window mode set elsewhere" "systemLayout" "$(heard)"
  echo '{"extras":{"title-bar-buttons":"left"}}' >"$T/home/.config/kaizian/settings.json"
  is "the title bar set elsewhere: the Windows page reads again" "hypr hyprChanged systemLayout" "$(heard)"
  # The Windows page's own values need a compositor to read; what has been set does not.
  is "and finds it set" '["title-bar-buttons"]' "$(om state hyprChanged | jq -c '.hyprChanged')"
  om layout delete away >/dev/null 2>&1
  is "deleted elsewhere" "systemLayout []" "$(printf '%s ' "$(heard)"; om state systemLayout | jq -c '.systemLayout.saved')"
  echo x >"$T/home/.local/state/kaizian/clipboard"
  is "any other file in those folders is not worth a read" "" "$(heard)"
  kill "$watcher" 2>/dev/null
  sleep 2.5
  is "the watch ends with the window" "" "$(pgrep -f "inotifywait.*$T/home" || true)"
  # Out of inotify watchers: the first try fails, and once a later one starts everything is
  # read, since whatever changed in between went unheard.
  printf '#!/bin/bash\n[[ -e %q ]] && exec %q "$@"\ntouch %q; exit 1\n' "$T/inotify-ok" "$(command -v inotifywait)" "$T/inotify-ok" >"$T/bin/inotifywait"
  chmod +x "$T/bin/inotifywait"
  : >"$T/watch"
  om state watch >>"$T/watch" 2>/dev/null &
  sleep 0.2
  watcher=$(pgrep -P $! -f 'settings-helper state watch')
  sleep 4.5
  is "a watch that starts late reads everything once" "bar hypr hyprChanged idle pocket systemLayout" "$(heard)"
  kill "$watcher" 2>/dev/null
  rm -f "$T/bin/inotifywait" "$T/inotify-ok"
else
  echo "skip  inotifywait is not installed"
fi
rm -rf "$T/home/.config/kaizian" "$T/home/.local/state/kaizian" "$T/wsmode" "$T/wsmode-call" "$T/others" "$T/bin/kaizian-layout" "$T/bin/kaizian-hyprland-workspace-layout-default"

echo "== Wi-Fi list on Debian 13's NetworkManager"
# nmcli 1.52 has no BAND field and fails the whole list when it is asked for; the band
# comes from FREQ. A stand-in that answers as 1.52 does, iw left out.
cat >"$T/bin/nmcli" <<'NM'
#!/bin/bash
args=" $* "
[[ $args == *",BAND"* ]] && { echo "Error: 'device wifi': invalid field 'BAND'" >&2; exit 2; }
case $args in
  *" -f WIFI general status "*) echo enabled ;;
  *" -f DEVICE,TYPE,STATE dev status "*) printf 'wlo1:wifi:connected\np2p-dev-wlo1:wifi-p2p:disconnected\n' ;;
  *" -f NAME,TYPE con show "*) echo 'Home:802-11-wireless' ;;
  *" dev wifi list "*) printf '*:Home:92:WPA2:14\\:59\\:C0\\:A9\\:C9\\:B7:5260 MHz\n :Home:80:WPA2:14\\:59\\:C0\\:A9\\:C9\\:B8:2462 MHz\n :Cafe:40::AA\\:BB\\:CC\\:DD\\:EE\\:FF:6115 MHz\n' ;;
  *) exit 1 ;;
esac
NM
chmod +x "$T/bin/nmcli"
is "the networks list, with bands from the frequency" '[["Home",true,"5 GHz"],["Cafe",false,"6 GHz"]]' \
  "$(om wifi poll 2>/dev/null | jq -c '[.networks[] | [.ssid, .active, .band]]' 2>/dev/null)"
stub nmcli 'exit 1'

echo "== Network: Wi-Fi changes go through kaizian-network-wifi"
stub kaizian-network-wifi '{ printf "%s|" "$@"; [[ $* == *--password-stdin* ]] && { IFS= read -r pw; printf "stdin=%s" "$pw"; }; echo; } >>'"'$T/wifi-calls'"'
[[ $* == *Bad* ]] && { echo "kaizian-network-wifi: no saved Wi-Fi profile matching '"'"'Bad'"'"'" >&2; exit 1; }; exit 0'
om wifi radio off; om wifi radio on
printf 'p@ss word\n' | om wifi connect "My Net" --password-stdin
om wifi connect -Cafe; om wifi disconnect; om wifi forget Home; om wifi band 5
is "radio, connect (the secret on stdin, never as an argument), disconnect, forget by SSID, band" \
  "off|,on|,connect|--|My Net|--password-stdin|stdin=p@ss word,connect|--|-Cafe|,disconnect|,forget|--ssid|--|Home|,band|5|" \
  "$(paste -sd, "$T/wifi-calls")"
err=$(om wifi forget Bad 2>&1 >/dev/null); rc=$?
is "its refusal, in its words" "1 kaizian-settings: no saved Wi-Fi profile matching 'Bad'" "$rc $err"
rm -f "$T/bin/kaizian-network-wifi" "$T/wifi-calls"

echo "== Sound: the default output through kaizian-audio-output-set-default"
stub pactl 'echo "pactl $*" >>'"'$T/audio-calls'"'; case "$*" in
  "-f json list sinks") echo "[{\"index\":41,\"name\":\"alsa_output.hdmi\"},{\"index\":57,\"name\":\"bluez_output.headset\"}]" ;;
  "list short source-outputs") printf "7\t3\tprotocol\n" ;;
esac; exit 0'
stub kaizian-audio-output-set-default 'echo "set-default $*" >>'"'$T/audio-calls'"
om audio default output bluez_output.headset
is "output: the command, with the sink's index and name" "set-default 57 bluez_output.headset" "$(grep -v '^pactl' "$T/audio-calls")"
is "and no stream moved here" "" "$(grep 'move-sink-input' "$T/audio-calls")"
rm -f "$T/audio-calls"; om audio default output nope 2>/dev/null; rc=$?
is "an output that is not there: refused, nothing set" "1 " "$rc $(grep -v '^pactl' "$T/audio-calls" 2>/dev/null)"
rm -f "$T/audio-calls"; om audio default input alsa_input.usb
is "input: the default source, and the recording streams moved to it" "pactl set-default-source alsa_input.usb|pactl move-source-output 7 alsa_input.usb" \
  "$(grep -E 'set-default|move' "$T/audio-calls" | paste -sd'|')"
rm -f "$T/bin/kaizian-audio-output-set-default" "$T/audio-calls"; stub pactl 'exit 1'

echo "== Gradient: the bar and the dock each have their own switch"
sj="$T/home/.config/kaizian/shell.json"
mkdir -p "$(dirname "$sj")"; [[ -f $sj ]] || echo '{"appearance":{"gradient":true}}' >"$sj"
om set gradient-dock false >/dev/null 2>&1; om set gradient-bar true >/dev/null 2>&1
is "dock off, bar on, the global switch untouched" "false true true" \
  "$(jq -r '[.appearance.gradientDock, .appearance.gradientBar, .appearance.gradient] | map(tostring) | join(" ")' "$sj")"
is "accent tint off until set, then on" "false true" \
  "$(printf "%s " "$(jq -r '.appearance.gradientAccent // false' "$sj")"; om set gradient-accent true >/dev/null 2>&1; jq -r '.appearance.gradientAccent' "$sj")"

echo "== Alt-Tab: only this workspace is a key of the Workspaces entry on the bar"
sj="$T/home/.config/kaizian/shell.json"
echo '{"bar":{"layout":{"left":[{"id":"kaizian.menu"},{"id":"kaizian.msn-ctrl"}],"right":[{"id":"org.kaizian.pocket","members":["kaizian.msn-ctrl"]}]}}}' >"$sj"
is "off until set, and the page knows the widget is there" "true false" \
  "$(om state bar | jq -r '.bar.workspaces | [.onBar, .altTabOnlyThisWorkspace] | map(tostring) | join(" ")')"
om set alttab-this-workspace true >/dev/null 2>&1
is "on: written to its entry and nowhere else" '[{"id":"kaizian.menu"},{"id":"kaizian.msn-ctrl","altTabOnlyThisWorkspace":true}] [{"id":"org.kaizian.pocket","members":["kaizian.msn-ctrl"]}]' \
  "$(jq -c '.bar.layout.left, .bar.layout.right' "$sj" | paste -sd' ')"
is "the page reads it back" "true" "$(om state bar | jq -r '.bar.workspaces.altTabOnlyThisWorkspace')"
om reset alttab-this-workspace >/dev/null 2>&1
is "reset puts it back to off" "false" "$(jq -r '.bar.layout.left[1].altTabOnlyThisWorkspace' "$sj")"
om set alttab-this-workspace maybe >/dev/null 2>&1
is "anything but true or false is refused" "false" "$(jq -r '.bar.layout.left[1].altTabOnlyThisWorkspace' "$sj")"
om set alttab-scratchpads false >/dev/null 2>&1
is "scratchpad windows: on until set off, beside the other switch" 'true {"id":"kaizian.msn-ctrl","altTabOnlyThisWorkspace":false,"altTabScratchpads":false} false' \
  "$(om reset alttab-scratchpads >/dev/null 2>&1; printf '%s ' "$(om state bar | jq -r '.bar.workspaces.altTabScratchpads')"; om set alttab-scratchpads false >/dev/null 2>&1; jq -c '.bar.layout.left[1]' "$sj" | tr -d '\n'; printf ' %s' "$(om state bar | jq -r '.bar.workspaces.altTabScratchpads')")"
echo '{"bar":{"layout":{"left":[{"id":"kaizian.menu"}]}}}' >"$sj"
is "off the bar: scratchpad windows read as on" "true" "$(om state bar | jq -r '.bar.workspaces.altTabScratchpads')"
is "off the bar: refused, the file untouched, and the page told" '1 {"bar":{"layout":{"left":[{"id":"kaizian.menu"}]}}} false' \
  "$(om set alttab-this-workspace true >/dev/null 2>&1; printf '%s ' "$?"; jq -c . "$sj" | tr -d '\n'; printf ' %s' "$(om state bar | jq -r '.bar.workspaces.onBar')")"

echo "== Windows > Zones: kaizian-zones' own settings, through kaizian-zones settings"
ln -sf "$APP/../../bin/kaizian-zones" "$T/bin/kaizian-zones"
zj="$T/home/.config/kaizian/zones.json"
is "the defaults, and no floating workspace yet" "false true 10 7" \
  "$(om state zones | jq -r '.zones | [.floatingInUse, .values.keys, .values.edgeWidth, (.values.layouts | length)] | map(tostring) | join(" ")')"
mkdir -p "$T/home/.local/state/kaizian/workspace-layouts"
echo 'o.workspace_mode({ workspace = "2", mode = "floating" })' >"$T/home/.local/state/kaizian/workspace-layouts/2.lua"
is "a workspace in Floating mode is seen" "true" "$(om state zones | jq -r '.zones.floatingInUse')"
om set zones:keys false >/dev/null 2>&1
is "keys off: written to zones.json, read back, and marked changed" '{"keys":false} false true' \
  "$(jq -c . "$zj" | tr -d '\n'; printf ' %s %s' "$(om state zones | jq -r '.zones.values.keys')" "$(om state hyprChanged | jq -r '.hyprChanged | index("zones:keys") != null')")"
om reset zones:keys >/dev/null 2>&1
is "reset: back to on, and no longer changed" '{} false' \
  "$(jq -c . "$zj" | tr -d '\n'; printf ' %s' "$(om state hyprChanged | jq -r '.hyprChanged | index("zones:keys") != null')")"
om set zones:layouts quarters,halves >/dev/null 2>&1
is "layouts: a list, kept in the picker's order" '["halves","quarters"]' "$(om state zones | jq -c '.zones.values.layouts')"
om reset zones:layouts >/dev/null 2>&1
is "and put back" "7" "$(om state zones | jq -r '.zones.values.layouts | length')"
for k in edgeWidth:99 hoverDelay:5 layouts:nonsense offer:maybe groups:sometimes reflow:often colour:red; do
  om set "zones:${k%%:*}" "${k#*:}" >/dev/null 2>"$T/err"; rc=$?
  is "zones:${k%%:*} ${k#*:} is refused with kaizian-zones' reason, the file untouched" "1 {} yes" \
    "$rc $(jq -c . "$zj") $(grep -q "kaizian-zones:" "$T/err" && echo no || echo yes)"
done
for k in edges:false preview:false edgeWidth:24 offer:false groups:false reflow:false hover:false hoverDelay:800; do
  om set "zones:${k%%:*}" "${k#*:}" >/dev/null 2>&1
done
is "every switch and number lands in zones.json" '{"edges":false,"preview":false,"edgeWidth":24,"offer":false,"groups":false,"reflow":false,"hover":false,"hoverDelay":800}' "$(jq -c . "$zj")"
is "snap groups off: read back off and marked changed" "false true" \
  "$(om state zones | jq -r '.zones.values.groups') $(om state hyprChanged | jq -r '.hyprChanged | index("zones:groups") != null')"
is "making room off: read back off and marked changed" "false true" \
  "$(om state zones | jq -r '.zones.values.reflow') $(om state hyprChanged | jq -r '.hyprChanged | index("zones:reflow") != null')"
for k in edges preview edgeWidth offer groups reflow hover hoverDelay; do om reset "zones:$k" >/dev/null 2>&1; done
is "and each reset puts its own back" "{} []" \
  "$(jq -c . "$zj") $(om state hyprChanged | jq -c '[.hyprChanged[] | select(startswith("zones:"))]')"

echo "== A prefixed key is read and written by its own name, whatever its caller calls key"
lib_run 'key=hover; setting_write zones:reflow false' >/dev/null 2>&1
is "written under a caller's other key: that one, not the caller's" '{"reflow":false}' "$(jq -c . "$zj")"
is "read with no key of the caller's" false "$(lib_run 'setting_current_prefixed zones:reflow')"
is "read under a caller's other key" false "$(lib_run 'key=edges; setting_current_prefixed zones:reflow')"
echo '{}' >"$zj"

echo "== Bar: a widget moved by place goes through kaizian-bar move"
sj="$T/home/.config/kaizian/shell.json"; cp "$sj" "$T/shell.keep" 2>/dev/null || echo '{}' >"$T/shell.keep"
echo '{"bar":{"layout":{"left":[{"id":"kaizian.menu"},{"id":"kaizian.spacer","width":8},{"id":"kaizian.spacer","width":20}],"center":[{"id":"kaizian.clock"}],"right":[{"id":"kaizian.tray"},{"id":"kaizian.battery"}]}}}' >"$sj"
stub kaizian-bar 'echo "$*" >>'"'$T/bar-calls'"
om bar move-at left 2 right kaizian.spacer
om bar shift-at left 2 up kaizian.spacer
om bar shift-at left 1 down
om bar shift-at left 0 up kaizian.menu
om bar shift-at left 2 down kaizian.spacer
is "to the end of another section; one place up or down, by place (the second of two spacers); not past either end" \
  "move kaizian.spacer --from-section left --from-index 2 --section right --index 2|move kaizian.spacer --from-section left --from-index 2 --section left --index 1|move kaizian.spacer --from-section left --from-index 1 --section left --index 2" \
  "$(paste -sd'|' "$T/bar-calls")"
rm -f "$T/bar-calls"; om bar move-at left 1 right kaizian.clock 2>/dev/null; rc=$?
is "a place that holds another widget than the page thought: refused, nothing moved" "1 " "$rc $(cat "$T/bar-calls" 2>/dev/null)"
stub kaizian-bar 'echo "kaizian-bar: the tray cannot go in its own drawer" >&2; exit 1'
is "kaizian-bar's refusal, in its words" "kaizian-settings: the tray cannot go in its own drawer" "$(om bar move-at right 0 center kaizian.tray 2>&1 >/dev/null)"
rm -f "$T/bin/kaizian-bar" "$T/bar-calls"; cp "$T/shell.keep" "$sj"

echo "== Bar look: transparent, gradient or solid, read from shell.json and set through kaizian bar"
sj="$T/home/.config/kaizian/shell.json"
echo '{"bar":{"background":"none"},"appearance":{"gradient":true}}' >"$sj"
is "no background reads transparent" "transparent" "$(om state bar | jq -r 'if .bar.transparent then "transparent" elif .bar.gradient and .bar.gradientBar then "gradient" else "solid" end')"
echo '{"bar":{"background":"opaque"},"appearance":{"gradient":true}}' >"$sj"
is "opaque with the fade on reads gradient" "gradient" "$(om state bar | jq -r 'if .bar.transparent then "transparent" elif .bar.gradient and .bar.gradientBar then "gradient" else "solid" end')"
echo '{"bar":{"background":"opaque"},"appearance":{"gradient":true,"gradientBar":false}}' >"$sj"
is "opaque with the bar's fade off reads solid" "solid" "$(om state bar | jq -r 'if .bar.transparent then "transparent" elif .bar.gradient and .bar.gradientBar then "gradient" else "solid" end')"
stub kaizian "printf '%s\n' \"\$*\" >>'$T/kaizian.calls'"
om set bar-look gradient >/dev/null 2>&1; om set bar-look transparent >/dev/null 2>&1; om set bar-look bogus >/dev/null 2>&1
is "set bar-look goes through kaizian bar look, and a bad value does not" "bar look gradient|bar look transparent" "$(paste -sd'|' "$T/kaizian.calls")"
rm -f "$T/kaizian.calls"; stub kaizian 'exit 1'

echo "== Pocket: the pocket's members and the icon strip's hidden list in shell.json"
sj="$T/home/.config/kaizian/shell.json"
echo '{"bar":{"layout":{"left":[],"center":[],"right":[{"id":"kaizian.tailscale"},{"id":"kaizian.tray","hidden":["old"]},{"id":"org.kaizian.pocket","members":["kaizian.tailscale","kaizian.tray"]},{"id":"kaizian.clock"}]}}}' >"$sj"
is "on the bar, with what it holds and hides" '[true,["kaizian.tailscale","kaizian.tray"],true,["old"]]' \
  "$(om state pocket | jq -c '.pocket | [.onBar, .members, .icons.onBar, .icons.hidden]')"
om pocket tuck kaizian.clock >/dev/null; om pocket tuck kaizian.clock >/dev/null
is "tuck adds the widget once, beside the others" '["kaizian.clock","kaizian.tailscale","kaizian.tray"]' "$(jq -c '.bar.layout.right[2].members' "$sj")"
om pocket free kaizian.tailscale >/dev/null
is "free takes it out, and the clock entry is untouched" '[["kaizian.clock","kaizian.tray"],{"id":"kaizian.clock"}]' "$(jq -c '[.bar.layout.right[2].members, .bar.layout.right[3]]' "$sj")"
om pocket tuck org.kaizian.pocket 2>"$T/err"; is "the pocket cannot hold itself" "yes" "$(grep -q 'cannot hold itself' "$T/err" && echo yes)"
om pocket icon hide voxtype >/dev/null; om pocket icon hide voxtype >/dev/null
is "icon hide adds the id once to the strip's list" '["old","voxtype"]' "$(jq -c '.bar.layout.right[1].hidden' "$sj")"
om pocket icon show old >/dev/null
is "icon show takes it out" '["voxtype"]' "$(jq -c '.bar.layout.right[1].hidden' "$sj")"
echo '{"bar":{"layout":{"left":[],"center":[],"right":["kaizian.tailscale","org.kaizian.pocket",{"id":"kaizian.clock"}]}}}' >"$sj"
is "a comma list and bare ids read as the pocket reads them" '[true,[]]' "$(om state pocket | jq -c '.pocket | [.onBar, .members]')"
om pocket tuck kaizian.tailscale >/dev/null
is "a bare pocket id becomes an entry with members" '{"id":"org.kaizian.pocket","members":["kaizian.tailscale"]}' "$(jq -c '.bar.layout.right[1]' "$sj")"
echo '{"bar":{"layout":{"left":[],"center":[],"right":[{"id":"org.kaizian.pocket","members":"kaizian.tray, kaizian.tailscale"}]}}}' >"$sj"
is "a comma separated members string" '["kaizian.tailscale","kaizian.tray"]' "$(om state pocket | jq -c '.pocket.members')"
echo '{"bar":{"layout":{"left":[],"center":[],"right":[{"id":"kaizian.clock"}]}}}' >"$sj"
om pocket tuck x 2>"$T/err"; is "no pocket on the bar: refused, nothing written" "yes [{\"id\":\"kaizian.clock\"}]" \
  "$(grep -q 'not on the bar' "$T/err" && echo yes) $(jq -c '.bar.layout.right' "$sj")"
rm -f "$sj"

echo "== Wallpaper: an image added to the theme is copied into its folder and set"
mkdir -p "$T/home/.local/state/kaizian/current"; echo nord > "$T/home/.local/state/kaizian/current/theme.name"
stub kaizian-theme-bg-set "printf '%s' \"\$1\" > '$T/bg-set'"
printf 'a' > "$T/tmp/sunset.png"; printf 'b' > "$T/tmp/other/sunset.png" 2>/dev/null || { mkdir -p "$T/tmp/other"; printf 'b' > "$T/tmp/other/sunset.png"; }
bgdir="$T/home/.config/kaizian/backgrounds/nord"
om theme bg-add "$T/tmp/sunset.png" >/dev/null 2>&1
is "copied into the theme's folder and set" "$bgdir/sunset.png a" "$(cat "$T/bg-set") $(cat "$bgdir/sunset.png")"
om theme bg-add "$T/tmp/sunset.png" >/dev/null 2>&1
is "the same image again is not copied twice" "1" "$(ls "$bgdir" | wc -l)"
om theme bg-add "$T/tmp/other/sunset.png" >/dev/null 2>&1
is "another image of that name gets its own" "sunset-1.png sunset.png" "$(ls "$bgdir" | sort | paste -sd' ')"
is "and the page lists it, from the theme's slug folder" "sunset-1.png sunset.png" "$(om theme backgrounds | jq -r '.[].path | split("/") | last' | sort | paste -sd' ')"
rm -rf "$T/home/.config/kaizian/backgrounds" "$T/bg-set" "$T/home/.local/state/kaizian/current"; rm -f "$T/bin/kaizian-theme-bg-set"

echo "== Theme previews: each theme its own picture"
# A second function named theme_slug once replaced the name-to-folder one, and every theme
# took the current theme's preview.
for t in nord gruvbox; do mkdir -p "$T/kaizian/themes/$t"; : > "$T/kaizian/themes/$t/colors.toml"; : > "$T/kaizian/themes/$t/preview.png"; done
stub kaizian-theme-list 'printf "Gruvbox\nNord\n"'
mkdir -p "$T/home/.local/state/kaizian/current"; echo gruvbox > "$T/home/.local/state/kaizian/current/theme.name"
is "Gruvbox and Nord show their own previews" "gruvbox nord" \
  "$(om theme list | jq -r '.[].preview | split("/") | .[-2]' | paste -sd' ')"
rm -rf "$T/kaizian/themes" "$T/home/.local/state/kaizian/current"; rm -f "$T/bin/kaizian-theme-list"

echo "== A menu group leaves out the rows the menu would hide"
menu="$T/kaizian/default/kaizian/kaizian-menu.jsonc"; cp "$menu" "$menu.keep"
cat >"$menu" <<'MENU'
{ "setup.network.dns.dhcp": {"label":"DHCP","checked":"false","action":"true"},
  "setup.network.dns.cloudflare": {"label":"Cloudflare","when":"true","checked":"true","action":"true"},
  "setup.network.dns.alidns": {"label":"AliDNS","when":"false","checked":"false","action":"true"} }
MENU
is "AliDNS, hidden by its when, is no choice; Cloudflare is current" '[["dhcp","cloudflare"],"cloudflare"]' \
  "$(om state groups 2>/dev/null | jq -c '.groups.dns | [[.items[].id], .current]')"
mv -f "$menu.keep" "$menu"

echo "== Defaults > Dictation: off with no backend file, Voxtype's files reported"
stub kaizian-default-dictation 'exit 1'
menu="$T/kaizian/default/kaizian/kaizian-menu.jsonc"; cp "$menu" "$menu.keep"
{ echo '{'; grep -E '^  "setup\.default\.dictation' "$APP/../../base/default/kaizian/kaizian-menu.jsonc" | sed '$ s/,$//'; echo '}'; } >"$menu"
mkdir -p "$T/home/.local/share/voxtype"; head -c 4096 /dev/zero >"$T/home/.local/share/voxtype/blob"
is "the Off entry is current, and Voxtype's data counts as files to delete" "off true" \
  "$(om state groups 2>/dev/null | jq -r '.groups.dictation | "\(.current) \(.voxtype.bytes >= 4096)"' 2>/dev/null)"
rm -rf "$T/home/.local/share/voxtype"; rm -f "$T/bin/kaizian-default-dictation"; mv -f "$menu.keep" "$menu"

echo "== Hyprland keys: written where the user's own files set them, and put back"
hd="$T/home/.config/hypr"; mkdir -p "$hd"
printf 'require("default.hypr.kaizian")\nrequire("hypr.input")\nrequire("hypr.looknfeel")\n' >"$hd/hyprland.lua"
printf 'hl.config({\n  general = {\n    gaps_in = 5, -- mine\n  },\n})\n' >"$hd/looknfeel.lua"
printf 'hl.config({\n  input = {\n    kb_layout = "us",\n  },\n})\n' >"$hd/input.lua"
cp "$hd/looknfeel.lua" "$T/looknfeel.orig"; cp "$hd/input.lua" "$T/input.orig"
stub hyprctl 'case "$*" in
  "-j getoption general:gaps_in") echo "{\"css\":\"5 5 5 5\"}" ;;
  "-j getoption general:border_size") echo "{\"int\":2}" ;;
  "-j getoption input:follow_mouse") echo "{\"int\":1}" ;;
  "-j getoption"*) echo "{\"int\":0}" ;;
  eval*) echo "$*" >>'"'$T/hypr-calls'"' ;;
  reload) echo reload >>'"'$T/hypr-calls'"' ;;
esac'
hl() { grep -c "$1" "$hd/$2"; }
om set gaps-in 10 >/dev/null 2>&1
is "a key their file sets: changed where it stands, the comment kept" "1 0" \
  "$(hl 'gaps_in = 10, -- mine' looknfeel.lua) $(hl 'kaizian-settings >>>' looknfeel.lua)"
is "applied live through hl.config" 'eval hl.config({ general = { gaps_in = 10 } })' "$(grep -m1 eval "$T/hypr-calls")"
om set border-size 3 >/dev/null 2>&1
is "a key no file sets: a marked block at the end of looknfeel.lua" "1 1" \
  "$(hl 'border_size = 3,' looknfeel.lua) $(hl '^-- >>> kaizian-settings >>>' looknfeel.lua)"
om set follow-mouse 2 >/dev/null 2>&1
is "an input key: the marked block goes into input.lua" "1 0" "$(hl 'follow_mouse = 2,' input.lua) $(hl follow_mouse looknfeel.lua)"
is "all three marked changed" '["border-size","follow-mouse","gaps-in"]' \
  "$(om state hyprChanged | jq -c '[.hyprChanged[] | select(. == "gaps-in" or . == "border-size" or . == "follow-mouse")] | sort')"
is "the managed file is loaded once, above nothing of theirs it would override" "1" \
  "$(grep -c 'require("hypr.kaizian-settings")' "$hd/hyprland.lua")"
if command -v luac >/dev/null 2>&1; then
  is "every file still compiles" "" "$(for f in "$hd"/*.lua; do luac -p "$f" >/dev/null 2>&1 || echo "$f"; done)"
fi
om set gaps-in 5 >/dev/null 2>&1
is "set back to what it was: their line as it was, and no longer changed" "1 false" \
  "$(hl 'gaps_in = 5, -- mine' looknfeel.lua) $(om state hyprChanged | jq -r '.hyprChanged | index("gaps-in") != null')"
om set gaps-in abc >/dev/null 2>&1; rc=$?
is "a bad value is refused, the file untouched" "1 1" "$rc $(hl 'gaps_in = 5, -- mine' looknfeel.lua)"
om reset border-size >/dev/null 2>&1; om reset follow-mouse >/dev/null 2>&1
is "reset: both files exactly as they were" "same same" \
  "$(cmp -s "$hd/looknfeel.lua" "$T/looknfeel.orig" && echo same) $(cmp -s "$hd/input.lua" "$T/input.orig" && echo same)"
is "and nothing marked changed" "[]" "$(om state hyprChanged | jq -c '[.hyprChanged[] | select(. == "gaps-in" or . == "border-size" or . == "follow-mouse")]')"
# One setting that cannot be put back (Alt-Tab's, with Workspaces off the bar) stops neither the rest nor the
# Hyprland keys; reset --all says which, and fails.
st="$T/home/.config/kaizian/settings.json"
jq '.written["alttab-scratchpads"] = "false"' "$st" >"$st.new" && mv "$st.new" "$st"
om set border-size 4 >/dev/null 2>&1; om set gaps-in 8 >/dev/null 2>&1
err=$(om reset --all 2>&1 >/dev/null); rc=$?
is "reset everything past one that fails: their files as they were, the failure named" "same same 1 yes" \
  "$(cmp -s "$hd/looknfeel.lua" "$T/looknfeel.orig" && echo same) $(cmp -s "$hd/input.lua" "$T/input.orig" && echo same) $rc $([[ $err == *"could not put back: alttab-scratchpads" ]] && echo yes)"
jq 'del(.written["alttab-scratchpads"])' "$st" >"$st.new" && mv "$st.new" "$st"
stub hyprctl 'exit 1'; rm -f "$T/hypr-calls"

echo "== Window rules: written as o.window lines in the generated file"
lua="$T/home/.config/hypr/kaizian-settings.lua"
for kv in "workspace 3" "float true" "width 60" "center true"; do
  # shellcheck disable=SC2086
  om workspaces set Foo $kv >/dev/null 2>&1
done
is "workspace, floating, a width (the height takes the same share), centered" \
  'o.window("Foo", { workspace = "3", float = true, size = {"monitor_w * 0.6", "monitor_h * 0.6"}, center = true })' \
  "$(grep -o 'o.window("Foo".*' "$lua" 2>/dev/null)"
om workspaces set Foo shown tiled >/dev/null 2>&1
is "tiled again: size and centering go with floating" 'o.window("Foo", { workspace = "3" })' "$(grep -o 'o.window("Foo".*' "$lua" 2>/dev/null)"
om workspaces remove Foo >/dev/null 2>&1
is "and the rule goes" "" "$(grep -o 'o.window("Foo".*' "$lua" 2>/dev/null)"

echo "== Reverse workspace swipe"
lua="$T/home/.config/hypr/kaizian-settings.lua"
mkdir -p "$T/home/.config/hypr"; [[ -f $T/home/.config/hypr/hyprland.lua ]] || printf 'require("default.hypr.kaizian")\n' >"$T/home/.config/hypr/hyprland.lua"
om set workspace-swipe-reversed true >/dev/null 2>&1
is "on: Kaizian's left/right swipes are unset and go the other way" "2 1 1" \
  "$(grep -c 'action = "unset"' "$lua" 2>/dev/null) $(grep -cF 'direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" }))' "$lua" 2>/dev/null) $(grep -cF 'direction = "right", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" }))' "$lua" 2>/dev/null)"
om reset workspace-swipe-reversed >/dev/null 2>&1
is "reset: Kaizian's own swipes again" "0" "$(grep -c 'Workspace swipes reversed' "$lua" 2>/dev/null || true)"

echo "== Title bars: corner, buttons, style and title"
# Settings > Windows > Title bars writes kaizian_titlebars into kaizian-settings.lua, which
# ~/.config/hypr/kaizian-titlebars.lua reads; a default is left out.
tb() { grep -o 'kaizian_titlebars = {.*}' "$lua" 2>/dev/null; }
om set title-bar-buttons left >/dev/null 2>&1
om set title-bar-style circles >/dev/null 2>&1
om set title-bar-circle-colors classic >/dev/null 2>&1
om set title-bar-close false >/dev/null 2>&1
om set title-bar-tile true >/dev/null 2>&1
om set title-bar-title-align left >/dev/null 2>&1
is "each setting is one field of the table" 'kaizian_titlebars = { buttons = "left", style = "circles", circles = "classic", close = false, tile = true, title = "left" }' "$(tb)"
om set title-bar-circle-colors theme >/dev/null 2>&1
om set title-bar-minimize false >/dev/null 2>&1; om set title-bar-minimize true >/dev/null 2>&1
om set title-bar-style kaizian >/dev/null 2>&1
is "a default goes back out of it" 'kaizian_titlebars = { buttons = "left", close = false, tile = true, title = "left" }' "$(tb)"
bad=""
for kv in "title-bar-style windows" "title-bar-style Circles" "title-bar-circle-colors purple" "title-bar-close no" "title-bar-tile 1" "title-bar-maximize" "title-bar-title-align right" "title-bar-buttons top"; do
  # shellcheck disable=SC2086
  om set $kv >/dev/null 2>&1 && bad+=" [$kv]"
done
is "bad values are refused" "" "$bad"
is "and leave the table as it was" 'kaizian_titlebars = { buttons = "left", close = false, tile = true, title = "left" }' "$(tb)"
is "they show as changed" '["title-bar-buttons","title-bar-close","title-bar-tile","title-bar-title-align"]' \
  "$(om state hyprChanged 2>/dev/null | jq -c '[.hyprChanged[] | select(startswith("title-bar"))] | sort')"
for k in title-bar-buttons title-bar-close title-bar-tile title-bar-title-align; do om reset "$k" >/dev/null 2>&1; done
is "reset, one by one: no table at all" "" "$(tb)"
# The Windows page reads them from the hypr slice (state_hypr), which needs a compositor to
# answer; here the compositor's part is empty.
hs() {
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$T/home/.cache" TITLE_BAR_THEME_DIR="${1:-$T/none}" \
    bash -c 'for m in core store hypr state; do source "$0/lib/$m.sh"; done; hypr_state() { echo "{}"; }; state_hypr' "$APP"
}
om set title-bar-style gnome >/dev/null 2>&1
is "the page reads every one, defaults included (Circles in the theme's tones)" '["right","gnome","theme",true,true,true,false,"center",false]' \
  "$(hs | jq -c '[."title-bar-buttons", ."title-bar-style", ."title-bar-circle-colors", ."title-bar-close", ."title-bar-minimize", ."title-bar-maximize", ."title-bar-tile", ."title-bar-title-align", ."title-bar-can-minimize"]')"
om reset title-bar-style >/dev/null 2>&1
is "colors of the theme: background, title, red, yellow, green, accent" '["#150a1a","#d9cee8","#ff5c7a","#ffd479","#7ee0a0","#9d7bec"]' \
  "$(hs "$APP/../../themes/kaizian" | jq -c '."title-bar-colors" | [.background, .foreground, .red, .yellow, .green, .accent]')"
mkdir -p "$T/theme2"
printf 'background = "#FAFAFA"\nforeground = "#222222"\ncolor1 = "#aa0000"\ncolor2 = "#00aa00"\n' >"$T/theme2/colors.toml"
printf '[bar]\nbackground = "#eeeeee"\ntext = "#111111"\n[menu]\nbackground = "#000000"\n' >"$T/theme2/shell.toml"
is "the bar's own colors first, Base16 slots and stock ones after" '{"background":"#eeeeee","foreground":"#111111","red":"#aa0000","yellow":"#e2b04a","green":"#00aa00","blue":"#539bf5","accent":"#9d7bec"}' \
  "$(hs "$T/theme2" | jq -c '."title-bar-colors"')"
is "no theme: the stock colors" '"#150a1a #e5534b"' "$(hs | jq -c '."title-bar-colors" | "\(.background) \(.red)"')"

echo "== Lock screen: a boot screen change, as the lock screen reports it"
# The page follows a change through the plugin's own status (bootPhase and the rest),
# reading only that once a second while one runs; nothing is read from a file.
cat >"$T/bin/kaizian-shell" <<SH
#!/bin/bash
[[ \$1 == lock ]] || exit 1
shift
echo "\$*" >>"$T/lock-calls"
case \$1 in
  status) cat "$T/lock-status" ;;
  designs) echo '[{"id":"aurora","name":"Aurora"}]' ;;
  useBoot|setBootResync|setFido2Enabled|setClipSpeed|doctor) echo ok ;;
  clipSpeed) echo 1.5 ;;
  clipWallpaper) echo on ;;
  video) echo none ;;
  sting) echo /home/u/Videos/door.mp4 ;;
  *) echo "" ;;
esac
SH
chmod +x "$T/bin/kaizian-shell"
echo '{"design":"aurora","boot":"follow","bootApplying":true,"bootPhase":"password","bootPhaseTarget":"snapshot:aurora","bootPhaseError":"","bootPhaseAt":1790000000000,"bootResync":false}' >"$T/lock-status"
is "status alone, with the phase and the rebuild switch" '["password","snapshot:aurora",true,false]' \
  "$(om lockscreen status | jq -c '[.bootPhase, .bootPhaseTarget, .bootApplying, .bootResync]')"
is "the whole page carries it too" '["password","Aurora"]' \
  "$(om lockscreen state | jq -c '[.status.bootPhase, .designs[0].name]')"
is "the clip speed, the clip as wallpaper, no Motion video and the unlock clip" '[1.5,true,"","/home/u/Videos/door.mp4"]' \
  "$(om lockscreen state | jq -c '[.clipSpeed, .clipWallpaper, .video, .sting]')"
om lockscreen install-multimedia
is "the multimedia module installs in a terminal, then the shell restarts" \
  "kaizian-pkg-add qml6-module-qtmultimedia && kaizian restart shell" "$(launched)"
rm -f "$T/lock-calls"
for c in "setFido2Enabled off" "setClipSpeed 2" "doctor" "setMenuEntry on" "setFaceStart wake" "setLanguage da"; do
  # shellcheck disable=SC2086
  KAIZIAN_SETTINGS_WRITE=1 om lockscreen call $c >/dev/null 2>&1
done
is "the security key, clip speed and install check go through; menu entry, face and language are gone" \
  "setFido2Enabled off|setClipSpeed 2|doctor" "$(paste -sd'|' "$T/lock-calls")"
echo '{"design":"aurora","boot":"follow","bootApplying":false,"bootPhase":"failed","bootPhaseTarget":"snapshot:aurora","bootPhaseError":"The password dialog was dismissed.","bootPhaseAt":1790000000000}' >"$T/lock-status"
is "a failure and its reason" '["failed","The password dialog was dismissed."]' \
  "$(om lockscreen status | jq -c '[.bootPhase, .bootPhaseError]')"
echo 'locked' >"$T/lock-status"
is "the stock lock's status is no status" '{"available":false}' "$(om lockscreen status)"
rm -f "$T/lock-calls"
KAIZIAN_SETTINGS_WRITE=1 om lockscreen call useBoot follow >/dev/null
KAIZIAN_SETTINGS_WRITE=1 om lockscreen call setBootResync off >/dev/null
KAIZIAN_SETTINGS_WRITE=1 om lockscreen call noteBootSnapshotFailed x >/dev/null 2>&1
KAIZIAN_SETTINGS_WRITE=1 om lockscreen call status >/dev/null 2>&1
is "useBoot and setBootResync go through, the service's own calls do not" "useBoot follow|setBootResync off" \
  "$(paste -sd'|' "$T/lock-calls")"
stub kaizian-shell 'exit 1'

echo "== Watches end with the window"
# The window starts each watch as `setpriv --pdeathsig TERM bash settings-helper <x> watch`
# (watchCommand in SettingsBackend.qml); here a bash stands in for the window. What the
# watches start is stubbed by a sleep that would outlive the test: pactl subscribe, gdbus
# monitor, inotifywait. Every process of the watch's tree must be gone once the window is
# killed (SIGKILL), once the window closes it (TERM to the helper), and, a little later,
# once the helper itself is killed with SIGKILL, which no trap hears.
mkdir -p "$T/watchbin"
for s in pactl gdbus inotifywait; do
  printf '#!/bin/bash\ncase "$1" in subscribe | monitor | -q | -mq) exec sleep 600 ;; esac\nexit 1\n' >"$T/watchbin/$s"
done
printf '#!/bin/bash\nexit 1\n' >"$T/watchbin/powerprofilesctl"
chmod +x "$T/watchbin"/*
tree_of() { local child; for child in $(pgrep -P "$1"); do echo "$child"; tree_of "$child"; done; }
alive() { local pid n=0; for pid in $1; do kill -0 "$pid" 2>/dev/null && n=$((n + 1)); done; echo "$n"; }
watch_env=(env -i PATH="$T/watchbin:$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" TMPDIR="$T/tmp" XDG_RUNTIME_DIR="$T/run"
  LANG=C.UTF-8 KAIZIAN_PATH="$T/kaizian")
mkdir -p "$T/home/.config/kaizian" "$T/home/.local/state/kaizian"
# <watch> <how the window goes: kill-window | close | kill-helper>: how many of its processes are left.
# Timed by what the processes do, not by sleeps: the tree is taken once it has stopped
# growing, and the processes get up to 15 seconds to go, which a loaded machine needs.
watch_left() {
  local window helper pids="" last="" i
  "${watch_env[@]}" bash -c 'setpriv --pdeathsig TERM "$@" >/dev/null 2>&1 & wait' _ bash "$APP/bin/settings-helper" "$1" watch 2>/dev/null &
  window=$!
  for i in {1..100}; do
    helper=$(pgrep -P "$window" | head -n1)
    [[ -n $helper ]] && pids="$helper $(tree_of "$helper" | sort -n | tr '\n' ' ')"
    [[ -n $helper && $pids == "$last" ]] && ((i > 5)) && break
    last=$pids
    sleep 0.3
  done
  case $2 in
    kill-window) kill -KILL "$window" ;;
    close) kill -TERM "$helper" ;;
    kill-helper) kill -KILL "$helper" ;;
  esac
  for i in {1..150}; do (( $(alive "$pids") == 0 )) && break; sleep 0.1; done
  kill -KILL "$window" 2>/dev/null; wait "$window" 2>/dev/null
  echo "$(wc -w <<<"$pids") $(alive "$pids")"
}
# The window's half, which needs a display to run: every watch goes through watchCommand,
# and watchCommand starts it under the parent-death signal.
is "the window starts its watches through watchCommand" "0 3" \
  "$(cat "$APP"/Settings*.qml | grep -cE 'helperPath, "[a-z]+", "watch"') $(cat "$APP"/Settings*.qml | grep -c 'command: root.watchCommand("[a-z]*")')"
is "and watchCommand under setpriv --pdeathsig TERM" 1 \
  "$(cat "$APP"/Settings*.qml | grep -c 'return \["setpriv", "--pdeathsig", "TERM", "bash", root.helperPath, name, "watch"\]')"
if command -v setpriv >/dev/null 2>&1; then
  for w in state audio power; do
    for how in kill-window close kill-helper; do
      read -r started left <<<"$(watch_left "$w" "$how")"
      is "$w watch, $how: its $started processes are gone" "0" "$left"
    done
  done
else
  echo "skip  setpriv is not installed"
fi

echo "== Migration 0021: Settings' files take its own name"
mh="$T/mighome"; mc="$mh/.config"; mk="$T/migpath"
mkdir -p "$mc/kaizian" "$mc/hypr" "$mh/.cache/kaizian/omacontrol" "$mh/.local/state/omacontrol" "$mk"
echo '{"hypr":{"gaps-in":8}}' >"$mc/kaizian/omacontrol.json"
printf -- '-- Generated by Kaizian Settings (omacontrol:managed) — do not edit by hand.\nkaizian_titlebars = { buttons = "left" }\n' >"$mc/hypr/omacontrol.lua"
printf 'require("hypr.looknfeel")\n\n-- Load settings written by Kaizian Settings (omacontrol:managed).\nrequire("hypr.omacontrol")\n-- my omacontrol notes stay\n' >"$mc/hypr/hyprland.lua"
printf 'hl.config({ general = { gaps_in = 5 } })\n\n-- >>> omacontrol settings >>>\nhl.config({\n  general = {\n    border_size = 3,\n  },\n})\n-- <<< omacontrol settings <<<\n' >"$mc/hypr/looknfeel.lua"
printf 'o.bind("SUPER + A", "Mine", "a")\n-- >>> omacontrol bindings (generated; edit them in Kaizian Settings)\nhl.unbind("SUPER + B")\n-- <<< omacontrol bindings\n' >"$mc/hypr/bindings.lua"
printf -- '-- omacontrol: the internal panel\nhl.monitor({ output = "eDP-1", scale = 1.5 })  -- omacontrol\n' >"$mc/hypr/monitors.lua"
git -C "$APP/../.." show dev:files/defaults/hypr/kaizian-titlebars.lua >"$mc/hypr/kaizian-titlebars.lua" 2>/dev/null \
  || sed 's/in kaizian-settings[.]lua:/in omacontrol.lua:/' "$APP/../../files/defaults/hypr/kaizian-titlebars.lua" >"$mc/hypr/kaizian-titlebars.lua"
echo old >"$mc/hypr/input.lua.omacontrol.bak"; echo old >"$mh/.XCompose.omacontrol.bak"
echo '{}' >"$mh/.cache/kaizian/omacontrol/apps.json"; echo log >"$mh/.local/state/omacontrol/migrate.log"
mig() { env -i PATH="$T/bin:/usr/bin:/bin" HOME="$mh" XDG_CONFIG_HOME="$mh/.config" XDG_DATA_HOME="$mh/.local/share" XDG_STATE_HOME="$mh/.local/state" XDG_RUNTIME_DIR="$T/run" XDG_CACHE_HOME="$mh/.cache" KAIZIAN_PATH="$mk" bash -euo pipefail "$APP/../../base/migrations/0021.sh" >/dev/null 2>&1; }
mig; is "without the Settings package that reads the new names: it waits (75), nothing moved" "75 yes" \
  "$? $([[ -f $mc/kaizian/omacontrol.json && ! -e $mc/kaizian/settings.json ]] && echo yes)"
mkdir -p "$mk/settings/bin"; touch "$mk/settings/bin/settings-helper"
mig; is "with it: done" 0 "$?"
is "the store, the generated file and the cache moved; the old migrate log gone" "yes" \
  "$([[ -f $mc/kaizian/settings.json && ! -e $mc/kaizian/omacontrol.json && -f $mc/hypr/kaizian-settings.lua && ! -e $mc/hypr/omacontrol.lua \
       && -f $mh/.cache/kaizian/settings/apps.json && ! -e $mh/.cache/kaizian/omacontrol && ! -e $mh/.local/state/omacontrol ]] && echo yes)"
is "hyprland.lua requires the new file; the user's own line keeps its words" \
  '1 1 0 1' "$(grep -c 'require("hypr.kaizian-settings")' "$mc/hypr/hyprland.lua") $(grep -c '(kaizian-settings:managed)' "$mc/hypr/hyprland.lua") $(grep -c 'hypr.omacontrol' "$mc/hypr/hyprland.lua") $(grep -c 'my omacontrol notes stay' "$mc/hypr/hyprland.lua")"
is "the markers in looknfeel, bindings and monitors, and nothing else" '0 2 2 2 1' \
  "$(cat "$mc"/hypr/{looknfeel,bindings,monitors}.lua | grep -c omacontrol) $(grep -c 'kaizian-settings' "$mc/hypr/looknfeel.lua") $(grep -c 'kaizian-settings bindings' "$mc/hypr/bindings.lua") $(grep -c 'kaizian-settings' "$mc/hypr/monitors.lua") $(grep -c 'gaps_in = 5' "$mc/hypr/looknfeel.lua")"
is "the shipped kaizian-titlebars.lua copy is the new one" same \
  "$(cmp -s "$mc/hypr/kaizian-titlebars.lua" "$APP/../../files/defaults/hypr/kaizian-titlebars.lua" && echo same)"
is "the first-touch copies renamed" "old old" "$(cat "$mc/hypr/input.lua.kaizian-settings.bak" "$mh/.XCompose.kaizian-settings.bak" | tr '\n' ' ' | sed 's/ $//')"
if command -v luac >/dev/null 2>&1; then
  is "every Lua file still compiles" "" "$(for f in "$mc"/hypr/*.lua; do luac -p "$f" >/dev/null 2>&1 || echo "$f"; done)"
fi
cp "$mc/hypr/looknfeel.lua" "$T/looknfeel.migrated"; mig
is "run again: nothing changes" "0 same" "$? $(cmp -s "$mc/hypr/looknfeel.lua" "$T/looknfeel.migrated" && echo same)"

echo "== Usage: whichever agent's collector is installed"
for p in claude grok update; do
  stub "kaizian-agent-usage-$p" '[[ ${1:-} == --force ]] && { echo "$0 forced" >>'"'$T/usage-calls'"'; exit 0; }; echo "{\"name\":\"$(basename "$0")\",\"ready\":true}"'
done
stub kaizian-default-agent 'echo grok'
is "the default agent's own collector, and every one installed but update" '["grok","kaizian-agent-usage-grok",["claude","grok"]]' \
  "$(om usage poll | jq -c '[.provider, .name, .available]')"
stub kaizian-default-agent 'echo amp'
is "an agent with no collector: the first one installed" claude "$(om usage poll | jq -r .provider)"
om usage refresh grok; om usage refresh update 2>/dev/null; om usage refresh ../x 2>/dev/null
is "refresh: a collector that is installed, nothing else" "kaizian-agent-usage-grok forced" "$(sed "s#^$T/bin/##" "$T/usage-calls" 2>/dev/null)"
rm -f "$T"/bin/kaizian-agent-usage-* "$T/usage-calls"; stub kaizian-default-agent 'exit 1'

echo "== Theme Sync: GTK and the rest; no Qt/KDE framework"
for t in qt-kde kde; do
  om themesync framework "$t" on >/dev/null 2>&1; is "framework $t is refused" 2 "$?"
done

echo "== The windows' change handlers name properties they declare"
# A handler left behind by a renamed property binds to nothing of the window's (or to one of
# Item's own, as onStateChanged did) and never runs, without a word in the log.
bad=""
# Settings' window declares its own and inherits SettingsBackend's.
for w in "$APP/SettingsWindow.qml" "$APP/SettingsBackend.qml" "$APP/../welcome/WelcomeWindow.qml"; do
  declared=("$w"); [[ $w == */Settings*.qml ]] && declared=("$APP/SettingsWindow.qml" "$APP/SettingsBackend.qml")
  while read -r name; do
    prop="$(tr '[:upper:]' '[:lower:]' <<<"${name:0:1}")${name:1}"
    cat "${declared[@]}" | grep -qE "^  (readonly )?(required )?property [a-z]+ $prop\b" || bad+=" ${w##*/}:on${name}Changed"
  done < <(sed -nE 's/^  on([A-Z][A-Za-z0-9]*)Changed:.*/\1/p' "$w")
done
is "every on<Property>Changed has its property" "" "$bad"

echo "== Removed, and not coming back"
for c in "news poll" "plugin directory-fetch x"; do
  # shellcheck disable=SC2086
  om $c >/dev/null 2>"$T/err"; is "'$c' is gone" yes "$(grep -qE 'usage|unknown' "$T/err" && echo yes)"
done
# Bracketed so that the same search over this directory does not find itself.
is "no upstream or other-distribution references" "" "$(grep -rnE \
  'omarchy[.]org|omarchy[p]lugins|pac[n]ew|pac[m]an|make[p]kg|mkinit[c]pio|systemd[-]boot|sb[c]tl|\b[A]rch\b|\b[A]UR\b|/etc/kaizian[-]image|is-active [s]shd|"[r]c"|"[e]dge"|37[s]ignals|Base[c]amp|omarchy-([v]ersion|[c]hannel|[u]pdate|[s]napshot)\b' "$APP")"
bad=""
for f in "$APP/bin/settings-helper" "$APP/kaizian-settings" "$APP"/lib/*.sh "$APP"/tests/*.sh; do bash -n "$f" || bad+=" $f"; done
is "every script parses" "" "$bad"

echo
echo "$((count - fails)) of $count passed"
((fails == 0))
