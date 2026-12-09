#!/usr/bin/env bash
# Adapts Omarchy 4.6 (in $1, default /usr/share/omarchy) to Debian 13's packages:
# Hyprland 0.55.2, Qt 6.8, Quickshell 0.3.0, foot 1.21. Idempotent: run it again after
# refreshing the tree. Each patch checks that it took, so a change upstream fails loudly
# here instead of quietly at the first login.
set -Eeuo pipefail
O=${1:-/usr/share/omarchy}
fail() { echo "kaizian patches: $*" >&2; exit 1; }
ok() { echo "  patched: $*"; }

# 1. Qt 6.8's QML parser reserves `native`; Omarchy uses it as a local variable name
#    in two files (all 154 shell files checked with Qt 6.8's qmlformat).
for f in shell/plugins/background/Background.qml shell/services/BackgroundIntro.qml; do
    [[ -f $O/$f ]] || fail "$f is gone upstream: recheck with qmlformat"
    perl -pi -e 's/\bnative\b(?=\.|\s*(?:===|&&|=\s))/nativeSz/g' "$O/$f"
    grep -qE '\bvar native\b' "$O/$f" && fail "$f still declares 'native'"
    ok "$f (native -> nativeSz)"
done

# 2. DelegateChooser/DelegateChoice are in Qt.labs.qmlmodels on Qt 6.8 (QtQml.Models from 6.9).
f=$O/shell/plugins/bar/Bar.qml
grep -q '^import Qt.labs.qmlmodels$' "$f" ||
    sed -i 's/^import QtQml.Models$/import QtQml.Models\nimport Qt.labs.qmlmodels/' "$f"
grep -q '^import Qt.labs.qmlmodels$' "$f" || fail "Bar.qml: could not add the Qt.labs.qmlmodels import"
ok "Bar.qml (Qt.labs.qmlmodels)"

# 3. Hyprland 0.55: no workspace.special_active event (an unknown event is reported even
#    inside pcall, so the registration becomes a call to a no-op), no monitor.reserved.
f=$O/default/hypr/qconsole.lua
sed -i -e 's/^hl\.on("workspace\.special_active", /;(function() end)("workspace.special_active", /' "$f"
sed -i -e 's/^  local reserved = monitor\.reserved$/  local reserved = monitor.reserved or { top = 0, bottom = 0, left = 0, right = 0 }/' "$f"
grep -q '^hl\.on("workspace\.special_active"' "$f" && fail "qconsole.lua: special_active hook not disabled"
grep -q 'monitor.reserved or {' "$f" || fail "qconsole.lua: monitor.reserved line changed upstream"
ok "qconsole.lua (Hyprland 0.55 events/fields)"

# 4. foot 1.21: [colors] not [colors-dark], no blur=, cursor color in [cursor].
f=$O/default/themed/foot.ini.tpl
if grep -q '^\[colors-dark\]$\|^blur=\|^cursor=' "$f"; then
    cur=$(sed -n 's/^cursor=//p' "$f")
    sed -i -e 's/^\[colors-dark\]$/[colors]/' -e '/^blur=/d' -e '/^# Blur only applies/d' \
        -e '/^# and foot reads it only at launch/d' -e '/^cursor=/d' "$f"
    [[ -n $cur ]] && printf '\n[cursor]\ncolor=%s\n' "$cur" >> "$f"
fi
grep -q '^\[colors\]$' "$f" && ! grep -q '^\[colors-dark\]\|^blur=' "$f" || fail "foot.ini.tpl not adapted"
ok "foot.ini.tpl (foot 1.21)"

# 5. Arch merged sbin into bin; Omarchy's scripts call swapon, rfkill... by bare name.
f=$O/default/uwsm/env.d/10-omarchy
grep -q 'Kaizian: Arch has no separate sbin' "$f" ||
    printf '\n# Kaizian: Arch has no separate sbin\ncase ":$PATH:" in *:/usr/sbin:*) ;; *) export PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin" ;; esac\n' >> "$f"
ok "uwsm env (sbin on PATH)"

# 6. Folio (Omarchy's own file manager) is not coming to Kaizian: Nautilus is the
#    preinstalled default, and `kaizian default files` switches between Nautilus, Flea,
#    Dolphin, Strata and Yazi. Upstream's callers use `omarchy-launch-files`, the portal
#    defaults to gtk, Flea and Strata file dialogs float, and the Setup menu gets Files.
for f in bin/omarchy-theme-bg-install bin/omarchy-install-gaming-retroarch; do
    [[ -f $O/$f ]] || fail "$f is gone upstream"
    sed -i -E 's/(setsid |^)folio( |$)/\1omarchy-launch-files\2/' "$O/$f"
    grep -qE '(^|[ -])folio( |$)' "$O/$f" && fail "$f still starts folio"
    bash -n "$O/$f" || fail "$f no longer parses"
done
f=$O/shell/plugins/panels/dropbox/Service.qml
[[ -f $f ]] || fail "dropbox/Service.qml is gone upstream"
sed -i 's/Quickshell\.execDetached(\["uwsm-app", "--", "folio", String(file\.path)\])/Quickshell.execDetached(["omarchy-launch-files", String(file.path)])/' "$f"
grep -q '"folio"' "$f" && fail "dropbox/Service.qml still starts folio"
grep -qF '["omarchy-launch-files", String(file.path)]' "$f" || fail "dropbox/Service.qml: openFile changed upstream"
f=$O/default/applications/mimeapps.list
[[ -f $f ]] || fail "default/applications/mimeapps.list is gone upstream"
sed -i 's/^inode\/directory=folio\.desktop$/inode\/directory=org.gnome.Nautilus.desktop/' "$f"
grep -q '^inode/directory=org.gnome.Nautilus.desktop$' "$f" || fail "mimeapps: folio default not replaced"
f=$O/config/xdg-desktop-portal/hyprland-portals.conf
[[ -f $f ]] || fail "hyprland-portals.conf is gone upstream"
sed -i 's/^org\.freedesktop\.impl\.portal\.FileChooser=folio;gtk$/org.freedesktop.impl.portal.FileChooser=gtk/' "$f"
grep -q '^org\.freedesktop\.impl\.portal\.FileChooser=gtk$' "$f" || fail "hyprland-portals.conf: FileChooser still names folio"
f=$O/default/hypr/apps/system.lua
[[ -f $f ]] || fail "default/hypr/apps/system.lua is gone upstream"
if ! grep -q 'com\.thisisgm\.flea\.picker' "$f"; then
    grep -q '^o\.window("folio-chooser", { tag = "+floating-window" })$' "$f" ||
        fail "system.lua: folio-chooser rule changed upstream"
    perl -0pi -e 's{(^o\.window\("folio-chooser", \{ tag = "\+floating-window" \}\)\n)}{$1o.window("com.thisisgm.flea.picker", { tag = "+floating-window" })\no.window("io.github.lgse.Strata.FileChooser", { tag = "+floating-window" })\n}m' "$f"
