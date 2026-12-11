#!/usr/bin/env python3
# Part of Kaizian Settings (Kaizian). Called by lib/hypr.sh; not run on its own.
#
# Writes one Hyprland option into the user's own config files instead of a
# generated override file, so their files stay the single source of truth.
#
#   hypr_user.py put     <hypr_dir> <keyword> <lua-literal>
#   hypr_user.py restore <hypr_dir> <keyword> <lua-literal-or-empty>
#   hypr_user.py animations <hypr_dir> <kaizian looknfeel.lua>
#
# put: the last active assignment of the option in their files (the one
# Hyprland ends up using) has its value replaced where it stands, comment and
# all. An option none of their files sets goes into a marked block at the end
# of input.lua (input:*) or looknfeel.lua (everything else).
#
# restore: the option leaves the marked block; a line edited in place gets the
# original value back.
#
# Prints a JSON object {path: new content} of the files that changed. Nothing
# is written here: the caller writes, backs up and validates.

import json
import os
import re
import sys

BEGIN = "-- >>> omacontrol settings >>>"
END = "-- <<< omacontrol settings <<<"
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def load_order(hypr_dir):
    """Their files in the order hyprland.lua requires them."""
    main = os.path.join(hypr_dir, "hyprland.lua")
    try:
        text = open(main, encoding="utf-8").read()
    except OSError:
        return []
    files = []
    for line in text.splitlines():
        code = line.split("--", 1)[0]
        m = re.search(r"""require\s*\(?\s*["']hypr\.([A-Za-z0-9_.-]+)["']""", code)
        if not m or m.group(1) == "omacontrol":
            continue
        path = os.path.join(hypr_dir, m.group(1).replace(".", "/") + ".lua")
        if os.path.isfile(path):
            files.append(path)
    return files


def block_span(text):
    b = text.find(BEGIN)
    if b < 0:
        return None
    e = text.find(END, b)
    if e < 0:
        return None
    e = text.find("\n", e)
    return (b, len(text) if e < 0 else e + 1)


def assignments(text):
    """Every `key = value` inside an hl.config table, as (path, start, end)
    of the value text. Strings and comments are skipped; nesting is tracked
    by the key each `{` was opened under."""
    out = []
    stack = []  # names of open tables; "@config" for hl.config({, None otherwise
    i, n = 0, len(text)
    pending_key = None  # key whose `=` we just passed, awaiting its value
    while i < n:
        c = text[i]
        if text.startswith("--", i):
            if text.startswith("--[[", i):
                j = text.find("]]", i)
                i = n if j < 0 else j + 2
            else:
                j = text.find("\n", i)
                i = n if j < 0 else j
            continue
        if c in "\"'":
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == "\\" else 1
            i = j + 1
            continue
        if c == "{":
            if pending_key is not None:
                stack.append(pending_key)
                pending_key = None
            elif re.search(r"hl\.config\s*\(\s*$", text[max(0, i - 40):i]):
                stack.append("@config")
            else:
                stack.append(None)
            i += 1
            continue
        if c == "}":
            if stack:
                stack.pop()
            pending_key = None
            i += 1
            continue
        m = IDENT.match(text, i)
        if m and (i == 0 or not (text[i - 1].isalnum() or text[i - 1] in "_.")):
            key = m.group(0)
            j = m.end()
            while j < n and text[j] in " \t":
                j += 1
            if j < n and text[j] == "=" and text[j + 1:j + 2] != "=":
                j += 1
                while j < n and text[j] in " \t":
                    j += 1
                if j < n and text[j] == "{":
                    pending_key = key
                    i = j
                    continue
                if "@config" in stack:
                    k = stack.index("@config")
                    names = stack[k + 1:]
                    if None not in names:
                        start = j
                        end = value_end(text, j)
                        out.append((names + [key], start, end))
                        i = end
                        continue
            i = m.end()
            continue
        i += 1
    return out


def value_end(text, i):
    """End of a scalar value: the next , } newline or comment, outside strings."""
    n = len(text)
    while i < n:
        c = text[i]
        if c in "\"'":
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == "\\" else 1
            i = j + 1
            continue
        if c in ",}\n" or text.startswith("--", i):
            break
        i += 1
    while i > 0 and text[i - 1] in " \t":
        i -= 1
    return i


