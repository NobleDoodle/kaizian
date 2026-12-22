#!/bin/bash
# Check an install of this plugin and say what to do about anything wrong.
#   doctor.sh           the checks, one line each, with the fix under a failure
#   doctor.sh --fix     the same, then the fix that is safe to do unasked: a
#                       second copy of the plugin is moved out of the plugins
#                       folder (to ~/.local/share/kaizian/lockscreen-backups,
#                       never deleted)
#
# Runs on its own, not through the shell: the problem it is most often needed
# for is something else answering `kaizian-shell lock`, and then nothing this
# plugin registers can be reached that way. Without --fix it only reads;
# nothing here needs root.
set -uo pipefail

FIX=0
case "${1:-}" in
  --fix) FIX=1 ;;
  "") ;;
  *) echo "usage: doctor.sh [--fix]" >&2; exit 2 ;;
esac

ID="org.kaizian.lockscreen"
PLUGINS="$HOME/.config/kaizian/plugins"
SHELL_JSON="$HOME/.config/kaizian/shell.json"
HERE="$(cd "$(dirname "$(realpath "$0")")/.." && pwd)"

problems=0
ok() { printf '  \033[32mok\033[0m    %s\n' "$1"; }
warn() { printf '  \033[33mnote\033[0m  %s\n' "$1"; }
fail() {
  problems=$((problems + 1))
  printf '  \033[31mfix\033[0m   %s\n' "$1"
  shift
  local line
  for line in "$@"; do printf '          %s\n' "$line"; done
}

version="unknown"
if command -v jq >/dev/null 2>&1 && [[ -f $HERE/manifest.json ]]; then
  version="$(jq -r '.version // "unknown"' "$HERE/manifest.json" 2>/dev/null)"
fi
echo "Lockscreen Settings $version ($HERE)"
echo

# --- Which lock is in charge -------------------------------------------------
echo "Lock service"

plugin_state=""
if command -v kaizian >/dev/null 2>&1; then
  plugin_state="$(kaizian plugin list 2>/dev/null | awk -v id="$ID" '$1 == id { print $2 }')"
fi

# Nothing else locks the screen: without this plugin enabled, nothing does.
case "$plugin_state" in
  enabled) ok "the plugin is enabled" ;;
  "") fail "nothing locks the screen: the plugin is not installed where Kaizian looks for it" \
        "kaizian-pkg-add kaizian-plugins && kaizian restart shell" ;;
  *) fail "nothing locks the screen: the plugin is $plugin_state" "kaizian plugin enable $ID && kaizian restart shell" ;;
esac

# A third-party lock screen made to replace Kaizian's lock (clonedFrom
# kaizian.lock) registers the same `lock` IPC target, and whichever loads
# first keeps it.
rivals=()
if command -v jq >/dev/null 2>&1; then
  mapfile -t rivals < <(timeout 5 kaizian-shell shell listPlugins 2>/dev/null \
    | jq -r --arg id "$ID" '.[]? | select(.enabled == true and .clonedFrom == "kaizian.lock" and .id != $id) | .id' 2>/dev/null)
