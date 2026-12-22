#!/usr/bin/env bash
# The language catalogs (base/default/i18n/<code>/{cli,menu,shell,keybindings,lockscreen}.json):
#   - every locale has exactly the English keys (a menu row, exactly its fields), no more, no less;
#   - a string is a non-empty string where English has one; a plural is an object of CLDR forms
#     (zero, one, two, few, many, other) with "other" in it, where English has one;
#   - every %N placeholder of the English string is in the translation, and no other;
#   - a package or command name (qml6-..., qt6-..., kaizian-...) stays as English writes it;
#   - every cli.json key is named somewhere outside the catalogs (no dead strings).
#   tests/i18n.sh               every locale
#   tests/i18n.sh de fr ...     only those locales (the English checks are skipped)
# Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$REPO" || exit 1
python3 -I - "$REPO" "$@" <<'PY'
import json, os, re, subprocess, sys

repo, only = sys.argv[1], sys.argv[2:]
root = os.path.join(repo, "base/default/i18n")
catalogs = ["cli", "menu", "shell", "keybindings", "lockscreen"]
forms = {"zero", "one", "two", "few", "many", "other"}
problems = []


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def entries(data, catalog):
    """{key: value}; a menu row's fields are keys of their own (row.field)."""
    out = {}
    for key, value in data.items():
        if catalog == "menu" and isinstance(value, dict):
            for field, text in value.items():
                out[key + "." + field] = text
        else:
            out[key] = value
    return out


def placeholders(text):
    return set(re.findall(r"%\d", text))


def names(text):
    """Package and command names, which stay as they are in every language."""
    return set(re.findall(r"\b(?:qml6|qt6|kaizian)-[a-z0-9-]*[a-z0-9]", text))


english = {c: entries(load(os.path.join(root, "en", c + ".json")), c) for c in catalogs}
locales = sorted(d for d in os.listdir(root) if os.path.isdir(os.path.join(root, d)) and d != "en")
for code in only:
    if code not in locales:
        problems.append(f"{code}: no such locale")
checked = [c for c in locales if not only or c in only]

for code in checked:
    for catalog in catalogs:
        path = os.path.join(root, code, catalog + ".json")
        if not os.path.exists(path):
            problems.append(f"{code}/{catalog}.json: missing")
            continue
        try:
            data = entries(load(path), catalog)
        except (ValueError, OSError) as error:
            problems.append(f"{code}/{catalog}.json: does not parse: {error}")
            continue
        en = english[catalog]
        for key in sorted(set(en) - set(data)):
            problems.append(f"{code}/{catalog}.json: missing {key!r}")
        for key in sorted(set(data) - set(en)):
            problems.append(f"{code}/{catalog}.json: not in English: {key!r}")
        for key in sorted(set(en) & set(data)):
            source, text = en[key], data[key]
            where = f"{code}/{catalog}.json {key!r}"
            if isinstance(source, dict):
                if not isinstance(text, dict) or "other" not in text or set(text) - forms:
                    problems.append(f"{where}: a plural needs CLDR forms with 'other'")
                    continue
                wanted = set().union(*(placeholders(s) for s in source.values()))
                for form, value in text.items():
                    if not isinstance(value, str) or not value.strip():
                        problems.append(f"{where}[{form}]: empty")
                    elif placeholders(value) - wanted:
                        problems.append(f"{where}[{form}]: placeholders {sorted(placeholders(value))}, English has {sorted(wanted)}")
                if placeholders(text["other"]) != placeholders(source.get("other", "")):
                    problems.append(f"{where}[other]: placeholders differ from English")
            else:
                if not isinstance(text, str) or not text.strip():
                    problems.append(f"{where}: empty or not a string")
                elif placeholders(text) != placeholders(source):
                    problems.append(f"{where}: placeholders {sorted(placeholders(text))}, English has {sorted(placeholders(source))}")
                elif names(source) - names(text):
                    problems.append(f"{where}: names {sorted(names(source) - names(text))} changed or missing")

if not only:
    # Every cli.json key is named outside the catalogs: by kaizian-i18n callers, which spell
    # their keys out (kaizian-live-session and the layout default build theirs from parts
    # that are spelled out too).
    files = subprocess.run(["git", "ls-files"], capture_output=True, text=True, cwd=repo).stdout.split("\n")
    text = []
    for f in files:
        if not f or f.startswith("base/default/i18n/") or not re.search(r"(^|/)[^.]*$|\.(sh|py|qml|js|mjs|lua|jsonc?|html|desktop|in)$", f):
            continue
        try:
            with open(os.path.join(repo, f), encoding="utf-8", errors="ignore") as fh:
                text.append(fh.read())
        except OSError:
            pass
    blob = "\n".join(text)
    for key in english["cli"]:
        if key not in blob:
            problems.append(f"en/cli.json: {key!r} is named by nothing outside the catalogs")

for line in problems[:200]:
    print("FAIL  " + line, file=sys.stderr)
if len(problems) > 200:
    print(f"      ... and {len(problems) - 200} more", file=sys.stderr)
print(f"i18n: {len(checked)} locale(s), {len(problems)} finding(s)")
sys.exit(1 if problems else 0)
PY
