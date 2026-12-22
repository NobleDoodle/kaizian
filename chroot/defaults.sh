#!/usr/bin/env bash
# shellcheck shell=bash
# Kaizian's defaults: its themes (Kaizian, the default, plus joyful, verdant, scotch), its
# plugins (Workspaces, kaizian-runner, Theme Sync, LocalSend,
# Settings with Lockscreen Settings, Pocket), its
# window spacing, font sizes and keybindings. Everything comes from this repository:
# themes/, plugins/, files/defaults/. Sourced by chroot/image.sh (run after desktop_system),
# and by tests/live-target.sh.
# Needs: HERE (the repo), KAIZIAN, SUITE.
#   defaults_system     the themes, the plugins' system parts, /etc/skel

DEFAULT_BROWSER=brave-origin     # Brave Origin, from Brave's apt repository (pkg/repos/brave.repo)
DEFAULT_TERMINAL=com.mitchellh.ghostty.desktop   # Ghostty, built by extras/build.sh
DEFAULT_MONO_FONT="Noto Mono"   # monospace: terminals, the bar, code (upstream ships JetBrainsMono Nerd Font)
# Theme Sync's GTK 3 theme and its default icon set, from upstream (not in Debian).
ADW_GTK3_VER=v6.5
ADW_GTK3_SHA=a81780fadfc432be0fc3d89c4ebb41aa28e4f032d42c36f9789c57dd10cfa41c
# Yaru with every accent color Theme Sync maps to (Debian's 24.04 lacks wartybrown and
# yellow): Ubuntu's architecture-independent icon package.
# Ubuntu's archive first, a mirror second: the checksum pins the file, so either serves it
# (mirrors.kernel.org was unreachable for an afternoon on 2026-12-20 and stopped a build).
YARU_DEB=http://archive.ubuntu.com/ubuntu/pool/main/y/yaru-theme/yaru-theme-icon_26.10.3ubuntu_all.deb
YARU_DEB_MIRROR=https://mirrors.kernel.org/ubuntu/pool/main/y/yaru-theme/yaru-theme-icon_26.10.3ubuntu_all.deb
YARU_SHA=e6dc3e6336870cd32635e42283bdb3e7c92716f0ee3f4d7a973fb625cf820336
REVERSAL_URL=https://github.com/yeyushengfan258/Reversal-icon-theme.git
REVERSAL_COMMIT=2c8122287e3bad5a6bf860ddd8c7e3b78cf4d451
# WhiteSur (GPL-3.0), macOS-style icons, Theme Sync's fourth set: a pinned release tarball.
WHITESUR_VER=2026-09-10
WHITESUR_SHA=406c9cd59705583f1754b0eaca96cc48bafda042b88ef143f16d8ae1820ecd95
# Dictation: Voxtype and its Parakeet Ultra model, pinned in pkg/install/voxtype.sh, the
# same script that removes them and puts them back later.
VOXTYPE_PKG=$HERE/pkg/install/voxtype.sh

