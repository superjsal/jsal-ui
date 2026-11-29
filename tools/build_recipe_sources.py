"""Builds jsalUI/Professions/RecipeSources.lua: where each recipe comes from, by name.

From data/professions/wowhead-sources.json (read from Wowhead Forever with tools/wowhead/recipes.js:
the recipe lists, and every vendor's page) and the game's own tables for which spell a pattern
teaches (ItemEffect, kept to the spells of the pattern's profession; by name inside its profession
only where the tables teach nothing, as a pattern's name and its spell's can differ: Recipe: Elixir
of Superior Defense teaches Elixir of Greater Defense, Plans: Officer's Wristguard teaches Officer's
Wristguards). Then every vendor
players opened on Forever who sells a pattern Wowhead's pages don't give them, from EG Link
(data/vendors/eglink-vendors.json: data from Efficient Games, https://efficient.games, CC BY 4.0),
matched by the pattern's item ID. Wowhead's vendor pages miss many of a side's sellers, and a
pattern sold on both sides read as one side's only. The faction a vendor's standing is with is the
pattern item's own, from the game's ItemSparse table (MinFactionID), kept vendor by vendor, as a
side's vendor may ask what the other side's doesn't.

A vendor's price is the game's own, ItemSparse's BuyPrice (the full price, before any standing's
discount): Wowhead's seen price runs 5% over or under it, and EG Link's players pay it. Where the game
has no BuyPrice for a pattern, EG Link's full price stands in, then Wowhead's. Stock follows EG Link too:
a sale Wowhead calls limited and EG Link lists without a limit is not limited (the vendor's window shows no number).

A pattern Season of Discovery added is left out (data/professions/season-of-discovery.json, read from
each pattern's Wowhead Forever tooltip), as build_gear.py leaves out its gear: this is Forever, and a
recipe only such a pattern teaches is no recipe to send anyone after. And a pattern or a piece of gear
had only during a holiday (data/professions/holidays.json, a hand list) carries the holiday, so the
addon says "Only during Winter Veil" and never puts it on a road.

A pattern that comes out of a container (Wowhead's lists give the container as an item, kind 3: Small
Brown-wrapped Package, Decoded True Believer Clippings) keeps that item's ID (`b`), and its English name for
when the game hasn't named it yet. A vendor who wants something other than coin keeps what and how many where
EG Link saw it (`x`: its costItems, an item or a currency and the amount); one EG Link never saw sell it keeps
only that it isn't for coin.

Who drops a pattern is from its own item page on Wowhead Forever, "Dropped by"
(data/professions/wowhead-recipe-drops.json: tools/wowhead/places.js run on the pattern items, folded
in with tools/wowhead/merge_places.py --out). Wowhead's recipe lists leave the droppers out where there
are many, and give no source at all for some dropped patterns. A recipe with no source of its own whose
page names one creature drops from it (`d`, the creature's first zone); one whose page names several is
a drop from many (`w`). A drop from many whose pages name no creature is no drop: `w` comes off (its
vendors stay). A drop from many keeps the chances its pages give (count / kills) for the likeliest three of the
creatures seen SEEN_AT_LEAST times or more, with how the addon words them, picked by rule from the pages alone
(drop_chances()); where no creature was seen that often it stays a plain world drop.

Run: python -I tools/build_recipe_sources.py
"""

import csv
import functools
import json
import pathlib
import re
import sys

# python -I leaves this folder off the path, so it's put there for maps.py.
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from maps import forever_spot  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPELLS = ROOT / "data" / "spells"
SRC = ROOT / "data" / "professions" / "wowhead-sources.json"
EGLINK = ROOT / "data" / "vendors" / "eglink-vendors.json"
SUPPLIES = ROOT / "data" / "vendors" / "wowhead-supplies.json"
ASSIGN = ROOT / "data" / "maps" / "UiMapAssignment.csv"
# Whose land a map is, for an EG Link vendor Wowhead gives no reaction for (EG Link records no
# faction): the same lists build_professions.py uses for the supply vendors. On any other map, a
# contested or a Forever zone, such a vendor's side can't be told, and they're left out: a town
# there may be either side's, and a pattern counted as sold to you is one the path sends you to buy.
ALLIANCE_MAPS = {1453, 1455, 1457, 1429, 1426, 1438, 1439, 1432, 1436, 1433, 1437}
HORDE_MAPS = {1454, 1456, 1458, 1411, 1412, 1420, 1421, 1413}
# What EG Link's player paid at each standing with the vendor's faction (4 neutral, 5 friendly,
# 6 honored), as a share of the full price: its own rows have neutral and friendly paying the
# same and honored a tenth less.
STANDING_SHARE = {"4": 1.0, "5": 1.0, "6": 0.9}
OUT = ROOT / "jsalUI" / "Professions" / "RecipeSources.lua"
SPARSE = ROOT / "data" / "professions" / "ItemSparse.csv"
SEASON = ROOT / "data" / "professions" / "season-of-discovery.json"
HOLIDAYS = ROOT / "data" / "professions" / "holidays.json"
DROPS = ROOT / "data" / "professions" / "wowhead-recipe-drops.json"
# A creature's drop chance is kept only once Wowhead has seen it killed this many times: fewer, and one drop moves the
# chance by a point or more (Lost One Cook, 26 of 29).
SEEN_AT_LEAST = 100
# How a drop from many is worded, by the shape of its pages: bosses (Wowhead's classification 3, raid and world bosses,
# drop at least half of it), by name (the likeliest has NAMED_AT chance or more, or the likeliest three drop at least
# half of it), or many (none that likely, and no clear share).
BY_NAME, BOSSES, MANY = 1, 2, 3
# The chance, in tenths of a percent, from which a creature is named: 1%.
NAMED_AT = 10
# The factions whose standing a pattern's vendor asks, by the game's ID, in English: the addon asks the game for
# the name in the player's language and falls back on these. From Wowhead's Forever faction links: the game's
# tables here carry the ID but not the name.
FACTION_NAMES = {59: "Thorium Brotherhood", 270: "Zandalar Tribe", 529: "Argent Dawn", 576: "Timbermaw Hold",
                 609: "Cenarion Circle", 2740: "Kirin Tor", 2758: "Nightclaw Druids", 2787: "Earthen Ring"}

