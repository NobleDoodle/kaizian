#!/usr/bin/env bash
# Builds Kaizian's .deb packages, each in a fresh, memory-capped Debian 13 container with
# trixie-backports. Pins are in debs/versions.env, packaging in debs/recipes/<name>/debian.
#
#   debs/build.sh [hyprbars] [keyring] [quickshell] [settings] [welcome] [system] [speakers] [facetimehd]
#       default: hyprbars, and keyring once its public key is in the recipe.
#       quickshell, settings, welcome, system, speakers and facetimehd are built only when named.
#       settings and welcome are Kaizian's own apps (apps/<name>): they need the
#       git history, and install where debs/paths.env says.
#       system is the rest of Kaizian's own files: kaizian-core, -desktop, -themes,
#       -icon-themes, -plugins, -snapshots, -boot-limine and the kaizian metapackage, filled by running the
#       image's own steps in the container (debs/harvest.sh, debs/packages.map).
#       speakers and facetimehd are the MacBook8,1's DKMS drivers, installed on that model alone
#       (kaizian-apply-macbook8-1, kaizian-install-camera-facetimehd), never by the image:
#       kaizian-macbook8-1-speakers-dkms is Kaizian's own (its recipe folder is its source),
#       kaizian-facetimehd-dkms patjak/facetimehd at the commit pinned in versions.env.
#
# Output in out/debs/ (KAIZIAN_DEBS_OUT changes it):
#   *.deb        channel-neutral packages
#   SHA256SUMS   their checksums; promotion must keep them
#   ABI.env      what they were built against, and the package=version list promote.sh reads
#
# Environment:
#   KAIZIAN_VERSIONS     another versions.env (debs/check-hyprland-bp.sh uses it)
#   KAIZIAN_TEST_KEY=1   keyring with a throwaway key, into out/debs-testkey/; never promotable
#   PODMAN               the container engine (debs/lib.sh: rootless podman unless set)
#   KAIZIAN_HARVEST_OUT  where system keeps its harvest (default out/harvest), with KEY: a hash
#                        of every source the harvest reads
#   KAIZIAN_REUSE_HARVEST=1   system packs from the kept harvest instead of running the image's
#                        steps again (minutes instead of an hour), for changes to the recipes
#                        alone; refused when KEY does not match the sources now (or they have
#                        uncommitted changes). The pin check still runs.
#   KAIZIAN_SYSTEM_ONLY="kaizian-core ..."   system packs only these (the rest of out/debs stays)
set -Eeuo pipefail
die() { echo "build.sh: $*" >&2; exit 1; }

# ---- inside the container ----------------------------------------------------------------

HYPR_LIBS=(aquamarine hyprutils hyprgraphics hyprcursor hyprlang)

apt_setup() {   # apt_setup <snapshot timestamp, or empty for the live archive>
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends ca-certificates >/dev/null
    if [[ -n $1 ]]; then
        # Still checked against Debian's archive key; only the expiry date is ignored.
        echo "deb [check-valid-until=no] https://snapshot.debian.org/archive/debian/$1/ trixie-backports main"
    else
        echo "deb http://deb.debian.org/debian trixie-backports main"
    fi > /etc/apt/sources.list.d/backports.list
    apt-get -o Acquire::Retries=3 update -qq
    apt-get install -y -qq --no-install-recommends build-essential debhelper git >/dev/null
}

fetch() {   # fetch <repo> <commit>: into /build/src
    git init -q /build/src
    git -C /build/src fetch -q --depth 1 "$1" "$2"
    git -C /build/src checkout -q FETCH_HEAD
    [[ $(git -C /build/src rev-parse HEAD) == "$2" ]] || die "source is not the pinned $2"
    SOURCE_DATE_EPOCH=$(git -C /build/src show -s --format=%ct HEAD); export SOURCE_DATE_EPOCH
}

package() {   # package <source name> <version> <changelog line>: builds $SRC (default /build/src)
    cd "${SRC:-/build/src}"
    printf '%s (%s) trixie; urgency=medium\n\n  * %s\n\n -- %s  %s\n' "$1" "$2" "$3" \
        "Kaizian Maintainers <maintainers@kaizian.invalid>" "$(date -u -R -d "@$SOURCE_DATE_EPOCH")" > debian/changelog
    apt-get -o Acquire::Retries=3 build-dep -y -qq --no-install-recommends -t trixie-backports ./ >/dev/null
    [[ $1 != kaizian-hyprbars ]] || check_headers
    DEB_BUILD_OPTIONS="noautodbgsym parallel=$JOBS" dpkg-buildpackage -b -us -uc
    cd /build
}

