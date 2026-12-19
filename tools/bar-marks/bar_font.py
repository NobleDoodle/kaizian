#!/usr/bin/env python3
"""Build dist/bar-marks.ttf, the font the bar trial installs.

Kaizian's OpticalGlyph frames a Bar Marks glyph by the 792-unit box the
symbols are placed in (build.py's X0..X1, Y0..Y1 of a 1000-unit em) rather
than by its ink, so the symbol inside keeps Material's own grid (see main()).

The symbols are Material Symbols Rounded (Apache License 2.0), instanced
filled, weight 500, optical size 20 (sheet_material.py makes the instance),
copied in at Plane 16 private-use code points; Tailscale's mesh is drawn in
build.py. The fontconfig rule 61-bar-marks.conf keeps SF Pro Nerd Font,
which also claims Plane 16, from answering for them.

    uv run --with fonttools --with skia-pathops --with pillow python bar_font.py
"""
import io
from pathlib import Path

import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from PIL import ImageFont

import build as b

HERE = Path(__file__).resolve().parent
NERD = "/usr/share/fonts/truetype/jetbrains-mono-nerd/JetBrainsMonoNerdFont-Regular.ttf"
NERD_FALLBACK = NERD
KAIZIAN = "/usr/share/fonts/kaizian/kaizian.ttf"
FRAME = 792  # == b.Y1 - b.Y0
MATERIAL_EM = 960  # Material Symbols: 24 units of 40
EM_OVER_LIVE = 1.2  # 24-unit em / 20-unit live area
PX = 200



MATERIAL = HERE / "dist" / "material-symbols-rounded-fill-500-20.ttf"
_material = {}


def mat(name):
    """A Material Symbols glyph's outline, by icon name."""
    if not _material:
        from sheet_material import instance
        from fontTools.ttLib import TTFont
        instance()
        font = TTFont(MATERIAL)
        _material["glyphs"] = font.getGlyphSet()
    p = pathops.Path()
    _material["glyphs"][name].draw(p.getPen())
    return p


def mat_parts(name, keep):
    """Some contours of a Material glyph, by their order in it (volume_up: 0 outer arc,
    1 speaker, 2 inner arc, 3 and 4 the speaker's cutout)."""
    mat(name)
    from fontTools.pens.recordingPen import DecomposingRecordingPen
    rec = DecomposingRecordingPen(_material["glyphs"])
    _material["glyphs"][name].draw(rec)
    contours, cur = [], []
    for op, args in rec.value:
        cur.append((op, args))
        if op in ("closePath", "endPath"):
            contours.append(cur)
            cur = []
    p = pathops.Path()
    pen = p.getPen()
    for i in keep:
        for op, args in contours[i]:
            getattr(pen, op)(*args)
    return p


def charging_full():
    """A full battery with a bolt cut out of its middle, as the Nerd Font's battery-charging-100
    read: Material's battery_charging_full keeps its bolt at the lower right, which at bar size
    looked like a notch (owner, 2026-12-18). Material's own battery_full and bolt, composed."""
    battery, bolt = mat("battery_full"), mat("bolt")
    bx0, by0, bx1, by1 = battery.bounds
    ox0, oy0, ox1, oy1 = bolt.bounds
    # The bolt stands 0.58 of the battery's body (below the cap), centered on it.
    body_top = by1 - (by1 - by0) * 0.10
    k = (body_top - by0) * 0.58 / (oy1 - oy0)
    moved = pathops.Path()
    bolt.draw(TransformPen(moved.getPen(), (k, 0, 0, k,
        (bx0 + bx1) / 2 - k * (ox0 + ox1) / 2, (by0 + body_top) / 2 - k * (oy0 + oy1) / 2)))
    return pathops.op(battery, moved, pathops.PathOp.DIFFERENCE)


# Workspace layouts (owner, 2026-12-18): pictures of the layout rather than Material's shapes,
# drawn in a screen-shaped box on Material's grid (grid_view's 136..824 wide), with its
# corner radius. Font coordinates: y up, the em 0..960.
LX0, LX1, LY0, LY1 = 136, 824, 208, 752
LGAP, LR = 56, 64


