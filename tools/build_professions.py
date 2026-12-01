"""Builds jsalUI/Professions/ProfessionData.lua: every profession's recipes, for the profession panel.

From the game's files for the Forever build, as CSV from wago.tools (data/spells and
data/professions):
  SkillLineAbility   each profession's recipes, and the skill where each turns yellow and grey
  SpellReagents      what each recipe uses
  SpellEffect        the item each recipe makes (effect 24, "create item")
  ItemSparse         item names (patterns and vendor reagents) and prices
  SpellCooldowns     how long before a recipe can be made again (Mooncloth, the transmutes)
  ItemEffect, ItemXItemEffect   the pattern item that teaches each recipe (an effect that teaches a spell)
  SpellName          each recipe's English name, and from an enchant's the slot it goes on
  SpellTotems        the tool a recipe needs: an enchant's rod, an engineer's spanner, a smith's hammer
  TotemCategory      each kind of tool, its type and mask
and from Wowhead Forever (data/professions/wowhead-learned.txt), the skill each recipe is
learned at and how: the game's files have 1 there for nearly every recipe. And from the same
lists (data/professions/wowhead-specializations.txt), the specialisation a recipe needs.
A hotfix the game's tables don't carry yet (data/hotfix_corrections.json, tools/hotfixes.py) is put
over SpellReagents' and ItemSparse's rows as they're read.

It also writes what each material is worth (`value`, in copper), so the road can weigh a
Righteous Orb against a piece of leather: the price the game's item table gives it, a
guess from its item level where the table has none (dusts and essences), and five times
that for a hide, which comes from only a few skinnings in a hundred.

And, for Crafting profit's "Count what your crafts sell for", what a vendor pays for each item a
recipe makes (ItemSparse's SellPrice, where it is above nothing) and which of those can't be sold
at the auction house (bound when picked up, or a quest's, ItemSparse's Bonding 1 and 4), packed in
one string, `sellsPacked`, that Professions.lua turns into the tables `sells` and `bound` only when
a road first counts sales: until then they cost the string alone.

And, for Crafting profit's Leveling tab, the pattern item of each dropped recipe whose pattern can be
sold at the auction house (not bound when picked up), so the road can price it there: packed the same
way, `patternsPacked`, a table `patterns` only once a road asks.

And the pattern item of every other recipe a pattern teaches (a vendor's, a quest's, a bound drop's), so
the Professions page at a profession's cap can put a vendor's pattern on the shopping list as an item:
packed the same way, `papersPacked`, a table `papers` only once that page asks.

A recipe only Season of Discovery's patterns teach is left out (data/professions/season-of-discovery.json,
by way of build_recipe_sources.py's season_recipes): this is Forever, and the game's tables hold them all.

A recipe Wowhead's lists give no source for, whose pattern has a vendor's price, is a vendor's pattern; but
one whose pattern's own Wowhead Forever page names a creature that drops it, and that no vendor sells, is a
drop (build_recipe_sources.py's dropped_unsold).

Run: python -I tools/build_professions.py 1.60.1.70790
"""

import csv
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from maps import forever_spot  # noqa: E402
from build_recipe_sources import dropped_unsold, season_recipes  # noqa: E402
import hotfixes  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPELLS = ROOT / "data" / "spells"
PROF = ROOT / "data" / "professions"
OUT = ROOT / "jsalUI" / "Professions" / "ProfessionData.lua"
# Who sells the vendor reagents. First every vendor players opened on Forever, from EG Link (data
# from Efficient Games, https://efficient.games, CC BY 4.0; tools/refresh_eglink.py keeps it), with
# where the player stood, on Forever's own maps. It records no faction, so a vendor's side comes
# from Wowhead's word on the same NPC where the recipe sources have it, else from whose land its
# map is, else it's taken to sell to both. EG Link only has the vendors its players opened (two in
# Ironforge, 15 Nov 2026), so the rest come from each reagent's "Sold by" list on Wowhead Forever
# (data/vendors/wowhead-supplies.json, tools/wowhead/supplies.js), at the spot Wowhead gives,
# moved onto Forever's maps by tools/maps.py; and last, vendors seen in the game
# (data/vendors/vendors-seen.txt). EG Link's record of a vendor wins over both.
VENDORS = ROOT / "data" / "vendors" / "eglink-vendors.json"
SUPPLIES = ROOT / "data" / "vendors" / "wowhead-supplies.json"
SEEN = ROOT / "data" / "vendors" / "vendors-seen.txt"
WOWHEAD = PROF / "wowhead-sources.json"
ALLIANCE_MAPS = {1453, 1455, 1457, 1429, 1426, 1438, 1439, 1432, 1436, 1433, 1437}
HORDE_MAPS = {1454, 1456, 1458, 1411, 1412, 1420, 1421, 1413}


