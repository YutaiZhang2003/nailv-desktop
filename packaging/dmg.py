"""Finder window for the macOS release. Run with dmgbuild, not directly."""
from pathlib import Path

application = Path(defines["app"]).resolve()
art = Path(defines["art"]).resolve()
format = "UDZO"
filesystem = "HFS+"
# Include the actual app size, rounded file sizes and filesystem overhead.
size = None
guide = application.parent / "使用说明.txt"
files = [str(application), str(guide)]
symlinks = {"Applications": "/Applications"}
background = str(art / "install.png")
icon = str(application / "Contents" / "Resources" / "Together.icns")
window_rect = ((230, 135), (680, 500))
icon_locations = {application.name: (169, 218), "Applications": (511, 218), guide.name: (340, 341)}
default_view = "icon-view"
icon_size = 104
text_size = 13
show_status_bar = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_item_info = False
show_icon_preview = False
# Leave Finder's extension preference alone. SetFile on the signed .app
# would put a FinderInfo attribute on it and invalidate strict verification.
