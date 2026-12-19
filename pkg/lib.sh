#!/usr/bin/env bash
# shellcheck shell=bash
# Kaizian's package layer behind the kaizian-pkg-* commands: resolves a name through
# Kaizian's catalog (kaizian-catalog.list in /usr/share/kaizian/pkg) and installs the Debian
# packages (apt), a vendor repository's, an agent CLI (mise or the vendor's installer), or
# says plainly that Kaizian does not have it yet. An upstream (Arch) name, as a third-party
# plugin may ask for, is translated first (upstream-names.list). Names in neither are taken
# as Debian names.
# Sourced by the commands in pkg/bin (installed over $KAIZIAN_PATH/bin/kaizian-pkg-*).

KZ_PKG_DIR=${KZ_PKG_DIR:-/usr/share/kaizian/pkg}
KZ_SUITE=${KZ_SUITE:-trixie}

# kz_resolve <name>: sets KZ_KIND (apt bp build kaizian fetch repo agent script later dropped none deb),
# KZ_DEBS (Debian packages), KZ_REPO (repo:<id>: a vendor repository from repos/),
# KZ_CMD + KZ_RECIPE for agents, KZ_SCRIPT for script (an installer in install/).
kz_catalog_line() { awk -v n="$1" '!/^#/ && $1 == n { sub(/[[:space:]]+#.*/, ""); print; exit }' "$KZ_PKG_DIR/kaizian-catalog.list" 2>/dev/null; }
kz_upstream_name() { awk -v n="$1" '!/^#/ && $1 == n { print $2; exit }' "$KZ_PKG_DIR/upstream-names.list" 2>/dev/null; }
# kz_name <name>: the catalog's name for an upstream name, otherwise the name as given.
kz_name() {
    local name
    if [[ -z $(kz_catalog_line "$1") ]]; then name=$(kz_upstream_name "$1"); [[ -n $name && $name != - ]] && { echo "$name"; return; }; fi
    echo "$1"
}
kz_resolve() {
    local line name
    KZ_KIND=deb KZ_DEBS=("$1") KZ_CMD="" KZ_RECIPE="" KZ_REPO="" KZ_SCRIPT=""
    line=$(kz_catalog_line "$1")
    if [[ -z $line ]]; then
        name=$(kz_upstream_name "$1")
        if [[ $name == - ]]; then KZ_KIND=none KZ_DEBS=(); return 0; fi
        [[ -n $name ]] && { KZ_DEBS=("$name"); line=$(kz_catalog_line "$name"); }
    fi
    [[ -n $line ]] || return 0
    read -r _ KZ_KIND line <<<"$line"
    if [[ $KZ_KIND == repo:* ]]; then KZ_REPO=${KZ_KIND#repo:}; KZ_KIND=repo; fi
    case $KZ_KIND in
        agent)  read -r KZ_CMD KZ_RECIPE <<<"$line"; KZ_DEBS=() ;;
        script) read -r KZ_SCRIPT <<<"$line"; KZ_DEBS=() ;;
        *)      read -r -a KZ_DEBS <<<"$line" ;;
    esac
}

# kz_repo_get <id> <KEY>: one value from repos/<id>.repo (read, never sourced).
kz_repo_get() { awk -v k="$2" 'index($0, k "=") == 1 { print substr($0, length(k) + 2); exit }' "$KZ_PKG_DIR/repos/$1.repo"; }

