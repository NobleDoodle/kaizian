# CLAUDE.md: kaizian-runner (org.kaizian.runner)

Kaizian's launcher: a Raycast-style root search over apps, the Kaizian menu and a calculator,
running inside `kaizian-shell` as a `menu`-kind plugin. Its behavior follows a clean-room study of
Raycast; `SPEC.md` and `reference/` are those notes. [O] marks behavior observed in Raycast, [I]
inferred, [D] a decision for this launcher.

## Rules

1. **Clean room.** Nothing from Raycast.app (code, icons, fonts). Never call `*.raycast.com`; no
   telemetry, no embedded AI.
2. **The ranker is a port** of Raycast's root search (`reference/02-backend.md` §4.2–4.6): keep
   `core/Ranker.js` and `core/Frecency.js` exact; no fuzzy-search library in its place.
3. **No user text in argv; private files stay private.** Queries and calculator text go to other
   processes on stdin (`services/ClipboardWriter.qml`). Its directories are `0700`, its store files
   `0600` (`core/Paths.js`).
4. **QML and plain JS only**, with what Kaizian ships (Quickshell, Qt, bash, socat, Hyprland).
5. **`core/*.js` are one self-contained file each**, loaded by QML `import` and by node `require`,
   exported through `if (typeof module !== "undefined") module.exports = …`. A module never imports
   another; QML wires them together, and a dependency is passed in (`deps`, or `MenuModel` to
   `core/KaizianMenu.js`).
6. **The Kaizian menu is the shell's.** `services/KaizianMenuSource.qml` and `Backend.qml` import the
   shell menu's `MenuModel.js` (`root:/plugins/menu/MenuModel.js`) for parsing, translations, guards
   and `summonAction`; the runner keeps only its own tree and providers.
7. Dynamic text uses `textFormat: Text.PlainText`.

## Layout

```
manifest.json      kind "menu" (so the shell passes shell.appLibrary), keepLoaded
Launcher.qml       entry: open()/close(), IpcHandler, GlobalShortcut
Backend.qml        paths, config.json, stores, the method registry, launching
ui/                the launcher window, action panel, settings panel, alerts
services/          QML services that do I/O: menu source, stores, calculator data, focus, clipboard
core/*.js          pure logic: ranker, frecency, root search, calculator, schema and migrations, menu tree
bin/kaizian-runner    the CLI behind /usr/bin/kaizian-runner: toggle, show, hide, run, doctor
tests/             node --test unit tests; smoke.sh is a live check against a running shell
```

## Commands

```sh
node --test plugins/org.kaizian.runner/tests/*.test.js   # unit tests
tests/shell-load.sh                                       # the whole shell headless, plugins included
plugins/org.kaizian.runner/tests/smoke.sh                 # live: doctor and toggle latency
qs log -n -p "$KAIZIAN_PATH/shell" -t 50                  # the shell log; ours starts with [kaizian-runner]
```

Quickshell keeps every QML and JS file it has read for the life of the process: restart the shell
(`kaizian-restart-shell`) after editing, and check the log for QML errors.

## Kaizian facts it relies on

- Super+Space opens it and a Super tap opens the Kaizian menu (`base/default/hypr/bindings/utilities.lua`);
  `kaizian menu keys swap` switches them, and `~/.config/hypr/kaizian-runner.lua` holds the user's own.
- App launching goes through `shell.appLibrary.launch(id, name)`; opening an app that has a window focuses
  it (`services/AppFocuser.qml`), with Hyprland Lua dispatches.
- Colors bind to `Commons.Color.menu.*` and sizes to `Style.*`, so the theme follows live.
- Settings: `db/settings.json` (the `/settings` panel) and `config.json`; currency rates are off unless
  `config.json` turns them on.
