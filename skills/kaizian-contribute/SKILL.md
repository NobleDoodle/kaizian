---
name: kaizian-contribute
description: >
  Report a Kaizian bug, suggest a feature, or submit a fix to Kaizian (github.com/NobleDoodle/kaizian): deciding whether it is Kaizian's bug at all or Debian's or an application's, where it belongs (issue, private security advisory, another project), gathering a scrubbed debug report and a capture, searching for duplicates, getting the user's go-ahead, filing or commenting with gh, and opening a pull request against dev. Triggers: report a bug, file an issue, is this a Kaizian bug, feature request, suggestion, contribute, submit a fix, open a PR.
---

# Contributing to Kaizian

Kaizian lives at https://github.com/NobleDoodle/kaizian. Route each request to the right place:

- **Verified bugs** -> GitHub issues, with the bug template (`gh issue create` fills the same fields).
- **Feature ideas** -> GitHub issues, with the feature template. Read `ROADMAP.md` first: an idea
  already planned is a comment on the plan's issue, not a new one.
- **Security problems** -> never a public issue. Hand the user the private report form,
  https://github.com/NobleDoodle/kaizian/security/advisories/new (see `SECURITY.md`).

## Is It Even Kaizian's Bug?

Be strict here. Kaizian is a desktop built from Debian 13's packages, so a bug inside a
program it merely installs is almost always that program's or Debian's.

Kaizian's sphere of control:

- the `kaizian` / `kaizian` commands and everything in `/usr/share/kaizian` and `/usr/share/kaizian`
- the shell, its plugins (Buoybar, Pocket, kaizian-runner, Lockscreen Settings, Theme Sync,
  Workspaces), Settings and Welcome
- the Hyprland, terminal and application configuration it ships, and its themes
- the installer, the boot (Limine, Plymouth, greetd), snapshots (apt-snapper,
  limine-snapper-sync, Factory Restore), updates (`kaizian update`) and the package catalog
- the packages it builds itself (`kaizian-hyprbars`, the extras)

A version Kaizian picked counts as Kaizian's too: a QML type missing from Qt 6.8 or a
Hyprland 0.55 call that does not exist is Kaizian's to work around.

**Not Kaizian's:** a bug inside a Debian package or a third-party application, unrelated to
how Kaizian configures it. Say so, name the project (Debian's tracker is
`reportbug <package>` / https://bugs.debian.org), and stop. Filing there yourself is not part
of this.

## Three Conditions, All Required

1. **It is a verified bug in Kaizian's sphere**, established on evidence.
2. **The user has explicitly agreed.** Show them the exact title and body you propose, and
   wait for a yes. Never file unprompted.
3. **The machine can file it** — `gh auth status` must succeed. If `gh` is missing or
   unauthenticated, do not install or authenticate it. Say so, write the finished report to
   `~/kaizian-bug-<YYYY-MM-DD>-<short-name>.md`, and tell the user where it is.

## Gather the Details

The bug template asks for the component, the Kaizian version, what happened, steps to
reproduce, and diagnostics:

```bash
kaizian version
kaizian-debug --no-sudo --print     # a scrubbed report: no names, host, addresses, Wi-Fi names or serials; nothing is uploaded
```

Read the report before it goes anywhere: the scrubbing is thorough, not perfect. Leave out
anything personal it missed.

**Capture the problem on screen.** A screenshot or a short recording is often worth more than
the description: `kaizian capture screenshot region`, or `kaizian screenrecord --fullscreen`
and `kaizian screenrecord --stop-recording`. Keep recordings short and on the misbehavior, and
check that nothing private is on screen. Attach them with `gh --attach` (below).

For screen-recording failures, rerun with `KAIZIAN_SCREENRECORD_DEBUG=true` and include
`$XDG_RUNTIME_DIR/kaizian-screenrecord.log`.

## Search Before Filing

A duplicate costs a maintainer more time than no report at all.

```bash
gh search issues --repo NobleDoodle/kaizian "<program> <symptom>"
gh issue list --repo NobleDoodle/kaizian --state all --search "<distinctive words>"
```

Search on the program, the symptom and distinctive details (an error message, a symbol from a
backtrace), not on the title you were about to write. `gh search issues` takes only `open` or
`closed` for `--state`; leaving it off searches both, which is what you want.

Include **closed** issues: one closed as fixed that still reproduces on a current system is a
regression, and worth far more than another duplicate.

## Adding to an Existing Report

Read a plausible match properly first:

```bash
gh issue view <number> --repo NobleDoodle/kaizian --comments
```

The same program misbehaving is not the same bug if the trigger or the cause differs. If it
is the same, comment only with something the thread lacks: a different reproduction, a
symbolized stack, a narrower trigger, the version where it regressed. "It happens to me too"
is noise; tell the user so and file nothing.

```bash
gh issue comment <number> --repo NobleDoodle/kaizian --body "..." [--attach './bug.png#What the bug looks like']
```

## Filing a New Issue

Only when the search turns up nothing that matches:

```bash
gh issue create --repo NobleDoodle/kaizian --title "..." --body "..." [--attach './bug.png#What the bug looks like']
```

Include the component, what happened, what was expected, steps to reproduce, the Kaizian
version and the scrubbed debug report (or the part of it that matters). Repeat `--attach` for
several files; alt text for an image goes after `#`.

## Signing

End the issue or comment with a line naming the model and agent harness that produced it, so
a human reader knows it was machine-authored:

> Filed by \<model name\> via \<agent harness\>.

Use your actual model and harness names. If you are not certain of them, say so plainly
rather than inventing a version string.

## Submitting a PR

Never develop against `/usr/share/kaizian` or `/usr/share/kaizian`. Clone a working copy:

```bash
gh repo fork NobleDoodle/kaizian --clone
cd kaizian
git switch dev            # pull requests target dev
```

Follow `CONTRIBUTING.md`: test in scratch `HOME`/XDG folders and throwaway VMs (never the
running desktop), cap container memory, American English, and nothing personal in code,
tests or commits. Run `tests/menu-settings-audit.sh` and `apps/settings/tests/run.sh` before
pushing (the audit also fails if a change adds an Omarchy name or an Arch tool), and open the
PR with `gh pr create --base dev`. A PR that changes something visual includes screenshots or
a screencast, before and after, attached with
`gh pr create --attach './before.png#Before' --attach './after.png#After'`.