def side_of(react):
    """Wowhead's reaction [alliance, horde] (1 friendly, 0 neutral, -1 hostile, None none) as a
    side: 1 Alliance, 2 Horde, 0 both; None when it sells to neither."""
    a = react[0] is not None and react[0] >= 0
    h = len(react) > 1 and react[1] is not None and react[1] >= 0
    if not a and not h:
        return None
    return 1 if a and not h else 2 if h and not a else 0


def latin(name):
    """True when `name` has no letter outside Latin script (the road's font draws nothing else)."""
    return all(ord(c) < 0x250 or not c.isalpha() for c in name)


def english_names(known):
    """{npc: English name} from Wowhead's records, which are always English."""
    names = {}
    for npc, v in known.items():
        if v.get("n"):
            names[str(npc)] = v["n"]
    if SUPPLIES.exists():
        for sold_by in (json.loads(SUPPLIES.read_text(encoding="utf-8")).get("items") or {}).values():
            for npc, name, *_rest in sold_by:
                names.setdefault(str(npc), name)
    return names


def sellers_of(items):
    """For the vendor reagents in `items`: {item: [npc, ...]} and {npc: (name, map, x, y, side)},
    side 1 Alliance, 2 Horde, 0 both or not known."""
    if not VENDORS.exists():
        return {}, {}
    known = json.loads(WOWHEAD.read_text(encoding="utf-8")).get("npcs", {}) if WOWHEAD.exists() else {}
    sellers, shops = {}, {}
    english = english_names(known)
    for npc, v in json.loads(VENDORS.read_text(encoding="utf-8"))["vendors"].items():
        sold = sorted(int(i) for i in (v.get("sells") or {}) if int(i) in items)
        spot = (v.get("positions") or [{}])[0]
        if not sold or not spot.get("uiMap"):
            continue
        side = 0
        react = (known.get(npc) or {}).get("react")
        if react:
            side = side_of(react) or 0
        elif spot["uiMap"] in ALLIANCE_MAPS:
            side = 1
        elif spot["uiMap"] in HORDE_MAPS:
            side = 2
        # Wowhead's English name first: EG Link keeps the name in the language of whoever opened the
        # vendor, and a Korean one is drawn as boxes. Its own only when it is Latin script.
        name = english.get(npc) or (v["name"] if latin(v["name"]) else None)
        if not name:
            continue
        shops[int(npc)] = (name, int(spot["uiMap"]), round(spot["mapX"], 3), round(spot["mapY"], 3), side)
        for item in sold:
            sellers.setdefault(item, set()).add(int(npc))
    eglink = set(shops)
    # The rest of Wowhead's sellers, where it says where they stand.
    supplies = json.loads(SUPPLIES.read_text(encoding="utf-8")) if SUPPLIES.exists() else {}
    for item, sold_by in (supplies.get("items") or {}).items():
        if int(item) not in items:
            continue
        for npc, name, react, _zones, _copper in sold_by:
            if npc in eglink:
                continue
            spot = ((supplies.get("npcs") or {}).get(str(npc)) or {}).get("spot") or (known.get(str(npc)) or {}).get("spot")
            side = side_of(react) if react else 0
            if not spot or not spot[0] or side is None:
                continue
            x, y = forever_spot(int(spot[0]), float(spot[1]), float(spot[2]))
            shops[npc] = (name, int(spot[0]), round(x / 100, 3), round(y / 100, 3), side)
            sellers.setdefault(int(item), set()).add(npc)
    # Vendors seen in the game that EG Link hasn't got yet (data/vendors/vendors-seen.txt): their
    # spot and side, and what was seen for sale, alongside anything Wowhead says they sell.
    for line in SEEN.read_text(encoding="utf-8").splitlines() if SEEN.exists() else []:
        if not line.strip() or line.startswith("#"):
            continue
        npc, name, side, map_id, x, y, seen = line.split("|")
        if int(npc) in eglink:
            continue
        shops[int(npc)] = (name, int(map_id), round(float(x) / 100, 3), round(float(y) / 100, 3), int(side))
        for item in (int(i) for i in seen.split(",")):
            if item in items:
                sellers.setdefault(item, set()).add(int(npc))
    return {item: sorted(npcs) for item, npcs in sellers.items()}, shops


