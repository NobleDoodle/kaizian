#!/usr/bin/env python3
"""Build bar-marks.ttf: the custom bar symbols Noto has no equivalent for.

Drawn to sit beside Noto Sans Symbols 2: the same UPM 1000 and vertical
metrics, each symbol inside the box of its U+25CF BLACK CIRCLE (x 51..843,
y -34..758, advance 894), solid fills, square-ended 72-unit strokes. An
on/off state (muted, off, do not disturb) is the symbol with a slash
through it, the way the bar's Nerd Font icons show it; color is left to the
shell, which only colors alarming, in-use and restricted states.

    uv run --with fonttools --with skia-pathops python build.py

Code points are in Plane 16's private use area from U+100100 (Browser Marks
uses U+100000..100007). Volume-muted and mic-muted slash Noto's own
U+1F508 and U+1F399 outlines (SIL Open Font License 1.1).
"""
import math
from pathlib import Path

import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.statisticsPen import StatisticsPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

HERE = Path(__file__).resolve().parent
FAMILY = "Bar Marks"
NOTO = "/usr/share/fonts/noto/NotoSansSymbols2-Regular.ttf"
UPM, ASCENT, DESCENT = 1000, 1069, 630
X0, Y0, X1, Y1 = 51, -34, 843, 758
CX, CY, ADVANCE = 447, 362, 894
W = 72  # Noto's heavy stroke

BUTT, SQUARE, ROUND = pathops.LineCap.BUTT_CAP, pathops.LineCap.SQUARE_CAP, pathops.LineCap.ROUND_CAP
MITER = pathops.LineJoin.MITER_JOIN


def union(*paths):
    out = pathops.Path()
    for p in paths:
        out = pathops.op(out, p, pathops.PathOp.UNION)
    return out


def minus(a, b):
    return pathops.op(a, b, pathops.PathOp.DIFFERENCE)


def circle(cx, cy, r):
    k = 0.5523 * r
    p = pathops.Path()
    p.moveTo(cx + r, cy)
    p.cubicTo(cx + r, cy + k, cx + k, cy + r, cx, cy + r)
    p.cubicTo(cx - k, cy + r, cx - r, cy + k, cx - r, cy)
    p.cubicTo(cx - r, cy - k, cx - k, cy - r, cx, cy - r)
    p.cubicTo(cx + k, cy - r, cx + r, cy - k, cx + r, cy)
    p.close()
    return p


def rect(x0, y0, x1, y1):
    p = pathops.Path()
    p.moveTo(x0, y0); p.lineTo(x1, y0); p.lineTo(x1, y1); p.lineTo(x0, y1); p.close()
    return p


def poly(*pts, closed=True):
    p = pathops.Path()
    p.moveTo(*pts[0])
    for pt in pts[1:]:
        p.lineTo(*pt)
    if closed:
        p.close()
    return p


def stroked(path, width=W, cap=BUTT):
    path.stroke(width, cap, MITER, 4)
    path.convertConicsToQuads()  # round caps come out as conics
    path.simplify()
    return path


def arc(cx, cy, r, a0, a1):
    """Open arc from a0 to a1 degrees (counterclockwise), as cubics."""
    p = pathops.Path()
    n = max(1, math.ceil(abs(a1 - a0) / 90))
    step = math.radians(a1 - a0) / n
    k = 4 / 3 * math.tan(step / 4) * r
    a = math.radians(a0)
    p.moveTo(cx + r * math.cos(a), cy + r * math.sin(a))
    for _ in range(n):
        b = a + step
        p.cubicTo(cx + r * math.cos(a) - k * math.sin(a), cy + r * math.sin(a) + k * math.cos(a),
                  cx + r * math.cos(b) + k * math.sin(b), cy + r * math.sin(b) - k * math.cos(b),
                  cx + r * math.cos(b), cy + r * math.sin(b))
        a = b
    return p


