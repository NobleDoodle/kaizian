#!/usr/bin/env python3
"""debian.py <tree>: the changes debian.sh makes inside upstream's files.

edit(file, (old, new)...) replaces each old text, which must be there exactly once, or the new one
already (a second run). Anything else means the file changed upstream, and stops the build.
"""
import re
import sys
from pathlib import Path

tree = Path(sys.argv[1])
done = []


def stop(message):
    sys.exit(f"kaizian debian.py: {message}")


def edit(name, *changes):
    path = tree / name
    if not path.is_file():
        stop(f"{name} is gone upstream")
    text = before = path.read_text()
    for old, new in changes:
        if new and new in text and (old not in new or text.count(old) == text.count(new)):
            continue
        if old not in text and not new:
            continue
        if text.count(old) != 1:
            stop(f"{name}: changed upstream near: {old.strip()[:90]!r}")
        text = text.replace(old, new)
    if text != before:
        path.write_text(text)
    done.append(name.rsplit("/", 1)[-1])


def every(name, old, new):
    """Every match of a pattern; none is fine the second time."""
    path = tree / name
    if not path.is_file():
        stop(f"{name} is gone upstream")
    text = path.read_text()
    changed = re.sub(old, new, text)
    if changed == text and not re.search(re.escape(new.split("\\")[0]) if new else r"\Z", text):
        stop(f"{name}: no {old!r}")
    path.write_text(changed)
    done.append(name.rsplit("/", 1)[-1])


def cut(name, start, end, put=""):
    """From the first line that has start up to the one that has end (kept)."""
    path = tree / name
    text = path.read_text()
    if start not in text or (put and put in text):
        if put and put not in text:
            stop(f"{name}: no {start!r}")
        return
    a = text.index(start)
    b = text.find(end, a)
    if b < 0:
        stop(f"{name}: no {end!r} after {start!r}")
    path.write_text(text[:a] + put + text[b:])
    done.append(name.rsplit("/", 1)[-1])


# ---- packages ------------------------------------------------------------------------------------
every("bin/omarchy-install-browser", r"omarchy-pkg-aur-add", "omarchy-pkg-add")
edit("bin/omarchy-install-editor-emacs",
     (" via the kaizian-emacs AUR package" if "via the kaizian-emacs" in (tree / "bin/omarchy-install-editor-emacs").read_text()
      else " via the omarchy-emacs AUR package", ""),
     ("omarchy-pkg-aur-add omarchy-emacs", "omarchy-pkg-add omarchy-emacs"))
edit("bin/omarchy", ("`update aur` only matches the `update` binary, leaving `aur`", "`update now` only matches the `update` binary, leaving `now`"))
edit("bin/omarchy-agent-account-add",
     ("rather than looking like the login hanging. pacman only draws progress", "rather than looking like the login hanging. apt only draws progress"),
     ("waiting on a privileged pacman transaction", "waiting on a privileged apt transaction"))
edit("bin/omarchy-install-openclaw-cli",
     ("A copy in /usr belongs to pacman,", "A copy in /usr belongs to the system,"),
     ("without it --now has a pacman step to take", "without it --now has a package to install"))
edit("bin/omarchy-remove-launcher-entry",
     ('package_name="$(pacman -Qqo -- "$desktop_file" 2>/dev/null | head -1)"',
      'package_name="$(dpkg-query -S "$desktop_file" 2>/dev/null | grep -v "^diversion by" | head -1 | sed "s/[,:].*//")"'),
     ("sudo pacman -Rns $quoted_package", "sudo apt-get purge --auto-remove $quoted_package"))