fi
grep -qF 'o.window("com.thisisgm.flea.picker", { tag = "+floating-window" })' "$f" &&
    grep -qF 'o.window("io.github.lgse.Strata.FileChooser", { tag = "+floating-window" })' "$f" ||
    fail "system.lua: file chooser floating rules not applied"
f=$O/default/omarchy/omarchy-menu.jsonc
[[ -f $f ]] || fail "omarchy-menu.jsonc is gone upstream"
if ! grep -q '"setup\.default\.files"' "$f"; then
    grep -q '^  "setup\.default\.editor\.emacs": ' "$f" || fail "omarchy-menu.jsonc: setup.default.editor.emacs changed upstream"
    perl -0pi -e 's{(  "setup\.default\.editor\.emacs": [^\n]*\n)}{$1  "setup.default.files": {"icon":"󰉋","label":"File manager","title":"Default File Manager"},\n  "setup.default.files.nautilus": {"icon":"󰉋","label":"Nautilus","checked":"[[ \\"\$(omarchy-default-files)\\" == \\"nautilus\\" ]]","action":"omarchy-default-files nautilus"},\n  "setup.default.files.flea": {"icon":"󰉋","label":"Flea","checked":"[[ \\"\$(omarchy-default-files)\\" == \\"flea\\" ]]","action":"omarchy-default-files flea"},\n  "setup.default.files.dolphin": {"icon":"󰉋","label":"Dolphin","checked":"[[ \\"\$(omarchy-default-files)\\" == \\"dolphin\\" ]]","action":"omarchy-default-files dolphin"},\n  "setup.default.files.strata": {"icon":"󰉋","label":"Strata","checked":"[[ \\"\$(omarchy-default-files)\\" == \\"strata\\" ]]","action":"omarchy-default-files strata"},\n  "setup.default.files.yazi": {"icon":"󰉋","label":"Yazi","checked":"[[ \\"\$(omarchy-default-files)\\" == \\"yazi\\" ]]","action":"omarchy-default-files yazi"},\n}' "$f"
fi
[[ $(grep -c '"setup\.default\.files' "$f") == 6 ]] || fail "omarchy-menu.jsonc: file manager entries not added"
ok "Files -> omarchy-launch-files / Nautilus default, floating pickers, Setup menu (Folio not coming)"

# 7. bash 5.3 syntax in the interactive shell's setup: the terminal-title hook uses
#    ${ cmd; } and ${| cmd; } (bash 5.3 command substitutions). Debian 13's bash 5.2 errors
#    "bad substitution" before every command. Same title, through a plain $( ).
f=$O/default/bash/init
if grep -qF '${| _omarchy_set_title; }' "$f"; then
    perl -0pi -e 's/_omarchy_set_title\(\) \{\n  local cmd=\$\{ HISTTIMEFORMAT= history 1; \}\n(.*?)  REPLY=(\$\{cmd:\+\$.\\033\]2;.\x22\$\{cmd##\*\/\}\x22\$.\\007.\})\n\}/_omarchy_set_title() {\n  local cmd\n  cmd=\$(HISTTIMEFORMAT= history 1)\n$1  printf "%s" "$2"\n}/s' "$f"
    sed -i "s/^  PS0+='\${| _omarchy_set_title; }'\$/  PS0+='\$(_omarchy_set_title)'/" "$f"
fi
grep -qF '${|' "$f" && fail "bash/init: a \${| } substitution is left (bash 5.3 only)"
grep -qF '${ ' "$f" && fail "bash/init: a \${ cmd; } substitution is left (bash 5.3 only)"
grep -qF "PS0+='\$(_omarchy_set_title)'" "$f" || fail "bash/init: title hook not rewritten"
bash -n "$f" || fail "bash/init no longer parses"
ok "bash/init (title hook without bash 5.3 syntax)"

# 8. Hyprland 0.57 calls Debian's 0.55.2 lacks, on the monitor-change path (a laptop lid,
#    a display plugged in): each is called only when Hyprland has it. Without the first the
#    console's new gaps land a frame later; without the second, workspaces keep their ids.
f=$O/default/hypr/qconsole.lua
grep -q 'if hl.exec_scheduled_prop_refresh_immediately then' "$f" ||
    sed -i 's/^\(\s*\)hl\.exec_scheduled_prop_refresh_immediately()$/\1if hl.exec_scheduled_prop_refresh_immediately then hl.exec_scheduled_prop_refresh_immediately() end/' "$f"
grep -qE '^\s*hl\.exec_scheduled_prop_refresh_immediately\(\)' "$f" && fail "qconsole.lua: exec_scheduled_prop_refresh_immediately still unguarded"
f=$O/default/hypr/monitor-workspaces.lua
grep -q 'if hl.dsp.workspace.change_id then' "$f" ||
    sed -i 's/^\(\s*\)hl\.dispatch(hl\.dsp\.workspace\.change_id(\(.*\)))$/\1if hl.dsp.workspace.change_id then hl.dispatch(hl.dsp.workspace.change_id(\2)) end/' "$f"
grep -qE '^\s*hl\.dispatch\(hl\.dsp\.workspace\.change_id' "$f" && fail "monitor-workspaces.lua: workspace.change_id still unguarded"
ok "qconsole.lua, monitor-workspaces.lua (Hyprland 0.57-only calls guarded)"

# 9. PAM: the lock screen's password service includes Arch's system-local-login for its
#    account checks; Debian's equivalent is common-account (without it the lock screen
#    cannot authenticate, so it never engages).
f=$O/bin/omarchy-apply-lock
sed -i 's/^\(account[[:space:]]\+include[[:space:]]\+\)system-local-login$/\1common-account/' "$f"
grep -q 'system-local-login' "$f" && fail "omarchy-apply-lock still includes system-local-login"
grep -q 'include                     common-account' "$f" || fail "omarchy-apply-lock: account line changed upstream"
ok "omarchy-apply-lock (Debian's common-account)"

