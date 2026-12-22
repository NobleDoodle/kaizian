#!/usr/bin/env bash
# shellcheck shell=bash disable=SC2034 # sets variables install.sh reads
# Shared helpers for the installer (live ISO side) and the chroot stage.
# Prompt and apt helpers adapted from KiziCat/debian_gaming (GPL-3.0).

C_RED=$'\e[31m'; C_GRN=$'\e[32m'; C_YEL=$'\e[33m'; C_BLU=$'\e[34m'; C_RST=$'\e[0m'

# The TUI (lib/ui.sh) when a terminal is there; plain prompts otherwise.
_common_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=ui.sh
source "$_common_dir/ui.sh"
UI_ASKING=0

log()  { echo "${C_GRN}[+]${C_RST} $*"; }
info() { echo "${C_BLU}[i]${C_RST} $*"; }
warn() {
    if ((UI && UI_ASKING)); then ui_error "$*"; else echo "${C_YEL}[!]${C_RST} $*" >&2; fi
}
die()  { ui_done; echo "${C_RED}[x]${C_RST} $*" >&2; exit 1; }

# ask_into VAR "Label" [default] -> VAR = the answer (or the default)
ask_into() {
    local __var=$1 label=$2 default=${3:-} reply
    if ((UI && UI_ASKING)); then
        ui_field "$label:" "$default"
        IFS= read -r reply </dev/tty || { ui_done; echo "No terminal to ask on" >&2; return 1; }
        printf '%s[?25l' "$E"
    else
        read -r -p "$label${default:+ [$default]}: " reply </dev/tty || { echo "No terminal to ask on" >&2; return 1; }
    fi
    printf -v "$__var" '%s' "${reply:-$default}"
}

# ask "Label" [default] -> prints the answer (plain flows only: a subshell can't draw the TUI)
ask() { local __a; ask_into __a "$@" && echo "$__a"; }

# prompt_var VAR "Label" [default] -> skipped when VAR is already set (unattended runs)
prompt_var() {
    local var=$1
    [[ -n ${!var:-} ]] && return 0
    ask_into "$var" "$2" "${3:-}"
}

# prompt_secret VAR "Label" -> asks twice, never echoes the text, refuses empty or mismatched input
prompt_secret() {
    local var=$1 p1 p2
    [[ -n ${!var:-} ]] && return 0
    while :; do
        if ((UI && UI_ASKING)); then
            ((UI_BOX >= 2)) || ui_box 2
            UI_FIELD=0
            ui_field "$2:"; ui_read_secret p1
            ui_field "Repeat it:"; ui_read_secret p2
            printf '%s[?25l' "$E"
        else
            read -rsp "$2: " p1 </dev/tty; echo
            read -rsp "Repeat it: " p2 </dev/tty; echo
        fi
        [[ -n $p1 && $p1 == "$p2" ]] && break
        warn "Empty or not the same, try again."
        UI_REUSE=0
    done
    printf -v "$var" '%s' "$p1"
}

