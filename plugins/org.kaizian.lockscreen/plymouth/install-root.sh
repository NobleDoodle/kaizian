#!/bin/bash
# Privileged half of apply.sh, run through pkexec.
#
#   addon [bg]         build a stub initrd addon from the theme and install it
#                      next to every Kaizian UKI -- the fast path: one small
#                      file write per kernel image, no initramfs rebuild. The
#                      theme is also copied to the root fs and made the
#                      default: plymouth-reboot and poweroff run plymouthd
#                      from the root, which never sees the addon, so this
#                      copy is what the shutdown splash shows. The
#                      addon still overrides whatever a later kernel-update
#                      rebuild bakes in on the way up. When no Kaizian UKI
#                      is on the ESP this falls through to the theme path
#                      below: only root can tell, since /boot is commonly
#                      mounted root-only and apply.sh runs as the user.
#   theme [bg]         legacy path for non-UKI systems: bake the theme into
#                      the initramfs and rebuild.
#   stock              remove the addon and/or the baked theme; only rebuilds
#                      if something was actually baked in.
#
# Every mode reads one tar file made by apply.sh on stdin -- the theme, or for
# stock the stock theme -- never a path or a directory: see receive_theme.
# What is in it is checked, and the parts root acts on -- the .plymouth, and
# the addon -- are root's own: see root-theme.sh.
set -euo pipefail
# pkexec hands over a bare PATH, without the sbin directories that hold
# plymouth-set-default-theme and update-initramfs on Debian.
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
# shellcheck source=plymouth/root-theme.sh
source "$(dirname "$0")/root-theme.sh"

mode="${1:?usage: install-root.sh addon|theme [bg] | stock  (the theme tar on stdin)}"
bg_hex="${2:-}"   # theme background, so the bootloader matches the splash