# kz_repo_ensure <id>: the vendor's apt repository, added once with its key checked
# against the pinned fingerprint. A source for the same URI already there is kept.
kz_repo_ensure() {
    local id=$1 f=$KZ_PKG_DIR/repos/$1.repo uris key_url fpr keyring sources tmp got comps arch v
    [[ -f $f ]] || { echo "kaizian-pkg-add: no repository definition for $id" >&2; return 1; }
    uris=$(kz_repo_get "$id" URIS)
    v=$(kz_repo_get "$id" NO_REPO_ADD)
    [[ -n $v && ! -f $v ]] && printf 'repo_add_once="false"\nrepo_reenable_on_distupgrade="false"\n' | kz_root tee "$v" >/dev/null
    v=$(kz_repo_get "$id" DEBCONF)
    [[ -n $v ]] && { echo "$v" | kz_root debconf-set-selections || return 1; }
    if grep -rqsF -- "$uris" /etc/apt/sources.list /etc/apt/sources.list.d/; then
        return 0
    fi
    key_url=$(kz_repo_get "$id" KEY_URL) fpr=$(kz_repo_get "$id" KEY_FPR)
    keyring=$(kz_repo_get "$id" KEYRING) sources=$(kz_repo_get "$id" SOURCES)
    comps=$(kz_repo_get "$id" COMPONENTS) arch=$(kz_repo_get "$id" ARCH)
    echo "Adding the $id apt repository ($uris)..."
    tmp=$(mktemp -d)
    curl -fsSL --retry 3 -o "$tmp/key" "$key_url" || { rm -rf "$tmp"; echo "kaizian-pkg-add: could not fetch $key_url" >&2; return 1; }
    got=$(gpg --batch --quiet --homedir "$tmp" --show-keys --with-colons "$tmp/key" 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')
    if [[ $got != "$fpr" ]]; then
        rm -rf "$tmp"
        echo "kaizian-pkg-add: $id's signing key is $got, not the pinned $fpr: not added" >&2
        return 1
    fi
    gpg --batch --quiet --homedir "$tmp" --import "$tmp/key" 2>/dev/null
    gpg --batch --quiet --homedir "$tmp" --export "$fpr" > "$tmp/keyring.gpg"
    kz_root install -D -m 0644 "$tmp/keyring.gpg" "$keyring"
    {
        printf 'Types: deb\nURIs: %s\nSuites: %s\n' "$uris" "$(kz_repo_get "$id" SUITES)"
        [[ -n $comps ]] && printf 'Components: %s\n' "$comps"
        [[ -n $arch ]] && printf 'Architectures: %s\n' "$arch"
        printf 'Signed-By: %s\n' "$keyring"
    } > "$tmp/sources"
    kz_root install -D -m 0644 "$tmp/sources" "/etc/apt/sources.list.d/$sources"
    rm -rf "$tmp"
    kz_root apt-get update -qq
}

# kz_script <id> <present|install|remove>: an installer in install/<id>.sh, for apps
# published only as release files (tarballs, a .deb on GitHub). Installs run as root.
kz_script() {
    local f=$KZ_PKG_DIR/install/$1.sh
    [[ -f $f ]] || { echo "kaizian-pkg-add: no installer for $1" >&2; return 1; }
    case $2 in
        present) KZ_PKG_DIR=$KZ_PKG_DIR bash "$f" present ;;
        *)       kz_root env KZ_PKG_DIR="$KZ_PKG_DIR" bash "$f" "$2" ;;
    esac
}

# kz_gh_asset <owner/repo> <name-regex> <dest> [tag-prefix]: the matching file of the newest
# release that has one (a project may publish other platforms' releases in between), checked
# against the SHA-256 digest GitHub publishes for it, skipping prereleases. With a tag
# prefix, only releases whose tag starts with it (a repository that publishes several
# products). Prints the release tag.
kz_gh_asset() {
    local page url="" digest tag
    # Newest first; up to 500 releases, for a repository whose other releases bury this one.
    for page in 1 2 3 4 5; do
        read -r tag url digest < <(curl -fsSL --retry 3 -H 'Accept: application/vnd.github+json' \
            "https://api.github.com/repos/$1/releases?per_page=100&page=$page" | python3 -c '
import json, re, sys
for d in json.load(sys.stdin):
    if d.get("draft") or d.get("prerelease") or not d["tag_name"].startswith(sys.argv[2]):
        continue
    hit = [a for a in d.get("assets", []) if re.fullmatch(sys.argv[1], a["name"])]
    if hit:
        print(d["tag_name"], hit[0]["browser_download_url"], hit[0].get("digest") or "-")
        break
' "$2" "${4:-}")
        [[ -n $url ]] && break
        [[ -z ${4:-} ]] && break     # without a prefix, the newest 100 are enough
    done
    [[ -n $url && $digest == sha256:* ]] || { echo "no checked release file matching $2 in $1" >&2; return 1; }
    curl -fsSL --retry 3 -o "$3" "$url" || return 1
    echo "${digest#sha256:}  $3" | sha256sum -c --quiet - || { rm -f "$3"; return 1; }
    echo "$tag"
}

# kz_fetch <url> <sha256> <dest>: a release file pinned by its SHA-256, as Kaizian's own forks
# publish them; removed again when the sum does not match.
kz_fetch() {
    curl -fsSL --retry 3 -o "$3" "$1" || return 1
    echo "$2  $3" | sha256sum -c --quiet - || { rm -f "$3"; echo "$1: not the pinned SHA-256" >&2; return 1; }
}

# kz_deb_from_tree <dir> <name> <version> <depends> <description>: a Debian package of the
# files in dir, installed with what it needs, so apt knows every file and removes them all.
# For an app published only as a tarball.
kz_deb_from_tree() {
    local dir=$1 deb
    deb=$(dirname "$dir")/$2.deb
    install -d -m 0755 "$dir/DEBIAN"
    printf 'Package: %s\nVersion: %s\nArchitecture: amd64\nMaintainer: Kaizian <root@localhost>\nInstalled-Size: %s\nDepends: %s\nDescription: %s\n' \
        "$2" "$3" "$(du -sk "$dir" | cut -f1)" "$4" "$5" > "$dir/DEBIAN/control"
    chmod -R u+rwX,go+rX,go-w "$dir"
    dpkg-deb --root-owner-group -Zxz -z1 --build "$dir" "$deb" >/dev/null || return 1
    chmod 0644 "$deb"
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$deb" >/dev/null
}

kz_deb_installed() { [[ $(dpkg-query -W -f '${db:Status-Abbrev}' "$1" 2>/dev/null) == ii* ]]; }

# kz_agent_path <command>: where the agent's command is, outside Kaizian's account shims.
kz_agent_path() { type -aP "$1" 2>/dev/null | grep -vFm1 /kaizian/agent-accounts/bin/; }

# kz_present <name>: 0 when Kaizian may consider the package installed.
kz_present() {
    local d
    kz_resolve "$1"
    case $KZ_KIND in
        build | fetch | none) return 0 ;;      # part of the Kaizian image, or not needed
        later | dropped) return 1 ;;
        agent) kz_agent_path "$KZ_CMD" >/dev/null ;;
        script) kz_script "$KZ_SCRIPT" present ;;
        *) for d in "${KZ_DEBS[@]}"; do kz_deb_installed "$d" || return 1; done ;;
    esac
}

