> Kaizian's launcher, a fork of [omacast](https://github.com/typecraft-dev/oma-cast) by typecraft (MIT, see `LICENSE`).
> Plugin id `org.kaizian.runner`, command `kaizian-runner`, data under `~/.config`, `~/.local/share`,
> `~/.cache` and `~/.local/state` in `kaizian-runner`.

<div align="center">

![kaizian-runner](preview.png)

# kaizian-runner

**A Raycast-esque launcher for [Kaizian](https://nobledoodle.github.io/kaizian/).**
It learns what you use, searches your apps and every Kaizian action, and looks like it shipped with your theme.

<img src="docs/screenshots/superwhisper.png" alt="Superwhisper's glow along the bottom edge of the search bar" width="656">

</div>

---

## Why

Kaizian's built-in menu is great at what it does. kaizian-runner adds what Raycast users miss on Linux:

* **Learns your habits.** Results are ranked with a port of Raycast's root-search algorithm, plus frecency and learned search terms. The things you actually use float to the top, and if you type `ff` and pick Firefox, `ff` keeps meaning Firefox.
* **One search for everything.** Your apps, all ~400 Kaizian menu actions (with breadcrumbs and live ✓ state), and web-search fallbacks.
* **Your shortcuts.** Give anything an alias, pin favorites, and hide the commands you never touch.
* **Keyboard-first.** A Ctrl+K action panel, Ctrl+1–9 quick picks, search history on ↑, section jumping, and emacs-style navigation.
* **Superwhisper.** Dictate into the open bar. The words land in the search field, and Superwhisper's own glow sits along the bottom edge of the card. This is only active when Superwhisper is installed.
* **Native to Kaizian.** It runs inside `kaizian-shell` as a plugin, with no Electron, no Node and no extra daemons. It opens in about 40 ms and follows your theme live when you run `kaizian theme set`.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/search.png" alt="Searching 'screen' shows Kaizian actions with breadcrumbs"></td>
    <td width="50%"><img src="docs/screenshots/actions.png" alt="The Ctrl+K action panel"></td>
  </tr>
  <tr>
    <td align="center"><b>Every Kaizian action, with breadcrumbs</b></td>
    <td align="center"><b>Ctrl+K: actions for any result</b></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/hero.png" alt="kaizian-runner showing the empty catalog"></td>
    <td width="50%"><img src="docs/screenshots/fallbacks.png" alt="An unmatched search offers the default web search"></td>
  </tr>
  <tr>
    <td align="center"><b>Opens on your apps and Kaizian actions</b></td>
    <td align="center"><b>No match? Send the query to your default web search</b></td>
  </tr>
</table>

### Follows your Kaizian theme

There's no theme config. kaizian-runner binds to Kaizian's own colors and to your Hyprland window border, so it changes the moment you switch themes.

<img src="docs/screenshots/themes.png" alt="kaizian-runner in Tokyo Night, Gruvbox, Rose Pine, Flexoki Light, Everforest and Nord">

## In Kaizian

The runner comes with Kaizian and is on from the first login. Super+Space opens it, and a tap of
Super opens the Kaizian menu; `kaizian menu keys swap` switches the two. Keys of your own for it
go in `~/.config/hypr/kaizian-runner.lua`, for example:

```lua
o.bind("ALT + SPACE", "Runner", "kaizian-runner toggle")
```

Its Kaizian rows are the Kaizian menu's own, in your language: it reads the menu, its
translations and its `when`/`checked` guards through the shell menu's `MenuModel.js`.

### Network access

- **Currency rates.** Off by default. With `"currencyRates": true` in `~/.config/kaizian/runner/config.json`,
  opening the launcher when its rates are over 12 hours old downloads ECB exchange rates from
  `api.frankfurter.dev` (retrying 30 minutes after a failure) and caches them in
  `~/.cache/kaizian/runner/currencies.json`. This is the only network request kaizian-runner makes.
- **Blur.** kaizian-runner asks Hyprland to blur what is behind its card. It shows when your menu background is
  see-through (`background-alpha` below 1 under `[menu]` in `~/.config/kaizian/shell.toml`); with Kaizian's
  default opaque menu the card looks the same.
- **Superwhisper glow.** When Superwhisper is installed, the launcher opens an invisible window behind its
  card while it is open, because Superwhisper draws its glow on the focused window. kaizian-runner adds a
  Hyprland rule for that one window so it has no border or blur. Turn it off with `"superwhisperGlow": false`
  in `~/.config/kaizian/runner/config.json`. Without Superwhisper none of this happens.

### Privacy

Your search history, learned search terms and calculator history stay on your machine, in owner-only
files: kaizian-runner creates its `~/.config`, `~/.local/share`, `~/.cache` and `~/.local/state` directories as
`0700` and its database files as `0600`, and tightens any it finds readable by other users. Text you copy
or paste from the calculator goes to `wl-copy` on stdin, never on a command line, so other local users
can't read it from the process list. Paste sends Shift+Insert after copying, as Kaizian's clipboard history does.
A web search is the exception: the search address, with your query in it, is handed to your browser as a
command-line argument, which is how a browser is given a page to open.

## Settings

Settings live inside the launcher. There is no separate window.

<p align="center">
  <img src="docs/screenshots/settings.png" alt="The /settings panel with its seven rows" width="525">
</p>

1. Open kaizian-runner and type `/settings`. `/s` is enough.
2. Move between rows with `↑` and `↓` (or your navigation keys).
3. Change the selected row with `→` or `↵`. `←` goes the other way. A click on a row also steps it forward.
4. Each change applies and saves as you make it. There is nothing to confirm.
5. Clear the search field or press `Esc` to go back to searching.

A new install starts with Compact, Back out then close, Emacs, Medium, DuckDuckGo, 110% and 1×.

| Row | Values | What it does |
|---|---|---|
| Window | Expanded, Compact | Expanded opens with the full list. Compact opens as the search bar alone and grows when you type. |
| Escape | Back out, then close · Close and return to root | The first clears the query, then steps back a level, then closes. The second closes at once. `Shift+Esc` returns to the root without closing. |
| Navigation | Emacs, Vim | Emacs moves down with `Ctrl+N` (`Ctrl+P` moves up inside panels and opens the filter in the list). Vim moves with `Ctrl+J` / `Ctrl+K` and puts the action panel on `Alt+K`. |
| Search sensitivity | Low, Medium, High | How close a result must be to what you typed. Low shows every loose match, High only the strong ones. |
| Web search | Google, DuckDuckGo, Brave, Bing, Startpage, Ecosia | The search engine offered when nothing matches. |
| Zoom | 80% to 150% | Size of the launcher, in steps of 10%. `Ctrl +` and `Ctrl −` change it from anywhere, and `Ctrl 0` returns to 110%. |
| Animations | Off, 0.5×, 1×, 1.5×, 2× | Speed of the open, close and expand motion. 2× is twice as fast. |

Settings are stored in `~/.local/share/kaizian/runner/db/settings.json`.

A few options that rarely change are in `~/.config/kaizian/runner/config.json` (create it if it is missing):

| Key | Default | What it does |
|---|---|---|
| `currencyRates` | `false` | Download ECB exchange rates for the calculator. |
| `superwhisperGlow` | `true` | Show Superwhisper's glow on the card when Superwhisper is installed. |
| `keepVisibleOnFocusLoss` | `false` | Keep the launcher open when you click outside it. |
| `scrollSpeed` | `1` | Scroll speed of the lists, on the touchpad and the mouse wheel (three rows per notch at 1). 2 is twice as fast. A quick touchpad swipe keeps coasting after you lift your fingers. |
| `clockFormat` | `"auto"` | `"12h"` or `"24h"` for times in calculator answers. |
| `remToPxRate` | `16` | Pixels per rem in unit conversions. |
| `workHoursPerDay` | `8` | Hours in a work day for work-time conversions. |
| `logLevel` | `"info"` | How much kaizian-runner writes to the shell log. |

## Keyboard

| Key | Does |
|---|---|
| `↵` / `Ctrl+↵` / `Ctrl+Shift+↵` | Run the first, second or third action |
| `Shift+↵` | Open a new window of an app (`↵` switches to the one already open) |
| `Ctrl+K` | Open the action panel |
| `/settings` | Open the settings panel |
| `Super+V` / `Ctrl+V` / `Ctrl+Shift+V` / `Shift+Insert` | Paste text into the query (also accepts clipboard-history selections) |
| `Ctrl+1`…`9` | Pick a result |
| `↑` on an empty search | Search history |
| `Ctrl+↑` / `Ctrl+↓` | Jump between sections |
| `Ctrl+N` / `Ctrl+P` | Next / previous |
| `Ctrl+Shift+F` | Add to favorites (`Ctrl+Alt+↑↓` to reorder) |
| `Ctrl+Shift+C` | Copy |
| `Alt+Shift+D` | Disable a command |
| `Esc` / `Shift+Esc` | Back / back to root |
| `Ctrl +` / `Ctrl −` / `Ctrl 0` | Zoom |

## CLI

```sh
kaizian-runner toggle | show | hide
kaizian-runner run <commandId>      # e.g. app:com.mitchellh.ghostty, kaizian:appearance.theme
kaizian-runner doctor               # the shell runs, the plugin is enabled and answers
```

## Roadmap

Search, ranking, the calculator, in-launcher settings and the Kaizian integration are done. Ideas for later:

- [ ] Script Commands
- [ ] Clipboard history, snippets, quicklinks
- [ ] Window management

The design notes are in [`SPEC.md`](SPEC.md).

## Development

```sh
node --test plugins/org.kaizian.runner/tests/*.test.js   # unit tests, no npm install needed
plugins/org.kaizian.runner/tests/smoke.sh                # live checks against the running shell
```

Quickshell caches QML for the life of the process, so restart the shell (`kaizian-restart-shell`)
after editing the plugin. [`CLAUDE.md`](CLAUDE.md) has the layout and conventions.

## Notes

kaizian-runner is an independent, clean-room project. It isn't affiliated with or endorsed by Raycast, and it contains no Raycast code or assets. It never contacts Raycast's servers and has no telemetry. It has no embedded AI features.
