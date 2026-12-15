#!/usr/bin/env bash
# Every IPC handler in the shell and its plugins deregisters while its QML context still exists.
# Quickshell 0.3.0 deregisters a handler in its destructor only if it can still find that
# context; a widget that outlives the bar that made it has lost it, so the freed handler stayed
# registered and the next `qs ipc` call to its target crashed the shell (the 2G walk on the
# test laptop, trigger.share.clipboard). ShellIpc disables itself in Component.onDestruction;
# a plugin's own IpcHandler must do the same. Retire with Quickshell 0.3.2 (ROADMAP 6.4).
#
#   tests/ipc-handlers.sh        exits 1 and names each handler that does not
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

python3 -I - <<'PY'
import pathlib, re, sys

bad = []
roots = [pathlib.Path("base/shell"), pathlib.Path("plugins")]
for path in sorted(p for r in roots for p in r.rglob("*.qml") if "tests" not in p.parts):
    text = path.read_text(encoding="utf-8")
    for m in re.finditer(r"^([ \t]*)(IpcHandler|ShellIpc) \{", text, re.M):
        if m.group(2) == "ShellIpc":
            continue                      # ShellIpc.qml itself is checked below
        depth, i = 1, m.end()
        while depth and i < len(text):
            depth += (text[i] == "{") - (text[i] == "}")
            i += 1
        block = text[m.start():i]
        line = text.count("\n", 0, m.start()) + 1
        if re.search(r"^\s*enabled:\s*false\s*$", block, re.M):
            continue                      # never registered (IpcRegistry's bare handler)
        if not re.search(r"Component\.onDestruction:[^\n]*enabled = false|Component\.onDestruction:\s*\{[^}]*enabled = false", block):
            bad.append(f"{path}:{line}")

shell_ipc = pathlib.Path("base/shell/Commons/ShellIpc.qml").read_text(encoding="utf-8")
if not re.search(r"Component\.onDestruction:\s*\{[^}]*handler\.enabled = false", shell_ipc):
    bad.append("base/shell/Commons/ShellIpc.qml: does not disable itself on destruction")

for b in bad:
    print(f"FAIL {b}: IpcHandler without `Component.onDestruction: enabled = false`")
print(f"ipc-handlers: {'all deregister on destruction' if not bad else f'{len(bad)} do not'}")
sys.exit(1 if bad else 0)
PY
