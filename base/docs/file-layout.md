# File layout

Where Kaizian's files come from, where they end up, and which step puts them there.

## Mental model

```
this repository ──(image build: chroot/*.sh)──► the installed system ──(first login)──► each user's home
```

- **The repository** holds the desktop tree (`base/`), Kaizian's own commands (`bin/`,
  `files/`), apps (`apps/settings`, `apps/welcome`), plugins (`plugins/`), themes,
  the package lists (`packages/`) and the build (`chroot/`, `image/`, `iso/`).
- **The image build** (`chroot/image.sh`, which calls the steps in `system.sh`, `desktop.sh`,
  `defaults.sh` and `look.sh`) installs Debian's packages and copies everything else into place. The
  installer (`install.sh`, then `chroot/machine.sh` inside the new system) adds what
  depends on the machine and its owner: disk, boot entry, greetd, the account.
- **Updates** reach installed machines through apt only: Debian's packages, Kaizian's
  repository (`kaizian-hyprbars`, the keyring) and vendor repositories. Everything the
  image copies in (the desktop tree, Settings, Welcome, plugins, system commands) changes
  only with a new image until it is packaged (ROADMAP 3A).
- **A user's home** starts from `/etc/skel` and is finished at first login
  (`kaizian-provision-first-run`, below).

## Where things live on an installed system

| Path | What | Put there by |
| --- | --- | --- |
| `/usr/share/kaizian/` | the desktop tree: `bin/`, `shell/`, `default/`, `config/`, `themes/`, `install/user/`, `migrations/` | `desktop_tree` (copy of `base/`) |
| `/usr/bin/kaizian`, `/usr/bin/kaizian-*` | links to the tree's commands | `desktop_wire` |
| `/usr/bin/omarchy`, `/usr/bin/omarchy-*` | the old names, as links to the `kaizian` ones (compatibility shim, `compat/commands.list`) | `desktop_wire` |
| `/usr/bin/kaizian-{update,channel,version,last-update,debug}` | Kaizian's system commands (real files, not links into the tree) | `desktop_system_commands` |
| `/usr/sbin/` | `apt-snapper`, `limine-snapper-sync`, `kaizian-snapshot-restore`, `kaizian-factory-restore`, `kaizian-browser-wrap`, `kaizian-art-sync` | `desktop_system_commands`, `look.sh` |
| `/usr/share/kaizian/settings`, `/usr/share/kaizian/welcome` | the Settings and Welcome apps (`kaizian-settings`, `kaizian-welcome` in `/usr/bin`) | `desktop_settings_app`, `desktop_welcome_app` |
| `/usr/share/kaizian/lockscreen` | Lockscreen Settings, the lock screen plugin's explorer as an app (`kaizian-lockscreen` in `/usr/bin`); its QML is the plugin's, in `/usr/share/kaizian/plugins/org.kaizian.lockscreen` | `desktop_lockscreen_app` |
| `/usr/share/kaizian/pkg/` | the package layer: `lib.sh`, `kaizian-catalog.list`, `upstream-names.list`, `kaizian-desktop.list`, vendor `repos/`, release `install/` scripts | `desktop_wire` |
| `/usr/share/kaizian/` (rest) | menu guards, shell profiles (`shell/kaizian.{fish,zsh}`), the AI-off layout, theme previews, the hardware report | `desktop_wire`, `system_identity` |
| `/usr/share/kaizian/default/agents/skills/` | agent skills (`skills/kaizian*`), linked into each agent's skills folder | `desktop_skills` |
| `/etc/skel/.config/kaizian/plugins/` | Kaizian's plugins and their settings | `defaults_home /etc/skel` |
| `/usr/lib/systemd/user/`, `/usr/lib/environment.d/`, `/usr/share/uwsm/env.d/` | user units and session environment from `default/` | `desktop_wire` |
| `/usr/share/polkit-1/actions/`, `/etc/sudoers.d/` | polkit policies and sudo rules from `default/` | `desktop_wire` |
| `/etc/profile.d/kaizian.sh`, `/etc/fastfetch/`, `/etc/xkb/`, `/etc/mise/conf.d/`, `/etc/tmpfiles.d/kaizian-nopasswd-sudo.conf` | the parts of `base/etc/` the image installs | `desktop_*` |
| `/etc/snapper/configs/root`, `/etc/kernel/*.d/zz-kaizian-limine`, `/etc/kaizian/` | snapshots, the Limine hooks, the channel and version | `system.sh`, `machine.sh` |
| `/usr/share/plymouth/themes/kaizian/` | the boot splash | `look.sh` |
| `/var/lib/kaizian/snapshots` | the snapshot list Limine's menu and Settings read | `limine-snapper-sync` |

