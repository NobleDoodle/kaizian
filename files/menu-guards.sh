# shellcheck shell=bash
# Sourced by the desktop menu's guard batch (shell/plugins/menu/MenuModel.js) before it asks a
# few hundred questions at once: answers kaizian-pkg-present and -missing for every name in
# Kaizian's catalog (and the upstream names it translates) from one look at dpkg, instead of
# one process each. Agent CLIs and apps from release files are not in dpkg, so those go to
# the real commands (pkg/lib.sh decides there).
declare -A __kz_pkg=()
while read -r __kz_name __kz_state; do __kz_pkg[$__kz_name]=$__kz_state; done < <(
    __kz_dir=${KZ_PKG_DIR:-/usr/share/kaizian/pkg}
    { dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' 2>/dev/null; echo "="; cat "$__kz_dir/kaizian-catalog.list" 2>/dev/null
      echo "=="; cat "$__kz_dir/upstream-names.list" 2>/dev/null; } | awk '
        $1 == "=" { part = 1; next }
        $1 == "==" { part = 2; next }
        part == 0 { if ($1 ~ /^ii/) deb[$2] = 1; next }
        /^#/ || NF < 2 { next }
        part == 2 { if (!($1 in st)) up[$1] = $2; next }
        $1 in st { next }
        {
            if ($2 == "agent" || $2 == "script") { st[$1] = "ask"; next }
            if ($2 == "later" || $2 == "dropped") { st[$1] = 0; next }
            state = 1
            if ($2 != "build" && $2 != "fetch")
                for (i = 3; i <= NF && $i !~ /^#/; i++) if (!($i in deb)) state = 0
            st[$1] = state
        }
        END {
            for (n in up) st[n] = (up[n] == "-") ? 1 : ((up[n] in st) ? st[up[n]] : ((up[n] in deb) ? 1 : 0))
            for (d in deb) if (!(d in st)) st[d] = 1
            for (n in st) print n, st[n]
        }')
unset __kz_name __kz_state

__kz_has() {
    case ${__kz_pkg[$1]-0} in
        1) return 0 ;;
        ask) command kaizian-pkg-present "$1" ;;
        *) return 1 ;;
    esac
}
kaizian-pkg-present() { local p; for p in "$@"; do __kz_has "$p" || return 1; done; return 0; }
kaizian-pkg-missing() { local p; for p in "$@"; do __kz_has "$p" || return 0; done; return 1; }