edit("bin/omarchy-camera-guard",
     ('''  v=$(pacman -Q libcamera 2>/dev/null) && (( $(vercmp "${v#* }" 0.8.0) >= 0 )) &&
    { log "libcamera ${v#* } fixes both faults; standing down"; exit 1; }
''', '''  v=$(dpkg-query -W -f '${db:Status-Abbrev} ${Version}\\n' 'libcamera0*' 2>/dev/null | sed -n 's/^ii *//p' | sort -V | tail -1)
  [[ -n $v ]] && dpkg --compare-versions "$v" ge 0.8.0 &&
    { log "libcamera $v fixes both faults; standing down"; exit 1; }
'''))
cut("bin/omarchy-migrate", "wait_for_pacman_transaction() {", 'mkdir -p "$STATE_DIR"', '''# A migration may install packages, which waits for nobody while apt holds its lock.
wait_for_apt() {
  pgrep -x 'apt|apt-get|dpkg|unattended-upgr' >/dev/null || return 0
  echo "$(omarchy-i18n update.migrationsWaiting)"

  for _ in {1..900}; do
    pgrep -x 'apt|apt-get|dpkg|unattended-upgr' >/dev/null || return 0
    sleep 1
  done

  echo "$(omarchy-i18n update.migrationsDeferred)"
  exit 0
}

wait_for_apt

''')
edit("bin/omarchy-update-firmware", ('''if [[ -d /sys/firmware/efi ]] && [[ -f /usr/lib/fwupd/efi/fwupdx64.efi ]]; then
  sudo install -D /usr/lib/fwupd/efi/fwupdx64.efi /boot/EFI/arch/fwupdx64.efi
fi

''', ""), (". Ensures the fwupd EFI binary is installed", ""))
edit("bin/omarchy-rollcall", ("omarchy-version-channel", "kaizian-channel current"))
# The edition switch: no mirrors to swap on Debian, and nothing to update for it.
edit("bin/omarchy-region-set", ('''omarchy-refresh-pacman
# The update runs the migrations and shell restart the refreshed packages need.
# The switch is done by now, so a failure there gives only the update's advice.
trap - ERR
OMARCHY_UPDATE_UNATTENDED=0 omarchy-update -y
''', '''trap - ERR
omarchy-restart-shell || true
'''))
cut("bin/omarchy-region-set", "# sudo remembers a password per terminal", "# A failure past this point")

# ---- games ---------------------------------------------------------------------------------------
every("bin/omarchy-games-retro-cores", r"/usr/lib/libretro", "/usr/lib/x86_64-linux-gnu/libretro")
every("bin/omarchy-games-retro-install", r"/usr/lib/libretro", "/usr/lib/x86_64-linux-gnu/libretro")
edit("bin/omarchy-install-gaming-tools", ('''if omarchy-hw-x86; then
  packages+=(lib32-mangohud lib32-gamemode)
fi
''', '''# 32-bit games need them too, once Steam or Lutris has turned i386 packages on.
if dpkg --print-foreign-architectures | grep -qx i386; then
  packages+=(mangohud:i386 libgamemodeauto0:i386)
fi
'''))
edit("bin/omarchy-remove-gaming-tools", ("gamemode lib32-mangohud lib32-gamemode", "gamemode mangohud:i386 libgamemodeauto0:i386"))
edit("bin/omarchy-install-gaming-lutris",
     ('''# Satisfy umu-launcher's lib32-vulkan-driver dependency before --noconfirm
# can select an NVIDIA provider on an AMD or Intel system.
''', "# 32-bit Windows games run on 32-bit drivers.\n"),
     ("lutris umu-launcher wine-staging wine-mono wine-gecko winetricks", "lutris wine-staging winetricks"))

# ---- sign-in: common-auth, ssh.service --------------------------------------------------------------
edit("bin/omarchy-setup-security-fingerprint",
     ('''# libfprint-git tracks upstream''', '''packages=(fprintd usbutils)
# libfprint-git tracks upstream''') if "libfprint-git tracks upstream" in (tree / "bin/omarchy-setup-security-fingerprint").read_text()
     else ("\x00", ""))
cut("bin/omarchy-setup-security-fingerprint", "# libfprint-git tracks upstream", 'if omarchy-pkg-missing "${packages[@]}"; then')
edit("bin/omarchy-setup-security-fingerprint",
     ('  sudo pacman -S --needed --noconfirm --ask 4 -- "${packages[@]}"', '  omarchy-pkg-add "${packages[@]}"'))
