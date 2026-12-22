"""Nautilus: "Send via LocalSend" on selected files and folders.

The selection goes to kaizian-menu-share, which hands it to Kaizian's LocalSend panel (the
receiver holds LocalSend's port, so the LocalSend app cannot start beside it) and falls back
to the app when the panel is off.
"""

import os
import shutil

from gi import require_version

require_version("Nautilus", "4.0")  # Debian 13: Nautilus-4.0.typelib

from gi.repository import GObject, Gio, Nautilus  # noqa: E402


def share_command(paths):
    """The command that shares these paths, or None without kaizian-menu-share."""
    share = shutil.which("kaizian-menu-share")
    if not share or not paths:
        return None
    mode = "folder" if len(paths) == 1 and os.path.isdir(paths[0]) else "file"
    return [share, mode, *paths]


def selected_paths(files):
    paths = []
    for file in files:
        location = file.get_location()
        path = location.get_path() if location else None
        if path and path not in paths:
            paths.append(path)
    return paths


class SendViaLocalSendAction(GObject.GObject, Nautilus.MenuProvider):
    def _on_activate(self, _menu, command):
        Gio.Subprocess.new(command, Gio.SubprocessFlags.NONE)

    def get_file_items(self, *args):
        files = args[0] if len(args) == 1 else args[1]
        paths = selected_paths(files)
        command = share_command(paths)
        if not command:
            return []
        item = Nautilus.MenuItem(
            name="LocalSendNautilus::send_via_localsend",
            label="Send via LocalSend" if len(paths) == 1 else "Send selected via LocalSend",
            icon="localsend",
        )
        item.connect("activate", self._on_activate, command)
        return [item]
