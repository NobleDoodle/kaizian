#!/usr/bin/env bash
# The Try Kaizian live session's rules (iso/LIVE-SESSION.md), without booting one:
# kaizian-live-session itself, every command that refuses there, the shutdown confirmation,
# Welcome's live walk and the menu rows' `when`, with the live marker in a scratch root
# (KAIZIAN_ROOT) and stand-ins on PATH for everything that would reach the system. Nothing on
# this machine is read beyond the repository, or changed.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d) || exit 1
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T"/{bin,root,home,run} && chmod 700 "$T/run"
fails=0 count=0
is() { # <what> <expected> <actual>
    count=$((count + 1))
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; fails=$((fails + 1)); fi
}
stub() { printf '#!/bin/bash\n%s\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
# What a stand-in was asked to do, one line per call.
calls() { cat "$T/calls" 2>/dev/null; rm -f "$T/calls"; }
for c in sudo pkexec apt-get snapper systemd-run gum notify-send kaizian-notification-send; do
    stub "$c" "echo \"$c \$*\" >> '$T/calls'; exit 0"
done
# The commands under test and what they call of Kaizian's own, from the repository.
for c in kaizian-live-session kaizian-i18n kaizian-snapshot kaizian-system kaizian-system-factory-restore kaizian-cmd-missing; do
    ln -s "$REPO/base/bin/$c" "$T/bin/$c"
done
for c in kaizian-update kaizian-channel; do ln -s "$REPO/bin/$c" "$T/bin/$c"; done
run() {
    env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T/home" XDG_RUNTIME_DIR="$T/run" USER=tester LANG=C.UTF-8 \
        KAIZIAN_PATH="$REPO/base" KAIZIAN_ROOT="$T/root" KAIZIAN_MEMINFO="$T/meminfo" \
        KAIZIAN_LANGUAGE_FILE="$T/language" "$@"   # leading VAR=value arguments are env's too
}
live_on() { mkdir -p "$T/root/etc/kaizian"; echo "live session" > "$T/root/etc/kaizian/live"; }
live_off() { rm -rf "$T/root/etc/kaizian/live" "$T/root/run"; }
mem() { printf 'MemTotal:       %s kB\n' "$1" > "$T/meminfo"; }

echo "== kaizian-live-session: what a live session is"
live_off
run kaizian-live-session; is "an installed system is not live" 1 "$?"
live_on
run kaizian-live-session check; is "the marker /etc/kaizian/live makes it live" 0 "$?"
live_off; mkdir -p "$T/root/run/live/medium"
run kaizian-live-session check; is "live-boot's /run/live/medium makes it live" 0 "$?"
live_off
run kaizian-live-session bogus 2>/dev/null; is "an unknown word is a usage error" 2 "$?"

echo "== kaizian-live-session: refusals, the notice and memory"
out=$(run kaizian-live-session refuse update 2>&1); code=$?
is "installed: no refusal, no words" "1 " "$code $out"
live_on
for what in factory-restore snapshots channel update; do
    out=$(run kaizian-live-session refuse "$what" 2>&1 >/dev/null); code=$?
    is "live: $what is refused with the reason and the way to install" "0 2 yes" \
        "$code $(wc -l <<<"$out") $([[ $out == *"live session"* && $out == *"Install Kaizian"* ]] && echo yes)"
done
run kaizian-live-session refuse everything 2>/dev/null; is "live: an unknown refusal is a usage error" 2 "$?"
is "the notice says changes are lost at shutdown" "yes" \
    "$([[ $(run kaizian-live-session notice) == *"lost at shutdown"* ]] && echo yes)"
mem 3700000   # 3.5 GiB and a little: no warning (a 4 GiB machine shows about 3.8)
out=$(run kaizian-live-session memory); is "3.53 GiB: no memory warning" "1 " "$? $out"
mem 3600000
out=$(run kaizian-live-session memory); is "3.43 GiB: warned, as 3 GiB, slow, install for full speed" \
    "0 This computer has 3 GiB of memory: the live session may be slow. Install Kaizian for full speed." "$? $out"
mem 1900000
is "1.8 GiB reads as 2 GiB" "yes" "$([[ $(run kaizian-live-session memory) == *" 2 GiB "* ]] && echo yes)"
echo de > "$T/language"
is "in German, from the catalog" "yes" "$([[ $(run kaizian-live-session notice) == *"Live-Sitzung"* ]] && echo yes)"
rm -f "$T/language"; mem 16000000

echo "== The commands refuse in a live session"
live_on
out=$(run kaizian-update --check); is "kaizian-update --check: 0 to update, apt not asked (no update notice)" "0 " "$out $(calls)"
out=$(run kaizian-update --yes 2>&1); code=$?
is "kaizian-update: refused, nothing run" "1 yes " "$code $([[ $out == *"Updates do not work"* ]] && echo yes) $(calls)"
out=$(run kaizian-channel set test 2>&1); code=$?
is "kaizian-channel set: refused, the channel file untouched" "1 yes no" \
    "$code $([[ $out == *"release channel"* ]] && echo yes) $([[ -e $T/root/etc/kaizian/channel ]] && echo yes || echo no)"
is "kaizian-channel current still answers" stable "$(run kaizian-channel current)"
run SUITE=trixie kaizian-channel write dev
is "kaizian-channel write (the image build) still works" dev "$(run kaizian-channel current)"
rm -f "$T/root/etc/kaizian/channel"; rm -rf "$T/root/etc/apt"
for sub in create restore; do
    out=$(run kaizian-snapshot "$sub" 1 2>&1); code=$?
    is "kaizian-snapshot $sub: refused, snapper and sudo not run" "1 yes " "$code $([[ $out == *"Snapshots do not work"* ]] && echo yes) $(calls)"
done
out=$(run kaizian-snapshot list); is "kaizian-snapshot list still answers (empty)" "0 " "$? $out"
out=$(run kaizian-system-factory-restore 2>&1); code=$?
is "Factory Restore: refused before it asks anything" "1 yes " "$code $([[ $out == *"Factory Restore does not work"* ]] && echo yes) $(calls)"
for f in files/kaizian-factory-restore files/kaizian-snapshot-restore; do
    is "$f checks for a live session first thing as root" yes \
        "$(awk '/EUID == 0/ { root = NR } /kaizian-live-session check/ && root && NR == root + 2 { print "yes" }' "$REPO/$f")"
done

echo "== Leaving a live session asks once"
# The menu's picker: answers what $CHOICE says, and notes that it was asked.
stub kaizian-menu-select "echo \"kaizian-menu-select \$1\" >> '$T/calls'; [[ -n \${CHOICE:-} ]] || exit 1; printf '%s\n' \"\$CHOICE\""
live_on
run "CHOICE=Keep Trying" kaizian-system shutdown
is "live, Keep Trying: asked, nothing shut down" "kaizian-menu-select Shut down?" "$(calls)"
run CHOICE= kaizian-system reboot
is "live, the picker dismissed: nothing rebooted" "kaizian-menu-select Reboot?" "$(calls)"
run "CHOICE=Shutdown"$'\t'"Everything from this live session is lost." kaizian-system shutdown
is "live, Shutdown: asked, then the session exits" "yes yes" \
    "$(calls | awk '/^kaizian-menu-select/ { a = "yes" } /^systemd-run .* shutdown --execute$/ { b = "yes" } END { print a, b }')"
run kaizian-system logout
is "live, logout: not asked (the session's changes stay in memory)" "yes" "$(grep -q '^kaizian-menu-select' <<<"$(calls)" || echo yes)"
live_off
run kaizian-system shutdown
is "installed: not asked, the session exits" "systemd-run" "$(calls | cut -d' ' -f1)"

echo "== Welcome's walk"
ws() { run "$@" bash "$REPO/apps/welcome/bin/welcome-state" ${WS_ARG:-}; }
is "installed: not live (the walk without the live page)" '{"live":false}' "$(WS_ARG=steps ws)"
live_on
is "live: said at once, before the window shows" '{"live":true}' "$(WS_ARG=steps ws)"
is "live: the full state says the same, with the notice, and still reads every page's state" 'true true true' \
    "$(ws | jq -r '[.live, (.notice | test("lost at shutdown")), (.agent.installed | has("claude"))] | map(tostring) | join(" ")')"
mem 2000000
is "live with 1.9 GiB: the memory warning is on the page" true "$(ws | jq '.memory | test("GiB of memory")')"
mem 16000000
# The pages: the entries of allSteps, not the layout presets above them.
pages=$(awk '/readonly property var allSteps:/ { on = 1; next } on && /^  \]/ { exit } on && /^    \{ id: "/' "$REPO/apps/welcome/WelcomeWindow.qml")
qml_ids=$(grep -oE 'id: "[a-z]+"' <<<"$pages" | cut -d'"' -f2 | paste -sd' ')
is "the live walk is the live page, then every page an install has (owner, 2026-12-20)" \
    "live welcome layout browser files terminal shell editor media image agent dictation tailscale done" "$qml_ids"
is "the live page is first among the pages, and only shown live" yes \
    "$([[ ${pages%%$'\n'*} == *'id: "live"'*'liveOnly: true'* ]] && echo yes)"
live_off
is "KAIZIAN_WELCOME_LIVE=1 shows the live walk anywhere (for a look)" true \
    "$(WS_ARG=steps ws KAIZIAN_WELCOME_LIVE=1 | jq .live)"

echo "== The menu's rows follow the session"
rows() { # <live|installed>: which of the rows below the menu would show
    python3 -I - "$REPO/base/default/kaizian/kaizian-menu.jsonc" <<'PY' | while IFS=$'\t' read -r id when; do
import json, re, sys
raw = open(sys.argv[1]).read()
menu = json.loads(re.sub(r",(\s*[}\]])", r"\1", "\n".join(l for l in raw.splitlines() if not re.match(r"^\s*//", l))))
for id in ("install-kaizian", "update.install-kaizian", "update.kaizian", "update.channel", "update.kernel",
           "system.snapshots", "system.factory-restore"):
    print(id + "\t" + menu[id]["when"])
PY
        # Only the live part of a row's condition: the rest asks the machine (snapper, kernels).
        cond=${when%% && *}
        run bash -c "$cond" >/dev/null 2>&1 && printf '%s ' "$id"
    done
}
live_on
is "live: Install Kaizian at the top and in Update; no updates, channel, kernel, snapshots or Factory Restore" \
    "install-kaizian update.install-kaizian " "$(rows)"
live_off
is "installed: the install rows hidden, the others asked as before" \
    "update.kaizian update.channel update.kernel system.snapshots system.factory-restore " "$(rows)"

echo "== The sign-in notice wears Kaizian's mark"
# Sent as the image, which a notification card draws before any icon named "kaizian": an
# account's older icon set can hold the upstream maze mark under that name.
is "the notice sends /usr/share/pixmaps/kaizian.png as its image-path hint" yes \
    "$(grep -q -- '--hint=string:image-path:"$mark"' "$REPO/iso/live/kaizian-live-hello" && grep -q '^mark=/usr/share/pixmaps/kaizian.png$' "$REPO/iso/live/kaizian-live-hello" && echo yes)"

echo "== Every string is in every catalog"
keys=$(grep -ohE "live\.[a-zA-Z]+" "$REPO/base/bin/kaizian-live-session" "$REPO/iso/live/kaizian-live-hello" | sort -u)
missing=$(for f in "$REPO"/base/default/i18n/*/cli.json; do
    for k in $keys; do jq -e --arg k "$k" 'has($k)' "$f" >/dev/null || echo "${f#"$REPO"/}: $k"; done
    jq -e '."live.lowMemory" | test("%1")' "$f" >/dev/null || echo "${f#"$REPO"/}: live.lowMemory has no %1"
done)
is "every live.* key the commands use is in all 50 CLI catalogs, %1 kept" "" "$missing"
missing=$(for f in "$REPO"/base/default/i18n/*/menu.json; do
    for k in install-kaizian update.install-kaizian; do jq -e --arg k "$k" '.[$k].label and .[$k].description' "$f" >/dev/null || echo "${f#"$REPO"/}: $k"; done
done)
is "both Install Kaizian rows are in all 50 menu catalogs" "" "$missing"

echo
echo "$((count - fails)) of $count passed"
((fails == 0))
