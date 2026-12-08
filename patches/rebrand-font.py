#!/usr/bin/env python3
"""Puts the Kaizian mark in Omarchy's icon font in place of the Omarchy logo (U+E900),
which the bar's menu button and the shell's own notifications draw.

  rebrand-font.py <omarchy.ttf> <polygons.json from kaizian-art glyph-json>

Needs fontTools (python3-fonttools). The mark keeps the old glyph's advance and
is fitted, centered, into the em square, which Omarchy's logo filled.

The mark is also U+10CA00, for text in a terminal: there the font can't be chosen, and the
Nerd Fonts have their COBOL icon at U+E900.
"""
import json
import sys

from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

font_path, polys_path = sys.argv[1], sys.argv[2]
polys = json.load(open(polys_path))
font = TTFont(font_path)
glyph_name = font.getBestCmap().get(0xE900)
if not glyph_name:
    sys.exit("rebrand-font: the font has no U+E900")
glyphs = font.getGlyphSet()
advance = font["hmtx"][glyph_name][0]
# Not the old glyph's bounds: on a second run those are the mark's own.
gx0, gy0, gx1, gy1 = 0, 0, advance, font["head"].unitsPerEm

xs = [x for p in polys for x, _ in p]
ys = [y for p in polys for _, y in p]
mx0, mx1, my0, my1 = min(xs), max(xs), min(ys), max(ys)
k = min((gx1 - gx0) / (mx1 - mx0), (gy1 - gy0) / (my1 - my0))
ox = gx0 + ((gx1 - gx0) - (mx1 - mx0) * k) / 2
oy = gy0 + ((gy1 - gy0) - (my1 - my0) * k) / 2

pen = TTGlyphPen(glyphs)
for p in polys:
    # y flips (the mark is y down, fonts are y up); reversing keeps outer contours clockwise.
    pts = [(round(ox + (x - mx0) * k), round(oy + (my1 - y) * k)) for x, y in reversed(p)]
    pen.moveTo(pts[0])
    for q in pts[1:]:
        pen.lineTo(q)
    pen.closePath()
font["glyf"][glyph_name] = pen.glyph()
font["glyf"][glyph_name].recalcBounds(font["glyf"])
# Renderers move a glyph's left edge to this bearing: the old logo's would shift the mark.
font["hmtx"][glyph_name] = (advance, font["glyf"][glyph_name].xMin)
wide = [t for t in font["cmap"].tables if t.isUnicode() and t.format == 12]
if not wide:
    sys.exit("rebrand-font: no character map that reaches U+10CA00")
for t in wide:
    t.cmap[0x10CA00] = glyph_name
font.save(font_path)
print(f"rebrand-font: U+E900 and U+10CA00 ({glyph_name}) are the Kaizian mark")
