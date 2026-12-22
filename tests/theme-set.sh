#!/usr/bin/env bash
# kaizian-theme-set and kaizian-theme-bg-set in a scratch HOME, with a theme of two stills and
# a clip under backgrounds/intros, and the shell, Hyprland and every app retint stubbed: what
# lands in ~/.local/state/kaizian/current and what the shell is asked. Touches nothing of the
# running desktop. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %q\n      got:      %q\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-cmd-desktop.XXXXXX); trap 'rm -rf "$work"' EXIT

# The tree: Kaizian's own commands and templates, and one test theme.
tree=$work/kaizian
mkdir -p "$tree/themes/test-theme/backgrounds/intros"
ln -s "$REPO/base/bin" "$tree/bin"
ln -s "$REPO/base/default" "$tree/default"
ln -s "$REPO/base/lib" "$tree/lib"
cp "$REPO/themes/kaizian/colors.toml" "$tree/themes/test-theme/"
printf 'png-a' >"$tree/themes/test-theme/backgrounds/a.png"
printf 'png-b' >"$tree/themes/test-theme/backgrounds/b.png"
printf 'clip' >"$tree/themes/test-theme/backgrounds/intros/a.mp4"

stubs=$work/bin
mkdir -p "$stubs" "$work/home" "$work/run"
export HOME=$work/home XDG_RUNTIME_DIR=$work/run KAIZIAN_PATH=$tree CALLS=$work/calls \
  KAIZIAN_PACKAGED_THEMES_PATH=$work/none KAIZIAN_THEME_WAIT=1
# Every XDG folder inside the scratch HOME: some commands put files in XDG_DATA_HOME.
export XDG_STATE_HOME=$HOME/.local/state XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share \
  XDG_CACHE_HOME=$HOME/.cache
unset KAIZIAN_THEME_HEADLESS KAIZIAN_THEME_OFFLINE KAIZIAN_THEME_SKIP_BACKGROUND

# The shell answers ok, and ready to a status; every call is logged.
cat >"$stubs/kaizian-shell" <<'SH'
#!/bin/bash
[[ $1 == -q ]] && shift
echo "kaizian-shell $*" >>"$CALLS"
case $2 in
  *Busy | *Status) echo ready ;;
  *) echo ok ;;
esac
SH
cat >"$stubs/hyprctl" <<'SH'
#!/bin/bash
echo "hyprctl $*" >>"$CALLS"
[[ $* == *getoption* ]] && echo '{"bool":true}'
exit 0
SH
retints=$(sed -n '/^visible_theme_commands=(/,/^)/p; /^other_theme_commands=(/,/^)/p' "$REPO/base/bin/kaizian-theme-set" | grep -o 'kaizian-[a-z0-9-]*')
for stub in $retints kaizian-restart-hyprctl kaizian-hook kaizian-theme-bg-cache kaizian-theme-set-herdr-machines \
  kaizian-notification-send owe; do
  printf '#!/bin/bash\necho "%s $*" >>"$CALLS"\n' "$stub" >"$stubs/$stub"
