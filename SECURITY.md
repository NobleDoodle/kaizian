# Security Policy

## Supported Versions

Security fixes target the `stable` release baseline (`main` / `stable`) and the active `test` and `dev` branches. Please verify that the issue still occurs on the current baseline before reporting.

## Reporting a Vulnerability

Please do **not** open a public issue for a security problem. Report it privately through GitHub's
[private vulnerability reporting](https://github.com/NobleDoodle/kaizian/security/advisories/new)
instead. Only you and the maintainer can see the report — no public email or personal contact is required.

Please include:

- What the issue is and what an attacker or unprivileged process could do with it.
- Steps or a minimal proof of concept to reproduce it.
- Your Kaizian build (`cat /etc/kaizian/image`), kernel (`uname -r`), and the affected component or package version (`dpkg-query -W <pkg>` if applicable).

Replies happen directly inside the private advisory thread. Once a fix is released, the advisory is published and you are credited only if you wish to be — anonymous reports and anonymous credit are both fully supported.

## Scope

Kaizian spans the live installer, Debian 13 system assembly, desktop shell plugins, and package installers. Issues worth reporting include:

- Privilege escalation or unsafe root actions in `install.sh`, `chroot/`, `sudoers` rules, polkit policies, `apt-snapper`, `limine-snapper-sync`, `kaizian-browser-wrap`, or package/vendor-repository installers (`pkg/`).
- Command or argument injection through theme names, palette files, desktop entries, filenames, IPC handlers (`kaizian-settings`, `kaizian-welcome`, `kaizian-layout`, shell plugins), or Theme Sync (`org.kaizian.theme-sync`) hooks.
- File writes, deletions, or symlink traversal outside documented user/state paths (especially across Theme Sync, `kaizian-settings`, `kaizian-welcome`, and `kaizian-layout`).
- Bypasses of pinned SHA-256 digests, GPG key fingerprint checks (`pkg/repos/`, `pkg/install/`), or container build sandboxes (`extras/build.sh`).
- Lockscreen (`org.kaizian.lockscreen`) or input handling bugs that bypass authentication, crash the shell, hang, or exhaust memory without bound.

Vulnerabilities strictly inside upstream Debian packages, the Linux kernel, Hyprland, Quickshell, or third-party applications belong to those upstream projects unless introduced by Kaizian's packaging, patches, or configuration.
