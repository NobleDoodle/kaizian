# shellcheck shell=bash
# What the build scripts share: the container engine and provenance stamps from git. Sourced
# with REPO set to the checkout and die defined.

# The container engine, one convention for every build script: PODMAN, a command split into
# words (default rootless podman; "sudo podman" or docker work too).
podman_given=${PODMAN:-}
PODMAN=${PODMAN:-podman}
read -ra podman <<<"$PODMAN"
# container_owner -> the uid:gid that, inside a container, is the caller outside: root under
# rootless podman (it maps the caller to root), the caller's own ids under sudo or docker.
container_owner() {
    if [[ ${podman[0]##*/} == podman ]] && ((EUID != 0)); then echo 0:0; else echo "$(id -u):$(id -g)"; fi
}
# privileged_engine: sets podman for the image and ISO builds, whose chroots need device nodes,
# which rootless podman cannot make: PODMAN if set, else docker for a user in the docker group
# (a build host without sudo), else podman, through sudo unless root.
privileged_engine() {
    if [[ -n $podman_given ]]; then return; fi
    if ((EUID != 0)) && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        podman=(docker)
    elif ((EUID != 0)); then
        podman=(sudo podman); echo "Using podman through sudo (set PODMAN to choose another engine)." >&2
    else
        podman=(podman)
    fi
    command -v "${podman[-1]}" >/dev/null 2>&1 || die "needs podman or docker"
}
#
# A package records the commit of its own inputs (Kaizian-Git-Commit), never the commit or
# branch the build ran from, so a rebuild of an unchanged package is the same file, which
# the archive already holds (debs/promote.sh refuses a version whose bytes changed).

# built_packages -> the names of every package Kaizian builds, one per line: its own
# (debs/own.list), the others of debs/build.sh (the pinned ones and the MacBook8,1's drivers),
# and the extras (debs/extras.list).
built_packages() {
    sed 's/#.*//' "$REPO/debs/own.list" | awk 'NF { print $1 }'
    printf '%s\n' kaizian-hyprbars kaizian-quickshell kaizian-archive-keyring \
        kaizian-macbook8-1-speakers-dkms kaizian-facetimehd-dkms
    awk '!/^#/ && NF { print $2 }' "$REPO/debs/extras.list"
}

# stamp_of <git log arguments> -> "<YYYYMMDDhhmmss>.<shortsha> <epoch> <commit>" of the last
# commit git log picks (UTC). The time keeps two builds of one day in order: by the hash alone
# a later one could sort lower, and apt would never offer it.
stamp_of() {
    local h
    h=$(TZ=UTC git -C "$REPO" log -1 --format='%cd %ct %H' --date=format-local:%Y%m%d%H%M%S "$@")
    [[ -n $h ]] || die "no commit matches: $*"
    set -- $h
    echo "$1.${3:0:7} $2 $3"
}
# stamp <path...> -> the same, for the last commit touching the paths
stamp() { stamp_of -- "$@"; }

# pinned_commit <prefix> <recipe folder> [<other pin prefix>] -> the commit a package built
# from pinned upstream sources records (hyprbars, quickshell, the keyring): the last change to
# the lines of versions.env its version is made of (<prefix>_UPSTREAM, _DATE, _COMMIT, _REV).
# Its version comes from those lines alone, so a change to its recipe (patches included) or to
# its other pins (<prefix>_*, <other pin prefix>_*: the Hyprland it is built for, the key) that
# is not followed by one of them would put other bytes under the same version: refused, with
# what to raise.
pinned_commit() {
    local prefix=$1 recipe=$2 version c
    read -r _ _ version < <(stamp_of -G "^${prefix}_(UPSTREAM|DATE|COMMIT|REV)=" -- debs/versions.env)
    for c in "$(stamp_of -G "^(${prefix}|${3:-$prefix})_" -- debs/versions.env)" "$(stamp "$recipe")"; do
        c=${c##* }
        git -C "$REPO" merge-base --is-ancestor "$c" "$version" ||
            die "$recipe or its pins changed in ${c:0:7}, after its version: raise ${prefix}_REV in debs/versions.env"
    done
    echo "$version"
}

# piece_commit <piece> [path...] -> the commit an extras package records: the last change to
# the piece's pin in extras/build.sh, its line in debs/extras.list, or the paths (the sources
# of a piece built from this checkout).
piece_commit() {
    local piece=$1 newest=0 commit="" e c; shift
    while read -r e c; do
        ((e > newest)) && { newest=$e; commit=$c; }
    done < <(
        git -C "$REPO" log -1 --format='%ct %H' -G "\"${piece}[|]" -- extras/build.sh
        git -C "$REPO" log -1 --format='%ct %H' -G "^$piece " -- debs/extras.list
        (($#)) && git -C "$REPO" log -1 --format='%ct %H' -- "$@"
        true
    )
    [[ -n $commit ]] || die "no commit pins $piece (extras/build.sh, debs/extras.list)"
    echo "$commit"
}
