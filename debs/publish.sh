#!/usr/bin/env bash
# Publishes packages: runs debs/promote.sh on the build host, signs the result on the machine
# that keeps the archive key, checks it with apt, and commits it to the kaizian-pkg checkout
# that GitHub Pages serves. It never pushes: that last step is yours.
#
#   debs/publish.sh build dev | dev test | test stable
#
# Where things are comes from ~/.config/kaizian/publish.env (or KAIZIAN_PUBLISH_CONF):
#   PKG_DIR      the kaizian-pkg checkout here; its apt/ folder is the archive
#   BUILD_HOST   user@host of the build host;  BUILD_OPTS  extra ssh options for it
#   BUILD_DIR    its checkout of this repository, with the built packages in out/debs
#   SIGN_HOST    user@host that keeps the key; SIGN_OPTS   extra ssh options for it
#   VAULT        the encrypted key file there (a tar with PRIVATE-KEY.asc, locked by gpg)
#
# The key never leaves SIGN_HOST: the suites' Release files go there and signatures come back.
set -Eeuo pipefail
die() { echo "publish.sh: $*" >&2; exit 1; }

# ---- on the signing host -----------------------------------------------------------------

if [[ ${1:-} == --sign ]]; then
    umask 077; ulimit -c 0
    dir=$2 vault=$3 fpr=$4
    [[ -r $vault ]] || die "cannot read $vault"
    # In memory. The private key stays locked by the passphrase here too.
    ram=$(mktemp -d /dev/shm/kaizian-sign.XXXXXX)
    trap 'gpgconf --homedir "$ram" --kill all 2>/dev/null || true; rm -rf "$ram"' EXIT
    g() { gpg --homedir "$ram" --batch --yes --quiet --no-tty --pinentry-mode loopback --passphrase-fd 3 "$@" 3< <(printf '%s\n' "$pass"); }
    for try in 1 2 3; do
        read -r -s -p "Passphrase of the archive key: " pass; echo
        if g -o "$ram/key.tar" --decrypt "$vault" 2>/dev/null; then break; fi
        echo "That did not open it."
        ((try < 3)) || die "nothing was signed"
    done
    tar -C "$ram" -xf "$ram/key.tar" ./PRIVATE-KEY.asc
    g --import "$ram/PRIVATE-KEY.asc"
    for rel in "$dir"/*/Release; do
        g --local-user "$fpr" --digest-algo SHA512 --armor --clearsign -o "${rel%/*}/InRelease" "$rel"
        g --local-user "$fpr" --digest-algo SHA512 --armor --detach-sign -o "$rel.gpg" "$rel"
        echo "signed $(basename "${rel%/*}")"
    done
    exit
fi

# ---- here --------------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
(($# == 2)) || die "usage: publish.sh build dev | dev test | test stable"
from=$1 to=${2/#main/stable}
case "$from $to" in "build dev"|"dev test"|"test stable") ;; *) die "only build -> dev, dev -> test and test -> stable are allowed" ;; esac
CONF=${KAIZIAN_PUBLISH_CONF:-$HOME/.config/kaizian/publish.env}
[[ -f $CONF ]] || die "no $CONF (the top of this script says what goes in it)"
BUILD_OPTS="" SIGN_OPTS=""
# shellcheck disable=SC1090
. "$CONF"
for v in PKG_DIR BUILD_HOST BUILD_DIR SIGN_HOST VAULT; do [[ -n ${!v:-} ]] || die "$v is not set in $CONF"; done
. "$REPO/debs/versions.env"
pub=$REPO/debs/recipes/kaizian-archive-keyring/kaizian-archive-keyring.asc

[[ -d $PKG_DIR/.git ]] || die "$PKG_DIR is not a git checkout"
[[ -z $(git -C "$PKG_DIR" status --porcelain) ]] || die "$PKG_DIR has uncommitted changes"
if git -C "$PKG_DIR" rev-parse -q --verify '@{upstream}' >/dev/null 2>&1; then
    git -C "$PKG_DIR" fetch -q
    git -C "$PKG_DIR" merge-base --is-ancestor '@{upstream}' HEAD || die "$PKG_DIR is behind GitHub: pull first"
fi

work=$(mktemp -d)
sdir=""
read -ra bopt <<<"$BUILD_OPTS"; read -ra sopt <<<"$SIGN_OPTS"
sopt+=(-o ControlMaster=auto -o ControlPath="$work/s" -o ControlPersist=10m)     # one login
cleanup() {
    [[ -z $sdir ]] || ssh "${sopt[@]}" "$SIGN_HOST" "rm -rf '$sdir'" || true
    ssh "${sopt[@]}" -O exit "$SIGN_HOST" 2>/dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT
build() { ssh "${bopt[@]}" "$BUILD_HOST" "cd $(printf %q "$BUILD_DIR") && $1"; }
sync() { rsync -a --delete -e "ssh $BUILD_OPTS" "$1" "$2"; }
there=$BUILD_HOST:$BUILD_DIR/out/publish/apt/

echo "== $from -> $to on the build host"
mkdir "$work/apt"
[[ ! -d $PKG_DIR/apt ]] || cp -a "$PKG_DIR/apt/." "$work/apt/"
build "mkdir -p out/publish/apt"
sync "$work/apt/" "$there"
build "KAIZIAN_REPO=\$PWD/out/publish/apt debs/promote.sh $from $to"
sync "$there" "$work/apt/"

echo "== signing on the key's host"
sdir=$(ssh "${sopt[@]}" "$SIGN_HOST" 'mktemp -d /tmp/kaizian-sign.XXXXXX')
[[ $sdir =~ ^/tmp/kaizian-sign\.[A-Za-z0-9]+$ ]] || { sdir=""; die "unexpected answer from $SIGN_HOST"; }
(cd "$work/apt/dists" && tar -cf - */Release) | ssh "${sopt[@]}" "$SIGN_HOST" "tar -C $sdir -xf -"
scp -q "${sopt[@]}" "$REPO/debs/publish.sh" "$SIGN_HOST:$sdir/sign.sh"
ssh -t "${sopt[@]}" "$SIGN_HOST" "bash $sdir/sign.sh --sign $sdir $(printf %q "$VAULT") $KAIZIAN_KEY_FPR"
# Only signatures are taken back, by name.
ssh "${sopt[@]}" "$SIGN_HOST" "cd $sdir && tar -cf - */InRelease */Release.gpg" | tar -C "$work/apt/dists" --no-same-owner -xf -