# pick_disk [excluded-disk] -> sets DISK from a numbered list
pick_disk() {
    local exclude=${1:-} i=0 line choice w=0 d
    local -a names=() sizes=() descs=()
    ((UI && UI_ASKING)) || { echo; info "Disks:"; }
    while IFS= read -r line; do
        local NAME="" SIZE="" TYPE="" TRAN="" MODEL=""
        eval "$line"   # lsblk -P prints KEY="value" pairs
        [[ $TYPE == disk && $NAME != "$exclude" && $NAME != /dev/zram* ]] || continue
        i=$((i + 1)); names+=("$NAME"); sizes+=("$SIZE")
        d="${MODEL:-unknown model}${TRAN:+ · $TRAN}"; descs+=("$d"); ((${#d} > w)) && w=${#d}
    done < <(lsblk -dpn -P -o NAME,SIZE,TYPE,TRAN,MODEL 2>/dev/null)
    ((i)) || die "No disk to install to."
    if ((UI && UI_ASKING)); then
        local -a items=()
        for ((d = 0; d < i; d++)); do
            items+=("$(printf '%-14s %8s  %s' "${names[d]}" "${sizes[d]}" "${descs[d]}")|${names[d]}")
        done
        ui_select DISK "Install to which disk?" list "${names[0]}" "${items[@]}"
        return 0
    fi
    for ((d = 0; d < i; d++)); do
        printf '  %d) %-14s %8s  %s\n' $((d + 1)) "${names[d]}" "${sizes[d]}" "${descs[d]}"
    done
    ((UI && UI_ASKING)) || echo
    while :; do
        ask_into choice "Install to which disk? (number)"
        if [[ $choice =~ ^[0-9]+$ ]] && ((choice >= 1 && choice <= i)); then
            DISK=${names[choice - 1]}
            return 0
        fi
        warn "Enter a number from 1 to $i."
    done
}

# pick_timezone [default] -> sets TIMEZONE; takes "America/Chicago", "chicago", "new york"...
pick_timezone() {
    local default=${1:-UTC} all input key hit choice z i
    local -a hits
    all=$(timedatectl list-timezones 2>/dev/null) || all=""
    [[ -n $all ]] || all=$(awk '$1=="Z"{print $2} $1=="L"{print $3}' /usr/share/zoneinfo/tzdata.zi 2>/dev/null | sort -u)
    if [[ -z $all ]]; then TIMEZONE=$default; warn "No timezone database, using $default"; return 0; fi
    if ((UI && UI_ASKING)); then
        local -a items=()
        while IFS= read -r z; do [[ -n $z ]] && items+=("${z//_/ }|$z"); done <<<"$all"
        ui_select TIMEZONE "Timezone" filter "$default" "${items[@]}"
        return 0
    fi
    local step=${UI_STEP:-0} title=${UI_TITLE:-} ; local -a hints=("${UI_HINTS[@]}")
    while :; do
        ask_into input "Timezone" "$default"
        key=${input,,}; key=${key// /_}
        hit=$(grep -ixF -- "$key" <<<"$all" | head -n1) || true
        if [[ -z $hit ]]; then
            mapfile -t hits < <(awk -F/ -v k="$key" 'tolower($NF)==k' <<<"$all")
            ((${#hits[@]})) || mapfile -t hits < <(grep -iF -- "$key" <<<"$all" | head -n 12)
            if ((${#hits[@]} == 0)); then
                warn "No timezone matches '$input'."; continue
            elif ((${#hits[@]} == 1)); then
                hit=${hits[0]}
            else
                if ((UI && UI_ASKING)); then ui_screen "$step" "$title" "Several match '$input':"; fi
                i=0
                for z in "${hits[@]}"; do
                    i=$((i + 1))
                    if ((UI && UI_ASKING)); then ui_line "${U_MAG}$(printf '%2d' "$i")  ${U_TXT}${z}"; else printf '  %2d) %s\n' "$i" "$z"; fi
                done
                ask_into choice "Number (Enter searches again)"
                if ((UI && UI_ASKING)); then ui_screen "$step" "$title" "${hints[@]}"; fi
                [[ $choice =~ ^[0-9]+$ ]] && ((choice >= 1 && choice <= ${#hits[@]})) || continue
                hit=${hits[choice - 1]}
            fi
        fi
        TIMEZONE=$hit; return 0
    done
}

# kb_items -> "Description|layout|variant" for every XKB layout and variant, alphabetical.
kb_items() {
    local lst=/usr/share/X11/xkb/rules/base.lst
    [[ -r $lst ]] || return 1
    awk '
        /^! layout/  { s = 1; next }
        /^! variant/ { s = 2; next }
        /^!/         { s = 0 }
        s == 1 && NF { code = $1; $1 = ""; sub(/^ +/, ""); print $0 "|" code "|" }
        s == 2 && NF { v = $1; l = $2; sub(/:$/, "", l); $1 = ""; $2 = ""; sub(/^ +/, ""); print $0 "|" l "|" v }
    ' "$lst" | sort -f -t'|' -k1,1
}

# pick_keyboard -> KB_LAYOUT, KB_VARIANT (a list in the TUI, a typed XKB name otherwise)
pick_keyboard() {
    local -a items=()
    local first=() rest=() line pick
    if ((UI && UI_ASKING)) && mapfile -t rest < <(kb_items) && ((${#rest[@]})); then
        for line in "${rest[@]}"; do
            case ${line%%|*} in
                "English (US)") first[0]=$line ;;
                "English (UK)") first[1]=$line ;;
                *) items+=("$line") ;;
            esac
        done
        items=("${first[@]}" "${items[@]}")
        ui_select pick "Keyboard layout" filter "us|" "${items[@]}"
        KB_LAYOUT=${pick%%|*} KB_VARIANT=${pick#*|}
    else
        ask_into KB_LAYOUT "Keyboard layout" "us"
        KB_VARIANT=""
    fi
}

# --- apt helpers (inside the target) --------------------------------------------------

has_candidate() {
    local c
    c=$(apt-cache policy "$@" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [[ -n $c && $c != "(none)" ]]
}

# install_core pkg...       any failure aborts the install
install_core() { apt-get install -y --no-install-recommends "$@"; }

# install_backports pkg...  newest versions from trixie-backports, any failure aborts
install_backports() { apt-get install -y --no-install-recommends -t "${SUITE}-backports" "$@"; }

# install_available pkg...  skips packages the configured suites don't have
#   APT_TARGET=<suite> install_available ...  installs them from that suite (e.g. backports)
install_available() {
    local ok=() miss=() p
    for p in "$@"; do
        if has_candidate "$p"; then ok+=("$p"); else miss+=("$p"); fi
    done
    ((${#miss[@]})) && warn "not in the archive, skipped: ${miss[*]}"
    ((${#ok[@]})) || return 0
    apt-get install -y --no-install-recommends ${APT_TARGET:+-t "$APT_TARGET"} "${ok[@]}" || { warn "some of these failed: ${ok[*]}"; return 1; }
}
