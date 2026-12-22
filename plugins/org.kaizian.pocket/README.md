# Pocket

A drawer for the bar: the widgets you rarely use hide behind one mark and come back while the
pointer is on it. They stay real bar widgets, enabled and in their own slots, and only their
display folds away. Kaizian ships it as its tray's drawer (`org.kaizian.pocket`).

## Putting widgets in and taking them out

- **In:** drag a widget onto the mark. Only the half of the mark facing the pocket's widgets
  takes one in, so the group stays together; the mark lights while a release would add it.
- **Out:** drag a widget past the middle of the mark, or drop it anywhere outside the group. To
  reach a hidden widget, point at the mark first so the pocket opens.
- Put the pocket on the side of its widgets that faces the section's edge (in the right section,
  the widgets first and the pocket last), so the mark stays under the pointer as they fan out.
  A widget left on the wrong side is named in the tooltip.

## The mark

- **Left click** pins it open on that screen; click again to release. The middle click pins too.
- **Right click** locks it shut on that screen, so passing over it does nothing; right-click
  again to unlock. A left click still opens a locked pocket, and a widget's panel opened by a key
  opens it on the screen the panel is on.
- The tooltip says what the pocket holds, what each click does next, and any widget it could not
  use and why.

## Settings

Pocket's entry in `~/.config/kaizian/shell.json` (also `kaizian bar set org.kaizian.pocket <key> <value>`):

| Setting | Default | What it does |
| :--- | :--- | :--- |
| `members` | `""` | Ids of the widgets to hide, comma separated or a JSON array. Usually set by dragging. |
| `pinned` | `""` | Screens it stays open on. Usually set by left-clicking the mark. |
| `locked` | `""` | Screens it stays shut on. Usually set by right-clicking the mark. |

A laptop panel is named by its connector (`eDP-1`), any other screen by its model (`ASUS VG289`,
as `hyprctl monitors` reports it) and, where reported, its serial number. Separate screens with
commas: a model name has spaces in it. `members` is kept in the order the widgets sit on the bar.

Removing or disabling Pocket brings every widget back; its `members` list goes with its bar
entry.

## Tests

`node --test tests/*.test.mjs` (the pure logic in `Model.js`).

## License

MIT, by jrmmhm (`LICENSE`). Kaizian's copy is adopted as Kaizian code.