fi
if (( ${#rivals[@]} > 0 )); then
  fail "another lock screen plugin is enabled too: ${rivals[*]}" \
       "Only one of them gets kaizian-shell lock. Keep one, e.g.:" \
       "kaizian plugin disable ${rivals[0]} && kaizian restart shell"
fi

answer="$(timeout 5 kaizian-shell lock status 2>&1 || true)"
if [[ $answer == \{* && $answer == *'"wakeGraceMs"'* ]]; then
  ok "kaizian-shell lock is answered by this plugin"
elif (( ${#rivals[@]} > 0 )) && [[ $answer == \{* || $answer == *"Function not found"* ]]; then
  fail "kaizian-shell lock is answered by ${rivals[0]}, not this plugin (see above)"
elif [[ $answer == \{* || $answer == *"Function not found"* ]]; then
  fail "kaizian-shell lock is answered by something other than this plugin" \
       "kaizian restart shell; if this line is still here afterwards, include this whole report in an issue."
elif [[ $answer == *"Target not found"* ]]; then
  fail "no lock service is loaded at all" \
       "The shell log says why: journalctl --user -b | grep -i lockscreen" \
       "kaizian plugin validate $HERE"
else
  warn "could not ask the running shell (${answer:-no answer}); is kaizian-shell running?"
fi

others=()
if [[ -d $PLUGINS ]]; then
  while IFS= read -r manifest; do
    dir="$(dirname "$manifest")"
    [[ $(realpath "$dir") == "$(realpath "$HERE")" ]] && continue
    grep -q "\"id\"[[:space:]]*:[[:space:]]*\"$ID\"" "$manifest" 2>/dev/null && others+=("$dir")
  done < <(find "$PLUGINS" -mindepth 2 -maxdepth 2 -name manifest.json 2>/dev/null)
fi
if (( ${#others[@]} == 0 )); then
  ok "no second copy of the plugin under $PLUGINS"
else
  fail "another copy with the same id may load instead of this one:" "${others[@]}" \
       "Move it out of $PLUGINS (a backup belongs anywhere else), then: kaizian restart shell"        "--fix moves it to ${XDG_DATA_HOME:-$HOME/.local/share}/kaizian/lockscreen-backups"
fi

# --- Packages ----------------------------------------------------------------
echo
echo "Packages"

if dpkg -s qml6-module-qtmultimedia >/dev/null 2>&1; then
  ok "qml6-module-qtmultimedia (video designs, clip designs, the unlock clip)"
else
  fail "qml6-module-qtmultimedia is missing: video designs fall back to Classic" \
       "kaizian-pkg-add qml6-module-qtmultimedia && kaizian restart shell"
fi

wallpaper="$(readlink -f "${XDG_STATE_HOME:-$HOME/.local/state}/kaizian/current/background" 2>/dev/null || true)"
if dpkg -s qt6-image-formats-plugins >/dev/null 2>&1; then
  ok "qt6-image-formats-plugins (WebP wallpapers)"
elif [[ ${wallpaper,,} == *.webp ]]; then
  fail "qt6-image-formats-plugins is missing and your wallpaper is WebP: designs show the theme color instead" \
       "kaizian-pkg-add qt6-image-formats-plugins && kaizian restart shell"
else
  warn "qt6-image-formats-plugins is not installed; only needed for a WebP wallpaper"
fi

# --- Sign-in -----------------------------------------------------------------
echo
echo "Sign-in"

if [[ -f /etc/pam.d/kaizian-lock-password ]]; then
  ok "password (/etc/pam.d/kaizian-lock-password)"
else
  fail "/etc/pam.d/kaizian-lock-password is missing: the lock screen refuses to lock without it" \
       "It ships with Kaizian; kaizian update puts it back."
fi

if [[ -f /etc/pam.d/kaizian-lock-fido2 ]]; then
  ok "security key (/etc/pam.d/kaizian-lock-fido2)"
else
  warn "no security key service; bash $HERE/extras/setup-fido2.sh adds one after enrolling a key"
fi

if command -v fprintd-list >/dev/null 2>&1; then
  ok "fingerprint reader software is installed"
fi

if (( FIX )); then
  echo
  echo "Fixing"
  fixed=0
  if (( ${#others[@]} > 0 )); then
    dest="${XDG_DATA_HOME:-$HOME/.local/share}/kaizian/lockscreen-backups"
    mkdir -p -- "$dest"
    moved=0
    for dir in "${others[@]}"; do
      # Only what the check found: a directory right under the plugins folder.
      [[ $(dirname "$dir") == "$PLUGINS" && -d $dir && ! -L $dir ]] || continue
      name="$(basename "$dir")"
      if [[ -e $dest/$name ]]; then
        warn "left $dir where it is: $dest/$name already exists"
        continue
      fi
      if mv -- "$dir" "$dest/$name"; then
        ok "moved $dir to $dest/"
        moved=$((moved + 1))
      fi
    done
    if (( moved > 0 )); then
      fixed=$((fixed + 1))
      echo "          kaizian restart shell  loads the copy that is left"
    fi
  fi
  problems=$((problems - fixed))
  (( problems < 0 )) && problems=0
fi

echo
if (( problems == 0 )); then
  echo "Nothing to fix."
else
  echo "$problems thing(s) to fix, see above."
fi
exit $(( problems > 0 ? 1 : 0 ))
