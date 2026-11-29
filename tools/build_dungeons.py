"""Builds jsalUI/Dungeons/DungeonData.lua: Forever's dungeons and raids, and their bosses in order.

From the game's own files (data/dungeons/, CSV from wago.tools for the build named below):
LFGDungeons is the list of dungeons the game offers, with the level each is tuned to in
ContentTuning (MinLevelSquish) and its faction (0 Horde, 1 Alliance, -1 both); Map says which
map each one is and whether it's a raid; DungeonEncounter has each map's bosses, with the ID the
game's ENCOUNTER_END event reports and their order; Achievement (kept as ID, Title_lang, Category)
has the Statistics window's Boss Kills list, which each boss's kills are also read from. Season of Discovery's versions of some
dungeons are in the files too, under their own difficulties (198, 201, 215); Forever uses 0 and 1.

Where each entrance is isn't in the files, so it's below (Forever's new dungeons from Blizzard's
own announcement; the five the 13 Nov 2026 build added, from Wowhead Forever's dungeon list,
/forever/guide/dungeons-overview-locations-details). Blackrock Spire and Dire Maul are one map
each in the files but separate dungeons in the list, so their bosses are split by wing below.

After a patch: fetch the four tables again for the new build
(https://wago.tools/db2/<Table>/csv?build=<build>; Map is kept as ID, MapName_lang, InstanceType,
ContentTuning as ID, MinLevelSquish, and Achievement as ID, Title_lang, Category), set BUILD, and run this. It stops and names any
dungeon the game now offers that isn't in DUNGEONS.

It also builds jsalUI/Dungeons/DungeonLoot.lua from Wowhead Forever (data/dungeons/wowhead.json,
read from each dungeon's zone page and each boss's NPC page; see the README): each boss's loot,
uncommon and better, with the drop chance Wowhead has seen, the pieces that drop all over a dungeon
(for its Trash card), and each dungeon's quests. Wowhead's
lists are by zone and NPC name; a boss here is matched by name (an encounter of several NPCs, like
The Lost Dwarves, by theirs), and Blackrock Spire's and Dire Maul's quests go to each of its wings.
A boss that fights first under another name (FIRST_NAME) also gets what Wowhead lists under that
name, and a quest item it drops is said to drop from the boss.

What each dungeon quest asks for (data/quests/eglink.json's objectives, else pfQuest's items) and who
drops each of its items, as one short label for the dungeon quest log (a boss, "from Defias mobs", "click to
loot"), come from data/dungeons/quest-drops.json (tools/wowhead/quest_drops.js: each dropper with its areas, so
only the ones in the dungeon count), else data/quests/wowhead-drops.json and EG Link's counts. No drop chances:
Wowhead counts every kill, players without the quest too, so a boss's quest item would read a third.

Where each quest starts, and the quest before it, comes from data/dungeons/quest-starts.json
(tools/wowhead/quests.js) and the game's UiMapAssignment table in data/maps/, from
https://wago.tools/db2/UiMapAssignment/csv?build=<the build below>. Where Wowhead's page names no
quest before one but its comments do, data/dungeons/quest-prereqs.json (kept by hand) says which.

Run: python -I tools/build_dungeons.py
"""

import csv
import json
import pathlib
import re
import sys

# python -I leaves this folder off the path, so it's put there for maps.py.
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from maps import forever_spot  # noqa: E402

BUILD = "1.60.1.71037"
ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "dungeons"
OUT = ROOT / "jsalUI" / "Dungeons" / "DungeonData.lua"
LOOT_OUT = ROOT / "jsalUI" / "Dungeons" / "DungeonLoot.lua"

# LFGDungeons ID: Wowhead Forever's zone for it.
WOWHEAD_ZONE = {
    3: 2437, 3273: 16919, 3272: 16611, 5: 1581, 1: 718, 7: 209, 9: 719, 11: 717, 15: 491, 13: 721,
    3274: 16732, 3271: 16544, 17: 796, 19: 722, 21: 1337, 23: 1176, 25: 2100, 27: 1477, 29: 1584,
    31: 1583, 43: 1583, 33: 2557, 35: 2557, 37: 2557, 39: 2017, 2: 2057, 41: 1977, 45: 2159,
    47: 2717, 49: 2677,
    3270: 16550, 3275: 16842, 3269: 16620, 3268: 16554, 3267: 16667,
}

