echo "fcitx5 no longer warns that GTK_IM_MODULE is set: im-config's autostart is off"
# Debian's im-config (fcitx5 recommends it) starts im-launch from /etc/xdg/autostart at every
# sign-in, and im-launch puts GTK_IM_MODULE=fcitx (and CLUTTER_IM_MODULE=xim) into the session.
# On Wayland GTK reaches fcitx5 through the input-method protocol, so fcitx5's Wayland
# diagnosis warns about it at every sign-in. Kaizian sets what an input method needs itself
# (environment.d/10-kaizian-fcitx.conf), so the user's autostart hides im-launch, as a new
# account's does. A file the user already has under that name stays. Takes effect at the next
# sign-in.
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
file=$config_home/autostart/im-launch.desktop
[[ -e $file || -L $file ]] && exit 0
mkdir -p "${file%/*}"
printf '[Desktop Entry]\nHidden=true\n' > "$file"
exit 0
