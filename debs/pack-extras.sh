#!/usr/bin/env bash
# Packs what extras/build.sh built (out/extras/<piece>: root/, DEPENDS, VERSION, SETCAP) into
# Debian packages, named and versioned by debs/extras.list, beside debs/build.sh's packages in
# out/debs, so debs/promote.sh and debs/publish.sh carry them to installed machines. Needs only
# dpkg-deb; nothing is rebuilt.
#
#   debs/pack-extras.sh [piece...]     (default: every piece in debs/extras.list that was built)
#
# Each package gets the files of root/ (owned by root), Depends from DEPENDS, a postinst that
# sets the file capabilities SETCAP lists, and Kaizian-Git-Commit as debs/build.sh's do: the
# last commit that changed the piece (extras/build.sh --commit), so promote.sh accepts it and a
# repack of an unchanged piece is the same file.
#
# Environment: KAIZIAN_EXTRAS_OUT (default out/extras), KAIZIAN_DEBS_OUT (default out/debs).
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

git -C "$REPO" rev-parse -q --verify HEAD >/dev/null || die "no git history here: pack from a clone"
# promote.sh refuses a package from uncommitted recipes or lists (<commit>-dirty).
dirty=""
[[ -z $(git -C "$REPO" status --porcelain -- extras debs) ]] || dirty=-dirty

# pack <piece> <package> <rev> <section> <description>
pack() {
    local piece=$1 pkg=$2 rev=$3 section=$4 desc=$5
    local src=$EXTRAS/$piece work stage ver arch deps size file caps deb commit
    [[ -d $src/root && -s $src/VERSION ]] || die "$piece was not built (no $src/root or VERSION): run extras/build.sh $piece"
    ver=$(bash "$REPO/extras/build.sh" --version "$piece")
    [[ $(<"$src/VERSION") == "$ver" ]] || die "$piece was built at $(<"$src/VERSION"), not this checkout's $ver: run extras/build.sh $piece"
    ver+=-0kaizian$rev
    commit=$(bash "$REPO/extras/build.sh" --commit "$piece")$dirty
    work=$(mktemp -d); stage=$work/$pkg
    cp -a "$src/root" "$stage"
    chmod -R u+rwX,go+rX,go-w "$stage"
    find "$stage" -type d -empty -delete
    [[ -z $(find "$stage" -path "$stage/usr/local*" -print -quit) ]] || die "$piece installs into /usr/local, which a package must not"
    arch=all
    [[ -z $(grep -m1 ELF < <(find "$stage" -type f -exec file {} + 2>/dev/null)) ]] || arch=amd64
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
        echo "Kaizian-Git-Commit: $commit"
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