Most of `base/etc/` is not installed: it is upstream's tuning, listed in ROADMAP 2B to port
or drop. Nothing writes to `/usr/share/kaizian` after the image build; don't edit it on a
running system.

## In a user's home

| Path | What |
| --- | --- |
| `~/.config/kaizian/` | the user's desktop settings: `shell.json` (bar, plugins), `plugins/`, `themes/`, toggles, branding |
| `~/.config/hypr/` | Hyprland: the user's Lua files, plus `kaizian-look.lua`, `kaizian-titlebars.lua`, `kaizian-runner.lua` |
| `~/.local/state/kaizian/` | generated state: `current/` (theme and background), `toggles/`, `migrations/`, `done/` |
| `~/.local/share/applications/` | launchers, composed by `kaizian-refresh-applications` |

## Platform files (`/usr/share/kaizian-platform`)

A platform's runtime package (kaizian-mac on Apple Silicon, say) adds its desktop files under a fixed root that only the one installed platform package owns. Kaizian ships nothing there, and a missing root or file means no platform additions. No environment variable moves it; tests reach fixtures through test-only seams, never through a desktop session's environment.

```
/usr/share/kaizian-platform/
  displays.conf                backlight and DDC hints for the display commands (below)
  key-names                    "<keysym> <name>" lines the keybindings menu shows in place of keysyms
  display-cutouts.json         camera cutouts the top bar keeps out of (see kaizian-shell.md)
  audio.json                   audio processing nodes the audio panel and microphone widget leave out (below)
  fingerprint-readers          readers the kernel drives without USB, and the file that shows each one is usable (below)
```

### Display hints (`displays.conf`)

`kaizian-hw-display` picks the built-in panel's backlight by name (`gmux_backlight`, then `amdgpu_bl*`, `intel_backlight`, `acpi_video*`, else the first one listed, never a T2 Touch Bar's `appletb_backlight`), and `kaizian-brightness-display` probes every external monitor over DDC. Where a platform's names or display driver differ, its platform package says so in `/usr/share/kaizian-platform/displays.conf`; Kaizian ships none, and without it both behave as above. One directive per line, whitespace-separated; blank lines, whole-line `#` comments, unknown directives, and lines with a wrong word count or a name that is `.`, `..` or has a `/` are ignored:

- `backlight-skip <glob>`: a `/sys/class/backlight` name (a shell glob) that never drives the built-in panel, such as a Touch Bar's. It is never picked, not even when a later directive or the built-in order names it.
- `backlight-prefer <name>`: the built-in panel's backlight, a literal name, tried after `gmux_backlight` and before the GPU and ACPI ones, in file order.
- `ddc-require-connector-ddc`: the display driver registers no DDC channel, so a probe would only walk unrelated I2C buses. An external monitor (other than an Apple Studio or XDR Display, which `kaizian-brightness-display-apple` drives with asdcontrol) is probed only when its DRM connector has a `ddc` node (`/sys/class/drm/card*-<connector>/ddc`); otherwise it gets no DDC or backlight control, and the built-in panel is never dimmed in its place.

No environment variable moves the file: these commands also run under `sudo` and from the brightness keys.

### Fingerprint readers (`fingerprint-readers`)

