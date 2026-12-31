from pathlib import Path

app = Path(".build/dist/Rocket.app").resolve()
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents/Resources/SilverRocket.icns")
icon_locations = {"Rocket.app": (145, 138), "Applications": (415, 138)}
window_rect = ((220, 180), (560, 295))
icon_size = 112
text_size = 14
show_status_bar = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
format = "UDZO"