# LFGDungeons ID: (map ID, display name, where the entrance is).
DUNGEONS = {
    3: (389, "Ragefire Chasm", "Orgrimmar"),
    3273: (3065, "Hall of Thanes", "Dun Morogh"),
    3272: (2999, "Ruins of Lordaeron", "Tirisfal Glades"),
    5: (36, "The Deadmines", "Westfall"),
    1: (43, "Wailing Caverns", "The Barrens"),
    7: (33, "Shadowfang Keep", "Silverpine Forest"),
    9: (48, "Blackfathom Deeps", "Ashenvale"),
    11: (34, "The Stockade", "Stormwind City"),
    15: (47, "Razorfen Kraul", "The Barrens"),
    13: (90, "Gnomeregan", "Dun Morogh"),
    3274: (2998, "Excavation Site: Wetlands", "Wetlands"),
    3271: (2959, "City of Dalaran", "Alterac Mountains"),
    17: (189, "Scarlet Monastery", "Tirisfal Glades"),
    19: (129, "Razorfen Downs", "The Barrens"),
    21: (70, "Uldaman", "Badlands"),
    23: (209, "Zul'Farrak", "Tanaris"),
    25: (349, "Maraudon", "Desolace"),
    27: (109, "Sunken Temple", "Swamp of Sorrows"),
    29: (230, "Blackrock Depths", "Blackrock Mountain"),
    31: (229, "Lower Blackrock Spire", "Blackrock Mountain"),
    43: (229, "Upper Blackrock Spire", "Blackrock Mountain"),
    33: (429, "Dire Maul: East", "Feralas"),
    35: (429, "Dire Maul: West", "Feralas"),
    37: (429, "Dire Maul: North", "Feralas"),
    39: (329, "Stratholme", "Eastern Plaguelands"),
    2: (289, "Scholomance", "Western Plaguelands"),
    41: (309, "Zul'Gurub", "Stranglethorn Vale"),
    45: (249, "Onyxia's Lair", "Dustwallow Marsh"),
    47: (409, "Molten Core", "Blackrock Mountain"),
    49: (469, "Blackwing Lair", "Blackrock Mountain"),
    3270: (2970, "The Drowned City", "Stranglethorn Vale"),
    3275: (3039, "Krol'dok Stronghold", "Riverglades"),
    3269: (2994, "Alcaz Prison", "Dustwallow Marsh"),
    3268: (2974, "Blackmaw Hold", "Azshara"),
    3267: (3001, "The Shaper's Terrace", "Un'Goro Crater"),
}

# Which side of the world an entrance's zone is on; any zone not here is contested.
ZONE_SIDE = {
    "Orgrimmar": "Horde", "The Barrens": "Horde", "Silverpine Forest": "Horde", "Tirisfal Glades": "Horde",
    "Westfall": "Alliance", "Stormwind City": "Alliance", "Dun Morogh": "Alliance", "Wetlands": "Alliance",
}

# Wings that share a map: the encounter IDs in each.
WINGS = {
    31: {267, 268, 269, 270, 271, 272, 274, 273, 275},
    43: {3062, 3063, 3068, 3069, 3070},
    33: {343, 344, 345, 2792, 346},
    35: {350, 347, 348, 349, 361, 2793, 2794},
    37: {362, 363, 364, 365, 366, 367, 368},
}

# Bosses whose encounter is named differently from the boss you see in the game (and on
# Wowhead): Ruins of Lordaeron's "The Butcher" is The Baron, Hall of Thanes's "Infurnus" is
# Magmatus, City of Dalaran's "Mana Elemental" is Arcanic Enigma, The Drowned City's
# "Deathless Guardians" is Deathless Marrow (the Guardians are its waves), Krol'dok Stronghold's
# "Handler Ashka" and "Overseer Mugg" are War Handler Ashka and Overlord Mugg, and Blackfathom
# Deeps's "Geilhast" (the encounter record's own misspelling) is Gelihast, and Scholomance's "Ras Frostwhisperer" is Ras Frostwhisper. The card shows
# the boss's own name; loot is learned under either.
NPC_NAME = {3355: "The Baron", 3495: "Magmatus", 3301: "Arcanic Enigma",
            3478: "Deathless Marrow", 3453: "War Handler Ashka", 3451: "Overlord Mugg",
            2914: "Gelihast", 2810: "Ras Frostwhisper"}

# Bosses who fight first under another name, which Wowhead credits some of their drops to: Stratholme's
# Grand Crusader Dathrohan (NPC 10812) turns into Balnazzar (10813), and the encounter, the corpse and
# the card are Balnazzar's. Wowhead's Balnazzar list hasn't Book of the Dead, which it puts under
# Dathrohan, so no card had it and the Trash card showed it under a name no card has; and the Head of
# Balnazzar was said to drop from Dathrohan. Both are Balnazzar's here, by his encounter ID.
FIRST_NAME = {478: "Grand Crusader Dathrohan"}

# Rows that aren't a boss to kill.
NOT_BOSSES = {3018}  # "The Molten Core": the raid's own completion

FOREVER_DIFFICULTIES = {"0", "1"}

# The Statistics window's Boss Kills list, in the Achievement table's categories.
BOSS_KILLS = "14821"


