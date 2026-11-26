"""Builds jsalUI/Media/Zones/*.jpg: the pictures behind the stretches of the Journal's road.

They are teebling's zone wallpapers (barrens.chat/viewtopic.php?f=5&t=902, 28 Dec 2018), free for
non-commercial use with credit and a link to barrens.chat: the credit is on the road's heading line,
in README.md and in THIRD-PARTY-NOTICES.md. Each is 2560 by 1080 there.

A stretch is 164 to about 680 wide and about 410 tall at the largest window, so each picture is cut to 2 by 1 from
its middle and made 1024 by 512: tall enough to be drawn at its own size or smaller at any window, and the
game cuts each stretch's share from the middle again (Journal\\Page.lua, M.ZoneArt). What a stretch needs to
stay readable is baked in here rather than done in the game: 60% of its colour taken out, then darkened so
its brightest part is about 62 of 255, then drawn 15% of the way to the panel's colour (34, 38, 47). The
game draws the file as it is, with nothing to work out a frame.

JPEG at quality 85: a picture this dark has little in it to lose, and the 38 come to about 1.4 MB.

The originals aren't in this repository. Give the folder they were unpacked to, each named as below.

python tools/build_zone_art.py <folder>
"""
import os
import sys

import numpy as np
from PIL import Image, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "jsalUI", "Media", "Zones")
WIDE, TALL = 1024, 512
QUALITY = 85
COLOUR = 0.4
PEAK = 62
PANEL = (34, 38, 47)
TOWARD_PANEL = 0.15
# The addon's name for each picture, from the original's file name. The zones' map IDs are in
# Journal\Page.lua (Road.PICTURES); the capitals stand in for the six starting zones, which have none.
# Left out, as no levelling zone needs them: stvboat, Timbermaw, ThoriumVerin, Moonglade.
ART = {
    "AlteracMountains": "AlteracMountain",
    "ArathiHighlands": "ArathiHighlands",
    "Ashenvale": "Ashenvale",
    "Azshara": "Azshara",
    "Badlands": "Badlands",
    "BlastedLands": "Blasted Lands",
    "BurningSteppes": "BurningSteppes",
    "Darkshore": "Darkshore",
    "Desolace": "Desolace",
    "Duskwood": "Duskwood",
    "DustwallowMarsh": "Dustwallow",
    "EasternPlaguelands": "EasternPlaguelands",
    "Felwood": "Felwood",
    "Feralas": "Feralas",
    "HillsbradFoothills": "HilsbradFoothills",
    "LochModan": "LochModan",
    "RedridgeMountains": "RedridgeMountains",
    "SearingGorge": "SearingGorge",
    "Silithus": "Silithus",
    "SilverpineForest": "SilverpineForest",
    "StonetalonMountains": "Stonetalon",
    "StranglethornVale": "stv",
    "SwampOfSorrows": "SwampofSorrows",
    "Tanaris": "Tanaris",
    "TheBarrens": "TheBarrens",
    "TheHinterlands": "TheHinterlands",
    "ThousandNeedles": "ThousandNeedles",
    "UnGoroCrater": "UnGoro",
    "WesternPlaguelands": "WesternPlaguelands",
    "Westfall": "Westfall",
    "Wetlands": "Wetlands",
    "Winterspring": "Winterspring",
    "Stormwind": "Stormwind",
    "Ironforge": "Ironforge",
    "Darnassus": "Darnassus",
    "Orgrimmar": "Orgrimmar",
    "ThunderBluff": "ThunderBluff",
    "Undercity": "Undercity",
}


def Treat(im, x=0.5, y=0.5, scale=1.0):
    """Cut to 2 by 1, make it WIDE by TALL, then take out colour, darken and draw toward the panel.

    The cut is the largest 2 by 1 box the picture holds, made `scale` times smaller, centred on (x, y) as
    parts of the picture's width and height and kept inside it: the middle, all of it, unless told otherwise.
    """
    w, h = im.size
    if w / h > WIDE / TALL:
        cw, ch = round(h * WIDE / TALL), h
    else:
        cw, ch = w, round(w * TALL / WIDE)
    cw, ch = round(cw / scale), round(ch / scale)
    left = min(max(0, round(x * w - cw / 2)), w - cw)
    top = min(max(0, round(y * h - ch / 2)), h - ch)
    im = im.crop((left, top, left + cw, top + ch))
    im = im.resize((WIDE, TALL), Image.LANCZOS)
    im = ImageEnhance.Color(im).enhance(COLOUR)
    a = np.asarray(im).astype(float)
    # The brightest part (all but the brightest 1%) is PEAK; the few brighter points are held a little above it.
    a = np.clip(a * PEAK / max(1.0, np.percentile(a.mean(2), 99)), 0, PEAK * 1.15)
    a = a * (1 - TOWARD_PANEL) + np.array(PANEL, float) * TOWARD_PANEL
    return Image.fromarray(np.clip(a + 0.5, 0, 255).astype("uint8"))


def main(src):
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for name, source in sorted(ART.items()):
        im = Treat(Image.open(os.path.join(src, source + ".jpg")).convert("RGB"))
        path = os.path.join(OUT, name + ".jpg")
        im.save(path, "JPEG", quality=QUALITY, optimize=True)
        total += os.path.getsize(path)
        print("%-20s %4d KB" % (name, os.path.getsize(path) // 1024))
    print("%d pictures, %.1f MB" % (len(ART), total / 1048576))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
