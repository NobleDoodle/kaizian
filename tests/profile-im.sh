#!/usr/bin/env bash
# The variables a Kaizian sign-in gets for fcitx5. greetd reads /etc/profile, and im-config's
# im-config_wayland.sh sets GTK_IM_MODULE=fcitx and CLUTTER_IM_MODULE=xim for Wayland too, which
# fcitx5 warns about at every sign-in; Kaizian's profile script, run after it, takes those two
# away in a Wayland session and keeps what X, Qt and SDL apps use. Another input method stays.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail=0; pass=0
is() { if [[ $2 == "$3" ]]; then pass=$((pass + 1)); else echo "FAIL  $1: got [$3], want [$2]"; fail=$((fail + 1)); fi; }
# signin <session type> <gtk> <clutter>: im-config's result, then Kaizian's script, in a POSIX shell.
signin() {
    env -i XDG_SESSION_TYPE="$1" GTK_IM_MODULE="$2" CLUTTER_IM_MODULE="$3" IM_CONFIG_PHASE=1 \
        QT_IM_MODULE=fcitx XMODIFIERS=@im=fcitx SDL_IM_MODULE=fcitx \
        sh -c '. "$1"; printf "%s|%s|%s|%s|%s\n" "${GTK_IM_MODULE-unset}" "${CLUTTER_IM_MODULE-unset}" "${IM_CONFIG_PHASE-unset}" "${QT_IM_MODULE-unset}" "${XMODIFIERS-unset}"' \
        _ "$REPO/base/etc/profile.d/kaizian.sh"
}
is "Wayland, fcitx5: GTK and Clutter go, the rest stays" "unset|unset|unset|fcitx|@im=fcitx" "$(signin wayland fcitx xim)"
is "an X11 session keeps im-config's choice" "fcitx|xim|1|fcitx|@im=fcitx" "$(signin x11 fcitx xim)"
is "Wayland, another input method stays" "ibus|ibus|1|fcitx|@im=fcitx" "$(signin wayland ibus ibus)"
# Its place: after im-config's script, which /etc/profile runs in name order.
is "kaizian.sh runs after im-config_wayland.sh" "im-config_wayland.sh kaizian.sh" "$(printf '%s\n' kaizian.sh im-config_wayland.sh | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
echo "profile-im: $pass passed, $fail failed"
((fail == 0))