echo "== checking"
mkdir -m 0700 "$work/gpg"
gpg --homedir "$work/gpg" --batch --quiet --import "$pub"
valid() { gpg --homedir "$work/gpg" --batch --status-fd 1 "$@" 2>/dev/null | grep -q "^\[GNUPG:\] VALIDSIG .* $KAIZIAN_KEY_FPR\$"; }
for rel in "$work"/apt/dists/*/Release; do
    d=${rel%/*}
    valid --verify "$rel.gpg" "$rel" || die "bad signature: $rel.gpg"
    valid --output "$work/signed" --yes --decrypt "$d/InRelease" || die "bad signature: $d/InRelease"
    [[ $(<"$work/signed") == "$(<"$rel")" ]] || die "$d/InRelease signs something other than Release"
done
chmod -R u=rwX,go=rX "$work/apt"
sync "$work/apt/" "$there"
build "tests/archive-test.sh out/publish/apt"

mkdir -p "$PKG_DIR/apt"
rsync -a --delete "$work/apt/" "$PKG_DIR/apt/"
git -C "$PKG_DIR" add -A
git -C "$PKG_DIR" commit -q -m "$to: $(awk -v RS= '{ for (i = 1; i < NF; i++) { if ($i == "Package:") p = $(i + 1); if ($i == "Version:") v = $(i + 1) } printf "%s%s %s", s, p, v; s = ", " }' "$PKG_DIR/apt/dists/trixie-kaizian-$to/main/binary-amd64/Packages")"
git -C "$PKG_DIR" --no-pager log -1 --shortstat --format='== committed %h  %s'
echo
echo "To make it public:  git -C $PKG_DIR push"
