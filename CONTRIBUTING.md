# Contributing to Kaizian

Thank you for helping improve **Kaizian** — an approachable, configurable Hyprland desktop built on Debian 13 (trixie) with *"your choice, not chef's choice"* at its core.

Before opening an issue or pull request, please read our [Code of Conduct](CODE_OF_CONDUCT.md) and review the [Roadmap](ROADMAP.md) to see current priorities and scope. For security vulnerabilities, do **not** open a public issue — report privately via [SECURITY.md](SECURITY.md).

---

## Project Scope & Principles

- **Your choice, not chef's choice**: Sensible defaults out of the box, with clean, reversible selectors across Welcome, Settings, and CLI (`kaizian default ...`, `kaizian-layout`, `kaizian ai`).
- **Debian-first packaging**: Resolve dependencies in strict order:
  1. Debian `trixie` main/contrib/non-free
  2. `trixie-backports`
  3. Signed vendor `apt` repositories (with pinned key fingerprints)
  4. Digest-verified upstream releases
  5. Reproducible container source builds (memory-capped) as a last resort
- **Focused app scope**: Unmigrated upstream apps marked `dropped` in `packages/` are intentionally excluded so Kaizian stays lean.
- **Post-1.0 stability**: Kaizian aims for a pinned, reliable Hyprland/Quickshell baseline on `stable` that receives security patches and critical bugfixes rather than churn for its own sake. New features may still be requested after 1.0, subject to strict scrutiny (see below).
- **American English** across documentation, UI strings, and commit messages.

### Post-1.0 Feature Request Policy

While the `1.0` `stable` baseline stays focused on security patches and critical bugfixes, **new feature requests remain welcome after 1.0** for `dev` and future releases. Every post-1.0 proposal is held to **heavy scrutiny** against four requirements:

1. **Measurable UX improvement without breaking foundations:** It must clearly improve the overall user experience and fit Kaizian's core design rather than breaking from the project's foundations.
2. **Configurable and straightforward operations:** It must keep system operations configurable, reversible, and straightforward (*"your choice, not chef's choice"*), without adding opaque complexity.
3. **No unnecessary bloat or stability risk:** It must not introduce unnecessary bloat or anything that jeopardizes system stability.
4. **Mature, well-supported software:** It must not add immature projects or immature, poorly supported AI-coded applications. AI-coded applications are **not automatically denied**, but they will be closely scrutinized for maturity, reliability, maintainability, and ongoing support.

---

## Development Setup & Safety Rules

1. **Test in isolation — never against a live desktop session**:
   - Use temporary `HOME` and XDG directories (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`, `XDG_RUNTIME_DIR`) when testing scripts, Theme Sync, or QML views.
   - Run offscreen QML/render checks with `QT_QPA_PLATFORM=offscreen` or headless Wayland (`WLR_BACKENDS=headless WLR_RENDERER=pixman`).
2. **Always cap container memory**:
   - Container builds (`extras/build.sh`, `debs/build.sh`, `image/build.sh`, `iso/build.sh`) must set `--memory` / `--memory-swap` limits so heavy compiles never exhaust host RAM.
3. **Never write personal names, local LAN IPs, or credentials** into code, comments, tests, or commit messages.
4. **Preserve existing comments and licensing notices**:
   - Keep `NOTICE` and `LICENSE` accurate whenever adding or adapting upstream code, plugins, or icons.

---

## Checks & Testing

Run the relevant checks before submitting a pull request:

```bash
# Shell syntax check on modified scripts
bash -n <file>

# Theme Sync plugin checks
make -C plugins/org.kaizian.theme-sync check

# Verify every mapped Debian package resolves in trixie / trixie-backports
tests/check-packages.sh

# Smoke-test built extras headless in a clean Debian 13 container
tests/extras-smoke.sh

# Build Kaizian's .deb packages, then load the plugin into a nested, headless Hyprland
debs/build.sh && tests/debs-smoke.sh

# Verify package layer mapping & installers (Podman + Debian 13)
tests/pkg-layer.sh

# The ISO check: an offline install in a VM (requires KVM + QEMU)
tests/vm-test.sh --iso out/kaizian-*.iso
```

Check a change to the desktop by hand on real hardware: a spare machine with the ISO
installed, `KAIZIAN_LIVE=user@host tests/live-apply.sh <stage>` to apply this checkout there
(it takes a Snapper snapshot first), and the menu and Settings walk in `tests/walk/`.

If you edit QML, check formatting/parsing with Qt 6.8's `qmlformat` (`qt6-declarative-dev-tools`) and avoid Qt 6.9+-only APIs (such as `RectangularShadow` or local variables named `native`).

---

## Branch & Release Channels

Kaizian tracks three primary branches that mirror its APT release channels:

- **`dev`** *(default PR target)* — active development and new features (`trixie-kaizian-dev`).
- **`test`** — staging and integration verification before promotion (`trixie-kaizian-test`).
- **`main`** *(stable)* — frozen release baselines receiving security patches and critical bugfixes only (`trixie-kaizian-stable` + `trixie-kaizian-security`).

---

## Pull Request & Commit Guidelines

- Keep commits focused and self-contained with clear imperative subjects and concise explanations of **why** a change was made.
- Explain what you tested, on which environment (VM, container, or hardware), and any limitations of your test run.
- Follow the [Pull Request Template](.github/PULL_REQUEST_TEMPLATE.md) checklist.