# Skill line, name, and its key in wowhead-learned.txt.
PROFESSIONS = [
    (171, "Alchemy", "alchemy"), (164, "Blacksmithing", "blacksmithing"), (333, "Enchanting", "enchanting"),
    (202, "Engineering", "engineering"), (165, "Leatherworking", "leatherworking"), (197, "Tailoring", "tailoring"),
    (186, "Mining", "mining"), (185, "Cooking", "cooking"), (129, "First Aid", "first-aid"),
]
# How a recipe is learned, from Wowhead's source codes.
SOURCES = {6: "trainer", 5: "vendor", 2: "drop", 4: "quest", 1: "crafted"}
PATTERN = re.compile(r"^(Pattern|Recipe|Plans|Schematic|Formula|Manual|Design): (.+)$")
# Reagents any trade goods vendor sells, by name: thread, dyes, flux, vials,
# spices and the like. They count for little when picking the cheapest recipe.
VENDOR_NAMES = {
    "Coarse Thread", "Fine Thread", "Silken Thread", "Heavy Silken Thread", "Rune Thread",
    "Red Dye", "Blue Dye", "Gray Dye", "Bleach", "Pink Dye", "Orange Dye", "Green Dye", "Purple Dye",
    "Black Dye", "Yellow Dye", "Salt", "Weak Flux", "Strong Flux", "Elemental Flux", "Empty Vial",
    "Leaded Vial", "Crystal Vial", "Imbued Vial", "Simple Wood", "Copper Rod", "Coal", "Flask of Oil",
    "Fused Wiring", "Mild Spices", "Hot Spices", "Soothing Spices", "Refreshing Spring Water",
    "Ice Cold Milk", "Simple Flour", "Holy Spices", "Silver Rod", "Golden Rod", "Truesilver Rod",
    "Arcanite Rod", "Wooden Stock", "Heavy Stock", "Fishing Line",
    # Forever's: the Runed Copper Rod takes one, and its own recipe needs that rod, so an enchanter's
    # first comes from the enchanting supply vendors (EG Link's record of what they sell).
    "Mote of Magic",
}
# The professions whose recipes' tools are written out, for their roads to make or buy them: every one with
# recipes (Enchanting's rods, Engineering's spanner and micro-adjustor, the smith's hammer an engineer and a
# smith both need, Alchemy's Philosopher's Stone). Mining's veins need no recipe's tool.
TOOL_LINES = {171, 164, 333, 202, 165, 197, 185, 129}
# ItemSparse's Bonding for an item that can't be sold at the auction house: bound when picked up (1),
# or a quest's (4). 2 is bound when worn, which can be sold until then.
BOUND = {"1", "4"}


def base36(n):
    digits = "0123456789abcdefghijklmnopqrstuvwxyz"
    out = ""
    while True:
        n, d = divmod(n, 36)
        out = digits[d] + out
        if not n:
            return out


