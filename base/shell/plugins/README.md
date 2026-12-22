# First-party plugins

These plugins ship with Kaizian and are discovered by the shell at startup.
They use the same `manifest.json` contract as third-party plugins; the
only difference is that the shell flags them with `__isFirstParty: true`.
First-party non-bar plugins are enabled unless listed in `disabledPlugins[]`;
`kaizian.bar` is the default bar option and becomes inactive only while another
`kind: "bar"` plugin is selected. Services and keep-loaded panels are mounted
at startup; other panels, overlays, and menus are loaded on demand.

User-installed plugins live alongside these conceptually but on disk under
`~/.config/kaizian/plugins/<plugin-id>/` rather than in this directory.

| Plugin        | id                        | kinds                   | entry point                           |
|---------------|---------------------------|-------------------------|---------------------------------------|
| Bar           | `kaizian.bar`             | `bar`                   | `bar/Bar.qml`                         |
| Image picker  | `kaizian.image-picker`    | `overlay`               | `image-picker/ImagePicker.qml`        |
| Emojis        | `kaizian.emojis`          | `overlay`               | `emojis/Emojis.qml`                   |
| Clipboard mgr | `kaizian.clipboard`       | `overlay`               | `clipboard/Clipboard.qml`             |
| Reminders     | `kaizian.reminders`       | `overlay`               | `reminders/ReminderFlow.qml`          |
| Kaizian menu  | `kaizian.menu`            | `menu`, `bar-widget`    | `menu/Menu.qml`, `menu/BarWidget.qml` |
| Notifications | `kaizian.notifications`   | `service`               | `notifications/Service.qml`           |
| Audio         | `kaizian.audio`           | `bar-widget`            | `panels/audio/Panel.qml`              |
| Shure MV7+    | `kaizian.mv7plus`         | `bar-widget`            | `panels/mv7plus/Panel.qml`            |
| Bluetooth     | `kaizian.bluetooth`       | `bar-widget`            | `panels/bluetooth/Panel.qml`          |
| Clock         | `kaizian.clock`           | `bar-widget`            | `panels/clock/BarWidget.qml`          |
| Elsewhen      | `kaizian.elsewhen`        | `bar-widget`            | `panels/elsewhen/Panel.qml`           |
| Monitor       | `kaizian.monitor`         | `bar-widget`            | `panels/monitor/Panel.qml`            |
| Network       | `kaizian.network`         | `bar-widget`            | `panels/network/Panel.qml`            |
| Power         | `kaizian.power`           | `bar-widget`            | `panels/power/Panel.qml`              |
| Tailscale     | `kaizian.tailscale`       | `bar-widget`            | `panels/tailscale/Panel.qml`          |
| Agents        | `kaizian.agents`          | `bar-widget`            | `agents/Panel.qml`                    |
| Weather       | `kaizian.weather`         | `bar-widget`            | `panels/weather/BarWidget.qml`        |
| Camera        | `kaizian.camera`          | `bar-widget`            | `panels/camera/Panel.qml`             |
| Dropbox       | `kaizian.dropbox`         | `bar-widget`            | `panels/dropbox/Panel.qml`            |
| Wi-Fi QR      | `kaizian.wifiqr`          | `panel`                 | `panels/wifiqr/Panel.qml`             |
| Speed test    | `kaizian.speedtest`       | `panel`                 | `panels/speedtest/Panel.qml`          |
| Disk speed    | `kaizian.disk-speedtest`  | `panel`                 | `panels/disk-speedtest/Panel.qml`     |
| Background    | `kaizian.background`      | `service`               | `background/Background.qml`           |
| Dev gallery   | `kaizian.dev-gallery`     | `panel`                 | `dev-gallery/GalleryPanel.qml`        |
| Media         | `kaizian.media`           | `service`, `bar-widget` | `services/media/Service.qml`, `services/media/BarWidget.qml` |
| Battery       | `kaizian.battery`         | `service`               | `services/battery/Service.qml`        |
| Idle          | `kaizian.idle`            | `service`               | `services/idle/Service.qml`           |
| Night light   | `kaizian.nightlight`      | `service`               | `services/nightlight/Service.qml`     |
| Remote session | `kaizian.remote-session` | `service`               | `services/remote-session/Service.qml` |
| Lock screen   | `kaizian.lock`            | `service`               | `lock/Service.qml`                    |
| Fingerprint   | `kaizian.fingerprint`     | `panel`                 | `panels/fingerprint/Panel.qml`        |
| OSD           | `kaizian.osd`             | `panel`                 | `osd/Osd.qml`                         |
| Polkit agent  | `kaizian.polkit`          | `service`               | `polkit/PolkitAgent.qml`              |

First-party bar-only widgets also carry manifests next to their QML files,
e.g. `bar/widgets/WorkspaceLayout.manifest.json`. Rich popup widgets live in their
own plugin directories, each with its own `manifest.json`.

## Bar

The built-in status bar and default full-bar option. Layout lives in the
top-level `bar:` subtree of `~/.config/kaizian/shell.json` (with the shell
providing [`config/kaizian/shell.json`](../../config/kaizian/shell.json) when
the user has no file). See [`bar/README.md`](bar/README.md) for the widget catalogue
and customization schema.

