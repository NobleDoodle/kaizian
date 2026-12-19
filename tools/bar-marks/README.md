# Bar Marks, the build

`default/fonts/bar-marks/bar-marks.ttf` is built here from Material Symbols Rounded:

    uv run --with fonttools --with skia-pathops --with pillow python bar_font.py

`bar_font.py` instances the variable font (FILL 1, wght 500, opsz 20, GRAD 0) and copies the
icons it names into Plane 16; `build.py` supplies Tailscale's mesh; `sheet_material.py`
draws every icon beside the Nerd Font glyph it replaces. The scripts read the source fonts
from the paths at their top; point `NERD`, `NERD_FALLBACK` and the Material variable font
at copies on the build machine. Material Symbols: Apache License 2.0.
