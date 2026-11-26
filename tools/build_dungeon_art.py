"""Builds jsalUI/Media/Dungeons/*.jpg: a picture of each dungeon and raid, for the Journal.

They are teebling's dungeon and raid wallpapers, from the same thread and on the same terms as the zone
pictures (barrens.chat/viewtopic.php?f=5&t=902: free for non-commercial use with credit and a link to
barrens.chat; credited in README.md and THIRD-PARTY-NOTICES.md). Each is 2560 by 1080 there.

Each is made as the zone pictures are (build_zone_art.Treat: 2 by 1, 1024 by 512, the same colour, darkness
and pull toward the panel), but cut where the place shows best rather than from the middle. The game cuts a
narrow stretch's share from the file's middle again, as little as its middle fifth (164 by 410 of a 2 by 1
picture), so each box below puts what makes the place known there: the Deadmines' ship, the Stockade's
prisoners and gate, Onyxia herself. A box is (file, x, y, scale): the largest 2 by 1 box the picture holds, made `scale`
times smaller, centred at x across and y down, each a part of the picture's width and height; it must fit inside.

Where a place has more than one picture (the "bonus" ones), the one that reads best in that narrow middle
is used, and the rest are left out: brdbonus (a plain tunnel; brd has the Ring of Law), bwl (a wall and a
sunset; bwlbonus has Chromaggus), dire maul and dmbonus (a dark path; a part of the arcade dmbonus2 shows
whole), downs (too dark to read; downsbonus has the heap of bones), gnomerbonus (a platform; gnomer has the
crane and cogs), maraudonbonus 1 to 3 (an orange cave, a dark grotto, falls with nothing else; maraudon has
the falls and the elementals), scarletbonus and scarletbonus2 (the cathedral from outside is a wall and a
spire in a narrow slice, and the graveyard; scarlet has the Crusade's banner), sunkenbonus (a doorway less
plain than the main hall), ubs (dark walls; ubrsbonus has the rookery's eggs and whelps), zulfarbonus (the
temple stairs read as a plain ramp once dimmed; zulfarrak has a troll idol). Not dungeons, so not used:
brmountain, elwynn, lordaeron, mulgorebonus, stormwind, utherstomb.

python tools/build_dungeon_art.py <folder>   (the folder the originals were unpacked to, bonus\\ inside it)
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)  # python -I leaves the script's own folder off the path
from build_zone_art import QUALITY, Treat  # noqa: E402

OUT = os.path.join(os.path.dirname(HERE), "jsalUI", "Media", "Dungeons")
# The addon's name for each, the original it is cut from, and its box (x, y, scale).
PLACES = {
    "ragefire": ("ragefire.jpg", 0.57, 0.68, 1.7),
    "wailingcaverns": ("wailing caverns.jpg", 0.5, 0.5, 1.0),
    "deadmines": ("deadmines.jpg", 0.3, 0.5, 1.5),
    "shadowfang": ("shadowfang.jpg", 0.5, 0.5, 1.0),
    "blackfathom": ("blackfathom.jpg", 0.53, 0.5, 1.0),
    "stockade": ("stockades.jpg", 0.52, 0.45, 1.6),
    "gnomeregan": ("gnomer.jpg", 0.45, 0.5, 1.0),
    "razorfenkraul": ("kraul.jpg", 0.74, 0.5, 1.7),
    "scarletmonastery": ("scarlet.jpg", 0.38, 0.45, 1.2),
    "razorfendowns": ("bonus/downsbonus.jpg", 0.68, 0.6, 1.4),
    "uldaman": ("uldaman.jpg", 0.45, 0.4, 1.3),
    "zulfarrak": ("zulfarrak.jpg", 0.72, 0.45, 1.6),
    "maraudon": ("maraudon.jpg", 0.57, 0.5, 1.0),
    "sunkentemple": ("sunken.jpg", 0.52, 0.5, 1.0),
    "blackrockdepths": ("brd.jpg", 0.53, 0.5, 1.0),
    "lowerblackrockspire": ("lbs.jpg", 0.27, 0.55, 1.7),
    "upperblackrockspire": ("bonus/ubrsbonus.jpg", 0.6, 0.55, 2.0),
    "diremaul": ("bonus/dmbonus2.jpg", 0.6, 0.5, 1.1),
    "scholomance": ("scholo.jpg", 0.62, 0.5, 1.15),
    "stratholme": ("stratholme.jpg", 0.45, 0.5, 1.0),
    "moltencore": ("moltencore.jpg", 0.45, 0.5, 1.0),
    "onyxia": ("onyxia.jpg", 0.3, 0.58, 1.6),
    "blackwinglair": ("bonus/bwlbonus.jpg", 0.29, 0.45, 1.6),
    "zulgurub": ("zulgurub.jpg", 0.25, 0.5, 1.7),
    "ruinsofahnqiraj": ("aq20.jpg", 0.67, 0.45, 1.3),
    "templeofahnqiraj": ("aq40.jpg", 0.55, 0.5, 1.0),
    "naxxramas": ("naxx.jpg", 0.56, 0.55, 1.15),
}


def Picture(src, name):
    """The place's picture, cut and treated, as it is saved."""
    source, x, y, scale = PLACES[name]
    im = Image.open(os.path.join(src, source)).convert("RGB")
    # A box that doesn't fit would be pushed back inside the picture, away from where it says: say so instead.
    w, h = im.size
    cw, ch = h * 2 / scale, h / scale
    if min(x * w, w - x * w) < cw / 2 - 1 or min(y * h, h - y * h) < ch / 2 - 1:
        raise ValueError("%s: the box at %.2f, %.2f doesn't fit at scale %.2f" % (name, x, y, scale))
    return Treat(im, x, y, scale)


def main(src):
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for name in sorted(PLACES):
        path = os.path.join(OUT, name + ".jpg")
        Picture(src, name).save(path, "JPEG", quality=QUALITY, optimize=True)
        total += os.path.getsize(path)
        print("%-20s %4d KB" % (name, os.path.getsize(path) // 1024))
    print("%d pictures, %.2f MB" % (len(PLACES), total / 1048576))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