## Image picker

Fullscreen image-grid selector overlay. Used by `kaizian-menu-images`
(wallpaper picker) and `kaizian-theme-switcher` (theme picker) and any
other caller that wants to present a directory of images with previews.

Two ways to drive it:

- Shell-level summon: `kaizian-shell shell summon kaizian.image-picker '<jsonPayload>'`.
  The payload can carry `imageDirs`, `imageRows`, `selectedImage`,
  `selectionFile`, `doneFile`, `showLabels`, `filterable`. Best for
  in-shell callers that already speak JSON.
- Direct IPC target: `kaizian-shell image-selector open <imageDirs> <imageRowsB64> <selectedImage> <selectionFile> <doneFile> <showLabels> <filterable>`.
  Positional args; `imageRowsB64` is base64-encoded so embedded newlines /
  tabs survive the bash argv handoff. This is what `kaizian-menu-images`
  uses. Colors come from the central shell theme singleton; there is no
  per-call override surface.

The selection round-trip remains file-based: callers create a private
temp directory (`mktemp -d`) for `selection_file` and `done_file`, pass
the paths, and poll `done_file` for existence. The plugin writes the chosen path into
`selection_file` and touches `done_file` when it's done. `cancel` IPC
clears it without writing a selection.

The plugin has `keepLoaded: true` so the layer-shell window survives
between summons within a single shell session.

The carousel renders only the slices that fit on the screen plus one prefetch slice per side, capped at 33 cards. It preserves overlapping delegates during navigation, decodes images asynchronously at card size, and loads the selected preview before its neighbors. Lazy thumbnail preparation runs below normal CPU and I/O priority in one shared worker pool per image list: one worker on single/dual-core machines and at most two on larger machines. Opening and navigating the picker does not wait for that queue to finish.

## Lock screen

Session-lock surface using Quickshell's native `WlSessionLock` and two
separate PAM services: `kaizian-lock-password` for password auth and,
only when fingerprints are enrolled, `kaizian-lock-fingerprint` for
fingerprint auth. It mirrors the previous lock screen field dimensions,
colors, blurred wallpaper, placeholder, and Hyprland-driven corners.
The plugin sets `keepLoaded: true` so a plugin hot-reload (for example
an installed bar widget changing on disk) does not destroy the lock
client while Hyprland still holds the session lock.

## Fingerprint

Full-screen fingerprint setup, summoned by `kaizian-setup-security-fingerprint`: a fingerprint on a darkened scrim whose ridges light up as the touches come in, over one status line. It opens and signs off on a scratchy transmission. The panel registers the next free finger by running `kaizian-setup-security-fingerprint-enroll` through `pkexec`, which installs the packages, enrolls, asks for a verifying touch and sets up PAM for sudo, polkit and the lock screen, printing one event per line; `EnrollmentModel.js` validates those lines. A failure one line can't explain closes the panel and opens the run's log (`~/.local/state/kaizian/fingerprint.log`) in a floating terminal, and a reader its platform keeps off hands over to `kaizian-setup-security-fingerprint --terminal`. Summon it with `{"demo": true}` or `{"demo": "fail"}` to look at it without touching root or the reader.

## Polkit agent

Theme-aware authentication dialog for privileged actions. It uses
Quickshell's native `Quickshell.Services.Polkit.PolkitAgent` backend and
runs inside the long-lived `kaizian-shell` process, replacing the old
`polkit-gnome-authentication-agent-1` autostart.

## Dock

App dock shown on floating workspaces, and hidden on tiled ones and behind a fullscreen window. Floating is not a Hyprland layout, so the dock reads each workspace's mode through `kaizian-hyprland-workspace-layout-current`, caches it, and is told to read again over `kaizian-shell kaizian.dock refresh` by the layout commands. `kaizian-shell kaizian.dock apps` toggles its grid of every app.

Its settings live in the `dock:` subtree of `shell.json`: `position` (`top`, `bottom`, `left` or `right`) and `pinned` (desktop ids). A `shell.json` without pins uses the defaults. `kaizian dock` sets both.

## Kaizian menu

Quickshell-powered Kaizian command menu.
The menu UI lives in `menu/Menu.qml` as a first-party `menu` plugin and is
summoned through the shell (`kaizian-shell shell summon kaizian.menu ...`),
so it shares the long-running `kaizian-shell` process instead of starting a
second Quickshell instance.

The menu definition lives outside the shell host code:

- defaults: `default/kaizian/kaizian-menu.jsonc`
- user extensions: `~/.config/kaizian/extensions/kaizian-menu.jsonc`

The shell parses both JSONC files at startup (with `watchChanges: true`
so edits take effect without a restart), evaluates `when:` / `checked:`
bash expressions in a single batched subprocess, and executes the
selected `action:` string directly via `Quickshell.execDetached`. The
long-running shell process keeps the parsed menu in memory, so the
keybind → IPC → visible path costs ~30ms cold.
