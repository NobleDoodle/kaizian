#!/usr/bin/env bash
# shellcheck shell=bash disable=SC2034 # sets variables install.sh reads
# Kaizian installer TUI: centered screens with the KAIZIAN wordmark on top.
#
# Active when a terminal is reachable at /dev/tty (the ISO's tty1), off for
# unattended runs or with KAIZIAN_PLAIN=1. On the Linux console the 16-color
# palette is reprogrammed to Kaizian's colors; other terminals get 24-bit color.
# Output goes to stdout (the launcher tees it to the log and serial port);
# input is always read from /dev/tty.

export LC_CTYPE=C.UTF-8   # ${#var} must count characters, not bytes, for centering
shopt -s extglob          # before the functions below are parsed (ui_plain_len)

UI=0
if [[ -z ${KAIZIAN_PLAIN:-} && ${TERM:-dumb} != dumb ]] && { : >/dev/tty; } 2>/dev/null; then UI=1; fi

E=$'\e'
if [[ ${TERM:-} == linux ]]; then
    # Linux console: redefine the palette, then use the plain 16 colors.
    UI_PALETTE="${E}]P0150A1A${E}]P1FF5C7A${E}]P27EE0A0${E}]P3FC9F42${E}]P462C5FC${E}]P5FA49E1${E}]P662C5FC${E}]P7D9CEE8"
    UI_PALETTE+="${E}]P85A4766${E}]P9FF5C7A${E}]PA7EE0A0${E}]PBFC9F42${E}]PC62C5FC${E}]PDFA49E1${E}]PE9D7BEC${E}]PFF2ECF8"
    U_BG="${E}[40m" U_MAG="${E}[95m" U_CYAN="${E}[94m" U_VIO="${E}[96m" U_ORG="${E}[93m"
    U_TXT="${E}[97m" U_SOFT="${E}[37m" U_DIM="${E}[90m" U_ERR="${E}[91m"
else
    UI_PALETTE=""
    U_BG="${E}[48;2;21;10;26m" U_MAG="${E}[38;2;250;73;225m" U_CYAN="${E}[38;2;98;197;252m"
    U_VIO="${E}[38;2;157;123;236m" U_ORG="${E}[38;2;252;159;66m" U_TXT="${E}[38;2;242;236;248m"
    U_SOFT="${E}[38;2;217;206;232m" U_DIM="${E}[38;2;90;71;102m" U_ERR="${E}[38;2;255;92;122m"
fi
U_RST="${E}[0m${U_BG}"

