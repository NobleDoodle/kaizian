echo "Emacs: theme and font sync from Kaizian's own kaizian-emacs"

# The Emacs preset was upstream's omarchy-emacs, which looked for the current theme
# under omarchy/ and never found Kaizian's, so Emacs kept its default colors. It is now
# kaizian-emacs, with Kaizian's names. An account that set up the old one moves over:
# its hook drop-ins and color template go (their commands are gone, so every theme
# change reported a failed hook), init.el loads kaizian.el instead of omarchy.el, and
# the new setup runs. Accounts that never set up Emacs are left alone.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
emacs_dir=$config_home/emacs

for hook in theme-set font-set; do
  rm -f "$config_home/kaizian/hooks/$hook.d/omarchy-emacs"
done
rm -f "$config_home/kaizian/themed/omarchy-colors.el.tpl"

if [[ -f $emacs_dir/omarchy.el ]] && command -v kaizian-emacs-setup >/dev/null 2>&1; then
  init=$emacs_dir/init.el
  # Only the starter's own load line; a reworded one is the user's to change.
  if [[ -f $init ]]; then
    sed -i 's|^(load (expand-file-name "omarchy" user-emacs-directory))$|(load (expand-file-name "kaizian" user-emacs-directory))|' "$init"
  fi
  kaizian-emacs-setup </dev/null >/dev/null
  rm -f "$emacs_dir/omarchy.el" "$emacs_dir/themes/omarchy-theme.el"
  kaizian-restart-emacs >/dev/null 2>&1 || true
fi