defaults_themes() {
    log "Themes: Kaizian (the default), joyful, verdant, scotch..."
    local t r
    for t in "$HERE"/themes/*/; do
        t=$(basename "$t")
        rm -rf "${KAIZIAN:?}/themes/$t"
        cp -R "$HERE/themes/$t" "$KAIZIAN/themes/$t"
    done
    # Every theme's preview.png is a picture of Kaizian's desktop (previews/shoot.sh makes them):
    # Kaizian's own themes carry theirs, the built-in ones theirs in base/themes, so desktop_tree
    # alone installs the right ones.
    for t in "$KAIZIAN"/themes/*/; do
        t=$(basename "$t")
        [[ -f $HERE/base/themes/$t/preview.png || -f $HERE/themes/$t/preview.png ]] ||
            warn "theme $t has no picture of Kaizian's desktop: run previews/shoot.sh"
    done
    chmod -R a+rX,go-w "$KAIZIAN/themes"
    # A new install starts on Kaizian, whatever the region (upstream picks one per region).
    for r in "$KAIZIAN"/default/regions/*/theme; do echo kaizian > "$r"; done
}

# What Theme Sync's engine uses: Debian's packages, adw-gtk3 and Reversal from upstream.
# defaults_yaru: Yaru's icons from Ubuntu's pinned .deb (newer than Debian's), which Theme Sync
# draws on. A vendor package, not Kaizian's: the image installs it beside Kaizian's packages.
defaults_yaru() {
    local tmp; tmp=$(mktemp -d)
    if fetch_pinned "$YARU_DEB" "$YARU_SHA" "$tmp/yaru.deb" ||
        fetch_pinned "$YARU_DEB_MIRROR" "$YARU_SHA" "$tmp/yaru.deb"; then
        apt-get install -y --no-install-recommends --allow-downgrades "$tmp/yaru.deb" >/dev/null || die "Yaru icons did not install"
    else
        die "Yaru icons: download failed or checksum mismatch"
    fi
    rm -rf "$tmp"
}

defaults_theme_sync_deps() {
    log "Theme Sync: its engine and what it uses..."
    install_available jq python3 python3-pil python3-numpy python3-plyvel \
        adwaita-icon-theme gnome-themes-extra dconf-cli git >/dev/null || warn "some of Theme Sync's packages failed"
    defaults_yaru
    local tmp; tmp=$(mktemp -d)
    if fetch_pinned "https://github.com/lassekongo83/adw-gtk3/releases/download/$ADW_GTK3_VER/adw-gtk3$ADW_GTK3_VER.tar.xz" \
        "$ADW_GTK3_SHA" "$tmp/adw.tar.xz"; then
        tar --no-same-owner -xJf "$tmp/adw.tar.xz" -C /usr/share/themes
        # Debian 13 has GTK 4.18.6, which rejects adw-gtk3 v6.5's GTK 4.20 @media rules;
        # adw-gtk3 is only needed for GTK 3 (libadwaita/GTK 4 apps use ~/.config/gtk-4.0/gtk.css).
        rm -rf /usr/share/themes/adw-gtk3/gtk-4.0 /usr/share/themes/adw-gtk3-dark/gtk-4.0
    else
        die "adw-gtk3 $ADW_GTK3_VER: download failed or checksum mismatch"
    fi
    git clone --quiet "$REVERSAL_URL" "$tmp/reversal" &&
        git -C "$tmp/reversal" -c advice.detachedHead=false checkout --quiet "$REVERSAL_COMMIT" &&
        [[ $(git -C "$tmp/reversal" rev-parse HEAD) == "$REVERSAL_COMMIT" ]] ||
        die "Reversal icons: could not fetch commit $REVERSAL_COMMIT"
    # Every color with its dark twin: Theme Sync picks the variant nearest each theme's
    # accent (Reversal-blue-dark, Reversal-grey...) and builds its sage from Reversal-green.
    (cd "$tmp/reversal" && bash ./install.sh -d /usr/share/icons -t all >/dev/null) || die "Reversal icons did not install"
    # Only its blue, with -light and -dark: its other colors differ in their folders alone,
    # and Theme Sync draws those in each theme's own color.
    if fetch_pinned "https://github.com/vinceliuice/WhiteSur-icon-theme/archive/refs/tags/$WHITESUR_VER.tar.gz" \
        "$WHITESUR_SHA" "$tmp/whitesur.tar.gz"; then
        mkdir "$tmp/whitesur" && tar --no-same-owner -xzf "$tmp/whitesur.tar.gz" -C "$tmp/whitesur" --strip-components=1
        (cd "$tmp/whitesur" && bash ./install.sh -d /usr/share/icons >/dev/null) || die "WhiteSur icons did not install"
    else
        die "WhiteSur icons $WHITESUR_VER: download failed or checksum mismatch"
    fi
    rm -rf "$tmp"
    local d missing=()
    for d in /usr/share/icons/Reversal*/; do gtk-update-icon-cache -q -f "$d" 2>/dev/null || true; done
    [[ -d /usr/share/themes/adw-gtk3-dark ]] || missing+=(adw-gtk3-dark)
    for d in Reversal Reversal-dark Adwaita Yaru Yaru-dark WhiteSur WhiteSur-light WhiteSur-dark; do
        [[ -f /usr/share/icons/$d/index.theme ]] || missing+=("$d")
    done
    for d in black blue brown cyan green grey lightblue orange pink purple red; do
        [[ -f /usr/share/icons/Reversal-$d/index.theme && -f /usr/share/icons/Reversal-$d-dark/index.theme ]] ||
            missing+=("Reversal-$d")
    done
    for d in blue magenta olive prussiangreen purple red sage wartybrown yellow; do
        [[ -f /usr/share/icons/Yaru-$d/index.theme ]] || missing+=("Yaru-$d")
    done
    ((${#missing[@]} == 0)) || die "Theme Sync's icon sets are incomplete: ${missing[*]}"
    # The engine itself, as its Makefile installs it, on for every user.
    make -s -C "$HERE/plugins/org.kaizian.theme-sync" install PREFIX=/usr >/dev/null
    systemctl --global enable kaizian-theme-sync.service >/dev/null 2>&1 || warn "kaizian-theme-sync.service not enabled"
    command -v kaizian-theme-sync >/dev/null || die "kaizian-theme-sync did not install"
}

# What a plugin's folder holds that it does not run, left out of the image (top level of each
# plugin): its documentation and pictures nothing shows, development files, and sources the
# image gets built (LocalSend's controller is the kaizian-localsend-controller package; Theme
# Sync's Makefile and packaging/ install it from the tree, before the copy). LICENSE stays.
PLUGIN_NOT_RUN=(README.md CHANGELOG.md WHATSNEW.md AGENTS.md CLAUDE.md SPEC.md preview.png docs
    reference screenshots .github .gitignore .gitattributes .editorconfig .shellcheckrc mise.toml
    scripts controller search Makefile packaging VERSION)

# defaults_plugins: Kaizian's plugins, for every account, in $KAIZIAN/plugins (the shell's
# system plugin folder; kaizian-plugins installs the same folder). A plugin a user has in
# ~/.config/kaizian/plugins loads from there instead.
defaults_plugins() {
    local p d f
    install -d -m 0755 "$KAIZIAN/plugins"
    for p in "$HERE"/plugins/*/; do
        d=$KAIZIAN/plugins/$(basename "$p")
        rm -rf "${d:?}"
        cp -R --no-preserve=ownership "$p" "$d"
        for f in "${PLUGIN_NOT_RUN[@]}"; do rm -rf "${d:?}/$f"; done
    done
    chmod -R u+rwX,go+rX,go-w "$KAIZIAN/plugins"
    [[ -f $KAIZIAN/plugins/org.kaizian.dock/manifest.json ]] || die "Kaizian's plugins did not install into $KAIZIAN/plugins"
}

defaults_dictation() {
    log "Dictation: Voxtype and Parakeet Ultra, installed but off..."
    KZ_PKG_DIR=$HERE/pkg bash "$VOXTYPE_PKG" install || die "Voxtype or its model did not install"
    KZ_PKG_DIR=$HERE/pkg bash "$VOXTYPE_PKG" present || die "Voxtype is not complete after installing"
    # Off until someone picks it (Welcome, Settings > Defaults, or the menu): no service runs
    # and no dictation keys are bound. kaizian-default-dictation voxtype turns it on.
    systemctl --global disable voxtype.service >/dev/null 2>&1 || true
}

# defaults_dictation_home <home>: Voxtype set up on Parakeet Ultra, ready for the moment it is
# picked, but not the dictation backend: no defaults/dictation file means dictation is off.
defaults_dictation_home() {
    local h=$1 model
    model=$(KZ_PKG_DIR=$HERE/pkg bash "$VOXTYPE_PKG" model)
    install -d "$h/.config/voxtype"
    [[ -f $h/.config/voxtype/config.toml ]] || install -m 0644 "$KAIZIAN/default/voxtype/config.toml" "$h/.config/voxtype/config.toml"
    XDG_CONFIG_HOME=$h/.config voxtype config select-model parakeet "$model" >/dev/null ||
        die "Voxtype would not select Parakeet Ultra"
    XDG_CONFIG_HOME=$h/.config voxtype config set parakeet.on_demand_loading true >/dev/null ||
        die "Voxtype would not enable on-demand loading for parakeet"
    XDG_CONFIG_HOME=$h/.config voxtype config set whisper.on_demand_loading true >/dev/null || true
}

# kaizian-runner: the user's copy of the launcher plugin if they have one, else Kaizian's.
defaults_runner() {
    cat > /usr/bin/kaizian-runner <<'SH'
#!/bin/sh
# kaizian:summary=Open Kaizian's launcher
# kaizian-runner: Kaizian's launcher.
if [ -z "${KAIZIAN_PATH:-}" ]; then
    [ -r /etc/kaizian.conf ] && . /etc/kaizian.conf 2>/dev/null
    export KAIZIAN_PATH="${KAIZIAN_PATH:-/usr/share/kaizian}"
fi
user="${XDG_CONFIG_HOME:-$HOME/.config}/kaizian/plugins/org.kaizian.runner/bin/kaizian-runner"
[ -x "$user" ] && exec "$user" "$@"
exec "$KAIZIAN_PATH/plugins/org.kaizian.runner/bin/kaizian-runner" "$@"
SH
    chmod 0755 /usr/bin/kaizian-runner
    rm -f /usr/local/bin/kaizian-runner   # where a machine installed before had it
}

defaults_system() {
    defaults_themes
    defaults_theme_sync_deps
    defaults_dictation
    defaults_plugins

    defaults_runner

    # umask 022 for everyone, as on Arch: Debian's usergroups rule gives people 002, and
    # Theme Sync (rightly) refuses state folders others can write. Accounts still get
    # their own group (the installer passes useradd -U). On Debian 13 pam_umask.so ignores
    # USERGROUPS_ENAB and login.defs ships without a UMASK line, so both login.defs and
    # pam_umask.so (nousergroups umask=022) must be set.
    sed -i -E 's/^USERGROUPS_ENAB[[:space:]]+yes/USERGROUPS_ENAB no/; s/^UMASK[[:space:]]+[0-9]+/UMASK\t\t022/' /etc/login.defs
    grep -qE '^UMASK[[:space:]]+022$' /etc/login.defs || printf '\nUMASK\t\t022\n' >> /etc/login.defs
    grep -qE '^USERGROUPS_ENAB[[:space:]]+no' /etc/login.defs || die "login.defs: USERGROUPS_ENAB not turned off"
    grep -qE '^UMASK[[:space:]]+022$' /etc/login.defs || die "login.defs: UMASK 022 not set"
    local pamf
    for pamf in /etc/pam.d/common-session /etc/pam.d/common-session-noninteractive; do
        [[ -f $pamf ]] || continue
        sed -i -E 's/(pam_umask\.so).*$/\1 nousergroups umask=022/' "$pamf"
        grep -q 'pam_umask\.so nousergroups umask=022' "$pamf" || die "$pamf: pam_umask not updated"
    done

    # GTK apps: Adwaita Sans 12 (Debian's default family, a size up) at 108% text scale,
    # Noto Mono as the monospace font, and Kaizian's cursor (Capitaine, 36 px).
    printf '# Kaizian defaults\n[org.gnome.desktop.interface]\nfont-name=%s\nmonospace-font-name=%s\ntext-scaling-factor=1.0833\ncursor-theme=%s\ncursor-size=36\n' \
        "'Adwaita Sans 12'" "'$DEFAULT_MONO_FONT 11'" "'capitaine-cursors'" > /usr/share/glib-2.0/schemas/90_kaizian.gschema.override
    [[ -f /usr/share/icons/capitaine-cursors/index.theme ]] || warn "Capitaine cursors are not installed (extras): the cursor falls back to Adwaita"
    glib-compile-schemas /usr/share/glib-2.0/schemas

    defaults_apps

    log "New accounts: plugins, bar layout, spacing, font sizes, keybindings..."
    defaults_home /etc/skel
    defaults_brave_extensions /etc/skel/.config/BraveSoftware/Brave-Origin
}

# defaults_brave_extensions <profile>: Dark Reader installed into a Brave Origin profile
# ahead of time. Dark Reader opens its help page whenever it is installed (no setting
# stops it), so with the policy alone that page met every new user the first time Brave
# opened. Brave runs once, headless, in the profile, installs Dark Reader from the policy
# and is closed; new accounts copy the profile with Dark Reader in place.
defaults_brave_extensions() {
    local p=$1 ext=eimadpbcbfnmbkopoojfekhnkhdbieeh pid tmp
    compgen -G "$p/Default/Extensions/$ext/*/manifest.json" >/dev/null && return 0
    tmp=$(mktemp -d)
    HOME=$tmp timeout 240 "$DEFAULT_BROWSER" --headless=new --no-sandbox --disable-gpu \
        --user-data-dir="$p" about:blank >/dev/null 2>&1 &
    pid=$!
    for _ in {1..180}; do
        compgen -G "$p/Default/Extensions/$ext/*/manifest.json" >/dev/null && break
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
    done
    # Time for Dark Reader to start (its help tab opens here, unseen) and for the
    # preferences to be written; SIGTERM lets Brave save them.
    sleep 10
    # The image build stops on any failing command, and a Brave stopped this way exits 143.
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    # Closed by a signal, Brave records a crash and offers to restore the session on
    # first use: record a normal exit.
    python3 - "$p/Default/Preferences" <<'PY' || warn "Brave Origin's profile could not be marked as closed normally"
import json, sys
path = sys.argv[1]
d = json.load(open(path))
profile = d.setdefault("profile", {})
profile["exit_type"] = "Normal"
profile["exited_cleanly"] = True
json.dump(d, open(path, "w"), separators=(",", ":"))
PY
    rm -rf "$tmp" "$p"/Default/{Cache,"Code Cache",GPUCache,"Service Worker"} "$p"/{GrShaderCache,GraphiteDawnCache,ShaderCache,component_crx_cache,extensions_crx_cache} \
        "$p"/Singleton* "$p/Crash Reports"
    compgen -G "$p/Default/Extensions/$ext/*/manifest.json" >/dev/null ||
        warn "Dark Reader was not installed ahead of time: its help page opens on first use of Brave"
}

# defaults_apps: the default browser and shell, installed in the image (the terminal,
# Ghostty, comes with the extras).
# defaults_image: what the image adds beside Kaizian's packages, from vendors: Yaru's icons,
# Brave Origin, dictation (Voxtype, off), and Brave's first run in the new-account profile.
# The steps that build Kaizian's packages leave these out (debs/harvest.sh).
defaults_image() {
    defaults_yaru
    defaults_browser
    defaults_dictation
    defaults_dictation_home /etc/skel
    defaults_brave_extensions /etc/skel/.config/BraveSoftware/Brave-Origin
}

# defaults_browser: Brave Origin from Brave's repository (its source and key are kaizian-desktop's).
defaults_browser() {
    install_core brave-origin >/dev/null || die "Brave Origin did not install"
}

defaults_apps() {
    log "Default apps: Brave Origin, fish..."
    install_core fish >/dev/null || die "fish did not install"
    # Brave's repository through the package layer, as "kaizian install browser" adds it.
    KZ_PKG_DIR=/usr/share/kaizian/pkg bash -c 'source /usr/share/kaizian/pkg/lib.sh && kz_repo_ensure brave' ||
        die "Brave's apt repository was not added"
    defaults_browser
    install -d -m 0755 -o root -g root /etc/brave/policies/managed /etc/brave/policies/recommended
    cat > /etc/brave/policies/managed/kaizian-extensions.json <<'JSON'
{
  "ExtensionSettings": {
    "eimadpbcbfnmbkopoojfekhnkhdbieeh": {
      "installation_mode": "normal_installed",
      "update_url": "https://clients2.google.com/service/update2/crx"
    }
  }
}
JSON
    chmod 0644 /etc/brave/policies/managed/kaizian-extensions.json
    cat > /etc/brave/policies/recommended/kaizian.json <<'JSON'
{
  "DefaultSearchProviderEnabled": true,
  "DefaultSearchProviderName": "DuckDuckGo",
  "DefaultSearchProviderKeyword": ":d",
  "DefaultSearchProviderSearchURL": "https://duckduckgo.com/?q={searchTerms}&t=brave",
  "DefaultSearchProviderSuggestURL": "https://ac.duckduckgo.com/ac/?q={searchTerms}&type=list"
}
JSON
    chmod 0644 /etc/brave/policies/recommended/kaizian.json
    command -v ghostty >/dev/null || warn "Ghostty is not installed (extras): there is no terminal until one is picked"
}

# defaults_home <home>: Kaizian's settings into a home (/etc/skel, or an existing account's in
# live tests). Run by root; the caller fixes ownership. The plugins themselves are in
# $KAIZIAN/plugins (defaults_plugins); a plain copy of one of them in the home (how Kaizian
# shipped them before) would hide the packaged one, so it goes. A symlink, a development
# checkout, stays.
defaults_home() {
    local h=$1 p
    install -d "$h/.config/kaizian/plugins" "$h/.config/hypr"
    for p in "$HERE"/plugins/*/; do
        p=$h/.config/kaizian/plugins/$(basename "$p")
        [[ -d $p && ! -L $p ]] && rm -rf "${p:?}"
    done
    defaults_shell_json "$h/.config/kaizian/shell.json"
    defaults_dictation_home "$h"
    install -m 0644 "$HERE/files/defaults/hypr/bindings.lua" "$h/.config/hypr/bindings.lua"
    install -m 0644 "$HERE/files/defaults/hypr/kaizian-runner.lua" "$h/.config/hypr/kaizian-runner.lua"
    install -m 0644 "$HERE/files/defaults/hypr/kaizian-look.lua" "$h/.config/hypr/kaizian-look.lua"
    install -m 0644 "$HERE/files/defaults/hypr/kaizian-titlebars.lua" "$h/.config/hypr/kaizian-titlebars.lua"
    local hl=$h/.config/hypr/hyprland.lua
    if ! grep -q 'require("hypr.kaizian-look")' "$hl"; then
        if grep -q 'require("hypr.looknfeel")' "$hl"; then
            python3 - "$hl" <<'PY_HYPR_LOOK'
import sys
p = sys.argv[1]
txt = open(p, encoding="utf-8").read()
target = 'require("hypr.looknfeel")'
block = '-- Kaizian: window spacing, corners, blur and shadows.\nrequire("hypr.kaizian-look")\n\n'
open(p, "w", encoding="utf-8").write(txt.replace(target, block + target, 1))
PY_HYPR_LOOK
        else
            printf '\n-- Kaizian: window spacing, corners, blur and shadows.\nrequire("hypr.kaizian-look")\n' >> "$hl"
        fi
    fi
    grep -q 'require("hypr.kaizian-titlebars")' "$hl" ||
        printf '\n-- Kaizian: title bars, when kaizian-hyprbars is installed.\nrequire("hypr.kaizian-titlebars")\n' >> "$hl"
    grep -q 'require("hypr.kaizian-runner")' "$hl" ||
        printf '\n-- Kaizian: keys of your own for the runner.\nrequire("hypr.kaizian-runner")\n' >> "$hl"
    # Terminals at size 10 (upstream's default is 9).
    [[ -f $h/.config/foot/foot.ini ]] && sed -i -E 's/^(font=[^:,]*):size=[0-9.]+/\1:size=10/' "$h/.config/foot/foot.ini"
    [[ -f $h/.config/ghostty/config ]] && sed -i -E 's/^font-size = .*/font-size = 10/' "$h/.config/ghostty/config"
    [[ -f $h/.config/alacritty/alacritty.toml ]] && sed -i -E 's/^size = .*/size = 10/' "$h/.config/alacritty/alacritty.toml"
    if [[ -f $h/.config/kitty/kitty.conf ]] && ! grep -q '^font_size 10' "$h/.config/kitty/kitty.conf"; then
        printf '\n# Kaizian default\nfont_size 10.0\n' >> "$h/.config/kitty/kitty.conf"
    fi
    # Kaizian's monospace font, set the way Settings and `kaizian font set` set it (fontconfig
    # and every terminal's config), headless: there is no session to restart.
    env -u XDG_CONFIG_HOME HOME="$h" KAIZIAN_PATH="$KAIZIAN" KAIZIAN_FONT_HEADLESS=1 PATH="$KAIZIAN/bin:$PATH" \
        bash "$KAIZIAN/bin/kaizian-font-set" "$DEFAULT_MONO_FONT" >/dev/null || warn "default font $DEFAULT_MONO_FONT not set"
    grep -qF "<string>$DEFAULT_MONO_FONT</string>" "$h/.config/fontconfig/fonts.conf" 2>/dev/null ||
        warn "fontconfig in $h does not name $DEFAULT_MONO_FONT"
    defaults_apps_home "$h"
    defaults_ai_off_home "$h"
    # Workspaces' bar spaces (kaizian.msn-ctrl): pills, dynamic (the plugin's own fallback too, WindowModel.js).
    if [[ ! -f $h/.local/state/kaizian/workspaces-settings.json ]]; then
        install -d -m 0755 "$h/.local/state/kaizian"
        printf '%s\n' '{"barStyle":"pills","showBarSpaces":true,"barSpacesMode":"dynamic"}' \
            > "$h/.local/state/kaizian/workspaces-settings.json"
        chmod 0644 "$h/.local/state/kaizian/workspaces-settings.json"
    fi
    # Default System Layout preset state (Kaizian: top bar, dock off).
    if [[ ! -f $h/.local/state/kaizian/layout.json ]]; then
        install -d -m 0755 "$h/.local/state/kaizian"
        cat > "$h/.local/state/kaizian/layout.json" <<'JSON'
{
  "preset": "kaizian",
  "dock": {
    "enabled": false,
    "position": "bottom",
    "mode": "floating",
    "visibility": "intellihide",
    "iconSize": 44,
    "showLauncher": true,
    "pinned": [
      "org.gnome.Nautilus",
      "kaizian-browser",
      "kaizian-terminal",
      "kaizian-agent",
      "kaizian-calc",
      "kaizian-write"
    ]
  },
  "taskbar": {
    "showLabels": false,
    "iconSize": 22
  }
}
JSON
        chmod 0644 "$h/.local/state/kaizian/layout.json"
    fi
    # Theme Sync is part of Kaizian and has no setup step: these seeds and the
    # globally enabled kaizian-theme-sync.service are all it needs. It starts with every
    # active framework, Icons (Reversal) and the restart confirmation on (qtKde
    # stays off: Kaizian themes Qt); its first sync writes everything.
    if [[ ! -f $h/.local/state/kaizian/theme-sync/settings.json ]]; then
        install -d -m 0700 "$h/.local/state/kaizian/theme-sync"
        cat > "$h/.local/state/kaizian/theme-sync/settings.json" <<'THEME_SYNC_SETTINGS'
{
  "frameworks": {
    "gtk": true,
    "darkReader": true,
    "pear": true,
    "qtKde": false,
    "flatpak": true,
    "browsers": true,
    "thunderbird": true,
    "vesktop": true,
    "icons": true
  },
  "restartMode": "confirm"
}
THEME_SYNC_SETTINGS
        chmod 0644 "$h/.local/state/kaizian/theme-sync/settings.json"
    fi
    if [[ ! -f $h/.local/state/kaizian/theme-sync/icons/settings.json ]]; then
        install -d -m 0700 "$h/.local/state/kaizian/theme-sync/icons"
        cat > "$h/.local/state/kaizian/theme-sync/icons/settings.json" <<'ICON_SETTINGS'
{
  "icon_set": "reversal",
  "covers": true,
  "folder_mode": "accent"
}
ICON_SETTINGS
        chmod 0644 "$h/.local/state/kaizian/theme-sync/icons/settings.json"
    fi
    # The cursor for apps that read the XCursor default theme rather than the session's.
    install -d "$h/.local/share/icons/default"
    printf '[Icon Theme]\nInherits=capitaine-cursors\n' > "$h/.local/share/icons/default/index.theme"
    return 0
}

# defaults_shell_json <shell.json>: Kaizian's bar, plugins and look from the shipped shell.json
# (base/config/kaizian/shell.json, which Reset Shell and `kaizian bar defaults` read too):
# The bar with Kaizian's layout, kaizian-runner, the dock, Theme Sync, the lock screen on
# Poster, Effects > Gradient. A new account's file is the shipped one already; an existing
# account's (live tests) gets them merged in, and everything else in it is kept.
defaults_shell_json() {
    python3 - "$1" "$KAIZIAN/config/kaizian/shell.json" <<'PY'
import json, os, sys
path, shipped = sys.argv[1], sys.argv[2]
d = json.load(open(path)) if os.path.exists(path) else {"version": 1}
s = json.load(open(shipped))
d.setdefault("bar", {}).update(s["bar"])
d.pop("dock", None)
# Effects > Gradient: seeded only where unset, so a choice already made stands.
appearance = d.setdefault("appearance", {})
for k, v in s.get("appearance", {}).items():
    appearance.setdefault(k, v)
plugins = d.setdefault("plugins", [])
# Settings was a bar plugin before it was the kaizian-settings app.
plugins[:] = [p for p in plugins if p.get("id") != "org.kaizian.settings"]
for p in s.get("plugins", []):
    if not any(q.get("id") == p["id"] for q in plugins):
        plugins.append(p)
for key in ("disabledPlugins", "cloneSourceRestores"):
    add = [x for x in s.get(key, []) if x not in d.get(key, [])]
    if add:
        d.setdefault(key, []).extend(add)
json.dump(d, open(path, "w"), indent=2, ensure_ascii=False)
open(path, "a").write("\n")
PY
}

# defaults_ai_off_home <home>: No AI until the user chooses an agent (Welcome, Settings),
# as `kaizian ai off` leaves it: the marker holding the Agents widget's place on the bar (so
# choosing an agent puts it back there), the AI keybindings off, and the widget off the bar.
# First run runs `kaizian ai off` again for the AI launchers made after this.
defaults_ai_off_home() {
    local h=$1 t=$1/.local/state/kaizian/toggles
    [[ -f $t/ai-off ]] && return 0
    install -d -m 0755 "$t/hypr"
    install -m 0644 "$HERE/files/defaults/ai-off.lua" "$t/hypr/ai-off.lua"
    python3 - "$h/.config/kaizian/shell.json" "$t/ai-off" <<'PY'
import json, sys
path, marker = sys.argv[1], sys.argv[2]
d = json.load(open(path))
place = {}
for section, widgets in (d.get("bar", {}).get("layout") or {}).items():
    if not isinstance(widgets, list):
        continue
    for i, w in enumerate(widgets):
        if not place and isinstance(w, dict) and w.get("id") == "kaizian.agents":
            place = {"section": section, "index": i}
    widgets[:] = [w for w in widgets if not (isinstance(w, dict) and w.get("id") == "kaizian.agents")]
open(marker, "w").write(json.dumps(place, separators=(",", ":")) + "\n")
json.dump(d, open(path, "w"), indent=2)
open(path, "a").write("\n")
PY
    chmod 0644 "$t/ai-off"
}

# defaults_apps_home <home>: Brave Origin as the default browser, set up as the desktop's
# browser installer sets it up (switches file, its browser helpers, system title bar);
# Ghostty as the terminal; fish with Kaizian's setup.
defaults_apps_home() {
    local h=$1
    install -m 0644 "$KAIZIAN/config/chromium-flags.conf" "$h/.config/$DEFAULT_BROWSER-flags.conf"
    env -u XDG_CONFIG_HOME HOME="$h" KAIZIAN_PATH="$KAIZIAN" PATH="$KAIZIAN/bin:$PATH" \
        bash -c 'kaizian-install-chromium-copy-url && kaizian-install-chromium-ytdlp' >/dev/null ||
        warn "the browser helpers were not registered for Brave Origin"
    install -d "$h/.config/BraveSoftware/Brave-Origin/Default"
    # browser.first_run_finished and origin.free_tier_accepted: the first-run page is done, and
    # origin.free_tier_accepted is what "Proceed with Origin for free on Linux" records on
    # Brave Origin's first screen: Origin is free on Linux, so that screen is skipped.
    if [[ ! -f $h/.config/BraveSoftware/Brave-Origin/"Local State" ]]; then
        cat > "$h/.config/BraveSoftware/Brave-Origin/Local State" <<'JSON'
{
  "browser": {
    "first_run_finished": true
  },
  "brave": {
    "origin": {
      "free_tier_accepted": true
    },
    "tabs": {
      "compact_horizontal_tabs": true
    }
  }
}
JSON
        chmod 0644 "$h/.config/BraveSoftware/Brave-Origin/Local State"
    fi
    # The marks a first run leaves (with browser.first_run_finished above), so Brave opens on
    # a new tab rather than its "Welcome to Brave" first-run page.
    touch "$h/.config/BraveSoftware/Brave-Origin/First Run"
    if [[ ! -f $h/.config/BraveSoftware/Brave-Origin/Default/Preferences ]]; then
        cat > "$h/.config/BraveSoftware/Brave-Origin/Default/Preferences" <<'JSON'
{
  "browser": {
    "custom_chrome_frame": false
  },
  "default_search_provider": {
    "guid": "485bf7d3-0215-45af-87dc-538868000501"
  },
  "brave": {
    "default_private_search_provider_guid": "485bf7d3-0215-45af-87dc-538868000501",
    "has_seen_brave_welcome_page": true
  },
  "extensions": {
    "settings": {
      "eimadpbcbfnmbkopoojfekhnkhdbieeh": {
        "incognito": true
      }
    }
  }
}
JSON
        chmod 0644 "$h/.config/BraveSoftware/Brave-Origin/Default/Preferences"
    fi
    # What `xdg-settings set default-web-browser` writes.
    python3 "$HERE/lib/mimeapps-set.py" "$h/.config/mimeapps.list" "$DEFAULT_BROWSER.desktop" \
        text/html x-scheme-handler/http x-scheme-handler/https x-scheme-handler/about x-scheme-handler/unknown
    printf '%s\n' "$DEFAULT_TERMINAL" > "$h/.config/xdg-terminals.list"
    install -d "$h/.config/fish/conf.d"
    printf '# Kaizian'"'"'s environment, prompt, tools and aliases for fish.\nsource /usr/share/kaizian/profile/kaizian.fish\n' \
        > "$h/.config/fish/conf.d/kaizian.fish"
}
