"""Reads the level each piece with no level on Wowhead Forever's gear lists really needs, for data/gear/wowhead-levels.json.

Wowhead's lists (data/gear/wowhead-items.json) give no required level for some pieces: the newer item IDs of
the dungeon sets (Battlegear of Heroism's Breastplate, item level 60), a few world drops, and Blizzard's
placeholders ("DNT HEAD"). Read as level 0, the gear plan took an item-level-60 piece as worn at any level.
Each piece's own page data (Wowhead's item XML) can still give one: its "reqlevel", or a "Requires Level" line
on its tooltip. A piece that comes only out of a container (a quest's box of two set pieces) needs the level
the container needs: the containers named as such a piece's source are read too. Most of the dungeon sets' newer
pieces (Battlegear of Heroism's Breastplate) name no container, though the class boxes a quest gives
("Unstoppable Helm and Chestpiece Set", BOXES) name them on their tooltips: those boxes are read too, with the
pieces they name, and each piece's item set, so tools/build_gear.py can give a piece its box's level by name
within the one set.

Kept per item: l the level it needs (none read, or level 1, which every piece needs: no l), sod 1 when its tooltip says it was added in Season of
Discovery and may not be in Forever, look 0 when it has no look in the game (no display ID: a placeholder),
gone 1 when Wowhead has no such item, set the item set its tooltip names, has the pieces a box's tooltip names.
tools/build_gear.py ships the level, leaves the Season of Discovery
pieces and the placeholders out, and marks the rest as "level not known".

The pieces are every one in wowhead-items.json with no required level and an item level over LOW, or no source
at all, and the containers their sources name. One XML page from www.wowhead.com a request every PAUSE seconds.
What it has read is written as it goes, so a run stopped part way carries on where it stopped; --all reads
every piece again. If Wowhead answers with anything but its XML, it stops there and keeps what it has.

Run: python -I tools/wowhead/levels.py [--all]
Then: python -I tools/build_gear.py
"""

import datetime
import html
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
ITEMS = ROOT / "data" / "gear" / "wowhead-items.json"
OUT = ROOT / "data" / "gear" / "wowhead-levels.json"
AGENT = "jsal-ui data refresh"
URL = "https://www.wowhead.com/forever/item={}&xml"
PAUSE = 1.5
# Item level at or below which a piece with no level is taken as one for any level (a level-1 piece).
LOW = 25
SEASONAL = "Added in Season of Discovery"
REQ = re.compile(r'"reqlevel":(\d+)')
TIP_REQ = re.compile(r"Requires Level (?:<!--rlvl-->)?(\d+)")
LOOK = re.compile(r'<icon displayId="(\d+)"')
SET = re.compile(r"item-set=(\d+)")
OPEN = "Right Click to Open"
# A box's tooltip names its pieces, each in its quality's colour, in one quoted line.
BOX_LINE = re.compile(r'<span class="q">&quot;(.*?)&quot;</span>')
BOX_PIECE = re.compile(r'<span style="color: #[0-9A-Fa-f]{6}">(.*?)</span>')
# The class boxes of the dungeon sets' newer pieces, which a quest at 58 gives ("Immoveable Boots, Legs, and
# Shoulders Set"): the game's Item table's miscellaneous items 227337 to 227404 (the IDs Wowhead has no item for
# read as gone).
BOXES = range(227337, 227405)


class Blocked(Exception):
    pass


def pieces():
    """The pieces to read, and the containers their sources name (wowhead-items.json's sourcemore type 3)."""
    data = json.loads(ITEMS.read_text(encoding="utf-8"))
    out = set()
    for x in data["items"]:
        if not x[3] and (x[4] > LOW or not x[10]):
            out.add(x[0])
            out.update(m[2] for m in x[11] or [] if m and m[1] == 3 and m[2])
    out.update(BOXES)
    return sorted(out)


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            body = response.read().decode("utf-8")
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise Blocked(f"HTTP {e.code} at {url}")
    if "<wowhead>" not in body:
        raise Blocked(f"not Wowhead's XML at {url}: {body[:120]!r}")
    return body


def level_of(item_id):
    """What the item's page data says: see the top."""
    body = fetch(URL.format(item_id))
    if body is None or "<error>" in body:
        return {"gone": 1}
    out = {}
    found = REQ.search(body) or TIP_REQ.search(body)
    # Level 1 says no more than none does: every piece needs level 1.
    if found and int(found.group(1)) > 1:
        out["l"] = int(found.group(1))
    if SEASONAL in body:
        out["sod"] = 1
    look = LOOK.search(body)
    if look and look.group(1) == "0":
        out["look"] = 0
    in_set = SET.search(body)
    if in_set:
        out["set"] = int(in_set.group(1))
    line = BOX_LINE.search(body) if OPEN in body else None
    if line:
        names = [html.unescape(n).strip() for n in BOX_PIECE.findall(line.group(1))]
        if names:
            out["has"] = names
    return out


def save(read):
    lines = ",\n".join(f"{json.dumps(str(i))}:{json.dumps(v, sort_keys=True)}" for i, v in sorted(read.items()))
    text = ("{\"fetched\":" + json.dumps(datetime.date.today().isoformat())
            + ",\n\"items\":{\n" + lines + "\n}}\n")
    OUT.write_text(text, encoding="utf-8", newline="\n")


def main():
    read = {}
    if OUT.exists() and "--all" not in sys.argv[1:]:
        read = {int(i): v for i, v in json.loads(OUT.read_text(encoding="utf-8"))["items"].items()}
    todo = [i for i in pieces() if i not in read]
    print(f"{len(todo)} pieces to read")
    try:
        for n, item_id in enumerate(todo, 1):
            read[item_id] = level_of(item_id)
            if n % 25 == 0 or n == len(todo):
                save(read)
                print(f"{n}/{len(todo)}")
            time.sleep(PAUSE)
    except Blocked as e:
        save(read)
        raise SystemExit(f"stopped: {e}. Kept {len(read)}; run again later to carry on.")
    save(read)
    count = lambda k: sum(1 for v in read.values() if k in v)
    print(f"{count('l')} with a level, {count('sod')} from Season of Discovery, {count('look')} with no look, "
          f"{count('gone')} unknown to Wowhead -> {OUT.name}")


if __name__ == "__main__":
    main()
