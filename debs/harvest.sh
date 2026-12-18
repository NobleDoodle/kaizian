#!/usr/bin/env bash
# Runs the image's own steps (chroot/*.sh) in a throwaway build container and gathers what
# they install into one staging root per package, so Kaizian's packages hold exactly what
# the image installs, without a second copy of the image's logic. debs/build.sh runs it
# (target "system"), inside its container; it is never run on a real system.
#
#   harvest.sh <repo, read-only> <out>
#
# <out>/<package>/   staging root of each package (debs/packages.map says which path goes where)
# <out>/*.list       what was found: image.list (every packaged path, as the image has it),
#                    edits.list (files of the system the steps changed), units.list (units the
#                    steps enabled or masked), relocated.list (paths moved out of /usr/local)
# <out>/desktop-depends   Depends for kaizian-desktop, from packages/kaizian-desktop.list
# <out>/step-depends      the Debian packages the steps install beyond that set (kaizian-desktop
#                         depends on them too: the image installs the packages, not the steps)
#
# Steps that only make sense on a real machine or need what packages cannot ship stay in the
# image and are left out here (see PACKAGES.md "Image steps that stay"): the Debian package
# set itself, vendor repositories, dictation, Brave's first-run profile, Plymouth drawing.
set -Eeuo pipefail
die() { echo "harvest: $*" >&2; exit 1; }

# Each backports version kaizian-desktop depends on must be in kaizian-core's pin (by source
# package), or plain apt could not keep it, or what needs its libraries, on backports.
# check_pin <desktop-depends> <pin file>
check_pin() {
    local missing="" p v src
    while read -r p v; do
        # awk reads to the end (no exit): SIGPIPE under pipefail, as in the Depends step below.
        src=$(apt-cache show "$p=$v" 2>/dev/null | awk -F': ' '$1 == "Source" && s == "" { sub(/ .*/, "", $2); s = $2 } END { print s }')
        src=${src:-$p}
        grep -qw "src:$src" "$2" || missing+=" $src($p)"
    done < <(tr ',' '\n' < "$1" | sed -n 's/^ *\([a-z0-9.+-]*\) (>= \([^)]*~bpo[^)]*\))$/\1 \2/p')
    [[ -z $missing ]] || die "kaizian-core's backports pin lacks:$missing (run debs/backports-stack.sh)"
}

# harvest.sh --check-pin <harvest> <repo>: only the pin check, for a harvest debs/build.sh reuses
# (KAIZIAN_REUSE_HARVEST): its Depends against the pin as it is now. Needs apt with backports.
if [[ ${1:-} == --check-pin ]]; then
    check_pin "$2/desktop-depends" "$3/debs/recipes/kaizian-core/debian/kaizian-backports"
    echo "harvest: kaizian-core's pin covers kaizian-desktop's backports Depends"
    exit
fi

SRC=$1 OUT=$2
export DEBIAN_FRONTEND=noninteractive LC_ALL=C

# ---- 1. what the steps call, installed before the first snapshot ------------------------------
# Packages the steps would install on their own (install_core, install_available) come first,
# so their files are Debian's and not taken for Kaizian's.
TOOLS=(rsync git curl ca-certificates gpg xz-utils file make python3 python3-pil python3-numpy
    python3-plyvel jq gawk sudo passwd fontconfig fonts-noto-mono librsvg2-bin libgtk-3-bin
    adwaita-icon-theme gnome-themes-extra dconf-cli snapper inotify-tools fish systemd systemd-oomd
    libglib2.0-bin)
apt-get install -y -qq --no-install-recommends "${TOOLS[@]}" >/dev/null || die "the tools did not install"

# A writable copy: some steps build in the source tree (make install).
rm -rf /build/repo; rsync -a --exclude=/.git --exclude=/out "$SRC/" /build/repo/
HERE=/build/repo

# ---- 2. the state before ----------------------------------------------------------------------
PRUNE='^/(proc|sys|dev|run|tmp|build|repo|debs|out|root|var/(tmp|cache|log|lib/(apt|dpkg|systemd))|usr/lib/python3[^/]*/__pycache__)(/|$)'
snapshot() {   # snapshot <file>: "<type> <mode> <sha256 or link target> <path>" for every path
    python3 -I "$HERE/debs/harvest.py" snapshot "$PRUNE" > "$1"
}
snapshot /build/before.snap

# ---- 3. the image's steps -----------------------------------------------------------------------
# shellcheck source=../lib/common.sh
source "$HERE/lib/common.sh"
# shellcheck source=../chroot/look.sh
source "$HERE/chroot/look.sh"
# shellcheck source=../chroot/system.sh
source "$HERE/chroot/system.sh"
# shellcheck source=../chroot/desktop.sh
source "$HERE/chroot/desktop.sh"
# shellcheck source=../chroot/defaults.sh
source "$HERE/chroot/defaults.sh"
set +E; trap - ERR
SUITE=trixie MAPPER=root BUILD_CACHE=/nonexistent REFRESH_CACHE=1
# shellcheck source=versions.env
. "$HERE/debs/versions.env"

