#!/usr/bin/env bash
# Checks the packages of debs/build.sh system against what the image installs: in a clean,
# memory-capped Debian 13 container it installs them with apt (trixie-backports on, so every
# Depends must resolve: the desktop's whole package set comes in), then
#   1. every path the image's steps made (image.list, written by debs/harvest.sh while the
#      packages were built) is there, with the same type, mode, content and link target;
#   2. what the maintainer scripts do is done (sudo rules parse, the wheel group, umask 022,
#      the units the image enables or masks), and kaizian-core's trixie-backports pin works
#      (everything installs with plain apt, kaizian-core first, as an installer does);
#   3. after apt purge of Kaizian's packages, none of their files or links is left.
#
#   debs/check-system.sh [deb folder]     (default out/debs; podman, "sudo podman" unless PODMAN)
#
# The folder must hold the system packages, image.list and units.list (build.sh copies them
# next to the .debs), kaizian-settings, kaizian-welcome, and the packages they need that are
# not in Debian: kaizian-archive-keyring and xdg-terminal-exec (debs/pack-extras.sh).
# Environment: PODMAN (default "sudo podman"), KAIZIAN_CHECK_MEM (default 2g),
# KAIZIAN_VERSIONS (another versions.env, as for debs/build.sh), KAIZIAN_CHECK_OUT (keep the
# lists and logs there).
set -Eeuo pipefail
die() { echo "check-system: $*" >&2; exit 1; }

# ---- inside the container ----------------------------------------------------------------

