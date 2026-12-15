#!/usr/bin/env python3
"""The 2G Settings walk: every control on every Settings page, driven with a real pointer
and keyboard, INSIDE a throwaway VM's Kaizian session (never on a real desktop: it changes
every setting it reaches, and puts each back).

    WALK_IN_THROWAWAY_VM=1 KAIZIAN_SETTINGS_DIR=<settings copy> settings-walk.py [page...]

Settings must have been started with KAIZIAN_SETTINGS_TRACE=<out>/trace.log (settings-walk.sh
does both), so every write its apply queue runs is logged. For each control:

  switch   click it, then click it back: one write each, the row shows the change at once
           (WARN past half a second) and never flickers, and the state confirms it
  slider   a slow drag and a fast one (one write each, on release), five wheel notches
           (nothing written for 400 ms, then one write), five arrow keys back (the writes
           merge: at most two), and it ends where it started; between a change and its
           settle the value shown never leaves the range between where it was and where
           it went (a jump back is the bug this walk was built for)
  choice   click each chip in turn, then the original: as a switch
  picker   arrow to the next option and back: as a switch
  text     recorded, not typed into

The Displays page is left to a person (BY_HAND): it changes the screen being clicked on.

Writes results.tsv (page, row, label, kind, test, verdict, writes, before, after, note),
shots/<page>.<row>.png, and summary.txt into $WALK_OUT (default ~/settings-walk).
"""
import json, os, shutil, subprocess, sys, time
from pathlib import Path

if os.environ.get("WALK_IN_THROWAWAY_VM") != "1":
    sys.exit("settings-walk: refusing to run outside a throwaway VM (set WALK_IN_THROWAWAY_VM=1 there)")
for var in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "KAIZIAN_SETTINGS_DIR"):
    if not os.environ.get(var):
        sys.exit(f"settings-walk: needs {var}")

SDIR = os.environ["KAIZIAN_SETTINGS_DIR"]
OUT = Path(os.environ.get("WALK_OUT", Path.home() / "settings-walk"))
TRACE = OUT / "trace.log"
SHOTS = OUT / "shots"
SHOTS.mkdir(parents=True, exist_ok=True)
RESULTS = OUT / "results.tsv"
if not RESULTS.exists():
    RESULTS.write_text("page\trow\tlabel\tkind\ttest\tverdict\twrites\tbefore\tafter\tnote\n")


# Pages the walk leaves to a person: driving them with a pointer changes the screen the
# pointer is aimed at (the first run set a 1.25 scale and a 90° rotation there, and every
# click after it missed), and one switch there can turn the only display off.
BY_HAND = {"displays": "changes the screen itself (scale, rotation, the display's own switch): by hand"}


# Options that open something of their own rather than set a value: the Boot screen's
# "other" opens the lockscreen plugin's full-screen settings, which covered every page after.
OPENS_A_FLOW = {("lockscreen.boot", "other"), ("network", "custom")}

# Rows that start a flow (the Defaults page installs the app picked, in a terminal that
# asks for sudo) or choose what the page shows (a keyboard, a pointer device, a workspace),
# rather than set a value: recorded, not walked.
NOT_A_SETTING = {
    ("apps.defaults", "*"): "picking an app installs it in a terminal (sudo): by hand",
    ("keyboard", "Settings for one keyboard"): "chooses what the page shows",
    ("pointer", "Settings for one device"): "chooses what the page shows",
    ("workspaces", "Set up a workspace"): "chooses what the page shows",
}


def not_a_setting(page, label, kind):
    if kind not in ("picker", "choice"): return None
    return NOT_A_SETTING.get((page, label)) or NOT_A_SETTING.get((page, "*"))


def run(*cmd, timeout=10):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except subprocess.TimeoutExpired:
        return ""


