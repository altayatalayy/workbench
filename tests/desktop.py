from pathlib import Path

from gi.repository import Gio, GLib

app = next(app for app in Gio.AppInfo.get_all() if app.get_id() == "Alacritty.desktop")
assert app.should_show(), "Alacritty is hidden from the application menu"

icon = app.get_icon().to_string()
assert any(
    path.is_file()
    for root in GLib.get_system_data_dirs()
    for path in Path(root, "icons").glob(f"*/*/apps/{icon}.*")
), f"Missing icon for {icon}"