def scaled(path, s, cx=CX, cy=CY):
    out = pathops.Path()
    path.draw(TransformPen(out.getPen(), (s, 0, 0, s, cx - s * cx, cy - s * cy)))
    return out


def slashed(inner):
    """One 45-degree slash through the symbol's optical center: halfway
    between its ink box center and its center of mass, so a top-heavy
    symbol (the mic) is crossed where it looks centered. The slash spans
    the ink box's mean side, so narrow symbols get a shorter slash."""
    x0, y0, x1, y1 = inner.bounds
    stats = StatisticsPen()
    inner.draw(stats)
    cx = ((x0 + x1) / 2 + stats.meanX) / 2
    cy = ((y0 + y1) / 2 + stats.meanY) / 2
    e = ((x1 - x0) + (y1 - y0)) / 4 + W / 2
    a, b = (cx - e, cy + e), (cx + e, cy - e)
    gap = stroked(poly(a, b, closed=False), W * 2.4)
    cut = minus(inner, gap)
    # Drop slivers the gap leaves at an edge (the bell's lip).
    kept = [c for c in cut.contours if abs(c.area) > 2500]
    return union(*kept, stroked(poly(a, b, closed=False)))


def noto(cp):
    font = TTFont(NOTO)
    p = pathops.Path()
    font.getGlyphSet()[font.getBestCmap()[cp]].draw(p.getPen())
    return p


# --- symbols ---------------------------------------------------------------

WIFI_Y, WIFI_R = 75, (245, 425, 605)


def wifi(level):
    """level 0..3 solid arcs; the rest drawn as thin ghosts."""
    parts = [circle(CX, WIFI_Y, 78)]
    for i, r in enumerate(WIFI_R):
        parts.append(stroked(arc(CX, WIFI_Y, r, 48, 132), W if i < level else 22))
    return union(*parts)


def bluetooth():
    h = 170
    return stroked(poly((CX - h, 200), (CX + h, 524), (CX, 694), (CX, 30),
                        (CX + h, 200), (CX - h, 524), closed=False))


def bluetooth_connected():
    return union(bluetooth(), circle(CX - 330, CY, 46), circle(CX + 330, CY, 46))


BAT = (CX - 205, -34, CX + 205, 668)


def battery_body():
    x0, y0, x1, y1 = BAT
    return union(stroked(rect(x0 + 36, y0 + 36, x1 - 36, y1 - 36)), rect(CX - 95, y1, CX + 95, y1 + 90))


def battery(level):
    x0, y0, x1, y1 = BAT
    inset = W + 44
    top = y0 + inset + (y1 - 2 * inset - y0) * level
    fill = rect(x0 + inset, y0 + inset, x1 - inset, top) if level > 0 else pathops.Path()
    return union(battery_body(), fill)


def battery_charging():
    bolt = poly((CX + 40, 560), (CX - 110, 300), (CX - 5, 300), (CX - 40, 80), (CX + 110, 360), (CX + 5, 360))
    return union(battery_body(), bolt)


def bell():
    p = pathops.Path()
    p.moveTo(197, 210); p.lineTo(697, 210)
    p.cubicTo(637, 290, 627, 380, 627, 470)
    p.cubicTo(627, 600, 545, 660, 447, 660)
    p.cubicTo(349, 660, 267, 600, 267, 470)
    p.cubicTo(267, 380, 257, 290, 197, 210)
    p.close()
    return union(p, rect(157, 150, 737, 214), circle(CX, 700, 44), circle(CX, 100, 70))


def mesh():
    a, b, c = (CX, 620), (CX - 260, 140), (CX + 260, 140)
    edges = stroked(poly(a, b, c), 56)
    return union(edges, *(circle(x, y, 100) for x, y in (a, b, c)))


