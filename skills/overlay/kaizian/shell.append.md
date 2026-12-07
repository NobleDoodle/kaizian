## On Kaizian

- The bar is **Buoybar** (`io.github.nobledoodle.buoybar`), a floating bar; `kaizian bar ...`
  edits its layout like the stock bar's. `kaizian bar reset` goes back to Omarchy's built-in
  bar, not Kaizian's; Kaizian's layout is in the Kaizian repository's `chroot/defaults.sh`.
- **Pocket** (`jrmmhm.pocket`) is the bar's one drawer: the widgets in its `members` stay
  hidden until the pointer is on it. Tuck a widget away by dragging it onto Pocket, or with
  `kaizian bar set jrmmhm.pocket members '["omarchy.tray","omarchy.tailscale"]' --json`.
  The tray has no chevron drawer here: every tray icon shows in the tray, and the tray sits
  in Pocket. Hide one icon with `kaizian bar set omarchy.tray hidden '["<item id>"]' --json`.
- **Settings** is an application, not a bar widget: `kaizian-settings` opens it,
  `kaizian-settings <page>` opens a page (`displays`, `pointer`, `lockscreen`, `idle`, ...).
- The **lock screen** is Lockscreen Settings (`org.kaizian.lockscreen`, a clone of
  `omarchy.lock`, design Poster): `omarchy-shell lock status`, `omarchy-shell lock designs`,
  `omarchy-shell lock setDesign <id>`, and its page in Settings.
- Other Kaizian plugins: `org.kaizian.runner` (Super tap), `org.kaizian.msn-ctrl` (mission
  control), `org.kaizian.chroma` (app theming), `io.github.nobledoodle.localsend`.
- If a plugin answers "Function not found" after its files changed, `kaizian restart shell`.
