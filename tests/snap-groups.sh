#!/usr/bin/env bash
# tests/snap-groups.sh: the geometry of snap groups' shared edges, twice: kaizian-hyprbars'
# snapGroupGeometry.hpp (taken from kaizian-zones-snap-groups.patch and built alone with the
# host's C++ compiler), which moves an edge dragged with the mouse, and kaizian-zones' own
# functions (flush, shared_line, clamp_shift, apply_shift), which move it with the keys. Both
# answer the same cases: who sits on an edge, where it moves to, and how far it may go.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PATCH=$(ls "$REPO"/debs/recipes/hyprbars/patches/*/kaizian-zones-snap-groups.patch)
T=$(mktemp -d) || exit 1
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$T"
trap 'rm -rf "$T"' EXIT

# The header, as the patch creates it.
awk '/^diff --git / { on = ($0 ~ /snapGroupGeometry\.hpp/); body = 0; next }
     on && /^@@/ { body = 1; next }
     on && body && /^\+/ { print substr($0, 2) }' "$PATCH" >"$T/snapGroupGeometry.hpp"
[[ -s $T/snapGroupGeometry.hpp ]] || { echo "FAIL  no snapGroupGeometry.hpp in $PATCH"; exit 1; }

# The driver: a case on stdin, the answer on stdout.
#   <n> <gapX> <gapY>, then n lines <x> <y> <w> <h> <min>, then
#   line <first> <second> <v|h> <shift>   or   point <x> <y> <shift>
cat >"$T/driver.cpp" <<'CPP'
#include "snapGroupGeometry.hpp"
#include <iostream>
#include <string>
int main() {
    size_t n; double gx, gy;
    std::cin >> n >> gx >> gy;
    std::vector<SnapGroups::SBox> boxes(n);
    std::vector<double> mins(n);
    for (size_t i = 0; i < n; ++i) std::cin >> boxes[i].x >> boxes[i].y >> boxes[i].w >> boxes[i].h >> mins[i];
    std::string op; std::cin >> op;
    std::optional<SnapGroups::SLine> line;
    double shift = 0;
    if (op == "line") {
        size_t a, b; std::string axis; std::cin >> a >> b >> axis >> shift;
        line = SnapGroups::sharedLine(boxes, a, b, axis == "v", gx, gy);
    } else {
        double px, py; std::cin >> px >> py >> shift;
        line = SnapGroups::lineAt(boxes, px, py, gx, gy);
    }
    if (!line) { std::cout << "none\n"; return 0; }
    auto list = [](const std::vector<size_t>& v) { std::string s; for (auto i : v) s += (s.empty() ? "" : ",") + std::to_string(i); return s; };
    const double s = SnapGroups::clampShift(boxes, *line, shift, mins);
    SnapGroups::applyShift(boxes, *line, s);
    std::cout << (line->vertical ? "v" : "h") << " before " << list(line->before) << " after " << list(line->after) << " shift " << s << " boxes";
    for (auto& b : boxes) std::cout << " " << b.x << "," << b.y << "," << b.w << "," << b.h;
    std::cout << "\n";
}
CPP
CXX=${CXX:-g++}
if ! command -v "$CXX" >/dev/null; then
  echo "skip  snap-groups (no $CXX)"; exit 0
fi
"$CXX" -std=c++23 -Wall -Wextra -Werror -I"$T" -o "$T/driver" "$T/driver.cpp" || { echo "FAIL  snapGroupGeometry.hpp does not build alone"; exit 1; }

python3 - "$REPO/bin/kaizian-zones" "$T/driver" <<'PY'
import ast, subprocess, sys

# kaizian-zones' geometry functions, lifted from its embedded Python without running it.
text = open(sys.argv[1], encoding="utf-8").read()
source = text.split("<<'PY'\n", 1)[1].rsplit("\nPY", 1)[0]
tree = ast.parse(source)
wanted = {"_axis", "flush", "shared_line", "clamp_shift", "apply_shift"}
keep = [n for n in tree.body if (isinstance(n, ast.FunctionDef) and n.name in wanted)
        or (isinstance(n, ast.Assign) and any(getattr(t, "id", "") == "TOLERANCE" for t in n.targets))]
zones = {}
exec(compile(ast.Module(body=keep, type_ignores=[]), "kaizian-zones", "exec"), zones)
driver = sys.argv[2]

def num(v):
    return str(int(v)) if float(v).is_integer() else str(v)

def by_driver(boxes, gaps, mins, op):
    lines = [f"{len(boxes)} {gaps[0]} {gaps[1]}"] + [f"{x} {y} {w} {h} {m}" for (x, y, w, h), m in zip(boxes, mins)]
    lines.append(" ".join(str(v) for v in op))
    return subprocess.run([driver], input="\n".join(lines) + "\n", text=True, capture_output=True, check=True).stdout.strip()

def by_zones(boxes, gaps, mins, op):
    _, a, b, axis, shift = op
    keyed = {f"{i:02d}": {"x": x, "y": y, "width": w, "height": h} for i, (x, y, w, h) in enumerate(boxes)}
    ax = "x" if axis == "v" else "y"
    before, after = zones["shared_line"](keyed, f"{a:02d}", f"{b:02d}", ax, {"x": gaps[0], "y": gaps[1]})
    minimum = {f"{i:02d}": m for i, m in enumerate(mins)}
    s = zones["clamp_shift"](keyed, before, after, ax, shift, minimum)
    zones["apply_shift"](keyed, before, after, ax, s)
    out = [axis, "before", ",".join(str(int(k)) for k in before), "after", ",".join(str(int(k)) for k in after), "shift", num(s), "boxes"]
    out += [",".join(num(keyed[k][f]) for f in ("x", "y", "width", "height")) for k in sorted(keyed)]
    return " ".join(out)