# 10. Hyprland 0.55: hl.monitor with a partial table does not merge into the monitor's
#     existing rule (0.56+ does); every field left out takes Hyprland's default, mode
#     1280x720@60. monitor-settings.lua sends only what the monitor panel saved, so a
#     saved scale alone dropped the panel to 720p on every config reload. The fields
#     never chosen there are filled in with what the monitor is running.
f=$O/default/hypr/monitor-settings.lua
if ! grep -q 'kaizian_whole_rule' "$f"; then
    grep -q '^      hl\.monitor(rule(monitor\.name, saved))$' "$f" || fail "monitor-settings.lua: apply call changed upstream"
    grep -q '^function M\.apply(loading, only)$' "$f" || fail "monitor-settings.lua: M.apply changed upstream"
    perl -0pi -e 's/^      hl\.monitor\(rule\(monitor\.name, saved\)\)$/      hl.monitor(kaizian_whole_rule(rule(monitor.name, saved), monitor))/m' "$f"
    perl -0pi -e 's/^function M\.apply\(loading, only\)$/-- Kaizian: Hyprland 0.55 gives every field a rule leaves out its own default\n-- (1280x720\@60, scale 1) instead of keeping the monitor\x27s, so the rule says all of it.\nlocal function kaizian_whole_rule(r, monitor)\n  if not r.mode and (monitor.width or 0) > 0 and (monitor.height or 0) > 0 then\n    r.mode = string.format("%dx%d\@%.3f", monitor.width, monitor.height, monitor.refresh_rate or 60)\n  end\n  r.mode = r.mode or "preferred"\n  if not r.position then\n    r.position = (monitor.x and monitor.y) and string.format("%dx%d", monitor.x, monitor.y) or "auto"\n  end\n  r.scale = r.scale or monitor.scale\n  if r.transform == nil then r.transform = monitor.transform or 0 end\n  return r\nend\n\nfunction M.apply(loading, only)/m' "$f"
fi
grep -q '^      hl\.monitor(kaizian_whole_rule(rule(monitor\.name, saved), monitor))$' "$f" &&
    grep -q '^local function kaizian_whole_rule(r, monitor)$' "$f" || fail "monitor-settings.lua: whole-rule fill not applied"
ok "monitor-settings.lua (whole monitor rules for Hyprland 0.55)"

# 11. One drawer on the bar: Pocket. The tray keeps its own chevron drawer for every icon not
#     pinned, so inside Pocket it was a drawer within a drawer. Every icon not hidden sits in
#     the tray itself, and the chevron is drawn only for bar widgets placed in the tray's own
#     section (or while one is dragged there), which Kaizian's layout has none of. Hiding an
#     icon: omarchy bar set omarchy.tray hidden '["<item id>"]' --json
f=$O/shell/plugins/bar/widgets/Tray.qml
[[ -f $f ]] || fail "Tray.qml is gone upstream"
if ! grep -q 'Kaizian: Pocket is the drawer' "$f"; then
    grep -q '^  readonly property bool hasDrawer: allItems.length > 0 || sectionCount > 0 || barDragging$' "$f" ||
        fail "Tray.qml: hasDrawer changed upstream"
    perl -0pi -e 's/(    if \(pinnedIds\.indexOf\(iid\) !== -1\) return "pinned"\n)    return "drawer"\n/$1    return "pinned"  \/\/ Kaizian: Pocket is the drawer\n/' "$f"
    sed -i 's/^  readonly property bool hasDrawer: allItems.length > 0 || sectionCount > 0 || barDragging$/  readonly property bool hasDrawer: sectionCount > 0 || barDragging/' "$f"
fi
grep -q 'return "pinned"  // Kaizian: Pocket is the drawer' "$f" &&
    grep -q '^  readonly property bool hasDrawer: sectionCount > 0 || barDragging$' "$f" || fail "Tray.qml: drawer not removed"
if ! grep -q 'function itemIsMonochrome(' "$f"; then
    grep -q 'readonly property bool symbolic: root.iconIsSymbolic(icon)' "$f" ||
        fail "Tray.qml: TrayIcon symbolic property changed upstream"
    perl -0pi -e 's{(  function iconIsSymbolic\(icon\) \{\n    var name = String\(icon \|\| ""\)\.split\("\?"\)\[0\]\n    return name\.slice\(-9\) === "-symbolic"\n  \}\n)}{$1\n  // Kaizian: Voxtype ships a blue pixmap for its idle tray icon; tint it to\n  // the bar foreground to match other widgets, keeping its color when active.\n  function itemIsMonochrome(item) {\n    if (!item || String(item.id || "").toLowerCase() !== "voxtype") return false\n    var tt = String(item.tooltipTitle || item.title || "").toLowerCase()\n    return tt.indexOf("recording") === -1 && tt.indexOf("transcribing") === -1\n  }\n}' "$f"
    perl -0pi -e 's{(  component TrayIcon: Item \{\n    id: trayIconRoot\n    required property var icon\n)    readonly property bool symbolic: root\.iconIsSymbolic\(icon\)}{$1    property bool monochrome: false\n    readonly property bool symbolic: monochrome || root.iconIsSymbolic(icon)}' "$f"
    perl -0pi -e 's{(              TrayIcon \{\n                id: rowIcon\n(?:                [^\n]*\n)*?                icon: rowRoot\.modelData\.icon\n)}{$1                monochrome: root.itemIsMonochrome(rowRoot.modelData)\n}' "$f"
    perl -0pi -e 's{(    TrayIcon \{\n(?:      [^\n]*\n)*?      icon: trayItemRoot\.modelData\.icon\n)}{$1      monochrome: root.itemIsMonochrome(trayItemRoot.modelData)\n}' "$f"
fi
grep -q 'function itemIsMonochrome(' "$f" &&
    grep -q 'readonly property bool symbolic: monochrome || root.iconIsSymbolic(icon)' "$f" &&
    grep -q 'monochrome: root.itemIsMonochrome(rowRoot.modelData)' "$f" &&
    grep -q 'monochrome: root.itemIsMonochrome(trayItemRoot.modelData)' "$f" ||
    fail "Tray.qml: monochrome Voxtype tray icon tint not applied"
ok "Tray.qml (no tray drawer: Pocket is the drawer; monochrome Voxtype icon)"

