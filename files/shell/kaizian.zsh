# Kaizian's zsh setup: what Omarchy's bash setup ($KAIZIAN_PATH/default/bash) gives bash,
# for zsh: the environment, history and completion, mise, the starship prompt, zoxide, fzf
# and the same aliases. Sourced from ~/.zshrc; put your own below that line.

: "${KAIZIAN_PATH:=/usr/share/kaizian}"; export KAIZIAN_PATH
: "${OMARCHY_PATH:=$KAIZIAN_PATH}"; export OMARCHY_PATH   # for plugins written for upstream (compat shim)
[[ :$PATH: == *":$HOME/.local/bin:"* ]] || export PATH="$PATH:$HOME/.local/bin"
export EDITOR="${EDITOR:-kaizian-launch-editor --inline}"
export SUDO_EDITOR="$EDITOR"
export BROWSER="${BROWSER:-kaizian-launch-browser}"
export BAT_THEME=ansi
export MANROFFOPT="-c"
export MANPAGER="sh -c 'col -bx | bat -l man -p'"

[[ -o interactive ]] || return 0

HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=32768
SAVEHIST=32768
setopt append_history hist_ignore_all_dups hist_reduce_blanks share_history interactive_comments
autoload -Uz compinit && compinit -d "${XDG_CACHE_HOME:-$HOME/.cache}/zcompdump"
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
bindkey -e
bindkey '^[[A' history-beginning-search-backward
bindkey '^[[B' history-beginning-search-forward

if (( $+commands[mise] )); then
  eval "$(mise activate zsh)"
fi
# Omarchy's agent accounts wrap the agent commands: their folder goes first, after mise.
_kz_accounts=$HOME/.local/state/kaizian/agent-accounts/bin
[[ -d $_kz_accounts ]] && path=($_kz_accounts ${path:#$_kz_accounts})
unset _kz_accounts
if [[ $TERM != dumb ]] && (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi
if (( $+commands[fzf] )); then
  source <(fzf --zsh 2>/dev/null)
fi

# Aliases, as Omarchy's bash has them ($KAIZIAN_PATH/default/bash/aliases).
if (( $+commands[eza] )); then
  alias ls='eza -lh --group-directories-first --icons=auto'
  alias lsa='ls -a'
  alias lt='eza --tree --level=2 --long --icons --git'
  alias lta='lt -a'
fi
if [[ $TERM == xterm-kitty ]]; then
  alias ff="fzf --preview 'case \$(file --mime-type -b {}) in image/*) kitty icat --clear --transfer-mode=memory --stdin=no --place=\${FZF_PREVIEW_COLUMNS}x\${FZF_PREVIEW_LINES}@0x0 {} ;; *) bat --style=numbers --color=always {} ;; esac'"
else
  alias ff="fzf --preview 'bat --style=numbers --color=always {}'"
fi
eff() { local file; file=$(ff) && [[ -n $file ]] && ${=EDITOR} "$file" "$@"; }
sff() { if [ $# -eq 0 ]; then echo "Usage: sff <destination> (e.g. sff host:/tmp/)"; return 1; fi; local file; file=$(find . -type f -printf '%T@\t%p\n' | sort -rn | cut -f2- | ff) && [ -n "$file" ] && scp "$file" "$1"; }
if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh)"
  alias cd="zd"
  zd() {
    if (( $# == 0 )); then
      builtin cd ~ || return
    elif [[ -d $1 ]]; then
      builtin cd "$1" || return
    else
      if ! z "$@"; then
        echo "Error: Directory not found"
        return 1
      fi
      printf "\U000F17A9 "
      pwd
    fi
  }
fi
open() ( xdg-open "$@" >/dev/null 2>&1 & )
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias a='kaizian-agent --inline'
alias c='opencode --auto'
alias cx='printf "\033[2J\033[3J\033[H" && claude --permission-mode auto'
alias cy='codex --approve-for-me'
alias ca='agy --dangerously-skip-permissions'
alias d='docker'
alias r='rails'
alias t='tmux attach || tmux new -s Work'
alias h='herdr'
alias ic='tdl c'
alias ix='tdl cx'
alias icx='tdl c cx'
alias mup='MISE_MINIMUM_RELEASE_AGE=0 mise up'
n() { if [ "$#" -eq 0 ]; then command nvim . ; else command nvim "$@"; fi; }
alias g='git'
alias gcm='git commit -m'
alias gcam='git commit -a -m'
alias gcad='git commit -a --amend'