# Results are recorded one control test after another, so the writes since the last result
# are this one's. A test that looks right on screen but whose write failed (exit status
# not 0 in the trace) is a failure: Audio's volume sliders passed on a laptop with no pactl,
# showing the value they were dragged to while every write behind them failed.
LAST_RESULT = [time.time()]


def failed_writes_since(t0):
    if not TRACE.exists():
        return []
    bad = []
    for line in TRACE.read_text().splitlines():
        parts = line.split(" ", 3)
        if len(parts) >= 3 and parts[1] == "end" and parts[2] != "0":
            try:
                if float(parts[0]) >= t0:
                    bad.append((parts[3] if len(parts) > 3 else "?") + " (exit " + parts[2] + ")")
            except ValueError:
                pass
    return bad


def record(page, row, label, kind, test, verdict, writes="", before="", after="", note=""):
    if verdict == "ok":
        bad = failed_writes_since(LAST_RESULT[0])
        if bad:
            verdict = "FAIL"
            note = (note + "; " if note else "") + "write failed: " + ", ".join(sorted(set(bad)))[:160]
    LAST_RESULT[0] = time.time()
    with (OUT / "samples.log").open("a") as f:
        f.write(json.dumps({"t": round(time.time(), 2), "result": [page, row, label, test, verdict, note]}) + "\n")
    fields = [page, row, label, kind, test, verdict, writes, before, after, note]
    line = "\t".join(str(f).replace("\t", " ").replace("\n", " ") for f in fields)
    with RESULTS.open("a") as f:
        f.write(line + "\n")
    print(line, flush=True)


# ---- the window ----------------------------------------------------------------------
def ipc(fn, *args):
    return run("qs", "-p", SDIR, "ipc", "call", "settings", fn, *map(str, args)).strip()


def state():
    try:
        return json.loads(ipc("rows"))
    except ValueError:
        return None


def window():
    try:
        clients = json.loads(run("hyprctl", "-j", "clients"))
    except ValueError:
        return None
    for c in clients:
        if c.get("class") == "kaizian-settings" or (c.get("class") == "org.quickshell" and c.get("title") == "Settings"):
            return c
    return None


# What a control starts beyond Settings itself (the Defaults page's pickers run an install
# in a terminal that waits for sudo) is closed after the control: windows that weren't
# there, and the app scopes they run in. Left open, the terminal took the clicks and keys
# meant for Settings.
def scopes():
    out = run("systemctl", "--user", "list-units", "--type=scope", "--state=running",
              "--no-legend", "--plain", "app-*")
    return {l.split()[0] for l in out.splitlines() if l.strip()}


def addresses():
    try:
        return {c["address"] for c in json.loads(run("hyprctl", "-j", "clients"))}
    except ValueError:
        return set()


def tidy(windows_before, scopes_before):
    keep = (window() or {}).get("address")
    for a in addresses() - windows_before - {keep}:
        run("hyprctl", "dispatch", f'hl.dsp.window.close({{ window = "address:{a}" }})')
    new = scopes() - scopes_before
    if new:
        run("systemctl", "--user", "stop", *sorted(new), timeout=20)


def show(page):
    # Detached: with no copy running, kaizian-settings becomes Settings itself, and a
    # timeout here would end it (the first run lost every page that way).
    with open(OUT / "settings.log", "a") as log:
        subprocess.Popen(["kaizian-settings", page], stdout=log, stderr=log,
                         stdin=subprocess.DEVNULL, start_new_session=True)
    for _ in range(60):
        s = state()
        if s and s.get("page") == page and window():
            time.sleep(1.0)
            return state()
        time.sleep(0.25)
    return None


# ---- input -----------------------------------------------------------------------------
def origin():
    w = window()
    return (w["at"][0], w["at"][1]) if w else (0, 0)


def move(x, y):
    run("hyprctl", "eval", f"hl.dispatch(hl.dsp.cursor.move({{ x = {int(x)}, y = {int(y)} }}))")


def button(code):   # ydotool: 0x40 left down, 0x80 left up, 0xC0 a click
    run("ydotool", "click", code)