kz_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

# Refresh apt's lists when they are missing or older than a day.
kz_apt_fresh() {
    local stamp=/var/lib/apt/periodic/update-success-stamp lists
    lists=$(find /var/lib/apt/lists -maxdepth 1 -name '*_Packages' -mmin -1440 -print -quit 2>/dev/null)
    [[ -n $lists || ( -f $stamp && -n $(find "$stamp" -mmin -1440 2>/dev/null) ) ]] && return 0
    kz_root apt-get update -qq
}

kz_apt_install() {   # kz_apt_install <apt|bp> deb...
    local from=$1; shift
    (($#)) || return 0
    kz_apt_fresh || return 1
    # shellcheck disable=SC2046
    kz_root env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        $([[ $from == bp ]] && echo -t "${KZ_SUITE}-backports") -- "$@"
}

kz_agent_install() {   # kz_agent_install <command> <recipe>
    local cmd=$1 recipe=$2 tool shim tmp
    if ((EUID == 0)); then
        echo "kaizian-pkg-add: agent CLIs install for your desktop user; run this without sudo." >&2
        return 1
    fi
    mkdir -p "$HOME/.local/bin"
    case $recipe in
        mise:*)
            tool=${recipe#mise:}
            command -v mise >/dev/null || { echo "kaizian-pkg-add: mise is missing" >&2; return 1; }
            # npm tools run on mise's Node LTS: Debian's Node is older than some agents need.
            if [[ $tool == npm:* ]] && ! mise which node >/dev/null 2>&1; then
                MISE_MINIMUM_RELEASE_AGE=0 mise use -g --quiet node@lts || return 1
            fi
            MISE_MINIMUM_RELEASE_AGE=0 mise use -g --quiet "$tool" || return 1
            mise reshim >/dev/null 2>&1 || true
            # A link to mise's shim puts the command on PATH even where mise is not activated
            # (launchers, Kaizian's checks), and keeps working across upgrades.
            shim=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims/$cmd
            [[ -x $shim ]] || { echo "kaizian-pkg-add: $tool installed no $cmd" >&2; return 1; }
            ln -sfn "$shim" "$HOME/.local/bin/$cmd"
            ;;
        gh:*)
            # gh:<owner/repo>:<file-regex>: the newest release with that file, checked against
            # GitHub's digest, unpacked into ~/.local/share/kaizian/agents/<command>.
            # An optional :<tag-prefix> after the regex picks that release line.
            local spec=${recipe#gh:} repo regex prefix="" dir bin
            repo=${spec%%:*} regex=${spec#*:}
            [[ $regex == *:* ]] && { prefix=${regex#*:}; regex=${regex%%:*}; }
            tmp=$(mktemp -d)
            kz_gh_asset "$repo" "$regex" "$tmp/asset" "$prefix" >/dev/null || { rm -rf "$tmp"; return 1; }
            dir=${XDG_DATA_HOME:-$HOME/.local/share}/kaizian/agents/$cmd
            rm -rf "$dir"; mkdir -p "$dir"
            case $(file -b --mime-type "$tmp/asset") in
                application/gzip | application/x-gzip)
                    if tar -tzf "$tmp/asset" >/dev/null 2>&1; then tar -xzf "$tmp/asset" -C "$dir"
                    else gunzip -c "$tmp/asset" > "$dir/$cmd"; fi ;;
                application/x-xz) tar -xJf "$tmp/asset" -C "$dir" ;;
                *) cp "$tmp/asset" "$dir/$cmd" ;;
            esac
            rm -rf "$tmp"
            bin=$(find "$dir" -type f -name "$cmd" | head -1)
            # A release that names its program otherwise (agy ships as "antigravity"): its
            # one executable, if it has exactly one.
            if [[ -z $bin ]] && [[ $(find "$dir" -type f -perm -u+x | wc -l) == 1 ]]; then
                bin=$(find "$dir" -type f -perm -u+x)
            fi
            [[ -n $bin ]] || { echo "kaizian-pkg-add: no $cmd in $repo's release" >&2; return 1; }
            chmod 0755 "$bin"
            ln -sfn "$bin" "$HOME/.local/bin/$cmd"
            ;;
        kaizian:*)
            # A Kaizian installer for an agent its vendor publishes elsewhere (install/<id>.sh).
            bash "$KZ_PKG_DIR/install/${recipe#kaizian:}.sh" install || return 1
            ;;
        script:*)
            tmp=$(mktemp)
            curl -fsSL --retry 3 "${recipe#script:}" -o "$tmp" || { rm -f "$tmp"; return 1; }
            bash "$tmp" </dev/null; local rc=$?
            rm -f "$tmp"
            ((rc == 0)) || return 1
            ;;
        *) echo "kaizian-pkg-add: unknown recipe $recipe" >&2; return 1 ;;
    esac
    PATH=$HOME/.local/bin:$PATH kz_agent_path "$cmd" >/dev/null
}

