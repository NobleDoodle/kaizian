#!/usr/bin/env bash
# Smoke test for out/extras: a clean Debian 13 container gets each piece's root/ and only
# the runtime packages its DEPENDS lists, then every program is started headless. Catches
# missing libraries, missing QML modules and Qt 6.8 incompatibilities before an install.
#   tests/extras-smoke.sh      (podman + sudo)
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
EX=$REPO/out/extras
[[ -d $EX ]] || { echo "no $EX: run extras/build.sh" >&2; exit 1; }
sudo podman run --rm --network host --memory=2g -v "$EX":/ex:ro,Z docker.io/library/debian:trixie bash -c '
    export DEBIAN_FRONTEND=noninteractive
    echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
    apt-get update -qq >/dev/null
    deps=$(cat /ex/*/DEPENDS | sort -u | tr "\n" " ")
    # shellcheck disable=SC2086
    apt-get install -y -qq --no-install-recommends $deps libcap2-bin >/dev/null 2>&1 || echo "WARN: some DEPENDS did not install"
    for d in /ex/*/; do cp -a --no-preserve=ownership "$d/root/." /; done
    ldconfig
    pass=0 fail=0
    check() {   # check <label> <expect-regex> <command...>
        local label=$1 want=$2; shift 2
        local out; out=$(timeout 8 "$@" 2>&1); local rc=$?
        if grep -qiE "error while loading shared|not found|module \"[^\"]+\" is not installed|is not a type|Cannot assign|failed to load component" <<<"$out"; then
            echo "FAIL $label"; echo "$out" | grep -iE "error|not found|not installed|is not a type|Cannot assign|failed" | head -5 | sed "s/^/     /"; fail=$((fail + 1))
        elif [[ -n $want ]] && ! grep -qiE "$want" <<<"$out"; then
            echo "FAIL $label (rc $rc, expected /$want/)"; echo "$out" | head -4 | sed "s/^/     /"; fail=$((fail + 1))
        else
            echo "ok   $label (rc $rc) $(head -1 <<<"$out" | cut -c1-90)"; pass=$((pass + 1))
        fi
    }
    export QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=/tmp/rt; mkdir -p -m 0700 /tmp/rt
    check "tzupdate --help"               "usage|tzupdate"  tzupdate --help
    check "herdr --version"               "herdr|[0-9]+\.[0-9]+" herdr --version
    # gpu-screen-recorder refuses to run as root: check it as an ordinary user.
    useradd -m smoke
    mkdir -p -m 0700 /tmp/rt-smoke && chown smoke /tmp/rt-smoke
    check "gpu-screen-recorder --help"    "^usage|options:" runuser -u smoke -- gpu-screen-recorder --help
    check "gsr-kms-server (libraries)"    "" bash -c "ldd /usr/bin/gsr-kms-server | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /usr/bin/gsr-kms-server | grep \"not found\""
    check "kaizian-screensaver --help"    "usage|screensaver" /usr/lib/kaizian-screensaver/kaizian-screensaver --help
    check "aether (libraries resolve)"    "" bash -c "ldd /usr/bin/aether | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /usr/bin/aether | grep \"not found\""
    # Qt apps: start offscreen; a clean load runs until the timeout (rc 124) without QML errors.
    check "kaizian-calc (QML loads offscreen)"  "" kaizian-calc
    check "kaizian-write (QML loads offscreen)" "" kaizian-write
    check "kaizian-snap --version"        "^kaizian-snap [0-9]" kaizian-snap --version
    check "plain --version"               "^plain [0-9]" plain --version
    check "plain (QML loads offscreen)"    "" runuser -u smoke -- env QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=/tmp/rt-smoke plain /etc/hostname
    check "kaizian-snap OCR (tesseract eng)"   "eng" tesseract --list-langs
    check "qtengine platform theme loads" "" env QT_QPA_PLATFORMTHEME=qtengine QT_DEBUG_PLUGINS=0 kaizian-calc
    check "disktree (libraries resolve)" "" bash -c "ldd /usr/bin/disktree | grep -c \"not found\" | grep -qx 0 && echo resolved || ldd /usr/bin/disktree | grep \"not found\""
    check "disktree --help"               "usage: disktree|treemap" disktree --help
    echo "smoke: $pass ok, $fail failed"
    ((fail == 0))'
