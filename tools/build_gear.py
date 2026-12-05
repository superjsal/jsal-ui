"""Builds jsalUI/Gear/GearData.lua: the gear the gear plan chooses from, and each spec's stat weights.

Items come from Wowhead Forever's gear lists (data/gear/wowhead-items.json: every uncommon and
better armor piece, jewel, cloak and weapon it lists, read slot by slot), with where each one comes
from: a drop (and from whom, and where), a quest, a vendor or a recipe. Zone names are the game's own
(data/gear/zones.json, from its AreaTable). Item names aren't kept: the game gives them, along with
each item's stats, while you play.

Stat weights are WoWSims': what one point of each stat is worth to a spec. Where WoWSims Forever
(github.com/wowsims/forever, MIT licence, built for Forever's own game) has a preset for a tree,
it's that (data/gear/wowsims-forever/, LICENSE and the commit beside them; FOREVER below names
each). Forever's sims weigh crit, hit, dodge, parry and block per point of rating; the editor's are
per 1%, so they're multiplied by Forever's ratings for 1% (RATING_PER_PERCENT). Where it has none
(mage, warlock, and the paladin, shaman and druid healers; hunter until 15 Nov 2026), it's WoWSims Classic's
(data/gear/wowsims/*.sim.ts, github.com/wowsims/classic, MIT). Both are tuned for level 60, where
Stamina counts for little; for leveling, every spec's Stamina is at least STAMINA_SHARE of its top
main stat, so a piece with more of it ranks a little higher.

Checked against what the game makes of each stat (14 Nov 2026, WoWSims' latest, unchanged since
March 2025), two are put right in checked():
- A hunter's Agility is 2 ranged attack power a point, and 1% crit for 53 of it at 60, so it's worth
  at least 2 RAP plus that much crit, by WoWSims' own RAP and crit weights. Theirs, 0.64, is under a
  third of that, and made 14 Stamina with 6 Strength beat 6 Agility for a hunter.
- The healing sims weigh spell power, which in WoWSims is damage and healing. An item of "+Healing"
  (healing only) is its own stat in the game, and they gave it nothing: it gets spell power's weight.

One rule for Stamina, every class alike: damage and healing trees keep WoWSims' small figure (at
least STAMINA_SHARE of the top main stat), and a tank tree takes a WoWSims tank set that weighs
Stamina as a tank does. Neither WoWSims has a Protection paladin set that does (Classic's weighs it
at 0, tuned for raid avoidance; Forever's has none), so a Protection paladin takes the warrior
tank's, the other plate tank's.

A drop Wowhead names no one place for (an empty sourcemore: it drops from ordinary creatures in
more than one place) takes its dungeons from data/gear/wowhead-places.json when that file is there
(tools/wowhead/places.js reads each item's "Dropped by" list): the dungeon alone where any of the
dungeon's ordinary creatures drops it, or "boss · dungeon" where only one of its bosses does, as a
zone drop or a boss drop is written. A piece of an item set (the game's ItemSet table,
data/gear/ItemSet.csv) takes every dungeon it drops in; any other piece only when nearly all of it drops in
dungeons, and then only the dungeons with a real share of its drops (MOSTLY_IN_DUNGEONS and
DUNGEON_SHARE below), so a world drop that a few dungeon creatures also drop stays a world drop. Its place in the lists is the dungeon where it drops most; the
others, where there are any, go in GearData's `more`, read only by the Dungeon guide's Trash card.
Outdoors, or nowhere read, it keeps no place.

A place in one of the guide's dungeons is named as the guide names the dungeon, by Wowhead's zone ID, and
in Blackrock Spire and Dire Maul, which Wowhead has as one zone each and the guide as a dungeon for each
wing, by the wing of the creature that drops the piece, by its ID (place_name and WING_NPC below). A boss
that fights first under another name (build_dungeons.py's FIRST_NAME) is named as the guide's card is. A drop
there whose wing isn't found (Wowhead's summary names only the zone, or a creature WING_NPC hasn't), and whose own
page's "Dropped by" list is in wowhead-places.json, follows the placeless drops' rule: under MOSTLY_IN_DUNGEONS it
is a world drop (no place), as most of Dire Maul's are, the zone's creatures dropping a few percent of them;
over it, the wing its creatures are in. Without a read, or with no wing among its creatures, it stays the whole
instance ("Dire Maul"), and the build lists it.

A shield's own block ("3 Block" on its tooltip) is left out of the game's item stats and its tables,
so it comes from Wowhead too: data/gear/wowhead-shields.json, read by tools/wowhead/shields.py for
every shield in the game's Item table, white ones as well. GearData's `block` keeps the ones with
block, and Gear.lua adds it to a shield's stats as Block Value.

What a bought piece asks of a player is on its tooltip and in neither Wowhead's lists nor, for many of
Forever's newer pieces, the game's ItemSparse: data/gear/wowhead-requires.json, read by
tools/wowhead/requires.py for every piece sold by a vendor or for PvP. GearData's `standing` keeps the
faction's ID and the standing a piece needs, by the game's numbers, and `rank` the PvP rank. An epic
piece of the honor vendors' (RANK_VENDORS) is bought as an upgrade of its blue one with the
Emboldened Seal of its slot (Blizzard's post on Forever's PvP), and only the seal's tooltip has a
rank: such a piece takes its seal's rank, and `seal` says which seal. A piece whose tooltip says it
was added in Season of Discovery, which Forever may not have, is left out of GearData altogether.

Wowhead's lists give no required level for some pieces (the newer IDs of the dungeon sets, like Battlegear of
Heroism's Breastplate, item level 60): read as 0, an item-level-60 piece was one for any level, and the Endgame
goal said it "can be had now" at 16. data/gear/wowhead-levels.json, read by tools/wowhead/levels.py from each
such piece's own Wowhead data, gives the level where it has one; a piece that comes out of a container (a
quest's box of set pieces) takes the container's, and so does one that the class box a quest gives names on its
tooltip ("Unstoppable Helm and Chestpiece Set": Crown and Breastplate of Heroism), matched by name within the
piece's own item set. A piece above LOW item level that still has none, and isn't
crafted (a craft's level is its skill's), is in GearData's `nolevel`: the plan reads it as "level not known",
never as any level. The same read says which of them Season of Discovery added, and they are left out too.

Blizzard's placeholders and test pieces are on Wowhead's lists as well ("DNT HEAD", "Test Dagger", "Monster -
Sword 1H - ..."): by their names (PLACEHOLDER), or with no source, no level and no look in a slot that shows
on the character, they are left out of GearData.

Wowhead names no vendor for some bought pieces (Battlegear of Heroism's: "This item can be purchased in Ironforge
(6) and Orgrimmar (2)"). data/gear/wowhead-sold.json keeps, by item ID, the zones its vendors stand in, by zone ID,
with how many and whose side they are; GearData's `sold` has them, most vendors first, and `soldzones` their
names (zones.json's, else the game's map of the area), for when the game gives none.

A piece a raid gives by another road is raid gear, and its line says so: a quest's reward whose quest is a
raid's (Wowhead files the quest under the raid: Naxxramas' and Ahn'Qiraj's token turn-ins, Zul'Gurub's Paragons of
Power and Zandalar Tribe quests, Nefarian's and Hakkar's), or whose quest asks for a quest item only a raid's boss
drops, or a raid trader's, is of kind Raid with its raid for its place ("Raid · Naxxramas"), not "Quest · Cryptstalker
Tunic". So everything that reads a raid's pieces as the raid's (the near-level plan, which never names one best and
leaves out a raid that isn't in the game; the Endgame goal's raids) reads these too, and the Dungeon guide's Trash
card, which reads drops (kind 1) whose place is the dungeon alone, doesn't take them for the raid's trash. So is a
craft of what only a raid drops (Icebane Bracers, of Naxxramas' Frozen Runes): its source still says the profession
that makes it, and the plan reads it as its raid's. RAID_ITEMS and RAID_NAMES below are the few no list ties to their raid.

A class's set piece can be listed with no class (Plagueheart's, 0) or with every class (Dreadnaught's, 1535) by
both Wowhead and the game's ItemSparse, where the set's ring has the one class: a set piece takes its set's lock
(set_locks below). A set none of whose pieces is locked (the dungeon sets, Shadowcraft) stays open to all.

A PvP piece's rank comes from its tooltip on Wowhead (wowhead-requires.json) and, where that has none (the rare sets
at the honor vendors: Lieutenant Commander's Chain Shoulders), from the game's ItemSparse (RequiredPVPRank), and for
a newer ID the table lacks, from the table's pieces of its name or of its rank's title (sparse_ranks below).

Every PvP piece is swept for its side, its vendor, its rank and its standing (pvp_pieces below: a piece for PvP on
Wowhead's lists, one a PvP vendor sells, one the game gives a PvP rank or a battleground faction's standing, and the
epic Premier pieces a seal makes). Wowhead's lists give many of Forever's newer PvP pieces no side, so the Alliance
was offered the Horde's: such a piece is the side of the PvP vendors that sell it (PVP_VENDORS, by NPC ID), else of
its item set's other pieces, else data/gear/pvp-sides.json's, by its set's or its own ID (pvp_sides). A set piece
Wowhead names no vendor for takes the one its set's others are sold by. An epic Premier piece, which Wowhead's lists
give no source, is the upgrade of its rare one with the Premier Emboldened Seal of its slot, and takes the seal's rank
(seal_upgrades). And a PvP piece no one sells, an older ID the game keeps for a piece now sold under a newer one
(Lieutenant Commander's Chain Pauldrons, 16427, where Wowhead has Captain Dirgehammer sell 23307), is left out
(unsold). So is the honor vendors' old stock, 23307 with it, which Forever's vendors no longer sell (stale_honor,
HONOR_VENDORS); the Premier pieces Wowhead names no seller for take the vendor seen selling them in the game
(SEEN_SELLERS).

A piece that needs a profession to be worn (Bloodvine Goggles and Lens: Engineering 300; Gnomish and Goblin
gadgets; the Lucky Fishing Hat: Fishing) has it in the game's ItemSparse (RequiredSkill, RequiredSkillRank), and
GearData's `skill` keeps it: the skill line and the skill. A line that is one of a profession's tiers (Forever's
Engineering tier, 2941) is written as its profession's own line (202), its parent in the game's SkillLine table
(data/spells/SkillLine.csv), which is the line the game's list of your professions gives. `skillnames` has each
line's name, the table's own. The plan offers such a piece only to a character with that profession.

A ring or trinket that can be worn only once is in `unique`: Wowhead's lists' "unique", and one of a limit category
of the game's (ItemSparse's LimitCategory; data/gear/ItemLimitCategory.csv, from wago.tools, names each and how many
of it can be had) that allows one. Wowhead's lists leave those out: Adaptive Combat Assistant is "Unique-Equipped:
Undermine Trinkets (1)" and was offered for both trinket places. `limit` keeps each such piece's category, as one of a
category rules out the others too (Weakness Analyzer beside Adaptive Combat Assistant).

What a piece does past its stats, for a piece the game lists no stats for (a trinket whose only line is "Use:"),
from the game's own tables (data/professions: ItemXItemEffect, ItemEffect's TriggerType, SpellEffect's aura): in
`onuse`, a piece whose every effect is a "Use:" one; in `proc`, one whose every effect is a "Chance on hit:" one or
an "Equip:" one that procs (its spell's aura triggers a spell or damage on a hit, auras 42 and 43). A piece with
both, with an "Equip:" effect that doesn't proc, or with no row in the tables, is in neither: what it does isn't
pinned down, and the plan says nothing of it.

A hotfix the game's tables or Wowhead's lists don't carry yet (data/hotfix_corrections.json, tools/hotfixes.py) is
put over their rows as they're read: ItemSparse, ItemLimitCategory, SpellReagents and wowhead-items.json.

Run: python -I tools/build_gear.py [--places <file>] [--out <file>]
"""

import csv
import ast
from collections import Counter
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import hotfixes  # noqa: E402

SRC = ROOT / "data" / "gear"
OUT = ROOT / "jsalUI" / "Gear" / "GearData.lua"
PLACES = SRC / "wowhead-places.json"
SHIELDS = SRC / "wowhead-shields.json"
REQUIRES = SRC / "wowhead-requires.json"
LEVELS = SRC / "wowhead-levels.json"
SOLD = SRC / "wowhead-sold.json"
# Item level at or below which a piece with no required level is one for any level (tools/wowhead/levels.py's LOW).
LOW = 25
# Blizzard's names for what isn't a real piece: "DNT" (do not translate), [TMP] and [PH], a creature's
# weapon ("Monster - Sword 1H - ..."), what's marked old, unused or for testing.
PLACEHOLDER = re.compile(r"\bDNT\b|\[(?:TMP|PH|DNT)\]|^Monster - |^zz|\bDEPRECATED\b|^Deprecated\b|^UNUSED\b"
                         r"|\b[Tt]est\b|\bTEST\b|\bPlaceholder\b|^QA\b|^OLD\b")
# Slots whose pieces have no look on the character (neck, finger, trinket, relic): no display ID says nothing there.
UNSEEN = {2, 11, 12, 28}
# The honor vendors, whose epic pieces are upgrades that take an Emboldened Seal, and each seal by the
# inventory types it upgrades (the seal's own words: "Used by high-ranking veterans to upgrade Wrist armor.").
RANK_VENDORS = {"Captain Dirgehammer", "Lady Palanseer"}
SEALS = {275240: (9,), 275244: (6,), 275243: (8,), 275239: (10,), 275242: (7,), 275229: (3,), 275238: (5, 20),
         275241: (1,)}
# The PvP vendors, by NPC ID, with their side (1 Alliance, 2 Horde): the honor vendors in Stormwind and Orgrimmar
# (Captain Dirgehammer and Lady Palanseer, armor; Captain O'Neal and Sergeant Thunderhorn, weapons; Officer Areyn,
# Sergeant Ba'sha and Brave Stonehide, the rest) and the battlegrounds' quartermasters (Samuel Hawke and Rutherford
# Twing, Arathi Basin; Illiyana Moonblaze and Kelm Hargunth, Warsong Gulch; Thanthaldis Snowgleam and Jekyll
# Flandring, Alterac Valley). A piece both of a battleground's quartermasters sell is both sides': Alterac Valley's
# exalted rewards (Don Julio's Band, The Unstoppable Force), which EG Link saw each sell and whose Wowhead Forever
# tooltip asks "Stormpike Guard - Exalted" and "Frostwolf Clan - Exalted" both (read 30 Nov 2026).
PVP_VENDORS = {12777: 1, 12782: 1, 12805: 1, 15127: 1, 14753: 1, 13217: 1,
               12792: 2, 14581: 2, 12799: 2, 12793: 2, 15126: 2, 14754: 2, 13219: 2}