# The libraries' headers must be the minor versions Hyprland was built with, and the hash a
# plugin will report must be the one the packaged Hyprland answers with.
check_headers() {
    local multiarch inc helper
    multiarch=$(dpkg-architecture -qDEB_HOST_MULTIARCH)
    inc=/usr/include/$multiarch/hyprland/src/version.h helper=/usr/lib/$multiarch/hyprland/debian-abi-helper
    local lib want have client server HYPRLAND_ABI
    macro() { sed -n "s/^#define $1 *\"\(.*\)\"$/\1/p" "$inc"; }
    have=$(dpkg-query -W -f='${Version}' hyprland-dev)
    [[ $have == "$HYPRLAND_BP_VERSION" ]] || die "hyprland-dev is $have, versions.env pins $HYPRLAND_BP_VERSION"
    [[ $(macro GIT_COMMIT_HASH) == "$HYPRLAND_COMMIT" ]] || die "hyprland-dev was built from $(macro GIT_COMMIT_HASH)"
    for lib in "${HYPR_LIBS[@]}"; do
        want=$(macro "${lib^^}_VERSION"); have=$(pkg-config --modversion "$lib")
        [[ -n $want && ${want%.*} == "${have%.*}" ]] ||
            die "$lib headers are $have but Hyprland was built with $want (HYPRLAND_BP_SNAPSHOT)"
        echo "headers: $lib $have (Hyprland: $want)"
    done
    v() { local x; x=$(macro "$1"); echo "${x%.*}"; }
    client=$(macro GIT_COMMIT_HASH)_aq_$(v AQUAMARINE_VERSION)_hu_$(v HYPRUTILS_VERSION)_hg_$(v HYPRGRAPHICS_VERSION)_hc_$(v HYPRCURSOR_VERSION)_hlg_$(v HYPRLANG_VERSION)
    server=$(sed -n 's/.*__hyprland_api_get_hash() ~> "\(.*\)"$/\1/p' "$helper")
    # shellcheck disable=SC1090
    . "$helper"
    [[ $client == "$server" ]] || die "ABI hash mismatch: headers $client, Hyprland $server"
    [[ hyprland-abi-$(printf %s "$client" | sha1sum | cut -c1-7) == "$HYPRLAND_ABI" ]] || die "$HYPRLAND_ABI is not the hash of $client"
    export KAIZIAN_ABI_HASH=$client
    echo "abi: $client ($HYPRLAND_ABI)"
}

check_hyprbars() {   # check_hyprbars <deb>
    local x=/build/x so dep lib abi
    dpkg-deb -x "$1" "$x"
    so=$x/usr/lib/x86_64-linux-gnu/hyprland/plugins/hyprbars.so
    [[ -f $so && $(stat -c %a "$so") == 644 ]] || die "hyprbars.so is missing or not 0644"
    needed() { objdump -p "$1" | awk '$1 == "NEEDED" {print $2}'; }
    # Objects pass between the two: both must use the same build of these C++ libraries.
    while read -r lib; do
        grep -qxF "$lib" < <(needed /usr/bin/Hyprland) || die "hyprbars.so links $lib, which Hyprland does not"
    done < <(needed "$so" | grep -E '^lib(hypr|aquamarine)')
    dep=$(dpkg-deb -f "$1" Depends)
    abi=$(. /usr/lib/x86_64-linux-gnu/hyprland/debian-abi-helper; echo "$HYPRLAND_ABI")
    [[ ", $dep," == *", hyprland (= $HYPRLAND_BP_VERSION),"* ]] || die "Depends lacks the exact hyprland version: $dep"
    [[ ", $dep," == *", $abi,"* ]] || die "Depends lacks $abi: $dep"
    echo "depends: $dep"
}