def wheel(notches):
    for _ in range(abs(notches)):
        run("ydotool", "mousemove", "--wheel", "-x", "0", "-y", "1" if notches > 0 else "-1")
        time.sleep(0.05)


def keys(name, times):
    # 30 ms apart: faster than any key repeat, and every press arrives (all of them in one
    # instant, a third of them never reached the window).
    run("wtype", *sum([["-k", name, "-s", "30"] for _ in range(times)], []), timeout=10 + times * 0.1)


def at(rect, fx=0.5, fy=0.5):
    ox, oy = origin()
    return ox + rect["x"] + rect["width"] * fx, oy + rect["y"] + rect["height"] * fy


# ---- what happened --------------------------------------------------------------------
def writes_since(t0):
    if not TRACE.exists():
        return 0
    n = 0
    for line in TRACE.read_text().splitlines():
        parts = line.split(" ", 2)
        if len(parts) >= 2 and parts[1] == "start":
            try:
                if float(parts[0]) >= t0:
                    n += 1
            except ValueError:
                pass
    return n


def row_value(s, index):
    rows = (s or {}).get("rows", [])
    return rows[index].get("value") if index < len(rows) else None


def settle(index, quiet=1.2, limit=15.0):
    """Samples the row until nothing is waiting and its value has held for `quiet` s."""
    samples, last, since, t0 = [], object(), time.time(), time.time()
    while time.time() - t0 < limit:
        s = state()
        if s:
            v = row_value(s, index)
            samples.append(v)
            row = s["rows"][index] if index < len(s.get("rows", [])) else {}
            with (OUT / "samples.log").open("a") as f:   # every sample, for reading a FAIL afterwards
                f.write(json.dumps({"t": round(time.time(), 2), "page": s.get("page"), "row": index,
                                    "value": v, "state": row.get("state"), "busy": s.get("busy"),
                                    "queued": s.get("queued")}) + "\n")
            if v != last:
                last, since = v, time.time()
            idle = not s.get("busy") and s.get("queued", 0) == 0
            if idle and time.time() - since >= quiet:
                return v, samples
        time.sleep(0.15)
    return last, samples


def watch(index, expected, t_input, limit=12.0, quiet=1.0):
    """Samples a switch, choice or picker until the state holds `expected` (and nothing is
    waiting) for `quiet` s. Returns the final value, the shown values in order, and how long
    after the input the row first showed `expected` and the state first held it."""
    shown, t_shown, t_state, last, since = [], None, None, object(), time.time()
    while time.time() - t_input < limit:
        s = state()
        if s and index < len(s.get("rows", [])):
            row = s["rows"][index]
            v, sh = row.get("value"), row.get("shown", row.get("value"))
            now = time.time() - t_input
            if not shown or shown[-1] != sh: shown.append(sh)
            if t_shown is None and str(sh) == str(expected): t_shown = now
            if t_state is None and str(v) == str(expected): t_state = now
            if v != last: last, since = v, time.time()
            idle = not s.get("busy") and s.get("queued", 0) == 0
            if idle and str(v) == str(expected) and time.time() - since >= quiet:
                return v, shown, t_shown, t_state
        time.sleep(0.1)
    return last, shown, t_shown, t_state


def judge(n, after, expected, shown, t_shown, t_state):
    """FAIL: not one write, the state never got there, or the row flickered on the way.
    WARN: the row took over half a second to show the change."""
    bad, slow = [], []
    if n != 1: bad.append(f"{n} writes")
    if str(after) != str(expected): bad.append(f"state shows {after}, expected {expected}")
    if len(shown) > 2: bad.append("flickered: " + ",".join(map(str, shown)))
    if t_shown is None: bad.append("never showed the change")
    elif t_shown > 0.5: slow.append(f"took {t_shown:.1f} s to show")
    timing = f"shown {t_shown:.2f} s" if t_shown is not None else "never shown"
    timing += f", state {t_state:.2f} s" if t_state is not None else ", state never"
    verdict = "FAIL" if bad else ("WARN" if slow else "ok")
    return verdict, "; ".join(bad + slow + [timing])


