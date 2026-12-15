# shellcheck shell=bash
# The tree's files as the image takes them: what git tracks, without iso/, any tests/ folder
# and the branding sources. image/build.sh copies these into the image; debs/build.sh builds
# Kaizian's packages from the same set and debs/check-apps.sh checks against it, so build
# output git ignores (a compiled helper, __pycache__) or a test folder reaches neither.

tree_files() {   # tree_files <repo>: the paths, NUL-separated
    git -C "$1" rev-parse --git-dir >/dev/null 2>&1 ||
        { echo "$1 is not a git checkout: the files git tracks are what goes in" >&2; return 1; }
    git -C "$1" ls-files -z -- . ':(exclude)iso' ':(exclude,glob)**/tests/**' ':(exclude,glob)branding/*-source.*' |
        while IFS= read -r -d '' f; do
            if [[ -e $1/$f || -L $1/$f ]]; then printf '%s\0' "$f"; fi
        done
}

tree_export() {   # tree_export <repo> <dest>: a copy of those files, modes kept
    mkdir -p "$2"
    tree_files "$1" > "$2.list" || return 1
    tar -C "$1" --null -T "$2.list" -cf - | tar -C "$2" -xpf -
    rm -f "$2.list"
}