inside() {
    local name=$1 ver deb pkg f pkgs=() vers=()
    export KAIZIAN_DEBS=/debs
    mkdir -p /build
    case $name in
    hyprbars)
        pkg=kaizian-hyprbars
        ver=$HYPRBARS_UPSTREAM+git$HYPRBARS_DATE.${HYPRBARS_COMMIT:0:7}-1kaizian$HYPRBARS_REV~deb13
        apt_setup "$HYPRLAND_BP_SNAPSHOT"
        fetch "$HYPRBARS_REPO" "$HYPRBARS_COMMIT"
        cp -R /debs/recipes/hyprbars/debian /build/src/
        # Fixes for this one upstream commit: a newer pin has its own folder, or needs none.
        for f in /debs/recipes/hyprbars/patches/${HYPRBARS_COMMIT:0:7}/*.patch; do
            [[ -f $f ]] || continue
            git -C /build/src apply "$f"; echo "patched: ${f##*/}"
        done
        package $pkg "$ver" "Built for hyprland $HYPRLAND_BP_VERSION."
        ;;
    quickshell)
        pkg=kaizian-quickshell
        ver=$QUICKSHELL_UPSTREAM+git$QUICKSHELL_DATE.${QUICKSHELL_COMMIT:0:7}-1kaizian$QUICKSHELL_REV~deb13
        apt_setup ""
        fetch "$QUICKSHELL_REPO" "$QUICKSHELL_COMMIT"
        cp -R /debs/recipes/quickshell/debian /build/src/
        package $pkg "$ver" "On-demand build on Debian 13's own Qt."
        ;;
    settings|welcome)
        pkg=kaizian-$name
        ver=$KAIZIAN_UPSTREAM+git$KAIZIAN_APP_STAMP-1kaizian$KAIZIAN_APPS_REV~deb13
        apt_setup ""
        mkdir -p /build/src
        cp -a /apps/$name /build/src/app
        cp -R /debs/recipes/$pkg/debian /build/src/
        export SOURCE_DATE_EPOCH=$KAIZIAN_APP_EPOCH
        package $pkg "$ver" "Kaizian's $name app at ${KAIZIAN_APP_STAMP#*.}."
        ;;
    facetimehd)
        pkg=kaizian-facetimehd-dkms
        ver=$FACETIMEHD_UPSTREAM+git$FACETIMEHD_DATE.${FACETIMEHD_COMMIT:0:7}-1kaizian$FACETIMEHD_REV~deb13
        apt_setup ""
        fetch "$FACETIMEHD_REPO" "$FACETIMEHD_COMMIT"
        cp -R /debs/recipes/$pkg/debian /build/src/
        package $pkg "$ver" "patjak/facetimehd at ${FACETIMEHD_COMMIT:0:7}, for DKMS."
        ;;
    speakers)
        pkg=kaizian-macbook8-1-speakers-dkms
        ver=$KAIZIAN_UPSTREAM+git$KAIZIAN_APP_STAMP-1kaizian$KAIZIAN_APPS_REV~deb13
        apt_setup ""
        mkdir -p /build/src
        cp -R /debs/recipes/$pkg/. /build/src/
        export SOURCE_DATE_EPOCH=$KAIZIAN_APP_EPOCH
        package $pkg "$ver" "The MacBook8,1 speaker driver at ${KAIZIAN_APP_STAMP#*.}."
        ;;
    system)
        apt_setup ""
        if [[ -n $KAIZIAN_REUSE_HARVEST ]]; then
            # The host checked /harvest/KEY against the sources; the pin may have changed since.
            bash /debs/harvest.sh --check-pin /harvest /repo
        else
            rm -f /harvest/KEY
            bash /debs/harvest.sh /repo /harvest
            echo "$KAIZIAN_HARVEST_KEY" > /harvest/KEY      # written last: only a whole harvest is reused
            chown -R "$OWNER" /harvest
        fi
        export KAIZIAN_HARVEST=/harvest KAIZIAN_DEBS=/debs
        local entry stamp epoch made listed commits=()
        # The wallpaper packages the harvest made (one per theme) must be the ones own.list names.
        made=$(cd /harvest && find . -mindepth 1 -maxdepth 1 -type d -name 'kaizian-wallpapers-*' -printf '%f\n' | sort)
        listed=$(for entry in $KAIZIAN_STAMPS; do [[ $entry != kaizian-wallpapers-* ]] || echo "${entry%%=*}"; done | sort)
        [[ $made == "$listed" ]] || die "debs/own.list names other wallpaper packages than the themes have: $(comm -3 <(echo "$made") <(echo "$listed") | tr -d '\t' | paste -sd' ') (own.list must name kaizian-wallpapers-<theme> for every theme with wallpapers)"
        for entry in $KAIZIAN_STAMPS; do      # <package>=<YYYYMMDDhhmmss>.<sha>@<epoch>@<commit>
            pkg=${entry%%=*}
            IFS=@ read -r stamp epoch KAIZIAN_GIT_COMMIT <<<"${entry#*=}"
            export KAIZIAN_GIT_COMMIT
            [[ -z $KAIZIAN_SYSTEM_ONLY || " $KAIZIAN_SYSTEM_ONLY " == *" $pkg "* ]] || continue
            ver=$KAIZIAN_UPSTREAM+git$stamp-1kaizian$KAIZIAN_APPS_REV~deb13
            mkdir -p "/build/$pkg"
            if [[ $pkg == kaizian-wallpapers-* ]]; then
                cp -R /debs/recipes/kaizian-wallpapers/debian "/build/$pkg/"
                sed -i "s/@THEME@/${pkg#kaizian-wallpapers-}/g" "/build/$pkg"/debian/{control,copyright,rules}
            else
                cp -R "/debs/recipes/$pkg/debian" "/build/$pkg/"
            fi
            [[ ! -d /harvest/$pkg ]] || ln -s "/harvest/$pkg" "/build/$pkg/stage"
            SOURCE_DATE_EPOCH=$epoch; export SOURCE_DATE_EPOCH
            SRC=/build/$pkg package "$pkg" "$ver" "Kaizian's own files at $stamp, as the image installs them."
            pkgs+=("$pkg"); vers+=("$ver"); commits+=("$KAIZIAN_GIT_COMMIT")
        done
        cp /harvest/*.list /harvest/desktop-depends /harvest/step-depends /harvest/wallpaper-depends /out/ 2>/dev/null || true
        ;;
    keyring)
        pkg=kaizian-archive-keyring
        ver=$KEYRING_UPSTREAM-1kaizian$KEYRING_REV~deb13
        apt_setup ""
        apt-get install -y -qq --no-install-recommends gpg gpg-agent >/dev/null
        cp -R /debs/recipes/kaizian-archive-keyring /build/src
        export GNUPGHOME=/build/gnupg; mkdir -m 0700 $GNUPGHOME
        f=/build/src/kaizian-archive-keyring.asc
        if [[ -n ${KAIZIAN_TEST_KEY:-} ]]; then
            gpg --batch --quiet --passphrase '' --quick-gen-key "Kaizian TEST key, do not trust" ed25519 sign 1d
            gpg --batch --armor --export > $f
            KAIZIAN_KEY_FPR=$(gpg --batch --with-colons --list-keys | awk -F: '$1 == "fpr" {print $10; exit}')
        fi
        ! grep -q "PRIVATE KEY" $f || die "the keyring file holds a private key"
        [[ -n $KAIZIAN_KEY_FPR ]] || die "KAIZIAN_KEY_FPR is empty in versions.env"
        [[ $(gpg --batch --with-colons --show-keys $f | awk -F: '$1 == "pub" {p = 1} $1 == "fpr" && p {print $10; p = 0}' | sort) == \
           $(tr ' ' '\n' <<<"$KAIZIAN_KEY_FPR" | sort) ]] || die "the keyring does not hold exactly KAIZIAN_KEY_FPR"
        gpg --batch --dearmor < $f > /build/src/kaizian-archive-keyring.gpg
        SOURCE_DATE_EPOCH=$(date -u -d "${KEYRING_UPSTREAM/./-}-01" +%s); export SOURCE_DATE_EPOCH
        package $pkg "$ver" "Kaizian archive public key."
        ;;
    esac
    ((${#pkgs[@]})) || { pkgs=("$pkg"); vers=("$ver"); }
    local i
    for i in "${!pkgs[@]}"; do
        pkg=${pkgs[i]}; ver=${vers[i]}
        deb=$(echo /build/${pkg}_*.deb)
        [[ $(dpkg-deb -f "$deb" Version) == "$ver" ]] || die "unexpected version in $deb"
        [[ $(dpkg-deb -f "$deb" Kaizian-Git-Commit) == "${commits[i]:-$KAIZIAN_GIT_COMMIT}" ]] || die "provenance fields are missing from $deb"
        [[ $name != hyprbars ]] || check_hyprbars "$deb"
        rm -f /out/${pkg}_*.deb
        cp "$deb" /out/
    done
    (cd /out && manifest)
    chown "$OWNER" /out /out/*
}

# shellcheck source=manifest.sh
. "$(dirname "${BASH_SOURCE[0]}")/manifest.sh"

if [[ ${1:-} == --inside ]]; then
    set -a; . /versions.env; set +a
    inside "$2"
    exit
fi

# ---- on the host -------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
VERSIONS=$(realpath "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}")
# shellcheck source=versions.env
. "$VERSIONS"
OUT=${KAIZIAN_DEBS_OUT:-$REPO/out/debs}
KEY=$REPO/debs/recipes/kaizian-archive-keyring/kaizian-archive-keyring.asc

want=("$@") apps=()
if ((${#want[@]} == 0)); then
    want=(hyprbars)
    if [[ -f $KEY ]]; then want+=(keyring); else echo "== keyring skipped: no archive key yet (see ${KEY%/*}/README.md)"; fi
fi
for name in "${want[@]}"; do
    case $name in
        hyprbars|quickshell) [[ -z ${KAIZIAN_TEST_KEY:-} ]] || die "KAIZIAN_TEST_KEY is for keyring alone" ;;
        keyring) [[ -f $KEY || -n ${KAIZIAN_TEST_KEY:-} ]] || die "no archive key: see ${KEY%/*}/README.md (KAIZIAN_TEST_KEY=1 tests the packaging)" ;;
        settings|welcome) [[ -z ${KAIZIAN_TEST_KEY:-} ]] || die "KAIZIAN_TEST_KEY is for keyring alone"; apps+=("apps/$name") ;;
        system) [[ -z ${KAIZIAN_TEST_KEY:-} ]] || die "KAIZIAN_TEST_KEY is for keyring alone"; apps+=(.) ;;
        speakers|facetimehd) [[ -z ${KAIZIAN_TEST_KEY:-} ]] || die "KAIZIAN_TEST_KEY is for keyring alone" ;;
        *) die "unknown package $name (hyprbars, keyring, quickshell, settings, welcome, system, speakers, facetimehd)" ;;
    esac
done
[[ -z ${KAIZIAN_TEST_KEY:-} ]] || OUT=$REPO/out/debs-testkey

# Every package records the commit of its own inputs (debs/lib.sh), so the build needs the history.
git -C "$REPO" rev-parse -q --verify HEAD >/dev/null || die "no git history here: build from a clone"
# Uncommitted changes, or pins that are not the checkout's, are in no commit: such a build's
# packages record <commit>-dirty, which promote.sh refuses.
dirty=""
[[ -z $(git -C "$REPO" status --porcelain -- debs "${apps[@]}") ]] || dirty=-dirty
cmp -s "$VERSIONS" "$REPO/debs/versions.env" || dirty=-dirty

# Kaizian's own apps: where they install (debs/paths.env), and the desktop tree whose shell
# modules they link to, which is where chroot/desktop.sh puts base/.
if ((${#apps[@]})); then
    # (system needs the same: its packages link to the tree and are stamped from git.)
    # shellcheck source=paths.env
    . "$REPO/debs/paths.env"
    [[ -n $KAIZIAN_TREE ]] ||
        KAIZIAN_TREE=$(awk -F= '/^[A-Z]+=\/usr\/share\/[a-z]+$/ { print $2; exit }' "$REPO/chroot/desktop.sh")
    [[ $KAIZIAN_TREE == /usr/share/* && -d $REPO/base/shell/Commons && -d $REPO/base/shell/Ui ]] ||
        die "no desktop tree path (KAIZIAN_TREE in debs/paths.env) or no base/shell/{Commons,Ui}"
    for d in "$KAIZIAN_SETTINGS_DIR" "$KAIZIAN_WELCOME_DIR"; do
        [[ $d == /usr/share/?*/?* ]] || die "$d: an app installs under /usr/share"
    done