# 12. fontconfig 2.15 (Debian): Omarchy's 50-omarchy.conf *assigns* monospace to JetBrainsMono
#     Nerd Font, which takes "monospace" out of the pattern before 50-user.conf loads, so the
#     font chosen with omarchy font set (a prepend_first on "monospace" in the user's
#     fonts.conf) never matched: the Settings font picker changed the terminals and nothing
#     else. Prepended instead, JetBrainsMono stays the default and a chosen font goes first.
f=$O/default/fontconfig/conf.avail/50-omarchy.conf
[[ -f $f ]] || fail "50-omarchy.conf is gone upstream"
perl -0pi -e 's{(<test name="family" qual="any">\s*<string>monospace</string>\s*</test>\s*<edit name="family" mode=")assign(" binding="strong">\s*<string>JetBrainsMono Nerd Font</string>)}{${1}prepend$2}' "$f"
perl -0ne 'exit(/<string>monospace<\/string>\s*<\/test>\s*<edit name="family" mode="prepend" binding="strong">\s*<string>JetBrainsMono Nerd Font/ ? 0 : 1)' "$f" ||
    fail "50-omarchy.conf: monospace rule changed upstream"
ok "50-omarchy.conf (monospace prepended, so a chosen font wins)"

# 13. hyprchroma-icons refuses theme directories writable by group or others; even if a
#     session started with umask 0002 (e.g. before a relogin), ~/.local/state/omarchy/current/theme
#     must stay 0755 when staged.
f=$O/bin/omarchy-theme-set
[[ -f $f ]] || fail "omarchy-theme-set is gone upstream"
grep -qF 'chmod 0755 "$NEXT_THEME_PATH"' "$f" ||
    sed -i 's/^mkdir -p "\$NEXT_THEME_PATH"$/mkdir -p "$NEXT_THEME_PATH" \&\& chmod 0755 "$NEXT_THEME_PATH"/' "$f"
grep -qF 'chmod 0755 "$NEXT_THEME_PATH"' "$f" || fail "omarchy-theme-set: NEXT_THEME_PATH mkdir changed upstream"
bash -n "$f" || fail "omarchy-theme-set no longer parses"
ok "omarchy-theme-set (staged theme dir is 0755)"

# 14. Display scale: Kaizian's default is 1 (Hyprland's "auto" picked larger scales on 1080p
#     laptops), with GTK/XWayland at 1 to match. A scale chosen in the display panel or in
#     Settings still overrides it per monitor, and GDK_SCALE then follows that choice.
f=$O/default/hypr/monitors.lua
[[ -f $f ]] || fail "default/hypr/monitors.lua is gone upstream"
sed -i -e 's/^hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })$/hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })/' \
       -e 's/^hl.env("GDK_SCALE", "2")$/hl.env("GDK_SCALE", "1")/' "$f"
grep -qx 'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })' "$f" &&
    grep -qx 'hl.env("GDK_SCALE", "1")' "$f" || fail "monitors.lua: default monitor rule changed upstream"
ok "monitors.lua (default scale 1, GDK_SCALE 1)"

# 15. Brave on Debian: Brave's own apt packages install to /opt/brave.com/<brave|brave-origin>/
#     (Arch: /opt/brave-bin, /opt/brave-origin-bin), and Omarchy only creates Brave's policy
#     folder when it installs Brave itself, which on Kaizian goes through Brave's repository
#     instead. So the theme color was never written for Brave, and a running Brave was never
#     told to reload it. Brave's folder is now made with Chromium's and Chrome's, and the
#     refresh also recognizes Debian's paths.
f=$O/install/config/browser-policy.sh
[[ -f $f ]] || fail "install/config/browser-policy.sh is gone upstream"
grep -qx 'browser_policy_setup_dir /etc/brave/policies/managed' "$f" ||
    printf 'browser_policy_setup_dir /etc/brave/policies/managed\n' >> "$f"
grep -qx 'browser_policy_setup_dir /etc/chromium/policies/managed' "$f" || fail "browser-policy.sh changed upstream"
f=$O/bin/omarchy-theme-set-browser
[[ -f $f ]] || fail "omarchy-theme-set-browser is gone upstream"
if ! grep -qF '/opt/brave.com/brave-origin/' "$f"; then
    perl -0pi -e 's{^\[\[ \$running_args == \*"/opt/brave-origin-bin/"\* \]\] && omarchy-cmd-present brave-origin && browsers_to_refresh\+=\(brave-origin\)$}{[[ \$running_args == *"/opt/brave-origin-bin/"* || \$running_args == *"/opt/brave.com/brave-origin/"* ]] && omarchy-cmd-present brave-origin && browsers_to_refresh+=(brave-origin)\n# Kaizian: Brave from Brave\x27s apt repository is brave-browser, in /opt/brave.com/brave/.\n[[ \$running_args == *"/opt/brave.com/brave/"* ]] && omarchy-cmd-present brave-browser && browsers_to_refresh+=(brave-browser)}m' "$f"
fi
grep -qF '*"/opt/brave.com/brave-origin/"* ]] && omarchy-cmd-present brave-origin' "$f" &&
    grep -qF '*"/opt/brave.com/brave/"* ]] && omarchy-cmd-present brave-browser' "$f" || fail "omarchy-theme-set-browser: Brave refresh changed upstream"
bash -n "$f" || fail "omarchy-theme-set-browser no longer parses"
ok "Brave on Debian (policy folder, refresh of /opt/brave.com browsers)"

# 16. Browsers on Debian, and Vivaldi. Brave's Debian package names its command brave-browser
#     (Arch: brave). Vivaldi joins the browsers: default, install (Vivaldi's apt repository),
#     remove, and the Setup menu. Its theme comes from Theme Sync, and it keeps its own
#     extensions (it ignores the bundled-extension flags), like Firefox and Zen.
f=$O/bin/omarchy-default-browser
[[ -f $f ]] || fail "omarchy-default-browser is gone upstream"
if ! grep -q 'vivaldi-stable.desktop' "$f"; then
    sed -i -e 's/|zen|ladybird\]/|zen|ladybird|vivaldi]/' -e 's/|zen|ladybird>/|zen|ladybird|vivaldi>/' \
        -e 's/^  org\.ladybird\.Ladybird\.desktop) echo "ladybird" ;;$/&\n  vivaldi-stable.desktop) echo "vivaldi" ;;/' \
        -e 's/^\(ladybird) browser="ladybird";.*\)$/\1\nvivaldi) browser="vivaldi"; command="vivaldi-stable"; desktop_id="vivaldi-stable.desktop"; name="Vivaldi"; glyph=󰖟 ;;/' \
        -e 's/^brave) browser="brave"; command="brave";/brave) browser="brave"; command="brave-browser";/' \
        -e 's/\[\[ \$browser != "firefox" && \$browser != "zen" && \$browser != "ladybird" \]\]/[[ $browser != "firefox" \&\& $browser != "zen" \&\& $browser != "ladybird" \&\& $browser != "vivaldi" ]]/' "$f"
