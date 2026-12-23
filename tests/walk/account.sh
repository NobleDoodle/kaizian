# shellcheck shell=bash
# The account's settings the walks change, snapshotted before a walk and put back after it, so
# the account ends as it began whatever the walk did between: Kaizian's and Hyprland's config
# and state, the themed apps' files, the terminals' configs, the user's systemd units (a
# dictation choice masks or enables one), and the default apps and terminal. Sourced by run.sh
# (around every action), sway-walk.sh and settings-walk.sh (around the whole walk).
walk_here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
walk_account_dirs=(.config/kaizian .config/hypr .config/gtk-3.0 .config/gtk-4.0 .config/fontconfig
    .config/alacritty .config/foot .config/ghostty .config/kitty .config/tmux .config/systemd/user
    .local/state/kaizian)
walk_account_files=(.config/mimeapps.list .config/xdg-terminals.list)

# account_snapshot <folder>: copies them into <folder>, which is emptied first.
account_snapshot() {
    local snap=$1 d f
    rm -rf "$snap"; mkdir -p "$snap"
    for d in "${walk_account_dirs[@]}"; do
        [[ -d $HOME/$d ]] && mkdir -p "$snap/$d" && cp -a "$HOME/$d/." "$snap/$d/"
    done
    for f in "${walk_account_files[@]}"; do
        [[ -e $HOME/$f ]] && mkdir -p "$snap/${f%/*}" && cp -a "$HOME/$f" "$snap/$f"
    done
    return 0
}

# account_restore <folder> <log>: puts them back. A folder through restore.py (never emptied, as
# Hyprland and the shell watch them); a folder the walk made goes; a file is replaced whole.
account_restore() {
    local snap=$1 log=$2 d f dirs=()
    for d in "${walk_account_dirs[@]}"; do
        if [[ -d $snap/$d ]]; then dirs+=("$d"); elif [[ -d $HOME/$d ]]; then rm -rf "${HOME:?}/$d"; fi
    done
    ((${#dirs[@]})) && timeout 60 python3 -I "$walk_here/restore.py" "$snap" "$HOME" "${dirs[@]}" >>"$log" 2>&1
    for f in "${walk_account_files[@]}"; do
        if [[ -e $snap/$f ]]; then
            cmp -s "$snap/$f" "$HOME/$f" || { cp -a "$snap/$f" "$HOME/$f.walk-restore" && mv -f "$HOME/$f.walk-restore" "$HOME/$f"; }
        else
            rm -f "${HOME:?}/$f"
        fi
    done
    systemctl --user daemon-reload >/dev/null 2>&1 || true
}