fi
# shellcheck source=lib.sh
. "$REPO/debs/lib.sh"
own_commit() { echo "$1$dirty"; }
# pinned <prefix> <recipe> [<other pin prefix>]: pinned_commit's commit. A build promote.sh
# refuses anyway (-dirty: a new Hyprland tried with another versions.env) goes on without it.
pinned() {
    local c
    if c=$(pinned_commit "$@"); then echo "$c$dirty"
    elif [[ -n $dirty ]]; then echo "(not promotable: going on with HEAD's commit)" >&2; echo "$(git -C "$REPO" rev-parse HEAD)$dirty"
    else exit 1
    fi
}
app_stamp() { stamp "apps/$1" "debs/recipes/kaizian-$1"; }
# What the harvest reads (debs/harvest.sh: the image's steps and what they install), so a kept
# harvest is reused only for the same sources. The recipes are not among them.
HARVEST_INPUTS="base bin files pkg packages compat previews skills branding themes plugins lib chroot
    debs/harvest.sh debs/harvest.py debs/packages.map debs/relocated.list debs/versions.env"
harvest_key() {
    # shellcheck disable=SC2086
    [[ -z $(git -C "$REPO" status --porcelain -- $HARVEST_INPUTS) ]] || { echo dirty; return; }
    # shellcheck disable=SC2086
    git -C "$REPO" ls-tree -r HEAD -- $HARVEST_INPUTS | sha256sum | cut -c1-16
}
# The packages of "system", each stamped from what its files come from (the sources, the
# image steps that install them, the harvest itself), so a change to the desktop does not
# make every machine download the themes or icon sets again. A source missing here would let
# a changed package keep its version; debs/promote.sh then refuses it (same version, other
# checksum), so a list too short shows at promotion.
HARVEST_SRC="lib/common.sh debs/harvest.sh debs/harvest.py debs/packages.map debs/relocated.list debs/recipes/harvested.mk"
declare -A SYSTEM_SRC=(
    [kaizian-core]="bin files pkg packages branding chroot/desktop.sh chroot/system.sh"
    [kaizian-desktop]="base bin files pkg packages compat previews skills branding chroot lib"
    [kaizian-themes]="themes base/themes chroot/desktop.sh chroot/defaults.sh chroot/clean-themes.sh"
    [kaizian-icon-themes]="chroot/defaults.sh"
    [kaizian-plugins]="plugins chroot/defaults.sh"
    [kaizian-snapshots]="files base/default/snapper chroot/system.sh"
    [kaizian-boot-limine]="files base/default/boot debs/versions.env chroot/system.sh chroot/look.sh"
    [kaizian]=""
)
# The wallpaper packages, one per theme (debs/own.list names them; the build checks the list
# against the themes). Each is stamped from its wallpapers alone: Kaizian's own themes' folder
# here, or the pinned release (BG_VER and BG_SHA in chroot/desktop.sh) for the others, and the
# recipe. Not from the harvest's sources, which change often: the whole set is about 150 MB.
WALLPAPERS=$(sed 's/#.*//' "$REPO/debs/own.list" | grep -o '^ *kaizian-wallpapers-[a-z0-9-]*' | tr -d ' ' || true)
WALL_SRC="debs/recipes/kaizian-wallpapers debs/recipes/harvested.mk"
wall_stamp() {   # wall_stamp <theme>
    local as ae ac bs be bc
    # shellcheck disable=SC2086
    if [[ -d $REPO/themes/$1/backgrounds ]]; then stamp "themes/$1/backgrounds" $WALL_SRC; return; fi
    # shellcheck disable=SC2086
    read -r as ae ac < <(stamp $WALL_SRC)
    read -r bs be bc < <(stamp_of -G '^BG_(VER|SHA)=' -- chroot/desktop.sh)
    if ((ae >= be)); then echo "$as $ae $ac"; else echo "$bs $be $bc"; fi
}
system_stamps() {
    local p s e c out=""
    for p in kaizian-core kaizian-desktop kaizian-themes kaizian-icon-themes kaizian-plugins kaizian-snapshots kaizian-boot-limine kaizian; do
        # shellcheck disable=SC2086
        read -r s e c < <(stamp ${SYSTEM_SRC[$p]} $HARVEST_SRC "debs/recipes/$p")
        out+="${out:+ }$p=$s@$e@$(own_commit "$c")"
    done
    for p in $WALLPAPERS; do
        read -r s e c < <(wall_stamp "${p#kaizian-wallpapers-}")
        out+=" $p=$s@$e@$(own_commit "$c")"
    done
    echo "$out"
}