def rrect(x0, y0, x1, y1, r):
    k = 0.5523 * r
    p = pathops.Path()
    p.moveTo(x0 + r, y0); p.lineTo(x1 - r, y0)
    p.cubicTo(x1 - r + k, y0, x1, y0 + r - k, x1, y0 + r); p.lineTo(x1, y1 - r)
    p.cubicTo(x1, y1 - r + k, x1 - r + k, y1, x1 - r, y1); p.lineTo(x0 + r, y1)
    p.cubicTo(x0 + r - k, y1, x0, y1 - r + k, x0, y1 - r); p.lineTo(x0, y0 + r)
    p.cubicTo(x0, y0 + r - k, x0 + r - k, y0, x0 + r, y0)
    p.close()
    return p


def robot():
    """The Agents button: a solid robot head, eyes and mouth cut out."""
    head = rrect(167, 40, 727, 560, 110)
    face = union(circle(CX - 130, 330, 72), circle(CX + 130, 330, 72), rrect(CX - 120, 140, CX + 120, 196, 28))
    return union(minus(head, face), rect(CX - 32, 556, CX + 32, 660), circle(CX, 700, 58),
                 rrect(87, 210, 167, 400, 24), rrect(727, 210, 807, 400, 24))


def moved(path, dx, dy, s=1.0):
    out = pathops.Path()
    path.draw(TransformPen(out.getPen(), (s, 0, 0, s, dx, dy)))
    return out


def cut_onto(back, front, gap=56):
    """front over back, with a gap of background between them."""
    halo = union(front, stroked(front_copy(front), gap * 2))
    return union(minus(back, halo), front)


def front_copy(path):
    out = pathops.Path()
    path.draw(out.getPen())
    return out


def cloud():
    """Solid cloud, x 160..780, y 190..610."""
    return union(circle(300, 330, 140), circle(480, 420, 190), circle(650, 320, 130),
                 rrect(160, 190, 780, 340, 75))


def moon():
    """Solid crescent: Noto's outline U+263E is hard to see at bar size."""
    return minus(circle(CX, CY, 390), circle(CX + 200, CY + 130, 330))


def sun_disc(cx, cy, r, ray0, ray1, n=8, w=W):
    rays = [stroked(poly((cx + ray0 * math.cos(a), cy + ray0 * math.sin(a)),
                         (cx + ray1 * math.cos(a), cy + ray1 * math.sin(a)), closed=False), w)
            for a in (math.pi * 2 * i / n for i in range(n))]
    return union(circle(cx, cy, r), *rays)


def partly_cloudy():
    return cut_onto(sun_disc(560, 500, 140, 195, 270), moved(cloud(), -90, -170, 0.98))


def rain():
    drops = [stroked(poly((x, 230), (x - 50, 70), closed=False), W, ROUND)
             for x in (330, 480, 630)]
    return cut_onto(union(*drops), moved(cloud(), 0, 130))


def thunder():
    bolt = poly((520, 330), (370, 120), (465, 120), (400, -40), (590, 200), (490, 200), (580, 330))
    return cut_onto(moved(cloud(), 0, 130), bolt)


def fog():
    bars = union(rrect(170, 110, 720, 186, 38), rrect(250, -20, 800, 56, 38))
    return union(moved(cloud(), 0, 120, 0.94), bars)


def ethernet():
    """Solid RJ45 port: a rounded block with the socket and pins cut out."""
    socket = union(rect(237, 148, 657, 468), rect(347, 468, 547, 568))
    pins = union(*(rect(x, 388, x + 40, 468) for x in (287, 367, 447, 527, 607)))
    return union(minus(rrect(97, 8, 797, 708, 90), socket), pins)


def coffee():
    cup = union(rect(157, 200, 617, 430), rrect(157, -4, 617, 320, 150))
    handle = stroked(circle(630, 240, 105))
    steam = []
    for x in (277, 387, 497):
        p = pathops.Path()
        p.moveTo(x, 500); p.cubicTo(x + 60, 560, x - 60, 640, x, 720)
        steam.append(stroked(p, 58, ROUND))
    return union(cup, handle, *steam)