LINES = {"alchemy": 171, "blacksmithing": 164, "enchanting": 333, "engineering": 202, "leatherworking": 165,
         "tailoring": 197, "cooking": 185, "first-aid": 129}
# Vendors Wowhead places at a dungeon entrance with no zone: the zone they stand in.
ZONE_FIX = {5783: 17, 2683: 1}
PATTERN = re.compile(r"^(Pattern|Recipe|Plans|Schematic|Formula|Manual|Design): (.+)$")


def rows(name):
    with open(SPELLS / f"{name}.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def lua_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def side(react):
    """1 Alliance, 2 Horde, 0 both or unknown, from Wowhead's [alliance, horde] reaction."""
    a = len(react) > 0 and react[0] is not None and react[0] >= 0
    h = len(react) > 1 and react[1] is not None and react[1] >= 0
    if a and not h:
        return 1
    if h and not a:
        return 2
    return 0


def map_areas():
    """Each map's zone, as an area ID the game names: its first assignment's."""
    out = {}
    with open(ASSIGN, newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["OrderIndex"] == "0" and int(r["AreaID"]) > 0:
                out.setdefault(int(r["UiMapID"]), int(r["AreaID"]))
    return out


def eglink_sellers(items, known, sellers):
    """EG Link's vendors of the patterns in `items` whom Wowhead's pages don't already give for that
    pattern: {item: [(npc, (copper, stock, other cost, standing))]} and each one's (name, zone,
    side, spot). Their name, reaction and zone are Wowhead's where it has the NPC (its vendor pages,
    else its supply lists), since EG Link keeps the name in its player's language; one with no
    English name, or whose side can't be told, is left out. The price is the full one: EG Link
    keeps what its player paid at their standing, which is less from honored up."""
    if not EGLINK.exists():
        return {}, {}
    supplies = json.loads(SUPPLIES.read_text(encoding="utf-8")) if SUPPLIES.exists() else {}
    seen = {}
    for sold_by in (supplies.get("items") or {}).values():
        for npc, name, react, zones, _copper in sold_by:
            seen.setdefault(str(npc), (name, react, zones))
    areas = map_areas()
    added, npcs = {}, {}
    for npc_id, v in sorted(json.loads(EGLINK.read_text(encoding="utf-8"))["vendors"].items(), key=lambda kv: int(kv[0])):
        spot = (v.get("positions") or [{}])[0]
        ui_map = int(spot.get("uiMap") or 0)
        for item, sale in sorted((v.get("sells") or {}).items(), key=lambda kv: int(kv[0])):
            item = int(item)
            if item not in items or int(npc_id) in {n for n, _ in sellers.get(item, [])}:
                continue
            if int(npc_id) not in npcs:
                wowhead, supply = known.get(npc_id), seen.get(npc_id)
                name = (wowhead or {}).get("n") or (supply and supply[0]) or v.get("name") or ""
                if not name or not name.isascii():
                    print(f"  left out: EG Link vendor {npc_id}, no English name")
                    break
                react = (wowhead or {}).get("react") or (supply and supply[1])
                if react:
                    vendor_side = side(react)
                elif ui_map in ALLIANCE_MAPS:
                    vendor_side = 1
                elif ui_map in HORDE_MAPS:
                    vendor_side = 2
                else:
                    print(f"  left out: EG Link vendor {npc_id} ({name}), no side known on map {ui_map}")
                    break
                zone = ZONE_FIX.get(int(npc_id)) or ((wowhead or {}).get("loc") or [0])[0] or areas.get(ui_map, 0)
                at = (ui_map, round(spot["mapX"] * 100, 1), round(spot["mapY"] * 100, 1)) if ui_map and "mapX" in spot else None
                npcs[int(npc_id)] = (name, zone, vendor_side, at)
            costs = sale.get("costs") or {}
            full = [paid / STANDING_SHARE[at] for at, paid in costs.items() if at in STANDING_SHARE]
            copper = int(round(max(full))) if full else max(costs.values(), default=0)
            stock = sale.get("stockMax", 0) if sale.get("limited") else 0
            other = bool(sale.get("costItems")) or copper == 0
            added.setdefault(item, []).append((int(npc_id), (copper, stock, other, 0)))
    return added, npcs


def eglink_costs():
    """What EG Link's players paid where it wasn't coin: {(npc, item): (amount, what)}, `what` the item's ID, or
    the currency's ID negated. Only a sale with one such cost, of a known amount."""
    if not EGLINK.exists():
        return {}
    out = {}
    for npc_id, v in json.loads(EGLINK.read_text(encoding="utf-8"))["vendors"].items():
        for item, sale in (v.get("sells") or {}).items():
            paid = sale.get("costItems") or []
            if len(paid) != 1 or int(paid[0].get("amount") or 0) <= 0:
                continue
            what = int(paid[0].get("itemId") or 0) or -int(paid[0].get("currencyId") or 0)
            if what:
                out[(int(npc_id), int(item))] = (int(paid[0]["amount"]), what)
    return out


def eglink_unlimited():
    """The sales EG Link has a row for and doesn't mark limited: {(npc, item)}. Where Wowhead gives the
    same sale a limited stock, this is what the vendor's window shows (checked in game: a pattern
    Wowhead reads as "stock 1" has no number on the icon), so the sale is no longer called limited."""
    if not EGLINK.exists():
        return set()
    out = set()
    for npc_id, v in json.loads(EGLINK.read_text(encoding="utf-8"))["vendors"].items():
        for item, sale in (v.get("sells") or {}).items():
            if not sale.get("limited"):
                out.add((int(npc_id), int(item)))
    return out


def item_buy_prices():
    """Each item's price at a vendor in copper, by the game's ID, from ItemSparse's BuyPrice (0 left out)."""
    with open(SPARSE, newline="", encoding="utf-8") as f:
        return {int(r["ID"]): int(r["BuyPrice"]) for r in csv.DictReader(f) if int(r["BuyPrice"] or 0) > 0}


def eglink_prices():
    """What EG Link's players paid, as the full price in copper: {(npc, item): copper}, for coin sales."""
    if not EGLINK.exists():
        return {}
    out = {}
    for npc_id, v in json.loads(EGLINK.read_text(encoding="utf-8"))["vendors"].items():
        for item, sale in (v.get("sells") or {}).items():
            if sale.get("costItems"):
                continue
            full = [paid / STANDING_SHARE[at] for at, paid in (sale.get("costs") or {}).items() if at in STANDING_SHARE]
            if full and max(full) > 0:
                out[(int(npc_id), int(item))] = int(round(max(full)))
    return out


def item_factions():
    """Each item a standing with a faction is needed for: {item: faction ID}, from ItemSparse."""
    with open(SPARSE, newline="", encoding="utf-8") as f:
        return {int(r["ID"]): int(r["MinFactionID"]) for r in csv.DictReader(f) if int(r["MinFactionID"] or 0) > 0}


def recipe_spells():
    """Each recipe's spell by its profession's skill line and its name: {(line, name): spell}."""
    names = {int(r["ID"]): r["Name_lang"] for r in rows("SpellName")}
    by_name = {}
    for r in rows("SkillLineAbility"):
        line, spell = int(r["SkillLine"]), int(r["Spell"])
        if spell in names:
            by_name.setdefault((line, names[spell]), spell)
    return by_name


def spell_lines():
    """The skill lines each spell is a recipe of: {spell: {line}}, from SkillLineAbility."""
    out = {}
    for r in rows("SkillLineAbility"):
        out.setdefault(int(r["Spell"]), set()).add(int(r["SkillLine"]))
    return out


def read_drops():
    """Each pattern item's droppers as its Wowhead Forever page lists them: {item: [(npc, name, first zone, how
    many drops seen, of how many kills, Wowhead's classification)]}, an empty list where the page lists none. An
    item not read isn't in it."""
    if not DROPS.exists():
        return {}
    out = {}
    for item, v in json.loads(DROPS.read_text(encoding="utf-8"))["items"].items():
        if v.get("missing"):
            continue
        out[int(item)] = [(n["npc"], n["name"], (n.get("zones") or [0])[0], int(n.get("count") or 0),
                           int(n.get("outof") or 0), int(n.get("classification") or 0)) for n in v.get("npcs") or []]
    return out


def chance(count, outof):
    """A drop chance in tenths of a percent, rounded half up, in whole numbers (the addon's test works it the same)."""
    return (count * 2000 + outof) // (2 * outof)


def _likelier(a, b):
    """The likelier of two (npc, row) drops first, by count / kills in whole numbers, then by the creature's ID."""
    x, y = a[1][2] * b[1][3], b[1][2] * a[1][3]
    if x != y:
        return -1 if x > y else 1
    return (a[0] > b[0]) - (a[0] < b[0])


def drop_chances(rows):
    """What a drop from many says of its creatures, from their pages' rows {npc: (name, zone, count, kills, class)}
    (its vendors left out): (how it's worded, [(name, zone, chance)] for the likeliest three), or None where no
    creature was seen SEEN_AT_LEAST times. Bosses where they drop at least half of it, the bosses alone named; by name
    where the likeliest has NAMED_AT or more, or the likeliest three drop at least half (as bosses where all three
    are); else many (the addon words it from the likeliest's chance)."""
    total = sum(r[2] for r in rows.values())
    seen = sorted(((npc, r) for npc, r in rows.items() if r[3] >= SEEN_AT_LEAST), key=functools.cmp_to_key(_likelier))
    if not seen:
        return None
    bosses = [x for x in seen if x[1][4] == 3]
    boss_drops = sum(r[2] for r in rows.values() if r[4] == 3)

    def kept(rows_):
        return [(r[0], r[1], chance(r[2], r[3])) for _npc, r in rows_[:3]]
    if bosses and boss_drops * 2 >= total:
        return BOSSES, kept(bosses)
    if sum(r[2] for _npc, r in seen[:3]) * 2 >= total or chance(seen[0][1][2], seen[0][1][3]) >= NAMED_AT:
        # Named as bosses where every one named is a boss (the green dragons, Azuregos, Lord Kazzak).
        return (BOSSES if all(r[4] == 3 for _npc, r in seen[:3]) else BY_NAME), kept(seen)
    return MANY, kept(seen)


def season_items():
    """The pattern items Season of Discovery added, and every item the read looked at: (sod, read)."""
    items = json.loads(SEASON.read_text(encoding="utf-8"))["items"]
    return {int(i) for i, v in items.items() if v.get("sod")}, {int(i) for i in items}


def item_teaches():
    """The recipes each item teaches, by the game's IDs: {item: {spell}}, from ItemEffect and
    ItemXItemEffect (an effect that teaches a spell when used, trigger 6), as build_professions.py reads them."""
    effects = {}
    with open(ROOT / "data" / "professions" / "ItemEffect.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["TriggerType"] == "6" and int(r["SpellID"] or 0) > 0:
                effects[r["ID"]] = int(r["SpellID"])
    out = {}
    with open(ROOT / "data" / "professions" / "ItemXItemEffect.csv", newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["ItemEffectID"] in effects:
                out.setdefault(int(r["ItemID"]), set()).add(effects[r["ItemEffectID"]])
    return out


def season_recipes():
    """The recipes only Season of Discovery's patterns teach, {spell: a pattern's name}, by the spell each
    pattern teaches in the game's tables (never by name: Recipe: Mildly-Irradiated Rejuvenation Potion teaches
    Mildly Irradiated Rejuvenation Potion). A recipe another named item teaches too is kept: the Argent Dawn's
    Golden Mantle of the Dawn, which Season of Discovery sells again under a new item. A Season of Discovery item that
    teaches nothing in the tables stops the build, unless its row says what it is ("teaches": why not), so none
    is missed. build_professions.py leaves these recipes out of the recipe lists, and this build gives them no
    source."""
    rows_ = json.loads(SEASON.read_text(encoding="utf-8"))["items"]
    sod, _read = season_items()
    teaches = item_teaches()
    unmatched = sorted(i for i in sod if not teaches.get(i) and not rows_[str(i)].get("teaches"))
    if unmatched:
        sys.exit("season-of-discovery.json: these Season of Discovery patterns teach no recipe in the game's tables: "
                 + "; ".join(f"{i} {rows_[str(i)].get('name')}" for i in unmatched))
    # Another item counts only where the game's ItemSparse names it: the tables also hold nameless items
    # (250390 to 250399, Wowhead Forever has no page for them) teaching the Scarlet Soldier's plans and the rest.
    with open(SPARSE, newline="", encoding="utf-8") as f:
        named = {int(r["ID"]) for r in csv.DictReader(f) if r["Display_lang"]}
    kept = {spell for item, spells in teaches.items() if item not in sod and item in named for spell in spells}
    return {spell: rows_[str(item)].get("name") for item in sorted(sod) for spell in sorted(teaches.get(item, ()))
            if spell not in kept}


def holidays():
    """The hand list of what is had only during a holiday: ({holiday ID: its English name},
    {item: holiday ID}, {item: its name}, {spell: holiday ID} for a recipe whose pattern's name isn't its own)."""
    data = json.loads(HOLIDAYS.read_text(encoding="utf-8"))
    events = {int(k): v for k, v in data["events"].items()}
    items = {int(k): int(v["event"]) for k, v in data["items"].items()}
    spells = {int(k): int(v["event"]) for k, v in (data.get("spells") or {}).items()}
    for what, event in list(items.items()) + list(spells.items()):
        if event not in events:
            sys.exit(f"holidays.json: {what} names holiday {event}, which isn't in its events")
    return events, items, {int(k): v["name"] for k, v in data["items"].items()}, spells


def build():
    """Every recipe's sources, as main() writes them, with what it says about the build."""
    data = json.loads(SRC.read_text(encoding="utf-8"))
    faction_of = item_factions()
    by_name = recipe_spells()
    teaches, lines_of, drops = item_teaches(), spell_lines(), read_drops()
    sod, read = season_items()
    events, holiday, holiday_name, holiday_spells = holidays()
    unread = sorted(item for items in data["lists"].values() for item, *_ in items if item >= 200000 and item not in read)

    quests = data.get("quests", {})
    sellers = {}
    for npc_id, npc in data["npcs"].items():
        for item, sale in npc["sells"].items():
            sellers.setdefault(int(item), []).append((int(npc_id), sale))

    patterns = {item for items in data["lists"].values() for item, *_ in items} - sod
    added, eglink = eglink_sellers(patterns, data["npcs"], sellers)
    for item, more in added.items():
        sellers.setdefault(item, []).extend(more)

    # Where EG Link has the sale and doesn't mark it limited, a stock Wowhead gives it is dropped (0: always in
    # stock). A sale only Wowhead lists keeps its stock, and one EG Link marks limited keeps Wowhead's number.
    unlimited, unmarked = eglink_unlimited(), []
    for item, pairs in sellers.items():
        for i, (npc_id, sale) in enumerate(pairs):
            if sale[1] > 0 and (npc_id, item) in unlimited:
                unmarked.append((item, npc_id, sale[1]))
                pairs[i] = (npc_id, (sale[0], 0) + tuple(sale[2:]))

    # A coin price is the game's BuyPrice; EG Link's where the game has none; else the one already read.
    buy, paid, changed = item_buy_prices(), eglink_prices(), []
    for item, pairs in sellers.items():
        for i, (npc_id, sale) in enumerate(pairs):
            if sale[2] or not sale[0]:
                continue
            price = buy.get(item) or paid.get((npc_id, item)) or sale[0]
            if price != sale[0]:
                changed.append((abs(price - sale[0]), item, npc_id, sale[0], price))
                pairs[i] = (npc_id, (price,) + tuple(sale[1:]))

    recipes, used, unmatched = {}, set(), 0
    pooled = {}
    # What each vendor who doesn't want coin takes, where EG Link saw it; and each container's English name.
    paid_with, boxes = eglink_costs(), {}
    # Each recipe's pattern items' droppers, for those whose page was read: {spell: {npc: (name, zone)}}, and their
    # pages' rows {spell: {npc: (name, zone, count, kills, class)}}, a creature on two pages kept where seen most.
    dropped_by, odds = {}, {}
    counts = {"vendor": 0, "quest": 0, "mob": 0, "world": 0, "holiday": 0}
    seasonal = []
    for prof, items in data["lists"].items():
        for item, name, _skill, source, more in items:
            if item in sod:
                seasonal.append(name)
                continue
            # The recipe the game's tables say the pattern teaches, of its own profession (a spell in no
            # skill line is a recipe newer than the tables' lines: Pattern: Centaur Hoofwarmers); by name
            # only where the tables teach nothing.
            taught = sorted(s for s in teaches.get(item, ()) if LINES[prof] in lines_of.get(s, {LINES[prof]}))
            m = PATTERN.match(name)
            spell = taught[0] if taught else (m and by_name.get((LINES[prof], m.group(2))))
            if not spell:
                unmatched += 1
                continue
            if item in drops:
                found = dropped_by.setdefault(spell, {})
                found.update((npc, (n, zone)) for npc, n, zone, *_ in drops[item])
                rows = odds.setdefault(spell, {})
                for npc, n, zone, count, outof, cls in drops[item]:
                    if npc not in rows or outof > rows[npc][3]:
                        rows[npc] = (n, zone, count, outof, cls)
            if item in holiday:
                holiday_spells[spell] = holiday[item]
            entry = recipes.setdefault(spell, {})
            vendors = sorted(sellers.get(item, []))
            # A recipe taught by two pattern items keeps the vendors of both.
            pool = pooled.setdefault(spell, [])
            pool_ids = {npc_id for npc_id, _, _ in pool}
            pool += [(npc_id, sale, item) for npc_id, sale in vendors if npc_id not in pool_ids]
            pool.sort(key=lambda row: (row[0], row[1]))
            vendors = [(npc_id, sale) for npc_id, sale, _ in pool]
            if vendors:
                flat = []
                for npc_id, sale in vendors:
                    flat += [npc_id, sale[0], max(0, sale[1])]
                    used.add(npc_id)
                entry["v"] = flat
                # What the easiest of them asks besides coin: nothing (no `n`), a
                # standing with its faction (4 friendly to 7 exalted), or 1 where
                # every one of them wants some other currency.
                for_coin = [sale[3] for _, sale in vendors if not sale[2]]
                least = min(for_coin) if for_coin else 1
                if least:
                    entry["n"] = least
                # Where any vendor asks a standing, what each one asks besides coin, so a side is told
                # its own vendor's: a standing (4 to 7) and the faction it is with (the pattern item's
                # own), or 1 for another currency.
                asks = []
                for npc_id, sale, pattern in pool:
                    code = 1 if sale[2] else (sale[3] if sale[3] >= 4 else 0)
                    if code:
                        asks += [npc_id, code, faction_of.get(pattern, 0) if code >= 4 else 0]
                if any(code >= 4 for code in asks[1::3]):
                    entry["s"] = asks
                else:
                    entry.pop("s", None)
                # What each vendor who wants something other than coin takes, where it's known.
                other = []
                for npc_id, sale, pattern in pool:
                    if sale[2] and (npc_id, pattern) in paid_with:
                        other += [npc_id, *paid_with[(npc_id, pattern)]]
                if other:
                    entry["x"] = other
            vendor_ids = {npc_id for npc_id, _ in vendors}
            # Wowhead lists a vendor among a pattern's droppers too (Pix Xizzix, Kendor Kabonka): one who sells
            # it isn't a dropper, so when every mob it names is a seller there is no drop to show.
            mobs = [ident for _n, kind, ident, _z, _c in more if kind in (1, 2)]
            sold_only = bool(mobs) and all(ident in vendor_ids for ident in mobs)
            for n, kind, ident, zone, category in more:
                if kind == 5 and n and "q" not in entry:
                    quest = quests.get(str(ident)) or [0, 0, 0]
                    entry["q"] = (n, category if category > 0 else 0, quest[0] if quest[0] in (1, 2) else 0)
                elif kind in (1, 2) and n and ident not in vendor_ids and 2 in source and "d" not in entry:
                    entry["d"] = (n, zone)
                elif kind == 3 and n and ident and "b" not in entry:
                    # An item it comes out of: a container.
                    entry["b"] = ident
                    boxes[ident] = n
            if 2 in source and "d" not in entry and not sold_only:
                entry["w"] = True
            if spell in holiday_spells:
                # Wowhead's "drop" for a holiday's pattern is the holiday's gift: no world drop.
                entry["h"] = holiday_spells[spell]
                entry.pop("w", None)
            if not entry:
                del recipes[spell]

    # What a pattern's own page says drops it, where the lists say less. A vendor Wowhead lists among the
    # droppers sells it (as above), so isn't one.
    drop_counts = {"named": 0, "many": 0, "unlisted": 0}
    for spell, found in sorted(dropped_by.items()):
        sold_by = set(recipes.get(spell, {}).get("v", [])[0::3])
        mobs = sorted((npc, at) for npc, at in found.items() if npc not in sold_by)
        dropped_by[spell] = [npc for npc, _ in mobs]
        entry = recipes.get(spell)
        if spell in holiday_spells:
            continue
        if not entry and len(mobs) == 1:
            recipes[spell] = {"d": mobs[0][1]}
            drop_counts["named"] += 1
        elif not entry and mobs:
            recipes[spell] = {"w": True}
            drop_counts["many"] += 1
        elif entry and entry.get("w") and not mobs:
            del entry["w"]
            drop_counts["unlisted"] += 1
            if not entry:
                del recipes[spell]

    # A Season of Discovery recipe has no source, whatever other item's name matches it.
    for spell in season_recipes():
        recipes.pop(spell, None)

    for spell, event in holiday_spells.items():
        if spell in by_name.values():
            recipes.setdefault(spell, {})["h"] = event
            recipes[spell].pop("w", None)

    # A drop from many keeps its creatures' chances where its pages give them; a vendor of it is no dropper.
    chances = {"kept": 0, "plain": 0}
    for spell, entry in recipes.items():
        if not entry.get("w"):
            continue
        sold_by = set(entry.get("v", [])[0::3])
        rows = {npc: r for npc, r in odds.get(spell, {}).items() if npc not in sold_by}
        said = drop_chances(rows) if rows else None
        if said:
            entry["w"] = said
            chances["kept"] += 1
        else:
            chances["plain"] += 1

    for entry in recipes.values():
        for key, label in (("v", "vendor"), ("q", "quest"), ("d", "mob"), ("w", "world"), ("h", "holiday")):
            if key in entry:
                counts[label] += 1
    return {"data": data, "recipes": recipes, "used": used, "eglink": eglink, "holiday": holiday,
            "holiday_name": holiday_name, "holiday_spells": holiday_spells, "events": events, "counts": counts,
            "unmatched": unmatched, "seasonal": seasonal, "unread": unread, "unmarked": unmarked, "changed": changed,
            "dropped_by": dropped_by, "drop_counts": drop_counts, "chances": chances, "boxes": boxes}


def dropped_unsold():
    """The recipes whose pattern's own Wowhead Forever page names a creature that drops it and that no vendor
    sells: {spell}. build_professions.py counts them as drops, not as a vendor's patterns."""
    built = build()
    return {spell for spell, mobs in built["dropped_by"].items() if mobs and "v" not in built["recipes"].get(spell, {})}


def main():
    built = build()
    data, recipes, used, eglink = built["data"], built["recipes"], built["used"], built["eglink"]
    holiday, holiday_name, holiday_spells = built["holiday"], built["holiday_name"], built["holiday_spells"]
    events, counts, unmatched, seasonal = built["events"], built["counts"], built["unmatched"], built["seasonal"]
    unread, unmarked, changed = built["unread"], built["unmarked"], built["changed"]
    lines = [
        "-- Where each recipe comes from, by name: who sells it and for how much, the",
        "-- quest that gives it, the mob that drops it. From Wowhead's WoW Forever",
        f"-- recipe lists and vendor pages (read {data.get('fetched', '?')}), and the vendors players",
        "-- opened on Forever, from EG Link (Efficient Games, CC BY 4.0); regenerated by the build,",
        "-- not by hand.",
        "local _, ns = ...",
        "",
        "ns.RecipeSources = {",
        "    -- A vendor: name, zone (area ID), side (1 Alliance, 2 Horde, 0 both), then",
        "    -- the map and the spot they stand on (0 to 100), when known.",
        "    npcs = {",
    ]
    for npc_id in sorted(used):
        npc = data["npcs"].get(str(npc_id))
        if npc:
            zone = ZONE_FIX.get(npc_id) or (npc["loc"][0] if npc["loc"] else 0)
            parts = [lua_string(npc["n"]), str(zone), str(side(npc["react"]))]
            if len(npc["spot"]) == 3 and npc["spot"][0]:
                # Wowhead's spot is on Classic's map; Forever draws a few zones differently.
                spot_x, spot_y = forever_spot(npc["spot"][0], npc["spot"][1], npc["spot"][2])
                parts += [str(npc["spot"][0]), f"{spot_x:g}", f"{spot_y:g}"]
            elif eglink.get(npc_id) and eglink[npc_id][3]:
                parts += [str(x) if i == 0 else f"{x:g}" for i, x in enumerate(eglink[npc_id][3])]
        else:
            # Known only from EG Link: its spot is where the player stood, on Forever's own map.
            name, zone, npc_side, at = eglink[npc_id]
            parts = [lua_string(name), str(zone), str(npc_side)]
            if at:
                parts += [str(at[0]), f"{at[1]:g}", f"{at[2]:g}"]
        lines.append(f"        [{npc_id}] = {{ " + ", ".join(parts) + " },")
    lines += [
        "    },",
        "    -- A recipe, by its spell: v its vendors (vendor, price in copper, how many",
        "    -- in stock or 0 for always), n what the easiest of them asks besides coin (a",
        "    -- standing, 4 friendly to 7 exalted, or 1 for another currency; none when coin",
        "    -- is enough), s what each vendor asks besides coin (vendor, standing 4 to 7 or",
        "    -- 1 for another currency, the faction of that standing or 0; a vendor not in it",
        "    -- asks coin alone), x what a vendor who doesn't want coin takes, where known",
        "    -- (vendor, how many, the item's ID or the currency's ID negated), b the",
        "    -- container it comes out of (its item ID: boxes below), q its quest, zone and",
        "    -- side, d the one mob or chest that",
        "    -- drops it and its zone, w when it drops from many (true, or the chances",
        "    -- Wowhead gives: first how it is worded, 1 by name, 2 bosses, 3 many with none",
        "    -- at 1%; then the likeliest three, each its number in mobs below and its chance",
        "    -- in tenths of a percent), h the holiday it is had during alone (the",
        "    -- game's ID for it: events below).",
        "    recipes = {",
    ]
    # Each creature a drop from many names, once ({name, zone}), by its place in `mobs`.
    mobs = sorted({(n, zone) for entry in recipes.values() if entry.get("w") not in (None, True)
                   for n, zone, _c in entry["w"][1]})
    mob_at = {mob: i + 1 for i, mob in enumerate(mobs)}
    for spell in sorted(recipes):
        entry, parts = recipes[spell], []
        if "v" in entry:
            parts.append("v = { " + ", ".join(str(x) for x in entry["v"]) + " }")
        if "n" in entry:
            parts.append(f"n = {entry['n']}")
        if "s" in entry:
            parts.append("s = { " + ", ".join(str(x) for x in entry["s"]) + " }")
        if "x" in entry:
            parts.append("x = { " + ", ".join(str(x) for x in entry["x"]) + " }")
        if "b" in entry:
            parts.append(f"b = {entry['b']}")
        if "q" in entry:
            parts.append(f"q = {{ {lua_string(entry['q'][0])}, {entry['q'][1]}, {entry['q'][2]} }}")
        if "d" in entry:
            parts.append(f"d = {{ {lua_string(entry['d'][0])}, {entry['d'][1]} }}")
        if entry.get("w") is True:
            parts.append("w = true")
        elif "w" in entry:
            kind, kept = entry["w"]
            body = [str(kind)] + [f"{mob_at[(n, zone)]}, {c}" for n, zone, c in kept]
            parts.append("w = { " + ", ".join(body) + " }")
        if "h" in entry:
            parts.append(f"h = {entry['h']}")
        lines.append(f"        [{spell}] = {{ " + ", ".join(parts) + " },")
    used_factions = sorted({f for entry in recipes.values() for f in entry.get("s", [])[2::3] if f})
    lines += [
        "    },",
        "    -- Each creature a drop from many names, numbered from 1 (w above gives the",
        "    -- number): its name, and its zone (area ID) as its Wowhead page gives first.",
        "    mobs = {",
    ]
    for i in range(0, len(mobs), 4):
        lines.append("        " + " ".join(f"{lua_string(n)}, {zone}," for n, zone in mobs[i:i + 4]))
    lines += [
        "    },",
        "    -- A faction a standing is with, by the game's ID: its English name, for when the",
        "    -- game gives none.",
        "    factions = {",
    ]
    for faction in used_factions:
        if faction not in FACTION_NAMES:
            print(f"  no name for faction {faction}: add it to FACTION_NAMES")
            continue
        lines.append(f"        [{faction}] = {lua_string(FACTION_NAMES[faction])},")
    gear = {item: event for item, event in holiday.items() if not PATTERN.match(holiday_name[item])}
    used_events = sorted(set(holiday_spells.values()) | set(gear.values()))
    lines += [
        "    },",
        "    -- A holiday, by the game's ID for it (its calendar's): its name in English, for when the",
        "    -- calendar gives none.",
        "    events = {",
    ]
    lines += [f"        [{event}] = {lua_string(events[event])}," for event in used_events]
    used_boxes = sorted({entry["b"] for entry in recipes.values() if "b" in entry})
    lines += [
        "    },",
        "    -- A container a recipe comes out of, by its item ID: its English name, for while the",
        "    -- game hasn't named it.",
        "    boxes = {",
    ]
    lines += [f"        [{box}] = {lua_string(built['boxes'][box])}," for box in used_boxes]
    lines += [
        "    },",
        "    -- Gear had only during a holiday, by item ID: the holiday's ID.",
        "    holiday = {",
    ]
    lines += [f"        [{item}] = {event}," for item, event in sorted(gear.items())]
    lines += ["    },", "}", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    print(f"-> {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)")
    print(f"  {len(recipes)} recipes, {len(used)} vendors; {unmatched} list items matched no recipe")
    print("  " + ", ".join(f"{k} {v}" for k, v in counts.items()))
    drop_counts = built["drop_counts"]
    print(f"  from the patterns' own pages: {drop_counts['named']} drop from one creature, {drop_counts['many']} from"
          f" several; {drop_counts['unlisted']} drops from many that their pages name no creature for, no longer drops")
    chances = built["chances"]
    print(f"  drops from many: {chances['kept']} with their creatures' chances, {chances['plain']} with none seen"
          f" {SEEN_AT_LEAST} times")
    print(f"  {len(seasonal)} Season of Discovery patterns left out: " + "; ".join(sorted(seasonal)))
    if unread:
        print(f"  {len(unread)} list items from ID 200000 up not in season-of-discovery.json (read their tooltips): "
              + ", ".join(str(i) for i in unread))
    print(f"  {len(holiday_spells)} holiday recipes, {len(gear)} holiday gear")
    print(f"  {sum(1 for e in recipes.values() if any(e.get('s', [])[2::3]))} recipes with a faction, {len(used_factions)} factions")
    print(f"  {len(unmarked)} vendor sales no longer limited: EG Link doesn't mark them")
    paid = sum(len(e.get("x", [])) // 3 for e in recipes.values())
    unpaid = sum(1 for e in recipes.values() for i in range(0, len(e.get("v", [])), 3)
                 if e["v"][i + 1] == 0 and e["v"][i] not in e.get("x", [])[0::3])
    print(f"  {paid} vendor sales not for coin with what they take, {unpaid} with no coin price and nothing known of"
          f" what they take; {len(used_boxes)} containers, {sum(1 for e in recipes.values() if 'b' in e)} recipes from one")
    print(f"  {len(changed)} vendor prices now the game's own; the 5 biggest changes (item, vendor, was -> now, copper):")
    for _diff, item, npc_id, was, now in sorted(changed, reverse=True)[:5]:
        print(f"    {item} at {npc_id}: {was} -> {now}")


if __name__ == "__main__":
    main()
