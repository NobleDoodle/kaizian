#!/usr/bin/env bash
# Smoke test for out/extras: a clean Debian 13 container gets each piece's root/ and only
# the runtime packages its DEPENDS lists, then every program is started headless. Catches
# missing libraries, missing QML modules and Qt 6.8 incompatibilities before an install.
# Only the pieces out/extras holds are checked (CI builds just the changed ones); a program
# that is missing from a piece that was built fails.
#   tests/extras-smoke.sh      (PODMAN: debs/lib.sh)
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
EX=$REPO/out/extras
[[ -d $EX ]] || { echo "no $EX: run extras/build.sh" >&2; exit 1; }
die() { echo "extras-smoke: $*" >&2; exit 1; }
# shellcheck source=../debs/lib.sh
. "$REPO/debs/lib.sh"
"${podman[@]}" run --rm --network host --memory=2g -v "$EX":/ex:ro,Z docker.io/library/debian:trixie bash -c '
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get update -qq >/dev/null
    deps=$(cat /ex/*/DEPENDS | sort -u | tr "\n" " ")
    # shellcheck disable=SC2086
    apt-get install -y -qq --no-install-recommends $deps libcap2-bin >/dev/null 2>&1 || echo "WARN: some DEPENDS did not install"
    for d in /ex/*/; do cp -a --no-preserve=ownership "$d/root/." /; done
    ldconfig
    pass=0 fail=0
    check() {   # check <piece[+piece]> <label> <expect-regex> <command...>
        local pieces=$1 label=$2 want=$3 p; shift 3
        for p in ${pieces//+/ }; do [[ -d /ex/$p/root ]] || return 0; done
        local out; out=$(timeout 8 "$@" 2>&1); local rc=$?
        if ((rc == 127)) || grep -q "No such file or directory" <<<"$out"; then
            echo "FAIL $label (not installed by $pieces)"; echo "$out" | head -2 | sed "s/^/     /"; fail=$((fail + 1))
        elif grep -qiE "error while loading shared|not found|module \"[^\"]+\" is not installed|is not a type|Cannot assign|failed to load component" <<<"$out"; then
            echo "FAIL $label"; echo "$out" | grep -iE "error|not found|not installed|is not a type|Cannot assign|failed" | head -5 | sed "s/^/     /"; fail=$((fail + 1))
        elif [[ -n $want ]] && ! grep -qiE "$want" <<<"$out"; then
            echo "FAIL $label (rc $rc, expected /$want/)"; echo "$out" | head -4 | sed "s/^/     /"; fail=$((fail + 1))
        else
            echo "ok   $label (rc $rc) $(head -1 <<<"$out" | cut -c1-90)"; pass=$((pass + 1))
        fi
    }
    export QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=/tmp/rt; mkdir -p -m 0700 /tmp/rt
    check tzupdate "tzupdate --help"               "usage|tzupdate"  tzupdate --help
    check herdr "herdr --version"               "herdr|[0-9]+\.[0-9]+" herdr --version
    # gpu-screen-recorder refuses to run as root: check it as an ordinary user.
    useradd -m smoke
    mkdir -p -m 0700 /tmp/rt-smoke && chown smoke /tmp/rt-smoke
    check gpu-screen-recorder "gpu-screen-recorder --help"    "^usage|options:" runuser -u smoke -- gpu-screen-recorder --help
    check gpu-screen-recorder "gsr-kms-server (libraries)"    "" bash -c "ldd /usr/bin/gsr-kms-server | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /usr/bin/gsr-kms-server | grep \"not found\""
    check kaizian-screensaver "kaizian-screensaver --help"    "usage|screensaver" /usr/lib/kaizian-screensaver/kaizian-screensaver --help
    check kaizian-aether "aether (libraries resolve)"    "" bash -c "ldd /usr/bin/aether | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /usr/bin/aether | grep \"not found\""
    # Qt apps: start offscreen; a clean load runs until the timeout (rc 124) without QML errors.
    check kaizian-calc "kaizian-calc (QML loads offscreen)"  "" kaizian-calc
    check kaizian-write "kaizian-write (QML loads offscreen)" "" kaizian-write
    check kaizian-snap "kaizian-snap --version"        "^kaizian-snap [0-9]" kaizian-snap --version
    check plain "plain --version"               "^plain [0-9]" plain --version
    check plain "plain (QML loads offscreen)"    "" runuser -u smoke -- env QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=/tmp/rt-smoke plain /etc/hostname
    check kaizian-snap "kaizian-snap OCR (tesseract eng)"   "eng" tesseract --list-langs
    check qtengine+kaizian-calc "qtengine platform theme loads" "" env QT_QPA_PLATFORMTHEME=qtengine QT_DEBUG_PLUGINS=0 kaizian-calc
    check kaizian-disktree "disktree (libraries resolve)" "" bash -c "ldd /usr/bin/disktree | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /usr/bin/disktree | grep \"not found\""
    check kaizian-disktree "disktree --help"               "usage: disktree|treemap" disktree --help
    check ferricone "ferricone (libraries resolve)"      "" bash -c "ldd /opt/ferricone/bin/ferricone | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /opt/ferricone/bin/ferricone | grep \"not found\""
    check ferricone "ferricone --version"                "^Ferricone Player [0-9].*libVLC 4" /opt/ferricone/bin/ferricone --version
    echo "smoke: $pass ok, $fail failed"
    ((pass + fail > 0)) || echo "smoke: the pieces built have no checks here"
    ((fail == 0))'
