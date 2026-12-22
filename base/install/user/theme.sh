# Setup user theme folder and seed the default only when no theme exists yet.
mkdir -p ~/.config/kaizian/themes

# A theme made for this computer comes first, then the one the region names (docs/regions.md).
default_theme=$(kaizian-theme-default)

if [[ ! -s $HOME/.local/state/kaizian/current/theme.name ]]; then
  # A setup outside a session (KAIZIAN_SETUP_CONTEXT) has no session to notify.
  if [[ ${KAIZIAN_SETUP_CONTEXT:-runtime} != "runtime" ]]; then
    KAIZIAN_THEME_HEADLESS=1 kaizian-theme-set "$default_theme"
    rm -f ~/.config/google-chrome/SingletonLock ~/.config/chromium/SingletonLock # otherwise archiso owns the browser singleton
  else
    kaizian-theme-set "$default_theme"
  fi
fi
kaizian-theme-set-pi --activate
kaizian-theme-set-fcitx5 --activate
# A headless theme set skips the retints, so the seeded config would keep its
# default icon theme until the first switch.
kaizian-theme-set-qt

mkdir -p ~/.config/btop/themes
ln -snf "$HOME/.local/state/kaizian/current/theme/btop.theme" ~/.config/btop/themes/current.theme