`kaizian-hw-fingerprint` finds USB readers by their product string or vendor. A reader the kernel drives some other way (a Mac's Touch ID sensor, behind its Secure Enclave) is named by the platform package in `/usr/share/kaizian-platform/fingerprint-readers`; Kaizian ships none. Each line is an absolute path, a shell glob, then the value that file reads once the reader is usable; the reader is present when any file the glob matches reads that value. The value must be the file's whole content, not part of it (Touch ID reads `not-ready` before it reads `ready`). Three details decide a match: the file's trailing newlines are dropped before comparing (sysfs ends every value with one), fields are split on whitespace (so neither the glob nor the value can contain a space), and the file is read as the user running the check, the session user, so it must be readable by that user and not only by root. Blank lines, whole-line `#` comments, relative paths and lines with a missing or extra word are ignored. A platform file never hides a USB reader: when no platform-named file matches, the USB scan still runs. On Apple Silicon, kaizian-mac names `/run/kaizian-mac/touchid` twice, with `ready` and with `available`. Its own units write that file (`0644`): `available` at boot on a Mac that can set up Touch ID but whose owner hasn't turned it on, since nothing loads the Secure Enclave driver before the owner agrees, and `ready` once the driver's attributes say Touch ID can enrol and match; anything else is a reason, which no line names. A reader that is only `available` is turned on by setup's `enable-fingerprint` hook, which asks the owner first. The file follows the kernel's names for the Secure Enclave driver (`apple_sep`) and its `diag` attributes, read by kaizian-mac, so a kernel rename is that package's to follow.

The rest of the fingerprint path is the same for every reader: Welcome's fingerprint step follows `kaizian-hw-fingerprint`, so it appears on a machine once its platform's reader is usable or can be turned on, and `kaizian-setup-security-fingerprint` installs `fprintd`, runs the platform's `enable-fingerprint` hook (a no-op where there is none) and enrolls. On the desktop that command summons the fingerprint panel, which does the same through `kaizian-setup-security-fingerprint-enroll` and leaves the hook, which asks on a terminal, to `kaizian-setup-security-fingerprint --terminal`. Removal (`kaizian-remove-security-fingerprint`) authenticates `sudo` in view, then deletes the user's prints through `fprintd-delete` while fprintd still runs, since a match-on-chip reader (a Mac's Touch ID among them) keeps them in the device too; a delete that fails, or finds no reader, is reported and doesn't stop the removal. It runs `disable-fingerprint` before the packages go.

### Audio hints (`audio.json`)

The audio panel lists every output, input and playback stream PipeWire has, and the microphone widget counts every recording as the microphone in use (the shell's own level meters never count). A platform whose audio runs through its own processing (DSP filter graphs in front of raw devices, say) has nodes that are neither devices nor apps, and its platform package names them in `/usr/share/kaizian-platform/audio.json`; Kaizian ships none, and without it nothing is left out.

```json
{
  "hidden": ["<pattern>", "..."],
  "replaced": [{ "node": "<pattern>", "by": "<pattern>" }]
}
```

A pattern is a JavaScript regular expression matched against a whole `node.name`. A `hidden` node is never listed as an output, an input or an app stream, unless it is the current default output or input (so the panel always shows what's in use), and never lights the microphone widget; a `replaced` node is left out only while a node matching `by` exists (a mono processed microphone behind a stereo copy of it, say). Missing or malformed JSON means no hints, and an invalid pattern or entry is skipped. The shell reads the file at that fixed path, which no environment variable moves (`shell/Commons/AudioNodes.qml`), and `test/shell.d/audio-test.sh` covers the parsing.

A virtual source (an `Audio/Source/Virtual`, such as EasyEffects' or a platform's microphone mapping) needs no hint: Quickshell leaves it untyped, so the panel and widget set its volume and mute through `wpctl` (`shell/Commons/UntypedInput.qml`, one `pactl subscribe` for the whole shell), shows no level meter for it (Quickshell's peak monitor takes typed nodes only), and the panel lists it because PulseAudio does (`kaizian-audio-sink-availability sources`).

## Env bootstrap (`default/bash/env-bootstrap`)

Single source of truth for `KAIZIAN_PATH` and dev-link-aware `PATH`. It:

- Sources `/etc/kaizian.conf` (written by `kaizian-dev-link`, reset to the
  package path by `kaizian-dev-unlink`) if present; otherwise forces
  `KAIZIAN_PATH=/usr/share/kaizian` so a stale inherited value can't survive
  an `kaizian-dev-unlink`.
- Prepends `$KAIZIAN_PATH/bin` to `PATH` **only when** `KAIZIAN_PATH` is
  not `/usr/share/kaizian`. On an installed system the commands are
  already on `PATH`: the image links every `kaizian-*` into `/usr/bin` (with the old `omarchy-*` names as links).
- Prepends `~/.local/state/kaizian/agent-accounts/bin` so subscription account dispatch runs before inherited tool binaries (and drops mise's old `command-wrappers/bin` that did this once), puts mise's shims just ahead of the system directories, so login shells and SSH commands run the versions pinned with mise over system copies as the uwsm session does, while in a login shell directories a parent put first keep their place, and appends `~/.local/bin`. SSH commands that run no shell setup get the same order from the PAM PATH line `install/config/ssh-command-path.sh` writes. The directory holds a dispatcher for each of `claude`, `codex` and `grok` that is installed, which `kaizian-agent-account-dispatch` writes when an agent is installed or removed through Kaizian. Each invocation resolves the selected account through `kaizian-agent-account-exec`, while an explicit provider home takes precedence. Claude sessions all start in `~/.claude`, which holds the active account's login; the others wait in their own homes (Main's in `accounts/claude/.primary`), and switching moves logins between them under Claude Code's own lock directories, so running sessions re-read the new login on their next message. Codex and Grok credentials and running sessions remain in their original account homes.
- Appends `/opt/rocm/bin` and sets `ROCM_PATH` when ROCm is installed, as rocm-core's `/etc/profile.d/rocm.sh` does for login shells only; AMD machines get its GPU tools (`rocminfo`, `amd-smi`, `rocm-smi`) by default.

Sourced by every entry point that needs the env set:

```
/etc/profile.d/kaizian.sh                      (system login shells)
/etc/skel/.bashrc                              (interactive shells)
/usr/share/uwsm/env.d/10-kaizian               (Hyprland session via uwsm)
/usr/share/kaizian/default/bash/envs           (SSH / non-login bash)
```

Idempotent — safe to source more than once in the same shell.

`PATH` covers everything the user runs, but not `sudo`, which resolves command
names against `secure_path` from `/etc/sudoers`. So `kaizian-dev-link` also
writes `/etc/sudoers.d/kaizian-dev-path`:

```
Defaults secure_path="<checkout>/bin:/usr/local/sbin:/usr/local/bin:/usr/bin"
```

Without it, `sudo kaizian-*` fails for a command the image has not shipped
yet and silently runs the installed copy of one it has. The drop-in is validated
with `visudo -c` before install and removed by `kaizian-dev-unlink`; unlike
`/etc/kaizian.conf`, it takes effect without a reboot.


## Runtime finalization (`kaizian-provision-user`)

Runs once per user, from first-run. It does not copy `~/.config/**`: `/etc/skel` already
seeded it. It only does what `/etc/skel` can't:

- links the agent skills into each agent's skills folder;
- `xdg-user-dirs-update` and the GTK bookmarks (they need `$HOME`);
- the default browser and launcher refresh (`kaizian-refresh-applications`);
- sources `install/user/all.sh`: theme, Chromium, XCompose, language, region, input method,
  mise, per-user hardware quirks, the default keyring.

Idempotency marker: `~/.local/state/kaizian/done/finalize-user`, managed by `kaizian-done`.

The image build runs the same per-user steps for the owner's account at install
(`desktop_user` in `chroot/desktop.sh`) and marks every shipped migration as done for it.

## Migrations (`kaizian-migrate`)

See [`migrations.md`](../agents/skills/migrations.md). Kaizian's migrations are
`migrations/NNNN.sh`, run per user by `kaizian-migrate` (completion state in
`~/.local/state/kaizian/migrations/`). `kaizian update` runs them after apt, in the update's
terminal; `kaizian-migrate-notify.service` offers them at login to a user who did not run
the update. `kaizian-migrate` waits for any running apt or dpkg first.

## First-run (`kaizian-provision-first-run`)

Runs once at the first graphical login (`default/hypr/autostart.lua`). It runs
`kaizian-provision-user` first so finalization catches up if it never ran, then the steps that
need the session: enabling the shipped user units, GNOME/GTK settings that need dconf,
audio and camera tuning, Superwhisper's setup where it is the dictation choice, and Welcome
(`install/user/first-run/welcome.sh`). One marker, `~/.local/state/kaizian/done/first-run-user`;
on failure it is not written and the sequence runs again at the next login.

## Explicit resync (`kaizian-reinstall-configs`)

When an existing user wants to reset to shipped defaults:

```
~/  ←  cp -af /etc/skel/.
```

Replaying `/etc/skel` over `$HOME` is exactly what `useradd -m` does for a
brand-new user, so this one copy resyncs `.bashrc`, `.config/**`,
`.local/share/applications/`, the nautilus-python extensions, hypr toggles,
branding files, and the shipped migration markers in a single pass.

Then it runs `kaizian-refresh-limine` and the
nvim refresh. Destructive: existing user files copied from `/etc/skel` are
clobbered without backup. Fastfetch is package-owned at
`/etc/fastfetch/config.jsonc`; delete `~/.config/fastfetch/config.jsonc` to
return to the packaged default.

## Quick reference: where does X go?

| Goal | Touch |
| --- | --- |
| Default file at `~/.config/foo/` | `base/config/foo/` |
| A system file (`/etc`, `/usr/lib`, `/usr/share`) | `base/default/` or `base/etc/`, plus the line in `chroot/desktop.sh` that installs it |
| Runtime tweak that needs `$HOME` or live system state | `kaizian-provision-user`, or a per-user step in `base/install/user/` wired into `install/user/all.sh` |
| One-time fix for existing installs | `base/migrations/NNNN.sh` (`kaizian-dev-add-migration`) |
| A Debian package everyone gets | `packages/kaizian-desktop.list` and `packages/kaizian-catalog.list` |
| Something installable on demand | `packages/kaizian-catalog.list` (and a menu row under Install) |
| User-facing command | `base/bin/kaizian-<group>-<verb>` — see `GROUP_DESCRIPTIONS` in `bin/kaizian` |
| A Kaizian system command | `bin/kaizian-*` or `files/`, installed by `chroot/desktop.sh` |
| New stock theme | `themes/<name>/` (Kaizian's) or `base/themes/<name>/` |
| User-installed theme | `~/.config/kaizian/themes/<name>/` |
| Generated current theme/background state | `~/.local/state/kaizian/current/` |

## Kitty defaults and user overrides

Kitty loads `/etc/xdg/kitty/kitty.conf` before `~/.config/kitty/kitty.conf`. The image installs the system file; the user template contains only the active theme include and commented examples for personal overrides. Keeping the theme include in the user file lets users remove it without changing the packaged defaults. Individual inherited keybindings can be unmapped with an empty `map <shortcut>` directive, or all inherited bindings can be cleared with `clear_all_shortcuts yes`.

The system default uses `allow_remote_control socket-only` so Kaizian can query the active terminal directory over its Unix socket while Kitty rejects remote-control requests arriving through terminal output. Changing this setting requires restarting Kitty. The migration refreshes the exact previous stock config with a backup; customized configs retain their settings and ordering, with only explicit unrestricted `yes`, `y`, or `true` remote-control settings commented out.
