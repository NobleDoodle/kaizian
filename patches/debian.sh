#!/usr/bin/env bash
# Takes Arch Linux, its boot loaders and what else Kaizian does not have out of the Omarchy tree
# in $1, and puts Debian's way in its place. apply.sh runs this last. Idempotent, and like
# apply.sh each change checks that it took.
#
#   1. what goes: commands, launchers, hardware files for machines Kaizian does not run on
#   2. what is replaced: bin/debian/omarchy-*, most of them thin, over the kaizian-* commands
#   3. what is changed in place
#   4. the menu (menu.py) and the shell around it
#   5. the check: no command left that calls Arch's tools or one that is gone
set -Eeuo pipefail
O=${1:-/usr/share/omarchy}
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail() { echo "kaizian debian: $*" >&2; exit 1; }
ok() { echo "  patched: $*"; }
[[ -d $O/bin && -d $O/shell ]] || fail "$O is not an Omarchy tree"

# ---- 1. What goes ------------------------------------------------------------------------------
GONE=(
    # pacman, the AUR, Arch's mirrors and keys: kaizian-update and kaizian-channel do this
    apply-pacman refresh-pacman channel-current channel-set version-channel pkg-defaults
    pkg-aur-accessible pkg-aur-add pkg-aur-install
    update-analyze-logs update-aur-pkgs update-boot update-boot-splash update-confirm update-dev
    update-keyring update-lock update-orphan-pkgs update-pacman update-pacman-guard update-pkg-prune
    update-requires-free-space update-status update-system-pkgs update-system-pkgs-when-conflicted
    upload-log
    # systemd-boot, mkinitcpio, Secure Boot with Omarchy's key: Kaizian boots Limine
    boot-notify boot-partitions boot-switch boot-sync boot-sync-initcpio
    setup-security-secure-boot setup-security-secure-boot-resume
    theme-set-splash-colors theme-set-splash-icon
    # Omarchy's installer and its factory image
    apply-hardware apply-system provision-hardware provision-owner system-factory-reset system-factory-reset-finish
    install-preinstalls remove-preinstalls realtime-repair upgrade-to-quattro
    # Macs, Snapdragon and NVIDIA N1x
    apply-n1x-gpu-memory n1x-probe update-apple-graphics update-legacy-mac-check
    update-qualcomm-device-trees
    # 37signals, Omarchy's community
    install-cli-basecamp install-cli-hey install-service-once webapp-handler-hey
    launch-discord-community
    # Packages with no Debian counterpart, dropped with their menu rows
    install-gaming-battlenet launch-battlenet remove-gaming-battlenet install-gaming-xbox-controllers remove-gaming-xbox-controllers
    install-dictation-superwhisper remove-dictation-superwhisper remove-service-dropbox
    models-launchers models-warmup
    # For working on Omarchy itself
    dev-notification-demo dev-pkg-test
)
for c in "${GONE[@]}"; do rm -f "$O/bin/omarchy-$c"; done
rm -f "$O"/applications/{Basecamp,HEY}.desktop "$O"/applications/icons/{Basecamp,HEY}.png \
    "$O"/icons/*/{basecamp,hey}.svg.tpl "$O"/default/boot/omarchy-secure-boot-ca.* "$O/docs/secure-boot.md" \
    "$O/agents/skills/snapdragon-power-tuning.md" "$O"/default/systemd/system/omarchy-boot-{confirm,sync}.service \
    "$O/default/systemd/user/omarchy-boot-notify.service" "$O/default/systemd/system-sleep/omarchy-qualcomm-hibernate-recover" \
    "$O/etc/sudoers.d/omarchy-theme-splash" "$O/default/boot/loader.conf"
rm -rf "$O/default/pacman" "$O"/default/regions/*/pacman "$O/default/libalpm" "$O/default/initcpio" "$O/default/boot/pacman" \
    "$O/default/boot/snapper" "$O/etc/mkinitcpio.conf.d" "$O/etc/initcpio" "$O"/etc/pacman* \
    "$O/config/omarchy/hooks/pre-refresh-pacman.d" "$O/config/cliamp" "$O/shell/plugins/local-models" \
    "$O"/install/hardware/{apple,qualcomm} "$O/install/user/hardware/qualcomm" \
    "$O"/default/alsa/ucm2/{Qualcomm,MediaTek} "$O"/default/alsa/ucm2/conf.d/{glymur,x1e80100,mt8901-soundwir}
# Speaker tunings for ARM laptops. dell-xps-2026 (Intel) and flower-sakura (Realtek HDA) are x86.
rm -rf "$O"/default/audio/tunings/{asus-proart-p14-n1x,asus-zenbook-14-ux3480qa,asus-zenbook-a16-ux3607oa,dell-xps-16-n1x}
ok "${#GONE[@]} commands and their files removed"

# ---- 2. What is replaced -----------------------------------------------------------------------
install -m 0755 "$HERE"/bin/debian/omarchy-* "$O/bin/"
# The package commands, on apt (pkg/lib.sh), and the ones that are only Kaizian's.
install -m 0755 "$HERE"/pkg/bin/omarchy-pkg-* "$HERE"/bin/omarchy-* "$O/bin/"
rm -f "$O"/bin/omarchy-pkg-aur-*
# The boot splash is kaizian-art-sync's, not the theme's (rebrand.sh looks for these lines).
printf '%s\n' '#!/bin/bash' '' '# omarchy:summary=Does nothing: the boot splash does not follow the theme' '# omarchy:hidden=true' '' \
    '# Kaizian: the boot splash and shutdown card are drawn by kaizian-art-sync, not the theme.' 'exit 0' > "$O/bin/omarchy-theme-set-splash"
ok "$(find "$HERE/bin/debian" -name 'omarchy-*' | wc -l) commands replaced (bin/debian)"

# ---- 3. What is changed in place ---------------------------------------------------------------
python3 "$HERE/patches/debian.py" "$O" || fail "a file changed upstream"

# ---- 4. The menu -------------------------------------------------------------------------------
python3 "$HERE/patches/menu.py" "$O" "$HERE"/packages/omarchy-4.6*.map || fail "the menu"

# ---- 5. The check ------------------------------------------------------------------------------
bad=0
for f in "$O"/bin/*; do
    [[ $(head -c 64 "$f" | head -n1) == *bash* ]] || continue
    bash -n "$f" || { echo "does not parse: ${f##*/}" >&2; bad=1; }
done
left=$(grep -nEw 'pacman|pacman-key|pacman-conf|checkupdates|expac|vercmp|makepkg|yay|paru|aur|AUR|mkinitcpio|limine-mkinitcpio|limine-entry-tool|sbctl|bootctl|systemd-boot' "$O"/bin/* || true)
[[ -z $left ]] || { printf '%s\n' "$left" | cut -c1-160 | head -20 >&2; bad=1; }
gone=$(IFS='|'; echo "${GONE[*]}")
left=$(grep -rnP "(?<![\\w/-])omarchy-($gone)(?![\\w-])" "$O"/{bin,shell,applications,config} "$O"/default/{hypr,omarchy,systemd,polkit,agents} "$O/etc" \
    --include='*' --exclude='*.md' 2>/dev/null || true)
[[ -z $left ]] || { echo "still call a removed command:" >&2; printf '%s\n' "$left" | cut -c1-200 >&2; bad=1; }
((bad == 0)) || fail "see above"
ok "no command calls Arch's tools or one that is gone"
