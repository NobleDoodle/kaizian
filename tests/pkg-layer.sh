#!/usr/bin/env bash
# Tests Kaizian's kaizian-pkg-* layer (pkg/) in a Debian 13 container: the catalog and upstream names,
# present/missing, apt and backports installs, "not yet" answers, and an agent CLI
# installed through mise for an ordinary user.
#   tests/pkg-layer.sh      (PODMAN: debs/lib.sh; network)
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
die() { echo "pkg-layer: $*" >&2; exit 1; }
# shellcheck source=../debs/lib.sh
. "$REPO/debs/lib.sh"
"${podman[@]}" run --rm --memory=3g -v "$REPO":/src:ro,Z docker.io/library/debian:trixie bash -c '
    set -uo pipefail
    export DEBIAN_FRONTEND=noninteractive
    sed -i "s/^Components: main$/Components: main contrib non-free non-free-firmware/" /etc/apt/sources.list.d/debian.sources
    echo "deb http://deb.debian.org/debian trixie-backports main contrib non-free" > /etc/apt/sources.list.d/backports.list
    apt-get update -qq >/dev/null
    apt-get install -y -qq --no-install-recommends sudo curl ca-certificates gpg libatomic1 >/dev/null
    # mise from its repo, as chroot/desktop.sh does
    curl -fsSL https://mise.jdx.dev/gpg-key.pub | gpg --dearmor > /etc/apt/keyrings/mise.gpg 2>/dev/null || { mkdir -p /etc/apt/keyrings; curl -fsSL https://mise.jdx.dev/gpg-key.pub | gpg --dearmor > /etc/apt/keyrings/mise.gpg; }
    printf "Types: deb\nURIs: https://mise.jdx.dev/deb\nSuites: stable\nComponents: main\nArchitectures: amd64\nSigned-By: /etc/apt/keyrings/mise.gpg\n" > /etc/apt/sources.list.d/mise.sources
    apt-get update -qq >/dev/null && apt-get install -y -qq mise >/dev/null
    install -D -m 0644 /src/pkg/lib.sh /usr/share/kaizian/pkg/lib.sh
    install -m 0644 /src/packages/{kaizian-catalog,upstream-names,kaizian-desktop}.list /usr/share/kaizian/pkg/
    install -m 0755 /src/pkg/bin/kaizian-pkg-* /usr/local/bin/
    useradd -m -s /bin/bash tester && echo "tester ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/tester

    pass=0 fail=0
    t() {   # t <label> <expected rc> <command...>  (as tester)
        local label=$1 want=$2; shift 2
        local out; out=$(runuser -u tester -- env HOME=/home/tester PATH=/home/tester/.local/bin:/usr/local/bin:/usr/bin:/bin "$@" 2>&1); local rc=$?
        if [[ $rc == "$want" ]]; then echo "ok   $label"; pass=$((pass + 1))
        else echo "FAIL $label (rc $rc, want $want)"; echo "$out" | tail -4 | sed "s/^/     /"; fail=$((fail + 1)); fi
    }
    t "present: extra built into the image (gpu-screen-recorder)" 0 kaizian-pkg-present gpu-screen-recorder
    t "present: not needed on Debian (pacman)"                   0 kaizian-pkg-present pacman
    t "missing: github-cli before install"                       0 kaizian-pkg-missing github-cli
    t "add: github-cli -> gh (apt)"                              0 kaizian-pkg-add github-cli
    t "present: github-cli after install"                        0 kaizian-pkg-present github-cli
    t "missing: false once installed"                            1 kaizian-pkg-missing github-cli
    t "add: ydotool (backports)"                                 0 kaizian-pkg-add ydotool
    t "add: helix is not available yet -> fails"                 1 kaizian-pkg-add helix
    t "add: Debian name not in the catalog (cowsay)"                 0 kaizian-pkg-add cowsay
    t "drop: cowsay"                                             0 kaizian-pkg-drop cowsay
    t "missing: cowsay after drop"                               0 kaizian-pkg-missing cowsay
    t "present: gh by its catalog name"                         0 kaizian-pkg-present gh
    t "curated agent: openai-codex via mise (Node LTS)"          0 kaizian-pkg-add-curated openai-codex
    t "agent command on PATH without mise activation"            0 bash -c "codex --version"
    t "present: openai-codex"                                    0 kaizian-pkg-present openai-codex
    t "curated agent: claude-code via its own installer"         0 kaizian-pkg-add-curated claude-code
    t "claude on PATH"                                           0 bash -c "claude --version"
    t "queue: deferred add writes the queue"                     0 env KAIZIAN_PKG_DEFER=1 KAIZIAN_PKG_QUEUE_FILE=/tmp/q kaizian-pkg-add rlwrap
    t "queue: next add flushes it"                               0 env KAIZIAN_PKG_QUEUE_FILE=/tmp/q kaizian-pkg-add
    t "present: rlwrap from the queue"                           0 kaizian-pkg-present rlwrap
    echo "pkg-layer: $pass ok, $fail failed"
    ((fail == 0))'
