# shellcheck shell=bash
# Sourced by the desktop menu's guard batch (shell/plugins/menu/MenuModel.js) before it asks a
# few hundred questions at once: answers omarchy-pkg-present and -missing for every package in
# Kaizian's maps from one look at dpkg, instead of one process each. Agent CLIs and apps from
# release files are not in dpkg, so those go to the real commands (pkg/lib.sh decides there).
declare -A __kz_pkg=()
while read -r __kz_name __kz_state; do __kz_pkg[$__kz_name]=$__kz_state; done < <(
    { dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' 2>/dev/null; echo =; cat "${KZ_PKG_DIR:-/usr/share/kaizian/pkg}"/*.map 2>/dev/null; } | awk '
        $1 == "=" { maps = 1; next }
        !maps { if ($1 ~ /^ii/) deb[$2] = 1; next }
        /^#/ || NF < 2 || $1 in seen { next }
        {
            seen[$1] = 1
            if ($2 == "agent" || $2 == "script") { print $1, "ask"; next }
            if ($2 == "later" || $2 == "dropped") { print $1, 0; next }
            state = 1
            if ($2 != "build" && $2 != "fetch" && $2 != "none")
                for (i = 3; i <= NF && $i !~ /^#/; i++) if (!($i in deb)) state = 0
            print $1, state
        }
        END { for (d in deb) if (!(d in seen)) print d, 1 }')
unset __kz_name __kz_state

__kz_has() {
    case ${__kz_pkg[$1]-0} in
        1) return 0 ;;
        ask) command omarchy-pkg-present "$1" ;;
        *) return 1 ;;
    esac
}
omarchy-pkg-present() { local p; for p in "$@"; do __kz_has "$p" || return 1; done; return 0; }
omarchy-pkg-missing() { local p; for p in "$@"; do __kz_has "$p" || return 0; done; return 1; }
