#!/usr/bin/env python3
"""Ask the desktop's file chooser (the xdg-desktop-portal FileChooser) for one image and print
its path; print nothing when the dialog is cancelled. Used by Settings > Wallpaper.

    pick_image.py <title> [start folder]
"""
import sys
from urllib.parse import unquote, urlparse

from gi.repository import Gio, GLib

title = sys.argv[1] if len(sys.argv) > 1 else "Choose an image"
start = sys.argv[2] if len(sys.argv) > 2 else ""

bus = Gio.bus_get_sync(Gio.BusType.SESSION)
loop = GLib.MainLoop()
result = {"path": ""}


def on_response(_conn, _sender, _path, _iface, _signal, params):
    code, results = params.unpack()
    if code == 0 and results.get("uris"):
        uri = urlparse(results["uris"][0])
        if uri.scheme == "file":
            result["path"] = unquote(uri.path)
    loop.quit()


options = {
    "modal": GLib.Variant("b", True),
    "multiple": GLib.Variant("b", False),
    "filters": GLib.Variant("a(sa(us))", [("Images", [(1, "image/*")])]),
}
if start:
    options["current_folder"] = GLib.Variant("ay", start.encode() + b"\0")

reply = bus.call_sync(
    "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
    "org.freedesktop.portal.FileChooser", "OpenFile",
    GLib.Variant("(ssa{sv})", ("", title, options)),
    GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, -1, None)
handle = reply.unpack()[0]
bus.signal_subscribe("org.freedesktop.portal.Desktop", "org.freedesktop.portal.Request", "Response",
                     handle, None, Gio.DBusSignalFlags.NO_MATCH_RULE, on_response)
loop.run()
if result["path"]:
    print(result["path"])