def rrect(x0, y0, x1, y1, r=LR):
    """A rounded rectangle, counter-clockwise as Material's outer contours run."""
    r = min(r, (x1 - x0) / 2, (y1 - y0) / 2)
    k = 0.5523 * r
    p = pathops.Path()
    pen = p.getPen()
    pen.moveTo((x0 + r, y0))
    pen.lineTo((x1 - r, y0))
    pen.curveTo((x1 - r + k, y0), (x1, y0 + r - k), (x1, y0 + r))
    pen.lineTo((x1, y1 - r))
    pen.curveTo((x1, y1 - r + k), (x1 - r + k, y1), (x1 - r, y1))
    pen.lineTo((x0 + r, y1))
    pen.curveTo((x0 + r - k, y1), (x0, y1 - r + k), (x0, y1 - r))
    pen.lineTo((x0, y0 + r))
    pen.curveTo((x0, y0 + r - k), (x0 + r - k, y0), (x0 + r, y0))
    pen.closePath()
    return p


def union(*paths):
    out = pathops.Path()
    for q in paths:
        out = pathops.op(out, q, pathops.PathOp.UNION)
    return out


def layout_tiling():
    """The screen in tiles: one tall on the left, two stacked on the right."""
    split = LX0 + (LX1 - LX0) * 0.48
    mid = (LY0 + LY1) / 2
    return union(rrect(LX0, LY0, split - LGAP / 2, LY1),
                 rrect(split + LGAP / 2, mid + LGAP / 2, LX1, LY1),
                 rrect(split + LGAP / 2, LY0, LX1, mid - LGAP / 2))


def layout_scrolling():
    """A strip of columns: the one in view whole, its neighbours thin slivers at the edges,
    shorter, as the rest of them lies off the screen."""
    side = 72
    inset = 56
    return union(rrect(LX0, LY0 + inset, LX0 + side, LY1 - inset, side / 2),
                 rrect(LX0 + side + LGAP, LY0, LX1 - side - LGAP, LY1),
                 rrect(LX1 - side, LY0 + inset, LX1, LY1 - inset, side / 2))


def layout_floating():
    """A window over the outline of another, a gap around the one in front."""
    stroke = 64
    back = (LX0, LY0 + 176, LX0 + 448, LY1)
    front = (LX0 + 240, LY0, LX1, LY1 - 232)
    ring = pathops.op(rrect(*back), rrect(back[0] + stroke, back[1] + stroke, back[2] - stroke, back[3] - stroke, LR - stroke / 2),
                      pathops.PathOp.DIFFERENCE)
    hole = rrect(front[0] - LGAP, front[1] - LGAP, front[2] + LGAP, front[3] + LGAP, LR + LGAP)
    return union(pathops.op(ring, hole, pathops.PathOp.DIFFERENCE), rrect(*front))


