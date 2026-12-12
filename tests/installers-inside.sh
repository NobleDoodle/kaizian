#!/usr/bin/env bash
# Runs inside the throwaway container tests/installers-test.sh starts (as root): every
# default-app installer, as an ordinary user with sudo, then checks what it left.
#   installers-inside.sh <group...>     groups: browsers files terminals editors shells agents dictation
# Results: one "PASS|FAIL|SKIP <group>/<option>: detail" line each in /results/summary.txt,
# each installer's output in /results/<group>-<option>.log.
set -uo pipefail
export DEBIAN_FRONTEND=noninteractive
U=kztest H=/home/kztest
KAIZIAN=/usr/share/kaizian
mkdir -p /results; : > /results/summary.txt

id "$U" >/dev/null 2>&1 || useradd -m -s /bin/bash "$U"
echo "$U ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/zz-kztest; chmod 0440 /etc/sudoers.d/zz-kztest

as_user() {   # as_user <command...>: the user's login environment, no display
    runuser -u "$U" -- env -i HOME="$H" USER="$U" LOGNAME="$U" SHELL=/bin/bash LANG=C.UTF-8 TERM=xterm-256color \
        KAIZIAN_PATH="$KAIZIAN" PATH="$H/.local/bin:$KAIZIAN/bin:/usr/local/bin:/usr/bin:/bin:/usr/local/sbin:/usr/sbin:/sbin" \
        XDG_RUNTIME_DIR=/tmp/xdg-$U timeout 1200 "$@"
}
mkdir -p -m 0700 /tmp/xdg-$U; chown "$U" /tmp/xdg-$U
# As the image build does once its apt work is done (chroot/desktop.sh desktop_wire).
/usr/local/sbin/kaizian-browser-wrap --all

# ONLY="opt ..." runs just those options (all groups' options share the one list).
want() { [[ -z ${ONLY:-} || " $ONLY " == *" $1 "* ]]; }

result() {   # result <PASS|FAIL|SKIP> <case> <detail>
    printf '%-4s %s: %s\n' "$1" "$2" "$3" | tee -a /results/summary.txt
}

apt_clean() {   # apt update without warnings: no conflicting or broken sources
    local out; out=$(apt-get update 2>&1)
    if grep -qE '^(W|E):' <<<"$out"; then grep -E '^(W|E):' <<<"$out" | head -3 | tr '\n' ' '; return 1; fi
}

run_case() {   # run_case <group/option> <command...>
    local c=$1; shift
    "$@" > "/results/${c//\//-}.log" 2>&1
}

browsers() {
    local b cmd desktop out flags
    # option | command | desktop file | flags file Kaizian writes (- for none)
    for b in "chromium|chromium|chromium.desktop|chromium-flags.conf" \
             "chrome|google-chrome-stable|google-chrome.desktop|chrome-flags.conf" \
             "brave|brave-browser|brave-browser.desktop|brave-flags.conf" \
             "brave-origin|brave-origin|brave-origin.desktop|brave-origin-flags.conf" \
             "edge|microsoft-edge-stable|microsoft-edge.desktop|microsoft-edge-stable-flags.conf" \
             "firefox|firefox|firefox.desktop|-" \
             "zen|zen-browser|zen.desktop|-" \
             "ladybird|ladybird|org.ladybird.Ladybird.desktop|-" \
             "vivaldi|vivaldi-stable|vivaldi-stable.desktop|-"; do
        IFS='|' read -r opt cmd desktop flags <<<"$b"
        want "$opt" || continue
        run_case "browsers/$opt" as_user kaizian-install-browser "$opt"
        if ! as_user bash -c "command -v $cmd" >/dev/null; then
            result FAIL "browsers/$opt" "no $cmd after kaizian-install-browser ($(tail -2 "/results/browsers-$opt.log" | tr '\n' ' '))"; continue
        fi
        [[ -f /usr/share/applications/$desktop ]] || { result FAIL "browsers/$opt" "no $desktop"; continue; }
        as_user kaizian-default-browser "$opt" >> "/results/browsers-$opt.log" 2>&1
        out=$(as_user kaizian-default-browser 2>&1)
        [[ $out == "$opt" ]] || { result FAIL "browsers/$opt" "default reads '$out' after setting it"; continue; }
        if [[ $flags != - ]]; then
            if ! grep -qF -- "$flags" "$(readlink -f /usr/bin/$cmd)" && ! grep -qF -- "$flags" /usr/bin/$cmd; then
                result FAIL "browsers/$opt" "its launcher ignores ~/.config/$flags"; continue
            fi
        fi
        out=$(apt_clean) || { result FAIL "browsers/$opt" "apt sources: $out"; continue; }
        result PASS "browsers/$opt" "$cmd $(as_user timeout 30 $cmd --version 2>/dev/null | head -1 | cut -c1-60)"
    done
}