def read(name):
    with open(SRC / name, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def lua_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def dungeon_rows():
    """Every dungeon and raid the game offers, in the guide's order (dungeons by level, then the
    raids): (raid, level, name, LFG ID, map ID, entrance's zone, faction, bosses), each boss as
    (order, encounter ID, encounter name). tools/wowhead/bosses.py reads it too."""
    tuning = {r["ID"]: int(r["MinLevelSquish"]) for r in read("ContentTuning.csv")}
    maps = {int(r["ID"]): r for r in read("Map.csv")}
    lfg = {int(r["ID"]): r for r in read("LFGDungeons.csv")}
    encounters = {}
    for r in read("DungeonEncounter.csv"):
        if r["DifficultyID"] not in FOREVER_DIFFICULTIES or int(r["ID"]) in NOT_BOSSES:
            continue
        encounters.setdefault(int(r["MapID"]), []).append((int(r["OrderIndex"]), int(r["ID"]), r["Name_lang"]))

    offered = {i for i, r in lfg.items() if r["TypeID"] == "0"}
    missing = offered - set(DUNGEONS)
    if missing:
        raise SystemExit("New dungeons in LFGDungeons, add them to DUNGEONS: "
                         + ", ".join(f"{i} {lfg[i]['Name_lang']}" for i in sorted(missing)))

    rows = []
    for lfg_id, (map_id, name, zone) in DUNGEONS.items():
        r = lfg[lfg_id]
        level = tuning[r["ContentTuningID"]]
        faction = {"0": "Horde", "1": "Alliance"}.get(r["Faction"])
        raid = maps[map_id]["InstanceType"] == "2"
        bosses = sorted(encounters.get(map_id, []))
        if lfg_id in WINGS:
            bosses = [b for b in bosses if b[1] in WINGS[lfg_id]]
            if len(bosses) != len(WINGS[lfg_id]):
                raise SystemExit(f"{name}: a wing's boss is missing from the files")
        if not bosses:
            raise SystemExit(f"{name}: no bosses in the files")
        rows.append((raid, level, name, lfg_id, map_id, zone, faction, bosses))
    rows.sort(key=lambda t: (t[0], t[1], t[2]))
    return rows


def ascii_lower(text):
    """Lower case as Lua's string.lower does it in the game: A to Z only."""
    return "".join(chr(ord(c) + 32) if "A" <= c <= "Z" else c for c in text)


def boss_stats(rows):
    """Each boss's Boss Kills statistics, by encounter ID: the IDs of the statistics whose English
    name holds the boss's encounter name or its own name, as Dungeons.KillCount matches them by
    name. The game hands the addon each statistic's name in the client's language, so with these
    IDs a boss's statistic is found on every client, and on an English one it is the same one."""
    stats = [(int(r["ID"]), ascii_lower(r["Title_lang"])) for r in read("Achievement.csv")
             if r["Category"] == BOSS_KILLS]
    out = {}
    for *_, bosses in rows:
        for _, encounter, name in bosses:
            names = [ascii_lower(name)] + ([ascii_lower(NPC_NAME[encounter])] if encounter in NPC_NAME else [])
            ids = sorted(i for i, title in stats if any(n in title for n in names))
            if ids:
                out[encounter] = ids
    return out


def main():
    rows = dungeon_rows()
    lines = [
        "-- Forever's dungeons and raids and their bosses in order, from the game's own files",
        f"-- (build {BUILD}). Generated by tools/build_dungeons.py; don't edit by hand.",
        "local _, ns = ...",
        "",
        "-- Each: its name, the level it's tuned to, where its entrance is, the side of the world",
        "-- that is (none: contested), the faction it's for (none: both), whether it's a raid, and",
        "-- its bosses as { encounter ID, name, and the boss's own name when it isn't the same }.",
        "ns.DungeonData = {",
    ]
    for raid, level, name, lfg_id, map_id, zone, faction, bosses in rows:
        boss_text = ", ".join(
            f"{{ {i}, {lua_string(n)}, {lua_string(NPC_NAME[i])} }}" if i in NPC_NAME else f"{{ {i}, {lua_string(n)} }}"
            for _, i, n in bosses)
        side = ZONE_SIDE.get(zone)
        extra = (f", side = {lua_string(side)}" if side else "") + \
            (f", faction = {lua_string(faction)}" if faction else "") + (", raid = true" if raid else "")
        lines.append(f"    {{ id = {lfg_id}, map = {map_id}, name = {lua_string(name)}, level = {level}, "
                     f"zone = {lua_string(zone)}{extra},")
        lines.append(f"      bosses = {{ {boss_text} }} }},")
    lines.append("}")
    stats = boss_stats(rows)
    lines += [
        "",
        "-- The game's Boss Kills statistics each boss's kills are read from, by encounter ID: the",
        "-- statistics' IDs, which every client language shares where their names don't.",
        "ns.DungeonStats = {",
        *(f"    [{e}] = {{ {', '.join(str(i) for i in ids)} }}," for e, ids in sorted(stats.items())),
        "}",
    ]
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(rows)} dungeons and raids, {sum(len(r[7]) for r in rows)} bosses, "
          f"{len(stats)} with a Boss Kills statistic -> {OUT.relative_to(ROOT)}")
    build_loot(rows)


