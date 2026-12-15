#!/usr/bin/env bash
# Packs what extras/build.sh built (out/extras/<piece>: root/, DEPENDS, VERSION, SETCAP) into
# Debian packages, named and versioned by debs/extras.list, beside debs/build.sh's packages in
# out/debs, so debs/promote.sh and debs/publish.sh carry them to installed machines. Needs only
# dpkg-deb; nothing is rebuilt.
#
#   debs/pack-extras.sh [piece...]     (default: every piece in debs/extras.list that was built)
#
# Each package gets the files of root/ (owned by root), Depends from DEPENDS, a postinst that
# sets the file capabilities SETCAP lists, and the same provenance fields as debs/build.sh's
# (Kaizian-Git-Commit, Kaizian-Git-Branch), so promote.sh accepts it.
#
# Environment: KAIZIAN_EXTRAS_OUT (default out/extras), KAIZIAN_DEBS_OUT (default out/debs),
# KAIZIAN_GIT_COMMIT and KAIZIAN_GIT_BRANCH for a tree synced without .git.
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
EXTRAS=${KAIZIAN_EXTRAS_OUT:-$REPO/out/extras}
OUT=${KAIZIAN_DEBS_OUT:-$REPO/out/debs}
LIST=$REPO/debs/extras.list
MAINTAINER="Kaizian Maintainers <maintainers@kaizian.invalid>"
die() { echo "pack-extras: $*" >&2; exit 1; }
command -v dpkg-deb >/dev/null || die "needs dpkg-deb"
# shellcheck source=manifest.sh
. "$REPO/debs/manifest.sh"

if [[ -z ${KAIZIAN_GIT_COMMIT:-} ]]; then
    KAIZIAN_GIT_COMMIT=$(git -C "$REPO" rev-parse HEAD 2>/dev/null) || die "no git here: set KAIZIAN_GIT_COMMIT and KAIZIAN_GIT_BRANCH"
    KAIZIAN_GIT_BRANCH=$(git -C "$REPO" rev-parse --abbrev-ref HEAD)
    # promote.sh refuses a package from uncommitted recipes or lists.
    [[ -z $(git -C "$REPO" status --porcelain -- extras debs) ]] || KAIZIAN_GIT_COMMIT+=-dirty
fi
[[ $KAIZIAN_GIT_COMMIT =~ ^[0-9a-f]{40}(-dirty)?$ && -n ${KAIZIAN_GIT_BRANCH:-} ]] || die "KAIZIAN_GIT_COMMIT must be a full commit, with KAIZIAN_GIT_BRANCH"

# pack <piece> <package> <rev> <section> <description>
pack() {
    local piece=$1 pkg=$2 rev=$3 section=$4 desc=$5
    local src=$EXTRAS/$piece work stage ver arch deps size file caps deb
    [[ -d $src/root && -s $src/VERSION ]] || die "$piece was not built (no $src/root or VERSION): run extras/build.sh $piece"
    ver=$(<"$src/VERSION")-0kaizian$rev
    work=$(mktemp -d); stage=$work/$pkg
    cp -a "$src/root" "$stage"
    chmod -R u+rwX,go+rX,go-w "$stage"
    find "$stage" -type d -empty -delete
    [[ -z $(find "$stage" -path "$stage/usr/local*" -print -quit) ]] || die "$piece installs into /usr/local, which a package must not"
    arch=all
    [[ -z $(find "$stage" -type f -exec file {} + 2>/dev/null | grep -m1 ELF) ]] || arch=amd64
    deps=$( { [[ -s $src/DEPENDS ]] && cat "$src/DEPENDS"; [[ -s $src/SETCAP ]] && echo libcap2-bin; true; } | tr ' ' '\n' | sed '/^$/d' | sort -u | paste -sd, | sed 's/,/, /g')
    size=$(du -sk --apparent-size "$stage" | cut -f1)
    install -d -m 0755 "$stage/DEBIAN"
    {
        echo "Package: $pkg"
        echo "Version: $ver"
        echo "Architecture: $arch"
        echo "Maintainer: $MAINTAINER"
        echo "Installed-Size: $size"
        [[ -n $deps ]] && echo "Depends: $deps"
        echo "Section: $section"
        echo "Priority: optional"
        echo "Kaizian-Git-Commit: $KAIZIAN_GIT_COMMIT"
        echo "Kaizian-Git-Branch: $KAIZIAN_GIT_BRANCH"
        echo "Kaizian-Extras-Piece: $piece"
        echo "Description: $desc"
        echo " Built for Debian 13 by Kaizian's extras/build.sh from the pinned upstream release."
    } > "$stage/DEBIAN/control"
    if [[ -s $src/SETCAP ]]; then
        {
            echo "#!/bin/sh"
            echo "set -e"
            echo "# File capabilities the program needs (extras/build.sh SETCAP)."
            echo 'if [ "$1" = configure ]; then'
            while read -r file caps; do
                [[ -f $stage/$file ]] || die "$piece: SETCAP names /$file, which root/ lacks"
                echo "    setcap $caps /$file || echo \"$pkg: could not set $caps on /$file\" >&2"
            done < "$src/SETCAP"
            echo "fi"
        } > "$stage/DEBIAN/postinst"
        chmod 0755 "$stage/DEBIAN/postinst"
    fi
    deb=$work/${pkg}_${ver}_$arch.deb
    dpkg-deb --root-owner-group -Zxz --build "$stage" "$deb" >/dev/null
    rm -f "$OUT/${pkg}"_*.deb
    install -m 0644 "$deb" "$OUT/"
    rm -rf "$work"
    printf '  %-22s %-26s %-6s %s\n' "$pkg" "$ver" "$arch" "${deps:0:60}"
}

want=("$@")
mkdir -p "$OUT"
n=0
while read -r piece pkg rev section desc; do
    [[ -z $piece || $piece == \#* ]] && continue
    if ((${#want[@]})); then
        [[ " ${want[*]} " == *" $piece "* ]] || continue
    elif [[ ! -d $EXTRAS/$piece/root ]]; then
        echo "  (not built: $piece)"; continue
    fi
    pack "$piece" "$pkg" "$rev" "$section" "$desc"
    n=$((n + 1))
done < "$LIST"
for piece in "${want[@]}"; do grep -q "^$piece " "$LIST" || die "$piece is not in $LIST"; done
((n)) || die "nothing packed"
(cd "$OUT" && manifest)
echo "== $n packages in $OUT"
cat "$OUT/ABI.env"
