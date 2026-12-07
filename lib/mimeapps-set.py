#!/usr/bin/env python3
"""mimeapps-set.py <mimeapps.list> <desktop-id> <mime-type...>

Sets each type's default in [Default Applications], keeping every other line, as
`xdg-mime default` and `xdg-settings set default-web-browser` write them."""
import configparser
import sys

path, desktop, types = sys.argv[1], sys.argv[2], sys.argv[3:]
c = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=False)
c.optionxform = str
c.read(path)
if not c.has_section("Default Applications"):
    c.add_section("Default Applications")
for mime in types:
    c.set("Default Applications", mime, desktop)
with open(path, "w") as f:
    c.write(f, space_around_delimiters=False)
