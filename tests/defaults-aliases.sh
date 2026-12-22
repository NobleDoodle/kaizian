#!/usr/bin/env bash
# The shells' aliases are three hand-kept lists (base/default/bash/aliases, files/shell/
# kaizian.fish, files/shell/kaizian.zsh): each defines the same names. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
names() { # <file> <sed expression>: the alias names it defines, sorted, one line
    sed -nE "$2" "$1" | sort -u | paste -sd' '
}
bash_names=$(names "$REPO/base/default/bash/aliases" "s/^[[:space:]]*alias ([^=]+)=.*/\\1/p")
fish_names=$(names "$REPO/files/shell/kaizian.fish" "s/^[[:space:]]*alias ([^ ]+) .*/\\1/p")
zsh_names=$(names "$REPO/files/shell/kaizian.zsh" "s/^[[:space:]]*alias ([^=]+)=.*/\\1/p")
failures=0
same() { # <shell> <its names>
    if [[ $2 == "$bash_names" ]]; then echo "ok    $1 defines bash's aliases"
    else
        echo "FAIL  $1's aliases differ from bash's" >&2
        echo "      bash: $bash_names" >&2; echo "      $1: $2" >&2
        failures=$((failures + 1))
    fi
}
same fish "$fish_names"
same zsh "$zsh_names"
(( $(wc -w <<<"$bash_names") > 20 )) || { echo "FAIL  bash's aliases were not read" >&2; failures=$((failures + 1)); }
echo "defaults-aliases: $failures failure(s)"
(( failures == 0 ))
