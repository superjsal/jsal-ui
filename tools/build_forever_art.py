"""Builds jsalUI/Media/Maps/Road/*.jpg: the pictures behind Forever's own dungeons on the Journal's road.

Forever's own dungeons have no wallpaper of teebling's, so each shows the first floor of Santiago Reyes's map of it
(jsalUI/Media/Maps, see build_map_art.py), made the way the zone and dungeon pictures are (build_zone_art.Treat:
cut 2 by 1 from the middle, 1024 by 512, the same colour, darkness and pull toward the panel). His credit is under
the road while one is in view (Journal\\Page.lua, Road.FOREVER).

Each picture is the dungeon's own entry, in this table and in Road.FOREVER, so one can be swapped for another
picture on its own: give a different source here (any picture, a path from the repository's root), build again,
and change or take out that dungeon's credit in Road.FOREVER.

python tools/build_forever_art.py
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)  # python -I leaves the script's own folder off the path
from build_zone_art import QUALITY, Treat  # noqa: E402

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "jsalUI", "Media", "Maps", "Road")
# The addon's name for each, and the picture it is made from: the dungeon's first floor on the Map tab.
PLACES = {
    "hallofthanes": "jsalUI/Media/Maps/hallofthanes.jpg",
    "lordaeron": "jsalUI/Media/Maps/lordaeron.jpg",
    "excavation": "jsalUI/Media/Maps/excavation.jpg",
    "dalaran": "jsalUI/Media/Maps/dalaran2.jpg",
    "drowned": "jsalUI/Media/Maps/drowned1.jpg",
    "kroldok": "jsalUI/Media/Maps/kroldok.jpg",
    "alcaz": "jsalUI/Media/Maps/alcaz1.jpg",
    "blackmaw": "jsalUI/Media/Maps/blackmaw1.jpg",
    "shaper": "jsalUI/Media/Maps/shaper1.jpg",
}


def main():
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for name, source in sorted(PLACES.items()):
        im = Treat(Image.open(os.path.join(ROOT, source)).convert("RGB"))
        path = os.path.join(OUT, name + ".jpg")
        im.save(path, "JPEG", quality=QUALITY, optimize=True)
        total += os.path.getsize(path)
        print("%-14s %4d KB" % (name, os.path.getsize(path) // 1024))
    print("%d pictures, %.2f MB" % (len(PLACES), total / 1048576))


if __name__ == "__main__":
    main()