cut("bin/omarchy-setup-security-fingerprint-enroll", "  # libfprint-git conflicts with stock libfprint", '  if omarchy-pkg-missing "${packages[@]}"')
edit("bin/omarchy-setup-security-fingerprint-enroll",
     ("local packages=(libfprint-git fprintd usbutils) libfprint_owner duplicate_check=0", "local packages=(fprintd usbutils) duplicate_check=0"),
     ('    pacman -S --needed --noconfirm --ask 4 -- "${packages[@]}" </dev/null >&2 || fail packages',
      '    omarchy-pkg-add "${packages[@]}" </dev/null >&2 || fail packages'))
cut("bin/omarchy-remove-security-fingerprint", "remove_pam_config() {", "remove_lock_fingerprint_pam() {", '''remove_pam_config() {
  echo "Removing fingerprint authentication from sudo, polkit and sign-in..."
  omarchy-apply-fingerprint-pam --remove
}

''')
edit("bin/omarchy-remove-security-fingerprint", ("omarchy-pkg-drop fprintd libfprint libfprint-git", "omarchy-pkg-drop fprintd"))

cut("bin/omarchy-setup-security-fido2", "setup_pam_config() {", 'echo -e "\\e[32mSetting up FIDO2 device', '''# Debian's sudo, polkit and greeter include /etc/pam.d/common-auth, which pam-auth-update writes
# from the profiles in /usr/share/pam-configs.
setup_pam_config() {
  echo "Configuring sudo, polkit and sign-in for FIDO2 authentication..."
  sudo env DEBIAN_FRONTEND=noninteractive /usr/sbin/pam-auth-update --enable kaizian-fido2
  if ! grep -qs 'pam_u2f\\.so' /etc/pam.d/common-auth; then
    echo "/etc/pam.d/common-auth was changed by hand, so it was left alone. Run: sudo pam-auth-update" >&2
    exit 1
  fi
}

''')
cut("bin/omarchy-remove-security-fido2", "remove_pam_config() {", 'echo -e "\\e[32mRemoving FIDO2 device', '''remove_pam_config() {
  echo "Removing FIDO2 authentication from sudo, polkit and sign-in..."
  sudo env DEBIAN_FRONTEND=noninteractive /usr/sbin/pam-auth-update --disable kaizian-fido2
  # The key's file goes next: a stack that still asks for it would only slow every sign-in.
  if grep -qs 'pam_u2f\\.so' /etc/pam.d/common-auth; then
    echo "/etc/pam.d/common-auth was changed by hand and still asks for a key. Run: sudo pam-auth-update" >&2
    exit 1
  fi
}

''')
edit("shell/plugins/polkit/PolkitAgent.qml", ('path: "/etc/pam.d/polkit-1"', 'path: "/etc/pam.d/common-auth"'))

# Debian's unit is ssh.service, and its package starts the server by itself: it waits, as on
# Omarchy, until a key is authorized and passwords are off.
every("bin/omarchy-setup-security-sshd", r"\bsshd\.service\b", "ssh.service")
every("bin/omarchy-remove-security-sshd", r"\bsshd\.service\b", "ssh.service")
edit("bin/omarchy-setup-security-sshd", ('''  echo "Installing the OpenSSH server..."
  omarchy-pkg-add openssh
''', '''  echo "Installing the OpenSSH server..."
  if omarchy-pkg-missing openssh; then
    omarchy-pkg-add openssh
    sudo systemctl disable --now ssh.service
  fi
'''))

# Passwordless sudo: upstream wants to see its pacman hook before it grants anything, so on
# Debian it never did. What ends a grant is the timer, and the tmpfiles rule at every boot.
cut("bin/omarchy-sudo-passwordless", '  verify_root_path "$PACKAGE_HOOK" || return 1', "}\n\npackage_removing_locked() {")
edit("bin/omarchy-sudo-passwordless",
     ("  local active_rules hook\n", "  local active_rules\n"),
     ("readonly PACKAGE_HOOK=/usr/share/libalpm/hooks/05-omarchy-passwordless-revoke.hook\n", ""))