fi
[[ $(grep -c 'vivaldi' "$f") -ge 5 ]] && grep -q '^brave) browser="brave"; command="brave-browser";' "$f" &&
    grep -q '\$browser != "vivaldi"' "$f" || fail "omarchy-default-browser: browser list changed upstream"
bash -n "$f" || fail "omarchy-default-browser no longer parses"
f=$O/bin/omarchy-install-browser
[[ -f $f ]] || fail "omarchy-install-browser is gone upstream"
if ! grep -q '^vivaldi)' "$f"; then
    sed -i -e 's/|zen|ladybird>/|zen|ladybird|vivaldi>/g' "$f"
    perl -0pi -e 's{^firefox\)\n}{vivaldi)\n  echo "Installing Vivaldi..."\n  omarchy-pkg-add vivaldi || exit 1\n\n  seed_system_title_bar vivaldi\n  omarchy-lifecycle-dispatch post-install vivaldi\n  announce_browser_installed "Vivaldi"\n  ;;\nfirefox)\n}m' "$f"
fi
grep -q '^vivaldi)' "$f" && grep -q 'omarchy-pkg-add vivaldi' "$f" || fail "omarchy-install-browser: vivaldi not added"
bash -n "$f" || fail "omarchy-install-browser no longer parses"
f=$O/bin/omarchy-remove-browser
[[ -f $f ]] || fail "omarchy-remove-browser is gone upstream"
if ! grep -q '^vivaldi)' "$f"; then
    sed -i -e 's/|zen|ladybird>/|zen|ladybird|vivaldi>/g' "$f"
    perl -0pi -e 's{^firefox\)\n}{vivaldi)\n  echo "Removing Vivaldi..."\n  set_fallback_default_browser vivaldi-stable.desktop\n  omarchy-pkg-drop vivaldi\n  ;;\nfirefox)\n}m' "$f"
fi
grep -q '^vivaldi)' "$f" || fail "omarchy-remove-browser: vivaldi not added"
bash -n "$f" || fail "omarchy-remove-browser no longer parses"
f=$O/default/omarchy/omarchy-menu.jsonc
[[ -f $f ]] || fail "omarchy-menu.jsonc is gone upstream"
if ! grep -q '"setup.default.browser.vivaldi"' "$f"; then
    perl -0pi -e 's{(  "setup\.default\.browser\.ladybird": [^\n]*\n)}{$1  "setup.default.browser.vivaldi": {"icon":"󰖟","label":"Vivaldi","checked":"[[ \\"\$(omarchy-default-browser)\\" == \\"vivaldi\\" ]]","action":"omarchy-default-browser vivaldi"},\n}' "$f"
    perl -0pi -e 's{(  "install\.browser\.ladybird": [^\n]*\n)}{$1  "install.browser.vivaldi": {"icon":"󰖟","label":"Vivaldi","disabled":"omarchy-pkg-present vivaldi","action":"omarchy-launch-floating-terminal-with-presentation \x27omarchy-install-browser vivaldi\x27"},\n}' "$f"
    perl -0pi -e 's{(  "remove\.browser\.ladybird": [^\n]*\n)}{$1  "remove.browser.vivaldi": {"icon":"󰖟","label":"Vivaldi","when":"omarchy-pkg-present vivaldi","action":"omarchy-launch-floating-terminal-with-presentation \x27omarchy-remove-browser vivaldi\x27"},\n}' "$f"
fi
[[ $(grep -c '"\(setup\.default\|install\|remove\)\.browser\.vivaldi"' "$f") == 3 ]] || fail "omarchy-menu.jsonc: Vivaldi entries not added"
ok "browsers on Debian (brave-browser) and Vivaldi (default, install, remove, menu)"

# 17. Zed on Debian: Zed's own installer (Kaizian's way to install it) names the command zed;
#     Arch's package names it zeditor, which Omarchy runs.
f=$O/bin/omarchy-default-editor
[[ -f $f ]] || fail "omarchy-default-editor is gone upstream"
sed -i 's/^zed | zeditor) selection="zed"; editor="zeditor";/zed | zeditor) selection="zed"; editor="zed";/' "$f"
grep -q '^zed | zeditor) selection="zed"; editor="zed";' "$f" || fail "omarchy-default-editor: zed line changed upstream"
ok "omarchy-default-editor (zed)"

# 18. First login opens Kaizian's Welcome (the default apps: browser, file manager,
#     terminal, shell, editor, agent, dictation) after Omarchy's own welcome notifications.
f=$O/install/user/first-run/welcome.sh
[[ -f $f ]] || fail "install/user/first-run/welcome.sh is gone upstream"
grep -q 'kaizian-welcome --first-run' "$f" ||
    printf '\n# Kaizian: choose the default apps.\ncommand -v kaizian-welcome >/dev/null && setsid kaizian-welcome --first-run >/dev/null 2>&1 &\n' >> "$f"
bash -n "$f" || fail "first-run welcome.sh no longer parses"
ok "first-run welcome.sh (opens Kaizian's Welcome)"

# 19. Pi isn't one of Kaizian's base packages (Omarchy ships it as one): it installs on
#     demand like the other agents (kaizian pkg add pi-coding-agent, from Pi's release).
f=$O/bin/omarchy-default-agent
[[ -f $f ]] || fail "omarchy-default-agent is gone upstream"
if ! grep -q 'omarchy-pkg-add pi-coding-agent' "$f"; then
    perl -0pi -e 's{^elif \[\[ \$agent == "pi" \|\| \$agent == "local" \]\]; then\n}{elif [[ \$agent == "pi" ]]; then\n  # Kaizian: Pi installs on demand, from its release.\n  agent_present() { omarchy-cmd-present pi; }\n  agent_install() { omarchy-pkg-add pi-coding-agent; }\nelif [[ \$agent == "local" ]]; then\n}m' "$f"
fi
grep -q 'agent_install() { omarchy-pkg-add pi-coding-agent; }' "$f" || fail "omarchy-default-agent: Pi branch changed upstream"
bash -n "$f" || fail "omarchy-default-agent no longer parses"
ok "omarchy-default-agent (Pi installs on demand)"