# Which classes each class-only quest is for, by quest ID, from three places
# in one file, which says how each was read: the quests list on each dungeon's
# Wowhead page (its reqclass: "classes"), pfQuest's database ("pfquest"), and,
# for quests neither marks whose only reward is a one-class item, that reward
# ("rewards"). Wowhead's is Forever's own, so it wins where two differ.
# Missing, every quest is anyone's.
_classes = ROOT / "data" / "dungeons" / "quest-classes.json"
_read = json.loads(_classes.read_text(encoding="utf-8")) if _classes.exists() else {}
QUEST_CLASSES = {**_read.get("rewards", {}), **_read.get("pfquest", {}), **_read.get("classes", {})}

# Quests offered only while a holiday is on, by quest ID: the game's own ID for the holiday (its Holidays table, as
# data/professions/holidays.json's events have them; 327 is the Lunar Festival). Wowhead lists the Lunar Festival's
# Elders on the dungeons they stand in, level 60 and offered from level 1, so without this mark they read as quests
# to pick up now all year. The addon lists one only while the game's calendar says its holiday is on.
HOLIDAY_QUESTS = {
    8619: 327,  # Morndeep the Elder, Blackrock Depths
    8635: 327,  # Splitrock the Elder, Maraudon
    8644: 327,  # Stonefort the Elder, Lower and Upper Blackrock Spire
    8676: 327,  # Wildmane the Elder, Zul'Farrak
    8713: 327,  # Starsong the Elder, Sunken Temple
    8727: 327,  # Farwhisper the Elder, Stratholme
}

# Forever's own copies of a quest Wowhead lists with its original, the original on both sides and the copy on one,
# so the one-of-each-name-per-side rule below keeps both. The copy has no start of its own (its book is the
# original's), so it would sit apart under the same name. Not a rule on side alone: The Platinum Discs and The Last
# Element are side-1 and side-3 quests of one name that are each real.
FOREVER_COPIES = {
    84555,  # Nostro's Compendium, Dire Maul (7507 is the one that starts from Zevrim Thornhoof's book)
}

# The side of a quest Wowhead's zone list marks for both (side 3) that only one side can take, by quest ID: 1 for
# the Alliance, 2 for the Horde, from the races the quest allows (EG Link's race mask, or pfQuest's where EG Link
# lacks the quest). Left at 3, the other side is shown a quest it can't take.
QUEST_SIDES = {
    8953: 1,  # Anthion's Parting Words, the mage's (pfQuest: Alliance races only)
    9019: 2,  # Anthion's Parting Words, the priest's (EG Link: Horde races only)
}


