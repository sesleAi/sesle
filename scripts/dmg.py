import os

format = "UDZO"
shortcut = "Privacy & Security.inetloc"
files = [os.path.abspath("build/TinyDictate.app"), os.path.abspath("scripts/" + shortcut)]
hide_extensions = [shortcut]
symlinks = {"Applications": "/Applications"}
icon = os.path.abspath("Resources/AppIcon.icns")
background = os.path.abspath("build/background.png")
window_rect = ((240, 190), (600, 490))
icon_locations = {"TinyDictate.app": (151, 190), "Applications": (449, 190), shortcut: (115, 378)}
icon_size = 92
text_size = 14
show_toolbar = show_status_bar = show_pathbar = show_sidebar = False