# The battlegrounds' factions, by ID: the League of Arathor and the Defilers, the Stormpike Guard and the Frostwolf
# Clan, the Silverwing Sentinels and the Warsong Outriders.
BATTLEGROUND_FACTIONS = {509, 510, 730, 729, 890, 889}
BATTLEGROUND_SIDE = {509: 1, 730: 1, 890: 1, 510: 2, 729: 2, 889: 2}
PVP_SIDES = SRC / "pvp-sides.json"
EGLINK_VENDORS = ROOT / "data" / "vendors" / "eglink-vendors.json"
# ItemSparse's Flags_0 bit for a piece whose price is refundable (bought with honor): every Premier piece has it.
REFUNDABLE = 0x1000
# The honor vendors in Stormwind and Orgrimmar, by NPC ID: PVP_VENDORS less the battlegrounds' quartermasters, whose
# stock EG Link has. Forever sells only its Premier pieces there, but Wowhead's lists still give them the old honor
# stock (Knight-Lieutenant's, Marshal's, Field Marshal's, Warlord's ...), which no one sells: Captain Dirgehammer's
# window shows "Page 1 of 2", ten Premier pieces a page, where Wowhead lists 274 old pieces under him (stale_honor).
HONOR_VENDORS = {12777, 12782, 12805, 12792, 14581, 12799, 12793}
# Premier pieces Wowhead names no seller for, by item ID, and the vendor that sells them (NPC ID, named in
# VENDOR_NAMES), read off the vendors' windows in Stormwind on 25 Nov 2026, as a hunter: Captain Dirgehammer's page 1
# of 2 (the eight Premier Chainmail pieces), Captain O'Neal's page 1 of 3 (ten Premier Grand Marshal's weapons) and
# Master Sergeant Biggins' (the Premier Master Sergeant's Insignia). Only what those windows showed. Biggins' Premier
# Sergeant's Cape and Cloak are left out: Wowhead has two pieces of each name and nothing tells the Alliance's apart.
# Dirgehammer's two "Premier Emboldened ..." pieces aren't in Wowhead's lists at all.
SEEN_SELLERS = {272737: 12777, 272736: 12777, 272712: 12777, 272735: 12777, 272713: 12777, 272830: 12777,
                272715: 12777, 272734: 12777,
                272858: 12782, 272849: 12782, 272848: 12782, 272850: 12782, 272840: 12782, 272851: 12782,
                272846: 12782, 272859: 12782, 272856: 12782, 272839: 12782,
                274969: 12781}
VENDOR_NAMES = {12777: "Captain Dirgehammer", 12782: "Captain O'Neal", 12781: "Master Sergeant Biggins"}

STAMINA_SHARE = 0.1
MAIN_STATS = ("ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
              "ITEM_MOD_SPELL_HEALING_DONE_SHORT")

HEALERS = ("holy_paladin", "healing_priest", "restoration_shaman", "restoration_druid")
HUNTER_AGILITY_PER_CRIT = 53  # Agility for 1% crit, a hunter at 60

# Each class's talent trees, in the game's order, to the WoWSims spec that fits.
SPECS = {
    "WARRIOR": ["warrior", "warrior", "tank_warrior"],
    "PALADIN": ["holy_paladin", "tank_warrior", "retribution_paladin"],
    "HUNTER": ["hunter", "hunter", "hunter"],
    "ROGUE": ["rogue", "rogue", "rogue"],
    "PRIEST": ["healing_priest", "healing_priest", "shadow_priest"],
    "SHAMAN": ["elemental_shaman", "enhancement_shaman", "restoration_shaman"],
    "MAGE": ["mage", "mage", "mage"],
    "WARLOCK": ["warlock", "warlock", "warlock"],
    "DRUID": ["balance_druid", "feral_druid", "restoration_druid"],
}

# Where WoWSims Forever has a preset for a tree: its file in data/gear/wowsims-forever and the preset.
# None: WoWSims Classic's, from SPECS. Pre-raid sets where there's a choice, nearer leveling gear.
# A plate tank takes the Protection warrior's Balanced weights: WoWSims' own default for that tree, and
# the set that tree starts on (PREBIS below).
PLATE_TANK = ("warrior_protection", "PreBiSBalancedEpWeights")
# WoWSims Forever simulates no healer (every one is a "Gear Planner"), so there's nothing to work out;
# its healing priest's preset is the one healer set made for Forever, and the other healers take it.
HEALER = ("priest_healer", "HolySingleTargetEpWeights")
FOREVER = {
    "WARRIOR": [("warrior_dps", "PreBiSArmsEpWeights"), ("warrior_dps", "PreBiSFuryEpWeights"), PLATE_TANK],
    # Retribution: WoWSims' own Stat Weights tool on its Unsealed Wrath build, not that preset's weights,
    # whose haste and hit were far from what the tool measures (computed/paladin_retribution.json says how).
    "PALADIN": [HEALER, PLATE_TANK, ("computed", "paladin_retribution")],
    # WoWSims Forever ships hunter weights since 15 Nov 2026 (its Weave, Turret and Melee sets); its BM,
    # MM and SV builds all use the Turret gear, so all three trees take Turret.
    "HUNTER": [("hunter_dps", "TurretEpWeights"), ("hunter_dps", "TurretEpWeights"), ("hunter_dps", "TurretEpWeights")],
    "ROGUE": [("rogue_dps", "EP_PRESET_ASSASSINATION"), ("rogue_dps", "EP_PRESET_COMBAT_SINISTER"),
              ("rogue_dps", "EP_PRESET_SUBTLETY")],
    "PRIEST": [("priest_healer", "DiscSingleTargetEpWeights"), ("priest_healer", "HolySingleTargetEpWeights"),
               ("priest_dps", "ShadowEpWeights")],
    "SHAMAN": [("shaman_elemental", "DefaultEpWeights"), ("shaman_enhancement", "PreBiSEpWeights"), HEALER],
    "MAGE": [("computed", "mage_arcane"), ("computed", "mage_fire"), ("computed", "mage_frost")],
    "WARLOCK": [("computed", "warlock_affliction"), ("computed", "warlock_demonology"), ("computed", "warlock_destruction")],
    "DRUID": [("druid_balance", "DefaultEpWeights"), ("druid_feral_ep", "CatEp"), HEALER],
}
# One school's spell damage, like an "of Frozen Wrath" green's: the game names it
# ITEM_MOD_FROST_DAMAGE_DONE_SHORT (seen in game, 16 Nov 2026, /dump of C_Item.GetItemStats on one),
# and the other schools by the same pattern. WoWSims weighs each school on its own.
def school(name):
    return ["ITEM_MOD_" + name.upper() + "_DAMAGE_DONE_SHORT"]
SCHOOLS = ("Arcane", "Fire", "Frost", "Holy", "Nature", "Shadow")
# Trees WoWSims Forever ships no weights for, worked out with its own Stat Weights tool on its own
# preset talents and gear (data/gear/wowsims-forever/computed/*.json, each saying how). Rows are per 1%
# for crit and hit, as the tool shows them.
COMPUTED_KEYS = {
    "Strength": ["ITEM_MOD_STRENGTH_SHORT"],
    "Agility": ["ITEM_MOD_AGILITY_SHORT"],
    "Stamina": ["ITEM_MOD_STAMINA_SHORT"],
    "Intellect": ["ITEM_MOD_INTELLECT_SHORT"],
    "Spirit": ["ITEM_MOD_SPIRIT_SHORT"],
    "Attack Power": ["ITEM_MOD_ATTACK_POWER_SHORT"],
    "Ranged Attack Power": ["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"],
    "Spell Damage": ["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"],
    "Healing Power": ["ITEM_MOD_SPELL_HEALING_DONE_SHORT"],
    "1% Hit": ["ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT"],
    "1% Crit": ["ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT"],
    "MP5": ["ITEM_MOD_POWER_REGEN0_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT"],
    "Defense": ["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"],
    "1% Dodge": ["ITEM_MOD_DODGE_RATING_SHORT"],
    "1% Parry": ["ITEM_MOD_PARRY_RATING_SHORT"],
    "1% Block": ["ITEM_MOD_BLOCK_RATING_SHORT"],
    "Block Value": ["ITEM_MOD_BLOCK_VALUE_SHORT"],
    "Armor": ["RESISTANCE0_NAME"],
    "Bonus Armor": ["ITEM_MOD_EXTRA_ARMOR_SHORT"],
    # Every stat WoWSims weighs is kept, so each can be changed in the game's Weights editor, even
    # where few items have it (haste is on Forever's test items only, spell penetration on 23).
    "Spell Piercing": ["ITEM_MOD_SPELL_PENETRATION_SHORT"],
    "1% Haste": ["ITEM_MOD_HASTE_RATING_SHORT"],
    "1% Expertise": ["ITEM_MOD_EXPERTISE_RATING_SHORT"],
    "Armor Penetration": ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"],
    "Mana": ["ITEM_MOD_MANA_SHORT"],
    **{s + " Spell Damage": school(s) for s in SCHOOLS},
}
COMPUTED_DPS = {"Main Hand DPS": "mh", "Off Hand DPS": "oh", "Ranged DPS": "ranged"}

# Forever's ratings for 1% (its sim/core/base_stats_auto_gen.go); defense is 1 rating a point.
RATING_PER_PERCENT = {"StatHitRating": 10, "StatCritRating": 14, "StatDodgeRating": 12, "StatParryRating": 15,
                      "StatBlockRating": 5, "StatDefenseRating": 1, "StatHasteRating": 10, "StatExpertiseRating": 10}
FOREVER_KEYS = {
    "StatStrength": ["ITEM_MOD_STRENGTH_SHORT"],
    "StatAgility": ["ITEM_MOD_AGILITY_SHORT"],
    "StatStamina": ["ITEM_MOD_STAMINA_SHORT"],
    "StatIntellect": ["ITEM_MOD_INTELLECT_SHORT"],
    "StatSpirit": ["ITEM_MOD_SPIRIT_SHORT"],
    "StatAttackPower": ["ITEM_MOD_ATTACK_POWER_SHORT"],
    "StatRangedAttackPower": ["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"],
    "StatFeralAttackPower": ["ITEM_MOD_FERAL_ATTACK_POWER_SHORT"],
    "StatHitRating": ["ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT"],
    "StatCritRating": ["ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT"],
    "StatSpellDamage": ["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"],
    "StatHealingPower": ["ITEM_MOD_SPELL_HEALING_DONE_SHORT"],
    "StatMP5": ["ITEM_MOD_POWER_REGEN0_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT"],
    "StatArmor": ["RESISTANCE0_NAME"],
    "StatBonusArmor": ["ITEM_MOD_EXTRA_ARMOR_SHORT"],
    "StatDefenseRating": ["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"],
    "StatDodgeRating": ["ITEM_MOD_DODGE_RATING_SHORT"],
    "StatParryRating": ["ITEM_MOD_PARRY_RATING_SHORT"],
    "StatBlockRating": ["ITEM_MOD_BLOCK_RATING_SHORT"],
    "StatBlockValue": ["ITEM_MOD_BLOCK_VALUE_SHORT"],
    "StatHasteRating": ["ITEM_MOD_HASTE_RATING_SHORT"],
    "StatExpertiseRating": ["ITEM_MOD_EXPERTISE_RATING_SHORT"],
    "StatArmorPenetration": ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"],
    "StatSpellPiercing": ["ITEM_MOD_SPELL_PENETRATION_SHORT"],
    "StatMP": ["ITEM_MOD_MANA_SHORT"],
    "StatHealth": ["ITEM_MOD_HEALTH_SHORT"],
    **{"Stat" + s + "Damage": school(s) for s in SCHOOLS},
}

# WoWSims' stat names to the game's own item stat keys.
STAT_KEYS = {
    "StatStrength": ["ITEM_MOD_STRENGTH_SHORT"],
    "StatAgility": ["ITEM_MOD_AGILITY_SHORT"],
    "StatStamina": ["ITEM_MOD_STAMINA_SHORT"],
    "StatIntellect": ["ITEM_MOD_INTELLECT_SHORT"],
    "StatSpirit": ["ITEM_MOD_SPIRIT_SHORT"],
    "StatAttackPower": ["ITEM_MOD_ATTACK_POWER_SHORT"],
    "StatRangedAttackPower": ["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"],
    "StatFeralAttackPower": ["ITEM_MOD_FERAL_ATTACK_POWER_SHORT"],
    "StatMeleeHit": ["ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT"],
    "StatMeleeCrit": ["ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT"],
    "StatSpellHit": ["ITEM_MOD_HIT_SPELL_RATING_SHORT"],
    "StatSpellCrit": ["ITEM_MOD_CRIT_SPELL_RATING_SHORT"],
    "StatSpellPower": ["ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"],
    "StatHealingPower": ["ITEM_MOD_SPELL_HEALING_DONE_SHORT"],
    "StatMP5": ["ITEM_MOD_POWER_REGEN0_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT"],
    "StatArmor": ["RESISTANCE0_NAME"],
    "StatBonusArmor": ["ITEM_MOD_EXTRA_ARMOR_SHORT"],
    "StatDefense": ["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"],
    "StatDodge": ["ITEM_MOD_DODGE_RATING_SHORT"],
    "StatParry": ["ITEM_MOD_PARRY_RATING_SHORT"],
    "StatBlock": ["ITEM_MOD_BLOCK_RATING_SHORT"],
    "StatBlockValue": ["ITEM_MOD_BLOCK_VALUE_SHORT"],
    **{"Stat" + s + "Power": school(s) for s in SCHOOLS},
}
# Weapon damage per second, by where the weapon goes.
DPS_KEYS = {"PseudoStatMainHandDps": "mh", "PseudoStatOffHandDps": "oh", "PseudoStatRangedDps": "ranged"}