# 20. AI can be turned off (kaizian ai off, bin/omarchy-ai; the switch in Welcome and Settings).
#     While it is: omarchy-agent starts nothing (the Quake console seeds itself with it), a
#     crash is not offered to an agent, first login doesn't invite one, and Install > AI is
#     hidden. Remove > AI stays, for taking agents off.
f=$O/bin/omarchy-agent
[[ -f $f ]] || fail "omarchy-agent is gone upstream"
grep -q 'omarchy-toggle-enabled ai-off' "$f" ||
    perl -0pi -e 's{^inline=false\n}{# Kaizian: AI turned off.\nif omarchy-toggle-enabled ai-off; then\n  echo "AI is off. Turn it on with: kaizian ai on" >&2\n  exit 1\nfi\n\ninline=false\n}m' "$f"
grep -q '^if omarchy-toggle-enabled ai-off; then$' "$f" || fail "omarchy-agent changed upstream"
bash -n "$f" || fail "omarchy-agent no longer parses"
f=$O/bin/omarchy-crash-watch
[[ -f $f ]] || fail "omarchy-crash-watch is gone upstream"
grep -q 'omarchy-toggle-enabled ai-off' "$f" ||
    perl -0pi -e 's{^(\s*)(\[\[ -n \$\(omarchy-default-agent\) \]\] \|\| continue)$}{$1$2\n$1omarchy-toggle-enabled ai-off && continue}m' "$f"
grep -q 'omarchy-toggle-enabled ai-off && continue' "$f" || fail "omarchy-crash-watch changed upstream"
bash -n "$f" || fail "omarchy-crash-watch no longer parses"
f=$O/install/user/first-run/setup-agent.hook
[[ -f $f ]] || fail "setup-agent.hook is gone upstream"
sed -i 's/^if \[\[ -z \$(omarchy-default-agent) \]\] && omarchy-done/if ! omarchy-toggle-enabled ai-off \&\& [[ -z $(omarchy-default-agent) ]] \&\& omarchy-done/' "$f"
grep -q '^if ! omarchy-toggle-enabled ai-off && ' "$f" || fail "setup-agent.hook changed upstream"
bash -n "$f" || fail "setup-agent.hook no longer parses"
f=$O/default/omarchy/omarchy-menu.jsonc
sed -i '/^  "install\.ai": {/{/"when"/!s/"label":"AI"}/"label":"AI","when":"! omarchy-toggle-enabled ai-off"}/}' "$f"
grep -q '^  "install\.ai": {.*"when":"! omarchy-toggle-enabled ai-off"}' "$f" || fail "omarchy-menu.jsonc: Install > AI changed upstream"
ok "AI off switch (agent, crash offers, first-login invitation, Install > AI)"

# 21. Dictation can be disabled (`kaizian default dictation off` / `none`, from Welcome),
#     which stops and masks the background service and removes the active dictation
#     backend; re-selecting Voxtype unmasks and enables it without re-downloading.
f=$O/bin/omarchy-default-dictation
[[ -f $f ]] || fail "omarchy-default-dictation is gone upstream"
if ! grep -q 'systemctl --user mask --now voxtype.service' "$f"; then
    grep -q 'omarchy-launch-floating-terminal-with-presentation "\$installer"' "$f" ||
        fail "omarchy-default-dictation changed upstream"
    sed -i -E 's/^# omarchy:args=\[backend\]$/# omarchy:args=[backend|off]/; s/default dictation \[backend\]/default dictation [backend|off]/g' "$f"
    perl -0pi -e 's{(if \(\(\$# == 0\)\); then\n  echo "\$backend"\nelse\n)}{$1  if [[ \$backend == "off" || \$backend == "none" ]]; then\n    systemctl --user mask --now voxtype.service >/dev/null 2>&1 || true\n    systemctl --user disable --now hex.service superwhisper.service >/dev/null 2>&1 || true\n    config="\${XDG_CONFIG_HOME:-\$HOME/.config}/omarchy/defaults/dictation"\n    if [[ -d \${config%/*} ]] && command -v flock >/dev/null 2>&1; then\n      ( flock -w 5 9 && rm -f "\$config"; ) 9>"\$config.lock" 2>/dev/null || rm -f "\$config"\n    else\n      rm -f "\$config"\n    fi\n    omarchy-restart-hyprctl >/dev/null 2>&1 || true\n    exit 0\n  fi\n  if [[ \$backend == "voxtype" ]]; then\n    systemctl --user unmask voxtype.service >/dev/null 2>&1 || true\n    config_home="\${XDG_CONFIG_HOME:-\$HOME/.config}"\n    if omarchy-cmd-present voxtype && [[ -f \$config_home/voxtype/config.toml ]]; then\n      systemctl --user enable --now voxtype.service >/dev/null 2>&1 || true\n      omarchy-dictation-use voxtype\n      omarchy-restart-hyprctl >/dev/null 2>&1 || true\n      omarchy-notification-send -g  "\$(omarchy-i18n dictation.voxtypeReady)" "\$(omarchy-i18n dictation.hint)" -t 10000 >/dev/null 2>&1 || true\n      exit 0\n    fi\n  fi\n}m' "$f"
fi
grep -q 'systemctl --user mask --now voxtype.service' "$f" &&
    grep -q 'systemctl --user unmask voxtype.service' "$f" ||
    fail "omarchy-default-dictation: off/voxtype branches not applied"
bash -n "$f" || fail "omarchy-default-dictation no longer parses"
ok "omarchy-default-dictation (off switch + voxtype fast-path)"

# 22. The bar's menu icon toggles kaizian-runner (falling back to omarchy.menu if disabled).
f=$O/shell/plugins/menu/BarWidget.qml
[[ -f $f ]] || fail "shell/plugins/menu/BarWidget.qml is gone upstream"
if ! grep -qF 'toggle("org.kaizian.runner", "{}")' "$f"; then
    grep -qF 'if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")' "$f" ||
        fail "menu/BarWidget.qml: click handler changed upstream"
    perl -0pi -e 's{(      if \(button === Qt\.RightButton\) root\.bar\.run\("xdg-terminal-exec"\)\n)}{$1      else if (root.bar.shell && typeof root.bar.shell.toggle === "function" && root.bar.shell.toggle("org.kaizian.runner", "{}")) return\n}m' "$f"
fi
grep -qF 'else if (root.bar.shell && typeof root.bar.shell.toggle === "function" && root.bar.shell.toggle("org.kaizian.runner", "{}")) return' "$f" ||
    fail "menu/BarWidget.qml: runner toggle not applied"
ok "menu/BarWidget.qml (menu icon opens kaizian-runner)"