# The header: the カ beside KAIZIAN, INSTALLER under it (lib/wordmark.txt, made by
# branding/kaizian-art ascii installer: the screensaver's letters). 8 rows, padded to one
# width; full blocks only, since Debian's console fonts have no half blocks.
mapfile -t UI_WM < "$(dirname "${BASH_SOURCE[0]}")/wordmark.txt"
UI_WORD_W=0
for _r in "${UI_WM[@]}"; do ((${#_r} > UI_WORD_W)) && UI_WORD_W=${#_r}; done
for _i in "${!UI_WM[@]}"; do printf -v "UI_WM[$_i]" '%-*s' "$UI_WORD_W" "${UI_WM[_i]}"; done
unset _r _i

# The wordmark's color for each column: magenta -> violet -> cyan, as on the boot screens.
UI_GRAD=()
for ((_c = 0; _c < UI_WORD_W; _c++)); do
    if [[ ${TERM:-} == linux ]]; then
        if ((_c * 3 < UI_WORD_W)); then UI_GRAD+=("$U_MAG"); elif ((_c * 3 < UI_WORD_W * 2)); then UI_GRAD+=("$U_VIO"); else UI_GRAD+=("$U_CYAN"); fi
    else
        _t=$((_c * 1000 / (UI_WORD_W - 1)))
        if ((_t < 550)); then
            _r=$((250 + (157 - 250) * _t / 550)) _g=$((73 + (123 - 73) * _t / 550)) _b=$((225 + (236 - 225) * _t / 550))
        else
            _u=$((_t - 550))
            _r=$((157 + (98 - 157) * _u / 450)) _g=$((123 + (197 - 123) * _u / 450)) _b=$((236 + (252 - 236) * _u / 450))
        fi
        UI_GRAD+=("${E}[38;2;${_r};${_g};${_b}m")
    fi
done
unset _c _t _u _r _g _b

# ui_wordmark_row ROW FILLED: one row of the header, the first FILLED columns in the
# gradient and the rest dim (the install's progress fills the mark and the letters). The
# INSTALLER line is always amber, as the katakana is on the boot screens.
ui_wordmark_row() {
    local row=${UI_WM[$1]} filled=$2 out="" last="" c col i
    for ((i = 0; i < UI_WORD_W; i++)); do
        c=${row:i:1}
        if [[ $c == ' ' ]]; then out+=' '; continue; fi
        if [[ $c != █ ]]; then col=$U_ORG
        elif ((i < filled)); then col=${UI_GRAD[i]}; else col=$U_DIM; fi
        [[ $col == "$last" ]] || { out+=$col; last=$col; }
        out+=$c
    done
    printf '%s' "$out"
}

ui_size() {
    local s
    s=$(stty size </dev/tty 2>/dev/null) || s=""
    UI_ROWS=${s% *}; UI_COLS=${s#* }
    [[ $UI_ROWS =~ ^[0-9]+$ && $UI_ROWS -gt 0 ]] || UI_ROWS=30
    [[ $UI_COLS =~ ^[0-9]+$ && $UI_COLS -gt 0 ]] || UI_COLS=100
}

ui_at()   { printf '%s[%d;%dH' "$E" "$1" "$2"; }            # ui_at row col
# Visible width of a colored string. (A bash extglob substitution here took ~10 s per screen.)
ui_plain_len() { local t; t=$(printf '%s' "$1" | sed 's/\x1b\[[0-9;]*m//g'); echo "${#t}"; }

# ui_center row "colored text" [visible width]  (row empty = current line)
ui_center() {
    local row=$1 text=$2 len=${3:-} col
    [[ -n $len ]] || len=$(ui_plain_len "$text")
    col=$(( (UI_COLS - len) / 2 + 1 )); ((col < 1)) && col=1
    if [[ -n $row ]]; then ui_at "$row" "$col"; else printf '%s[%dG' "$E" "$col"; fi
    printf '%s%s' "$text" "$U_RST"
}

UI_HEADER=()
ui_header() {
    local r
    if ((${#UI_HEADER[@]} == 0)); then   # build the colored rows once
        for r in "${!UI_WM[@]}"; do UI_HEADER+=("$(ui_wordmark_row "$r" "$UI_WORD_W")"); done
    fi
    for r in "${!UI_WM[@]}"; do ui_center $((UI_TOP + r)) "${UI_HEADER[r]}" "$UI_WORD_W"; done
}

# ui_clear: paint the whole screen in the background color, header on top.
ui_clear() {
    ui_size
    # Center the whole screen vertically: a question screen is about 28 rows tall.
    UI_TOP=$(( (UI_ROWS - 28) / 2 )); ((UI_TOP < 1)) && UI_TOP=1
    # palette, reset, background color, clear (fills with it), home, hide cursor
    printf '%s%s[0m%s%s[2J%s[H%s[?25l' "$UI_PALETTE" "$E" "$U_BG" "$E" "$E" "$E"
    ui_header
}

UI_STEPS=8

# ui_screen step "Title" ["hint line"...]: a fresh question screen.
ui_screen() {
    ((UI)) || return 0
    UI_STEP=$1 UI_TITLE=$2; shift 2
    UI_HINTS=("$@")
    ui_clear
    local dots="" i
    for ((i = 1; i <= UI_STEPS; i++)); do
        # The console font has • and · but no ● / ○.
        if ((i < UI_STEP)); then dots+="${U_VIO}• "
        elif ((i == UI_STEP)); then dots+="${U_MAG}• "
        else dots+="${U_DIM}· "; fi
    done
    ui_center $((UI_TOP + 9)) "${dots% }   ${U_DIM}${UI_STEP} / ${UI_STEPS}"
    ui_center $((UI_TOP + 11)) "${U_CYAN}${UI_TITLE}"
    UI_ROW=$((UI_TOP + 12))
    local h
    for h in "${UI_HINTS[@]}"; do UI_ROW=$((UI_ROW + 1)); ui_center "$UI_ROW" "${U_SOFT}${h}"; done
    UI_ROW=$((UI_ROW + 2))
    UI_BOX=0 UI_FIELD=0 UI_REUSE=0 UI_ASKING=1
}

# ui_line "text": an extra centered line in the body (lists), above the box.
ui_line() {
    ((UI)) || { echo "$1"; return 0; }
    ui_center "$UI_ROW" "$1"; UI_ROW=$((UI_ROW + 1))
}

UI_BOX_W=60
# ui_box [fields]: the input box, one row per field (square corners: the console font has no rounded ones).
ui_box() {
    local n=${1:-1} r left hr
    left=$(( (UI_COLS - UI_BOX_W) / 2 + 1 ))
    printf -v hr '%*s' $((UI_BOX_W - 2)) ''; hr=${hr// /─}
    UI_BOX_TOP=$((UI_ROW + 1)); UI_FIELD_COL=$((left + 3))
    ui_at "$UI_BOX_TOP" "$left"; printf '%s┌%s┐' "$U_VIO" "$hr"
    for ((r = 1; r <= n; r++)); do
        ui_at $((UI_BOX_TOP + r)) "$left"; printf '%s│%*s│' "$U_VIO" $((UI_BOX_W - 2)) ''
    done
    ui_at $((UI_BOX_TOP + n + 1)) "$left"; printf '%s└%s┘%s' "$U_VIO" "$hr" "$U_RST"
    UI_MSG_ROW=$((UI_BOX_TOP + n + 3)); UI_BOX=$n UI_FIELD=0
}

# ui_field "label" [default]: move to the next field in the box and draw its label.
ui_field() {
    ((UI_BOX)) || ui_box 1
    if ((UI_REUSE)); then UI_REUSE=0; else UI_FIELD=$((UI_FIELD + 1)); fi
    ((UI_FIELD > UI_BOX)) && UI_FIELD=$UI_BOX
    local row=$((UI_BOX_TOP + UI_FIELD))
    ui_at "$row" "$UI_FIELD_COL"; printf '%*s' $((UI_BOX_W - 5)) ''
    ui_at "$row" "$UI_FIELD_COL"
    printf '%s%s%s%s ' "$U_CYAN" "$1" "${2:+ ${U_DIM}[$2]}" "$U_TXT"
    printf '%s[?25h' "$E"
}

# ui_error "text": a red line under the box; the next field asks again in place.
ui_error() {
    ui_at "$UI_MSG_ROW" 1; printf '%s[2K' "$E"
    ui_center "$UI_MSG_ROW" "${U_ERR}$1"
    UI_REUSE=1
}

# ui_read_secret VAR: read a password from /dev/tty, echoing • per character.
ui_read_secret() {
    local __v="" c
    while IFS= read -rsn1 c </dev/tty; do
        case $c in
            '') break ;;
            $'\x7f'|$'\b') if [[ -n $__v ]]; then __v=${__v%?}; printf '\b \b'; fi ;;
            *) __v+=$c; printf '%s•' "$U_MAG" ;;
        esac
    done
    printf '%s' "$U_TXT"
    printf -v "$1" '%s' "$__v"
}

# ---------------------------------------------------------------------------------------
# The install screen: the wordmark fills with color as the install goes, one status line
# and the percentage under it; the commands' own output goes to the log only.
#   ui_install_start "Title"     draw the screen and start the painter
#   ui_install_step PCT NEXT "Status"
#                                 at least PCT% done; creep on towards NEXT% while this step runs
#   ui_install_finish             fill to 100% and stop the painter
# One background painter draws everything, so nothing else writes to the screen meanwhile.
UI_PROG_STATE=${UI_PROG_STATE:-/run/kaizian-install-progress}
UI_PAINTER=""

ui_install_start() {
    ((UI)) || return 0
    UI_ASKING=0
    {
        ui_clear
        ui_center $((UI_TOP + 9)) "${U_CYAN}$1"
    } >/dev/tty
    # The finished header above is the full wordmark: draw it dim before filling it.
    printf '0 3 Starting...\n' > "$UI_PROG_STATE"
    ui_painter >/dev/tty 2>/dev/null &
    UI_PAINTER=$!
}

ui_install_step() {
    ((UI)) || return 0
    printf '%s %s %s\n' "$1" "$2" "$3" > "$UI_PROG_STATE.new" && mv -f "$UI_PROG_STATE.new" "$UI_PROG_STATE"
}

ui_install_finish() {
    ((UI)) || return 0
    printf '100 100 %s\n' "${1:-Done}" > "$UI_PROG_STATE.new" && mv -f "$UI_PROG_STATE.new" "$UI_PROG_STATE"
    [[ -n $UI_PAINTER ]] && { wait "$UI_PAINTER" 2>/dev/null || true; }
    UI_PAINTER=""
}

ui_install_abort() {
    [[ -n $UI_PAINTER ]] || return 0
    # A killed painter's wait returns 143: under set -e that would end the caller (die).
    kill "$UI_PAINTER" 2>/dev/null || true; wait "$UI_PAINTER" 2>/dev/null || true
    UI_PAINTER=""
}

# The painter: shown progress eases to the target, then creeps
# towards the step's ceiling, slower the closer it gets; it never goes backwards.
ui_painter() {
    set +e; trap - ERR EXIT   # a drawing hiccup must never stop, or end, the install
    # Hundredths of a percent: the creep (about 40 s to close most of a step's gap) stays smooth.
    local shown=0 target=0 ceil=0 status="" st drawn=-1 pct_drawn=-1 status_drawn="" r filled pct
    local srow=$((UI_TOP + 11)) prow=$((UI_TOP + 13))
    while :; do
        if read -r target ceil st < "$UI_PROG_STATE" 2>/dev/null; then
            target=$((target * 100)) ceil=$((ceil * 100)); status=$st
        fi
        if ((shown < target)); then
            shown=$((shown + (target - shown + 7) / 8))
        elif ((shown < ceil - 50)); then
            shown=$((shown + (ceil - shown) / 800 + 1))
        fi
        ((shown > 10000)) && shown=10000
        filled=$((shown * UI_WORD_W / 10000))
        if ((filled != drawn)); then
            for r in "${!UI_WM[@]}"; do
                ui_center $((UI_TOP + r)) "$(ui_wordmark_row "$r" "$filled")" "$UI_WORD_W"
            done
            drawn=$filled
        fi
        if [[ $status != "$status_drawn" ]]; then
            ui_at "$srow" 1; printf '%s[2K' "$E"
            ui_center "$srow" "${U_SOFT}${status}"
            status_drawn=$status
        fi
        pct=$((shown / 100))
        if ((pct != pct_drawn)); then
            ui_at "$prow" 1; printf '%s[2K' "$E"
            ui_center "$prow" "${U_DIM}${pct}%"
            pct_drawn=$pct
        fi
        ui_at "$UI_ROWS" 1
        ((shown >= 10000 && target >= 10000)) && break
        sleep 0.05
    done
}

# ui_fail "message" LOG: stop the painter and show what went wrong, with the log's tail.
ui_fail() {
    ui_install_abort
    {
        ui_clear
        ui_center $((UI_TOP + 9)) "${U_ERR}The install stopped"
        ui_center $((UI_TOP + 11)) "${U_TXT}$1"
        local row=$((UI_TOP + 13)) line w=$((UI_COLS - 8))
        if [[ -r ${2:-} ]]; then
            while IFS= read -r line; do
                line=$(printf '%s' "$line" | sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g')
                ui_at "$row" 5; printf '%s%s' "$U_DIM" "${line:0:w}"; row=$((row + 1))
            done < <(grep -v '^\s*$' "$2" | tail -n 12)
        fi
        ui_center $((row + 1)) "${U_SOFT}The full log is in $2."
        printf '%s[r%s[?25h%s[0m\n' "$E" "$E" "$E"
        ui_at $((row + 3)) 1
    } >/dev/tty
}

# ui_done: give the terminal back (scroll region, cursor, colors).
ui_done() {
    ((UI)) || return 0
    UI_ASKING=0
    printf '%s[r%s[?25h%s[0m\n' "$E" "$E" "$E"
}

# ---------------------------------------------------------------------------------------
# ui_select VAR "Label" filter|list "default value" "display|value"...
#   A list in the box: Up/Down/PgUp/PgDn/Home/End move, Enter picks. In filter mode,
#   typing narrows the list (case-insensitive, anywhere in the name), Backspace edits,
#   Esc clears. VAR gets the picked item's value (everything after the first |).
UI_LIST_H=10
ui_select() {
    local __var=$1 label=$2 mode=$3 def=$4; shift 4
    local -a D=() L=() V=() M=()
    local it
    for it in "$@"; do D+=("${it%%|*}"); V+=("${it#*|}"); done
    for it in "${D[@]}"; do L+=("${it,,}"); done
    local n=${#D[@]} H=$UI_LIST_H
    ((n < H)) && H=$n; ((H < 1)) && H=1
    ui_box $((H + 2))
    local left=$(( (UI_COLS - UI_BOX_W) / 2 + 1 )) inner=$((UI_BOX_W - 6)) sep
    printf -v sep '%*s' $((UI_BOX_W - 2)) ''; sep=${sep// /─}
    ui_at $((UI_BOX_TOP + 2)) "$left"; printf '%s├%s┤' "$U_VIO" "$sep"
    local hint="Up/Down to move  ·  Enter to choose"
    [[ $mode == filter ]] && hint="Type to search  ·  Up/Down to move  ·  Enter to choose"
    ui_center $((UI_BOX_TOP + H + 4)) "${U_DIM}${hint}"
    local q="" sel=0 off=0 k rest i r idx text

    _ui_sel_filter() {
        # Best matches first: names starting with the search, then a word in the name
        # starting with it ("new" -> America/New York), then any other match.
        local ql=${q,,} j
        local -a m1=() m2=() m3=()
        for ((j = 0; j < n; j++)); do
            if [[ -z $ql || ${L[j]} == "$ql"* ]]; then m1+=("$j")
            elif [[ ${L[j]} == *[\ /\(,-]"$ql"* ]]; then m2+=("$j")
            elif [[ ${L[j]} == *"$ql"* ]]; then m3+=("$j")
            fi
        done
        M=("${m1[@]}" "${m2[@]}" "${m3[@]}")
        sel=0 off=0
        if [[ -z $q && -n $def ]]; then
            for j in "${!M[@]}"; do [[ ${V[M[j]]} == "$def" ]] && { sel=$j; break; }; done
        fi
    }
    _ui_sel_draw() {
        ((sel < off)) && off=$sel
        ((sel >= off + H)) && off=$((sel - H + 1))
        ui_at $((UI_BOX_TOP + 1)) "$UI_FIELD_COL"; printf '%*s' $((UI_BOX_W - 5)) ''
        ui_at $((UI_BOX_TOP + 1)) "$UI_FIELD_COL"
        if [[ $mode == filter ]]; then
            printf '%s%s: %s%s' "$U_CYAN" "$label" "$U_TXT" "$q"
            printf '%s_' "$U_MAG"
            local cnt="${#M[@]} of $n"
            ui_at $((UI_BOX_TOP + 1)) $((left + UI_BOX_W - 3 - ${#cnt})); printf '%s%s' "$U_DIM" "$cnt"
        else
            printf '%s%s' "$U_CYAN" "$label"
        fi
        for ((r = 0; r < H; r++)); do
            idx=$((off + r))
            ui_at $((UI_BOX_TOP + 3 + r)) "$UI_FIELD_COL"; printf '%*s' $((UI_BOX_W - 5)) ''
            ui_at $((UI_BOX_TOP + 3 + r)) "$UI_FIELD_COL"
            if ((idx < ${#M[@]})); then
                text=${D[M[idx]]}; ((${#text} > inner)) && text="${text:0:inner-3}..."
                if ((idx == sel)); then printf '%s> %s%s' "$U_MAG" "$U_TXT" "$text"
                else printf '  %s%s' "$U_SOFT" "$text"; fi
            elif ((r == 0)); then
                printf '  %s%s' "$U_DIM" "Nothing matches - Backspace or Esc"
            fi
        done
        printf '%s' "$U_RST"
    }

    _ui_sel_filter; _ui_sel_draw
    while :; do
        IFS= read -rsn1 k </dev/tty || return 1
        case $k in
            $'\e')
                rest=""; IFS= read -rsn2 -t 0.05 rest </dev/tty || true
                case $rest in
                    '[A') ((sel > 0)) && sel=$((sel - 1)) ;;
                    '[B') ((sel < ${#M[@]} - 1)) && sel=$((sel + 1)) ;;
                    '[5') IFS= read -rsn1 -t 0.05 _ </dev/tty; sel=$((sel - H)); ((sel < 0)) && sel=0 ;;
                    '[6') IFS= read -rsn1 -t 0.05 _ </dev/tty; sel=$((sel + H)); ((sel > ${#M[@]} - 1)) && sel=$((${#M[@]} - 1)); ((sel < 0)) && sel=0 ;;
                    '[H'|'[1') [[ $rest == '[1' ]] && IFS= read -rsn1 -t 0.05 _ </dev/tty; sel=0 ;;
                    '[F'|'[4') [[ $rest == '[4' ]] && IFS= read -rsn1 -t 0.05 _ </dev/tty; sel=$((${#M[@]} - 1)); ((sel < 0)) && sel=0 ;;
                    '') [[ $mode == filter && -n $q ]] && { q=""; _ui_sel_filter; } ;;
                esac ;;
            '')   ((${#M[@]})) && break ;;
            $'\x7f'|$'\b') [[ $mode == filter && -n $q ]] && { q=${q%?}; _ui_sel_filter; } ;;
            [[:print:]]) [[ $mode == filter ]] && { q+=$k; _ui_sel_filter; } ;;
        esac
        _ui_sel_draw
    done
    printf -v "$__var" '%s' "${V[M[sel]]}"
    unset -f _ui_sel_filter _ui_sel_draw
}
