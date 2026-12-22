# Kaizian's desktop tree

`base/` is what installs to `/usr/share/kaizian`: the commands (`bin/`, reached through the
`kaizian` router), the Quickshell desktop (`shell/`), the defaults new accounts and the system
get (`default/`, `config/`, `etc/`), migrations for installed machines (`migrations/`), and the
shared shell and Python library the commands load (`lib/`).

How its parts work, in `docs/`:

- [file-layout.md](docs/file-layout.md): where each file comes from and which step installs it
- [cli-router.md](docs/cli-router.md): `kaizian <group> <command>` and the command headers
- [kaizian-shell.md](docs/kaizian-shell.md): the Quickshell desktop and its plugins
- [menu.md](docs/menu.md): the System Menu and its rows
- [notifications.md](docs/notifications.md): the shell as the notification daemon
- [theming.md](docs/theming.md): themes, `colors.toml` and the generated configs
- [i18n.md](docs/i18n.md): the language catalogs
- [boot-splash.md](docs/boot-splash.md): Plymouth, greetd and the handoff to the desktop
- [command-metadata.md](docs/command-metadata.md): the `# kaizian:` header every command carries
- [migrations.md](docs/migrations.md): changing installed machines with `migrations/`
- [shell-dev.md](docs/shell-dev.md) and [motion.md](docs/motion.md): writing shell QML, and how it moves
- [regions.md](docs/regions.md), [input-methods.md](docs/input-methods.md),
  [passwordless-sudo.md](docs/passwordless-sudo.md), [audio-tuning.md](docs/audio-tuning.md),
  [agent-usage-collectors.md](docs/agent-usage-collectors.md), [elsewhen.md](docs/elsewhen.md)

Tests and the build are outside this folder: see the repository's `README.md` and
`CONTRIBUTING.md`.