# 23. Remove Omarchy 4.6's built-in dock (Kaizian replaces it with System Layout,
#     org.kaizian.dock, and its AppGrid overlay).
rm -rf "$O/shell/plugins/dock"
rm -f "$O/bin/omarchy-dock" "$O/bin/omarchy-refresh-dock" "$O/default/hypr/toggles/dock-glassy.lua"
f=$O/shell/shell.qml
[[ -f $f ]] || fail "shell/shell.qml is gone upstream"
python3 - "$f" <<'PY' || fail "shell/shell.qml: plugin capability grant changed upstream"
import sys
p = sys.argv[1]
s = open(p).read()
if 'key === "org.kaizian.dock"' not in s:
    old1 = 'shell.manifestHasKind(manifest, "menu") ? "menu" : "no-menu"'
    new1 = '(shell.manifestHasKind(manifest, "menu") || String(manifest && manifest.id || "") === "org.kaizian.dock") ? "menu" : "no-menu"'
    old2 = 'appLibrary: shell.manifestHasKind(manifest, "menu")'
    new2 = 'appLibrary: (shell.manifestHasKind(manifest, "menu") || key === "org.kaizian.dock")'
    if s.count(old1) != 1 or s.count(old2) != 1:
        sys.exit(1)
    s = s.replace(old1, new1).replace(old2, new2)
    open(p, "w").write(s)
PY
grep -qF 'key === "org.kaizian.dock"' "$f" || fail "shell/shell.qml: org.kaizian.dock appLibrary grant missing"
f=$O/config/omarchy/shell.json
if [[ -f $f ]]; then
    jq 'del(.dock)' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
    jq -e 'has("dock") | not' "$f" >/dev/null || fail "config/omarchy/shell.json: dock still present"
fi
f=$O/default/omarchy/omarchy-menu.jsonc
[[ -f $f ]] || fail "omarchy-menu.jsonc is gone upstream"
sed -i -E 's/"action":"(omarchy|kaizian)-shell omarchy\.dock apps"/"action":"omarchy-shell org.kaizian.dock apps"/g; /^  "apps": /s/"action":"kaizian-runner toggle"/"action":"omarchy-shell org.kaizian.dock apps"/g; /^  "(appearance\.dock(\.[^"]*)?|update\.config\.dock)": /d' "$f"
grep -q 'omarchy\.dock' "$f" && fail "omarchy-menu.jsonc: dock entries remain"
grep -q '"apps":.*"action":"omarchy-shell org\.kaizian\.dock apps"' "$f" || fail "omarchy-menu.jsonc: apps action missing"
python3 - "$f" <<'PY' || fail "omarchy-menu.jsonc: invalid JSONC after removing dock"
import json, re, sys
raw = open(sys.argv[1]).read()
clean = "\n".join(line for line in raw.splitlines() if not re.match(r"^\s*//", line))
clean = re.sub(r",(\s*[}\]])", r"\1", clean)
json.loads(clean)
PY
f=$O/default/hypr/bindings/utilities.lua
[[ -f $f ]] || fail "bindings/utilities.lua is gone upstream"
sed -i -E 's/\{ ipc = "omarchy\.dock\.apps" \}/"omarchy-shell org.kaizian.dock apps"/; /"Apps", /s/"kaizian-runner toggle"/"omarchy-shell org.kaizian.dock apps"/' "$f"
grep -q 'omarchy\.dock' "$f" && fail "bindings/utilities.lua: omarchy.dock still present"
grep -qF '"Apps", "omarchy-shell org.kaizian.dock apps"' "$f" || fail "bindings/utilities.lua: Apps binding missing"
f=$O/default/omarchy/shortcuts
[[ -f $f ]] || fail "default/omarchy/shortcuts is gone upstream"
sed -i '/^ipc omarchy\.dock\.apps$/d' "$f"
grep -q 'omarchy\.dock' "$f" && fail "shortcuts: omarchy.dock still present"
for b in omarchy-hyprland-workspace-layout-default omarchy-hyprland-workspace-layout-toggle; do
    f=$O/bin/$b
    [[ -f $f ]] || fail "$b is gone upstream"
    sed -i '/omarchy-dock refresh\|omarchy\.dock refresh/d' "$f"
    grep -q 'omarchy\.dock' "$f" && fail "$b: omarchy.dock still present"
    bash -n "$f" || fail "$b no longer parses"
done
f=$O/default/hypr/apps/omarchy-shell.lua
if [[ -f $f ]]; then
    sed -i -E 's/omarchy-dock(\|omarchy-dock-preview\|omarchy-dock-apps)?/kaizian-dock|kaizian-dock-apps/g; s/kaizian-dock(\|kaizian-dock-apps)?/kaizian-dock|kaizian-dock-apps/g' "$f"
    grep -q 'omarchy-dock' "$f" && fail "omarchy-shell.lua: omarchy-dock remains"
    grep -qF 'kaizian-dock|kaizian-dock-apps' "$f" || fail "omarchy-shell.lua: kaizian-dock-apps missing"
fi
f=$O/default/hypr/toggles/window-glassy.lua
if [[ -f $f ]] && ! grep -q 'kaizian-dock' "$f"; then
    sed -i 's/omarchy-bar|/omarchy-bar|kaizian-dock|/' "$f"
    grep -q 'kaizian-dock' "$f" || fail "window-glassy.lua: kaizian-dock not added"
fi
[[ ! -e $O/shell/plugins/dock && ! -e $O/bin/omarchy-dock ]] || fail "built-in dock files still present"
ok "Built-in 4.6 dock removed (System Layout + org.kaizian.dock takes over)"

# fastfetch 2.40 (Debian) prints the whole logo, moves the cursor back up and prints the
# modules beside it; newer ones print both row by row. About counts newlines to size its
# window, so it came out twice as tall, and it reads the logo's color off one row, where 2.40
# sets it only once, above the first: the sheen then repainted the logo in the text color.
f=$O/bin/omarchy-launch-about
[[ -f $f ]] || fail "omarchy-launch-about is gone upstream"
python3 - "$f" <<'PY' || fail "omarchy-launch-about: the layout measurement changed upstream"
import sys
p = sys.argv[1]
s = open(p).read()
if "# Kaizian: fastfetch 2.40" not in s:
    for old, new in (
        ("""  LAYOUT_ROWS=$(printf '%s' "$rendered" | wc -l)\n""",
         """  # Kaizian: fastfetch 2.40 goes back up over the logo; those rows are not new ones.
  local up
  for up in $(printf '%s' "$rendered" | grep -oE "$ESC\\\\[[0-9]+A" | tr -dc '0-9\\n'); do
    LAYOUT_ROWS=$(( LAYOUT_ROWS - up ))
  done\n"""),
        ("""  [[ $row =~ ^(($ESC\\[[0-9;]*m)+) ]] && LOGO_COLOR=${BASH_REMATCH[1]}\n""",
         """  # Kaizian: fastfetch 2.40 sets the color once, above the logo.
  [[ -n $LOGO_COLOR ]] ||
    LOGO_COLOR=$(printf '%s' "$rendered" | head -n "$LOGO_ROW" | grep -oE "$ESC\\\\[[0-9;]*m" | tr -d '\\n')\n"""),
    ):
        if s.count(old) != 1:
            sys.exit(1)
        s = s.replace(old, old + new)
    open(p, "w").write(s)