# (name, code point, shape, current font, current code point, size group)
# A size group shares the first member's size; None fits the glyph alone.
GLYPHS = [
    ("launcher", 0x100100, lambda: mat("grid_view"), KAIZIAN, 0xE900, None),
    ("robot", 0x100170, lambda: mat("smart_toy"), NERD, 0xF16A3, None),
    ("wifi-4", 0x100110, lambda: mat("signal_wifi_4_bar"), NERD, 0xF0928, "wifi"),
    ("wifi-3", 0x100115, lambda: mat("network_wifi_3_bar"), NERD, 0xF0925, "wifi"),
    ("wifi-2", 0x100111, lambda: mat("network_wifi_2_bar"), NERD, 0xF0922, "wifi"),
    ("wifi-1", 0x100112, lambda: mat("network_wifi_1_bar"), NERD, 0xF091F, "wifi"),
    ("wifi-0", 0x100113, lambda: mat("signal_wifi_0_bar"), NERD, 0xF092F, "wifi"),
    ("wifi-off", 0x100114, lambda: mat("signal_wifi_off"), NERD, 0xF092E, "wifi"),
    ("ethernet", 0x100185, lambda: mat("lan"), NERD, 0xF0200, None),
    ("volume-high", 0x1001A1, lambda: mat("volume_up"), NERD, 0xF028, "volume"),
    # The lower levels keep volume_up's speaker where it is and lose its arcs: Material's own
    # volume_down and volume_mute move the speaker to the middle, and at bar size volume_down
    # read as a big cone with a speck beside it (owner, 2026-12-18).
    ("volume-mid", 0x1001A9, lambda: mat_parts("volume_up", (1, 2, 3, 4)), NERD, 0xF027, "volume"),
    ("volume-low", 0x1001A2, lambda: mat_parts("volume_up", (1, 3, 4)), NERD, 0xF026, "volume"),
    ("volume-muted", 0x100141, lambda: mat("volume_off"), NERD, 0xEEE8, "volume"),
    ("headphones", 0x1001A7, lambda: mat("headphones"), NERD, 0xF02CB, None),
    ("mic", 0x1001A3, lambda: mat("mic"), NERD, 0xED03, "mic"),
    ("mic-muted", 0x100140, lambda: mat("mic_off"), NERD, 0xEFC6, "mic"),
    ("bluetooth", 0x100120, lambda: mat("bluetooth"), NERD, 0xF00AF, "bt"),
    ("bluetooth-connected", 0x100121, lambda: mat("bluetooth_connected"), NERD, 0xF00B1, "bt"),
    ("bluetooth-off", 0x100122, lambda: mat("bluetooth_disabled"), NERD, 0xF00B2, "bt"),
    ("battery-0", 0x1001B0, lambda: mat("battery_1_bar"), NERD, 0xF007A, "battery"),
    ("battery-1", 0x1001B1, lambda: mat("battery_1_bar"), NERD, 0xF007B, "battery"),
    ("battery-2", 0x1001B2, lambda: mat("battery_2_bar"), NERD, 0xF007C, "battery"),
    ("battery-3", 0x1001B3, lambda: mat("battery_2_bar"), NERD, 0xF007D, "battery"),
    ("battery-4", 0x1001B4, lambda: mat("battery_3_bar"), NERD, 0xF007E, "battery"),
    ("battery-5", 0x1001B5, lambda: mat("battery_4_bar"), NERD, 0xF007F, "battery"),
    ("battery-6", 0x1001B6, lambda: mat("battery_4_bar"), NERD, 0xF0080, "battery"),
    ("battery-7", 0x1001B7, lambda: mat("battery_5_bar"), NERD, 0xF0081, "battery"),
    ("battery-8", 0x1001B8, lambda: mat("battery_5_bar"), NERD, 0xF0082, "battery"),
    ("battery-full", 0x100130, lambda: mat("battery_full"), NERD, 0xF0079, "battery"),
    ("battery-charging", 0x100134, charging_full, NERD, 0xF0085, "battery"),
    ("sun", 0x1001A0, lambda: mat("clear_day"), NERD, 0xE30D, None),
    ("moon", 0x100180, lambda: mat("bedtime"), NERD, 0xE32B, None),
    ("partly-cloudy", 0x100181, lambda: mat("partly_cloudy_day"), NERD, 0xE302, None),
    ("cloud", 0x100188, lambda: mat("cloud"), NERD, 0xE33D, None),
    ("fog", 0x100184, lambda: mat("foggy"), NERD, 0xE313, None),
    ("rain", 0x100182, lambda: mat("rainy"), NERD, 0xE308, None),
    ("snow", 0x1001A4, lambda: mat("weather_snowy"), NERD, 0xE30A, None),
    ("thunder", 0x100183, lambda: mat("thunderstorm"), NERD, 0xE31D, None),
    ("update", 0x1001A5, lambda: mat("sync"), NERD, 0xF021, None),
    ("bell-off", 0x100151, lambda: mat("notifications_off"), NERD, 0xF009B, None),
    ("coffee", 0x100186, lambda: mat("coffee"), NERD, 0xEF59, None),
    ("record", 0x1001A6, lambda: mat("screen_record"), NERD, 0xF0EC2, None),
    ("night-light", 0x100189, lambda: mat("nightlight"), NERD, 0xF050E, None),
    ("stopwatch", 0x100187, lambda: mat("alarm"), NERD, 0xF088C, None),
    ("mesh", 0x100160, b.mesh, None, None, None),
    ("layout-tiling", 0x1001C0, layout_tiling, NERD, 0xF14FB, "layout"),
    ("layout-scrolling", 0x1001C1, layout_scrolling, NERD, 0xF0765, "layout"),
    ("layout-floating", 0x1001C2, layout_floating, NERD, 0xF0536, "layout"),
]


