#!/usr/bin/env bash
# Uses a signed archive the way a user's machine does: a clean Debian 13 container, the public
# key, a DEB822 source and plain apt over HTTP. Also checks that apt refuses the archive when
# an index was changed or another key is asked for.
#   tests/archive-test.sh [apt dir]      (docker, or podman + sudo; default out/publish/apt)
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
if [[ ${1:-} != --inside ]]; then
    A=$(realpath "${1:-$REPO/out/publish/apt}")
    . "$REPO/debs/versions.env"
    # The engine as debs/promote.sh picks it: CONTAINER_ENGINE, else docker for a user in the
    # docker group, else podman through sudo.
    engine=${CONTAINER_ENGINE:-}
    if [[ -z $engine ]] && ((EUID != 0)) && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        engine=$(command -v docker)
    fi
    if [[ -n $engine ]]; then run=("$engine"); else run=(sudo podman); fi
    exec "${run[@]}" run --rm --memory=2g --memory-swap=2g --network host -v "$A":/archive:ro -v "$REPO/tests/archive-test.sh":/t.sh:ro \
        -v "$REPO/debs/recipes/kaizian-archive-keyring/kaizian-archive-keyring.asc":/key.asc:ro "$DEBIAN_IMAGE" bash /t.sh --inside
fi
export DEBIAN_FRONTEND=noninteractive
fail=0
check() { local l=$1; shift; if "$@" >/tmp/log 2>&1; then echo "ok   $l"; else echo "FAIL $l"; tail -15 /tmp/log; fail=1; fi; }
refuse() { local l=$1; shift; if "$@" >/tmp/log 2>&1; then echo "FAIL $l"; fail=1; else echo "ok   $l"; fi; }
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
apt-get update -qq
apt-get install -y -qq --no-install-recommends python3 gpg >/dev/null 2>&1
key=/usr/share/keyrings/kaizian-archive-keyring.gpg
gpg --batch --dearmor < /key.asc > $key; chmod 0644 $key
cp -r /archive /srv/good; cp -r /archive /srv/bad
python3 - <<'PY' &
import http.server, os
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory="/srv")
    def log_message(self, f, *a):
        with open("/tmp/http.log", "a") as o: o.write(f % a + "\n")
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
open("/tmp/port.new", "w").write(str(s.server_port)); os.rename("/tmp/port.new", "/tmp/port")
s.serve_forever()
PY
for _ in {1..50}; do [[ -s /tmp/port ]] && break; sleep 0.1; done
port=$(cat /tmp/port)
src() {     # src <good|bad> <suite> <keyring>
    rm -rf /var/lib/apt/lists/127.0.0.1*
    printf 'Types: deb\nURIs: http://127.0.0.1:%s/%s\nSuites: %s\nComponents: main\nArchitectures: amd64\nSigned-By: %s\n' \
        "$port" "$1" "$2" "$3" > /etc/apt/sources.list.d/kaizian.sources
}
update() { apt-get update -o APT::Update::Error-Mode=any -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/kaizian.sources -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0; }
first=""
for d in /archive/dists/*/; do
    s=$(basename "$d")
    src good "$s" $key
    check "$s: apt accepts the signature" update
    names=$(sed -n 's/^Package: //p' "$d/main/binary-amd64/Packages" | xargs)
    [[ -n $names ]] || { echo "     (empty)"; continue; }
    # A package the suite's others break without a version (kaizian-themes breaks the themes it
    # dropped) is retired: promotions only add, so it stays in the suite, but no machine
    # installs it beside them, and apt could not install the whole suite with it.
    retired=$(python3 -c '
import re, sys
out = set()
for stanza in open(sys.argv[1]).read().split("\n\n"):
    m = re.search(r"^Breaks:(.*(?:\n .*)*)", stanza, re.M)
    for part in (m.group(1).replace("\n", " ").split(",") if m else []):
        part = part.strip()
        if part and "(" not in part:
            out.add(part.split()[0].split(":")[0])
print(" ".join(sorted(out)))' "$d/main/binary-amd64/Packages")
    if [[ -n $retired ]]; then
        names=$(tr ' ' '\n' <<<"$names" | grep -vxF -f <(tr ' ' '\n' <<<"$retired") | xargs)
        echo "     retired, left out: $retired"
    fi
    [[ -n $first ]] || first=$s
    # shellcheck disable=SC2086
    check "$s: installs $names" apt-get install -y --no-install-recommends --allow-downgrades -t trixie-backports $names
    check "$s: still trusted with the packaged key" update
done
check "indexes are fetched by hash" grep -q "by-hash/SHA256" /tmp/http.log
if [[ -z $first ]]; then echo "FAIL every suite is empty"; exit 1; fi
src good "$first" /usr/share/keyrings/debian-archive-keyring.gpg
refuse "refused with another key" update
find /srv/bad/dists/"$first" -path '*Packages*' -type l -o -path '*Packages*' -type f | xargs rm -f
find /srv/bad/dists/"$first" -path '*by-hash*' -type f -delete
sed 's/^Version: /Version: 9/' "/archive/dists/$first/main/binary-amd64/Packages" > "/srv/bad/dists/$first/main/binary-amd64/Packages"
src bad "$first" $key
refuse "refused when an index was changed" update
exit $fail