PY
bash -n "$f" || fail "omarchy-launch-about no longer parses"
ok "omarchy-launch-about (window height and logo color with fastfetch 2.40)"

# About's lines: fastfetch 2.40 hands one command's format on to every later command without
# its own (the CPU details' tree bars showed up all over), Debian's sh prints echo's -e, and
# the package channel is read from pacman's files, which Kaizian doesn't have.
f=$O/etc/fastfetch/config.jsonc
[[ -f $f ]] || fail "etc/fastfetch/config.jsonc is gone upstream"
python3 - "$f" <<'PY' || fail "fastfetch config: the channel or theme line changed upstream"
import json, sys
p = sys.argv[1]
c = json.load(open(p))
cmds = [m for m in c["modules"] if isinstance(m, dict) and m.get("type") == "command"]
channel = [m for m in cmds if "omarchy-version-channel" in m["text"]]
theme = [m for m in cmds if "omarchy-theme-current" in m["text"]]
done = all("format" in m for m in cmds)
if len(theme) != 1 or len(channel) != (0 if done else 1):
    sys.exit(1)
c["modules"] = [m for m in c["modules"] if m not in channel]
for m in cmds:
    m.setdefault("format", "{result}")
theme[0]["text"] = theme[0]["text"].replace("echo -e ", "echo ").replace("\\e[", "\x1b[")
with open(p, "w") as f:
    json.dump(c, f, indent=2, ensure_ascii=False)
    f.write("\n")
PY
ok "About's lines (fastfetch 2.40, dash, no package channel)"

# Quickshell 0.3.0 deletes its IPC registry before the shell's objects when it quits (fixed
# in 0.3.2). Each ShellIpc that went made the others check who answers for their target,
# which used the deleted registry: every shell restart ended in a crash and its notice. One
# turn of the event loop later is as good while running, and never comes when quitting.
f=$O/shell/Commons/IpcRegistry.qml
[[ -f $f ]] || fail "Commons/IpcRegistry.qml is gone upstream"
perl -0pi -e 's/(handlers\.splice\(index, 1\)\n)    touch\(\)\n/$1    Qt.callLater(root.touch)\n/' "$f"
grep -qF 'Qt.callLater(root.touch)' "$f" || fail "IpcRegistry.qml: unregister() changed upstream"
ok "IpcRegistry.qml (no crash when the shell quits on Quickshell 0.3.0)"

# 24. Windows on floating workspaces. Omarchy makes every one opaque. Kaizian makes the active
#     one opaque and lets the others show a little of what is behind them: the inactive opacity
#     that is set, times the 0.96 the floating bar uses, but never so low that they are hard to
#     read, whatever is set (or Glassy asks for).
f=$O/default/hypr/workspace-modes.lua
python3 - "$f" <<'PY' || fail "workspace-modes.lua: the floating opacity rule changed upstream"
import sys
p = sys.argv[1]
s = open(p).read()
if "kaizian_floating_opacity" in s:
    sys.exit(0)
old = """  -- Glassy windows are see-through everywhere, floating workspaces included.
  local glassy = io.open(paths.state_home .. "/omarchy/toggles/hypr/window-glassy.lua", "r")
  if glassy then
    glassy:close()
  else
    o.window({ tag = WORKSPACE_TAG }, { opacity = "1.0 override 1.0 override" })
  end
"""
new = """  kaizian_floating_opacity()
"""
fn = """-- Kaizian: the active window is opaque. The others take the inactive opacity that is set, down to
-- a floor: 0.9 with blur, which turns what is behind into soft color, and 0.94 without it, where
-- text would show through sharp. Small overlays that are watched while inactive stay opaque.
local function kaizian_floating_opacity()
  local function toggled(name)
    local file = io.open(paths.state_home .. "/omarchy/toggles/hypr/" .. name .. ".lua", "r")
    if file then
      file:close()
    end
    return file ~= nil
  end

  local fade = 0.96
  if toggled("window-glassy") then
    fade = 0.75
  elseif kaizian_full_opacity or toggled("window-opaque") then
    fade = 1
  end

  local floor = hl.get_config("decoration.blur.enabled") and 0.9 or 0.94
  local inactive = (tonumber(hl.get_config("decoration.inactive_opacity")) or 1) * fade
  inactive = math.max(floor, math.min(1, inactive))

  o.window({ tag = WORKSPACE_TAG }, { opacity = string.format("1.0 override %.3f override 1.0 override", inactive) })
  for _, match in ipairs({ { tag = "pip" }, { class = "^WebcamOverlay-(small|medium|large)$" } }) do
    o.window(match, { opacity = "1.0 override 1.0 override 1.0 override" })
  end
end

"""
at = "-- What floating workspaces need on top of the rest of the config"
if s.count(old) != 1 or s.count(at) != 1:
    sys.exit(1)
s = s.replace(old, new).replace(at, fn + at)
open(p, "w").write(s)
PY
grep -q '^  kaizian_floating_opacity()$' "$f" || fail "workspace-modes.lua: floating opacity not applied"
ok "workspace-modes.lua (active window opaque, inactive ones softly see-through)"

# 25. Mozc Setup, the settings of the Japanese input method. Debian's fcitx5-mozc brings its
#     launcher entry along; it stays out of the launcher, as Omarchy keeps fcitx5's own tools.
f=$O/default/omarchy/launcher.hides
[[ -f $f ]] || fail "launcher.hides is gone upstream"
grep -qx 'setup-mozc' "$f" || sed -i '$a setup-mozc' "$f"
grep -qx 'setup-mozc' "$f" || fail "launcher.hides: setup-mozc not added"
ok "launcher.hides (Mozc Setup)"

# 26. Arch Linux, systemd-boot, 37signals and what else Kaizian does not have come out, and
#     Debian's way goes in (debian.sh, debian.py, menu.py, bin/debian).
bash "$(dirname "${BASH_SOURCE[0]}")/debian.sh" "$O" || fail "the Debian port"

echo "kaizian patches: all applied to $O"
