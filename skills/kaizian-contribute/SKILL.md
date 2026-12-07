---
name: kaizian-contribute
description: >
  Sort a bug seen on Kaizian into Kaizian's (written up locally), Omarchy's or Debian's, and for Omarchy's: report an Omarchy bug, suggest a feature, or submit a fix upstream to omacom/omarchy: deciding whether it is Omarchy's bug at all, where it belongs (issue, Discussions, Discord), gathering diagnostics and a capture, searching for duplicates, getting the user's go-ahead, filing or commenting with gh, and opening a pull request from a fork. Triggers: report a bug, file an issue, is this an Omarchy bug, feature request, suggestion, contribute, submit a fix, open a PR to Omarchy.
---

# Contributing to Omarchy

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

Omarchy lives at https://github.com/omacom/omarchy. Route each request to the right place:

- **Verified bugs** -> GitHub issues. Issues are for validated bugs only, not support requests.
- **Feature ideas and suggestions** -> https://github.com/omacom/omarchy/discussions/categories/suggestions
- **Support and "is this a bug?" questions** -> the Discord community at https://omarchy.org/discord. Start here when the problem isn't clearly a bug in Omarchy itself.

## Is It Even Omarchy's Bug?

Be strict here. Omarchy is a configuration layer over Arch Linux, so a bug inside a third-party application — a file manager, a browser, a GNOME or Qt library — is almost always an upstream bug in **that** project, not in Omarchy.

Omarchy's sphere of control is roughly:

- the `omarchy-*` commands
- the Quickshell shell and its plugins
- the Hyprland and terminal configuration it ships
- its themes
- its install and migration scripts
- how it packages and configures what it installs

A bug in a program Omarchy merely installs is **not** an Omarchy bug unless Omarchy's own packaging or configuration is implicated. If it is not Omarchy's, say so and stop. Suggesting the right upstream project is useful; filing there yourself is not part of this.

## Three Conditions, All Required

1. **It is a verified bug in Omarchy's sphere**, established on evidence.
2. **The user has explicitly agreed.** Show them the exact title and body you propose, and wait for a yes. Never file unprompted.
3. **The machine can file it** — `gh auth status` must succeed. If `gh` is missing or unauthenticated, do not install or authenticate it. Say so, and hand the user the finished text to submit themselves.

## Gather the Details

The bug template asks for system details (CPU, GPU, Omarchy version), a description with steps to reproduce, and diagnostics:

```bash
kaizian version

# Generate the diagnostic log (also written to /tmp/omarchy-debug.log)
omarchy-debug --no-sudo --print

# Interactive variant: `omarchy-debug` offers to upload the log to
# logs.omarchy.org (expires after 24h) and prints a shareable URL to
# include in the issue.
```

**Capture the problem on screen.** A screenshot or short recording of the bug is often worth more than the description: `kaizian capture screenshot region`, or `kaizian screenrecord --fullscreen` and `kaizian screenrecord --stop-recording`. Keep recordings short and focused on the misbehavior. When the bug or feature is visual, attach the capture with `gh --attach` wherever you file, comment, or open a PR (below).

For screen-recording failures specifically, rerun with `OMARCHY_SCREENRECORD_DEBUG=true` and paste the contents of `$XDG_RUNTIME_DIR/omarchy-screenrecord.log` (or `${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/omarchy-screenrecord.log` without a session runtime directory).

## Search Before Filing

A duplicate issue costs a maintainer more time than no report at all.

```bash
gh search issues --repo omacom/omarchy "<program> <symptom>"
gh issue list --repo omacom/omarchy --state all --search "<distinctive words>"
```

Search on the program, the symptom, and distinctive details (an error message, a symbol from a backtrace) — not on the wording of the title you were about to write.

`gh search issues` accepts only `open` or `closed` for `--state`, and errors on anything else. Leaving it off searches both, which is what you want here.

Include **closed** issues. A matching issue closed as fixed, when the bug still reproduces on a current system, is a regression — and reporting that is worth far more than another duplicate.

## Adding to an Existing Report

If a plausible match comes back, read it properly first:

```bash
gh issue view <number> --repo omacom/omarchy --comments
```

Confirm it is genuinely the same failure. The same program misbehaving is not the same bug if the trigger or the cause differs.

If it is the same, add to that issue rather than opening a new one — but only when you have something the thread does not already contain: a different reproduction, a symbolized stack where it has none, a narrower trigger, a version where it regressed. A comment that only says the bug happens to you too is noise. If that is all you have, tell the user so and file nothing.

```bash
gh issue comment <number> --repo omacom/omarchy --body "..." [--attach './bug.png#What the bug looks like']
```

## Filing a New Issue

Only when the search turns up nothing that matches:

```bash
gh issue create --repo omacom/omarchy --title "..." --body "..." [--attach './bug.png#What the bug looks like']
```

Include what happened, what was expected, steps to reproduce, system details, and the debug log URL (or the log itself). For a visual problem, attach the screenshot or recording with `--attach` (repeat it for several files; alt text for an image goes after `#`, and a video has none).

## Signing

End the issue or comment with a line naming the model and agent harness that produced it, so a human reader knows it was machine-authored:

> Filed by \<model name\> via \<agent harness\>.

Use your actual model and harness names. If you are not certain of them, say so plainly rather than inventing a version string.

## Submitting a PR

Never develop against `/usr/share/omarchy`. Clone a working copy instead:

```bash
gh repo fork omacom/omarchy --clone
cd omarchy
```

Follow the repository's own `AGENTS.md` for style, testing, and commit conventions — it is the authority on contributions. Keep commits atomic, run `./test/all` before pushing, and open the PR with `gh pr create`. A PR that fixes a visual problem or adds a visual feature includes screenshots or a screencast of it, before and after when something changed, attached with `gh pr create --attach './before.png#Before' --attach './after.png#After'`.