files() {
    local f opt cmd desktop dbus_exec portal out
    for f in "nautilus|nautilus|org.gnome.Nautilus.desktop|/usr/bin/nautilus --gapplication-service|gtk" \
             "flea|flea|com.thisisgm.flea.desktop|/usr/lib/flea/flea-filemanager1|flea;gtk" \
             "dolphin|dolphin|org.kde.dolphin.desktop|/usr/bin/dolphin --daemon|gtk" \
             "strata|strata|io.github.lgse.Strata.desktop|/usr/bin/strata --gapplication-service|strata;gtk" \
             "yazi|yazi|yazi.desktop|/usr/share/kaizian/yazi-filemanager1|gtk"; do
        IFS='|' read -r opt cmd desktop dbus_exec portal <<<"$f"
        want "$opt" || continue
        run_case "files/$opt" as_user env KAIZIAN_DEFAULT_FILES_NO_SESSION=1 kaizian-default-files --install "$opt"
        if ! as_user bash -c "command -v $cmd" >/dev/null; then
            result FAIL "files/$opt" "no $cmd after kaizian-default-files ($(tail -2 "/results/files-$opt.log" | tr '\n' ' '))"; continue
        fi
        [[ -f /usr/share/applications/$desktop ]] || { result FAIL "files/$opt" "no $desktop"; continue; }
        out=$(as_user kaizian-default-files 2>&1)
        [[ $out == "$opt" ]] || { result FAIL "files/$opt" "default reads '$out' after setting it"; continue; }
        grep -qxF "Exec=$dbus_exec" "$H/.local/share/dbus-1/services/org.freedesktop.FileManager1.service" 2>/dev/null ||
            { result FAIL "files/$opt" "FileManager1.service Exec is not '$dbus_exec'"; continue; }
        grep -qxF "org.freedesktop.impl.portal.FileChooser=$portal" "$H/.config/xdg-desktop-portal/hyprland-portals.conf" 2>/dev/null ||
            { result FAIL "files/$opt" "hyprland-portals.conf FileChooser is not '$portal'"; continue; }
        out=$(apt_clean) || { result FAIL "files/$opt" "apt sources: $out"; continue; }
        result PASS "files/$opt" "$cmd"
    done
}

terminals() {
    local t desktop first
    for t in "alacritty|Alacritty.desktop" "foot|foot.desktop" "ghostty|com.mitchellh.ghostty.desktop" "kitty|kitty.desktop"; do
        IFS='|' read -r opt desktop <<<"$t"
        want "$opt" || continue
        run_case "terminals/$opt" as_user kaizian-install-terminal "$opt"
        as_user bash -c "command -v $opt" >/dev/null || { result FAIL "terminals/$opt" "no $opt ($(tail -2 "/results/terminals-$opt.log" | tr '\n' ' '))"; continue; }
        first=$(grep -vE '^\s*(#|$)' "$H/.config/xdg-terminals.list" 2>/dev/null | head -1)
        [[ $first == "$desktop" ]] || { result FAIL "terminals/$opt" "xdg-terminals.list starts with '$first'"; continue; }
        [[ -f /usr/share/applications/$desktop || -f $H/.local/share/applications/$desktop ]] ||
            { result FAIL "terminals/$opt" "no $desktop"; continue; }
        result PASS "terminals/$opt" "$(as_user timeout 20 $opt --version 2>/dev/null | head -1 | cut -c1-60)"
    done
}

editors() {
    local e cmd got
    for e in "plain|plain" "code|code" "cursor|cursor" "zed|zed" "sublime_text|subl" "helix|helix" "vim|vim" "emacs|emacs" "nvim|nvim"; do
        IFS='|' read -r opt cmd <<<"$e"
        want "$opt" || continue
        run_case "editors/$opt" as_user kaizian-default-editor --install "$opt"
        as_user bash -c "command -v $cmd" >/dev/null || { result FAIL "editors/$opt" "no $cmd ($(tail -2 "/results/editors-$opt.log" | tr '\n' ' '))"; continue; }
        got=$(as_user kaizian-default-editor 2>&1)
        [[ $got == "$cmd" || $got == "$opt" ]] || { result FAIL "editors/$opt" "default reads '$got'"; continue; }
        out=$(apt_clean) || { result FAIL "editors/$opt" "apt sources: $out"; continue; }
        result PASS "editors/$opt" "$cmd"
    done
}