def nerd(path, cp):
    if path == NERD:
        from fontTools.ttLib import TTFont
        if cp not in TTFont(NERD, fontNumber=0).getBestCmap():
            return NERD_FALLBACK
    return path


def ratio(font_source, cp):
    """optical size / longer ink side, at PX: what the bar's fit keeps."""
    mask = ImageFont.truetype(font_source, PX).getmask(chr(cp), mode="L")
    x0, y0, x1, y1 = mask.getbbox()
    side = max(x1 - x0, y1 - y0)
    area = sum(mask) / 255
    return (side * area ** 0.5) ** 0.5 / side


def tt(path):
    # No frame contours: Kaizian's OpticalGlyph frames a mark by its em box (X0..X1, Y0..Y1)
    # itself. Zero-area contours painted as dots under Qt's distance-field renderer.
    path.simplify()
    pen = TTGlyphPen(None)
    path.draw(Cu2QuPen(pen, max_err=1.0, reverse_direction=False))
    return pen.glyph()


def font_bytes(glyphs, family):
    names = [".notdef"] + [n for n, _, _ in glyphs]
    table = {".notdef": TTGlyphPen(None).glyph()}
    table.update({n: g for n, _, g in glyphs})
    fb = FontBuilder(b.UPM, isTTF=True)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap({cp: n for n, cp, _ in glyphs})
    fb.setupGlyf(table)
    metrics = {}
    for n in names:
        table[n].recalcBounds(None)
        metrics[n] = (b.ADVANCE, getattr(table[n], "xMin", 0))
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=b.ASCENT, descent=-b.DESCENT)
    fb.setupNameTable({
        "familyName": family, "styleName": "Regular",
        "uniqueFontIdentifier": f"{family.replace(' ', '')}-Regular-0.5",
        "fullName": f"{family} Regular", "psName": f"{family.replace(' ', '')}-Regular",
        "version": "Version 0.5",
        "licenseDescription": "Symbols from Material Symbols Rounded by Google, Apache License 2.0.",
    })
    fb.setupOS2(sTypoAscender=b.ASCENT, sTypoDescender=-b.DESCENT, sTypoLineGap=0,
                usWinAscent=b.ASCENT, usWinDescent=b.DESCENT, achVendID="NONE")
    fb.setupPost()
    out = io.BytesIO()
    fb.save(out)
    return out.getvalue()


def main():
    """Keep Material's own 24-unit grid: the frame is the full 960-unit em,
    so every symbol keeps the size and position Material drew it at, and
    the set stays balanced. OpticalGlyph draws that frame at 1.3x the icon size."""
    s = FRAME / MATERIAL_EM
    out = []
    for n, cp, make, *_ in GLYPHS:
        p = make()
        moved = pathops.Path()
        if make is b.mesh:
            # Custom: fit to Material's live area, centered.
            x0, y0, x1, y1 = p.bounds
            k = FRAME / EM_OVER_LIVE / max(x1 - x0, y1 - y0)
            p.draw(TransformPen(moved.getPen(), (k, 0, 0, k, b.CX - k * (x0 + x1) / 2, b.CY - k * (y0 + y1) / 2)))
        else:
            p.draw(TransformPen(moved.getPen(), (s, 0, 0, s, b.X0, b.Y0)))
        out.append((n, cp, tt(moved)))
    dist = HERE / "dist"
    dist.mkdir(exist_ok=True)
    (dist / "bar-marks.ttf").write_bytes(font_bytes(out, "Bar Marks"))
    print(f"wrote {dist / 'bar-marks.ttf'} ({len(out)} glyphs)")


if __name__ == "__main__":
    main()
