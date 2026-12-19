#!/usr/bin/env python3
"""Draw sheet-material.png: today's bar icons beside Material Symbols Rounded.

Material Symbols is instanced filled (FILL 1), medium (wght 500), at its
smallest optical size (opsz 20, drawn for icons about bar size), GRAD 0.

Both columns are drawn the way the bar draws icons: OpticalGlyph scales
each glyph's ink so its longer side fills Style.bar.iconSize. A new symbol
that would look heavier than the icon it replaces is fit smaller, to the
same optical size (sheet.py's measure); bar_font.py's frame does that on
the bar. States of one widget share one size. Colors follow the live bar:
red only for Agents alarming and network restricted.

    uv run --with pillow --with fonttools python sheet_material.py
"""
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
BG, FG, DIM, ACTIVE = "#12281d", "#ece3cf", "#8fa596", "#cb626b"  # Joyful
NERD = "/usr/share/fonts/truetype/jetbrains-mono-nerd/JetBrainsMonoNerdFont-Regular.ttf"
NERD_FALLBACK = NERD
KAIZIAN = "/usr/share/fonts/kaizian/kaizian.ttf"
MARKS = str(HERE / "bar-marks.ttf")
LABEL = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
VARIABLE = "/usr/share/fonts/TTF/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf"
AXES = {"FILL": 1, "wght": 500, "opsz": 20, "GRAD": 0}
MAT = str(HERE / "dist" / "material-symbols-rounded-fill-500-20.ttf")
T = True

# (widget, state, current font, cp, new font, Material name or custom cp, triggered, size group)
ROWS = [
    ("Menu", "Kaizian button", KAIZIAN, 0xE900, MAT, "grid_view", False, None),
    ("Agents", "Normal", NERD, 0xF16A3, MAT, "smart_toy", False, "agents"),
    ("", "Alarming", NERD, 0xF16A3, MAT, "smart_toy", T, "agents"),
    ("Network", "Wi-Fi full", NERD, 0xF0928, MAT, "signal_wifi_4_bar", False, "wifi"),
    ("", "Wi-Fi weak", NERD, 0xF091F, MAT, "network_wifi_1_bar", False, "wifi"),
    ("", "Wi-Fi off", NERD, 0xF092E, MAT, "signal_wifi_off", False, "wifi"),
    ("", "Restricted", NERD, 0xF0929, MAT, "signal_wifi_4_bar", T, "wifi"),
    ("", "Ethernet", NERD, 0xF0200, MAT, "lan", False, None),
    ("Audio", "Volume high", NERD, 0xF028, MAT, "volume_up", False, "vol"),
    ("", "Volume low", NERD, 0xF026, MAT, "volume_down", False, "vol"),
    ("", "Muted", NERD, 0xEEE8, MAT, "volume_off", False, "vol"),
    ("", "Headphones", NERD, 0xF02CB, MAT, "headphones", False, None),
    ("Microphone", "On (MV7+)", NERD, 0xED03, MAT, "mic", False, "mic"),
    ("", "Muted", NERD, 0xEFC6, MAT, "mic_off", False, "mic"),
    ("Bluetooth", "On", NERD, 0xF00AF, MAT, "bluetooth", False, "bt"),
    ("", "Connected", NERD, 0xF00B1, MAT, "bluetooth_connected", False, "bt"),
    ("", "Off", NERD, 0xF00B2, MAT, "bluetooth_disabled", False, "bt"),
    ("Power", "Battery full", NERD, 0xF0079, MAT, "battery_full", False, "bat"),
    ("", "Battery 60%", NERD, 0xF007F, MAT, "battery_4_bar", False, "bat"),
    ("", "Battery low", NERD, 0xF007B, MAT, "battery_1_bar", False, "bat"),
    ("", "Charging", NERD, 0xF0085, MAT, "battery_charging_full", False, "bat"),
    ("Weather", "Clear", NERD, 0xE30D, MAT, "clear_day", False, None),
    ("", "Clear night", NERD, 0xE32B, MAT, "bedtime", False, None),
    ("", "Partly cloudy", NERD, 0xE302, MAT, "partly_cloudy_day", False, None),
    ("", "Cloudy", NERD, 0xE33D, MAT, "cloud", False, None),
    ("", "Rain", NERD, 0xE308, MAT, "rainy", False, None),
    ("", "Snow", NERD, 0xE30A, MAT, "weather_snowy", False, None),
    ("", "Thunder", NERD, 0xE31D, MAT, "thunderstorm", False, None),
    ("", "Fog", NERD, 0xE313, MAT, "foggy", False, None),
    ("System update", "", NERD, 0xF021, MAT, "sync", False, None),
    ("Indicators", "Do not disturb", NERD, 0xF009B, MAT, "notifications_off", False, None),
    ("", "Stay awake", NERD, 0xEF59, MAT, "coffee", False, None),
    ("", "Screen recording", NERD, 0xF0EC2, MAT, "screen_record", False, None),
    ("", "Night light", NERD, 0xF050E, MAT, "nightlight", False, None),
    ("", "Reminder", NERD, 0xF088C, MAT, "alarm", False, None),
    ("Tailscale", "drawn in QML today", None, None, MARKS, 0x100160, False, None),
]

BAR = ["grid_view", "clear_day", "sync", "smart_toy", "bluetooth_connected",
       "signal_wifi_4_bar", "mic_off", "volume_up", "battery_4_bar"]
BAR_NOW = [(KAIZIAN, 0xE900), (NERD, 0xE30D), (NERD, 0xF021), (NERD, 0xF16A3), (NERD, 0xF00B1),
           (NERD, 0xF0928), (NERD, 0xEFC6), (NERD, 0xF028), (NERD, 0xF007F)]