def stopwatch():
    face = circle(CX, 320, 340)
    hands = union(stroked(poly((CX, 320), (CX, 540), closed=False), 64, ROUND),
                  stroked(poly((CX, 320), (CX + 150, 230), closed=False), 64, ROUND))
    crown = union(rect(CX - 70, 690, CX + 70, 750), rect(CX - 30, 640, CX + 30, 700))
    return union(minus(face, hands), crown)


def launcher():
    s, g = 300, 72
    x, y = CX - s - g / 2, CY - s - g / 2
    return union(*(rect(x + i * (s + g), y + j * (s + g), x + i * (s + g) + s, y + j * (s + g) + s)
                   for i in (0, 1) for j in (0, 1)))


MARKS = [
    ("launcher", 0x100100, launcher),
    ("wifi-3", 0x100110, lambda: wifi(3)),
    ("wifi-2", 0x100111, lambda: wifi(2)),
    ("wifi-1", 0x100112, lambda: wifi(1)),
    ("wifi-0", 0x100113, lambda: wifi(0)),
    ("wifi-off", 0x100114, lambda: slashed(wifi(3))),
    ("bluetooth", 0x100120, bluetooth),
    ("bluetooth-connected", 0x100121, bluetooth_connected),
    ("bluetooth-off", 0x100122, lambda: slashed(bluetooth())),
    ("battery-100", 0x100130, lambda: battery(1.0)),
    ("battery-60", 0x100131, lambda: battery(0.6)),
    ("battery-20", 0x100132, lambda: battery(0.2)),
    ("battery-0", 0x100133, lambda: battery(0)),
    ("battery-charging", 0x100134, battery_charging),
    ("mic-muted", 0x100140, lambda: slashed(noto(0x1F399))),
    ("volume-muted", 0x100141, lambda: slashed(noto(0x1F508))),
    ("bell", 0x100150, bell),
    ("bell-off", 0x100151, lambda: slashed(bell())),
    ("mesh", 0x100160, mesh),
    ("robot", 0x100170, robot),
    ("moon", 0x100180, moon),
    ("partly-cloudy", 0x100181, partly_cloudy),
    ("rain", 0x100182, rain),
    ("thunder", 0x100183, thunder),
    ("fog", 0x100184, fog),
    ("ethernet", 0x100185, ethernet),
    ("coffee", 0x100186, coffee),
    ("stopwatch", 0x100187, stopwatch),
]


def to_glyph(path):
    path.simplify()
    pen = TTGlyphPen(None)
    path.draw(Cu2QuPen(pen, max_err=1.0, reverse_direction=False))
    return pen.glyph()


def main():
    names = [".notdef"] + [n for n, _, _ in MARKS]
    glyphs = {".notdef": TTGlyphPen(None).glyph()}
    for name, _, make in MARKS:
        glyphs[name] = to_glyph(make())
    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap({cp: n for n, cp, _ in MARKS})
    fb.setupGlyf(glyphs)
    metrics = {}
    for n in names:
        glyphs[n].recalcBounds(None)
        metrics[n] = (ADVANCE, getattr(glyphs[n], "xMin", 0))
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=ASCENT, descent=-DESCENT)
    fb.setupNameTable({
        "familyName": FAMILY, "styleName": "Regular",
        "uniqueFontIdentifier": "BarMarks-Regular-0.4", "fullName": f"{FAMILY} Regular",
        "psName": "BarMarks-Regular", "version": "Version 0.4",
    })
    fb.setupOS2(sTypoAscender=ASCENT, sTypoDescender=-DESCENT, sTypoLineGap=0,
                usWinAscent=ASCENT, usWinDescent=DESCENT, achVendID="NONE")
    fb.setupPost()
    out = HERE / "bar-marks.ttf"
    fb.save(str(out))
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