owner=$(container_owner)
HARVEST_DIR=${KAIZIAN_HARVEST_OUT:-$REPO/out/harvest}
mkdir -p "$OUT" "$HARVEST_DIR"
# Kaizian's own packages are built from the tree's files as the image takes them
# (lib/tree-files.sh): what git tracks, without any tests/ folder, so ignored build output in a
# working tree or a test folder never lands in a package the image's copy lacks.
SRC_TREE=$REPO
if ((${#apps[@]})); then
    # shellcheck source=../lib/tree-files.sh
    . "$REPO/lib/tree-files.sh"
    SRC_TREE=$(mktemp -d "${TMPDIR:-/var/tmp}/kaizian-tree.XXXXXX")
    trap 'rm -rf "$SRC_TREE"' EXIT
    tree_export "$REPO" "$SRC_TREE" || die "could not copy the tree's files"
fi
for name in "${want[@]}"; do
    mem=4g; jobs=3 stamp="" epoch="" commit="" stamps="" key=""
    [[ $name != quickshell ]] || { mem=8g; jobs=4; }
    case $name in
        hyprbars) commit=$(pinned HYPRBARS debs/recipes/hyprbars HYPRLAND) ;;
        quickshell) commit=$(pinned QUICKSHELL debs/recipes/quickshell) ;;
        keyring) commit=$(pinned KEYRING debs/recipes/kaizian-archive-keyring KAIZIAN_KEY) ;;
        settings|welcome) mem=2g; read -r stamp epoch commit < <(app_stamp "$name"); commit=$(own_commit "$commit") ;;
        speakers) mem=2g; read -r stamp epoch commit < <(stamp debs/recipes/kaizian-macbook8-1-speakers-dkms); commit=$(own_commit "$commit") ;;
        facetimehd) mem=2g; commit=$(pinned FACETIMEHD debs/recipes/kaizian-facetimehd-dkms) ;;
        system)
            mem=${KAIZIAN_SYSTEM_MEM:-2g}; stamps=$(system_stamps); key=$(harvest_key)
            if [[ -n ${KAIZIAN_REUSE_HARVEST:-} ]]; then
                [[ $key != dirty ]] || die "the harvest's sources have uncommitted changes: commit, or build without KAIZIAN_REUSE_HARVEST"
                [[ -s $HARVEST_DIR/KEY && $(<"$HARVEST_DIR/KEY") == "$key" ]] ||
                    die "$HARVEST_DIR holds no harvest of these sources (KEY $(cat "$HARVEST_DIR/KEY" 2>/dev/null || echo none), now $key): build without KAIZIAN_REUSE_HARVEST"
                echo "== reusing the harvest in $HARVEST_DIR ($key)"
            fi
            for p in ${KAIZIAN_SYSTEM_ONLY:-}; do
                [[ -v SYSTEM_SRC[$p] || " $WALLPAPERS " == *" $p "* ]] || die "KAIZIAN_SYSTEM_ONLY: $p is not a package of system"
            done
            ;;
    esac
    echo "== $name"
    # Host networking: Kaizian's firewall denies routed traffic, so a bridged container has none.
    "${podman[@]}" run --rm --network host --memory=$mem --memory-swap=$mem \
        -v "$REPO/debs":/debs:ro -v "$SRC_TREE/apps":/apps:ro -v "$SRC_TREE":/repo:ro -v "$VERSIONS":/versions.env:ro -v "$OUT":/out:Z \
        -v "$HARVEST_DIR":/harvest:Z -e KAIZIAN_HARVEST_KEY="$key" -e KAIZIAN_REUSE_HARVEST="${KAIZIAN_REUSE_HARVEST:-}" \
        -e KAIZIAN_SYSTEM_ONLY="${KAIZIAN_SYSTEM_ONLY:-}" \
        -e JOBS=$jobs -e OWNER="$owner" -e KAIZIAN_TEST_KEY="${KAIZIAN_TEST_KEY:-}" \
        -e KAIZIAN_GIT_COMMIT="$commit" \
        -e KAIZIAN_APP_STAMP="$stamp" -e KAIZIAN_APP_EPOCH="$epoch" -e KAIZIAN_STAMPS="$stamps" \
        -e KAIZIAN_TREE="${KAIZIAN_TREE:-}" \
        -e KAIZIAN_SHELL_DIR="${KAIZIAN_TREE:+$KAIZIAN_TREE/shell}" \
        -e KAIZIAN_SETTINGS_DIR="${KAIZIAN_SETTINGS_DIR:-}" -e KAIZIAN_WELCOME_DIR="${KAIZIAN_WELCOME_DIR:-}" \
        "$DEBIAN_IMAGE" bash /debs/build.sh --inside "$name"
done
echo "== $OUT"
cat "$OUT/SHA256SUMS" "$OUT/ABI.env"
