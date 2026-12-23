[ -r /usr/share/kaizian/default/bash/env-bootstrap ] && . /usr/share/kaizian/default/bash/env-bootstrap

# fcitx5 on Wayland: GTK and Clutter apps reach it through the compositor's text-input protocol,
# and with GTK_IM_MODULE set fcitx5 warns at every sign-in ("Wayland Diagnose"). im-config's
# im-config_wayland.sh, which runs just before this, sets both for fcitx5; what else it sets
# (XMODIFIERS, QT_IM_MODULE, SDL_IM_MODULE) X, Qt and SDL apps still use. Another input method
# someone chose is left as it is.
if [ "${XDG_SESSION_TYPE:-}" = wayland ] && [ "${GTK_IM_MODULE:-}" = fcitx ]; then
    unset GTK_IM_MODULE IM_CONFIG_PHASE IM_CONFIG_CHECK_ENV
    [ "${CLUTTER_IM_MODULE:-}" = xim ] && unset CLUTTER_IM_MODULE
fi