def pack_sales(sells, bound):
    """Items in ID order, joined by commas: each the step from the item before in base 36, then "."
    and what a vendor pays in base 36 where it pays anything, then "!" for one that's bound."""
    out, last = [], 0
    for item in sorted(set(sells) | set(bound)):
        entry = base36(item - last)
        if item in sells:
            entry += "." + base36(sells[item])
        if item in bound:
            entry += "!"
        out.append(entry)
        last = item
    return ",".join(out)


def pack_patterns(patterns):
    """Recipes in spell order, joined by commas: each the step from the spell before in base 36, then
    "." and its pattern item in base 36."""
    out, last = [], 0
    for spell in sorted(patterns):
        out.append(base36(spell - last) + "." + base36(patterns[spell]))
        last = spell
    return ",".join(out)


def teachers():
    """{spell: [pattern items]}: the items whose effect teaches a recipe (trigger 6, learn on use)."""
    effects = {int(r["ID"]): r for r in rows(PROF, "ItemEffect")}
    out = {}
    for r in rows(PROF, "ItemXItemEffect"):
        e = effects.get(int(r["ItemEffectID"]))
        if e and e["TriggerType"] == "6" and int(e["SpellID"] or 0) > 0:
            out.setdefault(int(e["SpellID"]), []).append(int(r["ItemID"]))
    return out


def worth(item):
    """What a material is worth, in copper, for weighing one road against another."""
    price = int(item.get("BuyPrice") or 0)
    level = int(item.get("ItemLevel") or 0)
    # The table prices plain leather at about 0.7 of its item level squared, and
    # prices some things (dusts, essences, the newer scraps) at next to nothing.
    guess = round(0.7 * level * level * (3 if int(item.get("OverallQualityID") or 1) >= 2 else 1))
    value = max(price, guess, 1)
    if SCARCE.search(item["Display_lang"]):
        value *= 5
    return value


