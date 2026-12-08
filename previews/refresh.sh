#!/usr/bin/env bash
# Runs as root inside the unpacked system image (previews/shoot.sh starts it, offline, with
# the repo at /src): brings the image's desktop up to the repo, with the functions the
# image build and tests/live-target.sh use. Only what a picture shows: the tree, the icon
# font, the themes and a new account's settings.
set -Eeuo pipefail
HERE=/src
SUITE=$(. /etc/os-release && echo "$VERSION_CODENAME")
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

log "The tree, as tests/live-target.sh desktop patches it"
bash "$HERE/patches/apply.sh" "$OMARCHY" >/dev/null
bash "$HERE/patches/rebrand.sh" "$OMARCHY" >/dev/null
chmod -R a+rX "$OMARCHY"
# From desktop_wire (which downloads): the icon font with Kaizian's mark, and the commands.
install -D -m 0644 "$OMARCHY/default/fonts/omarchy/omarchy.ttf" /usr/share/fonts/omarchy/omarchy.ttf
install -m 0755 "$HERE"/bin/omarchy-default-shell "$HERE"/bin/omarchy-ai "$HERE"/bin/omarchy-theme-preview "$OMARCHY/bin/"
rm -rf /usr/share/kaizian/previews
install -D -m 0644 -t /usr/share/kaizian/previews "$HERE"/previews/{session.sh,hyprland.lua,shim.c}
cp -R --no-preserve=ownership "$HERE/previews/home" /usr/share/kaizian/previews/
install -m 0755 "$HERE/bin/kaizian-layout" /usr/bin/kaizian-layout
for f in "$OMARCHY"/bin/*; do
    [[ -e /usr/bin/${f##*/} ]] || ln -s "$f" "/usr/bin/${f##*/}"
done
fc-cache -f
log "Themes and a new account's settings"
defaults_themes
desktop_skel
defaults_home /etc/skel
chmod -R a+rX /etc/skel