text = (tree / "bin/omarchy-sudo-passwordless").read_text()
(tree / "bin/omarchy-sudo-passwordless").write_text(
    text.replace("least of all pacman's pre-transaction hook", "least of all a package's").replace("ALPM must abort before", "Abort before"))

# Passwordless login: cryptsetup-initramfs reads crypttab, and takes the key through a keyscript
# (files/passwordless-unlock), which falls back to asking. A hook of initramfs-tools puts the key
# in the image.
name = "bin/omarchy-setup-security-passwordless-login"
edit(name, ('readonly MKINITCPIO_DROPIN="${TEST_ROOT}/etc/mkinitcpio.conf.d/99-omarchy-passwordless-login.conf"',
            '''readonly INITRAMFS_HOOK="${TEST_ROOT}/etc/initramfs-tools/hooks/kaizian-passwordless-login"
readonly CRYPTTAB="${TEST_ROOT}/etc/crypttab"
readonly KEYSCRIPT=/usr/local/lib/kaizian/passwordless-unlock'''))
cut(name, "detect_initramfs_hook() {", "# Print the enabled key slots on a LUKS device", '''# The root disk's crypttab line with the key and its keyscript, or (off) without them. The
# options the line came with stay.
set_crypttab() {
  local mode=$1 uuid=$2 new
  new=$(awk -v mode="$mode" -v uuid="$uuid" -v key=/crypto_keyfile.bin -v script="$KEYSCRIPT" '
    /^[[:space:]]*#/ || NF < 2 || tolower($2) != "uuid=" tolower(uuid) { print; next }
    {
      n = split(NF >= 4 ? $4 : "luks", option, ",")
      options = ""
      for (i = 1; i <= n; i++)
        if (option[i] !~ /^(keyscript=|tries=4$)/) options = options (options == "" ? "" : ",") option[i]
      if (mode == "on") options = options ",keyscript=" script ",tries=4"
      print $1 "  " $2 "  " (mode == "on" ? key : "none") "  " options
      found = 1
    }
    END { exit !found }' "$CRYPTTAB") || { echo "No line for UUID=$uuid in $CRYPTTAB." >&2; return 1; }
  write_atomic_file "$CRYPTTAB" "$(stat -c %a "$CRYPTTAB")" "${new}"$'\\n'
}

''')
cut(name, "install_mkinitcpio_dropin() {", "install_expire_service() {", '''install_initramfs_hook() {
  local body
  body=$(cat <<'EOF'
#!/bin/sh
# Managed by omarchy-setup-security-passwordless-login: the disk key, in the boot image.
[ "$1" = prereqs ] && exit 0
if [ -f /crypto_keyfile.bin ] && [ ! -L /crypto_keyfile.bin ]; then
    cp /crypto_keyfile.bin "$DESTDIR/crypto_keyfile.bin" && chmod 0400 "$DESTDIR/crypto_keyfile.bin"
fi
EOF
)
  write_atomic_file "$INITRAMFS_HOOK" 0755 "${body}"$'\\n'
}

''')
text = (tree / name).read_text()
if "MKINITCPIO_DROPIN" in text:
    text = text.replace('''  rm -f -- "$MKINITCPIO_DROPIN" "$STATE_FILE"
  remove_expire_service

  omarchy-boot-cmdline unset "$CMDLINE_GROUP" || return 1
''', '''  # The keyscript asks for the password once the key is gone, so a boot image that could not be
  # rebuilt still opens the disk.
  set_crypttab off "${STATE_UUID:-$(lsblk -dno UUID "$dev")}" || return 1
  rm -f -- "$MKINITCPIO_DROPIN" "$STATE_FILE"
  remove_expire_service

''').replace("install_mkinitcpio_dropin || return 1", "install_initramfs_hook || return 1")
    text = text.replace('''  if [[ $hook == "sd-encrypt" ]]; then
    omarchy-boot-cmdline set "$CMDLINE_GROUP" "rd.luks.key=${uuid}=/crypto_keyfile.bin" || return 1
    cmdline_written=1
  fi
''', '''  crypttab_written=1
  set_crypttab on "$uuid" || return 1
''').replace('''      if (( cmdline_written )); then
        omarchy-boot-cmdline unset "$CMDLINE_GROUP" >/dev/null 2>&1 || true
      fi
''', '''      if (( crypttab_written )); then
        set_crypttab off "$uuid" >/dev/null 2>&1 || true
      fi
''').replace("cmdline_written=0", "crypttab_written=0").replace("hook=$(detect_initramfs_hook)", "hook=initramfs-tools")
    text = text.replace('readonly CMDLINE_GROUP="omarchy-passwordless-login"\n', "")
    text = text.replace('readonly PROC_CMDLINE="${TEST_ROOT:+${TEST_ROOT}/proc/cmdline}"\n', "")
    text = text.replace("MKINITCPIO_DROPIN", "INITRAMFS_HOOK")
    (tree / name).write_text(text)