# kz_add <name...>: install every name that is missing; 1 if any could not be installed.
kz_add() {
    local n apt=() bp=() agents=() scripts=() repos=() unavailable=() dropped=() rc=0
    for n in "$@"; do
        kz_present "$n" && continue
        case $KZ_KIND in
            apt | deb | kaizian | repo) apt+=("${KZ_DEBS[@]}"); [[ -n $KZ_REPO ]] && repos+=("$KZ_REPO") ;;
            bp)     bp+=("${KZ_DEBS[@]}") ;;
            agent)  agents+=("$KZ_CMD $KZ_RECIPE") ;;
            script) scripts+=("$KZ_SCRIPT") ;;
            dropped) dropped+=("$n") ;;
            *)      unavailable+=("$n") ;;
        esac
    done
    local r
    for r in "${repos[@]}"; do kz_repo_ensure "$r" || rc=1; done
    for r in "${scripts[@]}"; do kz_apt_fresh; kz_script "$r" install || rc=1; done
    if ((${#unavailable[@]})); then
        echo -e "\033[33mNot available on Kaizian yet: ${unavailable[*]}\033[0m" >&2
        rc=1
    fi
    if ((${#dropped[@]})); then
        echo -e "\033[33mNot shipped on Kaizian: ${dropped[*]}\033[0m" >&2
        rc=1
    fi
    kz_apt_install bp "${bp[@]}" || rc=1
    kz_apt_install apt "${apt[@]}" || rc=1
    local a
    for a in "${agents[@]}"; do
        # shellcheck disable=SC2086
        kz_agent_install $a || rc=1
    done
    for n in "$@"; do
        [[ " ${unavailable[*]} ${dropped[*]} " == *" $n "* ]] && continue
        kz_present "$n" || { echo -e "\033[31mError: Package '$n' did not install\033[0m" >&2; rc=1; }
    done
    return $rc
}

# kz_drop <name...>: remove what is installed (Debian packages and agents).
kz_drop() {
    local n d debs=()
    for n in "$@"; do
        kz_resolve "$n"
        case $KZ_KIND in
            apt | bp | deb | kaizian | repo) for d in "${KZ_DEBS[@]}"; do kz_deb_installed "$d" && debs+=("$d"); done ;;
            script) kz_script "$KZ_SCRIPT" remove || true ;;
            agent)
                if [[ $KZ_RECIPE == mise:* ]]; then
                    mise unuse -g "${KZ_RECIPE#mise:}" >/dev/null 2>&1 || true
                    rm -f "$HOME/.local/bin/$KZ_CMD"
                fi ;;
        esac
    done
    ((${#debs[@]})) || return 0
    kz_root env DEBIAN_FRONTEND=noninteractive apt-get purge -y --auto-remove -- "${debs[@]}"
}