# Left out (see the header): they need a real machine, a vendor's binary or the network at
# install time. Defined after sourcing, so the steps that call them skip them.
defaults_dictation() { :; }
defaults_dictation_home() { :; }
defaults_brave_extensions() { :; }
# The Debian packages the steps ask for are written down (step-depends, below): the image
# installs Kaizian's packages instead of running these steps, so kaizian-desktop depends on
# them. Brave Origin itself comes from Brave's repository, installed by the image (defaults_browser).
STEP_PKGS=/build/step-packages
: > "$STEP_PKGS"
eval "kz_harvest_$(declare -f install_available)"
install_core() {
    local a=() p
    for p; do [[ $p == brave-origin ]] || a+=("$p"); done
    ((${#a[@]} == 0)) || { printf '%s\n' "${a[@]}" >> "$STEP_PKGS"; apt-get install -y --no-install-recommends "${a[@]}"; }
}
install_backports() { printf '%s\n' "$@" >> "$STEP_PKGS"; apt-get install -y --no-install-recommends -t "${SUITE}-backports" "$@"; }
install_available() { printf '%s\n' "$@" >> "$STEP_PKGS"; kz_harvest_install_available "$@"; }

# The desktop tree, where chroot/desktop.sh puts it (its first /usr/share/<name> variable).
KAIZIAN_TREE=$(awk -F= '/^[A-Z]+=\/usr\/share\/[a-z]+$/ { print $2; exit }' "$HERE/chroot/desktop.sh")
[[ -d $HERE/base/shell && $KAIZIAN_TREE == /usr/share/* ]] || die "no desktop tree path in chroot/desktop.sh"

# Limine as pinned in versions.env (system_limine fetches and checks the tag itself).

# In image.sh's order (chroot/image.sh), the steps that install Kaizian's own files.
system_cmdline
system_boot_hooks
system_limine
desktop_tree
desktop_wire
desktop_skills
desktop_system_config
desktop_system_tuning
desktop_fetched
desktop_skel             # the last of desktop_system: before defaults_system fills /etc/skel
defaults_system
system_snapper
# desktop_packages installs the Debian package set (kaizian-desktop's Depends); its own
# files are the two commands Debian names differently.
ln -sf /usr/bin/fdfind /usr/bin/fd
ln -sf /usr/bin/batcat /usr/bin/bat
# The pieces of steps that otherwise need a real machine: look_plymouth's theme files (the
# drawing is kaizian-art-sync's, run by kaizian-desktop's postinst), look_greetd's unit,
# look_plymouth's console setting and system_identity's report script and logo.
install -d /usr/share/plymouth/themes/kaizian
install -m 0644 "$HERE"/files/plymouth/kaizian/* /usr/share/plymouth/themes/kaizian/
put greetd.service /etc/systemd/system/greetd.service 0644
printf '# Kaizian: keep the console clear between the splash and the desktop\nkernel.printk = 3 3 3 3\n' \
    > /etc/sysctl.d/10-kaizian-console.conf
put hw-report.sh /usr/share/kaizian/hw-report.sh
/usr/lib/kaizian/kaizian-art mark 256 /usr/share/pixmaps/kaizian.png

[[ $(sha256sum /usr/lib/kaizian/limine/BOOTX64.EFI | cut -d' ' -f1) == "$LIMINE_SHA256" ]] ||
    die "Limine's BOOTX64.EFI is not the pinned $LIMINE_SHA256"

# ---- 4. the state after, sorted into packages -------------------------------------------------
snapshot /build/after.snap
cat /var/lib/dpkg/info/*.list | LC_ALL=C sort -u > /build/dpkg-owned
# Emptied, not removed: debs/build.sh mounts it, so the harvest outlives the container.
mkdir -p "$OUT"; find "$OUT" -mindepth 1 -delete
python3 -I "$HERE/debs/harvest.py" sort /build/before.snap /build/after.snap /build/dpkg-owned \
    "$HERE/debs/packages.map" "$HERE/debs/relocated.list" "$OUT" "$KAIZIAN_TREE" "$HERE/compat/commands.list" || die "the image's files do not sort into packages"

# kaizian-desktop's Depends: the package set, at least the backports version where the image
# takes backports (apt would otherwise pick trixie's).
apt-get -o Acquire::Retries=3 update -qq
while read -r p from; do
    pol=$(apt-cache policy "$p" 2>/dev/null)
    if [[ -z $pol || $pol == *"Candidate: (none)"* ]]; then
        echo "harvest: $p is in no archive; the image skips it, so does kaizian-desktop" >&2; continue
    fi
    if [[ $from == backports ]]; then
        # awk reads to the end: stopping early would kill madison with SIGPIPE (pipefail).
        v=$(apt-cache madison "$p" | awk -F'|' '$3 ~ /backports/ && v == "" { gsub(/ /, "", $2); v = $2 } END { print v }')
        [[ -n $v ]] && { echo "$p (>= $v)"; continue; }
    fi
    echo "$p"
done < <(awk '!/^#/ && NF { print $1, ($2 == "backports" ? "backports" : "apt") }' "$HERE/packages/kaizian-desktop.list" | sort -u) |
    paste -sd, | sed 's/,/, /g' > "$OUT/desktop-depends"

check_pin "$OUT/desktop-depends" "$HERE/debs/recipes/kaizian-core/debian/kaizian-backports"

# The Debian packages the steps installed themselves (fish, snapper, Theme Sync's Python...),
# beyond the package set: kaizian-desktop depends on them too, so installing Kaizian's packages
# brings what running the steps did. Plain names: kaizian-core's pin picks the suite.
sort -u "$STEP_PKGS" | grep -v '^-' | while read -r p; do
    pol=$(apt-cache policy "$p" 2>/dev/null)
    if [[ -n $pol && $pol != *"Candidate: (none)"* ]]; then echo "$p"; fi
done | grep -vxFf <(tr ',' '\n' < "$OUT/desktop-depends" | sed 's/^ *//; s/ .*//') |
    paste -sd, | sed 's/,/, /g' > "$OUT/step-depends"
echo "harvest: step-depends: $(tr ',' '\n' < "$OUT/step-depends" | grep -c .) packages the steps install beyond the package set"
echo "harvest: done"
