# Regional defaults

A region changes a few defaults for where the machine is used, independently of the update
channel and of the language: developer-tool mirrors that are reachable from there, its
hotkeys for region-bound apps (default/hypr/bindings/regions; no web apps), and its starting
theme. Two exist: `global` (the default) and `cn`
(mainland China). Region identifiers are lowercase ISO 3166-1 alpha-2 codes; `global` is
reserved for "no region in particular".

## Runtime configuration

The region is plain text in `/etc/kaizian/region` (root-owned, `0644`). A missing file means
`global`. Kaizian's installer does not pick a region, so every install starts as `global`;
`kaizian region set cn` (or `global`) switches.

- `kaizian region` prints the region; `kaizian-region-cn` and `kaizian-region-global` answer
  yes or no for scripts and menu guards.
- `kaizian region set <cn|global>` (`kaizian-region-set`, needs sudo) writes the file, then:
  - installs the region's `environment.conf` as `/etc/environment.d/60-kaizian-region.conf`
    (or removes it for a region without one), so the mirrors apply from the next login;
  - seeds the region's `home/` files into `$HOME` where the user has none, and removes
    another region's copies only while they are unchanged; neither reaches through a
    symlink (a dotfiles repository is left alone);
  - refreshes the launchers (`kaizian-refresh-applications`), reloads Hyprland for the
    region's hotkeys, and restarts the shell.

Debian's own apt sources are never changed by a region: Kaizian uses Debian's mirrors
(`deb.debian.org`) everywhere.

## Region data (`default/regions/<region>/`)

- `environment.conf`: environment variables for language tool mirrors (`cn`: npm and mise's
  Node, Go modules, Rust toolchains, PyPI for pip and uv, Hex for Elixir and Erlang).
- `home/`: per-user configuration files for tools that read a mirror only from a config file
  (`cn`: RubyGems and Bundler, Cargo, Composer).
- `applications`: the launchers a fresh install gets (no web apps, in either region; their
  launchers stay in `applications/`).
- `theme`: the starting theme.
- `timezones`: the timezones that belong to the region (tzdata's backward-compatible names
  included), for an installer that derives the region from the chosen timezone.

`kaizian region formats` (dates, times, numbers and units) is separate from the region and
from the language.
