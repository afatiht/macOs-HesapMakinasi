# dmgbuild ayarları — scripts/make-dmg.sh tarafından kullanılır.
import os.path

application = defines.get("app")  # noqa: F821  (dmgbuild sağlar)
appname = os.path.basename(application)

format = "UDZO"
compression_level = 9
files = [application]
symlinks = {"Applications": "/Applications"}

# Arka plan: Resources/dmg/background.png (+ @2x). Simgeler oktaki iki uca oturur.
background = "Resources/dmg/background.png"
window_rect = ((200, 140), (600, 380))
icon_locations = {
    appname: (150, 170),
    "Applications": (450, 170),
}

default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
arrange_by = None
label_pos = "bottom"
text_size = 13
icon_size = 104
