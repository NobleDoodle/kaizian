#!/usr/bin/env bash
# Names the extras pieces a range of commits changed, for CI's package build: a piece whose pin
# in extras/build.sh (version, source or checksum) or whose line in debs/extras.list (package
# name, revision, section, description) differs between BASE and HEAD, or that is new, and a
# piece built from this checkout (repo:) whose sources changed: its version follows them. Only
# pieces debs/extras.list packs are named. Prints one name per line; nothing when none changed.
#
#   debs/ci-pieces.sh BASE HEAD
#
# Only changed pieces are rebuilt: the archive refuses a second, different file under a version
# it already has, so rebuilding an unchanged piece would make it unpromotable.
set -Eeuo pipefail
base=${1:?usage: ci-pieces.sh BASE HEAD} head=${2:?usage: ci-pieces.sh BASE HEAD}
cd "$(dirname "${BASH_SOURCE[0]}")/.."

pins() {    # pins <rev>: "name|version|source|pin" lines of extras/build.sh's PIECES at <rev>
    git show "$1:extras/build.sh" 2>/dev/null | sed -nE 's/^[[:space:]]*"([a-z0-9][a-z0-9-]*\|[^"]*)"[[:space:]]*$/\1/p' | sort
}
listed() {  # listed <rev>: debs/extras.list's lines at <rev>, comments and blanks dropped
    git show "$1:debs/extras.list" 2>/dev/null | sed -E '/^[[:space:]]*(#|$)/d' | tr -s ' ' | sort
}

# A base that is all zeros (a new branch) or not in this clone: treat every piece as changed.
if [[ $base =~ ^0+$ ]] || ! git cat-file -e "$base^{commit}" 2>/dev/null; then base=$(git hash-object -t tree /dev/null); fi

packed=$(listed "$head" | cut -d' ' -f1)
# repo_changed: the repo: pieces at HEAD whose paths (their pin field, under their folder) changed.
repo_changed() {
    local name src pin p paths
    while IFS='|' read -r name _ src pin; do
        [[ $src == repo:* ]] || continue
        paths=(); for p in $pin; do paths+=("${src#repo:}/$p"); done
        git diff --quiet "$base" "$head" -- "${paths[@]}" || echo "$name"
    done < <(pins "$head")
}

{
    comm -13 <(pins "$base") <(pins "$head") | cut -d'|' -f1
    comm -13 <(listed "$base") <(listed "$head") | cut -d' ' -f1
    repo_changed
} | sort -u | grep -Fxf <(echo "$packed") || true