def left_range(samples, a, b, tol):
    """A sample outside [a, b] (a jump back, or past where it was going)."""
    lo, hi = min(a, b) - tol, max(a, b) + tol
    for v in samples:
        if isinstance(v, (int, float)) and not isinstance(v, bool) and not lo <= v <= hi:
            return v
    return None


def changes(samples):
    return sum(1 for a, b in zip(samples, samples[1:]) if a != b)


def fmt(v):
    return f"{v:.2f}" if isinstance(v, float) else str(v)


# ---- the controls ---------------------------------------------------------------------
def walk_switch(page, r, label):
    i = r["index"]
    for test in ("click", "click back"):
        s = state(); row = s["rows"][i]; before = row["value"]
        move(*at(row["target"])); time.sleep(0.2)
        t0 = time.time(); button("0xC0")
        after, shown, t_shown, t_state = watch(i, not before, t0)
        n = writes_since(t0)
        verdict, note = judge(n, after, not before, [before] + shown, t_shown, t_state)
        record(page, i, label, "switch", test, verdict, n, before, after, note)


def walk_slider(page, r, label):
    i = r["index"]
    rng = r["range"]; lo, hi, step = rng["from"], rng["to"], rng["step"] or 1
    tol = step * 0.51

    def x_for(row, v):
        tr = row["track"]; ox, oy = origin()
        f = (v - lo) / (hi - lo) if hi > lo else 0
        if tr.get("mirrored"): f = 1 - f
        return ox + tr["x"] + tr["width"] * max(0, min(1, f)), oy + tr["y"] + tr["height"] / 2

    def drag(test, goal, steps, pause):
        s = state(); row = s["rows"][i]; before = row["value"]
        t0 = time.time()
        sx, sy = x_for(row, before); gx, _ = x_for(row, goal)
        move(sx, sy); time.sleep(0.2); button("0x40")
        for k in range(1, steps + 1):
            move(sx + (gx - sx) * k / steps, sy); time.sleep(pause)
        button("0x80")
        after, samples = settle(i)
        n = writes_since(t0)
        bad = []
        if n != 1: bad.append(f"{n} writes (one on release expected)")
        if not isinstance(after, (int, float)) or abs(after - goal) > max(tol, step * 1.01): bad.append(f"ended at {fmt(after)}, dragged to {fmt(goal)}")
        jump = left_range(samples, before, after if isinstance(after, (int, float)) else goal, tol)
        if jump is not None: bad.append(f"jumped to {fmt(jump)}")
        record(page, i, label, "slider", test, "FAIL" if bad else "ok", n, fmt(before), fmt(after), "; ".join(bad))
        return after

    s = state(); orig = s["rows"][i]["value"]
    span = hi - lo
    move_by = max(step, round(0.3 * span / step) * step)     # at least one step
    goal = orig + move_by if orig + move_by <= hi else orig - move_by
    goal = max(lo, min(hi, goal))
    drag("slow drag", goal, 15, 0.1)
    drag("fast drag back", orig, 3, 0.02)

    # Wheel: five notches, nothing written for 400 ms after the last, then one write.
    s = state(); row = s["rows"][i]; before = row["value"]
    t0 = time.time()
    move(*x_for(row, before)); time.sleep(0.2)
    wheel(5)
    time.sleep(0.15)
    early = writes_since(t0)
    after, samples = settle(i)
    n = writes_since(t0)
    moved_by = round((after - before) / step) if isinstance(after, (int, float)) else None
    bad = []
    if early: bad.append(f"{early} write(s) before the 400 ms wait was over")
    expect_writes = 1 if moved_by else 0       # at the end of its range the wheel has nowhere to go
    if n != expect_writes: bad.append(f"{n} writes ({expect_writes} expected)")
    room = min(5, round((hi - before) / step)), min(5, round((before - lo) / step))
    if moved_by is None or abs(moved_by) not in room: bad.append(f"moved {moved_by} steps for 5 notches")
    jump = left_range(samples, before, after if isinstance(after, (int, float)) else before, tol)
    if jump is not None: bad.append(f"jumped to {fmt(jump)}")
    record(page, i, label, "slider", "wheel x5", "FAIL" if bad else "ok", n, fmt(before), fmt(after), "; ".join(bad))

    # Keys back to where it started: five quick presses, the writes merge.
    s = state(); before = s["rows"][i]["value"]
    presses = round(abs(before - orig) / step)
    if presses:
        ipc("focusRow", i); time.sleep(0.4)
        move(*at(s["rows"][i]["row"], 0.1, 0.5)); time.sleep(0.2)
        t0 = time.time()
        keys("Left" if before > orig else "Right", presses)
        after, samples = settle(i)
        n = writes_since(t0)
        bad = []
        if n > presses: bad.append(f"{n} writes for {presses} presses")
        if not isinstance(after, (int, float)) or abs(after - orig) > tol: bad.append(f"ended at {fmt(after)}, not back at {fmt(orig)}")
        jump = left_range(samples, before, orig, tol)
        if jump is not None: bad.append(f"jumped to {fmt(jump)}")
        record(page, i, label, "slider", f"keys x{presses}", "FAIL" if bad else "ok", n, fmt(before), fmt(after), "; ".join(bad))
    final = row_value(state(), i)
    if not isinstance(final, (int, float)) or abs(final - orig) > tol:
        record(page, i, label, "slider", "restored", "FAIL", "", fmt(orig), fmt(final), "not back where it started")


