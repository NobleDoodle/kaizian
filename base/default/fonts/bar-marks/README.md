# Bar Marks

The bar's icons: Material Symbols Rounded (Google, Apache License 2.0), instanced filled,
weight 500, optical size 20, copied into Plane 16 private-use code points U+100100 to
U+1001FF, plus Tailscale's triangle mesh and the three workspace layouts (tiling, scrolling,
floating) drawn by hand on Material's grid. The shell draws them through
`Ui/OpticalGlyph.qml`, which frames a Bar Marks glyph by the box its symbols are drawn in and draws it
1.3 times the icon size, so it reads as large as the solid Nerd Font icons it replaced.

The image installs `bar-marks.ttf` to `/usr/share/fonts/kaizian/` and
`fontconfig/conf.avail/51-bar-marks.conf`, which lets the shell's monospace family reach the
font for those code points. `tools/bar-marks/` rebuilds the font (`bar_font.py`, from the
Material Symbols Rounded variable font) and draws a comparison sheet (`sheet_material.py`).

Which code point is which icon: the names at the top of `tools/bar-marks/bar_font.py`.
