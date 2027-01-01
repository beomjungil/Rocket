from pathlib import Path

app = Path(".build/dist/Rocket.app").resolve()
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents/Resources/SilverRocket.icns")
icon_locations = {"Rocket.app": (210, 122), "Applications": (210, 329)}
window_rect = ((220, 180), (420, 512))
icon_size = 128
text_size = 14
show_status_bar = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
format = "UDZO"
background = str(Path("scripts/Dock.png").resolve())
