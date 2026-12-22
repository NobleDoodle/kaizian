#!/bin/bash
# The ISO build with its network fenced (ROADMAP 2H): every build container sits on an
# internal Docker network whose only way out is a small proxy that allows the hosts in
# tests/fenced-build.allow. Anything else is refused, so a download the list does not
# name fails the build instead of passing unseen. Needs Docker with working bridged
# networking (not Kaizian's own firewall, which blocks routed traffic).
#
#   tests/fenced-build.sh build [OUT]   set up the fence, run iso/build.sh behind it,
#                                       write OUT/fence-report.txt, take the fence down
#   tests/fenced-build.sh up | down     the fence alone
#   tests/fenced-build.sh report [OUT]  hosts reached and refused so far
#
# APT_PROXY on the host (an apt cache at 127.0.0.1 or another address) is kept: the
# proxy forwards Debian's hosts to it. Other variables (LIVE_SESSION, KAIZIAN_CACHE,
# PODMAN, which defaults to docker here...) pass through to iso/build.sh.
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export PODMAN=${PODMAN:-docker}
read -ra ENGINE <<<"$PODMAN"
NET=kz-fence
PROXY=kz-fence-proxy
IMG=kz-fence-proxy:1
PORT=8888
CONF=${FENCE_DIR:-/var/tmp/kz-fence}

proxy_conf() {
    local upstream=""
    if [[ -n ${APT_PROXY:-} ]]; then
        local hp=${APT_PROXY#http://}; hp=${hp%%/*}
        local host=${hp%%:*} port=${hp##*:}
        # The proxy runs on the default bridge: the host is that bridge's gateway.
        if [[ $host == 127.* || $host == localhost ]]; then
            host=$("${ENGINE[@]}" network inspect bridge -f '{{range .IPAM.Config}}{{.Gateway}}{{end}}')
        fi
        upstream="Upstream http $host:$port \".debian.org\""
    fi
    mkdir -p "$CONF"
    cat > "$CONF/tinyproxy.conf" <<EOF
User nobody
Group nogroup
Port $PORT
Timeout 900
MaxClients 200
LogLevel Info
Allow 0.0.0.0/0
DisableViaHeader Yes
FilterType ere
FilterURLs Off
FilterCaseSensitive Off
FilterDefaultDeny Yes
Filter "/etc/tinyproxy/allow"
ConnectPort 443
ConnectPort 80
$upstream
EOF
    # The list as patterns: ".example.org" also matches its subdomains.
    grep -vE '^\s*(#|$)' "$REPO/tests/fenced-build.allow" | while read -r h; do
        if [[ $h == .* ]]; then h=${h#.}; printf '^(.+\\.)?%s$\n' "${h//./\\.}"
        else printf '^%s$\n' "${h//./\\.}"; fi
    done > "$CONF/allow"
}

up() {
    down >/dev/null 2>&1 || true
    if ! "${ENGINE[@]}" image inspect "$IMG" >/dev/null 2>&1; then
        local bargs=(--network host)
        [[ -n ${APT_PROXY:-} ]] && bargs+=(--build-arg "http_proxy=$APT_PROXY")
        printf 'FROM docker.io/library/debian:trixie\nRUN apt-get update -qq && apt-get install -y -qq --no-install-recommends tinyproxy-bin >/dev/null && rm -rf /var/lib/apt/lists/*\n' |
            "${ENGINE[@]}" build -q "${bargs[@]}" -t "$IMG" - >/dev/null
    fi
    proxy_conf
    "${ENGINE[@]}" network create --internal "$NET" >/dev/null
    "${ENGINE[@]}" run -d --name "$PROXY" --network bridge -v "$CONF":/etc/tinyproxy:ro \
        "$IMG" tinyproxy -d -c /etc/tinyproxy/tinyproxy.conf >/dev/null
    "${ENGINE[@]}" network connect "$NET" "$PROXY"
    # Through the fence: an allowed host answers, an unlisted one is refused, and
    # nothing gets out without the proxy.
    local probe=(run --rm --network "$NET" docker.io/library/debian:trixie bash -c)
    grep -q ' 200 ' < <("${ENGINE[@]}" "${probe[@]}" "exec 3<>/dev/tcp/$PROXY/$PORT && printf 'HEAD http://deb.debian.org/debian/dists/trixie/Release HTTP/1.0\r\nHost: deb.debian.org\r\n\r\n' >&3 && head -1 <&3") ||
        { echo "fence: Debian not reachable through the proxy" >&2; return 1; }
    grep -q ' 403 ' < <("${ENGINE[@]}" "${probe[@]}" "exec 3<>/dev/tcp/$PROXY/$PORT && printf 'HEAD http://example.com/ HTTP/1.0\r\nHost: example.com\r\n\r\n' >&3 && head -1 <&3") ||
        { echo "fence: an unlisted host was not refused" >&2; return 1; }
    if "${ENGINE[@]}" "${probe[@]}" 'timeout 5 bash -c "exec 3<>/dev/tcp/1.1.1.1/443"' 2>/dev/null; then
        echo "fence: the network reaches out without the proxy" >&2; return 1
    fi
    echo "fence up: network $NET, proxy http://$PROXY:$PORT, $(wc -l < "$CONF/allow") allowed hosts"
}

down() {
    [[ -n ${1:-} ]] && "${ENGINE[@]}" logs "$PROXY" > "$1" 2>&1 || true
    "${ENGINE[@]}" rm -f "$PROXY" >/dev/null 2>&1 || true
    "${ENGINE[@]}" network rm "$NET" >/dev/null 2>&1 || true
}

# report <proxy log> <out>: every host asked for, and the ones refused.
report() {
    local log=$1 out=$2
    {
        echo "Fenced build, $(date -u +%FT%TZ), commit $(git -C "$REPO" rev-parse --short HEAD)"
        echo; echo "Refused (not in tests/fenced-build.allow):"
        grep -oE 'refused on filtered domain "[^"]+"' "$log" | cut -d'"' -f2 | sort | uniq -c | sort -rn || true
        echo; echo "Reached:"
        grep -oE 'Request \(file descriptor [0-9]+\): (CONNECT [^ :]+|[A-Z]+ https?://[^/: ]+)' "$log" |
            sed -E 's#.*(CONNECT |://)##' | sort | uniq -c | sort -rn || true
    } > "$out"
    cat "$out"
}

case ${1:-} in
up) up ;;
down) down ;;
report)
    OUT=${2:-$REPO/out}; "${ENGINE[@]}" logs "$PROXY" > "$OUT/fence-proxy.log" 2>&1
    report "$OUT/fence-proxy.log" "$OUT/fence-report.txt" ;;
build)
    OUT=${2:-$REPO/out}; mkdir -p "$OUT"
    up
    rc=0
    KAIZIAN_BUILD_NET=$NET KAIZIAN_BUILD_PROXY=http://$PROXY:$PORT APT_PROXY=http://$PROXY:$PORT \
        "$REPO/iso/build.sh" "$OUT" || rc=$?
    down "$OUT/fence-proxy.log"
    report "$OUT/fence-proxy.log" "$OUT/fence-report.txt"
    echo "fenced build exit: $rc"
    exit "$rc" ;;
*) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