def walk_choice(page, r, label):
    i = r["index"]
    s = state(); row = s["rows"][i]; orig = row["value"]
    chips = row.get("chips") or []
    order = [c["value"] for c in chips if c["value"] != orig and (page, c["value"]) not in OPENS_A_FLOW][:4] + [orig]
    for value in order:
        s = state(); row = s["rows"][i]; before = row["value"]
        chip = next((c for c in row.get("chips") or [] if c["value"] == value), None)
        if not chip:
            record(page, i, label, "choice", f"pick {value}", "SKIP", "", before, "", "no chip found"); continue
        move(*at(chip)); time.sleep(0.2)
        t0 = time.time(); button("0xC0")
        after, shown, t_shown, t_state = watch(i, value, t0)
        n = writes_since(t0)
        verdict, note = judge(n, after, value, [before] + shown, t_shown, t_state)
        record(page, i, label, "choice", f"pick {value}", verdict, n, before, after, note)


def walk_picker(page, r, label):
    i = r["index"]
    s = state(); row = s["rows"][i]; orig = row.get("value"); options = row.get("options") or []
    if orig not in options or len(options) < 2:
        record(page, i, label, "picker", "step", "SKIP", "", orig, "", "fewer than two options, or the value is not one of them"); return
    at_i = options.index(orig)
    way = "Right" if at_i + 1 < len(options) else "Left"
    for test, key, expect in (("next", way, options[at_i + (1 if way == "Right" else -1)]),
                              ("back", "Left" if way == "Right" else "Right", orig)):
        ipc("focusRow", i); time.sleep(0.4)
        move(*at(state()["rows"][i]["row"], 0.1, 0.5)); time.sleep(0.2)
        windows_before, scopes_before = addresses(), scopes()
        before = row_value(state(), i)
        t0 = time.time()
        keys(key, 1)
        after, shown, t_shown, t_state = watch(i, expect, t0, limit=25.0)
        n = writes_since(t0)
        verdict, note = judge(n, after, expect, [before] + shown, t_shown, t_state)
        record(page, i, label, "picker", test, verdict, n, before, after, note)
        tidy(windows_before, scopes_before)


