#!/usr/bin/env bash
# shellcheck shell=bash
# Kaizian's package layer behind Omarchy's omarchy-pkg-* commands: Omarchy asks for Arch
# package names; this resolves them through the maps in /usr/share/kaizian/pkg and
# installs the Debian packages (apt), an agent CLI (mise or the vendor's installer), or
# says plainly that Kaizian does not have it yet. Names in no map are taken as Debian names.
# Sourced by the commands in pkg/bin (installed over $OMARCHY_PATH/bin/omarchy-pkg-*).

KZ_PKG_DIR=${KZ_PKG_DIR:-/usr/share/kaizian/pkg}
KZ_SUITE=${KZ_SUITE:-trixie}

# kz_resolve <name>: sets KZ_KIND (apt bp build fetch repo agent later none deb) and
# KZ_DEBS (Debian packages), KZ_CMD + KZ_RECIPE for agents.
kz_resolve() {
    local line
    KZ_KIND=deb KZ_DEBS=("$1") KZ_CMD="" KZ_RECIPE=""
    line=$(awk -v n="$1" '!/^#/ && $1 == n { sub(/[[:space:]]+#.*/, ""); print; exit }' "$KZ_PKG_DIR"/*.map 2>/dev/null)
    [[ -n $line ]] || return 0
    read -r _ KZ_KIND line <<<"$line"
    case $KZ_KIND in
        agent) read -r KZ_CMD KZ_RECIPE <<<"$line"; KZ_DEBS=() ;;
        *)     read -r -a KZ_DEBS <<<"$line" ;;
    esac
}

kz_deb_installed() { [[ $(dpkg-query -W -f '${db:Status-Abbrev}' "$1" 2>/dev/null) == ii* ]]; }

# kz_agent_path <command>: where the agent's command is, outside Omarchy's account shims.
kz_agent_path() { type -aP "$1" 2>/dev/null | grep -vFm1 /omarchy/agent-accounts/bin/; }

# kz_present <name>: 0 when Omarchy may consider the package installed.
kz_present() {
    local d
    kz_resolve "$1"
    case $KZ_KIND in
        build | fetch | none) return 0 ;;      # part of the Kaizian image, or not needed
        later) return 1 ;;
        agent) kz_agent_path "$KZ_CMD" >/dev/null ;;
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
        echo "omarchy-pkg-add: agent CLIs install for your desktop user; run this without sudo." >&2
        return 1
    fi
    mkdir -p "$HOME/.local/bin"
    case $recipe in
        mise:*)
            tool=${recipe#mise:}
            command -v mise >/dev/null || { echo "omarchy-pkg-add: mise is missing" >&2; return 1; }
            # npm tools run on mise's Node LTS: Debian's Node is older than some agents need.
            if [[ $tool == npm:* ]] && ! mise which node >/dev/null 2>&1; then
                MISE_MINIMUM_RELEASE_AGE=0 mise use -g --quiet node@lts || return 1
            fi
            MISE_MINIMUM_RELEASE_AGE=0 mise use -g --quiet "$tool" || return 1
            mise reshim >/dev/null 2>&1 || true
            # A link to mise's shim puts the command on PATH even where mise is not activated
            # (launchers, Omarchy's checks), and keeps working across upgrades.
            shim=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims/$cmd
            [[ -x $shim ]] || { echo "omarchy-pkg-add: $tool installed no $cmd" >&2; return 1; }
            ln -sfn "$shim" "$HOME/.local/bin/$cmd"
            ;;
        script:*)
            tmp=$(mktemp)
            curl -fsSL --retry 3 "${recipe#script:}" -o "$tmp" || { rm -f "$tmp"; return 1; }
            bash "$tmp" </dev/null; local rc=$?
            rm -f "$tmp"
            ((rc == 0)) || return 1
            ;;
        *) echo "omarchy-pkg-add: unknown recipe $recipe" >&2; return 1 ;;
    esac
    PATH=$HOME/.local/bin:$PATH kz_agent_path "$cmd" >/dev/null
}

# kz_add <name...>: install every name that is missing; 1 if any could not be installed.
kz_add() {
    local n apt=() bp=() agents=() unavailable=() rc=0
    for n in "$@"; do
        kz_present "$n" && continue
        case $KZ_KIND in
            apt | deb | repo) apt+=("${KZ_DEBS[@]}") ;;
            bp)    bp+=("${KZ_DEBS[@]}") ;;
            agent) agents+=("$KZ_CMD $KZ_RECIPE") ;;
            *)     unavailable+=("$n") ;;
        esac
    done
    if ((${#unavailable[@]})); then
        echo -e "\033[33mNot available on Kaizian yet: ${unavailable[*]}\033[0m" >&2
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
        [[ " ${unavailable[*]} " == *" $n "* ]] && continue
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
            apt | bp | deb | repo) for d in "${KZ_DEBS[@]}"; do kz_deb_installed "$d" && debs+=("$d"); done ;;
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
