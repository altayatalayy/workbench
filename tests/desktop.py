from pathlib import Path

from gi.repository import Gio, GLib

app = next(app for app in Gio.AppInfo.get_all() if app.get_id() == "Alacritty.desktop")
assert app.should_show(), "Alacritty is hidden from the application menu"

icon = app.get_icon().to_string()
icon_path = Path("icons/hicolor/scalable/apps") / f"{icon}.svg"
assert any((Path(root) / icon_path).is_file() for root in GLib.get_system_data_dirs()), icon_path
