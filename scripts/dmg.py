import os

format = "UDZO"
files = [os.path.abspath("build/TinyDictate.app")]
symlinks = {"Applications": "/Applications"}
icon = os.path.abspath("Resources/AppIcon.icns")
background = os.path.abspath("build/background.png")
window_rect = ((240, 190), (600, 360))
icon_locations = {"TinyDictate.app": (151, 190), "Applications": (449, 190)}
icon_size = 104
text_size = 14
show_toolbar = show_status_bar = show_pathbar = show_sidebar = False