SOURCE = {1: "Crafted", 2: "Drop", 3: "PvP", 4: "Quest", 5: "Vendor"}
# What only a raid gives, for the gear goal's stages: a piece got by another road (a quest, a
# vendor, a craft) that needs a raid first waits for the raids. Raids' zones, by Wowhead's zone
# ID (a quest's or a vendor's); what a craft takes that only drops in a raid; and the rest by
# hand, as nothing in the lists says it (Onyxia's and Nefarian's heads, the Ahn'Qiraj signets,
# the Zandalar Tribe's trader).
# Zul'Gurub, Molten Core, Blackwing Lair, Onyxia's Lair, Ahn'Qiraj, Ruins of Ahn'Qiraj, Naxxramas.
RAID_ZONES = {1977, 2717, 2677, 2159, 3428, 3429, 3456}
MOLTEN_CORE, ZUL_GURUB, BLACKWING_LAIR, ONYXIAS_LAIR, AHN_QIRAJ = 2717, 1977, 2677, 2159, 3428
RUINS_OF_AHN_QIRAJ, NAXXRAMAS = 3429, 3456
# What only a raid drops, by item, with the raid: a craft that takes one is that raid's.
RAID_REAGENTS = {
    **dict.fromkeys((17010, 17011, 17012, 17203), MOLTEN_CORE),   # Fiery Core, Lava Core, Core Leather, Sulfuron Ingot
    # Primal Bat and Tiger Leather, Bloodvine, Souldarite, Massive Mojo, and Zul'Gurub's coins.
    **dict.fromkeys((19767, 19768, 19726, 19774, 19943,
                     19698, 19699, 19700, 19701, 19702, 19703, 19704, 19705, 19706), ZUL_GURUB),
    **dict.fromkeys((18562, 17771), BLACKWING_LAIR),             # Elementium Ore and Bar
    15410: ONYXIAS_LAIR,                                         # Scale of Onyxia
    **dict.fromkeys((22202, 22203), RUINS_OF_AHN_QIRAJ),         # Obsidian Shards, in both of Ahn'Qiraj's raids
    **dict.fromkeys((22682, 22373, 22374, 22375, 22376), NAXXRAMAS),   # Frozen Rune, Wartorn Scraps
}
# Quest items only a raid's boss drops, for a quest outside any raid: quest-items.json reads only the items of
# dungeons' and raids' own quests, so a quest given elsewhere that asks for them is missed. The Perfect Poison
# (Cenarion Hold, Silithus) asks for Venoxis's Venom Sac (Zul'Gurub) and Kurinnaxx's Venom Sac (Ruins of
# Ahn'Qiraj): its six rewards wait for both raids.
RAID_QUEST_ITEMS = {22216: ZUL_GURUB, 22217: RUINS_OF_AHN_QIRAJ}
# By hand, each with its raid, as no list ties them to it: the rewards for Onyxia's head and for Nefarian's
# (Wowhead's list has them as quest rewards with no quest); the Brood of Nozdormu's rings, whose quests and vendor
# are in Tanaris but whose standing comes only from Ahn'Qiraj; and the Zandalar Tribe's trader, on Yojamba Isle,
# whose standing comes from Zul'Gurub.
# The raids in the order they opened.
RAID_ORDER = [MOLTEN_CORE, ONYXIAS_LAIR, BLACKWING_LAIR, ZUL_GURUB, RUINS_OF_AHN_QIRAJ, AHN_QIRAJ, NAXXRAMAS]
RAID_ITEMS = {18404: ONYXIAS_LAIR, 18403: ONYXIAS_LAIR, 18406: ONYXIAS_LAIR,
              19383: BLACKWING_LAIR, 19384: BLACKWING_LAIR, 19366: BLACKWING_LAIR}
RAID_NAMES = {"Signet Ring of the Bronze Dragonflight": AHN_QIRAJ}
RAID_VENDORS = {"Rin'wosho the Trader": ZUL_GURUB}


# WoWSims Forever's pre-raid sets, from its batch sims (data/gear/wowsims-forever/sets, its COMMIT beside them;
# MIT, as its weights are): by class, each build's set and its cheap one where there is one, the talent trees it
# goes with (the Gear plan's sets menu offers a tree only its own), and the build each talent tree starts on (None:
# WoWSims has no pre-raid set for it, and the goal is the weights' own). A hunter's builds are ways to play, not
# trees, so each goes with all three; a warrior's two Protection builds go with Protection.
# Feral's is WoWSims' Cat set, which replaced its Feral pre-raid set (gone upstream since 26 Nov 2026). A warlock's
# are one per build, as WoWSims keeps them since its one pre-raid set went (9ca0a36, 4 Dec 2026).
PREBIS = {
    "HUNTER": ([("weave", "Weave", "hunter_dps_prebis_weave", (1, 2, 3)),
                ("turret", "Turret", "hunter_dps_prebis_turret", (1, 2, 3)),
                ("melee", "Melee", "hunter_dps_prebis_melee", (1, 2, 3))], ["turret", "turret", "weave"]),
    "MAGE": ([("arcane", "Arcane", "mage_dps_preraid", (1,)), ("fire", "Fire", "mage_dps_preraidFire", (2,)),
              ("frost", "Frost", "mage_dps_preraidFrost", (3,))], ["arcane", "fire", "frost"]),
    "WARLOCK": ([("aff_wrack", "Aff (Wrack)", "warlock_dps_aff_wrack", (1,)),
                 ("sm_ruin", "SM/Ruin", "warlock_dps_sm_ruin", (1,)),
                 ("demo_fire_brand", "Demo (Fire Brand)", "warlock_dps_demo_fire_brand", (2,)),
                 ("demo_shadow_brand", "Demo (Shadow Brand)", "warlock_dps_demo_shadow_brand", (2,)),
                 ("destro", "Destro", "warlock_dps_destro", (3,))], ["aff_wrack", "demo_fire_brand", "destro"]),
    "WARRIOR": ([("arms", "Arms", "warrior_dps_prebis_arms", (1,)), ("fury", "Fury", "warrior_dps_prebis_fury", (2,)),
                 ("offensive", "Prot offensive", "warrior_protection_prebis_offensive", (3,)),
                 ("balanced", "Prot balanced", "warrior_protection_prebis_balanced", (3,))], ["arms", "fury", "balanced"]),
    "DRUID": ([("balance", "Balance", "druid_balance_defaults", (1,)), ("feral", "Feral", "druid_feralcat_cat", (2,))],
              ["balance", "feral", None]),
    "PRIEST": ([("healer", "Healer", "priest_healer_preraid", (1, 2))], ["healer", "healer", None]),
}
SET_SLOTS = ["head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
             "finger1", "finger2", "trinket1", "trinket2", "main_hand", "off_hand", "ranged"]


def slug(name):
    return re.sub(r"[^a-z0-9]+", "_", name.lower().replace("'", "")).strip("_")


def read_set(name, items):
    """A set's 17 item IDs in WoWSims' slot order (0 for an empty place), from its .gear.json or .gear.siml, or the
    `gear:` block of a spec's defaults.siml. A .siml names its items as WoWSims' own name table does (siml_items.json,
    its sim/siml/names.json): a name, with "_ilvlN" where two share one. A name the table lacks is matched on the
    item lists' names, of several the newest ID."""
    folder = SRC / "wowsims-forever" / "sets"
    path = folder / (name + ".gear.json")
    if path.exists():
        ids = [int(it.get("id", 0)) for it in json.loads(path.read_text(encoding="utf-8"))["items"]]
        return (ids + [0] * 17)[:17]
    path = folder / (name + ".gear.siml")
    if not path.exists():
        # A spec's defaults.siml keeps its set in its `gear:` block, among the rest of its settings.
        path = folder / (name + ".siml")
    if not path.exists():
        return None
    lines = path.read_text(encoding="utf-8").splitlines()
    if "gear:" in lines:
        start = lines.index("gear:") + 1
        end = next((i for i in range(start, len(lines)) if lines[i] and not lines[i][0].isspace()), len(lines))
        lines = lines[start:end]
    names = json.loads((folder / "siml_items.json").read_text(encoding="utf-8"))["items"]
    by = {}
    for x in items:
        by.setdefault(slug(x[1]), []).append(x)
    ids = [0] * 17
    for line in lines:
        parts = line.split()
        if len(parts) < 2 or parts[0] not in SET_SLOTS:
            continue
        if parts[1] in names:
            ids[SET_SLOTS.index(parts[0])] = names[parts[1]]
            continue
        key, level = parts[1], None
        m = re.match(r"(.*)_ilvl(\d+)$", key)
        if m:
            key, level = m.group(1), int(m.group(2))
        found = [x for x in by.get(key, []) if level is None or x[4] == level]
        if not found:
            raise SystemExit("no item for %s in %s" % (parts[1], name))
        ids[SET_SLOTS.index(parts[0])] = max(found, key=lambda x: (x[4], x[0]))[0]
    return ids


def prebis_lines(items):
    out = []
    for class_file, (builds, default) in PREBIS.items():
        # Each tree's own build goes with it: a list that left one out would offer a tree a set it can't pick.
        for tree, start in enumerate(default, 1):
            if start and not any(key == start and tree in trees for key, _, _, trees in builds):
                raise SystemExit("%s: tree %d starts on %s, which isn't listed for it" % (class_file, tree, start))
        parts = ["        default = { %s }," % ", ".join(lua_string(d) if d else "false" for d in default)]
        for key, label, name, trees in builds:
            full, cheap = read_set(name, items), read_set(name + "_cheap", items)
            parts.append("        { key = %s, name = %s, specs = { %s }, full = %s%s }," % (
                lua_string(key), lua_string(label), ", ".join(map(str, trees)), lua_string(",".join(map(str, full))),
                (", cheap = " + lua_string(",".join(map(str, cheap)))) if cheap else ""))
        out.append("    %s = {\n%s\n    }," % (class_file, "\n".join(parts)))
    return out


SPARSE = ROOT / "data" / "professions" / "ItemSparse.csv"
_sparse = None
_sparse_rows = None


def sparse_rows():
    """The game's ItemSparse rows, read once, with the hotfixes its build doesn't carry put over them
    (data/hotfix_corrections.json, tools/hotfixes.py); none when the table isn't there."""
    global _sparse_rows
    if _sparse_rows is None:
        _sparse_rows = []
        if SPARSE.exists():
            with open(SPARSE, newline="", encoding="utf-8") as f:
                _sparse_rows = hotfixes.fix(list(csv.DictReader(f)), "data/professions/ItemSparse.csv")
    return _sparse_rows


def sparse():
    """The game's ItemSparse, by item ID: (name, inventory type, classes, PvP rank, faction ID, Flags_0, item
    level), each as the table has it, hotfixes put over it."""
    global _sparse
    if _sparse is None:
        _sparse = {}
        for r in sparse_rows():
            _sparse[int(r["ID"])] = (r["Display_lang"], int(r["InventoryType"]), int(r["AllowableClass"]),
                                     int(r["RequiredPVPRank"]), int(r["MinFactionID"]), int(r["Flags_0"]),
                                     int(r["ItemLevel"]))
    return _sparse


# ItemEffect's TriggerType: 0 "Use:", 5 "Use:" with no delay, 1 "Equip:", 2 "Chance on hit:". SpellEffect's auras
# for a proc: 42 a spell triggered on a hit, 43 damage dealt on one.
USE_TRIGGERS, EQUIP_TRIGGER, HIT_TRIGGER = {0, 5}, 1, 2
PROC_AURAS = {42, 43}


