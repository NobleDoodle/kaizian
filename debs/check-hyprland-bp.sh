#!/usr/bin/env bash
# Has trixie-backports moved Hyprland past the one out/debs/kaizian-hyprbars was built for?
# If so: finds the matching pins, rebuilds the plugin, checks it (ABI, then loaded into the
# new Hyprland by tests/debs-smoke.sh), and only then replaces out/debs.
#
#   debs/check-hyprland-bp.sh            check, rebuild when needed      (PODMAN: debs/lib.sh)
#   debs/check-hyprland-bp.sh --check    only check: exit 0 up to date, 100 rebuild needed
#
# New pins are written to out/debs/versions.next.env, not to the checkout, so that build is a
# trial promote.sh refuses. Review them, copy them over debs/versions.env, commit, and run
# debs/build.sh hyprbars for the one to promote. debs/systemd/ runs this daily.
set -Eeuo pipefail
die() { echo "check-hyprland-bp.sh: $*" >&2; exit 1; }

# ---- inside the container ----------------------------------------------------------------

if [[ ${1:-} == --inside ]]; then
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get update -qq
    bp=$(apt-cache madison hyprland | awk -F' *[|] *' '$3 ~ /trixie-backports/ {print $2; exit}')
    [[ -n $bp ]] || die "no hyprland in trixie-backports"
    if [[ $2 == version ]]; then echo "$bp"; exit; fi

    # The pins for that version, as versions.env lines.
    apt-get install -y -qq --no-install-recommends ca-certificates curl git jq >/dev/null 2>&1
    cd /tmp
    apt-get download -qq "hyprland-dev=$bp" 2>/dev/null
    dpkg-deb -x hyprland-dev_*.deb dev
    commit=$(sed -n 's/^#define GIT_COMMIT_HASH *"\([0-9a-f]\{40\}\)"$/\1/p' dev/usr/include/*/hyprland/src/version.h)
    [[ -n $commit ]] || die "hyprland-dev $bp does not say which commit it is"
    git clone -q --bare --filter=blob:none "$HYPRBARS_REPO" plugins
    pin=$(git -C plugins show HEAD:hyprpm.toml | sed -n "s/.*\"$commit\", *\"\([0-9a-f]\{40\}\)\".*/\1/p" | head -1)
    [[ -n $pin ]] || die "upstream's hyprpm.toml has no plugin commit for Hyprland $commit ($bp) yet"
    # When this build reached the archive. Not there yet: the live archive, which is as new.
    v=$(jq -rn --arg v "$bp" '$v | @uri')
    seen=$(curl -fsSL "https://snapshot.debian.org/mr/binary/hyprland-dev/$v/binfiles?fileinfo=1" |
        jq -r '[.fileinfo[][] | select(.archive_name == "debian" and (.name | endswith("_amd64.deb"))) | .first_seen] | min // ""') || seen=""
    up=${bp%%[+-]*}
    date=$(TZ=UTC git -C plugins show -s --date=format-local:%Y%m%d --format=%cd "$pin")
    # The same source for another Debian revision still needs a higher package version.
    rev=1
    [[ "$up $pin" != "$HYPRBARS_UPSTREAM $HYPRBARS_COMMIT" ]] || rev=$((HYPRBARS_REV + 1))
    printf '%s\n' "HYPRLAND_BP_VERSION=$bp" "HYPRLAND_COMMIT=$commit" "HYPRLAND_BP_SNAPSHOT=$seen" \
        "HYPRBARS_COMMIT=$pin" "HYPRBARS_UPSTREAM=$up" "HYPRBARS_DATE=$date" "HYPRBARS_REV=$rev"
    exit
fi

# ---- on the host -------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
VERSIONS=$(realpath "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}")
# shellcheck source=versions.env
. "$VERSIONS"
# shellcheck source=lib.sh
. "$REPO/debs/lib.sh"
OUT=$REPO/out/debs
[[ ${1:-} == "" || ${1:-} == --check ]] || die "usage: check-hyprland-bp.sh [--check]"
run() {
    "${podman[@]}" run --rm --network host --memory=2g --memory-swap=2g -v "$REPO/debs":/debs:ro \
        -e HYPRBARS_REPO="$HYPRBARS_REPO" -e HYPRBARS_COMMIT="$HYPRBARS_COMMIT" \
        -e HYPRBARS_UPSTREAM="$HYPRBARS_UPSTREAM" -e HYPRBARS_REV="$HYPRBARS_REV" \
        "$DEBIAN_IMAGE" bash /debs/check-hyprland-bp.sh --inside "$1"
}
built=$([[ ! -f $OUT/ABI.env ]] || sed -n 's/^HYPRLAND_BP_VERSION=//p' "$OUT/ABI.env")
bp=$(run version)
echo "trixie-backports: hyprland $bp"
echo "kaizian-hyprbars: built for ${built:-nothing yet}"
if [[ $bp == "$built" ]]; then echo "up to date"; exit 0; fi
if [[ ${1:-} == --check ]]; then echo "rebuild needed"; exit 100; fi

next=$OUT.next
rm -rf "$next"; mkdir -p "$next" "$OUT"
cp -a "$OUT/." "$next/"
rm -f "$next/versions.next.env"
use=$VERSIONS
if [[ $bp != "$HYPRLAND_BP_VERSION" ]]; then
    use=$next/versions.next.env
    pins=$(run pins)
    cp "$VERSIONS" "$use"
    while IFS='=' read -r k val; do sed -i "s|^$k=.*|$k=$val|" "$use"; done <<<"$pins"
    diff -u "$VERSIONS" "$use" || true
fi
KAIZIAN_VERSIONS=$use KAIZIAN_DEBS_OUT=$next "$REPO/debs/build.sh" hyprbars
"$REPO/tests/debs-smoke.sh" "$next"
rm -rf "$OUT.old"; mv "$OUT" "$OUT.old"; mv "$next" "$OUT"; rm -rf "$OUT.old"
echo "== rebuilt for hyprland $bp in $OUT"
[[ ! -f $OUT/versions.next.env ]] || echo "   new pins: review $OUT/versions.next.env, copy it to debs/versions.env, commit, then debs/build.sh hyprbars"
