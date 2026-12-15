#!/bin/bash
# Sublime Text (upstream package: sublime-text-4) from Sublime's own apt repository, without adding
# it to apt: Debian 13's sqv rejects Sublime's key (its subkey binding is SHA-1), so apt
# can't use the repository at all. GnuPG still checks it: the signed InRelease is verified
# against the pinned key, the package index against the InRelease's SHA-256, and the .deb
# against the index's SHA-256, then apt installs the file.
#   sublime-text.sh present|install|remove        (install and remove as root)
set -euo pipefail
BASE=https://download.sublimetext.com
KEY_URL=$BASE/sublimehq-pub.gpg
KEY_FPR=1EDDE2CDFC025D17F6DA9EC0ADAE6AD28A8F901A
REPO=$BASE/apt/stable

case ${1:-} in
present) command -v subl >/dev/null ;;
install)
    tmp=$(mktemp -d); chmod 0755 "$tmp"; trap 'rm -rf "$tmp"' EXIT
    export GNUPGHOME=$tmp/gnupg; mkdir -m 0700 "$GNUPGHOME"
    curl -fsSL --retry 3 -o "$tmp/key" "$KEY_URL"
    got=$(gpg --batch --quiet --show-keys --with-colons "$tmp/key" | awk -F: '$1 == "fpr" { print $10; exit }')
    [[ $got == "$KEY_FPR" ]] || { echo "Sublime's key is $got, not the pinned $KEY_FPR" >&2; exit 1; }
    gpg --batch --quiet --import "$tmp/key" 2>/dev/null
    curl -fsSL --retry 3 -o "$tmp/InRelease" "$REPO/InRelease"
    # The signature must come from the pinned key (or one of its subkeys).
    gpg --batch --status-fd 3 --output "$tmp/Release" --decrypt "$tmp/InRelease" 3>"$tmp/status" 2>/dev/null
    awk -v want="$KEY_FPR" '$2 == "VALIDSIG" && $NF == want { ok = 1 } END { exit !ok }' "$tmp/status" ||
        { echo "Sublime's InRelease is not signed by $KEY_FPR" >&2; exit 1; }
    want=$(awk '/^SHA256:/ { s = 1; next } /^[^ ]/ { s = 0 } s && $3 == "Packages" { print $1; exit }' "$tmp/Release")
    [[ -n $want ]] || { echo "no Packages in Sublime's Release" >&2; exit 1; }
    curl -fsSL --retry 3 -o "$tmp/Packages" "$REPO/Packages"
    echo "$want  $tmp/Packages" | sha256sum -c --quiet -
    # The newest sublime-text for amd64.
    read -r file sum ver < <(python3 - "$tmp/Packages" <<'PY'
import subprocess, sys
best = None
for stanza in open(sys.argv[1]).read().split("\n\n"):
    f = dict(l.split(": ", 1) for l in stanza.splitlines() if ": " in l and not l.startswith(" "))
    if f.get("Package") != "sublime-text" or f.get("Architecture") not in ("amd64", "all"):
        continue
    if best is None or subprocess.run(["dpkg", "--compare-versions", f["Version"], "gt", best["Version"]]).returncode == 0:
        best = f
if best:
    print(best["Filename"], best["SHA256"], best["Version"])
PY
)
    [[ -n ${file:-} ]] || { echo "no sublime-text in Sublime's index" >&2; exit 1; }
    echo "Sublime Text $ver"
    # The index gives paths from the site root (files/...), as a flat repository may.
    curl -fsSL --retry 3 -o "$tmp/sublime-text.deb" "$BASE/$file"
    echo "$sum  $tmp/sublime-text.deb" | sha256sum -c --quiet -
    chmod 0644 "$tmp/sublime-text.deb"
    apt-get install -y --no-install-recommends "$tmp/sublime-text.deb" >/dev/null
    ;;
remove) apt-get purge -y sublime-text >/dev/null 2>&1 || true ;;
*) echo "usage: $0 present|install|remove" >&2; exit 2 ;;
esac
