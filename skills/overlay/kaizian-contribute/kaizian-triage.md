## First: Kaizian, Omarchy, or Debian?

This machine runs Kaizian: Omarchy 4.6 on Debian 13, patched for Debian's versions (see
`../kaizian/kaizian.md`). Omarchy's maintainers support Arch only, so a bug report about
Kaizian never goes to Omarchy as it stands. Sort the bug first:

1. **Kaizian's bug.** It comes from something Kaizian changed or added: a Debian package
   or version (Qt 6.8, Hyprland 0.55, Quickshell 0.3.0), one of Kaizian's patches to
   Omarchy, an Omarchy command that isn't ported (it calls pacman), Kaizian's own
   pieces (Settings, Lockscreen Settings, Buoybar, Pocket, kaizian-runner,
   kaizian-chroma, the themes), the installer, the boot (Limine, Plymouth, greetd), or
   apt-snapper. Most bugs seen here are this kind.
2. **Omarchy's bug.** The same code is unchanged from Omarchy 4.6, nothing about Debian
   is involved, and the current Omarchy source still has it (read it on GitHub: Omarchy
   may have fixed it since 4.6). Only then does the Omarchy process below apply, and the
   report says it was found on a Debian-based derivative, with the reason it is not
   Debian-specific.
3. **Debian's or the application's bug.** A bug inside a Debian package or a third-party
   application, unrelated to Kaizian's configuration of it: say so, name the project
   (Debian's tracker is `reportbug <package>` / https://bugs.debian.org), and stop.

Kaizian has no public issue tracker yet. For a Kaizian bug, gather the same evidence the
Omarchy process asks for below (what happened, steps to reproduce, the expected result,
`omarchy-debug --no-sudo --print`, the relevant journal lines, a capture if it is visual),
write it to `~/kaizian-bug-<YYYY-MM-DD>-<short-name>.md` with the user's personal details
left out, and tell the user where it is. Don't file anything anywhere for a Kaizian bug.