def build_starts(renamed=None):
    """Where each dungeon quest starts, and the quest before it in its chain, from
    data/dungeons/quest-starts.json (tools/wowhead/quests.js). The zone's map for the
    map pin comes from the game's UiMapAssignment table (data/maps/, same build). A start
    inside a dungeon or raid gets no map: the game can't pin a spot in one.

    A quest Wowhead names no starter for may start from an item: the game's ItemSparse table
    (data/professions/, StartQuestID) says which, and data/dungeons/quest-items.json
    (tools/wowhead/items.js) who drops it and in which zone, when it's been read. A dropper that is a
    boss's first name (`renamed`, by Wowhead zone and name) is written as the boss."""
    path = SRC / "quest-starts.json"
    if not path.exists():
        print("No data/dungeons/quest-starts.json: no quest starts written")
        return []
    starts = json.loads(path.read_text(encoding="utf-8"))
    # The quest before one, where Wowhead's page names none but players on it do
    # (data/dungeons/quest-prereqs.json, kept by hand from the comments): it wins.
    prereqs = SRC / "quest-prereqs.json"
    if prereqs.exists():
        for qid, p in json.loads(prereqs.read_text(encoding="utf-8"))["prev"].items():
            if qid not in starts["quests"]:
                sys.exit(f"quest-prereqs.json names quest {qid}, whose start isn't read: "
                         "run tools/wowhead/quests.js for it")
            starts["quests"][qid]["prev"] = p["prev"]
    ui_map = {}
    with open(ROOT / "data" / "maps" / "UiMapAssignment.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            area, m = int(r["AreaID"]), int(r["UiMapID"])
            if area and (area not in ui_map or int(r["OrderIndex"]) == 0):
                ui_map[area] = m
    inside = set(WOWHEAD_ZONE.values())
    items = {}
    with open(ROOT / "data" / "professions" / "ItemSparse.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["StartQuestID"] not in ("0", ""):
                items[r["StartQuestID"]] = (int(r["ID"]), r["Display_lang"])
    drops_path = SRC / "quest-items.json"
    drops = json.loads(drops_path.read_text(encoding="utf-8"))["items"] if drops_path.exists() else {}
    lines, spots, from_items = [], 0, 0
    for qid in sorted(starts["quests"], key=int):
        q = starts["quests"][qid]
        parts = [lua_string(q.get("n") or "")]
        s, z, dropper, found = q.get("s"), q.get("z"), None, False
        if not s and qid in items:
            # Started by an item: its name, and where it drops (the first dropper Wowhead lists).
            item_id, item_name = items[qid]
            s = ["item", item_id, item_name]
            drop = drops.get(str(item_id))
            z = [drop[1], "", 0, 0] if drop and drop[1] else None
            dropper = (renamed or {}).get((drop[1], drop[0]), drop[0]) if drop else None
            found = bool(drop and len(drop) > 2 and drop[2] == 2)
            if found and dropper == item_name:
                dropper = None  # the item lies about as itself: just where
            from_items += 1
        if s:
            kind = {"npc": 1, "object": 2, "item": 3}[s[0]]
            parts += [lua_string(s[2]), str(kind)]
        else:
            parts += ["nil", "nil"]
        if z and z[0]:
            area = z[0]
            m = 0 if area in inside or (s and s[0] == "item") else ui_map.get(area, 0)
            # Wowhead's spot is on Classic's map; Forever draws a few zones differently.
            spot_x, spot_y = forever_spot(m, z[2], z[3]) if m else (z[2], z[3])
            parts += [str(area), str(m), f"{spot_x:g}", f"{spot_y:g}"]
            spots += 1 if m and z[2] else 0
        else:
            parts += ["nil", "nil", "nil", "nil"]
        parts.append(str(q["prev"]) if q.get("prev") else "nil")
        parts.append(lua_string(dropper) if dropper else "nil")
        parts.append("true" if found else "nil")
        while parts and parts[-1] == "nil":
            parts.pop()
        lines.append(f"    [{qid}] = {{ {', '.join(parts)} }},")
    print(f"{len(lines)} quest starts ({spots} with a map spot; {from_items} from an item, "
          f"{sum(1 for i in items.values() if str(i[0]) in drops)} drop places known)")
    return [
        "",
        "-- By quest ID: { name, who or what starts it, kind (1 NPC, 2 object, 3 item), the area it's in,",
        "-- the map for a pin (0 inside a dungeon), x, y (0 to 100), the quest before it in its chain,",
        "-- and for an item, who drops it (in that area), and true when that's an object it's found in }.",
        f"-- Read from Wowhead Forever's quest pages on {starts['fetched']}.",
        "ns.DungeonQuestStarts = {",
        *lines,
        "}",
    ]


# A dropper that makes less than this share of an item's drops in the dungeon is left out of its label: a rare
# that dropped a Red Wool Bandana eleven times doesn't name the Stockade's. Where the rest make less than half of
# them, the item drops all over the world and gets no label.
FEW = 0.03


def lower(text):
    return (text or "").lower()


def dropper_rows(item, zones, read, drops, eglink):
    """Who drops `item` in the dungeons whose Wowhead zones are `zones`: ([(creature, drops, kills)], [(object, found,
    opened)]),
    and where it was read. The fresh read (tools/wowhead/quest_drops.js) keeps each dropper's areas, so only those in
    the dungeon count (one with no area is kept); the older drops read and EG Link's counts have no area."""
    got = read.get(str(item))
    if got and not got.get("missing") and (got.get("npcs") or got.get("objects")):
        def inside(rows):
            return [(r[0], r[1] or 1, r[2]) for r in rows if not r[3] or set(r[3]) & zones]
        return inside(got.get("npcs") or []), inside(got.get("objects") or []), "read"
    got = drops.get(str(item))
    if got and (got.get("npcs") or got.get("objects")):
        return ([(r[0], r[1], r[2]) for r in got.get("npcs") or []], [(r[0], r[1], r[2]) for r in got.get("objects") or []],
                "drops")
    got = eglink["drops"].get(str(item))
    if got:
        named = [(eglink["creatures"].get(npc), n[0], n[1]) for npc, n in got.items()]
        named = [r for r in named if r[0]]
        if named:
            return named, [], "eglink"
    return [], [], None


def family(names):
    """The word most of `names` share, first word or last ("Defias", "Scarlet"), or None."""
    for at in (0, -1):
        words = {}
        for n in names:
            w = n.split()[at] if len(n.split()) > 1 else None
            if w:
                words[w] = words.get(w, 0) + 1
        if words:
            best = max(words, key=lambda w: (words[w], w))
            if words[best] >= 2 and words[best] * 2 >= len(names):
                return best
    return None


def label(item, name, places, read, drops, eglink):
    """One short label for who drops `item` (named `name`) for the quests of `places` ((LFG ID, bosses, zone read)):
    a boss's encounter ID, words ("from Defias mobs", "from Hamhock", "click to loot", "click Ancient Chest"), or
    None where nobody's known. The boss is the one who drops at least half of it; an object, where more is found
    in objects than dropped by creatures; else the creatures, named or by the word they share."""
    zones = {WOWHEAD_ZONE[lfg] for lfg, _, _ in places}
    boss_of = {}
    for _, bosses, z in places:
        for _, encounter, boss in bosses:
            for n in (boss, NPC_NAME.get(encounter), FIRST_NAME.get(encounter)):
                if n:
                    boss_of[lower(n)] = encounter
    npcs, objects, _ = dropper_rows(item, zones, read, drops, eglink)
    by_npc, by_object = sum(r[1] for r in npcs), sum(r[1] for r in objects)
    if objects and by_object >= by_npc:
        # The one kind of thing it lies in, found in most of them; a chest's odd bar of silver is no quest's.
        per_object = {}
        for what, n, opened in objects:
            got = per_object.setdefault(what, [0, 0])
            got[0], got[1] = got[0] + n, got[1] + (opened or n)
        top = max(per_object, key=lambda w: (per_object[w][0], w))
        if per_object[top][0] * 2 < by_object or per_object[top][0] * 2 < per_object[top][1]:
            return None
        if lower(top) == lower(name) or len(top) > 22:
            return "click to loot"
        return "click " + top
    if npcs:
        per_boss = {}
        for who, n, _ in npcs:
            if lower(who) in boss_of:
                per_boss[boss_of[lower(who)]] = per_boss.get(boss_of[lower(who)], 0) + n
        if per_boss:
            boss = max(per_boss, key=lambda b: (per_boss[b], -b))
            if per_boss[boss] * 2 >= by_npc:
                return boss
        trash = [(who, n) for who, n, _ in npcs if lower(who) not in boss_of]
        total = sum(n for _, n in trash) or 1
        trash = sorted(((who, n) for who, n in trash if n >= total * FEW), key=lambda r: (-r[1], r[0]))
        # Those few must make most of its drops: leather that every beast in the world drops names nobody.
        if trash and sum(n for _, n in trash) * 2 < total:
            return None
        if trash:
            names = [who for who, _ in trash]
            if len(names) == 1:
                return "from " + names[0]
            word = family(names)
            if word:
                return f"from {word} mobs"
            if len(names) == 2:
                return f"from {names[0]}, {names[1]}"
            return f"from {names[0]} and others"
    # Nobody read: an item named for one of the dungeon's bosses is his, by the boss's whole name as words ("Head
    # of Targorr", not "Hakkari Coin" for Hakkar) or, for a titled one, as "of <last word>" at the end ("Gem of
    # Cobrahn", "Head of Rend Blackhand", "Skull of the Coldbringer"; not "Fetish of Hakkar" for the Avatar of
    # Hakkar, whose name is all title).
    named = lower(name)
    for _, bosses, _ in places:
        for _, encounter, boss in bosses:
            for n in (boss, NPC_NAME.get(encounter)):
                if not n:
                    continue
                last = re.escape(lower(n.split()[-1]))
                if re.search(r"(^|[^a-z'])" + re.escape(lower(n)) + r"($|[^a-z])", named) or (
                        len(n.split()) > 1 and " of " not in lower(n) and len(last) >= 5 and re.search(r"\bof ([a-z]+ )?" + last + "$", named)):
                    return encounter
    return None


def pack(entries, width=116):
    """Table entries several to a line, to keep the file small: these two tables are read by code, not people."""
    lines, line = [], ""
    for e in entries:
        if line and len(line) + 1 + len(e) > width:
            lines.append(line)
            line = ""
        line = f"{line} {e}" if line else f"    {e}"
    return lines + ([line] if line else [])


def build_needs(quest_places):
    """What each dungeon quest asks for and who drops each of its items, for the dungeon quest log and
    /jsal pretend dungeon: ns.DungeonQuestNeeds by quest, its objectives in order (an item by ID, a creature to kill
    by name, each with its count), and ns.DungeonItemFrom by item, its label."""
    eg = json.loads((ROOT / "data" / "quests" / "eglink.json").read_text(encoding="utf-8"))
    pf = json.loads((ROOT / "data" / "quests" / "pfquest.json").read_text(encoding="utf-8"))["quests"]
    read_path = SRC / "quest-drops.json"
    read = json.loads(read_path.read_text(encoding="utf-8"))["items"] if read_path.exists() else {}
    drops = json.loads((ROOT / "data" / "quests" / "wowhead-drops.json").read_text(encoding="utf-8"))["items"]
    eglink = {"drops": json.loads((ROOT / "data" / "quests" / "eglink-drops.json").read_text(encoding="utf-8"))["items"],
              "creatures": eg["creatures"]}
    names = {}
    with open(ROOT / "data" / "professions" / "ItemSparse.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            names[int(r["ID"])] = r["Display_lang"]
    need_lines, item_places, kills = [], {}, 0
    for qid in sorted(quest_places):
        obj = (eg["quests"].get(str(qid)) or {}).get("obj") or []
        parts = []
        for kind, thing, count in obj:
            if kind == "i":
                parts += [str(thing), str(count)]
                item_places.setdefault(thing, []).extend(quest_places[qid])
            elif kind == "k" and eg["creatures"].get(str(thing)):
                parts += [lua_string(eg["creatures"][str(thing)]), str(count)]
                kills += 1
        if not obj:
            # pfQuest has the items, not how many: 0 says the count isn't known.
            for thing in (pf.get(str(qid)) or {}).get("items", {}):
                parts += [thing, "0"]
                item_places.setdefault(int(thing), []).extend(quest_places[qid])
        if parts:
            need_lines.append(f"[{qid}]={{{','.join(parts)}}},")
    from_lines, bosses, words, objects, unknown, fresh = [], 0, 0, 0, 0, 0
    for item in sorted(item_places):
        name = names.get(item) or (drops.get(str(item)) or {}).get("name") or ""
        said = label(item, name, item_places[item], read, drops, eglink)
        if str(item) in read and not read[str(item)].get("missing"):
            fresh += 1
        if said is None:
            unknown += 1
            continue
        if isinstance(said, int):
            bosses += 1
            from_lines.append(f"[{item}]={said},")
        else:
            objects += said.startswith("click")
            words += not said.startswith("click")
            from_lines.append(f"[{item}]={lua_string(said)},")
    print(f"{len(need_lines)} dungeon quests' objectives ({len(item_places)} items, {kills} kills); "
          f"{len(from_lines)} items with a label ({bosses} a boss, {words} creatures, {objects} an object), "
          f"{unknown} \"dropper not known\"; {fresh} items from quest-drops.json")
    return [
        "",
        "-- By quest ID: what it asks for, in its objectives' order: an item by ID or a creature to kill by name, then",
        "-- how many (0 where it isn't known). From EG Link's objectives, else pfQuest's items.",
        "ns.DungeonQuestNeeds = {",
        *pack(need_lines),
        "}",
        "",
        "-- By item ID: who drops it in its quest's dungeon: the boss's encounter ID, or words for the dungeon quest log",
        "-- (\"from Defias mobs\", \"click to loot\"). None: not known. No drop chances: Wowhead counts every kill.",
        "ns.DungeonItemFrom = {",
        *pack(from_lines),
        "}",
    ]


def first_name_drops(drops, first, zone, listed, gear):
    """A boss's drops with those Wowhead lists under the name it fights under first: that name's own
    list in the dungeon's read, where it has one, and the uncommon-or-better items the Gear plan's
    Wowhead list (data/gear/wowhead-items.json) says that NPC drops in the dungeon's zone, each once.
    One the boss's own list has keeps its drop chance; the rest have none."""
    out = [list(d) for d in drops or []]
    have = {i for i, _ in out}
    more = [list(d) for d in listed.get(first) or []]
    if gear:
        fields = gear["fields"]
        quality = fields.index("quality")
        source = next(n for n, f in enumerate(fields) if f.startswith("sourcemore"))
        for row in gear["items"]:
            if (row[quality] or 0) >= 2 and any(s[0] == first and s[1] == 1 and s[3] == zone for s in row[source] or []):
                more.append([row[0], None])
    for i, pct in more:
        if i not in have:
            have.add(i)
            out.append([i, pct])
    return out if out or drops is not None else None


def build_loot(rows):
    path = SRC / "wowhead.json"
    if not path.exists():
        print("No data/dungeons/wowhead.json: DungeonLoot.lua left as it is")
        return
    wowhead = json.loads(path.read_text(encoding="utf-8"))
    zones = wowhead["zones"]
    gear_path = ROOT / "data" / "gear" / "wowhead-items.json"
    gear = json.loads(gear_path.read_text(encoding="utf-8")) if FIRST_NAME and gear_path.exists() else None
    # A boss's first name, by Wowhead zone, for the quest items it drops.
    renamed = {}
    # Class quests Wowhead files under the class, not the dungeon, so its zone
    # pages don't list them: each joins the dungeons its own page's map names
    # (data/dungeons/class-quests.json, which says how they were read).
    extra = SRC / "class-quests.json"
    if extra.exists():
        for q in json.loads(extra.read_text(encoding="utf-8"))["quests"].values():
            for zone in q["zones"]:
                listed = zones.get(str(zone), {}).get("quests")
                if listed is not None and not any(row[0] == q["row"][0] for row in listed):
                    listed.append(q["row"])
    loot_lines, quest_lines, trash_lines = [], [], []
    # Each quest's dungeons, for who drops its items there.
    quest_places = {}
    holiday_names = {}
    items = quests = trashed = 0
    unmatched, unread, empty = [], [], []
    for raid, level, name, lfg_id, map_id, zone, faction, bosses in rows:
        z = zones.get(str(WOWHEAD_ZONE[lfg_id]))
        if z is None:
            unread.append(name)
            continue
        for _, encounter, boss in bosses:
            drops = z["loot"].get(boss)
            if encounter in FIRST_NAME:
                drops = first_name_drops(drops, FIRST_NAME[encounter], WOWHEAD_ZONE[lfg_id], z["loot"], gear)
                renamed[(WOWHEAD_ZONE[lfg_id], FIRST_NAME[encounter])] = NPC_NAME.get(encounter, boss)
            if drops is None:
                unmatched.append(f"{name}: {boss}")
                continue
            if not drops:
                empty.append(f"{name}: {boss}")
                continue
            if len({i for i, _ in drops}) != len(drops):
                sys.exit(f"{name}: {boss} lists an item twice in wowhead.json")
            drops = sorted(drops, key=lambda d: (-(d[1] or 0), d[0]))
            text = ", ".join(f"{{ {i} }}" if pct is None else f"{{ {i}, {pct} }}" for i, pct in drops)
            loot_lines.append(f"    [{encounter}] = {{ {text} }}, -- {boss}")
            items += len(drops)
        # The pieces that drop all over the dungeon, for its Trash card (merge_dungeons.py's `wide`).
        wide = z.get("trash", {}).get(str(lfg_id), [])
        if len(set(wide)) != len(wide):
            sys.exit(f"{name} lists a dungeon-wide piece twice in wowhead.json")
        if wide:
            trash_lines.append(f"    [{lfg_id}] = {{ {', '.join(str(i) for i in sorted(wide))} }}, -- {name}")
            trashed += len(wide)
        # Quests: not Wowhead's unused placeholders, one of each name per side (some
        # are listed once per starting point), and not ones far above the dungeon
        # that only share its category (the Darkmoon Faire's level 60 fortune card).
        seen, qs = set(), []
        for q in sorted(z["quests"], key=lambda q: (q[2], q[1], q[0])):
            side = QUEST_SIDES.get(q[0], q[4] or 3)
            # The classes it's for (Wowhead's reqclass: a bit for each of the
            # game's class numbers), 0 for a quest anyone can take.
            # A zone read with tools/wowhead/dungeons.js since 14 Nov 2026
            # carries reqclass as a sixth value of its own.
            classes = QUEST_CLASSES.get(str(q[0]), 0) or (q[5] if len(q) > 5 and q[5] else 0)
            if q[1].startswith("<") or (q[1], side, classes) in seen or q[2] > level + 20 or q[0] in FOREVER_COPIES:
                continue
            seen.add((q[1], side, classes))
            qs.append([q[0], q[1], q[2], q[3], side, classes])
            quest_places.setdefault(q[0], []).append((lfg_id, bosses, z))
            if q[0] in HOLIDAY_QUESTS:
                holiday_names[q[0]] = q[1]
        if qs:
            text = ",\n".join(
                f"        {{ {q[0]}, {lua_string(q[1])}, {q[2]}, {q[3] or q[2]}, {q[4] or 3}" + (f", {q[5]}" if q[5] else "") + " }"
                for q in qs)
            quest_lines.append(f"    [{lfg_id}] = {{ -- {name}\n{text},\n    }},")
            quests += len(qs)
    missing = sorted(set(HOLIDAY_QUESTS) - set(holiday_names))
    if missing:
        sys.exit("HOLIDAY_QUESTS names quests no dungeon lists: " + ", ".join(str(i) for i in missing))
    holiday_lines = [f"    [{i}] = {HOLIDAY_QUESTS[i]}, -- {holiday_names[i]}" for i in sorted(HOLIDAY_QUESTS)]
    lines = [
        "-- Each boss's loot and each dungeon's quests, from Wowhead Forever (read on "
        f"{wowhead['fetched']}).",
        "-- Generated by tools/build_dungeons.py; don't edit by hand.",
        "local _, ns = ...",
        "",
        "-- By encounter ID: { item ID, drop chance in percent (none when Wowhead hasn't counted it) }.",
        "ns.DungeonLoot = {",
        *loot_lines,
        "}",
        "",
        "-- By dungeon: the item IDs that drop all over it, not from one boss; its Trash card lists them.",
        "ns.DungeonTrash = {",
        *trash_lines,
        "}",
        "",
        "-- By dungeon: { quest ID, name, level, the level it's offered from, side (1 Alliance, 2 Horde, 3 both) }.",
        "ns.DungeonQuests = {",
        *quest_lines,
        "}",
        "",
        "-- By quest ID: the holiday a quest is offered during alone, by the game's ID for it (327 the Lunar Festival).",
        "ns.DungeonQuestHolidays = {",
        *holiday_lines,
        "}",
        *build_starts(renamed),
        *build_needs(quest_places),
    ]
    LOOT_OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{items} drops, {trashed} dungeon-wide pieces and {quests} quests -> {LOOT_OUT.relative_to(ROOT)}")
    if unmatched:
        print("Bosses Wowhead has no page for: " + "; ".join(unmatched))
    if empty:
        print("Bosses whose pages list no loot to keep: " + "; ".join(empty))
    if unread:
        print("Not read from Wowhead yet: " + ", ".join(unread))


if __name__ == "__main__":
    main()