for gone in ("cmdline_written", "CMDLINE_GROUP", "detect_initramfs_hook", "mkinitcpio", "PROC_CMDLINE"):
    if gone in (tree / name).read_text():
        stop(f"{name}: {gone} is still there")
for there in ('set_crypttab on "$uuid"', "set_crypttab off", "install_initramfs_hook ||", "hook=initramfs-tools"):
    if there not in (tree / name).read_text():
        stop(f"{name}: {there} did not go in")

# ---- boot and hardware ------------------------------------------------------------------------------
edit("bin/omarchy-apply-gpu-memory", ("/etc/limine-entry-tool.d/amd-gpu-memory.conf", "/etc/kaizian/cmdline.d/amd-gpu-memory.conf"),
     ("Limine's drop-in file", "the group's file"))

# ---- 37signals, dropped apps ------------------------------------------------------------------------
edit("default/regions/global/applications", ("Basecamp\n", ""), ("HEY\n", ""))
edit("default/applications/mimeapps.list", ("x-scheme-handler/mailto=HEY.desktop\n", ""))
for name, gone in (("default/applications/mimeapps.list", r"(?m)^[^=\n]+=omaview\.desktop\n"),
                   ("default/hypr/bindings/regions/global.lua", r"(?m)^o\.bind\(.*app\.hey\.com.*\n"),
                   ("default/hypr/apps/system.lua", r'(?m)^o\.window\("(?:omaview|folio-preview)".*\n'),
                   ("default/hypr/bindings/applications.lua", r'(?m)^  o\.bind\(.*tui = "cliamp".*\n'),
                   ("default/polkit/org.omarchy.pkg-add-curated.policy",
                    r'(?s)  <action id="[^"]*">(?:(?!</action>).)*argv1">(?:basecamp-cli|hey-cli|once-bin|cursor-bin|cliamp|omacut|hype|monologue|signed|fantasi|flowtunes|gliff|owe|omaview|folio)<(?:(?!</action>).)*</action>\n*')):
    path = tree / name
    path.write_text(re.sub(gone, "", path.read_text()))
    done.append(path.name)
edit("default/hypr/windows.lua", ("org\\\\.gnome\\\\.Nautilus|folio)", "org\\\\.gnome\\\\.Nautilus)"))
edit("config/omarchy/extensions/omarchy-menu.jsonc", ("uwsm-app -- folio ~/Documents", "omarchy-launch-files ~/Documents"))
every("bin/omarchy-webapp-install", r'"HEY" or the historical "HEY\.png"', '"Discord" or the historical "Discord.png"')
edit("bin/omarchy-webapp-install", ("such as HEY's mailto handler", "such as Zoom's link handler"))
edit("bin/omarchy-cmd-terminal-cwd", ("== */folio ]]", "== */flea ]]"))
cut("bin/omarchy-reinstall-configs", "if omarchy-cmd-present omarchy-nvim-refresh; then", "# /etc/skel holds the shared defaults")