def rows(folder, name):
    with open(folder / f"{name}.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


# Hides: a few skinnings in a hundred give one, so each is worth several leathers
# whatever the item table prices it at.
SCARCE = re.compile(r"\bHide$")
# Leather is skinned as it is, though a recipe also makes each kind from the one
# below: a road that needs Heavy Leather asks for that, not for the Medium to make it.
GATHERED = re.compile(r"^(Light|Medium|Heavy|Thick|Rugged) Leather$")
# The slot an enchant goes on, as the words in its English name that say so; the same words, in
# the same order, as the addon's own list in Professions/CraftsAsk.lua (SLOTS), so "2H Weapon" is
# found before "Weapon". Shipped by spell, so a client in another language, whose enchant names
# are translated, knows the slot too.
ENCHANT_SLOTS = ["2H Weapon", "Weapon", "Shield", "Bracer", "Chest", "Cloak", "Boots", "Gloves"]
# Recipes Wowhead names no source for that a trainer teaches: First Aid's last three
# bandages, from the doctors of the Triage quest (Wowhead's First Aid guide, read
# 13 Nov 2026, which calls it unconfirmed on a live realm).
TAUGHT = {(129, "Heavy Mageweave Bandage"), (129, "Runecloth Bandage"), (129, "Heavy Runecloth Bandage")}


def recipe_reagents():
    """By recipe spell: its reagents and how many of each, from SpellReagents with the hotfixes put over it."""
    out = {}
    for r in hotfixes.fix(rows(PROF, "SpellReagents"), "data/professions/SpellReagents.csv"):
        pairs = [(int(r[f"Reagent_{i}"]), int(r[f"ReagentCount_{i}"])) for i in range(8)]
        out[int(r["SpellID"])] = [(item, count) for item, count in pairs if item > 0 and count > 0]
    return out


def learned():
    out = {}
    for line in (PROF / "wowhead-learned.txt").read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        prof, entries = line.split(" ", 1)
        for entry in entries.split(","):
            spell, skill, source = (int(x) for x in entry.split(":"))
            out[spell] = (skill, source)
    return out


def main():
    build = sys.argv[1] if len(sys.argv) > 1 else "unknown"
    names = {int(r["ID"]): r["Name_lang"] for r in rows(SPELLS, "SpellName")}
    abilities = rows(SPELLS, "SkillLineAbility")
    reagents = recipe_reagents()
    makes = {}
    for r in rows(PROF, "SpellEffect"):
        if r["Effect"] == "24" and r["DifficultyID"] == "0" and int(r["EffectItemType"] or 0) > 0:
            points = float(r.get("EffectBasePointsF") or 0)
            makes[int(r["SpellID"])] = (int(r["EffectItemType"]), max(1, int(round(points)) or 1))
    items = {int(r["ID"]): r for r in hotfixes.fix(rows(PROF, "ItemSparse"), "data/professions/ItemSparse.csv")}
    patterns = {}
    for item_id, item in items.items():
        m = PATTERN.match(item["Display_lang"])
        if m and int(item.get("BuyPrice") or 0) > 0:
            patterns.setdefault(m.group(2), (item_id, int(item["BuyPrice"]), int(item.get("RequiredSkillRank") or 0)))
    teaches = teachers()
    vendor = {item_id: int(item.get("BuyPrice") or 0) for item_id, item in items.items()
              if item["Display_lang"] in VENDOR_NAMES and int(item.get("BuyPrice") or 0) > 0}
    known = learned()
    seasonal = season_recipes()
    drops_only = dropped_unsold()
    # A recipe's wait before it can be made again, in seconds: its own or its
    # category's (the transmutes share one), whichever is longer.
    waits = {}
    for r in rows(PROF, "SpellCooldowns"):
        if r["DifficultyID"] == "0":
            wait = max(int(r["CategoryRecoveryTime"] or 0), int(r["RecoveryTime"] or 0)) // 1000
            if wait > 0:
                waits[int(r["SpellID"])] = wait
    slow = {}
    # The kinds of tool each recipe needs (up to two), and each kind's type and mask.
    totems = {}
    for r in rows(SPELLS, "SpellTotems"):
        kinds = [int(r[f"RequiredTotemCategoryID_{i}"] or 0) for i in range(2)]
        totems[int(r["SpellID"])] = [k for k in kinds if k > 0]
    kinds = {int(r["ID"]): (int(r["TotemCategoryType"]), int(r["TotemCategoryMask"]))
             for r in rows(SPELLS, "TotemCategory")}
    tools = {}
    # The specialisation a recipe needs (Goblin Engineer, Armorsmith, Tribal Leatherworking).
    special, needs = {}, {}
    for line in (PROF / "wowhead-specializations.txt").read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            for entry in line.split(" ", 1)[1].split(","):
                spell, spec = (int(x) for x in entry.split(":"))
                special[spell] = spec

    # tools/refresh_eglink.py reads the build back from the words "own tables (build X)" in the
    # header below, to rebuild this file on the same build after a refresh: keep that phrase.
    lines = [
        "-- Every profession's recipes, for the profession panel: what each needs and",
        "-- makes, the skill it's learned at, and where it turns yellow and grey. From",
        f"-- the game's own tables (build {build}) and Wowhead Forever for the learn",
        "-- skill; regenerated by the build, not by hand.",
        "local _, ns = ...",
        "",
        "-- A recipe: { spell, learnedAt, yellow, grey, how (1 trainer, 2 pattern from",
        "-- a vendor, 3 drop, 4 quest, 0 other), item made, how many, then each reagent",
        "-- and its count }.",
        "ns.ProfessionData = {",
    ]
    how_code = {"trainer": 1, "vendor": 2, "drop": 3, "quest": 4}
    report = []
    used_vendor = set()
    used = set()
    left_out = []
    slots = {}
    every = []
    # A dropped recipe's pattern that can be sold at the auction house: the lowest such item.
    dropped = {}
    # Every other recipe a pattern teaches: its pattern item, one with a vendor's price first, then the lowest.
    papers = {}
    for line_id, title, key in PROFESSIONS:
        recipes, seen = [], set()
        # A pattern is found by the name of the recipe it teaches, and two recipes can share a
        # name: Forever's Enchant Bracer - Agility for +9 (Nexus Crystals, yellow at 320) and the
        # one for +5 (Vision Dust), whose formula needs 190. The +9 one, which Wowhead's lists
        # leave out, took that formula: learned at 190, from a vendor.
        # Where a name is shared, the copy Wowhead's lists leave out is left out here
        # too: every such copy looked at says "This spell is not in game" on Wowhead Forever (the
        # +9 enchant, Golden Scale Boots, Black Grasp of the Destroyer, Icebane Breastplate,
        # Sylvan Crown, Lesser Arcane Elixir), as were the
        # raid sets' copies (ice, Ahn'Qiraj) that had no pattern of their name and stayed out.
        by_name = {}
        for r in abilities:
            if r["SkillLine"] == str(line_id) and reagents.get(int(r["Spell"])):
                by_name.setdefault(names.get(int(r["Spell"]), ""), set()).add(int(r["Spell"]))
        for r in abilities:
            if r["SkillLine"] != str(line_id):
                continue
            spell = int(r["Spell"])
            if spell in seen or spell not in reagents or not reagents[spell]:
                continue
            yellow, grey = int(r["TrivialSkillLineRankLow"] or 0), int(r["TrivialSkillLineRankHigh"] or 0)
            skill, source = known.get(spell, (0, 0))
            if skill >= 9999 or grey <= 0:
                continue
            name = names.get(spell, "")
            pattern = patterns.get(name)
            shared = len(by_name.get(name, ())) > 1
            if shared and spell not in known:
                continue
            if skill <= 0:
                # Not on Wowhead: a pattern's required skill, else where it turns yellow.
                skill = pattern[2] if pattern else 0
                if skill <= 0:
                    continue
            how = how_code.get(SOURCES.get(source, ""), 0)
            if how == 0 and pattern:
                # A pattern with a price is a vendor's, unless its page names who drops it and no one sells it.
                how = 3 if spell in drops_only else 2
            if how == 0 and (line_id, name) in TAUGHT:
                how = 1
            if spell in seasonal and how != 1:
                left_out.append(names.get(spell, str(spell)))
                continue
            item, count = makes.get(spell, (0, 0))
            seen.add(spell)
            if spell in waits:
                slow[spell] = waits[spell]
            if spell in special:
                needs[spell] = special[spell]
            if how == 3:
                sold = sorted(i for i in teaches.get(spell, []) if i in items and PATTERN.match(items[i]["Display_lang"])
                              and (items[i].get("Bonding") or "0") not in BOUND)
                if sold:
                    dropped[spell] = sold[0]
            if how != 1 and spell not in dropped:
                taught = sorted((int(items[i].get("BuyPrice") or 0) <= 0, i) for i in teaches.get(spell, [])
                                if i in items and PATTERN.match(items[i]["Display_lang"]))
                if taught:
                    papers[spell] = taught[0][1]
            flat = [spell, skill, max(yellow, skill), grey, how, item, count]
            for reagent, n in reagents[spell]:
                flat += [reagent, n]
                used.add(reagent)
                if reagent in vendor:
                    used_vendor.add(reagent)
            recipes.append(flat)
            every.append(flat)
            if line_id in TOOL_LINES:
                for kind in totems.get(spell, []):
                    tools.setdefault(kind, []).append(spell)
            if line_id == 333:
                word = next((w for w in ENCHANT_SLOTS if "Enchant " + w in name), None)
                if word:
                    slots[spell] = word
        recipes.sort(key=lambda x: (x[1], x[0]))
        lines.append(f'    [{line_id}] = {{ name = "{title}", recipes = {{')
        for flat in recipes:
            lines.append("        { " + ", ".join(str(x) for x in flat) + " },")
        lines.append("    } },")
        report.append(f"{title}: {len(recipes)} recipes")
    lines.append("    -- Reagents any trade goods vendor sells, and their price in copper.")
    lines.append("    vendor = { " + ", ".join(f"[{i}] = {vendor[i]}" for i in sorted(used_vendor)) + " },")
    valued = sorted(i for i in used if i not in used_vendor and i in items)
    lines.append("    -- What every other reagent is worth, in copper: the game's own price for it, a")
    lines.append("    -- guess from its level where it has none, and more for a hide. For weighing")
    lines.append("    -- one road against another, not for telling anyone a price.")
    lines.append("    value = { " + ", ".join(f"[{i}] = {worth(items[i])}" for i in valued) + " },")
    gathered = sorted(i for i in used if i in items and GATHERED.match(items[i]["Display_lang"]))
    lines.append("    -- Reagents a recipe makes that are also gathered as they are (leather): the")
    lines.append("    -- road asks for these themselves, not for what they could be made from.")
    lines.append("    gathered = { " + ", ".join(f"[{i}] = true" for i in gathered) + " },")
    # The items that are tools of the types those recipes need, and the kind each is; and those a vendor
    # sells (a Blacksmith Hammer, a Mining Pick), at their price, for a road to buy rather than make.
    types = {kinds[k][0] for k in tools}
    tool_items = {item_id: int(item.get("TotemCategoryID") or 0) for item_id, item in items.items()
                  if kinds.get(int(item.get("TotemCategoryID") or 0), (None,))[0] in types}
    sellers, shops = sellers_of(used_vendor)
    tool_sellers, tool_vendors = sellers_of(set(tool_items))
    tool_shop = {i: int(items[i].get("BuyPrice") or 0) for i in tool_items
                 if i in tool_sellers and int(items[i].get("BuyPrice") or 0) > 0}
    for i in tool_shop:
        sellers[i] = tool_sellers[i]
        for npc in tool_sellers[i]:
            shops.setdefault(npc, tool_vendors[npc])
    lines.append("    -- Who sells each of those reagents (and each tool a vendor sells, toolShop), as vendors' numbers; and each vendor: its name,")
    lines.append("    -- map, the spot on it (0 to 1) and its side (1 Alliance, 2 Horde, 0 both or not known).")
    lines.append("    -- From every vendor players opened on Forever (Efficient Games, CC BY 4.0).")
    lines.append("    sellers = { " + ", ".join(f'[{i}] = "{",".join(str(n) for n in sorted(sellers[i]))}"' for i in sorted(sellers)) + " },")
    lines.append("    shops = {")
    for npc in sorted(shops):
        name, map_id, x, y, side = shops[npc]
        escaped = name.replace(chr(92), chr(92) * 2).replace('"', chr(92) + '"')
        lines.append(f'        [{npc}] = {{ "{escaped}", {map_id}, {x}, {y}, {side} }},')
    lines.append("    },")
    lines.append("    -- Recipes that can't be made again for a while, and how long in seconds: the")
    lines.append("    -- road takes one only when nothing else gives a point.")
    lines.append("    cooldown = { " + ", ".join(f"[{i}] = {slow[i]}" for i in sorted(slow)) + " },")
    lines.append("    -- Recipes only someone with a specialisation can learn, and the specialisation's")
    lines.append("    -- spell: on the road only once you know the recipe.")
    lines.append("    needs = { " + ", ".join(f"[{i}] = {needs[i]}" for i in sorted(needs)) + " },")
    lines.append("    -- The slot each enchant goes on, from its English name: the words Guild crafts")
    lines.append("    -- looks for in it, so the slot is known whatever language the game shows it in.")
    lines.append("    enchantSlot = { " + ", ".join(f'[{i}] = "{slots[i]}"' for i in sorted(slots)) + " },")
    used_kinds = set(tools) | set(tool_items.values())
    lines.append("    -- The tool a recipe needs (an enchant's rod, an engineer's spanner, a smith's hammer), by the kind of")
    lines.append("    -- tool: the recipes that need each. From the game's own tables.")
    lines.append("    tools = {")
    for kind in sorted(tools):
        lines.append(f"        [{kind}] = {{ " + ", ".join(str(x) for x in sorted(tools[kind])) + " },")
    lines.append("    },")
    lines.append("    -- Each kind of tool: its type and its mask. A tool does the work of a kind of the same")
    lines.append("    -- type whose mask its own holds: a Runed Golden Rod a Copper or Silver one's.")
    lines.append("    toolKinds = { " + ", ".join(f"[{k}] = {{ {kinds[k][0]}, {kinds[k][1]} }}" for k in sorted(used_kinds)) + " },")
    lines.append("    -- The items that are those tools, and the kind each is.")
    lines.append("    toolItems = { " + ", ".join(f"[{i}] = {tool_items[i]}" for i in sorted(tool_items)) + " },")
    lines.append("    -- Those a vendor sells, and the price in copper: a road buys one of these rather than make a tool.")
    lines.append("    -- Who sells each is in `sellers`, as for the vendor reagents.")
    lines.append("    toolShop = { " + ", ".join(f"[{i}] = {tool_shop[i]}" for i in sorted(tool_shop)) + " },")
    # What each item a recipe makes brings back from a vendor, and which can't go to the auction house.
    crafted = sorted({flat[5] for flat in every if flat[5] and flat[5] in items})
    sells = {i: int(items[i].get("SellPrice") or 0) for i in crafted if int(items[i].get("SellPrice") or 0) > 0}
    bound = {i for i in crafted if (items[i].get("Bonding") or "0") in BOUND}
    lines.append("    -- What a vendor pays for each item a recipe makes, in copper, where it pays anything; and the ones")
    lines.append("    -- bound to you when made, or a quest's, which can't be sold at the auction house. For counting what")
    lines.append("    -- your crafts sell for, an option of Crafting profit's. Packed: by item ID, the step from the item")
    lines.append("    -- before in base 36, \".\" and the price in base 36, \"!\" for bound; Professions.lua unpacks it into")
    lines.append("    -- `sells` and `bound` the first time a road reads either.")
    lines.append(f'    sellsPacked = "{pack_sales(sells, bound)}",')
    lines.append("    -- The pattern item of each dropped recipe (how 3) that isn't bound when picked up, so it can be")
    lines.append("    -- bought at the auction house: by spell, the step from the spell before in base 36, \".\" and the")
    lines.append("    -- item in base 36. Professions.lua unpacks it into `patterns` the first time a road reads it.")
    lines.append(f'    patternsPacked = "{pack_patterns(dropped)}",')
    lines.append("    -- The pattern item of every other recipe a pattern teaches (a vendor's, a quest's, a bound drop's), for")
    lines.append("    -- putting a vendor's pattern on the shopping list: packed as `patternsPacked` is, by spell. Professions.lua")
    lines.append("    -- unpacks it into `papers` the first time it's read.")
    lines.append(f'    papersPacked = "{pack_patterns(papers)}",')
    lines += ["}", ""]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    print(f"-> {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)")
    for line in report:
        print("  " + line)
    print(f"  {len(left_out)} Season of Discovery recipes left out: " + "; ".join(sorted(left_out)))
    print(f"  {len(used_vendor)} vendor reagents, {len(valued)} others valued, {len(slow)} recipes with a wait, {len(needs)} for a specialisation, {len(slots)} enchants with a slot, "
          f"{sum(len(v) for v in tools.values())} recipes that need a tool, "
          f"{len(shops)} vendors selling {len(sellers)} of the vendor reagents, "
          f"{len(sells)} crafted items a vendor buys, {len(bound)} bound or a quest's, "
          f"{len(dropped)} dropped patterns that can be sold, {len(papers)} other recipes' patterns")


if __name__ == "__main__":
    main()
