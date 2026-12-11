# Kaizian's fish setup: what Omarchy's bash setup ($KAIZIAN_PATH/default/bash) gives bash,
# for fish: the environment, mise, the starship prompt, zoxide, fzf and the same aliases.
# Loaded from ~/.config/fish/conf.d/kaizian.fish; put your own in ~/.config/fish/config.fish.

set -q KAIZIAN_PATH; or set -gx KAIZIAN_PATH /usr/share/kaizian
set -q OMARCHY_PATH; or set -gx OMARCHY_PATH $KAIZIAN_PATH   # for plugins written for upstream (compat shim)
fish_add_path --global --append $HOME/.local/bin
set -q EDITOR; or set -gx EDITOR "kaizian-launch-editor --inline"
set -gx SUDO_EDITOR $EDITOR
set -q BROWSER; or set -gx BROWSER kaizian-launch-browser
set -gx BAT_THEME ansi
set -gx MANROFFOPT -c
set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"

status is-interactive; or exit

set -g fish_greeting ""

if command -q mise
    mise activate fish | source
end
# Omarchy's agent accounts wrap the agent commands: their folder goes first, after mise.
if test -d $HOME/.local/state/kaizian/agent-accounts/bin
    fish_add_path --global --move --prepend $HOME/.local/state/kaizian/agent-accounts/bin
end
if test "$TERM" != dumb; and command -q starship
    starship init fish | source
end
if command -q fzf
    fzf --fish 2>/dev/null | source
end

# Aliases, as Omarchy's bash has them ($KAIZIAN_PATH/default/bash/aliases).
if command -q eza
    alias ls 'eza -lh --group-directories-first --icons=auto'
    alias lsa 'ls -a'
    alias lt 'eza --tree --level=2 --long --icons --git'
    alias lta 'lt -a'
end
if test "$TERM" = xterm-kitty
    alias ff "fzf --preview 'case \$(file --mime-type -b {}) in image/*) kitty icat --clear --transfer-mode=memory --stdin=no --place=\${FZF_PREVIEW_COLUMNS}x\${FZF_PREVIEW_LINES}@0x0 {} ;; *) bat --style=numbers --color=always {} ;; esac'"
else
    alias ff "fzf --preview 'bat --style=numbers --color=always {}'"
end
function eff --description 'Pick a file with fzf and edit it'
    set -l file (ff); and test -n "$file"; and eval $EDITOR (string escape -- $file) $argv
end
function sff --description 'Pick a recent file with fzf and scp it to a destination'
    if test (count $argv) -eq 0
        echo "Usage: sff <destination> (e.g. sff host:/tmp/)"; return 1
    end
    set -l file (find . -type f -printf '%T@\t%p\n' | sort -rn | cut -f2- | ff); and test -n "$file"; and scp $file $argv[1]
end
if command -q zoxide
    zoxide init fish | source
    function zd --description 'cd, or jump with zoxide'
        if test (count $argv) -eq 0
            builtin cd ~
        else if test -d "$argv[1]"
            builtin cd $argv[1]
        else
            z $argv; or begin; echo "Error: Directory not found"; return 1; end
            printf "\U000F17A9 "; pwd
        end
    end
    alias cd zd
end
function open --description 'Open with the default application'
    xdg-open $argv >/dev/null 2>&1 &
    disown 2>/dev/null
end
alias .. 'cd ..'
alias ... 'cd ../..'
alias .... 'cd ../../..'
alias a 'kaizian-agent --inline'
alias c 'opencode --auto'
alias cx 'printf "\033[2J\033[3J\033[H"; and claude --permission-mode auto'
alias cy 'codex --approve-for-me'
alias ca 'agy --dangerously-skip-permissions'
alias d docker
alias r rails
alias t 'tmux attach; or tmux new -s Work'
alias h herdr
alias ic 'tdl c'
alias ix 'tdl cx'
alias icx 'tdl c cx'
alias mup 'MISE_MINIMUM_RELEASE_AGE=0 mise up'
function n --description 'nvim, in the current folder without arguments'
    if test (count $argv) -eq 0
        command nvim .
    else
        command nvim $argv
    end
end
alias g git
alias gcm 'git commit -m'
alias gcam 'git commit -a -m'
alias gcad 'git commit -a --amend'
