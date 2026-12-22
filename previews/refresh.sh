#!/usr/bin/env bash
# Runs as root inside the unpacked system image (previews/shoot.sh starts it, offline, with
# the repo at /src): brings the image's desktop up to the repo, with the functions the
# image build and tests/live-target.sh use. Only what a picture shows: the tree, the icon
# font, the themes and a new account's settings.
set -Eeuo pipefail
HERE=/src
SUITE=$(. /etc/os-release && echo "$VERSION_CODENAME")
# shellcheck disable=SC2034  # read by lib/ui.sh, sourced below: no full-screen prompts
KAIZIAN_PLAIN=1
export DEBIAN_FRONTEND=noninteractive
# shellcheck source=../lib/common.sh
source "$HERE/lib/common.sh"
# shellcheck source=../chroot/look.sh
source "$HERE/chroot/look.sh"
# shellcheck source=../chroot/desktop.sh
source "$HERE/chroot/desktop.sh"
# shellcheck source=../chroot/defaults.sh
source "$HERE/chroot/defaults.sh"
[[ -f /etc/kaizian/image ]] || die "not a Kaizian system image"
trap 'die "refresh stopped near line $LINENO"' ERR

log "Installing base/ into $KAIZIAN"
desktop_tree
# From desktop_wire (which downloads): the icon font and the menu-guard helper.
install -D -m 0644 "$KAIZIAN/default/fonts/kaizian/kaizian.ttf" /usr/share/fonts/kaizian/kaizian.ttf
install -D -m 0644 "$HERE/files/menu-guards.sh" /usr/share/kaizian/menu-guards.sh
rm -rf /usr/share/kaizian/previews
install -D -m 0644 -t /usr/share/kaizian/previews "$HERE"/previews/{session.sh,hyprland.lua,shim.c}
cp -R --no-preserve=ownership "$HERE/previews/home" /usr/share/kaizian/previews/
install -m 0755 "$HERE/bin/kaizian-layout" /usr/bin/kaizian-layout
for f in "$KAIZIAN"/bin/*; do
    [[ -e /usr/bin/${f##*/} ]] || ln -s "$f" "/usr/bin/${f##*/}"
done
fc-cache -f
log "Themes and a new account's settings"
defaults_themes
desktop_skel
defaults_plugins
defaults_home /etc/skel
chmod -R a+rX /etc/skel