# listing <want|state> <image.list>: "<package> <type> <mode> <sha256 or where it leads> <path>",
# as the image had it (want) or as installed now (state). Links by where they lead: debhelper
# makes absolute links relative, to the same place. Python: half a million paths.
listing() {
    python3 -I - "$1" "$2" <<'PY_LIST'
import hashlib, os, stat, sys
mode, path = sys.argv[1], sys.argv[2]
def leads(link, target):
    return os.path.normpath(target if target.startswith("/") else os.path.join(os.path.dirname(link), target))
out = sys.stdout
for line in open(path, encoding="utf-8", errors="surrogateescape"):
    pkg, t, m, data, p = line.rstrip("\n").split("\t", 4)
    if mode == "want":
        if t == "l":
            data = leads(p, data)
        out.write(f"{pkg} {t} {m} {data} {p}\n")
        continue
    try:
        st = os.lstat(p)
    except FileNotFoundError:
        out.write(f"{pkg} missing - - {p}\n")
        continue
    if stat.S_ISLNK(st.st_mode):
        out.write(f"{pkg} l 777 {leads(p, os.readlink(p))} {p}\n")
    elif stat.S_ISDIR(st.st_mode):
        out.write(f"{pkg} d {stat.S_IMODE(st.st_mode):o} - {p}\n")
    else:
        h = hashlib.sha256()
        with open(p, "rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                h.update(chunk)
        out.write(f"{pkg} f {stat.S_IMODE(st.st_mode):o} {h.hexdigest()} {p}\n")
PY_LIST
}

# 4. The image's way (ROADMAP 3A, decided 2026-12-14): the image copies these files and
# debs/register.py records the packages as installed. Here: dpkg forgets the installed
# packages (the files, and what their scripts did, stay; their doc files, diversions and
# copies of diverted files go, as the image has none), register.py records them again from the .debs, and dpkg's records
# must come back as dpkg wrote them. Then an upgrade from those records: a newer build of
# every package, kaizian-core without one file, must leave what the image has, less that file.
register_check() {
    local own=() p f d dropped=/usr/bin/kaizian-last-update
    mapfile -t own < <(sed 's/#.*//; /^[[:space:]]*$/d' /own.list)
    mkdir -p /saved/info /saved/docs; : > /saved/distrib.sha
    for p in "${own[@]}"; do
        dpkg-query -s "$p" > "/saved/$p.status"
        cp -a /var/lib/dpkg/info/"$p".* /saved/info/
        [[ ! -d /usr/share/doc/$p ]] || cp -a "/usr/share/doc/$p" /saved/docs/
    done
    dpkg-divert --list | LC_ALL=C sort > /saved/diversions
    # Forget them.
    local pkg path
    while read -r path pkg; do
        [[ " ${own[*]} " == *" $pkg "* ]] || continue
        sha256sum "$path.distrib" >> /saved/distrib.sha
        dpkg-divert --package "$pkg" --no-rename --quiet --remove "$path"
        rm -f "$path.distrib"
    done < <(dpkg-divert --list | sed -n 's/^diversion of \(.*\) to .* by \(.*\)$/\1 \2/p')
    for p in "${own[@]}"; do rm -rf "/usr/share/doc/$p" /var/lib/dpkg/info/"$p".*; done
    # The packages' copies of what they divert: only the packages have them, not the image.
    rm -rf /usr/share/kaizian/diverted
    python3 -I - "${own[@]}" <<'PY_FORGET'
import re, sys
own = set(sys.argv[1:])
f = "/var/lib/dpkg/status"
blocks = re.split(r"\n\s*\n", open(f).read().strip("\n"))
keep = [b for b in blocks if re.search(r"^Package:\s*(\S+)", b, re.M).group(1) not in own]
open(f, "w").write("\n\n".join(keep) + "\n")
PY_FORGET
    [[ -z $(dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' "${own[@]}" 2>/dev/null | grep '^ii') ]] &&
        echo "ok dpkg forgot the packages; their files stay" || echo "FAIL dpkg still lists the packages"
    # Record them again; first with one file changed, which register.py must refuse,
    # writing nothing.
    local debs=() probe=/usr/bin/kaizian-version
    for p in "${own[@]}"; do debs+=(/debs/"${p}"_*.deb); done
    cp -p "$probe" /saved/probe; echo "# changed" >> "$probe"
    if python3 -I /register.py "${debs[@]}" > /out/register-refused.log 2>&1; then
        echo "FAIL register.py recorded packages over a changed file"
    elif grep -q "content differs: $probe" /out/register-refused.log && ! compgen -G "/var/lib/dpkg/info/kaizian-core.*" >/dev/null && ! compgen -G "/var/lib/dpkg/info/kaizian.*" >/dev/null &&
        [[ -z $(dpkg-query -W -f '${db:Status-Abbrev}\n' "${own[@]}" 2>/dev/null | grep '^ii') ]]; then
        echo "ok register.py refuses a changed file ($probe) and records nothing"
    else
        echo "FAIL register.py failed, but not as it should: $(tail -2 /out/register-refused.log | paste -sd' ')"
    fi
    cp -p /saved/probe "$probe"
    if python3 -I /register.py "${debs[@]}" > /out/register.log 2>&1; then
        echo "ok register.py recorded ${#own[@]} packages"
    else
        echo "FAIL register.py: $(tail -3 /out/register.log | paste -sd' ')"; return 0
    fi
    local same=1
    for p in "${own[@]}"; do
        dpkg-query -s "$p" | diff - "/saved/$p.status" > /out/diff 2>&1 || { same=0; echo "FAIL status of $p: $(head -c 400 /out/diff)"; }
        for f in /saved/info/"$p".*; do
            d=/var/lib/dpkg/info/${f##*/}
            if [[ $f == *.list ]]; then
                cmp -s <(LC_ALL=C sort "$f") <(LC_ALL=C sort "$d" 2>/dev/null) || { same=0; echo "FAIL ${f##*/} differs"; }
            else
                cmp -s "$f" "$d" || { same=0; echo "FAIL ${f##*/} differs"; }
            fi
        done
        for f in /var/lib/dpkg/info/"$p".*; do [[ -e /saved/info/${f##*/} ]] || { same=0; echo "FAIL extra ${f##*/}"; }; done
        [[ ! -d /saved/docs/$p ]] || diff -r "/saved/docs/$p" "/usr/share/doc/$p" >/dev/null || { same=0; echo "FAIL doc files of $p"; }
    done
    ((same)) && echo "ok dpkg's records are as dpkg wrote them (status, file lists, checksums, conffiles, scripts, docs)"
    cmp -s /saved/diversions <(dpkg-divert --list | LC_ALL=C sort) && { [[ ! -s /saved/distrib.sha ]] || sha256sum -c --quiet /saved/distrib.sha; } &&
        echo "ok diversions as the packages made them ($(wc -l < /saved/distrib.sha) by Kaizian, the originals aside)" ||
        echo "FAIL diversions differ"
    verify && echo "ok dpkg --verify finds every recorded file as packaged" || echo "FAIL dpkg --verify: $(head -5 /out/verify | paste -sd' ')"
    # Upgrade.
    mkdir -p /up
    for p in "${own[@]}"; do
        rm -rf /up/x; dpkg-deb -R /debs/"${p}"_*.deb /up/x
        sed -i 's/^Version: .*/&+up1/' /up/x/DEBIAN/control
        if [[ $p == kaizian-core ]]; then
            rm "/up/x$dropped"
            sed -i "\| ${dropped#/}\$|d" /up/x/DEBIAN/md5sums
        fi
        dpkg-deb -b -Zgzip -z1 /up/x "/up/${p}.deb" >/dev/null
    done
    rm -rf /up/x
    if apt-get install -y -qq --no-install-recommends /up/*.deb > /out/upgrade.log 2>&1; then
        echo "ok the packages upgrade from the recorded ones"
    else
        echo "FAIL upgrade: $(tail -5 /out/upgrade.log | paste -sd' ')"; return 0
    fi
    [[ $(dpkg-query -W -f '${db:Status-Abbrev}${Version}\n' "${own[@]}" | grep -vc '^ii .*+up1$') == 0 ]] &&
        echo "ok every package is at the new build" || echo "FAIL not every package is at the new build"
    [[ ! -e $dropped ]] && echo "ok the upgrade removed what the new build dropped ($dropped)" || echo "FAIL $dropped is still there"
    listing state /debs/image.list > /out/upgraded.list
    verify && echo "ok dpkg --verify after the upgrade" || echo "FAIL dpkg --verify after the upgrade: $(head -5 /out/verify | paste -sd' ')"
    [[ -z $(dpkg --audit) ]] && apt-get check -qq && echo "ok dpkg --audit and apt-get check" || echo "FAIL dpkg --audit or apt-get check"
}
verify() {   # dpkg --verify of Kaizian's packages, less the files a machine redraws
    # shellcheck disable=SC2046
    dpkg --verify $(sed 's/#.*//' /own.list) 2>&1 | grep -vFf <(sed 's/#.*//; /^[[:space:]]*$/d' /redrawn.list) > /out/verify || true
    [[ ! -s /out/verify ]]
}

inside() {
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    # Debian's container images keep dpkg from writing /usr/share/doc and the like; a machine
    # has every file.
    # (Not every image has such a rule: grep finding none must not end the check.)
    grep -l '^path-exclude' /etc/dpkg/dpkg.cfg.d/* 2>/dev/null | xargs -r rm -f || true
    apt-get -o Acquire::Retries=3 update -qq
    # As an installer does: kaizian-core first, plain apt (it brings the trixie-backports pin,
    # /etc/apt/preferences.d/kaizian-backports), then every package, plain apt, no -t: the pin
    # lets apt take Hyprland's stack and whatever needs its libraries from backports.
    local debs=(/debs/*.deb)
    { apt-get install -y -qq --no-install-recommends /debs/kaizian-core_*.deb /debs/kaizian-archive-keyring_*.deb &&
        apt-get install -y -qq --no-install-recommends "${debs[@]}"; } > /out/install.log 2>&1 ||
        { tail -40 /out/install.log; die "the packages do not install"; }
    listing want /debs/image.list > /out/want.raw
    listing state /debs/image.list > /out/installed.list
    # 2. What the maintainer scripts do.
    {
        # kaizian-core pins Hyprland's stack by source package: every package installed from
        # backports must be one of them (else the pin lacks it: debs/backports-stack.sh), and
        # backports as a whole stays at its default priority.
        local pin=/etc/apt/preferences.d/kaizian-backports miss n
        if [[ -f $pin ]]; then
            miss=$(dpkg-query -W -f '${source:Package}\t${Version}\n' | awk -F'\t' '$2 ~ /~bpo/ { print $1 }' | sort -u |
                while read -r src; do grep -qw "src:$src" "$pin" || echo "$src"; done | paste -sd' ')
            n=$(dpkg-query -W -f '${Version}\n' | grep -c '~bpo' || true)
            [[ -z $miss ]] && echo "ok the pin covers all $n packages installed from backports (kaizian-core)" ||
                echo "FAIL installed from backports, missing from kaizian-core's pin: $miss"
            apt-cache policy | grep -q '^ *500 .*trixie-backports' &&
                echo "FAIL trixie-backports as a whole is at 500" || echo "ok trixie-backports as a whole keeps its default priority"
        else
            echo "FAIL no backports pin (kaizian-core)"
        fi
        visudo -cq && echo "ok sudo rules parse" || echo "FAIL sudo rules"
        getent group wheel >/dev/null && echo "ok wheel group" || echo "FAIL wheel group"
        grep -qE '^UMASK[[:space:]]+022$' /etc/login.defs && echo "ok umask 022 (login.defs)" || echo "FAIL umask in login.defs"
        local pkg cmd scope verb unit dir link
        while IFS=$'\t' read -r pkg cmd; do
            read -r scope verb unit <<<"$cmd"
            [[ $scope == --global ]] && dir=/etc/systemd/user || { unit=$verb; verb=$scope; dir=/etc/systemd/system; }
            if [[ $verb == mask ]]; then
                [[ $(readlink "$dir/$unit") == /dev/null ]] && echo "ok masked $unit" || echo "FAIL not masked: $unit ($pkg)"
            else
                link=$(find "$dir" -name "$unit" -path '*.wants/*' -print -quit 2>/dev/null)
                [[ -n $link ]] && echo "ok enabled $unit" || echo "note not enabled (no unit file here?): $unit ($pkg)"
            fi
        done < /debs/units.list
    } > /out/scripts.list
    register_check > /out/register.list 2>&1
    # 3. Purge.
    mapfile -t ours < <(dpkg-query -W -f '${Package}\n' 'kaizian*' | grep -v '^kaizian-archive-keyring$')
    apt-get purge -y -qq "${ours[@]}" > /out/purge.log 2>&1 || { tail -20 /out/purge.log; die "purge failed"; }
    listing state /debs/image.list | awk '$2 == "f" || $2 == "l"' > /out/left.list
    [[ -e /etc/apt/preferences.d/kaizian-backports ]] && echo "kaizian-core f - - /etc/apt/preferences.d/kaizian-backports" >> /out/left.list
    chown -R "$OWNER" /out
}

if [[ ${1:-} == --inside ]]; then
    inside
    exit
fi

# ---- on the host -------------------------------------------------------------------------

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DEBS=$(realpath "${1:-$REPO/out/debs}")
PODMAN=${PODMAN:-sudo podman}
owner="$(id -u):$(id -g)"; [[ $PODMAN == sudo* ]] || owner=0:0
# shellcheck source=versions.env
. "${KAIZIAN_VERSIONS:-$REPO/debs/versions.env}"
for f in image.list units.list; do [[ -s $DEBS/$f || $f == units.list ]] || die "no $f in $DEBS: run debs/build.sh system"; done
for p in kaizian kaizian-core kaizian-desktop kaizian-themes kaizian-icon-themes kaizian-plugins kaizian-settings kaizian-welcome kaizian-archive-keyring xdg-terminal-exec; do
    compgen -G "$DEBS/${p}_*.deb" >/dev/null || die "no $p package in $DEBS"
done

# The results stay in KAIZIAN_CHECK_OUT (default: a temporary folder, removed afterwards).
if [[ -n ${KAIZIAN_CHECK_OUT:-} ]]; then work=$KAIZIAN_CHECK_OUT; mkdir -p "$work"
else work=$(mktemp -d); trap 'rm -rf "$work"' EXIT; fi
$PODMAN run --rm --network host --memory="${KAIZIAN_CHECK_MEM:-2g}" --memory-swap="${KAIZIAN_CHECK_MEM:-2g}" \
    -v "$REPO/debs/check-system.sh":/check.sh:ro -v "$DEBS":/debs:ro -v "$REPO/debs/register.py":/register.py:ro \
    -v "$REPO/debs/redrawn.list":/redrawn.list:ro -v "$REPO/debs/own.list":/own.list:ro -v "$work":/out:Z -e OWNER="$owner" \
    "$DEBIAN_IMAGE" bash /check.sh --inside

fail=0
check() {   # check <what> <command...>
    if "${@:2}" > "$work/diff" 2>&1; then echo "ok    $1"; else echo "FAIL  $1"; head -40 "$work/diff"; fail=1; fi
}
# Redrawn on the machine by kaizian-art-sync (desktop postinst): the boot artwork for the
# display, written into the tree.
# (debs/redrawn.list: one path per line.)
redrawn() { awk 'NR == FNR { sub(/#.*/, ""); if (NF) r[$1] = 1; next } !($5 in r)' "$REPO/debs/redrawn.list" -; }
redrawn < "$work/want.raw" | LC_ALL=C sort > "$work/want.list"
redrawn < "$work/installed.list" | LC_ALL=C sort > "$work/have.list"
check "the packages install what the image installs ($(wc -l < "$work/want.list") paths: type, mode, content, link)" \
    diff "$work/want.list" "$work/have.list"
grep -q . "$work/scripts.list" && while read -r r rest; do
    case $r in ok) echo "ok    $rest" ;; note) echo "note  $rest" ;; *) echo "FAIL  $rest"; fail=1 ;; esac
done < "$work/scripts.list"
grep -q . "$work/register.list" || { echo "FAIL  the register check did not run"; fail=1; }
while read -r r rest; do
    case $r in ok) echo "ok    $rest" ;; *) echo "FAIL  $r $rest"; fail=1 ;; esac
done < "$work/register.list"
# After the upgrade, the files are the image's still, less the one the new build dropped.
touch "$work/upgraded.list"
redrawn < "$work/upgraded.list" | LC_ALL=C sort | grep -v ' /usr/bin/kaizian-last-update$' > "$work/up.list"
check "after the upgrade, the files are what the image installs (less the dropped one)" \
    diff <(grep -v ' /usr/bin/kaizian-last-update$' "$work/want.list") "$work/up.list"
check "purge leaves none of their files or links" bash -c '! grep -v " missing " "$1"' _ "$work/left.list"
exit $fail