S = 2  # draw at 2x
BIG = 400  # px the masks are cut at
_cmaps = {}


def instance():
    out = Path(MAT)
    if not out.exists():
        out.parent.mkdir(exist_ok=True)
        instantiateVariableFont(TTFont(VARIABLE), AXES).save(out)
    return out


def codepoint(path, ref):
    if isinstance(ref, int):
        return ref
    if path not in _cmaps:
        rev = {}
        for cp, name in TTFont(path).getBestCmap().items():
            rev.setdefault(name, cp)
        _cmaps[path] = rev
    return _cmaps[path][ref]


def resolve(path, cp):
    if path == NERD:
        if NERD not in _cmaps:
            _cmaps[NERD] = TTFont(NERD, fontNumber=0).getBestCmap()
        if cp not in _cmaps[NERD]:
            return NERD_FALLBACK
    return path


def ink(path, cp):
    """The glyph's ink, cropped, as an L image."""
    f = ImageFont.truetype(resolve(path, cp), BIG)
    mask = f.getmask(chr(cp), mode="L")
    im = Image.frombytes("L", mask.size, bytes(mask))
    return im.crop(im.getbbox())


def ratio(im):
    """Optical size over the longer side; what the bar's fit leaves to judge."""
    side = max(im.size)
    area = sum(i * n for i, n in enumerate(im.histogram())) / 255
    return (side * area ** 0.5) ** 0.5 / side


def fits():
    """Per row: the share of the icon size the new symbol fills (<= 1)."""
    out, first = [], {}
    for wdg, state, cf, cc, nf, nref, trig, group in ROWS:
        if group in first:
            out.append(first[group])
            continue
        if cf is None:
            out.append(None)
            continue
        k = min(1.0, ratio(ink(cf, cc)) / ratio(ink(nf, codepoint(nf, nref))))
        out.append(k)
        if group:
            first[group] = k
    known = sorted(k for k in out if k is not None)
    return [k if k is not None else known[len(known) // 2] for k in out]


def paint(im, path, cp, cx, cy, size, color, share=1.0):
    """Draw like OpticalGlyph: ink's longer side = size * share, centered."""
    g = ink(path, cp)
    scale = size * share * S / max(g.size)
    g = g.resize((max(1, round(g.width * scale)), max(1, round(g.height * scale))), Image.LANCZOS)
    solid = Image.new("RGB", g.size, color)
    im.paste(solid, (round(cx * S - g.width / 2), round(cy * S - g.height / 2)), g)


def label(d, size):
    return ImageFont.truetype(LABEL, size * S)


def main():
    instance()
    shares = fits()
    rh, top, w = 46, 104, 760
    h = top + rh * len(ROWS) + 180
    im = Image.new("RGB", (w * S, h * S), BG)
    d = ImageDraw.Draw(im)
    d.text((24 * S, 22 * S), "Bar icons: Material Symbols Rounded, filled", font=label(d, 20), fill=FG)
    d.text((24 * S, 52 * S), "FILL 1, weight 500, opsz 20. Drawn as the bar draws icons (longer side = icon size); "
           "% = share of that size.", font=label(d, 12), fill=DIM)
    cols = {"widget": 24, "state": 150, "now": 330, "new": 420, "src": 480}
    for k in ("now", "new"):
        d.text((cols[k] * S, (top - 16) * S), k.upper(), font=label(d, 10), fill=DIM, anchor="mm")
    for i, (wdg, state, cf, cc, nf, nref, trig, _) in enumerate(ROWS):
        y = top + i * rh + rh / 2
        if wdg and i:
            d.line((24 * S, (y - rh / 2) * S, (w - 24) * S, (y - rh / 2) * S), fill="#24402f", width=S)
        color = ACTIVE if trig else FG
        d.text((cols["widget"] * S, y * S), wdg, font=label(d, 13), fill=FG, anchor="lm")
        d.text((cols["state"] * S, y * S), state, font=label(d, 13), fill=DIM, anchor="lm")
        if cf is None:
            d.text((cols["now"] * S, y * S), "—", font=label(d, 14), fill=DIM, anchor="mm")
        else:
            paint(im, cf, cc, cols["now"], y, 28, color)
        ncp = codepoint(nf, nref)
        paint(im, nf, ncp, cols["new"], y, 28, color, shares[i])
        src = f"custom (Bar Marks) U+{ncp:X}" if nf == MARKS else f"{nref}"
        d.text((cols["src"] * S, y * S), f"{round(shares[i] * 100):>3}%   {src}", font=label(d, 12), fill=DIM, anchor="lm")
    y = top + rh * len(ROWS) + 24
    d.text((24 * S, y * S), "At bar size (13 px icons, as with your 13 px base size), mic muted",
           font=label(d, 13), fill=FG)
    share_of = {nref: shares[i] for i, r in reversed(list(enumerate(ROWS))) for nref in [r[5]]}
    for j, (name, items) in enumerate((("now", BAR_NOW), ("Material", [(MAT, n) for n in BAR]))):
        yy = y + 40 + j * 42
        d.rounded_rectangle((110 * S, (yy - 16) * S, 520 * S, (yy + 16) * S), radius=8 * S, fill="#0c1c14")
        d.text((24 * S, yy * S), name, font=label(d, 13), fill=DIM, anchor="lm")
        for k, (f, ref) in enumerate(items):
            share = share_of.get(ref, 1.0) if j else 1.0
            paint(im, f, codepoint(f, ref), 135 + k * 44, yy, 13, FG, share)
    out = HERE / "sheet-material.png"
    im.save(out)
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