def find_last(files, contents, path):
    hit = None
    for f in files:
        text = contents[f]
        span = block_span(text)
        for p, s, e in assignments(text):
            if p != path:
                continue
            if span and span[0] <= s < span[1]:
                continue
            hit = (f, s, e)
    return hit


def block_entries(text):
    span = block_span(text)
    if not span:
        return []
    body = text[span[0]:span[1]]
    return [(p, body[s:e]) for p, s, e in assignments(body)]


def render_block(entries):
    tree = {}
    for path, value in entries:
        node = tree
        for part in path[:-1]:
            node = node.setdefault(part, {})
        node[path[-1]] = value

    def render(node, indent):
        lines = []
        for k, v in node.items():
            if isinstance(v, dict):
                lines.append(f"{indent}{k} = {{")
                lines.extend(render(v, indent + "  "))
                lines.append(f"{indent}}},")
            else:
                lines.append(f"{indent}{k} = {v},")
        return lines

    out = [BEGIN,
           "-- Set from Kaizian Settings. Edit or move these freely: Kaizian Settings reads",
           "-- the live value and changes it wherever it is set.",
           "hl.config({"]
    out += render(tree, "  ")
    out += ["})", END]
    return "\n".join(out) + "\n"


def set_block(text, path, value):
    entries = [(p, v) for p, v in block_entries(text) if p != path]
    if value is not None:
        entries.append((path, value))
    span = block_span(text)
    new = render_block(entries) if entries else ""
    if span:
        before, after = text[:span[0]], text[span[1]:]
        if not entries:
            before = before.rstrip("\n") + "\n" if before.strip() else ""
        return before + new + after
    if not entries:
        return text
    if text and not text.endswith("\n"):
        text += "\n"
    return text + "\n" + new


def animations(hypr_dir, default):
    """The animation set in force: Kaizian's, then each of their files in
    load order, the last line for a leaf winning, in first-seen order."""
    found = {}
    sources = [default] + load_order(hypr_dir)
    for f in sources:
        try:
            text = open(f, encoding="utf-8").read()
        except OSError:
            continue
        for line in text.splitlines():
            code = line.split("--", 1)[0]
            for m in re.finditer(r"hl\.animation\(\{[^}]*\}\)", code):
                leaf = re.search(r"""leaf\s*=\s*["']([^"']+)["']""", m.group(0))
                if leaf:
                    found[leaf.group(1)] = m.group(0)
    for line in found.values():
        print(line)


def main():
    if sys.argv[1] == "animations":
        animations(sys.argv[2], sys.argv[3])
        return
    mode, hypr_dir, keyword, literal = sys.argv[1:5]
    path = keyword.split(":")
    files = load_order(hypr_dir)
    contents = {f: open(f, encoding="utf-8").read() for f in files}
    target_name = "input.lua" if path[0] == "input" else "looknfeel.lua"
    target = os.path.join(hypr_dir, target_name)
    if target not in contents:
        contents[target] = open(target, encoding="utf-8").read() if os.path.isfile(target) else ""
        files.append(target)
    changed = {}

    def edit(f, text):
        contents[f] = text
        changed[f] = text

    hit = find_last(files, contents, path)
    if mode == "put":
        if hit:
            f, s, e = hit
            text = contents[f]
            if text[s:e] != literal:
                edit(f, text[:s] + literal + text[e:])
            for g in files:
                if block_span(contents[g]) and any(p == path for p, _ in block_entries(contents[g])):
                    edit(g, set_block(contents[g], path, None))
        else:
            edit(target, set_block(contents[target], path, literal))
    elif mode == "restore":
        for g in files:
            if block_span(contents[g]) and any(p == path for p, _ in block_entries(contents[g])):
                edit(g, set_block(contents[g], path, None))
        if hit and literal:
            f, s, e = hit
            text = contents[f]
            if text[s:e] != literal:
                edit(f, text[:s] + literal + text[e:])
    else:
        sys.exit(f"unknown mode {mode}")

    print(json.dumps(changed))


if __name__ == "__main__":
    main()