# Live audio levels are PipeWire's, not a file's, so putting the account's files back after a
# walk leaves whatever the Audio page's sliders and switches last set (a laptop's speaker was
# left muted at 0%). Kept here and put back at the end, whatever happens in between.
def audio_levels():
    if not shutil.which("pactl"):
        return None
    levels = {}
    for kind, dev in (("sink", "@DEFAULT_SINK@"), ("source", "@DEFAULT_SOURCE@")):
        vol = run("pactl", f"get-{kind}-volume", dev, timeout=5)
        mute = run("pactl", f"get-{kind}-mute", dev, timeout=5)
        pct = next((w for w in vol.split() if w.endswith("%")), "")
        if pct and mute.strip():
            levels[kind] = (dev, pct, "1" if "yes" in mute else "0")
    return levels


def restore_audio(levels):
    for kind, (dev, pct, mute) in (levels or {}).items():
        run("pactl", f"set-{kind}-volume", dev, pct, timeout=5)
        run("pactl", f"set-{kind}-mute", dev, mute, timeout=5)


def main():
    levels = audio_levels()
    try:
        walk(sys.argv[1:])
    finally:
        restore_audio(levels)


def walk(pages):
    if not pages:
        inv = run("python3", str(Path(__file__).with_name("inventory.py")), "--tsv", timeout=30)
        pages = [l.split("\t")[2] for l in inv.splitlines() if "\tsettings-page\t" in l]
    done = {(l.split("\t")[0], l.split("\t")[1]) for l in RESULTS.read_text().splitlines()[1:]}
    for page in pages:
        if page in BY_HAND:
            record(page, "", "", "", "-", "SKIP", note=BY_HAND[page]); continue
        s = show(page)
        if not s:
            record(page, "", "", "", "open", "FAIL", note="the page did not open"); continue
        total = len(s["rows"])
        i = 0
        while i < total:
            s = state()
            if not s or s.get("page") != page:
                s = show(page)
                if not s: break
            r = s["rows"][i] if i < len(s["rows"]) else None
            if r is None: break
            label, kind = r.get("label", ""), r.get("kind", "")
            if (page, str(i)) in done or kind not in ("switch", "slider", "choice", "picker", "text"):
                i += 1; continue
            why = not_a_setting(page, label, kind)
            if why:
                record(page, i, label, kind, "-", "SKIP", before=r.get("value", ""), note=why); i += 1; continue
            if not r.get("enabled", True):
                record(page, i, label, kind, "-", "SKIP", note="disabled here"); i += 1; continue
            ipc("focusRow", i); time.sleep(0.5)
            r = state()["rows"][i]
            windows_before, scopes_before = addresses(), scopes()
            run("grim", str(SHOTS / f"{page}.{i}.png"), timeout=10)
            try:
                if kind == "switch": walk_switch(page, r, label)
                elif kind == "slider": walk_slider(page, r, label)
                elif kind == "choice": walk_choice(page, r, label)
                elif kind == "picker": walk_picker(page, r, label)
                else: record(page, i, label, kind, "-", "SKIP", before=r.get("value", ""), note="text: by hand")
            except Exception as e:  # one control's trouble is a result, not the end of the walk
                record(page, i, label, kind, "-", "ERROR", note=repr(e)[:200])
            tidy(windows_before, scopes_before)
            if not window():
                record(page, i, label, kind, "-", "FAIL", note="Settings closed during this control"); show(page)
            i += 1
    counts = {}
    for line in RESULTS.read_text().splitlines()[1:]:
        f = line.split("\t")
        if len(f) > 5: counts[(f[3], f[5])] = counts.get((f[3], f[5]), 0) + 1
    summary = "\n".join(f"{k} {v}: {n}" for (k, v), n in sorted(counts.items()))
    (OUT / "summary.txt").write_text(summary + "\n")
    print(summary)


if __name__ == "__main__":
    main()