def effect_kinds():
    """By item ID, "use" for a piece whose every effect is a "Use:" one, "proc" for one whose every effect is a
    "Chance on hit:" one or an "Equip:" one that procs; pieces with any other effect, or none in the tables, are
    left out. From the game's ItemXItemEffect, ItemEffect and SpellEffect in data/professions."""
    prof = ROOT / "data" / "professions"
    paths = [prof / "ItemEffect.csv", prof / "ItemXItemEffect.csv", prof / "SpellEffect.csv"]
    if not all(p.exists() for p in paths):
        return {}
    effects = {}
    with open(paths[0], newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            effects[int(r["ID"])] = (int(r["TriggerType"]), int(r["SpellID"]))
    auras = {}
    with open(paths[2], newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            auras.setdefault(int(r["SpellID"]), set()).add(int(r["EffectAura"]))
    by_item = {}
    with open(paths[1], newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            effect = effects.get(int(r["ItemEffectID"]))
            by_item.setdefault(int(r["ItemID"]), []).append(effect)
    kinds = {}
    for item, its in by_item.items():
        seen = set()
        for effect in its:
            if effect is None:
                seen.add("other")
            elif effect[0] in USE_TRIGGERS:
                seen.add("use")
            elif effect[0] == HIT_TRIGGER or (effect[0] == EQUIP_TRIGGER and auras.get(effect[1], set()) & PROC_AURAS):
                seen.add("proc")
            else:
                seen.add("other")
        if len(seen) == 1 and seen != {"other"}:
            kinds[item] = seen.pop()
    return kinds


LIMITS = ROOT / "data" / "gear" / "ItemLimitCategory.csv"


def limit_groups():
    """By item ID, the limit category of a piece of which the game allows only one (ItemSparse's LimitCategory, whose
    Quantity in ItemLimitCategory is 1), both with the hotfixes their build doesn't carry put over them."""
    if not (LIMITS.exists() and SPARSE.exists()):
        return {}
    with open(LIMITS, newline="", encoding="utf-8") as f:
        categories = hotfixes.fix(list(csv.DictReader(f)), "data/gear/ItemLimitCategory.csv")
    one = {int(r["ID"]) for r in categories if r["Quantity"] == "1"}
    out = {}
    for r in sparse_rows():
        category = int(r["LimitCategory"] or 0)
        if category in one:
            out[int(r["ID"])] = category
    return out


SKILL_LINES = ROOT / "data" / "spells" / "SkillLine.csv"


def required_skills():
    """By item ID, the profession a piece needs to be worn and the skill it asks, from the game's ItemSparse
    (RequiredSkill, RequiredSkillRank): (skill line, skill); and each line's name, from the game's SkillLine. A
    profession's tier (Forever's Engineering tier 2941) is its profession's own line (202, its ParentSkillLineID)."""
    parent, names = {}, {}
    if SKILL_LINES.exists():
        with open(SKILL_LINES, newline="", encoding="utf-8") as f:
            for r in csv.DictReader(f):
                line = int(r["ID"])
                names[line] = r["DisplayName_lang"]
                if int(r["ParentSkillLineID"] or 0):
                    parent[line] = int(r["ParentSkillLineID"])
    out = {}
    for r in sparse_rows():
        line = int(r["RequiredSkill"] or 0)
        if line:
            out[int(r["ID"])] = (parent.get(line, line), int(r["RequiredSkillRank"] or 0))
    return out, {line: names[line] for line in {v[0] for v in out.values()} if line in names}


# Every class of the game's as a mask of reqclass bits (warrior, paladin, hunter, rogue, priest, shaman, mage,
# warlock, druid: 2 to the power of the class's number less one). A mask with all of them locks no class.
EVERY_CLASS = 1 + 2 + 4 + 8 + 16 + 64 + 128 + 256 + 1024


def locked(mask):
    """Whether a reqclass mask keeps some class out."""
    return bool(mask) and mask & EVERY_CLASS != EVERY_CLASS


def set_locks(items):
    """By item ID, the classes a set piece takes from its item set (data/gear/ItemSet.csv), where Wowhead's lists
    and the game's ItemSparse both lock it to no class but other pieces of the set are locked, all to the same
    classes: Plagueheart's pieces are 0 on both but its ring is the warlock's. A set with no locked piece, or
    pieces locked to different classes, is left as it is."""
    path = SRC / "ItemSet.csv"
    if not path.exists():
        return {}
    listed = {x[0]: x[9] for x in items}
    table = sparse()
    def lock(i):
        for mask in (listed.get(i, 0), table.get(i, ("", 0, 0, 0, 0, 0, 0))[2]):
            if locked(mask):
                return mask
        return 0
    out = {}
    with open(path, newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            ids = [int(v) for k, v in r.items() if k.startswith("ItemID_") and v and int(v)]
            masks = {lock(i) for i in ids} - {0}
            if len(masks) != 1:
                continue
            mask = masks.pop()
            for i in ids:
                if i in listed and not lock(i):
                    out[i] = mask
    return out


# The game's RequiredPVPRank counts the four dishonoured ranks below Private too: the table's Private piece is 5 and
# every Grand Marshal's piece 18, where a tooltip says "Rank 1" and "Rank 14".
SPARSE_RANK_BELOW = 4


def sparse_ranks(items, known, pvp):
    """By item ID, the PvP rank of each piece sold by a vendor or for PvP, and of each other PvP piece (`pvp`,
    pvp_pieces), that `known` (its tooltip's) lacks, from the game's ItemSparse: its own row's, else, for a newer ID the table doesn't have, the rank of the table's
    pieces of the same name and slot, where they all agree (227068 is 23307's Lieutenant Commander's Chain
    Shoulders), else of the table's pieces whose name begins with the same rank's title, where they all agree
    (every "Knight-Captain's" piece there is rank 8, so Forever's new Knight-Captain's Chain Armor is too)."""
    table = sparse()
    by_name, by_title = {}, {}
    for i, (name, inv, _c, r, *_rest) in table.items():
        if r > SPARSE_RANK_BELOW:
            by_name.setdefault((name, inv), set()).add(r - SPARSE_RANK_BELOW)
            if "'s " in name:
                by_title.setdefault(name.split("'s ")[0], set()).add(r - SPARSE_RANK_BELOW)
    out = {}
    for x in items:
        if x[0] in known or not ({3, 5} & set(x[10] or []) or x[0] in pvp):
            continue
        row = table.get(x[0])
        if row:
            if row[3] > SPARSE_RANK_BELOW:
                out[x[0]] = row[3] - SPARSE_RANK_BELOW
            continue
        ranks = by_name.get((x[1], x[5])) or (by_title.get(x[1].split("'s ")[0]) if "'s " in x[1] else None) or set()
        if len(ranks) == 1:
            out[x[0]] = next(iter(ranks))
    return out


def eglink_sellers():
    """By item ID, the NPC IDs of the vendors EG Link saw selling it in Forever (data/vendors/eglink-vendors.json: what
    players saw for sale, each vendor's stock whole); {} without the file."""
    out = {}
    if EGLINK_VENDORS.exists():
        for npc, v in json.loads(EGLINK_VENDORS.read_text(encoding="utf-8"))["vendors"].items():
            for i in v.get("sells") or {}:
                out.setdefault(int(i), set()).add(int(npc))
    return out


def vendor_ids(item):
    """The NPC IDs of the vendors Wowhead's lists name for an item."""
    return {m[2] for m in item[11] or [] if m and m[1] == 1 and m[2]}


def read_requires():
    """What wowhead-requires.json read of each piece's tooltip, by item ID; {} without the file."""
    if not REQUIRES.exists():
        return {}
    return {int(i): v for i, v in json.loads(REQUIRES.read_text(encoding="utf-8"))["items"].items()}


def seal_upgrades(items):
    """By item ID, the Premier Emboldened Seal of each epic Premier piece, which Wowhead's lists give no source: the
    seal's tooltip says it upgrades its slot's armor, and these are the pieces of the seal's own item level (65; the
    honor vendors' other epics are 74 and up) in a slot a seal upgrades, bought with honor (a refundable price in the
    game's ItemSparse, as every Premier piece has) and with no source there."""
    table = sparse()
    of = {t: s for s, types in SEALS.items() for t in types}
    out = {}
    for x in items:
        row, seal = table.get(x[0]), of.get(x[5])
        if (not x[10] and x[2] == 4 and seal and row and row[5] & REFUNDABLE and seal in table
                and x[4] == table[seal][6]):
            out[x[0]] = seal
    return out


def pvp_pieces(items, sellers, tooltips, upgrades):
    """The IDs of every PvP piece: one Wowhead's lists have for PvP; one a PvP vendor sells (PVP_VENDORS, on Wowhead's
    lists or EG Link's, `sellers`); one the game's ItemSparse gives a PvP rank or a battleground faction's standing,
    or whose tooltip (`tooltips`, read_requires) asks a rank or such a standing; a seal's upgrade (`upgrades`); and one
    pvp-sides.json names, by its set or itself."""
    table = sparse()
    set_of, _pieces = item_sets()
    named = {}
    if PVP_SIDES.exists():
        named = json.loads(PVP_SIDES.read_text(encoding="utf-8"))
    out = set(upgrades)
    for x in items:
        row, tip = table.get(x[0]), tooltips.get(x[0], {})
        if (3 in (x[10] or []) or (vendor_ids(x) | sellers.get(x[0], set())) & PVP_VENDORS.keys()
                or (row and (row[3] > SPARSE_RANK_BELOW or row[4] in BATTLEGROUND_FACTIONS))
                or tip.get("r") or tip.get("f") in BATTLEGROUND_FACTIONS
                or str(x[0]) in named.get("items", {}) or str(set_of.get(x[0])) in named.get("sets", {})):
            out.add(x[0])
    return out


def unsold(items, pvp, sellers):
    """The IDs of the PvP pieces no one sells: no source on Wowhead's lists, no vendor of EG Link's (`sellers`), and a
    PvP rank or a battleground faction's standing in the game's ItemSparse. They are the older IDs the game keeps for
    pieces it now sells under newer ones: the first rare honor sets (Lieutenant Commander's Chain Pauldrons, 16427,
    item level 63, where Wowhead has Captain Dirgehammer sell 23307, Lieutenant Commander's Chain Shoulders, 71, the
    piece the game's item set holds, itself old stock no one sells now: stale_honor), the epic sets' first belts and bracers, the first Sergeant Major's Capes; and the
    battleground sets of a class the side had none of (Highlander's Mail, Defiler's Lamellar: Rutherford Twing, whose
    whole stock EG Link has, sells every other Defiler's piece Wowhead lists, and not those)."""
    table = sparse()
    out = set()
    for x in items:
        row = table.get(x[0])
        if (x[0] in pvp and not x[10] and not sellers.get(x[0]) and row
                and (row[3] > SPARSE_RANK_BELOW or row[4] in BATTLEGROUND_FACTIONS)):
            out.add(x[0])
    return out


def stale_honor(items, upgrades, sellers):
    """The IDs of the old honor stock no one sells (HONOR_VENDORS): pieces every vendor Wowhead names for is an honor
    vendor, that no vendor of EG Link's (`sellers`) sells, that aren't a seal's upgrade (`upgrades`), and whose price
    the game's ItemSparse doesn't make refundable (REFUNDABLE), as it does every Premier piece's and Brave
    Stonehide's Greater Insignia of the Horde's. With them, a bought piece Wowhead names no vendor for whose item
    set's sold pieces are all such stock (the first Sergeant Major's and First Sergeant's gauntlets and boots, item
    level 51), which set_vendors would give their vendor; one whose set has a piece still sold keeps it (Premier
    Chain Headguard, which ItemSparse hasn't, of Lady Palanseer's Premier Chain set)."""
    table = sparse()
    out = set()

    def unflagged(x):
        row = table.get(x[0])
        return x[0] not in upgrades and not sellers.get(x[0]) and not (row and row[5] & REFUNDABLE)

    for x in items:
        at = vendor_ids(x)
        if at and at <= HONOR_VENDORS and unflagged(x):
            out.add(x[0])
    set_of, set_pieces = item_sets()
    by_id = {x[0]: x for x in items}
    for x in items:
        if vendor_ids(x) or x[0] not in set_of or not {3, 5} & set(x[10] or []) or not unflagged(x):
            continue
        sold = [i for i in set_pieces[set_of[x[0]]] if i in by_id and vendor_ids(by_id[i])]
        if sold and all(i in out for i in sold):
            out.add(x[0])
    return out


def item_sets():
    """Each piece's item set in the game's ItemSet (data/gear/ItemSet.csv), by item ID, and each set's pieces."""
    of, pieces = {}, {}
    path = SRC / "ItemSet.csv"
    if path.exists():
        with open(path, newline="", encoding="utf-8") as f:
            for r in csv.DictReader(f):
                for k, v in r.items():
                    if k.startswith("ItemID_") and v and int(v):
                        of[int(v)] = int(r["ID"])
                        pieces.setdefault(int(r["ID"]), []).append(int(v))
    return of, pieces


def pvp_sides(items, pvp, sellers=None, tooltips=None, clash=None):
    """By item ID, the side (1 Alliance, 2 Horde) of each PvP piece (`pvp`) Wowhead's lists give none: the one side of
    the PvP vendors that sell it there, where those are all it has (a piece Lady Palanseer sells is the Horde's); else
    the one side of the PvP vendors EG Link saw sell it (`sellers`), unless the battleground faction its tooltip asks
    (`tooltips`) belongs to the other side: then it stays for both sides and (id, standing's side, seller's side) is
    added to `clash`; else
    the one side its item set's other pieces have, by Wowhead or by their vendors (a Premier set whose boots she sells);
    else pvp-sides.json's, by its set's ID or its own (read by hand, see the file). A piece with none of those stays
    for both sides."""
    set_of, set_pieces = item_sets()
    known = {x[0]: x[8] for x in items if x[8]}
    out = {}
    for x in items:
        if x[0] not in pvp or x[8]:
            continue
        vendors = vendor_ids(x)
        sides = {PVP_VENDORS.get(v) for v in vendors}
        if vendors and len(sides) == 1 and None not in sides:
            out[x[0]] = known[x[0]] = sides.pop()
    for x in items:
        if x[0] not in pvp or x[8] or x[0] in out:
            continue
        sides = {PVP_VENDORS.get(v) for v in (sellers or {}).get(x[0], ())} - {None}
        if len(sides) != 1:
            continue
        side = next(iter(sides))
        stand = BATTLEGROUND_SIDE.get((tooltips or {}).get(x[0], {}).get("f"))
        if stand and stand != side:
            if clash is not None:
                clash.append((x[0], stand, side))
        else:
            out[x[0]] = known[x[0]] = side
    for x in items:
        if x[0] not in pvp or x[8] or x[0] in out or x[0] not in set_of:
            continue
        sides = {known[i] for i in set_pieces[set_of[x[0]]] if i in known}
        if len(sides) == 1:
            out[x[0]] = sides.pop()
    if PVP_SIDES.exists():
        read = json.loads(PVP_SIDES.read_text(encoding="utf-8"))
        by_set = {int(k): v for k, v in read["sets"].items()}
        by_item = {int(k): v for k, v in read["items"].items()}
        for x in items:
            if x[0] in pvp and not x[8] and x[0] not in out:
                side = by_set.get(set_of.get(x[0])) or by_item.get(x[0])
                if side:
                    out[x[0]] = side
    return out


def set_vendors(items, pvp, placed):
    """By item ID, the place of each PvP piece bought or for PvP that Wowhead names no vendor for, from its item set's
    other pieces: the one vendor's place (`placed`, by item ID) they have, where they agree. Lady Palanseer sells a
    Premier set's boots, and the set's other pieces are its."""
    set_of, set_pieces = item_sets()
    out = {}
    for x in items:
        if x[0] not in pvp or x[0] not in set_of or vendor_ids(x) or not {3, 5} & set(x[10] or []):
            continue
        here = {placed[i] for i in set_pieces[set_of[x[0]]] if placed.get(i)}
        if len(here) == 1:
            out[x[0]] = here.pop()
    return out


def craft_reagents():
    """By a craft's spell ID: the items it takes."""
    out = {}
    with open(ROOT / "data" / "professions" / "SpellReagents.csv", newline="", encoding="utf-8") as f:
        for row in hotfixes.fix(list(csv.DictReader(f)), "data/professions/SpellReagents.csv"):
            out[int(row["SpellID"])] = {int(row["Reagent_%d" % i]) for i in range(8) if row["Reagent_%d" % i] != "0"}
    return out


def quest_needs():
    """What each quest asks for, by quest ID: the items of its objectives, from pfQuest's quests and EG Link's
    (data/quests)."""
    out = {}
    path = ROOT / "data" / "quests" / "pfquest.json"
    if path.exists():
        for q, entry in json.loads(path.read_text(encoding="utf-8"))["quests"].items():
            out.setdefault(int(q), set()).update(int(i) for i in entry.get("items") or {})
    path = ROOT / "data" / "quests" / "eglink.json"
    if path.exists():
        for q, entry in json.loads(path.read_text(encoding="utf-8"))["quests"].items():
            out.setdefault(int(q), set()).update(entry.get("items") or [])
            out[int(q)].update(o[1] for o in entry.get("obj") or [] if o[0] == "i")
    return out


def raid_quest_items():
    """The quest items only a raid's boss drops, by item ID, with the raid's Wowhead zone ID: Wowhead's
    "Dropped by" of each quest item a dungeon's or raid's quest asks for (data/dungeons/quest-items.json), such as
    Hakkar's heart and Nefarian's head; and the ones a quest outside any raid asks for (RAID_QUEST_ITEMS)."""
    path = ROOT / "data" / "dungeons" / "quest-items.json"
    out = {}
    if path.exists():
        read = json.loads(path.read_text(encoding="utf-8"))["items"]
        out = {int(i): v[1] for i, v in read.items() if v and v[1] in RAID_ZONES}
    out.update(RAID_QUEST_ITEMS)
    return out


def raid_of(item, needs, raid_drops, reagents):
    """The raid (its Wowhead zone ID) a piece got by another road than a boss's drop comes from, else None: by
    hand (RAID_ITEMS, RAID_NAMES); a quest Wowhead files under a raid, or one that asks for a quest item only a raid's
    boss drops (`needs`, quest_needs; `raid_drops`, raid_quest_items); a craft of what only a raid drops
    (`reagents`, craft_reagents; RAID_REAGENTS: Icebane Bracers take Naxxramas' Frozen Runes); a vendor in a raid,
    or a raid's trader (RAID_VENDORS)."""
    item_id, name = item[0], item[1]
    if item_id in RAID_ITEMS:
        return RAID_ITEMS[item_id]
    if name in RAID_NAMES:
        return RAID_NAMES[name]
    sources = item[10] or []
    kind = SOURCE.get(sources[0], "") if sources else ""
    for more in item[11] or []:
        if not more:
            continue
        mname, mtype, mid, zone, cat = more
        if kind == "Quest" or mtype == 5:
            for z in (cat, zone):
                if z in RAID_ZONES:
                    return z
            # Of several raids' quest items, the last of them to open, as for a craft's reagents.
            found = [raid_drops[need] for need in needs.get(mid, ()) if need in raid_drops] if mtype == 5 and mid else []
            if found:
                return max(found, key=RAID_ORDER.index)
        if mtype == 6:
            # Of several raids' reagents, the last of them to open (Naxxramas' last).
            found = [RAID_REAGENTS[r] for r in reagents.get(mid, ()) if r in RAID_REAGENTS]
            if found:
                return max(found, key=RAID_ORDER.index)
        if kind == "Vendor":
            if zone in RAID_ZONES:
                return zone
            if mname in RAID_VENDORS:
                return RAID_VENDORS[mname]
    return None


def raid_only(item, reagents, needs=None, raid_drops=None):
    """Whether a piece got by another road than a boss's drop needs a raid first (raid_of)."""
    return raid_of(item, needs or {}, raid_drops or {}, reagents) is not None


def lua_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def bracketed(text, start):
    """The text from start to the bracket that closes the first one after it."""
    depth = 0
    for i in range(text.index("(", start), len(text)):
        if text[i] == "(":
            depth += 1
        elif text[i] == ")":
            depth -= 1
            if depth == 0:
                return text[start:i]
    raise ValueError("unclosed")


def stamina(out):
    top = max((out.get(k, 0) for k in MAIN_STATS), default=0)
    out["ITEM_MOD_STAMINA_SHORT"] = max(out.get("ITEM_MOD_STAMINA_SHORT", 0), round(STAMINA_SHARE * top, 3))


# A druid's Feral Attack Power ("+140 Attack Power in Cat, Bear, and Dire Bear forms only") is Attack Power in
# those forms: WoWSims Forever turns one into the other 1:1 (its sim/druid/forms.go) and, since 87ce9ed, weighs
# Attack Power alone. A druid's weights with no Feral Attack Power of their own give it Attack Power's.
def feral_attack_power(out):
    if "ITEM_MOD_FERAL_ATTACK_POWER_SHORT" not in out and out.get("ITEM_MOD_ATTACK_POWER_SHORT"):
        out["ITEM_MOD_FERAL_ATTACK_POWER_SHORT"] = out["ITEM_MOD_ATTACK_POWER_SHORT"]


def forever_weights(file, preset):
    text = (SRC / "wowsims-forever" / f"{file}.ts").read_text(encoding="utf-8")
    found = re.search(r"const " + preset + r"\s*=", text)
    block = bracketed(text, found.end())
    out, dps = {}, {}
    for name, value in re.findall(r"\[(?:Pseudo)?Stat\.(\w+)\]\s*:\s*(-?[\d.]+)", block):
        v = round(float(value) * RATING_PER_PERCENT.get(name, 1), 3)
        if name in FOREVER_KEYS:
            for key in FOREVER_KEYS[name]:
                out[key] = v
        elif name in DPS_KEYS:
            dps[DPS_KEYS[name]] = round(float(value), 3)
    # An item's "+Attack Power" is ranged attack power too: a hunter's counts as that (a set that
    # weighs only ranged attack power, like the hunter's Turret, gave it nothing).
    if out.get("ITEM_MOD_RANGED_ATTACK_POWER_SHORT", 0) > out.get("ITEM_MOD_ATTACK_POWER_SHORT", 0):
        out["ITEM_MOD_ATTACK_POWER_SHORT"] = out["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"]
    # An item of spell damage and healing is both.
    both = out.get("ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", 0) + out.get("ITEM_MOD_SPELL_HEALING_DONE_SHORT", 0)
    if both:
        out["ITEM_MOD_SPELL_POWER_SHORT"] = round(both, 3)
    stamina(out)
    return out, dps


def computed_weights(name):
    data = json.loads((SRC / "wowsims-forever" / "computed" / f"{name}.json").read_text(encoding="utf-8"))
    out, dps = {}, {}
    for stat, value in data["ep"].items():
        if stat in COMPUTED_KEYS and value > 0:
            for key in COMPUTED_KEYS[stat]:
                out[key] = round(value, 3)
        elif stat in COMPUTED_DPS and value > 0:
            dps[COMPUTED_DPS[stat]] = round(value, 3)
    # An item's "+Attack Power" is ranged attack power too: a hunter's counts as that.
    if out.get("ITEM_MOD_RANGED_ATTACK_POWER_SHORT", 0) > out.get("ITEM_MOD_ATTACK_POWER_SHORT", 0):
        out["ITEM_MOD_ATTACK_POWER_SHORT"] = out["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"]
    both = out.get("ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", 0) + out.get("ITEM_MOD_SPELL_HEALING_DONE_SHORT", 0)
    if both:
        out["ITEM_MOD_SPELL_POWER_SHORT"] = round(both, 3)
    stamina(out)
    return out, dps


def weights(spec):
    text = (SRC / "wowsims" / f"{spec}.sim.ts").read_text(encoding="utf-8")
    block = bracketed(text, text.index("epWeights"))
    out, dps = {}, {}
    for name, value in re.findall(r"\[(?:Pseudo)?Stat\.(\w+)\]\s*:\s*(-?[\d.]+)", block):
        v = float(value)
        if name in STAT_KEYS:
            for key in STAT_KEYS[name]:
                out[key] = v
        elif name in DPS_KEYS:
            dps[DPS_KEYS[name]] = v
    unified(out)
    checked(spec, out)
    stamina(out)
    return out, dps


def unified(out):
    """Forever's items give one crit and one hit, spell or melee alike (the Illusionary Rod's 1% spell
    crit is ITEM_MOD_CRIT_RATING_SHORT = 14), where Classic's sims weigh melee and spell apart. Each
    takes the larger of the two, so a mage's crit counts."""
    for stat in ("CRIT", "HIT"):
        keys = [f"ITEM_MOD_{stat}_RATING_SHORT", f"ITEM_MOD_{stat}_MELEE_RATING_SHORT", f"ITEM_MOD_{stat}_SPELL_RATING_SHORT"]
        best = max(out.get(k, 0) for k in keys)
        if best:
            for k in keys:
                out[k] = best


def checked(spec, out):
    """Puts right what WoWSims' weights get wrong by the game's own stat rules (see the top)."""
    if spec == "hunter":
        agility = 2 * out["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"] + out["ITEM_MOD_CRIT_RATING_SHORT"] / HUNTER_AGILITY_PER_CRIT
        out["ITEM_MOD_AGILITY_SHORT"] = max(out["ITEM_MOD_AGILITY_SHORT"], round(agility, 2))
    if spec in HEALERS:
        out.setdefault("ITEM_MOD_SPELL_HEALING_DONE_SHORT", out["ITEM_MOD_SPELL_POWER_SHORT"])


# The guide's dungeons that share a Wowhead zone (its LFG IDs, as build_dungeons.py's DUNGEONS).
LOWER_SPIRE, UPPER_SPIRE, MAUL_EAST, MAUL_WEST, MAUL_NORTH = 31, 43, 33, 35, 37
# Which wing a creature that isn't a boss is in, by NPC ID: Wowhead puts every one in the one zone, and no list the
# guide has says. A boss needs no line here: its wing is the one whose boss lists have its pieces (wings() below).
# A piece of a creature in a zone of wings that is in neither keeps the zone's own name, and the build says so.
WING_NPC = {
    LOWER_SPIRE: {
        # Its rares, and what is summoned there.
        9596, 9718, 10376,         # Bannok Grimaxe (the Firebrand Legion's champion), Ghok Bashguud (the Bloodaxe's), Crystal Fang
        9217, 9218, 9219,          # Spirestone Lord Magus, Spirestone Battle Lord, Spirestone Butcher
        10263,                     # Burning Felguard, brought by the Bloodaxe Summoners
        16080,                     # Mor Grayhoof, summoned in War Master Voone's room
        # Its clans and creatures: the Scarshield, Smolderthorn, Spirestone, Firebrand and Bloodaxe, and the spiders.
        9045, 9097, 9098, 9257, 9258, 9416,          # Scarshield Acolyte, Legionnaire, Spellbinder, Warlock, Raider, Worg
        9239, 9240, 9241, 9265, 9266, 9267, 9268, 9269,  # Smolderthorn Mystic, Shadow Priest, Headhunter, Shadow Hunter,
                                                         # Witch Doctor, Axe Thrower, Berserker, Seer
        9197, 9198, 9199, 9200, 9201, 9216,          # Spirestone Battle Mage, Mystic, Enforcer, Reaver, Ogre Magus, Warlord
        9259, 9260, 9261, 9262, 9263, 9264,          # Firebrand Grunt, Legionnaire, Darkweaver, Invoker, Dreadweaver, Pyromancer
        9583, 9692, 9693, 9696, 9716, 9717,          # Bloodaxe Veteran, Raider, Evoker, Worg, Warmonger, Summoner
        9701, 10177, 10374, 10375,                   # Spire Scorpid, Spire Scarab, Spire Spider, Spire Spiderling
    },
    UPPER_SPIRE: {
        10339,                     # Gyth, Rend's dragon in Rend's fight
        10264, 10899, 10509,       # Solakar Flamewreath (the Rookery's), Goraluk Anvilcrack, Jed Runewatcher
        # The Blackhand Legion, the Rage Talon and chromatic dragonkin, the Rookery.
        9817, 9818, 9819, 10316, 10317, 10318, 10319, 10742, 10762,  # Blackhand Dreadweaver, Summoner, Veteran, Incarcerator,
                                                                     # Elite, Assassin, Iron Guard, Dragon Handler, Thug
        9096, 10083, 10366, 10371, 10372,            # Rage Talon Dragonspawn, Flamescale, Dragon Guard, Captain, Fire Tongue
        10442, 10447, 10814,                         # Chromatic Whelp, Chromatic Dragonspawn, Chromatic Elite Guard
        10258, 10683,                                # Rookery Guardian, Rookery Hatcher
    },
    # Dire Maul's below are by how the instance is laid out: Wowhead (Forever's and Classic's) and EG Link give a
    # creature no wing.
    MAUL_EAST: {
        16097, 13196,              # Isalien, summoned at Alzzin's; Phase Lasher
        14349,                     # Pimgib, who keeps Lethtendris company (Warcraft Wiki's Pimgib page)
        # Warpwood Quarter: its treants, and the Wildspawn satyrs.
        11462, 11464, 13021, 11461, 11465,          # Warpwood Treant, Tangler, Crusher, Guardian, Stomper
        11451, 11452, 11454, 11455, 11456, 11457, 11453,  # Wildspawn Satyr, Rogue, Betrayer, Felsworn, Shadowstalker,
                                                          # Hellcaller, Trickster
    },
    MAUL_WEST: {
        11480, 11459,              # Arcane Aberration, by the pylons; Ironbark Protector
        11483, 11484, 14399,       # Mana Remnant, Residual Monstrosity, Arcane Torrent, by the pylons too
        11473, 11472, 11475, 11471,  # Eldreth Spectre, Spirit, Phantasm, Apparition, in the Court of the Highborne
    },
    MAUL_NORTH: {11448},           # Gordok Warlock
}
# The same for what is looted from an object, by its object ID.
WING_OBJECT = {
    UPPER_SPIRE: {175245},         # Father Flame, in the Rookery
    MAUL_NORTH: {179564},          # Gordok Tribute, the chest the ogres leave King Gordok's heir
}
_wings = None


def wings():
    """What place_name needs, read once: by Wowhead zone, the guide's dungeons there ({LFG ID: name}); by item ID, the
    guide's dungeons whose boss lists or Trash list have it (jsalUI/Dungeons/DungeonLoot.lua, built by build_dungeons.py,
    by encounter ID); by NPC and object ID, its wing in a zone of wings; and by Wowhead zone and the name a boss fights
    under first, the name the guide's card has."""
    global _wings
    if _wings is not None:
        return _wings
    from build_dungeons import DUNGEONS, FIRST_NAME, NPC_NAME, WOWHEAD_ZONE, dungeon_rows  # noqa: E402
    from luadata import seq, table_after  # noqa: E402
    by_zone = {}
    for lfg, z in WOWHEAD_ZONE.items():
        by_zone.setdefault(z, {})[lfg] = DUNGEONS[lfg][1]
    rows = dungeon_rows()
    wing_of = {e: row[3] for row in rows for _, e, _ in row[7]}
    lists = {}
    loot = ROOT / "jsalUI" / "Dungeons" / "DungeonLoot.lua"
    if loot.exists():
        text = loot.read_text(encoding="utf-8")
        for encounter, drops in table_after(text, "ns.DungeonLoot =").items():
            for drop in seq(drops):
                lists.setdefault(drop[1], set()).add(wing_of.get(encounter))
        for lfg, ids in table_after(text, "ns.DungeonTrash =").items():
            for i in seq(ids):
                lists.setdefault(i, set()).add(lfg)
    npc = {n: lfg for lfg, ids in WING_NPC.items() for n in ids}
    obj = {n: lfg for lfg, ids in WING_OBJECT.items() for n in ids}
    # A boss's wing: the one whose lists have the pieces Wowhead says it drops (a piece on two wings' lists says nothing).
    found = {}
    for item in json.loads((SRC / "wowhead-items.json").read_text(encoding="utf-8"))["items"]:
        for s in item[11] or []:
            here = by_zone.get(s[3]) if s and len(s) > 3 else None
            if s and s[1] == 1 and s[2] and here and len(here) > 1:
                mine = [lfg for lfg in lists.get(item[0], ()) if lfg in here]
                if len(mine) == 1:
                    found.setdefault(s[2], set()).add(mine[0])
    for n, lfgs in sorted(found.items()):
        if len(lfgs) > 1 or (n in npc and npc[n] not in lfgs):
            raise SystemExit(f"NPC {n}'s pieces are on the boss lists of {sorted(lfgs | {npc.get(n)} - {None})}: "
                             "which wing is it in? (WING_NPC in tools/build_gear.py)")
        npc[n] = lfgs.pop()
    renamed = {}
    for row in rows:
        for _, e, name in row[7]:
            if e in FIRST_NAME:
                renamed[(WOWHEAD_ZONE[row[3]], FIRST_NAME[e])] = NPC_NAME.get(e, name)
    names = {lfg: d[1] for lfg, d in DUNGEONS.items()}
    _wings = {"zones": by_zone, "names": names, "lists": lists, "npc": npc, "object": obj, "renamed": renamed}
    return _wings


def place_name(zone, zones, npc=None, obj=None, item=None):
    """A Wowhead zone's name as a place: one of the guide's dungeons by the guide's name, and in a zone of wings, the
    wing of the creature (`npc`) or object (`obj`) that drops it, else the wing whose lists have the `item`; anything
    else by zones.json ("" for none). A creature Wowhead gives no zone for (a boss its dungeon's page doesn't list:
    tools/wowhead/bosses.py's NPC_ID) is in the one dungeon whose lists have the item, if there is one. A piece in a
    zone of wings whose wing isn't found is the whole instance: zones.json's name for it, else the name its wings
    share before ": " in the guide ("Dire Maul: East" and the rest are "Dire Maul"). And whether it needed a wing it
    didn't find."""
    w = wings()
    if not zone and npc and item is not None:
        mine = {x for x in w["lists"].get(item, ()) if x in w["names"]}
        if len(mine) == 1:
            return w["names"][mine.pop()], False
    here = w["zones"].get(zone)
    if here and len(here) == 1:
        return next(iter(here.values())), False
    if here:
        lfg = w["npc"].get(npc) if npc else w["object"].get(obj) if obj else None
        if lfg is None and item is not None:
            mine = [x for x in w["lists"].get(item, ()) if x in here]
            lfg = mine[0] if len(mine) == 1 else None
        if lfg is not None:
            return here[lfg], False
        shared = {name.split(": ")[0] for name in here.values() if ": " in name}
        whole = shared.pop() if len(shared) == 1 and all(": " in name for name in here.values()) else ""
        return zones.get(str(zone)) or whole, True
    return (zones.get(str(zone), "") if zone else ""), False


def boss_name(zone, name):
    """A creature's name as the guide's card has it: a boss that fights first under another name, by its card's."""
    return wings()["renamed"].get((zone, name), name)


def where(item, zones, lost=None):
    """An item's source kind and place. A drop in a zone of wings whose wing isn't known goes in `lost`."""
    sources = item[10] or []
    more = (item[11] or [[]])[0] if item[11] else None
    kind = SOURCE.get(sources[0], "") if sources else ""
    place = ""
    if more:
        name, mtype, mid, zone, _c = more
        zone_name, missing = place_name(zone, zones, mid if mtype == 1 else None, mid if mtype == 2 else None, item[0])
        if missing and kind == "Drop" and lost is not None:
            lost.append((item[0], name or "no one named", zone_name))
        if mtype == 1:
            name = boss_name(zone, name)
        if kind == "Crafted":
            place = ""
        elif mtype == 5:
            place = name
        else:
            place = " · ".join(b for b in (name, zone_name) if b)
    return kind, place


# A piece that isn't a set's takes dungeon places only when dungeon creatures drop at least this share of
# it. The full read of 22 Nov 2026 set it: a true dungeon drop comes from a handful of creatures, all of
# them in dungeons (99% and up), while a world drop comes from 50 to 150 creatures of which most of the
# highest are in dungeons anyway (30% to 87%), and at half, 24 world drops stood on Trash cards.
MOSTLY_IN_DUNGEONS = 0.9
# And then only in a dungeon whose creatures drop at least this share of all of it, so one stray dungeon
# creature among a world drop's many doesn't put it on that dungeon's Trash card. Tune after the full read
# (place_items.py --why shows every read item's shares).
DUNGEON_SHARE = 0.15


def set_pieces():
    """The item IDs that belong to an item set, from the game's ItemSet table (data/gear/ItemSet.csv)."""
    path = SRC / "ItemSet.csv"
    out = set()
    if not path.exists():
        return out
    with open(path, newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            for k, v in r.items():
                if k.startswith("ItemID_") and v and int(v):
                    out.add(int(v))
    return out


def dungeon_bosses():
    """Each dungeon's bosses by Wowhead's zone ID: the names its loot was read under
    (data/dungeons/wowhead.json) and the NPC names tools/wowhead/bosses.py's ALIAS gives them."""
    tree = ast.parse((ROOT / "tools" / "wowhead" / "bosses.py").read_text(encoding="utf-8"))
    alias = next(ast.literal_eval(n.value) for n in tree.body
                 if isinstance(n, ast.Assign) and getattr(n.targets[0], "id", "") == "ALIAS")
    zones = json.loads((ROOT / "data" / "dungeons" / "wowhead.json").read_text(encoding="utf-8"))["zones"]
    out = {}
    for z, zone in zones.items():
        names = set()
        for boss in zone.get("loot", {}):
            names.add(boss)
            names.update(alias.get(boss, []))
        out[int(z)] = names
    return out


def is_boss(name, bosses):
    """A boss by name, or by a name of five letters or more that begins the other (as the guide
    finds one: Dungeons.lua's IsBoss)."""
    for n in bosses:
        if n == name or (len(n) >= 5 and len(name) >= 5 and (name.startswith(n) or n.startswith(name))):
            return True
    return False


def dungeon_places(read, zones, inside, bosses, levels=None):
    """An item's places from what places.js read of it: one for each of the guide's dungeons where
    a creature drops it, the dungeon's name where any ordinary creature does, "boss · dungeon"
    where only bosses do (the one that drops it most often); [] when no creature in a dungeon was
    read. The dungeon where it drops most comes first: by the best count / outof of a creature there
    that Wowhead gives both numbers for, and on a tie, or where the numbers are missing, the
    lowest-level dungeon (`levels`, by zone ID), then the name, so the order is the same each build."""
    levels = levels or {}
    best = {}
    for npc in (read or {}).get("npcs") or []:
        count, outof = npc.get("count") or 0, npc.get("outof") or 0
        rate = count / outof if count > 0 and outof > 0 else 0
        for z in npc.get("zones") or []:
            name = place_name(z, zones, npc.get("npc"))[0] if z in inside else ""
            if not name:
                continue
            boss = is_boss(npc["name"], bosses.get(z, ()))
            here = best.setdefault(name, {"trash": None, "boss": None, "zone": z})
            key = "boss" if boss else "trash"
            if here[key] is None or rate > here[key][0]:
                here[key] = (rate, boss_name(z, npc["name"]))
    places = []
    for name, here in best.items():
        level = levels.get(here["zone"], 999)
        if here["trash"]:
            places.append((here["trash"][0], level, name))
        else:
            places.append((here["boss"][0], level, here["boss"][1] + " · " + name))
    places.sort(key=lambda p: (-p[0], p[1], p[2]))
    return [p for _rate, _level, p in places]


def shares(read, zones, inside):
    """How much of an item each dungeon's creatures drop, as shares of all its droppers: by Wowhead's
    drop counts where the page gives any (a creature without one counts 0), else by how many creatures.
    ({dungeon's place name: share}, the dungeons' share together, "count" or "creatures")."""
    npcs = (read or {}).get("npcs") or []
    by_count = any((n.get("count") or 0) > 0 for n in npcs)
    total, at = 0, {}
    for n in npcs:
        weight = max(n.get("count") or 0, 0) if by_count else 1
        total += weight
        names = (place_name(z, zones, n.get("npc"))[0] for z in n.get("zones") or [] if z in inside)
        name = next((x for x in names if x), None)
        if name is not None:
            at[name] = at.get(name, 0) + weight
    if not total:
        return {}, 0, "creatures"
    each = {z: w / total for z, w in at.items()}
    return each, sum(each.values()), "count" if by_count else "creatures"


def placed(read, zones, inside, bosses, levels, set_piece):
    """An item's dungeon places by the rule (see the top), and why: a set piece takes every dungeon it
    drops in; any other piece, when its dungeons' share passes MOSTLY_IN_DUNGEONS, the dungeons with at
    least DUNGEON_SHARE; otherwise none. (places, why)."""
    every = dungeon_places(read, zones, inside, bosses, levels)
    each, inside_share, by = shares(read, zones, inside)
    why = {"set": set_piece, "share": inside_share, "by": by, "dungeons": dict(each)}
    if not every:
        why["rule"] = "no dungeon creature"
        return [], why
    if set_piece:
        why["rule"] = "set piece"
        return every, why
    if inside_share < MOSTLY_IN_DUNGEONS:
        why["rule"] = "mostly elsewhere"
        return [], why
    keep = {name for name, s in each.items() if s >= DUNGEON_SHARE}
    places = [p for p in every if p.split(" · ")[-1] in keep]
    why["rule"] = "mostly in dungeons" if places else "no dungeon with a real share"
    return places, why


def place_context(zones):
    """What placed() needs besides an item's read: the guide's dungeons by Wowhead zone, their bosses,
    their levels, and the set pieces."""
    from build_dungeons import WOWHEAD_ZONE, dungeon_rows  # noqa: E402
    inside = set(WOWHEAD_ZONE.values())
    levels = {}
    for row in dungeon_rows():
        z = WOWHEAD_ZONE[row[3]]
        levels[z] = min(levels.get(z, row[1]), row[1])
    return inside, dungeon_bosses(), levels, set_pieces()


def read_places(path, zones):
    """Each read drop's dungeon places by item ID, from wowhead-places.json, and the IDs whose droppers were read
    at all (one of those with no places is a world drop); {} and an empty set without it."""
    if not path.exists():
        return {}, set()
    inside, bosses, levels, sets = place_context(zones)
    read = json.loads(path.read_text(encoding="utf-8"))["items"]
    out, seen = {}, set()
    for item_id, entry in read.items():
        if entry.get("npcs"):
            seen.add(int(item_id))
        places, _why = placed(entry, zones, inside, bosses, levels, int(item_id) in sets)
        if places:
            out[int(item_id)] = places
    return out, seen


def only_quest(item):
    """The quest ID when an item's one source is a single known quest, else None."""
    sources, more = item[10] or [], item[11] or []
    if sources == [4] and len(more) == 1 and more[0][1] == 5 and more[0][2]:
        return int(more[0][2])
    return None


# The Barrens' two reputation quartermasters, whose pieces Wowhead lists for both sides: the
# Theramore Expeditionary Force's sells to the Alliance, the Darkspear Raiders' to the Horde.
QUARTERMASTERS = {"Bryanna Embreeze": 1, "Creeg Bothunk": 2}


def quartermaster_side(item):
    """The side whose Barrens quartermaster alone sells `item`, else 0."""
    return sold_by(item, QUARTERMASTERS)


# Warsong Gulch's two quartermasters, each selling to one side only (Wowhead gives their pieces a side
# already): the Silverwing Sentinels' to the Alliance, the Warsong Outriders' to the Horde. Their pieces
# are paired as the Barrens' are, so a WoWSims set's piece from one is the other side's from the other.
GULCH_QUARTERMASTERS = {"Illiyana Moonblaze": 1, "Kelm Hargunth": 2}


def sold_by(item, quartermasters):
    """The side whose quartermaster in `quartermasters` alone sells `item`, else 0."""
    sides = {quartermasters.get(s[0], 0) for s in item[11]} if item[11] else {0}
    return sides.pop() if len(sides) == 1 else 0


def twins(items, sides=None, class_of=None):
    """Each Horde quartermaster piece and its Alliance twin, "horde:alliance", for the Barrens' pair
    and Warsong Gulch's: the one piece of the other quartermaster of the pair with the same slot,
    kind, quality, levels and classes (by name, past the side's word, where several are alike), and
    only where each is the other's one match: a piece with two or more alike and no name to tell them
    apart, or whose other side's piece isn't in the lists, has no twin.
    And the honor vendors' Premier pieces, each side's (`sides`, pvp_sides) the other's mirror: the one
    Premier piece of the other side with the same slot, kind, quality, levels and class (`class_of`, the
    item set's), each the other's one match (Premier Chain Shoulders, the Horde's, and Premier Chainmail
    Pauldrons, the Alliance's: the same stats, read on Wowhead Forever 30 Nov 2026)."""
    key = lambda x: (x[5], x[6], x[7], x[2], x[4], x[3], str(x[9]))
    words = ("Darkspear ", "Theramore ", "Raider ", "Outrider's ", "Sentinel's ")
    def bare(n):
        for w in words:
            n = n.replace(w, "")
        return n
    def match(x, pool):
        same = [y for y in pool if key(y) == key(x)]
        if len(same) > 1:
            same = [y for y in same if bare(y[1]) == bare(x[1])]
        return same[0] if len(same) == 1 else None
    out = []
    for quartermasters in (QUARTERMASTERS, GULCH_QUARTERMASTERS):
        by = {1: [], 2: []}
        for x in items:
            side = sold_by(x, quartermasters)
            if side:
                by[side].append(x)
        for h in by[2]:
            a = match(h, by[1])
            if a is not None and match(a, by[2]) is h:
                out.append(f"{h[0]}:{a[0]}")
    if sides:
        def premier_key(x):
            return (x[5], x[6], x[7], x[2], x[4], x[3], str((class_of or {}).get(x[0], x[9])))
        by = {1: [], 2: []}
        for x in items:
            side = x[8] or sides.get(x[0], 0)
            if x[1].startswith("Premier ") and side in by:
                by[side].append(x)
        for h in by[2]:
            same = [a for a in by[1] if premier_key(a) == premier_key(h)]
            if len(same) == 1 and [y for y in by[2] if premier_key(y) == premier_key(h)] == [h]:
                out.append(f"{h[0]}:{same[0][0]}")
    return ";".join(sorted(out))


def requirements(items, pvp, upgrades):
    """What wowhead-requires.json says the pieces ask: ({item ID: rank}, {item ID: seal ID},
    {item ID: (faction ID, standing)}, the IDs of Season of Discovery pieces). All empty without the file. A seal's
    upgrade (`upgrades`, seal_upgrades) takes its seal and the seal's rank; a PvP piece (`pvp`) whose tooltip gives
    no rank, the game's (sparse_ranks)."""
    if not REQUIRES.exists():
        return {}, {}, {}, set()
    read = read_requires()
    nameless = sorted(i for i, v in read.items() if "fn" in v)
    if nameless:
        raise SystemExit("no faction ID for " + "; ".join(f"{i} ({read[i]['fn']})" for i in nameless)
                         + ": read them again (tools/wowhead/requires.py)")
    rank = {i: v["r"] for i, v in read.items() if "r" in v and i not in SEALS}
    standing = {i: (v["f"], v["s"]) for i, v in read.items() if "f" in v}
    seasonal = {i for i, v in read.items() if v.get("sod")}
    seal_of = {t: s for s, types in SEALS.items() for t in types if read.get(s, {}).get("r")}
    seal = {}
    for x in items:
        vendors = {m[0] for m in x[11] or [] if m and m[1] == 1}
        if x[2] == 4 and vendors & RANK_VENDORS and x[5] in seal_of and x[0] not in rank:
            seal[x[0]] = seal_of[x[5]]
            rank[x[0]] = read[seal_of[x[5]]]["r"]
    for item_id, s in upgrades.items():
        if read.get(s, {}).get("r") and item_id not in rank:
            seal[item_id] = s
            rank[item_id] = read[s]["r"]
    rank.update(sparse_ranks(items, rank, pvp))
    return rank, seal, standing, seasonal


def read_levels():
    """What wowhead-levels.json read of each piece Wowhead's lists give no level for, by item ID; {} without it."""
    if not LEVELS.exists():
        return {}
    return {int(i): v for i, v in json.loads(LEVELS.read_text(encoding="utf-8"))["items"].items()}


def near(a, b):
    """Whether two names are the same but for at most one letter left out, added or changed (a box's tooltip
    names "Crown of Heroisml" and "Handguard of Heroism")."""
    if a == b:
        return True
    if abs(len(a) - len(b)) > 1:
        return False
    if len(a) > len(b):
        a, b = b, a
    i = 0
    while i < len(a) and a[i] == b[i]:
        i += 1
    return a[i + 1:] == b[i + 1:] if len(a) == len(b) else a[i:] == b[i + 1:]


def named_boxes(items, levels):
    """The level each set piece takes from the class boxes whose tooltips name it (wowhead-levels.json's `has`),
    by item ID: the lowest of them. A box's names are matched only to the pieces of one item set (each piece's
    `set`, from its own tooltip): the set where the most of them match, and none where two sets match as many, as
    the old set and the new share names ("Breastplate of Heroism" is 21997 and 226862). A name matches a piece's
    in any case, or a letter off, and only where no other piece of the set matches it as well."""
    by_set = {}
    for x in items:
        s = levels.get(x[0], {}).get("set")
        if s:
            by_set.setdefault(s, []).append((x[0], x[1].casefold()))
    out = {}
    for _box, read in sorted(levels.items()):
        if not read.get("has") or not read.get("l"):
            continue
        found = {}
        for s, pieces in by_set.items():
            ids = []
            for name in read["has"]:
                name = name.casefold()
                same = [i for i, n in pieces if n == name] or [i for i, n in pieces if near(n, name)]
                if len(same) == 1:
                    ids.append(same[0])
            if ids:
                found[s] = ids
        most = max((len(v) for v in found.values()), default=0)
        best = [s for s, v in found.items() if len(v) == most]
        if len(best) != 1:
            continue
        for i in found[best[0]]:
            out[i] = min(out.get(i, read["l"]), read["l"])
    return out


def level_of(item, levels, named=None):
    """An item's required level, and whether it is known: Wowhead's list's; else its own page's; else, for a piece
    that comes out of a container, the lowest the containers need; else the level of the class boxes that name it
    (`named`, from named_boxes). One with none is known only at or below LOW item level (a piece for any level)."""
    if item[3]:
        return item[3], True
    own = levels.get(item[0], {}).get("l")
    if own:
        return own, True
    boxes = [levels.get(m[2], {}).get("l") for m in item[11] or [] if m and m[1] == 3 and m[2]]
    boxes = [b for b in boxes if b]
    if boxes:
        return min(boxes), True
    if named and item[0] in named:
        return named[item[0]], True
    return 0, item[4] <= LOW


def read_sold(zones):
    """Where each bought piece Wowhead names no vendor for is sold, from wowhead-sold.json: by item ID, a list of
    (zone ID, side), most vendors first (then by zone ID); and every such zone's name, by zone ID: zones.json's,
    else the game's map of the area (data/maps). ({}, {}) without the file."""
    if not SOLD.exists():
        return {}, {}
    read = json.loads(SOLD.read_text(encoding="utf-8"))["items"]
    maps = {}
    path = ROOT / "data" / "maps"
    if (path / "UiMap.csv").exists() and (path / "UiMapAssignment.csv").exists():
        with open(path / "UiMap.csv", newline="", encoding="utf-8") as f:
            names = {r["ID"]: r["Name_lang"] for r in csv.DictReader(f)}
        with open(path / "UiMapAssignment.csv", newline="", encoding="utf-8") as f:
            for r in csv.DictReader(f):
                if r["AreaID"] != "0" and r["UiMapID"] in names:
                    maps.setdefault(int(r["AreaID"]), names[r["UiMapID"]])
    out, named = {}, {}
    for item_id, entry in read.items():
        here = sorted(((int(z), v["n"], v.get("side", 0)) for z, v in (entry.get("zones") or {}).items()),
                      key=lambda z: (-z[1], z[0]))
        if here:
            out[int(item_id)] = [(z, side) for z, _n, side in here]
            for z, _n, _side in here:
                name = zones.get(str(z)) or maps.get(z)
                if name:
                    named[z] = name
    return out, named


def placeholder(item, levels):
    """Whether a piece on Wowhead's lists is one of Blizzard's placeholders or test pieces, not a real one: by its
    name, or with no source, no level and no look in a slot that shows on the character."""
    if PLACEHOLDER.search(item[1]):
        return True
    read = levels.get(item[0])
    return (read is not None and not item[3] and not item[10] and "l" not in read and read.get("look") == 0
            and item[5] not in UNSEEN)


def percents(pct):
    """An item's crit and hit given as a percent by an "Equip:" line, which the game's item stats
    leave out, in GearData's short form: "c" a weapon's crit (melee or ranged, the larger), "sc" a
    spell's, "h" and "sh" the same for hit. A percent for both counts for each. "" for none."""
    if not pct:
        return ""
    def larger(*keys):
        return max((pct.get(k, 0) for k in keys), default=0)
    parts = {
        "c": larger("mlecritstrkpct", "rgdcritstrkpct", "critstrkpct"),
        "sc": larger("splcritstrkpct", "critstrkpct"),
        "h": larger("mlehitpct", "rgdhitpct", "hitpct"),
        "sh": larger("splhitpct", "hitpct"),
    }
    return ",".join(f"{k}{v:g}" for k, v in parts.items() if v)


def main():
    global OUT
    args = sys.argv[1:]
    places_file = PLACES
    if "--places" in args:
        places_file = pathlib.Path(args[args.index("--places") + 1])
    if "--out" in args:
        OUT = pathlib.Path(args[args.index("--out") + 1])
    sys.path.insert(0, str(ROOT / "tools"))
    data = json.loads((SRC / "wowhead-items.json").read_text(encoding="utf-8"))
    hotfixes.fix(data["items"], "data/gear/wowhead-items.json", fields=data["fields"])
    zones = json.loads((SRC / "zones.json").read_text(encoding="utf-8"))
    dungeons_of, read_ids = read_places(places_file, zones)
    placed, to_boss, more = 0, 0, {}
    places, place_index = [], {}
    by_slot, quests = {}, {}
    kinds = {"": 0, "Drop": 1, "Quest": 2, "Vendor": 3, "Crafted": 4, "PvP": 5, "Raid": 6}
    reagents, raid = craft_reagents(), []
    needs, raid_drops = quest_needs(), raid_quest_items()
    moved = {}
    class_of = set_locks(data["items"])
    pct, unique = {}, []
    block, lost, unlost = {}, [], Counter()
    if SHIELDS.exists():
        block = {int(i): v for i, v in json.loads(SHIELDS.read_text(encoding="utf-8"))["block"].items() if v}
    # The PvP sweep (see the top).
    sellers, upgrades = eglink_sellers(), seal_upgrades(data["items"])
    tips = read_requires()
    pvp = pvp_pieces(data["items"], sellers, tips, upgrades)
    clash = []
    sides = pvp_sides(data["items"], pvp, sellers, tips, clash)
    sold_at = {x[0]: where(x, zones)[1] for x in data["items"] if vendor_ids(x)}
    from_set = set_vendors(data["items"], pvp, sold_at)
    rank, seal, standing, seasonal = requirements(data["items"], pvp, upgrades)
    levels = read_levels()
    seasonal = seasonal | {i for i, v in levels.items() if v.get("sod")}
    junk = {x[0] for x in data["items"] if placeholder(x, levels)} - seasonal
    stale = stale_honor(data["items"], upgrades, sellers) - seasonal - junk
    nobody = (unsold(data["items"], pvp, sellers) | stale) - seasonal - junk
    # A Season of Discovery piece, a placeholder or a PvP piece no one sells (the honor vendors' old stock with
    # them) is left out, but its place keeps its number, so no other line's moves.
    dropped = sorted(x for x in data["items"] if x[0] in seasonal)
    fake = sorted(x for x in data["items"] if x[0] in junk)
    old_pvp = sorted(x for x in data["items"] if x[0] in nobody - stale)
    old_stock = Counter(where(x, zones)[1] or from_set.get(x[0]) or "no place" for x in data["items"] if x[0] in stale)
    seasonal = seasonal | junk | nobody
    unknown_before, unknown_after = [], []
    named = named_boxes(data["items"], levels)
    by_id = {x[0]: x for x in data["items"]}
    sold, sold_zones = read_sold(zones)
    nolevel, filled, by_name, sold_here = [], 0, 0, {}
    skills, skill_names = required_skills()
    skilled = {}
    kinds_of = effect_kinds()
    limits, limited = limit_groups(), {}
    for item in sorted(data["items"], key=lambda i: i[0]):
        item_id, _name, quality, req, ilvl, slot, cls, sub, side, reqclass = item[:10]
        gone = item_id in seasonal
        reqclass = class_of.get(item_id, reqclass)
        side = side or sides.get(item_id) or quartermaster_side(item)
        short = percents(item[12] if len(item) > 12 else None)
        if short and not gone:
            pct[item_id] = short
        # A ring or trinket of one of the game's limit categories that allows one (see the top).
        if slot in (11, 12) and item_id in limits and not gone:
            limited[item_id] = limits[item_id]
        if ((len(item) > 13 and item[13]) or item_id in limited) and not gone:
            unique.append(item_id)
        missed = []
        kind, place = where(item, zones, missed)
        # A piece an honor vendor sells is bought with honor: "PvP", as the ones Wowhead files under PvP with no
        # seller are (Premier Chain Boots, which Wowhead has Lady Palanseer sell, beside the set's Shoulders).
        if kind == "Vendor" and (vendor_ids(item) | {SEEN_SELLERS.get(item_id)}) & HONOR_VENDORS:
            kind = "PvP"
        # A drop whose wing isn't found, by its own page's droppers (see the top): a world drop under the rule,
        # else the first wing they drop it in, the others in `more`. With no wing among them it stays lost.
        if missed and item_id in read_ids:
            whole = missed[0][2]
            in_wings = [p for p in dungeons_of.get(item_id, []) if p.split(" · ")[-1] != whole]
            if item_id not in dungeons_of:
                place, missed = "", []
                unlost["world"] += not gone
            elif in_wings:
                place, *others = in_wings
                if others:
                    more[item_id] = others
                missed = []
                unlost["wing"] += not gone
        if not gone:
            lost.extend(missed)
        # "Not known yet", as it was before the PvP sweep and as it is now.
        if kind == "" and item_id not in seasonal - nobody:
            unknown_before.append(item_id)
        if item_id in upgrades and kind == "":
            kind = "PvP"
        if place == "" and item_id in from_set:
            place = from_set[item_id]
        seen_at = place == "" and item_id in SEEN_SELLERS
        if seen_at:
            place = VENDOR_NAMES[SEEN_SELLERS[item_id]]
        if kind == "" and not gone:
            unknown_after.append(item_id)
        # A raid's piece by another road reads as its raid's (see the top).
        its_raid = raid_of(item, needs, raid_drops, reagents) if kind != "Drop" else None
        if its_raid is not None:
            if not gone:
                moved.setdefault(place_name(its_raid, zones)[0], []).append((item_id, kind))
            kind, place = "Raid", place_name(its_raid, zones)[0]
        req, known = level_of(item, levels, named)
        if not gone and not item[3] and req:
            filled += 1
            if level_of(item, levels)[0] == 0:
                by_name += 1
        if kind == "Vendor" and place == "" and item_id in sold and not gone:
            sold_here[item_id] = sold[item_id]
        if not known and kind != "Crafted" and not gone:
            nolevel.append(item_id)
        if kind == "Drop" and place == "" and item_id in dungeons_of:
            place, *others = dungeons_of[item_id]
            if not gone:
                placed += 1
                if " · " in place:
                    to_boss += 1
            if others:
                more[item_id] = others
        quest = only_quest(item)
        if its_raid is not None and not gone:
            raid.append(item_id)
        if quest and not gone:
            quests[item_id] = quest
        # A seen seller no other piece names gets its number after the loop, at the end, so no line's moves.
        if place not in place_index and not seen_at:
            place_index[place] = len(places)
            places.append(place)
        if gone:
            continue
        if item_id in skills:
            skilled[item_id] = skills[item_id]
        by_slot.setdefault(slot, []).append(
            (f"{item_id},{req},{ilvl},{cls},{sub},{side},{reqclass},{quality},{kinds[kind]}", place))
    for entries in by_slot.values():
        for _line, place in entries:
            if place not in place_index:
                place_index[place] = len(places)
                places.append(place)
    by_slot = {slot: [f"{line},{place_index[place] + 1}" for line, place in entries] for slot, entries in by_slot.items()}
    # The other dungeons' places by number; one not already named goes at the end, so no line's moves.
    for item_id, others in more.items():
        for other in others:
            if other not in place_index:
                place_index[other] = len(places)
                places.append(other)
        more[item_id] = [place_index[o] + 1 for o in others]
    for item_id in seasonal:
        more.pop(item_id, None)
    rows = [f"[{slot}] = {lua_string(';'.join(entries))}" for slot, entries in sorted(by_slot.items())]
    kept = {x[0] for x in data["items"]} - seasonal
    data["items"] = [x for x in data["items"] if x[0] in kept]
    spec_lines = []
    for class_file, trees in SPECS.items():
        parts = []
        for spec, forever in zip(trees, FOREVER[class_file]):
            if forever and forever[0] == "computed":
                stats, dps = computed_weights(forever[1])
                spec = "forever-computed:" + forever[1]
            elif forever:
                stats, dps = forever_weights(*forever)
                spec = "forever:" + "/".join(forever)
            else:
                stats, dps = weights(spec)
            if class_file == "DRUID":
                feral_attack_power(stats)
            stat_text = ", ".join(f"{k} = {v:g}" for k, v in sorted(stats.items()) if v)
            dps_text = ", ".join(f"{k} = {v:g}" for k, v in sorted(dps.items()) if v)
            parts.append(f"        {{ sim = {lua_string(spec)}, stats = {{ {stat_text} }}, dps = {{ {dps_text} }} }},")
        spec_lines.append(f"    {class_file} = {{\n" + "\n".join(parts) + "\n    },")
    lines = [
        "-- The gear the gear plan chooses from, from Wowhead Forever's gear lists (read "
        f"{data['fetched']}), and each",
        "-- spec's stat weights, from WoWSims (github.com/wowsims/classic, MIT licence). Generated by",
        "-- tools/build_gear.py; don't edit by hand.",
        "local _, ns = ...",
        "",
        "ns.GearData = {",
        "    -- Where each item comes from: 0 not known, 1 drop, 2 quest, 3 vendor, 4 crafted, 5 PvP, 6 a raid's by",
        "    -- another road (a token's or a raid quest's reward, a raid trader's), its place the raid.",
        "    kinds = { [0] = \"\", \"Drop\", \"Quest\", \"Vendor\", \"Crafted\", \"PvP\", \"Raid\" },",
        "    -- The places named in sources (a mob and its zone, a quest, a vendor), by number.",
        "    places = { " + ", ".join(lua_string(p) for p in places) + " },",
        "    -- By the game's slot (inventory type): one line of items, each \"item ID, required level,",
        "    -- item level, class, subclass, side (1 Alliance, 2 Horde, 0 both), classes that may use it",
        "    -- (0 all), quality, source kind, place\" and separated by \";\". Kept as text, so the gear",
        "    -- costs little memory until the gear plan is opened and reads the slots it needs.",
        "    items = {",
        "        " + ",\n        ".join(rows),
        "    },",
        "    -- Items whose one source is a quest, \"item ID:quest ID\" separated by \";\": once the quest",
        "    -- is done, its reward can't be had again.",
        "    quests = " + lua_string(";".join(f"{i}:{q}" for i, q in sorted(quests.items()))) + ",",
        "    -- Pieces whose required level no source gives (Wowhead's lists, their own pages, the container they",
        "    -- come out of), separated by \";\": their line's 0 isn't \"any level\", and the plan says it isn't known.",
        "    nolevel = " + lua_string(";".join(str(i) for i in sorted(nolevel))) + ",",
        "    -- Where a vendor's piece Wowhead names no vendor for is sold: \"item ID:\" then each zone ID \"/\" whose",
        "    -- side its vendors are (1 Alliance, 2 Horde, 0 both), separated by \",\", most vendors first; items by \";\".",
        "    sold = " + lua_string(";".join(f"{i}:" + ",".join(f"{z}/{s}" for z, s in v) for i, v in sorted(sold_here.items()))) + ",",
        "    -- Those zones' names, by zone ID, for when the game doesn't give one.",
        "    soldzones = { " + ", ".join(f"[{z}] = {lua_string(sold_zones[z])}" for z in sorted({z for v in sold_here.values() for z, _s in v}) if z in sold_zones) + " },",
        "    -- Pieces that need a profession to be worn, from the game's ItemSparse: \"item ID:skill line:skill\"",
        "    -- separated by \";\", the line the profession's own (202 Engineering), never a tier of it.",
        "    skill = " + lua_string(";".join(f"{i}:{line}:{rank}" for i, (line, rank) in sorted(skilled.items()))) + ",",
        "    -- Those skill lines' names, the game's SkillLine table's.",
        "    skillnames = { " + ", ".join(f"[{line}] = {lua_string(skill_names[line])}" for line in sorted({v[0] for v in skilled.values()}) if line in skill_names) + " },",
        "    -- Items got by a quest, a vendor or a craft that need a raid first, separated by \";\".",
        "    raid = " + lua_string(";".join(str(i) for i in sorted(raid))) + ",",
        "    -- The Barrens' and Warsong Gulch's quartermasters' twin pieces, and the honor vendors' Premier",
        "    -- pieces' mirrors, \"Horde:Alliance\", separated by",
        "    -- \";\": a set's piece from the other side's is its twin from yours.",
        "    twins = " + lua_string(twins(data["items"], sides, class_of)) + ",",
        "    -- WoWSims Forever's pre-raid sets (its batch sims, MIT): by class, the build each talent tree",
        "    -- starts on (false: none), and each build: the trees it goes with (specs), its set, and its cheap",
        "    -- one, as 17 item IDs in the order head, neck, shoulder, back, chest, wrist, hands, waist, legs,",
        "    -- feet, two fingers, two trinkets, main hand, off hand, ranged (0 for an empty place).",
        "    prebis = {",
        *prebis_lines(data["items"]),
        "    },",
        "    -- Crit and hit an \"Equip:\" line gives as a percent, which the game's item stats leave out:",
        "    -- \"item ID:\" then c (a weapon's crit), sc (a spell's), h and sh (hit) with the percent.",
        "    pct = " + lua_string(";".join(f"{i}:{v}" for i, v in sorted(pct.items()))) + ",",
        "    -- Rings and trinkets that can be worn only once (Unique, or Unique-Equipped), by item ID,",
        "    -- separated by \";\": one is the upgrade of only one place of the pair.",
        "    unique = " + lua_string(";".join(str(i) for i in unique)) + ",",
        "    -- Those of a limit category of the game's that allows one of it (\"Unique-Equipped: Undermine Trinkets",
        "    -- (1)\"), \"item ID:category\" separated by \";\": one of a category rules out the others as well.",
        "    limit = " + lua_string(";".join(f"{i}:{c}" for i, c in sorted(limited.items()))) + ",",
        "    -- Each shield's own block (\"3 Block\" on its tooltip), which the game's item stats leave out,",
        "    -- \"item ID:block\" separated by \";\": every shield the game has, white ones too, from Wowhead.",
        "    block = " + lua_string(";".join(f"{i}:{v}" for i, v in sorted(block.items()))) + ",",
        "    -- What a piece does past its stats, from the game's own tables (ItemEffect's trigger, its spell's aura),",
        "    -- by item ID separated by \";\": onuse, every effect a \"Use:\" one; proc, every effect a \"Chance on",
        "    -- hit:\" one or an \"Equip:\" one that procs. A piece in neither does something else, or both, or isn't known.",
        "    onuse = " + lua_string(";".join(str(i) for i in sorted(kinds_of) if i in kept and kinds_of[i] == "use")) + ",",
        "    proc = " + lua_string(";".join(str(i) for i in sorted(kinds_of) if i in kept and kinds_of[i] == "proc")) + ",",
        "    -- What a bought piece asks, from its tooltip on Wowhead. A standing with a faction: \"item ID:",
        "    -- faction ID:standing\" separated by \";\", the standing as the game numbers it (3 Neutral, 4 Friendly,",
        "    -- 5 Honored, 6 Revered, 7 Exalted). A PvP rank (1 to 14): \"item ID:rank\". An epic piece of the honor",
        "    -- vendors' is an upgrade that takes its slot's Emboldened Seal, whose rank it has: \"item ID:seal's",
        "    -- item ID\" in seal.",
        "    standing = " + lua_string(";".join(f"{i}:{f}:{s}" for i, (f, s) in sorted(standing.items()) if i in kept)) + ",",
        "    rank = " + lua_string(";".join(f"{i}:{r}" for i, r in sorted(rank.items()) if i in kept)) + ",",
        "    seal = " + lua_string(";".join(f"{i}:{s}" for i, s in sorted(seal.items()) if i in kept)) + ",",
        *([
            "    -- A drop's other dungeons, past the one place in its line (the dungeon where it drops most):",
            "    -- \"item ID:\" then places by number, separated by \",\"; items by \";\". For the Dungeon guide's Trash card.",
            "    more = " + lua_string(";".join(f"{i}:" + ",".join(str(n) for n in ns) for i, ns in sorted(more.items()))) + ",",
        ] if more else []),
        "    -- Each class's talent trees, in order: what one point of each stat is worth.",
        "    specs = {",
        *spec_lines,
        "    },",
        "}",
    ]
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{sum(len(v) for v in by_slot.values())} items in {len(rows)} slots, {len(places)} places, {len(quests)} quest rewards, {len(pct)} with a percent, {len(unique)} unique, {len(block)} shields' block ->{OUT.name} ({OUT.stat().st_size // 1024} KB)")
    if dungeons_of:
        print(f"{placed} drops placed in a dungeon from {places_file.name} ({to_boss} on a boss), {len(more)} in more than one")
    print(f"{len([i for i in standing if i in kept])} need a standing, {len([i for i in rank if i in kept])} a PvP rank "
          f"({len([i for i in seal if i in kept])} by their seal); {len(dropped)} from Season of Discovery left out"
          + (": " + "; ".join(f"{x[0]} {x[1]}" for x in sorted(dropped)) if dropped else ""))
    print(f"{filled} levels filled from {LEVELS.name} that Wowhead's lists left out ({by_name} by the class box that names"
          f" the piece); {len(nolevel)} still not known; {len(sold_here)} bought pieces with their vendors' zones from {SOLD.name}; "
          f"{len(fake)} placeholders left out" + (": " + "; ".join(f"{x[0]} {x[1]}" for x in fake) if fake else ""))
    print(f"{sum(len(v) for v in moved.values())} pieces a raid gives by another road read as its raid's: "
          + "; ".join(f"{name} {len(v)} ({', '.join(f'{n} {k}' for k, n in sorted(Counter(k for _, k in v).items()))})"
                      for name, v in sorted(moved.items())))
    print(f"{len(class_of)} set pieces locked to their set's classes")
    print(f"{len(limited)} rings and trinkets of a limit category that allows one, in {len(set(limited.values()))} categories")
    print(f"{len([i for i in kinds_of if i in kept and kinds_of[i] == 'use'])} pieces only \"Use:\", "
          f"{len([i for i in kinds_of if i in kept and kinds_of[i] == 'proc'])} only procs (onuse, proc)")
    print(f"{len(skilled)} pieces need a profession to be worn: "
          + "; ".join(f"{by_id[i][1]} ({skill_names.get(line, line)} {rank})"
                      for i, (line, rank) in sorted(skilled.items(), key=lambda kv: by_id[kv[0]][1])[:20])
          + (" ..." if len(skilled) > 20 else ""))
    kept_pvp = pvp - seasonal
    both = sorted(i for i in kept_pvp | (set(rank) - seasonal)
                  if not by_id[i][8] and i not in sides and not quartermaster_side(by_id[i]))
    print(f"{len(pvp)} PvP pieces swept: {len(sides)} given their side ({len([i for i in sides if i in kept_pvp])} kept), "
          f"{len([i for i in from_set if i in kept_pvp])} their set's vendor, {len([i for i in upgrades if i in kept_pvp])}"
          f" Premier epics a seal's upgrade with its rank; {len(old_pvp)} no one sells left out (older IDs of pieces sold"
          " under newer ones, and battleground sets of a class the side had none of): "
          + "; ".join(f"{x[0]} {x[1]}" for x in old_pvp))
    print(f"{len(stale)} pieces of the honor vendors' old stock left out, which they no longer sell: "
          + "; ".join(f"{place} {n}" for place, n in sorted(old_stock.items()))
          + f"; {len([i for i in SEEN_SELLERS if i in kept])} Premier pieces given the vendor seen selling them")
    names = {1: "Alliance", 2: "Horde"}
    print(f"{len(clash)} PvP pieces left for both sides, their standing and their seller disagreeing: "
          + "; ".join(f"{i} {by_id[i][1]}: standing says {names[a]}, seller says {names[b]}" for i, a, b in sorted(clash)))
    print(f"{len(both)} PvP pieces still for both sides (nothing gives one side: sold by both sides' quartermasters, "
          "or twins with nothing to tell apart): " + "; ".join(f"{i} {by_id[i][1]}" for i in both))
    pvp_before = [i for i in unknown_before if i in pvp]
    pvp_after = [i for i in unknown_after if i in pvp]
    print(f"\"Not known yet\" (no source): {len(unknown_before)} pieces before the PvP sweep, {len(unknown_after)} after;"
          f" PvP pieces among them {len(pvp_before)} before, {len(pvp_after)} after"
          + (": " + "; ".join(f"{i} {by_id[i][1]}" for i in pvp_after) if pvp_after else ""))
    unranked = sorted(x[0] for x in data["items"] if x[0] not in rank and x[4] > 60
                      and {m[0] for m in x[11] or [] if m and m[1] == 1} & RANK_VENDORS)
    if unranked:
        print(f"{len(unranked)} honor vendors' pieces above item level 60 with no PvP rank: " + ", ".join(map(str, unranked)))
    if unlost:
        print(f"{sum(unlost.values())} drops in a zone of wings placed by their own page's droppers: "
              f"{unlost['world']} world drops, {unlost['wing']} in a wing")
    if lost:
        print(f"{len(lost)} drops in a zone of wings whose wing isn't known (WING_NPC): "
              + "; ".join(f"{i} from {who} at {at or 'no name'}" for i, who, at in lost))


if __name__ == "__main__":
    main()