GAPS = (14, 44)          # side by side: 2 x 5 inner gap + 2 x 2 border; one above the other: + a 30 px bar
L, R = (12, 78, 941, 990), (967, 78, 941, 990)
TL, TR, BL, BR = (12, 78, 941, 473), (967, 78, 941, 473), (12, 595, 941, 473), (967, 595, 941, 473)
W, H = 200, 150

# (what, boxes, mins, op, expected); an op "line" runs through both, "point" (a press: where the
# mouse finds an edge) through the plugin's alone.
cases = [
    ("halves: the right half is on the left one's edge; 100 px left",
     [L, R], [W, W], ("line", 0, 1, "v", -100), "v before 0 after 1 shift -100 boxes 12,78,841,990 867,78,1041,990"),
    ("halves: no further than leaves 200 px",
     [L, R], [W, W], ("line", 0, 1, "v", -900), "v before 0 after 1 shift -741 boxes 12,78,200,990 226,78,1682,990"),
    ("halves: the right one's minimum the other way",
     [L, R], [W, 1000], ("line", 0, 1, "v", 100), "v before 0 after 1 shift -0 boxes 12,78,941,990 967,78,941,990"),
    ("a window already under its minimum: the edge does not move, nor back",
     [(12, 78, 150, 990), (176, 78, 1732, 990)], [W, W], ("line", 0, 1, "v", -50), "v before 0 after 1 shift 0 boxes 12,78,150,990 176,78,1732,990"),
    ("quarters: the edge between the columns runs down the screen, all four on it",
     [TL, TR, BL, BR], [W] * 4, ("line", 0, 1, "v", 100), "v before 0,2 after 1,3 shift 100 boxes 12,78,1041,473 1067,78,841,473 12,595,1041,473 1067,595,841,473"),
    ("quarters: the edge between the rows too, upward",
     [TL, TR, BL, BR], [H] * 4, ("line", 0, 2, "h", -400), "h before 0,1 after 2,3 shift -323 boxes 12,78,941,150 967,78,941,150 12,272,941,796 967,272,941,796"),
    ("one and two: the left half against both on the right",
     [L, TR, BR], [W] * 3, ("line", 0, 1, "v", 50), "v before 0 after 1,2 shift 50 boxes 12,78,991,990 1017,78,891,473 1017,595,891,473"),
    ("one and two: the edge between the two on the right is theirs alone",
     [L, TR, BR], [H] * 3, ("line", 1, 2, "h", 60), "h before 1 after 2 shift 60 boxes 12,78,941,990 967,78,941,533 967,655,941,413"),
    ("a window off the edge stays put",
     [L, R, (1000, 300, 600, 400)], [W] * 3, ("line", 0, 1, "v", 30), "v before 0 after 1 shift 30 boxes 12,78,971,990 997,78,911,990 1000,300,600,400"),
    ("an edge broken by a wide gap stops there",
     [(12, 78, 941, 300), (967, 78, 941, 300), (12, 700, 941, 300), (967, 700, 941, 300)], [W] * 4, ("line", 0, 1, "v", 10),
     "v before 0 after 1 shift 10 boxes 12,78,951,300 977,78,931,300 12,700,941,300 967,700,941,300"),
    ("a press in the gap between the halves takes their edge",
     [L, R], [W, W], ("point", 960, 500, 20), "v before 0 after 1 shift 20 boxes 12,78,961,990 987,78,921,990"),
    ("a press inside a window is not on an edge",
     [L, R], [W, W], ("point", 900, 500, 20), "none"),
    ("a press above both windows' stretch is not on their edge",
     [L, (967, 300, 941, 300)], [W, W], ("point", 960, 200, 20), "none"),
    ("a press between the rows of quarters takes the row edge",
     [TL, TR, BL, BR], [H] * 4, ("point", 500, 573, 10), "h before 0,1 after 2,3 shift 10 boxes 12,78,941,483 967,78,941,483 12,605,941,463 967,605,941,463"),
    ("where the edges cross, neither",
     [TL, TR, BL, BR], [H] * 4, ("point", 960, 573, 10), "none"),
    ("no gap at all: within 4 px of the edge",
     [(0, 0, 500, 500), (500, 0, 500, 500)], [W, W], ("point", 503, 100, -10), "v before 0 after 1 shift -10 boxes 0,0,490,500 490,0,510,500"),
]

count = fails = 0
def check(what, expected, got):
    global count, fails
    count += 1
    if expected == got:
        print(f"ok    {what}")
    else:
        fails += 1
        print(f"FAIL  {what}\n      expected: {expected}\n      got:      {got}")

for what, boxes, mins, op, expected in cases:
    check(f"{what} (plugin)", expected.replace("shift -0 ", "shift 0 "), by_driver(boxes, GAPS, mins, op).replace("shift -0 ", "shift 0 "))
    if op[0] == "line":
        check(f"{what} (kaizian-zones)", expected.replace("shift -0 ", "shift 0 "), by_zones(boxes, GAPS, mins, op).replace("shift -0 ", "shift 0 "))
print(f"\nsnap-groups: {count - fails}/{count} passed")
sys.exit(1 if fails else 0)
PY
