"""Reads what each bought piece of gear asks of a player from Wowhead Forever, for data/gear/wowhead-requires.json.

A vendor's piece can need a standing with a faction ("Requires Everlook - Friendly" on its tooltip), and a
PvP piece a rank ("Requires Knight-Captain / Legionnaire (Rank 8)"). Wowhead's lists, which
data/gear/wowhead-items.json is read from, hold neither, and the game's ItemSparse lacks many of Forever's
newer pieces. Some tooltips also say "Added in Season of Discovery. May not be in WoW: Forever.":
Wowhead lists the piece, but Forever may not have it. tools/build_gear.py ships the rank and the standing,
by number, and leaves those pieces out.

The pieces are every one wowhead-items.json has as sold by a vendor or for PvP, and the eight
Emboldened Seals an epic PvP piece's upgrade takes (their tooltips carry the rank; the pieces' don't).
Each is one tooltip from nether.wowhead.com, a request every PAUSE seconds. A faction a tooltip names
without a link (Barkskin Burrow, Warsong Gulch's two) is looked up once by name in Wowhead's search.
What it has read is written as it goes, so a run stopped part way carries on where it stopped; --all
reads every piece again. If Wowhead answers with anything but a tooltip (a page asking for a human
check), it stops there and keeps what it has.

Kept per item: r the rank, f the faction's ID, s the standing (the game's numbers: 3 Neutral,
4 Friendly, 5 Honored, 6 Revered, 7 Exalted), fn a faction's name no ID was found for, sod 1 for a
Season of Discovery piece, gone 1 when Wowhead has no such item; {} when it asks nothing.

Run: python -I tools/wowhead/requires.py [--all]
Then: python -I tools/build_gear.py
"""

import datetime
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
ITEMS = ROOT / "data" / "gear" / "wowhead-items.json"
OUT = ROOT / "data" / "gear" / "wowhead-requires.json"
AGENT = "jsal-ui data refresh"
URL = "https://nether.wowhead.com/forever/tooltip/item/{}?dataEnv=&locale=0"
SEARCH = "https://www.wowhead.com/forever/search/suggestions-template?q={}"
PAUSE = 1.5
# wowhead-items.json's source kinds: 3 PvP, 5 vendor.
BOUGHT = {3, 5}
# The Premier Emboldened Seals (wrist, belt, feet, hands, legs, shoulder, chest, head).
SEALS = (275240, 275244, 275243, 275239, 275242, 275229, 275238, 275241)
STANDING = {"Hated": 0, "Hostile": 1, "Unfriendly": 2, "Neutral": 3, "Friendly": 4, "Honored": 5,
            "Revered": 6, "Exalted": 7}
RANK = re.compile(r"Requires [^<]*? \(Rank (\d+)\)")
FACTION = re.compile(r"Requires (?:<a href=\"/forever/faction=(\d+)[^\"]*\"[^>]*>[^<]+</a>|([^<>]+?)) - ("
                     + "|".join(STANDING) + r")(?=<)")
SEASONAL = "Added in Season of Discovery"


class Blocked(Exception):
    pass


def pieces():
    data = json.loads(ITEMS.read_text(encoding="utf-8"))
    out = {x[0] for x in data["items"] if BOUGHT & set(x[10] or [])}
    return sorted(out | set(SEALS))


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            body = response.read().decode("utf-8")
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise Blocked(f"HTTP {e.code} at {url}")
    try:
        return json.loads(body)
    except ValueError:
        raise Blocked(f"not a tooltip at {url}: {body[:120]!r}")


def faction_id(name):
    """A faction's ID by its name, from Wowhead's search; None when it has no faction of that name."""
    found = fetch(SEARCH.format(urllib.parse.quote(name))) or {}
    for r in found.get("results") or []:
        if r.get("type") == 8 and r.get("name") == name:
            return int(r["id"])
    return None


def requires_of(item_id, factions):
    """What the item's tooltip asks: see the top."""
    data = fetch(URL.format(item_id))
    if data is None:
        return {"gone": 1}
    tip = data.get("tooltip") or ""
    out = {}
    rank = RANK.search(tip)
    if rank:
        out["r"] = int(rank.group(1))
    faction = FACTION.search(tip)
    if faction:
        fid, name, standing = faction.groups()
        if fid is None:
            if name not in factions:
                time.sleep(PAUSE)
                factions[name] = faction_id(name)
            fid = factions[name]
        if fid is None:
            out["fn"] = name
        else:
            out["f"] = int(fid)
        out["s"] = STANDING[standing]
    if SEASONAL in tip:
        out["sod"] = 1
    return out


def save(read, factions):
    lines = ",\n".join(f"{json.dumps(str(i))}:{json.dumps(v, sort_keys=True)}" for i, v in sorted(read.items()))
    text = ("{\"fetched\":" + json.dumps(datetime.date.today().isoformat())
            + ",\n\"factions\":" + json.dumps(factions, sort_keys=True)
            + ",\n\"items\":{\n" + lines + "\n}}\n")
    OUT.write_text(text, encoding="utf-8", newline="\n")


def main():
    read, factions = {}, {}
    if OUT.exists() and "--all" not in sys.argv[1:]:
        old = json.loads(OUT.read_text(encoding="utf-8"))
        read = {int(i): v for i, v in old["items"].items()}
        factions = old.get("factions", {})
    todo = [i for i in pieces() if i not in read]
    print(f"{len(todo)} pieces to read")
    try:
        for n, item_id in enumerate(todo, 1):
            read[item_id] = requires_of(item_id, factions)
            if n % 25 == 0 or n == len(todo):
                save(read, factions)
                print(f"{n}/{len(todo)}")
            time.sleep(PAUSE)
    except Blocked as e:
        save(read, factions)
        raise SystemExit(f"stopped: {e}. Kept {len(read)}; run again later to carry on.")
    save(read, factions)
    count = lambda k: sum(1 for v in read.values() if k in v)
    print(f"{count('r')} with a rank, {count('s')} with a standing ({count('fn')} of an unknown faction), "
          f"{count('sod')} from Season of Discovery, {count('gone')} unknown to Wowhead -> {OUT.name}")


if __name__ == "__main__":
    main()
