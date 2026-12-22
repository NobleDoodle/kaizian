#!/usr/bin/env python3
"""The menu walk's checklist: every System Menu row and Settings page, sorted by what
walking it means. Reads base/default/kaizian/kaizian-menu.jsonc and the page list in apps/settings/SettingsWindow.qml.

    tests/walk/inventory.py [--tsv]      (default: a summary; --tsv: one row per entry)

Classes (first match wins, on the row's id and action):
  submenu     opens rows below it            provider   filled in at runtime by the shell
  power       ends, suspends or locks the    remove     uninstalls something
              session (walked by hand)
  install     installs software              toggle     flips a setting (kaizian-toggle*, ...)
  launch      opens an app, panel or page    action     anything else that runs a command
  link        opens a URL
"""
import json, pathlib, re, sys

REPO = pathlib.Path(__file__).resolve().parents[2]
MENU = REPO / "base/default/kaizian/kaizian-menu.jsonc"
SETTINGS = REPO / "apps/settings/SettingsWindow.qml"


def load_jsonc(text):
    out, i, n, in_str = [], 0, len(text), False
    while i < n:                                   # strip // and /* */ outside strings
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\": out.append(text[i + 1]); i += 1
            elif c == '"': in_str = False
        elif c == '"': in_str = True; out.append(c)
        elif text.startswith("//", i): i = text.find("\n", i) - 1 if "\n" in text[i:] else n
        elif text.startswith("/*", i): i = text.find("*/", i) + 1
        else: out.append(c)
        i += 1
    return json.loads(re.sub(r",(\s*[}\]])", r"\1", "".join(out)))


def classify(rid, row, ids):
    action = str(row.get("action", ""))
    if "provider" in row and not action.startswith("kaizian-shell"): return "provider"
    if "target" in row: return "link"
    if not action: return "submenu" if any(i.startswith(rid + ".") for i in ids) else "provider"
    if re.search(r"systemctl (suspend|hibernate|hybrid-sleep|poweroff|reboot)|kaizian-system[ -](reboot|shutdown|firmware|logout|restart|lock|suspend|hibernate)|kaizian-launch-screensaver|\blogout\b", action): return "power"
    if rid.startswith("remove.") or re.search(r"\bkaizian-(pkg-drop|remove|uninstall)", action): return "remove"
    if rid.startswith("install.") or re.search(r"\bkaizian-(pkg-add|install)", action): return "install"
    if re.search(r"kaizian-toggle|\btoggle\b|kaizian-.*-(on|off|enable|disable)\b", action) or rid.startswith("trigger.toggle"): return "toggle"
    if re.search(r"kaizian-launch|kaizian-settings|kaizian-shell .* (summon|toggle|open)|xdg-open|kaizian-menu ", action): return "launch"
    return "action"


def main():
    menu = load_jsonc(MENU.read_text())
    ids = list(menu)
    rows = [(rid, classify(rid, r, ids), r.get("label", ""), r.get("when", ""), r.get("action", r.get("target", "")),
             r.get("checked", ""), r.get("disabled", "")) for rid, r in menu.items()]
    pages = sorted({p for group in re.findall(r"pages: \[([^\]]*)\]", SETTINGS.read_text())
                    for p in re.findall(r'"([a-z0-9.-]+)"', group)})
    if "--tsv" in sys.argv:
        print("id\tclass\tlabel\twhen\taction\tchecked\tdisabled")
        for r in rows: print("\t".join(str(x).replace("\t", " ") for x in r))
        for p in pages: print(f"settings.{p}\tsettings-page\t{p}\t\tkaizian-settings {p}\t\t")
        return
    counts = {}
    for _, c, *_ in rows: counts[c] = counts.get(c, 0) + 1
    print(f"{len(rows)} menu rows: " + ", ".join(f"{v} {k}" for k, v in sorted(counts.items(), key=lambda x: -x[1])))
    print(f"{len(pages)} Settings pages: " + ", ".join(pages))
    print(f"{sum(1 for r in rows if r[3])} rows have a 'when' condition")


if __name__ == "__main__":
    main()