shells() {
    local s path
    for s in fish zsh bash; do
        want "$s" || continue
        run_case "shells/$s" as_user kaizian-default-shell --install "$s"
        path=$(getent passwd "$U" | cut -d: -f7)
        [[ ${path##*/} == "$s" ]] || { result FAIL "shells/$s" "login shell is $path ($(tail -2 "/results/shells-$s.log" | tr '\n' ' '))"; continue; }
        case $s in
        fish) out=$(as_user fish -i -c 'functions -q zd; and echo zd; type -q starship; and echo starship' 2>&1) ;;
        zsh)  out=$(as_user zsh -i -c 'whence -w zd; whence starship_precmd >/dev/null && echo starship' 2>&1) ;;
        # In a pseudo-terminal (script), as a terminal starts it: an interactive bash with no
        # terminal at all doesn't get as far as ~/.bashrc here.
        bash) out=$(runuser -u "$U" -- env -i HOME="$H" USER="$U" TERM=xterm PATH="$KAIZIAN/bin:/usr/local/bin:/usr/bin:/bin" \
                  script -qec "bash -i -c 'type -t zd'" /dev/null </dev/null 2>&1) ;;
        esac
        [[ $out == *zd* || ($s == bash && $out == *function*) ]] || { result FAIL "shells/$s" "Kaizian's setup did not load: ${out:0:200}"; continue; }
        result PASS "shells/$s" "$path: $(tr '\n' ' ' <<<"$out")"
    done
}

agents() {
    local a
    for a in omp opencode ori claude codex grok agy copilot crush cursor-agent muse kimi qwen dsh mcode freebuff kilo devin amp; do
        want "$a" || continue
        run_case "agents/$a" as_user kaizian-install-ai-cli "$a"
        if as_user kaizian-install-ai-cli --check "$a" >/dev/null 2>&1; then
            result PASS "agents/$a" "installed"
        else
            result FAIL "agents/$a" "$(tail -2 "/results/agents-$a.log" | tr '\n' ' ' | cut -c1-200)"
        fi
    done
    # Pi installs through the default-agent command (patch 19), as Welcome and the menu do.
    if want pi; then
    run_case "agents/pi" as_user kaizian-default-agent --install pi
    if as_user bash -c 'command -v pi' >/dev/null; then result PASS "agents/pi" "installed"
    else result FAIL "agents/pi" "$(tail -2 /results/agents-pi.log | tr '\n' ' ' | cut -c1-200)"; fi
    fi
    result SKIP "agents/hermes" "Hermes runs from upstream's Hermes desktop app, not on Kaizian yet"
    for a in openclaw; do
        want "$a" || continue
        run_case "agents/$a" as_user "kaizian-install-$a-cli" --now
        # Its own --check also passes when there is no seed to install from, so the runtime
        # itself must run.
        if as_user "kaizian-install-$a-cli" --check >/dev/null 2>&1 && as_user "$H/.openclaw/bin/openclaw" --version >/dev/null 2>&1; then
            result PASS "agents/$a" "installed ($(as_user "$H/.openclaw/bin/openclaw" --version 2>/dev/null | head -1))"
        else result FAIL "agents/$a" "$(tail -2 "/results/agents-$a.log" | tr '\n' ' ' | cut -c1-200)"; fi
    done
    result PASS "agents/local" "nothing to install"
}

dictation() {
    if as_user bash -c 'command -v voxtype' >/dev/null; then result PASS "dictation/voxtype" "in the image"
    else result FAIL "dictation/voxtype" "voxtype missing"; fi
    run_case "dictation/hex" as_user kaizian-pkg-add hex-bin
    if as_user bash -c 'command -v hex' >/dev/null; then result PASS "dictation/hex" "hex installed (its model download and service need a session)"
    else result FAIL "dictation/hex" "$(tail -2 /results/dictation-hex.log | tr '\n' ' ')"; fi
    result SKIP "dictation/superwhisper" "proprietary: Kaizian dictates with Voxtype and Hex"
}

for g in "${@:-browsers files terminals editors shells dictation agents}"; do
    for g2 in $g; do
        echo "== $g2"
        "$g2"
    done
done
echo "== summary"
cat /results/summary.txt
chown -R "$(stat -c %u /results)" /results 2>/dev/null || true