# The background lands in a sed expression run as root on limine.conf, so
# refuse anything that is not a plain hex color instead of trying to escape.
if [[ -n $bg_hex && ! ${bg_hex#\#} =~ ^[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$ ]]; then
  echo "Refusing background '$bg_hex': not a hex color" >&2
  exit 1
fi

# Only ever run on behalf of an ordinary account through pkexec (or sudo, when
# testing); a direct root run has no caller and is refused.
caller_uid=${PKEXEC_UID:-${SUDO_UID:-}}
[[ $caller_uid =~ ^[0-9]+$ && $caller_uid != 0 ]] ||
  { echo "Cannot tell which account asked for this (no PKEXEC_UID)" >&2; exit 1; }
# Past the password dialog: the shell shows the rest as being applied.
echo "kaizian-boot-phase applying"

theme_root=/usr/share/plymouth/themes
quit_dropin=/etc/systemd/system/plymouth-quit.service.d/kaizian-lockscreen.conf
limine_conf=/boot/limine.conf
addon_name=kaizian-lockscreen.addon.efi
need_rebuild=0

# Each kernel's UKI is named after its package (kaizian_linux.efi for `linux`,
# kaizian_linux-kaizian.efi for the Kaizian kernel that 4.0.4 migrated to,
# kaizian_linux-t2.efi on T2 Macs), and 4.0.4 leaves the replaced kernel
# installed as a fallback. Pinning the old name attached the addon to a UKI
# the machine no longer boots (issue #33), so every Kaizian UKI is covered.
uki_dir=/boot/EFI/Linux
uki_glob='kaizian_linux*.efi'

# The addon directory beside every UKI that is currently installed.
extra_dirs() {
  find "$uki_dir" -maxdepth 1 -name "$uki_glob" -type f -printf '%p.extra.d\n' 2>/dev/null
}

# Every addon directory on the ESP, including ones whose kernel has since been
# removed: a leftover addon there would come back with that kernel.
stale_extra_dirs() {
  find "$uki_dir" -maxdepth 1 -name "$uki_glob.extra.d" -type d 2>/dev/null
}

# Paint the Limine menu the same color as the splash so the bootloader ->
# plymouth handoff has no dark flash. Kaizian's limine-snapper-sync writes
# limine.conf afresh after every kernel or initramfs change, from
# /etc/kaizian/limine-look.conf, so an edit to limine.conf would not last:
# the color goes into the override file it lays over the look instead. An
# initramfs rebuild rewrites limine.conf through its post-update hook; without
# one, the end of this script does.
limine_colors=/etc/kaizian/limine-colors.conf
limine_sync=/usr/sbin/limine-snapper-sync
limine_changed=0

# Files older versions of this plugin left beside limine.conf.
drop_legacy_limine_saves() {
  rm -f "$limine_conf.kaizian-lockscreen.bak" "$limine_conf.kaizian-lockscreen.colors"
}

refresh_limine() {
  [[ -x $limine_sync ]] || return 0
  "$limine_sync" >/dev/null 2>&1 || echo "limine-snapper-sync failed; the boot menu keeps its old colors until the next kernel update" >&2
}

sync_limine_backdrop() {
  local hex="${1:0:6}"
  drop_legacy_limine_saves
  mkdir -p "$(dirname "$limine_colors")"
  printf '# Written by the lock screen'"'"'s boot screen step; removed with Kaizian'"'"'s own boot screen.\nbackdrop: %s\nterm_background: %s\n' \
    "$hex" "$hex" > "$limine_colors"   # sec-ok: hex validated on entry
  chmod 0644 "$limine_colors"
  limine_changed=1
}
restore_limine_backdrop() {
  drop_legacy_limine_saves
  [[ -e $limine_colors ]] || return 0
  rm -f "$limine_colors"
  limine_changed=1
}

# A theme never arrives as a path or a directory for root to open: a path is
# resolved again after the password dialog, and a caller-owned tree can have
# any part of it swapped for a symlink while it is being read. It arrives as
# one tar file on stdin instead, which root copies, up to a cap, into a
# directory of its own before looking at a single member. The listing is
# checked before anything is unpacked -- only plain files and directories,
# a bounded count and total size -- and the unpacked tree again: plain files
# and directories, each with one link, and tar itself leaves out members
# that name a parent directory. Anything else refuses the whole theme before
# any of it reaches $theme_root.
max_theme_bytes=$((1024 * 1024 * 1024))
max_theme_members=4096
# Every step on what the account sends has a deadline, and what root keeps
# of a step's output is capped: a sender that stalls, or a tar whose listing
# or complaints run on, cannot keep root waiting or fill /var/tmp. A listing
# line is at most a few kilobytes, escaped name included.
max_list_bytes=$((max_theme_members * 8192))
max_err_bytes=4096
work=""
cleanup_work() { [[ -n $work ]] && rm -rf "$work"; return 0; }
trap cleanup_work EXIT
# Ended from outside (the user side can no longer signal root once pkexec has
# run this), end the steps still running too: each is a timeout, which takes
# its own process group down with it.
trap 'trap - TERM HUP INT; pkill -TERM -P $$ 2>/dev/null; exit 1' TERM HUP INT

# receive_theme <marker file>: the tar on stdin, unpacked into $work/theme
# and sealed (seal_theme): root writes the .plymouth, and anything but the
# files a generator makes refuses the theme.
receive_theme() {
  local marker="$1"
  work=$(mktemp -d -p /var/tmp kaizian-lockscreen.XXXXXX)
  timeout -k 5 120 head -c "$((max_theme_bytes + 1))" > "$work/theme.tar" || return 1
  (( $(stat -c %s "$work/theme.tar") <= max_theme_bytes )) || return 1
  # tar -tv prints one line per member, type first and size third, with
  # unusual characters in names escaped, so a name cannot add a line. The
  # listing stops at max_list_bytes (ulimit -f counts KiB): tar is stopped
  # there and fails. Its complaints come through the pipe, the first few
  # KiB kept, which is all it takes to refuse.
  ( ulimit -f "$((max_list_bytes / 1024))"
    LC_ALL=C exec timeout -k 5 60 tar -tvf "$work/theme.tar" > "$work/theme.list" ) 2>&1 \
    | head -c "$max_err_bytes" > "$work/tar.err" || return 1
  [[ ! -s $work/tar.err ]] || return 1
  awk -v max_bytes="$max_theme_bytes" -v max_members="$max_theme_members" '
    { kind = substr($1, 1, 1); if (kind != "-" && kind != "d") bad = 1; total += $3; n++ }
    END { exit (bad || n > max_members || total > max_bytes) }' "$work/theme.list" || return 1
  mkdir "$work/theme"
  # Anything tar has to complain about -- a member it had to rename or
  # leave out -- is not a theme apply.sh made, so a word on stderr refuses.
  # Timestamps are not restored, so a clock that moved cannot cause one.
  timeout -k 5 120 tar -xmf "$work/theme.tar" -C "$work/theme" --no-same-owner --no-same-permissions \
    --warning=no-timestamp 2>&1 | head -c "$max_err_bytes" > "$work/tar.err" || return 1
  [[ ! -s $work/tar.err ]] || return 1
  rm -f "$work/theme.tar" "$work/theme.list"
  [[ -f $work/theme/$marker && ! -L $work/theme/$marker ]] || return 1
  [[ -z $(find "$work/theme" -mindepth 1 \( \( ! -type f -a ! -type d \) -o \( -type f -a -links +1 \) \) -print -quit) ]] || return 1
  seal_theme "$work/theme" "${marker%.plymouth}"
}

# install_theme <dest> <replace|merge>: the unpacked theme into $theme_root.
install_theme() {
  local dest="$1" how="$2"
  [[ $how == merge ]] || rm -rf "$dest"
  mkdir -p "$dest"
  cp -r --no-preserve=mode,ownership "$work/theme/." "$dest/"
  find "$dest" -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
}

# The theme's quit frame (hold.png, every generator makes one): Hyprland's default
# wallpaper, which its first frames show, and the shell's startup cover, so the splash
# holds until the desktop fades in (docs/boot-splash.md). Kaizian's own frame comes
# back with the stock theme (kaizian-art-sync draws it as startup.png).
hold_targets=(/usr/share/hypr/wall0.png /var/lib/kaizian/login/startup.png)
hold_color_file=/var/lib/kaizian/login/hold-color
install_hold() {
  local t color
  [[ -f $theme_root/kaizian-boot/hold.png ]] || return 0
  for t in "${hold_targets[@]}"; do install -D -m 0644 "$theme_root/kaizian-boot/hold.png" "$t"; done
  # Its average color: what Hyprland shows behind the frame while it decodes (looknfeel.lua).
  color=$(magick "$theme_root/kaizian-boot/hold.png" -resize '1x1!' -format '%[hex:u.p{0,0}]' info: 2>/dev/null | cut -c1-6)
  [[ $color =~ ^[0-9A-Fa-f]{6}$ ]] && printf '%s\n' "$color" > "$hold_color_file"
}
restore_hold() {
  local t
  if [[ -f $theme_root/kaizian/startup.png ]]; then
    for t in "${hold_targets[@]}"; do install -D -m 0644 "$theme_root/kaizian/startup.png" "$t"; done
    printf '%s\n' 150a1a > "$hold_color_file"
  elif [[ -x /usr/sbin/kaizian-art-sync ]]; then
    /usr/sbin/kaizian-art-sync >/dev/null 2>&1 || true
  fi
}

# Keep the last frame on screen until the compositor's first frame takes
# over, instead of dropping to black between plymouth and the session.
install_quit_dropin() {
  mkdir -p "$(dirname "$quit_dropin")"
  printf '[Service]\nExecStart=\nExecStart=-/usr/bin/plymouth quit --retain-splash\n' > "$quit_dropin"
  systemctl daemon-reload
}

case $mode in
  addon)
    receive_theme kaizian-boot.plymouth || { echo "Refusing the theme: not a boot theme as the plugin makes them" >&2; exit 1; }
    installed=0
    if [[ -n $(extra_dirs) ]]; then
      build_addon "$work/theme" "$work/$addon_name" || { echo "Could not build the boot screen addon" >&2; exit 1; }
      while IFS= read -r extra_dir; do
        [[ -n $extra_dir ]] || continue
        install -Dm644 "$work/$addon_name" "$extra_dir/$addon_name"
        rm -f "$extra_dir/lockscreen.addon.efi"   # pre-release test name
        installed=1
      done < <(extra_dirs)
    fi
    if [[ $installed == 0 ]]; then
      # Not a UKI boot: bake the theme in and rebuild, as the theme mode does.
      echo "No Kaizian UKI under $uki_dir; baking the boot screen into the initramfs instead" >&2
      need_rebuild=1
    fi
    install_quit_dropin
    [[ -n $bg_hex ]] && sync_limine_backdrop "${bg_hex#\#}"
    # The shutdown half: plymouth-reboot/poweroff run plymouthd from the root
    # fs, which never sees the addon, so a live copy of the theme goes there
    # too and becomes the default. plymouthd reads it directly -- no rebuild.
    install_theme "$theme_root/kaizian-boot" replace
    plymouth-set-default-theme kaizian-boot
    install_hold
    ;;
  theme)
    receive_theme kaizian-boot.plymouth || { echo "Refusing the theme: not a boot theme as the plugin makes them" >&2; exit 1; }
    install_theme "$theme_root/kaizian-boot" replace
    plymouth-set-default-theme kaizian-boot
    install_hold
    install_quit_dropin
    [[ -n $bg_hex ]] && sync_limine_backdrop "${bg_hex#\#}"
    need_rebuild=1
    ;;
  stock)
    while IFS= read -r extra_dir; do
      [[ -n $extra_dir ]] || continue
      rm -f "$extra_dir/$addon_name" "$extra_dir/lockscreen.addon.efi"
      rmdir "$extra_dir" 2>/dev/null || true
    done < <(stale_extra_dirs)
    receive_theme kaizian.plymouth || { echo "Refusing the theme: not the stock theme as the plugin packs it" >&2; exit 1; }
    install_theme "$theme_root/kaizian" merge
    plymouth-set-default-theme kaizian
    restore_hold
    # Only rebuild when a theme was actually baked in by the old flow;
    # removing the addon alone restores stock instantly.
    if [[ -d $theme_root/kaizian-boot ]]; then
      rm -rf "$theme_root/kaizian-boot"
      need_rebuild=1
    fi
    rm -f "$quit_dropin"
    systemctl daemon-reload
    restore_limine_backdrop
    ;;
  kaizian-stock)
    # Kaizian's own splash: nothing to receive, it is installed by the system.
    [[ -f $theme_root/kaizian/kaizian.plymouth ]] || { echo "Kaizian's boot theme is missing" >&2; exit 1; }
    while IFS= read -r extra_dir; do
      [[ -n $extra_dir ]] || continue
      rm -f "$extra_dir/$addon_name"
      rmdir "$extra_dir" 2>/dev/null || true
    done < <(stale_extra_dirs)
    plymouth-set-default-theme kaizian
    restore_hold
    if [[ -d $theme_root/kaizian-boot ]]; then
      rm -rf "$theme_root/kaizian-boot"
      need_rebuild=1
    fi
    rm -f "$quit_dropin"
    systemctl daemon-reload
    restore_limine_backdrop
    ;;
  *)
    echo "Unknown mode: $mode" >&2
    exit 1
    ;;
esac

if [[ $need_rebuild == 1 ]]; then
  if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -u -k all
  else
    echo "update-initramfs is missing: the boot splash changes at the next kernel update" >&2
    if [[ $limine_changed == 1 ]]; then refresh_limine; fi
  fi
elif [[ $limine_changed == 1 ]]; then
  refresh_limine
fi
