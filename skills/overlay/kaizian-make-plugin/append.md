## On Kaizian

Kaizian's shell is Omarchy 4.6's, running on Quickshell 0.3.0, Qt 6.8.2 and Hyprland 0.55.2.
Write for those versions:

- Use nothing from Qt 6.9 or later: the Qt docs mark each type and property "since 6.x".
  `RectangularShadow`, `SearchField` and `delegateModelAccess` are the usual ones;
  `DelegateChooser` needs `import Qt.labs.qmlmodels`; don't name a variable `native`.
- Check every QML file with Qt 6.8's own parser before loading it:
  `sudo apt install qt6-declarative-dev-tools` once, then `/usr/lib/qt6/bin/qmlformat <file> >/dev/null`.
  The kaizian-convert-plugin skill's `scan.sh <plugin-dir>` checks a whole plugin for
  everything Kaizian lacks.
- Hyprland calls from a plugin: `hyprctl eval 'hl.config({...})'` and
  `hyprctl dispatch 'hl.dsp.<name>({...})'`, never `hyprctl keyword` or the legacy dispatch form.
- Commands a plugin runs must work on Debian: no pacman (`omarchy-pkg-add <name>` installs
  through apt), Debian paths (`/usr/lib/x86_64-linux-gnu/...`), and none of the Omarchy
  commands Kaizian hasn't ported (`../kaizian/kaizian.md`).
- A plugin with an `IpcHandler` can keep answering "Function not found" after its files
  change: `kaizian restart shell` after editing it.
- Put a widget on Kaizian's bar (Buoybar) with `kaizian bar put <id> --section right`;
  tuck it into Pocket by adding its id to Pocket's `members`.
