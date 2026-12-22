---
name: kaizian-convert-plugin
description: >
  Convert an Omarchy shell plugin so it works on Kaizian (Hyprland on Debian 13, with a shell that began as Omarchy 4.6's): scan it for what Kaizian's versions and Debian don't have (Qt 6.8, Quickshell 0.3.0, Hyprland 0.55, bash 5.2, apt instead of pacman, Debian paths and PAM, Omarchy commands and apps not on Kaizian), fix each in a working copy, check it renders, and install it. Use when asked to install, port, convert, adapt or fix an Omarchy plugin on Kaizian, when a plugin from the Omarchy marketplace or a git URL fails here, or before adding a third-party plugin to Kaizian itself. Triggers: convert plugin, port plugin, Omarchy plugin on Kaizian, plugin doesn't work, plugin from GitHub, marketplace plugin, "is not a type", Function not found, pacman in a plugin.
---

# Converting an Omarchy Plugin for Kaizian

Kaizian runs Omarchy's shell, so most Omarchy plugins load as they are. The ones that
don't were written against Arch: newer Qt, Quickshell and Hyprland than Debian 13 has,
pacman, Arch's paths, and Omarchy commands or apps Kaizian doesn't have. This skill finds
those and fixes them in a copy, without touching the running bar until the copy is ready.

Read [`../kaizian/kaizian.md`](../kaizian/kaizian.md) first: the versions, what isn't
ported, and Kaizian's own pieces. Making a plugin from scratch is the kaizian-make-plugin
skill; this one is for a plugin someone else wrote.

## 1. Work on a copy

Never edit or clone straight into `~/.config/kaizian/plugins/`: the shell reloads a plugin
on every file change, so a half-converted plugin is live, and a plugin with an
`IpcHandler` can be left answering "Function not found" until the shell restarts.

```bash
mkdir -p ~/Work/plugin-ports
git clone --depth 1 <git-url> ~/Work/plugin-ports/<id>     # or: cp -a <folder> ~/Work/plugin-ports/<id>
```

Read `manifest.json`: the `id`, `kinds` (bar-widget, panel, service), `entryPoints`, and
`kaizian.clonedFrom` if it replaces a built-in. Read the README for what it installs or
runs (scripts in `bin/`, `extras/`, systemd units, PAM files). A plugin is unsandboxed code
in the shell: before running any of its scripts, read them, and tell the user about
anything that downloads, runs as root, or sends data anywhere.

## 2. Scan it

```bash
sudo apt install qt6-declarative-dev-tools     # once: Qt 6.8's own qmlformat, for the parse check
bash ~/.agents/skills/kaizian-convert-plugin/scan.sh ~/Work/plugin-ports/<id>
```

(`scan.sh` sits beside this file; use whichever skills directory you were loaded from.)
It prints `[CATEGORY] file:line: text` for each place to look, then a count per category.
A finding is a place to read, not proof: a `pacman` in a comment, or in a fallback branch
after the Debian one, needs no change. Then go through the categories below.

## 3. Fix, by category

### Qt 6.8 (`QT68`, `PARSE`)

Kaizian has Qt 6.8.2. QML that uses something newer fails as the plugin loads, with
"X is not a type" or a syntax error, and the whole file is unavailable.

| Found | Fix |
|-------|-----|
| `RectangularShadow` (QtQuick.Effects, Qt 6.9) | Create it at runtime with `Qt.createQmlObject` inside `try`, and fall back to Qt5Compat's `RectangularGlow` (`import Qt5Compat.GraphicalEffects`), or a `MultiEffect` shadow |
| `DelegateChooser` / `DelegateChoice` imported from `QtQml.Models` | Add `import Qt.labs.qmlmodels` (where they live in 6.8) |
| A variable named `native` | Rename it: Qt 6.8's parser reserves the word |
| `SearchField`, `delegateModelAccess`, `Qt.labs.synchronizer` | Qt 6.9/6.10 only: replace with a `TextField`, plain model roles, or explicit bindings |
| `[PARSE]` | qmlformat 6.8 can't read the file: the line it names is newer syntax |

For anything else: the Qt docs give each type and property a "since Qt 6.x" line.
Anything after 6.8 needs a replacement or a runtime fallback.

### Quickshell 0.3.0

Not scannable by name. Load it (step 4) and read the errors: a Quickshell type or property
newer than 0.3.0 shows as "is not a type" or "Cannot assign to non-existent property".
Kaizian's shell is Omarchy 4.6's, so plugin APIs Omarchy added after 4.6 (a `qs.Ui`
component, a `qs.Commons` helper) are missing too: compare against
`$KAIZIAN_PATH/shell/Ui` and `$KAIZIAN_PATH/shell/Commons`, and copy the component
into the plugin with its license if it is small.

### Hyprland 0.55 (`HYPR`)

| Found | Fix |
|-------|-----|
| `hyprctl keyword ...` | `hyprctl eval 'hl.config({ section = { key = value } })'` |
| `hyprctl dispatch <name> <args>` (legacy form) | `hyprctl dispatch 'hl.dsp.<dispatcher>({...})'`; keep the legacy form only as a fallback after `\|\|` |
| `hl.dsp.workspace.change_id`, `workspace.special_active` event | Not in 0.55: guard with `if hl.dsp.workspace.change_id then ... end`, skip the event |
| `monitor.reserved` | Not in 0.55: `monitor.reserved or { top = 0, bottom = 0, left = 0, right = 0 }` |
| `hl.monitor({...})` | Give the whole rule (mode, position, scale, transform): a partial table resets the rest, and the mode falls to 1280x720 |
| `hl.is_key_down(...)` (watching a held key, such as Alt in an Alt-Tab) | Not in 0.55: a release bind on the key with `{ release = true, ignore_mods = true, transparent = true }`; guard any polling with `type(hl.is_key_down) == "function"` (see *Keybindings in Lua* in `../kaizian/kaizian.md`) |
| A bare key (`"ESCAPE"`, `"LEFT"`) bound in a submap entered with a modifier held | Never matches with the modifier down: add `ignore_mods = true` |
| `window = "stableid:..."` | Not a 0.55 selector ("window not found"): `window = "address:0x..."` |
| `disable_when_only` and other newer options | Check with `hyprctl getoption <section:option>`: "no such option" means leave it out |

### bash 5.2 (`BASH53`)

`${ cmd; }` and `${| cmd; }` are bash 5.3: use `$(cmd)`. `GLOBSORT`, `source -p` and
`BASH_TRAPSIG` don't exist in 5.2.

### Packages and boot (`ARCH`)

| Arch | Kaizian |
|------|---------|
| `pacman -S <pkgs>`, `yay -S`, `paru -S` | `kaizian-pkg-add <pkgs>`: Kaizian's catalog names (Arch names still work, translated), or says Kaizian doesn't have one |
| `pacman -Q <pkg>`, `pacman -Qi` | `kaizian-pkg-present <pkg>` (catalog or Arch name), or `dpkg-query -W -f='${Status}' <deb>` |
| a user-facing "sudo pacman -S x" hint | `sudo apt install <debian name>`, or `kaizian pkg add <name>` |
| `makepkg`, a PKGBUILD | No AUR on Kaizian: build from the release (see kaizian-make-app), or find a Debian package |
| `mkinitcpio -P`, `limine-mkinitcpio`, `limine-update` | `sudo update-initramfs -u -k all` (Kaizian's hook copies it to the ESP and refreshes Limine) |
| `plymouth-set-default-theme -R x` | `plymouth-set-default-theme x` then `sudo update-initramfs -u -k all` |
| `checkupdates`, `expac`, `paccache`, `pactree` | `apt list --upgradable`, `dpkg-query -W`, nothing, `apt-cache depends` |

Debian names differ: look an Arch name up in `/usr/share/kaizian/pkg/upstream-names.list`
(and the catalog beside it, `kaizian-catalog.list`), else `apt search` (`qt6-multimedia` is `qml6-module-qtmultimedia` for QML,
`qt6-imageformats` is `qt6-image-formats-plugins`, `pam-u2f` is `libpam-u2f`).

### Debian paths and PAM (`DEBIAN`)

| Arch | Debian |
|------|--------|
| `/usr/lib/security/pam_*.so` | `/usr/lib/x86_64-linux-gnu/security/pam_*.so`: search the multiarch directories first, keep Arch's as the last fallback |
| `/usr/lib/qt6/qml`, `/usr/lib/qt6/plugins` | `/usr/lib/x86_64-linux-gnu/qt6/qml`, `.../qt6/plugins` (`/usr/lib/qt6/bin` is the same on both) |
| `include system-local-login`, `system-auth`, `system-login` in a PAM file | `include common-auth` / `common-account` / `common-session` |
| `/usr/bin/python` | `python3` |
| `fd`, `bat` | Debian names them `fdfind`, `batcat`; Kaizian links `fd` and `bat` in `/usr/local/bin` |

### Omarchy commands and apps (`UNPORTED`, `APPS`)

`UNPORTED` is an `omarchy-*` command that still calls Arch tools on the system in use
(current Kaizian has none, so a hit means an older install). Replace it with the Debian
equivalent, or drop the feature on Kaizian and say so in the plugin's UI. An `omarchy-*`
command the system doesn't have at all shows up when the converted plugin runs. `APPS` is an Omarchy app Kaizian doesn't have:
Folio is not shipped on Kaizian (`kaizian-launch-files` opens the user's chosen file manager), and the other unshipped Omarchy apps (Omaview,
Omacut, Hype, Monologue, Signed, Fantasi, Flowtunes, Gliff, Owe, cliamp, `playwright-cli`) are not shipped on Kaizian and need a fallback or a
clear message.

### Kaizian's own way (`KAIZIAN`)

- A lock screen (`"clonedFrom": "kaizian.lock"` or `omarchy.lock`): Kaizian's lock screen is
  Lockscreen Settings (`org.kaizian.lockscreen`), and only plugins Kaizian's packages install are
  trusted with authentication, so a converted lock screen can't take its place: say so.
- `kaizian-shell settings ...`: on Kaizian, Settings is an application. Open a page with
  `kaizian-settings <page>`.
- A widget meant for the tray's chevron drawer: Kaizian has none (Pocket is the bar's
  drawer). Put the widget in Pocket's `members` instead.
- The bar is `kaizian.bar`: `kaizian bar put <id> --section right` places a widget as usual.

## 4. Check it renders

```bash
kaizian plugin validate ~/Work/plugin-ports/<id>
kaizian agent look plugin ~/Work/plugin-ports/<id>            # bar widgets: renders it on Kaizian's Qt, lists QML errors
```

Open the image it prints. Fix every QML error it lists and run it again until there are
none. Panels and services don't render this way: their errors show once installed (step 5).

## 5. Install

```bash
cp -a ~/Work/plugin-ports/<id> ~/.config/kaizian/plugins/<id>
kaizian plugin enable <id>
kaizian restart shell                     # always, for a plugin with an IpcHandler or a service
journalctl -b --since "-2min" | grep -F "plugins/<id>/"     # what it logged as it loaded
kaizian bar put <id> --section right      # a bar widget
```

Then exercise what it does: open its panel, run its IPC calls, trigger its hotkey. A
plugin installed from git with `kaizian plugin add <url>` gets the upstream code, not the
converted copy: install the copy, or push the conversion to a fork and add that.

## 6. Say what changed

Tell the user what you changed and why, what doesn't work on Kaizian (and what it shows
instead), and what you didn't change. Keep the plugin's id and its author's license and
attribution. If the plugin's author might take the fixes (a multiarch PAM lookup, a guard
for an older Hyprland), offer a pull request against the original repository with only
the changes that are harmless on Arch.

## Adding it to Kaizian itself

For a plugin that ships in the Kaizian image (the Kaizian repository, not a user's
machine): put the converted copy in `plugins/<id>/`, add the author, license and source to
`NOTICE`, enable it in `chroot/defaults.sh`, and rename user-visible "Omarchy" to
"Kaizian" in its text while keeping identifiers (`kaizian-shell`, `~/.config/kaizian`,
`kaizian.*` ids) as they are.