# The editor Cursor, by its name: upstream calls it after another company's agent.
for name in ("bin/omarchy-default-editor", "bin/omarchy-theme-set-vscode", "bin/omarchy-agent-usage-cursor", "bin/omarchy-agent-usage-grokbot"):
    path = tree / name
    path.write_text(path.read_text().replace("Grok Build", "Cursor"))
edit("bin/omarchy-install-and-launch", ("'Grok Build' cursor-bin cursor", "'Sublime Text' sublime-text-4 sublime_text"))
for name in ("bin/omarchy-agent", "bin/omarchy-agent-account-add", "default/applications/omarchy-agent-grok.desktop",
             "default/polkit/org.omarchy.pkg-add-curated.policy"):
    path = tree / name
    path.write_text(path.read_text().replace("Grok Build", "Grok CLI"))

# Local models came with omarchy-local-ai, which Kaizian does not ship.
text = (tree / "bin/omarchy-default-agent").read_text()
text = re.sub(r'(?m)^local\) agent="local"; name="Local model" ;;\n', "", text)
text = text.replace("args=[local|pi|", "args=[pi|").replace("default-agent <local|pi|", "default-agent <pi|")
text = re.sub(r" \| (?:omarchy|kaizian) default agent local(?: [\w.-]+)?", "", text)
(tree / "bin/omarchy-default-agent").write_text(text)
if 'name="Local model"' in text or "<local|" in text:
    stop("omarchy-default-agent: the local model is still offered")

edit("bin/omarchy-agent", ("and omarchy-models-warmup puts on a show for it there", "and shows that it does"),
     ('      omarchy-models-warmup ${local_model:+"$local_model"} || exit 1\n', '      omarchy-models start ${local_model:+"$local_model"} || exit 1\n'))

# ---- comments and help that name what is gone ---------------------------------------------------------
edit("bin/omarchy-provision-user", ("omarchy-provision-owner runs first-install", "first-boot setup runs first-install"))
edit("bin/omarchy-launch-shell", ("in place of the boot logo (omarchy-provision-owner), in the boot", "in place of the boot logo, in the boot"))
edit("shell/startup-cover.qml", ("(omarchy-provision-owner, omarchy-launch-shell)", "(omarchy-launch-shell)"))
edit("bin/omarchy-dev-link", ("""creation) are NOT covered — for those, use omarchy-dev-pkg-test to build
and install the package from the checkout.""", "creation) are NOT covered."))

# ---- the shell ---------------------------------------------------------------------------------------
name = "shell/plugins/menu/Menu.qml"
cut(name, "    // systemd-boot's snapshot entries, newest first", '    "snapshots": {', '''    // The snapshots in the Limine menu, newest first, as limine-snapper-sync listed them.
    // Picking one restores it, after asking, in a terminal.
''')
edit(name, ('script: "[[ $(omarchy-boot-backend) == systemd-boot ]] || exit 0; omarchy-snapshot list', 'script: "omarchy-snapshot list'),
     ("omarchy-snapshot boot ", "omarchy-snapshot restore "))

name = "shell/plugins/menu/MenuModel.js"
edit(name, ('  "omarchy-boot-backend",\n  "omarchy-channel-current",\n', '  "kaizian-channel current",\n'),
     ('  "omarchy-dock background",\n  "omarchy-dock position",\n  "omarchy-dock visibility",\n', ""))
cut(name, "// `pacman -Q` resolves a name", "function guardHelpers() {", '''// Kaizian's menu-guards.sh does that from dpkg and the package maps. Without it the real commands
// answer, one process each.
''')
cut(name, "  return 'declare -A __omarchy_pkgs=()\\n'", "    + 'omarchy-cmd-present() {", "  return '[[ ! -r /usr/share/kaizian/menu-guards.sh ]] || source /usr/share/kaizian/menu-guards.sh\\n'\n")
text = (tree / name).read_text()
if "pacman" in text or "guardPackageSnapshot" in text:
    stop("MenuModel.js: the package guards still ask pacman")

print(f"  patched: {len(set(done))} files for Debian ({', '.join(sorted(set(done)))[:140]}...)")