done
chmod +x "$stubs"/*
export PATH="$stubs:$REPO/base/bin:/usr/bin:/bin"
state=$HOME/.local/state/kaizian/current
shell_calls() { grep '^kaizian-shell ' "$CALLS" | cut -d' ' -f2-3; }

# ---- A first switch.
: >"$CALLS"
kaizian-theme-set "Test Theme" </dev/null >"$work/out" 2>&1
is "theme set: exits 0" 0 "$?"
is "theme set: names the theme" test-theme "$(cat "$state/theme.name")"
is "theme set: the theme is in place" yes "$([[ -f $state/theme/colors.toml && ! -e $state/next-theme ]] && echo yes || echo no)"
is "theme set: the first still is the background" "$state/theme/backgrounds/a.png" "$(readlink "$state/background")"
is "theme set: templates rendered" yes "$([[ -n $(find "$state/theme" -newer "$state/theme/colors.toml" -type f -print -quit) ]] && echo yes || echo no)"
is "theme set: the shell gets the ordinary transition, intro clip or not" "shell themeIntroBusy
background prepare
background themeTransition" "$(shell_calls)"
is "theme set: no intro is prepared or played" 0 "$(grep -c -i 'intro\|^owe' <(grep -v themeIntroBusy "$CALLS"))"
is "theme set: every retint ran" "$(wc -w <<<"$retints")" "$(grep -c -F -f <(tr ' ' '\n' <<<"$retints" | sed '/^$/d; s/$/ /') "$CALLS")"
is "theme set: Hyprland reloads with the terminals" 1 "$(grep -c '^kaizian-restart-hyprctl' "$CALLS")"

# ---- The same theme again cycles its background.
: >"$CALLS"
kaizian-theme-set test-theme </dev/null >/dev/null 2>&1
is "theme set again: the next still" "$state/theme/backgrounds/b.png" "$(readlink "$state/background")"

# ---- A still whose name is also a glob pattern is still the one it names.
mkdir -p "$tree/themes/glob-theme/backgrounds"
cp "$tree/themes/test-theme/colors.toml" "$tree/themes/glob-theme/"
printf 'x' >"$tree/themes/glob-theme/backgrounds/x[1].png"
printf 'y' >"$tree/themes/glob-theme/backgrounds/y.png"
kaizian-theme-set glob-theme </dev/null >/dev/null 2>&1
kaizian-theme-set glob-theme </dev/null >/dev/null 2>&1
is "theme set: a still named x[1].png cycles on" "$state/theme/backgrounds/y.png" "$(readlink "$state/background")"

# ---- A background of its own: the shell switches it.
: >"$CALLS"
kaizian-theme-bg-set "$tree/themes/test-theme/backgrounds/a.png" </dev/null >/dev/null 2>&1
is "bg set: the shell is asked to switch" "kaizian-shell shell switchBackground $(realpath "$tree/themes/test-theme/backgrounds/a.png")" "$(grep '^kaizian-shell' "$CALLS")"

# ---- The shell's startup marker: written once a session.
marker=$HOME/.local/state/kaizian/background-intro.session-id
rm -f "$marker"
KAIZIAN_SESSION_ID=one kaizian-theme-bg-boot-intro
is "boot marker: names the session" one "$(cat "$marker")"
KAIZIAN_SESSION_ID=two kaizian-theme-bg-boot-intro
is "boot marker: a new session replaces it" two "$(cat "$marker")"
is "boot marker: takes no arguments" 1 "$(kaizian-theme-bg-boot-intro --resolve-only x 2>/dev/null; echo $?)"

# ---- App icons: the set's icons are drawn and linked; a user's own icon stays.
mkdir -p "$tree/icons/test-set"
printf '<svg/>' >"$tree/icons/test-set/files.svg"
printf '<svg/>' >"$tree/icons/test-set/mail.svg"
printf '#!/bin/bash\necho test-set\n' >"$stubs/kaizian-icons-current"; chmod +x "$stubs/kaizian-icons-current"
links=$HOME/.local/share/icons/hicolor/scalable/apps
mkdir -p "$links"; printf '<svg/>' >"$links/mail.svg"
"$REPO/base/bin/kaizian-theme-set-icons" >/dev/null 2>&1
is "icons: the set's icon is linked" "$state/icons/files.svg" "$(readlink "$links/files.svg")"
is "icons: a user's own icon stays" no "$([[ -L $links/mail.svg ]] && echo yes || echo no)"
rm "$tree/icons/test-set/files.svg"
"$REPO/base/bin/kaizian-theme-set-icons" >/dev/null 2>&1
is "icons: one the set no longer draws goes, link and all" "no no" \
  "$([[ -e $state/icons/files.svg ]] && echo yes || echo no) $([[ -L $links/files.svg ]] && echo yes || echo no)"

if (( failures )); then echo "$failures failure(s)" >&2; exit 1; fi
echo "all ok"
