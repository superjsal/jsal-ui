-- The gear plan's thinking: for each of your gear slots, what you wear and
-- the items near your level that would be better for your spec. Items come
-- from GearData (Wowhead Forever's gear lists, with where each comes from);
-- their stats come from the game; "better" is each stat times what WoWSims
-- says a point of it is worth for your spec.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end

local Gear = ns.NewModule("gear", {
    title = "Gear plan",
    note = "A Gear plan page: your gear slots around your character, with the upgrades near your level for your spec, and where each one comes from.",
})
ns.Gear = Gear

-- An item's name, link, quality and picture, as the game last gave them, kept by its ID: the game
-- lets an item it has sent go again (a tooltip's item coming in can push others out), and a page
-- drawn then read "..." where the name had been, and the name again a moment later. A name never
-- changes, so the one given once stands. One the game hasn't sent is asked for, and nil until it comes.
local named = {}
function Gear.ItemInfo(id)
    if not id then return nil end
    local had = named[id]
    if had then return had[1], had[2], had[3], had[4] end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, link, quality, _, _, _, _, _, _, texture = get(id)
    if name then
        named[id] = { name, link, quality, texture }
    elseif C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(id)
    end
    return name, link, quality, texture
end
-- Whether an item's name has been given (Gear.ItemInfo): a page that shows it has nothing to draw
-- again when the game sends it once more.
function Gear.Named(id)
    return id ~= nil and named[id] ~= nil
end
-- An item's link as the game gives it (kept by Gear.ItemInfo, else read now), nil while it hasn't
-- sent it; asks for nothing. Forever's stats for a bare "item:12952" can come back empty where the
-- game's own link gives them all (Gyth's Skull: 509 armor, 20 Stamina, 9 Defense).
local function LinkOf(id)
    local had = named[id]
    if had and had[2] then return had[2] end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local _, link = get(id)
    return link
end

---------------------------------------------------------------------------
-- What each class wears and wields, shared with the dungeon guide. Weapons
-- by the game's weapon types (0 one-handed axe, 1 two-handed axe, 2 bow,
-- 3 gun, 4 one-handed mace, 5 two-handed mace, 6 polearm, 7 one-handed
-- sword, 8 two-handed sword, 10 staff, 13 fist weapon, 15 dagger, 16 thrown,
-- 18 crossbow, 19 wand); armor as the type worn (1 cloth, 2 leather, 3 mail,
-- 4 plate), and from level 40 the next one up for the classes that get it.
-- Hunters leave out thrown weapons: one in the ranged slot stops Auto Shot.
---------------------------------------------------------------------------
-- Checked against the game's own files (which skills each class can learn,
-- and when): Forever's rogues also use one-handed axes and its druids
-- polearms. Dual wield is learned at 10 by rogues, at 20 by warriors and
-- hunters, and by shamans through a talent.
Gear.CLASS_GEAR = {
    WARRIOR = { weapons = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, armor = 3, at40 = 4, shield = true, dualWield = 20 },
    PALADIN = { weapons = { 0, 1, 4, 5, 6, 7, 8 }, armor = 3, at40 = 4, shield = true },
    HUNTER = { weapons = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 18 }, armor = 2, at40 = 3, dualWield = 20 },
    SHAMAN = { weapons = { 0, 1, 4, 5, 10, 13, 15 }, armor = 2, at40 = 3, shield = true },
    ROGUE = { weapons = { 0, 2, 3, 4, 7, 13, 15, 16, 18 }, armor = 2, dualWield = 10 },
    DRUID = { weapons = { 4, 5, 6, 10, 13, 15 }, armor = 2 },
    PRIEST = { weapons = { 4, 10, 15, 19 }, armor = 1 },
    MAGE = { weapons = { 7, 10, 15, 19 }, armor = 1 },
    WARLOCK = { weapons = { 7, 10, 15, 19 }, armor = 1 },
}
local WEAPON, ARMOR, SHIELD, CLOAK = 2, 4, 6, 16
-- Relics are armor too, each for one class only, by the game's armor subclass
-- (7 libram, 8 idol, 9 totem).
Gear.RELIC_CLASS = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local OFF_HAND_WEAPON = 22
local DUAL_WIELD = 674

-- Whether you can carry a weapon in your off hand: the game says, when it's
-- your own class (a shaman's talent included); else by the class's level.
function Gear.DualWields(classFile, level)
    local _, mine = UnitClass("player")
    if classFile == mine and IsPlayerSpell then return IsPlayerSpell(DUAL_WIELD) and true or false end
    local gear = Gear.CLASS_GEAR[classFile or ""]
    return gear ~= nil and gear.dualWield ~= nil and (level or 1) >= gear.dualWield
end

-- Whether an item is for a class at a level: a weapon it wields (in the off
-- hand only once it dual wields), armor of the type it wears, or anything
-- anyone wears (cloaks, rings, necklaces, trinkets, off-hand items); a relic
-- is for its own class only. Nil
-- when not known.
function Gear.ForClass(classFile, level, itemClass, subclass, slot)
    if not itemClass then return nil end
    local gear = Gear.CLASS_GEAR[classFile or ""]
    if not gear then return true end
    if itemClass == WEAPON then
        if (slot == OFF_HAND_WEAPON or slot == "INVTYPE_WEAPONOFFHAND") and not Gear.DualWields(classFile, level) then return false end
        for _, kind in ipairs(gear.weapons) do if kind == subclass then return true end end
        return false
    end
    if itemClass == ARMOR then
        if subclass == SHIELD then return gear.shield == true end
        if Gear.RELIC_CLASS[subclass or 0] then return Gear.RELIC_CLASS[subclass] == classFile end
        if slot == CLOAK or slot == "INVTYPE_CLOAK" or not subclass or subclass < 1 or subclass > 4 then return true end
        local wears = (gear.at40 and (level or 1) >= 40) and gear.at40 or gear.armor
        return subclass == wears
    end
    return true
end

-- Whether a class can wear a piece of armor at all: its own type or any
-- lighter one. The plan offers lighter armor too, when its stats are better
-- for you (a hunter's cloth with Agility, an engineer's cloth goggles).
Gear.ARMOR_NAMES = { "Cloth", "Leather", "Mail", "Plate" }
function Gear.CanWear(classFile, level, itemClass, subclass)
    local gear = Gear.CLASS_GEAR[classFile or ""]
    if not gear or itemClass ~= ARMOR or not subclass or subclass < 1 or subclass > 4 then return false end
    local wears = (gear.at40 and (level or 1) >= 40) and gear.at40 or gear.armor
    return subclass <= wears
end

---------------------------------------------------------------------------
-- The slots, as the character pane lays them out: the game's equipment
-- slots for what you wear, and the item slots (inventory types) that fit.
---------------------------------------------------------------------------
Gear.SLOTS = {
    { key = "head", label = "Head", equip = { 1 }, types = { 1 }, empty = "HeadSlot" },
    { key = "neck", label = "Neck", equip = { 2 }, types = { 2 }, empty = "NeckSlot" },
    { key = "shoulder", label = "Shoulder", equip = { 3 }, types = { 3 }, empty = "ShoulderSlot" },
    { key = "back", label = "Back", equip = { 15 }, types = { 16 }, empty = "BackSlot" },
    { key = "chest", label = "Chest", equip = { 5 }, types = { 5, 20 }, empty = "ChestSlot" },
    { key = "wrist", label = "Wrist", equip = { 9 }, types = { 9 }, empty = "WristSlot" },
    { key = "hands", label = "Hands", equip = { 10 }, types = { 10 }, empty = "HandsSlot" },
    { key = "waist", label = "Waist", equip = { 6 }, types = { 6 }, empty = "WaistSlot" },
    { key = "legs", label = "Legs", equip = { 7 }, types = { 7 }, empty = "LegsSlot" },
    { key = "feet", label = "Feet", equip = { 8 }, types = { 8 }, empty = "FeetSlot" },
    { key = "finger", label = "Finger", equip = { 11, 12 }, types = { 11 }, empty = "Finger0Slot" },
    { key = "trinket", label = "Trinket", equip = { 13, 14 }, types = { 12 }, empty = "Trinket0Slot" },
    { key = "main", label = "Main hand", equip = { 16 }, types = { 13, 17, 21 }, empty = "MainHandSlot", dps = "mh" },
    { key = "off", label = "Off hand", equip = { 17 }, types = { 14, 22, 23 }, empty = "SecondaryHandSlot", dps = "oh" },
    { key = "ranged", label = "Ranged", equip = { 18 }, types = { 15, 25, 26 }, empty = "RangedSlot", dps = "ranged" },
}

-- How far below and above your level an item may be: below, it's likely
-- outgrown; just above, it's coming soon (its level shows in red).
Gear.BELOW, Gear.ABOVE = 12, 5

-- The level an item belongs to: its required level, or for one with none
-- (some world drops) its item level less five, so it isn't taken as level 1.
function Gear.LevelOf(req, ilvl)
    if req and req > 0 then return req end
    return math.max(1, (ilvl or 1) - 5)
end

-- The game's slot names (an item's equip location) as inventory types.
Gear.INVTYPE = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 20,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12, INVTYPE_WEAPON = 13, INVTYPE_SHIELD = 14,
    INVTYPE_RANGED = 15, INVTYPE_CLOAK = 16, INVTYPE_2HWEAPON = 17, INVTYPE_WEAPONMAINHAND = 21,
    INVTYPE_WEAPONOFFHAND = 22, INVTYPE_HOLDABLE = 23, INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26,
}

-- The slot an item of an inventory type goes in (a one-handed weapon: the
-- main hand).
function Gear.SlotOf(invType)
    for _, slot in ipairs(Gear.SLOTS) do
        for _, t in ipairs(slot.types) do
            if t == invType then return slot end
        end
    end
end

-- Every slot an item of an inventory type can go in for you: its own, and for a one-handed
-- weapon once you dual wield, the off hand after the main hand. A one-hander is weighed in both,
-- as a ring is against the weaker of yours: one better than your off hand's weapon but not your
-- main hand's is still an upgrade.
function Gear.SlotsOf(invType)
    local slot = Gear.SlotOf(invType)
    if not slot then return {} end
    if invType == 13 then
        local _, classFile = UnitClass("player")
        if Gear.DualWields(classFile, Gear.Level()) then
            for _, s in ipairs(Gear.SLOTS) do
                if s.key == "off" then return { slot, s } end
            end
        end
    end
    return { slot }
end

-- Whether an item of an inventory type fits a slot, a one-handed weapon in
-- the off hand once you dual wield included.
local function Fits(slot, invType, classFile, level)
    for _, t in ipairs(slot.types) do
        if t == invType then return true end
    end
    return slot.key == "off" and invType == 13 and Gear.DualWields(classFile, level)
end
Gear.Fits = Fits

---------------------------------------------------------------------------
-- Your spec: chosen on the page, else the talent tree with the most points.
---------------------------------------------------------------------------
local function ClassFile()
    local _, classFile = UnitClass("player")
    return classFile
end

-- Your level, as every part of the Gear plan reads it: the game's, or while a beta's /jsal pretend 60
-- is on, 60 (Pretend.Level), so the plan, its header and its lines can be seen as a 60's before you
-- are one. Only the level: what you wear, your bags, standings and ranks stay your own. The plans
-- kept are kept for the level they were made at, so pretend on or off makes them again.
function Gear.Level()
    local P = ns.Pretend
    if P and P.Level then return P.Level() end
    return UnitLevel and UnitLevel("player") or 1
end

-- Your class's three talent trees, with the points you've spent in each,
-- from the Build Planner's reading of your talents.
function Gear.Trees()
    local trees = {}
    local data
    if ns.TalentTree and ns.TalentTree.Read then
        local ok, read = pcall(ns.TalentTree.Read)
        data = ok and read or nil
    end
    for i = 1, 3 do
        local tree = data and data.trees[i]
        local points = 0
        for _, id in ipairs(tree and tree.nodes or {}) do points = points + (data.nodes[id].learned or 0) end
        trees[i] = { name = tree and tree.name or ("Tree " .. i), points = points }
    end
    return trees
end

-- With no talent points yet (below level 10), the tree a class usually levels in, not its first:
-- a new paladin was given Holy's healing weights, a new priest Discipline's, a druid Balance's.
-- The weights are still WoWSims' own, for that tree.
local LEVELING_TREE = { PALADIN = 3, PRIEST = 3, SHAMAN = 2, DRUID = 2, ROGUE = 2, MAGE = 3 }

function Gear.Spec()
    local saved = ns.char and tonumber(ns.char.gearSpec)
    if saved and saved >= 1 and saved <= 3 then return saved end
    local best, most = LEVELING_TREE[ClassFile() or ""] or 1, 0
    for i, tree in ipairs(Gear.Trees()) do
        if tree.points > most then best, most = i, tree.points end
    end
    return best
end

-- The spec picked on the Gear plan's top is the one spec there, for the weights and At 60's set
-- alike: another spec puts At 60 on that spec's own WoWSims build, so a build or a set of yours
-- kept under the last one isn't carried over (they stay in the sets menu, a click away).
function Gear.SetSpec(i)
    if ns.char and i and i ~= Gear.Spec() and type(ns.char.prebis) == "table" then
        ns.char.prebis.build, ns.char.prebis.base = nil, nil
    end
    if ns.char then ns.char.gearSpec = i end
    Gear.PlansChanged()
end

-- WoWSims' weights for a spec. Gear.Weights is these with your own changes
-- on top (Weights.lua); until that loads, it's these.
function Gear.BaseWeights(spec)
    local specs = ns.GearData and ns.GearData.specs[ClassFile() or ""]
    return specs and specs[spec or Gear.Spec()] or nil
end
Gear.Weights = Gear.BaseWeights

---------------------------------------------------------------------------
-- Item stats, from the game. An item it hasn't loaded yet comes back nil and
-- is asked for; GET_ITEM_INFO_RECEIVED says when it's in.
---------------------------------------------------------------------------
--
-- Forever gives crit, hit, haste, expertise, dodge, parry and block as rating: an item of "1%
-- crit" says ITEM_MOD_CRIT_RATING_SHORT = 14. The weights are per 1%, so those
-- are turned into 1% here, by Forever's own rating for 1% at 60.
local PER_PERCENT = {
    ITEM_MOD_CRIT_RATING_SHORT = 14, ITEM_MOD_CRIT_MELEE_RATING_SHORT = 14, ITEM_MOD_CRIT_SPELL_RATING_SHORT = 14,
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = 14,
    ITEM_MOD_HIT_RATING_SHORT = 10, ITEM_MOD_HIT_MELEE_RATING_SHORT = 10, ITEM_MOD_HIT_SPELL_RATING_SHORT = 10,
    ITEM_MOD_HIT_RANGED_RATING_SHORT = 10,
    ITEM_MOD_DODGE_RATING_SHORT = 12, ITEM_MOD_PARRY_RATING_SHORT = 15, ITEM_MOD_BLOCK_RATING_SHORT = 5,
    ITEM_MOD_HASTE_RATING_SHORT = 10, ITEM_MOD_EXPERTISE_RATING_SHORT = 10,
}
Gear.PER_PERCENT = PER_PERCENT
-- What a caster's piece gives, one of each: a spec weighs these if any is a main stat (Gear.Plan).
local CASTS = {
    ITEM_MOD_INTELLECT_SHORT = 1, ITEM_MOD_SPIRIT_SHORT = 1, ITEM_MOD_SPELL_POWER_SHORT = 1,
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 1, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 1,
}
-- An item's stats by its ID, kept once the game has given them: they never
-- change, and a redraw asked the game for about 2,000 items' stats every time.
-- Nothing changes a stats table once it's made. Stats by link (what you wear,
-- which can carry a random suffix) are asked for each time.
local statsOf, statsLevel = {}, nil
-- Items asked of the game that haven't arrived: not asked again until
-- GET_ITEM_INFO_RECEIVED says they're in. Each pass asked again for every
-- one still loading, and each arrival brings another pass (the page repaints
-- for them): "working out upgrades" ran 21 times, up to 61 ms. A mark lasts
-- two seconds at most: an item that had already loaded can send no
-- GET_ITEM_INFO_RECEIVED, and one marked for good never showed.
local loading = {}
local RETRY = 2
-- After five asks (about ten seconds) an item that still hasn't come is given
-- up on: some of Wowhead's items the game never sends, and the plan said
-- "checking..." for good. Should it come after all, the plans that gave it up
-- are made again.
local TRIES = 5
local tries = {}
-- Where the count of arrivals (Gear.arrived, below) stood when an item was last asked for: an ask
-- counts as a try only when nothing asked for has come since the one before. While the game is still
-- sending, an item not come yet is in its queue, not refused: at /jsal pretend 60 on a low character
-- the page asks for a thousand items or so at once, five asks went by while they came, and most of
-- them were given up on, so their slots said "Nothing better yet". That holds for BUSY_MOST seconds
-- from an item's first ask: after that each ask counts whatever came meanwhile, so one the game never
-- sends is given up on in the end however busy it is. (While one item's answer kept moving the count,
-- no other ask was ever counted, and a slot with a piece never sent said "Checking..." for good.)
local askedAt, firstAsked = {}, {}
local BUSY_MOST = 20
-- Gear.arrived counts the items that came after being asked for here: a plan waiting on items
-- is worth making again once it has moved on. `cameAt` is where that count stood as each came,
-- so one waiting on a few items can tell whether one of its own has (Gear.CameAfter).
Gear.arrived = 0
local cameAt = {}
-- Whether an item's last ask was counted as a try (see Mark), and the items the game has said it
-- has none such of (until one comes after all): { n = how many times, at = when last }.
local counted, refused = {}, {}
-- Whether the game has the item now, where it can say (C_Item.IsItemDataCachedByID).
local function GameHas(id)
    local has = C_Item and C_Item.IsItemDataCachedByID
    return (has and id and has(id)) and true or false
end
-- How many times each item's coming has moved the count of arrivals. The game answers an ask for an
-- item it has too: one that came and still gives no stats (Stats), asked for again, comes again with
-- nothing new. Past TRIES such comings it moves the count no more, and its tries stand, so it's given
-- up on as one never sent is.
local cameTimes = {}
-- `ok`: the event's second value, false when the game answers that it has no such item. That answer
-- isn't an arrival: it's a try, counted whatever else came since the ask, so an item the game
-- refuses is given up on after five asks, as one it never answers is. Taken as come, such an item
-- was asked for again for good, and At 60 said "Checking 30 pieces the game hasn't sent yet..."
-- for as long as it was open. A "no" for an item the game has after all is taken as its coming.
function Gear.Arrived(id, ok)
    if not id then return end
    if ok == false and not GameHas(id) then
        -- Both events say it at once: counted once a moment.
        local now = GetTime and GetTime() or 0
        local r = refused[id] or { n = 0 }
        if r.at ~= now then r.n, r.at = r.n + 1, now end
        refused[id] = r
        if tries[id] and not counted[id] then tries[id], counted[id] = tries[id] + 1, true end
        return
    end
    refused[id] = nil
    -- Asked for here: still marked, or past its mark or given up on (it has tries) and come at last. One
    -- that came after its two seconds were up wasn't counted, and a plan that had given it up was never
    -- made again. One whose stats are in and whose coming was counted already brings nothing new:
    -- counted again, every plan waiting on items was made again for it, and the page drawn again.
    if (loading[id] or tries[id]) and not (statsOf[id] and cameAt[id]) then
        if (cameTimes[id] or 0) >= TRIES then
            loading[id] = nil
            return
        end
        cameTimes[id] = (cameTimes[id] or 0) + 1
        Gear.arrived = Gear.arrived + 1
        cameAt[id] = Gear.arrived
    end
    loading[id], tries[id], askedAt[id], counted[id], firstAsked[id] = nil, nil, nil, nil, nil
end
-- Whether the game has said it has no such item, every time it was asked (TRIES times at least),
-- and doesn't have it now: a slot's list leaves it out. One "no" alone isn't that: the game says it
-- while busy too, and a piece it said it once of was left out of its slot's list for good, with
-- not even "..." to show it was there (Gyth's Skull under Head, at /jsal pretend 60).
function Gear.Refused(id)
    local r = refused[id]
    if not (r and r.n >= TRIES) then return false end
    if GameHas(id) then
        refused[id] = nil
        return false
    end
    return true
end
-- Whether an item asked for here came after the count of arrivals stood at `mark`.
function Gear.CameAfter(id, mark)
    return (cameAt[id] or 0) > (mark or 0)
end
function Gear.GivenUp(id)
    return (tries[id] or 0) >= TRIES
end
-- An item given up on is asked for again now and then, a few at a time, a few times over: the game
-- may only have been busy, and nothing else asked for it once it was given up on, so a slot that
-- gave it up said "Nothing better yet" until you clicked the slot (which asked for its pieces).
-- Its arrival is counted as any other's (it still has its tries), and the plans that gave it up
-- are made again. True while some are still to be asked for later.
local REASK_EVERY, REASK_MOST, REASK_TIMES = 8, 8, 4
local reasks = {}
function Gear.ReaskGivenUp(plans)
    local ask = C_Item and C_Item.RequestLoadItemDataByID
    local now = GetTime and GetTime()
    if not (ask and now and Gear.running) then return false end
    local sent, later = 0, false
    for _, plan in pairs(plans or {}) do
        for _, id in ipairs(plan.gaveUp or {}) do
            local r = reasks[id]
            if not r then r = { n = 0, at = now - REASK_EVERY }; reasks[id] = r end
            if Gear.GivenUp(id) and r.n < REASK_TIMES then
                later = true
                if now - r.at >= REASK_EVERY and sent < REASK_MOST then
                    r.n, r.at, sent = r.n + 1, now, sent + 1
                    -- One the game has by now (it may say nothing more of an item it has) has come.
                    if GameHas(id) then Gear.Arrived(id, true) else ask(id) end
                end
            end
        end
    end
    return later
end
-- Whether an item asked for is still waited on: marked, and not past its two seconds.
local function Waiting(id)
    local until_ = loading[id]
    if not until_ then return false end
    local now = GetTime and GetTime()
    if until_ == true or not now or now < until_ then return true end
    loading[id] = nil
    return false
end
local function Mark(id)
    -- Only while the module runs: its event is what clears the mark early.
    if Gear.running then
        local now = GetTime and GetTime()
        loading[id] = now and (now + RETRY) or true
        if not tries[id] then firstAsked[id] = now end
        local long = now and firstAsked[id] and now - firstAsked[id] >= BUSY_MOST
        counted[id] = not tries[id] or askedAt[id] == Gear.arrived or long or false
        if counted[id] then tries[id] = (tries[id] or 0) + 1 end
        askedAt[id] = Gear.arrived
    end
end
-- Crit and hit an "Equip:" line gives as a percent ("Improves your chance to get a critical
-- strike by 1%"), which the game's item stats leave out: from GearData's `pct` (Wowhead's item
-- data), read once. Kept apart from rating, in percent already: a weapon's (melee or ranged)
-- counts for a spec that fights with one, a spell's for one that casts (see Weight).
local PCT_KEYS = { c = "PCT_CRIT_PHYSICAL", sc = "PCT_CRIT_SPELL", h = "PCT_HIT_PHYSICAL", sh = "PCT_HIT_SPELL" }
local pctOf
local function Pct(id)
    if not pctOf then
        pctOf = {}
        for item, list in ((ns.GearData and ns.GearData.pct) or ""):gmatch("(%d+):([^;]+)") do
            local t = {}
            for key, value in list:gmatch("(%a+)([%d.]+)") do
                if PCT_KEYS[key] then t[PCT_KEYS[key]] = tonumber(value) end
            end
            pctOf[tonumber(item)] = t
        end
    end
    return id and pctOf[id] or nil
end
Gear.Pct = Pct

-- Rings and trinkets that can be worn only once (Unique, or Unique-Equipped): from GearData's
-- `unique` (Wowhead's lists, and the game's limit categories that allow one), read once.
local uniqueOf
function Gear.Unique(id)
    if not uniqueOf then
        uniqueOf = {}
        for n in ((ns.GearData and ns.GearData.unique) or ""):gmatch("%d+") do uniqueOf[tonumber(n)] = true end
    end
    return id ~= nil and uniqueOf[id] == true
end

-- Whether two rings or trinkets can't be worn together, one in each place of the pair: the same
-- piece that can be worn only once, or two of one of the game's limit categories that allows one
-- (GearData's `limit`, read once: Adaptive Combat Assistant and Weakness Analyzer are both
-- "Unique-Equipped: Undermine Trinkets (1)"), or a reward of one quest, which is done once and
-- gives one of its rewards (Gear.QuestOf: Field Researcher's Loop and Philanthropist's Ring).
local limitOf
function Gear.Clash(a, b)
    if not (a and b) then return false end
    if a == b then return (Gear.Unique(a) or Gear.QuestOf(a) ~= nil) and true or false end
    local quest = Gear.QuestOf(a)
    if quest and quest == Gear.QuestOf(b) then return true end
    if not limitOf then
        limitOf = {}
        for item, category in ((ns.GearData and ns.GearData.limit) or ""):gmatch("(%d+):(%d+)") do
            limitOf[tonumber(item)] = tonumber(category)
        end
    end
    return limitOf[a] ~= nil and limitOf[a] == limitOf[b]
end

-- A shield's own block ("3 Block" on its tooltip), which the game's item stats leave out: from
-- GearData's `block` (every shield the game has, read from Wowhead), read once. Added to the
-- stats as Block Value, the key the weights give it, on top of any Block Value the shield's stats
-- already have (an extra "+25 Block Value" is the game's own and comes with them).
local blockOf
local function Block(id)
    if not blockOf then
        blockOf = {}
        for item, value in ((ns.GearData and ns.GearData.block) or ""):gmatch("(%d+):(%d+)") do
            blockOf[tonumber(item)] = tonumber(value)
        end
    end
    return id and blockOf[id] or nil
end
Gear.Block = Block

-- `quiet`: never ask the game to load the item (for a tooltip, which shows
-- only what's loaded).
local function Stats(item, quiet)
    -- One given up on is read again once the game has it, and not asked for.
    local gaveUp = type(item) == "number" and Gear.GivenUp(item)
    if type(item) == "number" and (statsOf[item] or Waiting(item) or (gaveUp and not GameHas(item))) then return statsOf[item] end
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not get then return nil end
    local link = type(item) == "string" and item or ("item:" .. item)
    local ok, stats = pcall(get, link)
    -- A bare "item:ID" that comes back empty is read again by the game's own link (see LinkOf): that
    -- link's answer is the piece's.
    local full = type(item) == "string" and item or nil
    if not full and ok and stats and next(stats) == nil then
        full = LinkOf(item)
        if full then ok, stats = pcall(get, full) end
    end
    -- A piece the game has whose stats, read by its own link, come back empty (a trinket whose only
    -- line is "Use:", one whose only stat is a percent) has no more to give: that is its answer, kept
    -- (Gear.NoStats), and it isn't asked for again. Asked again, it was answered each time, and
    -- Trinket 2, Main hand and Ranged said "Checking..." for good (see Gear.Arrived and Mark). An empty
    -- bare "item:ID" with no link yet isn't an answer. Where the game can't say what it has, a piece
    -- with a percent is taken as in.
    local id = type(item) == "number" and item or tonumber(link:match("item:(%d+)"))
    local extra = Pct(id)
    local loaded
    if C_Item and C_Item.IsItemDataCachedByID then loaded = full ~= nil and GameHas(id) else loaded = extra ~= nil end
    if ok and stats and (next(stats) or loaded) then
        local out = {}
        for key, value in pairs(stats) do
            out[key] = PER_PERCENT[key] and value / PER_PERCENT[key] or value
        end
        for key, value in pairs(extra or {}) do out[key] = value end
        local block = Block(id)
        if block then out.ITEM_MOD_BLOCK_VALUE_SHORT = (out.ITEM_MOD_BLOCK_VALUE_SHORT or 0) + block end
        if type(item) == "number" then statsOf[item] = out end
        return out
    end
    if not quiet and not gaveUp and type(item) == "number" and C_Item and C_Item.RequestLoadItemDataByID then
        Mark(item)
        C_Item.RequestLoadItemDataByID(item)
    end
    return nil
end
Gear.Stats = Stats
-- Whether the game has answered for an item that it lists no stats for (none by its own link): its
-- slot's list shows it, saying what it does where that's known (Gear.EffectKind), rather than
-- weighing it as nothing.
function Gear.NoStats(id)
    local stats = id and statsOf[id]
    return stats ~= nil and next(stats) == nil
end

-- What a piece does past its stats, from the game's own tables (GearData's `onuse` and `proc`, read
-- once): "use" where its every effect is a "Use:" one, "proc" where every one is a "Chance on hit:"
-- or an "Equip:" one that procs; nil where it does something else, both, or isn't known.
local effectOf
function Gear.EffectKind(id)
    if not effectOf then
        effectOf = {}
        local data = ns.GearData or {}
        for n in (data.onuse or ""):gmatch("%d+") do effectOf[tonumber(n)] = "use" end
        for n in (data.proc or ""):gmatch("%d+") do effectOf[tonumber(n)] = "proc" end
    end
    return id and effectOf[id] or nil
end

-- What one of a stat is worth to a spec: its weight; weapon damage per second for where it goes;
-- a percent crit or hit (Pct) at the weight of its kind's rating, but only for the kind the spec
-- uses: one that weighs a weapon's damage gets a weapon's, one that doesn't a spell's.
local PCT_WEIGHT = {
    PCT_CRIT_PHYSICAL = { weapon = true, key = "ITEM_MOD_CRIT_MELEE_RATING_SHORT" },
    PCT_HIT_PHYSICAL = { weapon = true, key = "ITEM_MOD_HIT_MELEE_RATING_SHORT" },
    PCT_CRIT_SPELL = { weapon = false, key = "ITEM_MOD_CRIT_SPELL_RATING_SHORT" },
    PCT_HIT_SPELL = { weapon = false, key = "ITEM_MOD_HIT_SPELL_RATING_SHORT" },
}
local function Weight(key, weights, dpsKey)
    if key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then return (dpsKey and weights.dps[dpsKey]) or 0 end
    local pct = PCT_WEIGHT[key]
    if pct then
        if (next(weights.dps or {}) ~= nil) ~= pct.weapon then return 0 end
        return weights.stats[pct.key] or 0
    end
    return weights.stats[key] or 0
end

-- An item's worth for a spec: each stat times its weight, and its weapon
-- damage per second for where it goes.
function Gear.Score(stats, weights, dpsKey)
    if not (stats and weights) then return nil end
    local score = 0
    for key, value in pairs(stats) do
        score = score + value * Weight(key, weights, dpsKey)
    end
    return score
end

-- The stats an upgrade adds that your spec values, biggest first: "+6 Agi, +4 Sta".
local SHORT = {
    ITEM_MOD_STRENGTH_SHORT = "Str", ITEM_MOD_AGILITY_SHORT = "Agi", ITEM_MOD_STAMINA_SHORT = "Sta",
    ITEM_MOD_INTELLECT_SHORT = "Int", ITEM_MOD_SPIRIT_SHORT = "Spi", ITEM_MOD_ATTACK_POWER_SHORT = "AP",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP", ITEM_MOD_SPELL_POWER_SHORT = "Spell Power",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "Spell Damage", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "Healing",
    ITEM_MOD_HIT_RATING_SHORT = "Hit", ITEM_MOD_CRIT_RATING_SHORT = "Crit", ITEM_MOD_POWER_REGEN0_SHORT = "MP5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Defense", RESISTANCE0_NAME = "Armor",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS",
    -- One school's spell damage ("of Frozen Wrath"), as the game names it.
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "Arcane Damage", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "Fire Damage",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "Frost Damage", ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "Holy Damage",
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "Nature Damage", ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "Shadow Damage",
    ITEM_MOD_SPELL_PENETRATION_SHORT = "Spell Pen", ITEM_MOD_HASTE_RATING_SHORT = "Haste",
    ITEM_MOD_EXPERTISE_RATING_SHORT = "Expertise", ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "Armor Pen",
    ITEM_MOD_MANA_SHORT = "Mana", ITEM_MOD_HEALTH_SHORT = "Health", ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "Feral AP",
    ITEM_MOD_DODGE_RATING_SHORT = "Dodge", ITEM_MOD_PARRY_RATING_SHORT = "Parry", ITEM_MOD_BLOCK_RATING_SHORT = "Block",
    ITEM_MOD_BLOCK_VALUE_SHORT = "Block Value", ITEM_MOD_EXTRA_ARMOR_SHORT = "Bonus Armor",
    PCT_CRIT_PHYSICAL = "Crit", PCT_CRIT_SPELL = "Crit", PCT_HIT_PHYSICAL = "Hit", PCT_HIT_SPELL = "Hit",
}
-- The two changes that count most for your spec, gains (sign 1: "+14 AP,
-- +6 Sta") or losses (sign -1: "-5 Agi, -5 Int").
local function Changes(stats, worn, weights, dpsKey, sign)
    if not (stats and weights) then return "" end
    worn = worn or {}
    local list, keys = {}, {}
    for key in pairs(stats) do keys[key] = true end
    for key in pairs(worn) do keys[key] = true end
    for key in pairs(keys) do
        local diff = ((stats[key] or 0) - (worn[key] or 0)) * sign
        local w = Weight(key, weights, dpsKey)
        if diff > 0 and w > 0 and SHORT[key] then list[#list + 1] = { key = key, diff = diff, worth = diff * w } end
    end
    table.sort(list, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.key < b.key
    end)
    local parts = {}
    for i = 1, math.min(2, #list) do
        local e = list[i]
        local amount
        if e.key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then
            amount = ("%.1f"):format(e.diff)
        elseif PER_PERCENT[e.key] or PCT_WEIGHT[e.key] then
            amount = (("%.1f"):format(e.diff):gsub("%.0$", "")) .. "%"
        else
            amount = tostring(math.floor(e.diff + 0.5))
        end
        parts[#parts + 1] = (sign > 0 and "+" or "-") .. amount .. " " .. SHORT[e.key]
    end
    return table.concat(parts, ", ")
end

function Gear.Gains(stats, worn, weights, dpsKey)
    return Changes(stats, worn, weights, dpsKey, 1)
end

-- What you'd lose that your spec values: said for a piece that isn't better
-- (one you added, or carry), as the game's own compare does.
function Gear.Losses(stats, worn, weights, dpsKey)
    return Changes(stats, worn, weights, dpsKey, -1)
end

-- Stats in a player's words, in the order an item's tooltip lists them, for the line on a piece
-- that gains only in stats your spec's weights give nothing (Gear.UncountedText). A shield's
-- block can come as either key, and both read "block". A stat with no words here gets no line.
Gear.STAT_WORDS = {
    { "RESISTANCE0_NAME", "armor" }, { "ITEM_MOD_EXTRA_ARMOR_SHORT", "bonus armor" },
    { "ITEM_MOD_BLOCK_VALUE_SHORT", "block" }, { "ITEM_MOD_BLOCK_RATING_SHORT", "block" },
    { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "weapon damage" },
    { "ITEM_MOD_STRENGTH_SHORT", "strength" }, { "ITEM_MOD_AGILITY_SHORT", "agility" },
    { "ITEM_MOD_STAMINA_SHORT", "stamina" }, { "ITEM_MOD_INTELLECT_SHORT", "intellect" },
    { "ITEM_MOD_SPIRIT_SHORT", "spirit" },
    { "RESISTANCE1_NAME", "holy resistance" }, { "RESISTANCE2_NAME", "fire resistance" },
    { "RESISTANCE3_NAME", "nature resistance" }, { "RESISTANCE4_NAME", "frost resistance" },
    { "RESISTANCE5_NAME", "shadow resistance" }, { "RESISTANCE6_NAME", "arcane resistance" },
    { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "defense" }, { "ITEM_MOD_DODGE_RATING_SHORT", "dodge" },
    { "ITEM_MOD_PARRY_RATING_SHORT", "parry" },
    { "ITEM_MOD_ATTACK_POWER_SHORT", "attack power" }, { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "ranged attack power" },
    { "ITEM_MOD_FERAL_ATTACK_POWER_SHORT", "feral attack power" },
    { "ITEM_MOD_SPELL_POWER_SHORT", "spell power" }, { "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "spell damage" },
    { "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "healing" },
    { "ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT", "arcane damage" }, { "ITEM_MOD_FIRE_DAMAGE_DONE_SHORT", "fire damage" },
    { "ITEM_MOD_FROST_DAMAGE_DONE_SHORT", "frost damage" }, { "ITEM_MOD_HOLY_DAMAGE_DONE_SHORT", "holy damage" },
    { "ITEM_MOD_NATURE_DAMAGE_DONE_SHORT", "nature damage" }, { "ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT", "shadow damage" },
    { "ITEM_MOD_HIT_RATING_SHORT", "hit" }, { "ITEM_MOD_HIT_MELEE_RATING_SHORT", "hit" },
    { "ITEM_MOD_HIT_SPELL_RATING_SHORT", "spell hit" }, { "PCT_HIT_PHYSICAL", "hit" }, { "PCT_HIT_SPELL", "spell hit" },
    { "ITEM_MOD_CRIT_RATING_SHORT", "crit" }, { "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "crit" },
    { "ITEM_MOD_CRIT_SPELL_RATING_SHORT", "spell crit" }, { "PCT_CRIT_PHYSICAL", "crit" },
    { "PCT_CRIT_SPELL", "spell crit" },
    { "ITEM_MOD_HASTE_RATING_SHORT", "haste" }, { "ITEM_MOD_EXPERTISE_RATING_SHORT", "expertise" },
    { "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", "armor penetration" },
    { "ITEM_MOD_SPELL_PENETRATION_SHORT", "spell penetration" },
    { "ITEM_MOD_POWER_REGEN0_SHORT", "mana regen" }, { "ITEM_MOD_MANA_REGENERATION_SHORT", "mana regen" },
    { "ITEM_MOD_MANA_SHORT", "mana" }, { "ITEM_MOD_HEALTH_SHORT", "health" },
}

-- The line for a piece whose only gains are stats your spec's weights give nothing (keys, from
-- Gear.Uncounted): "Armor only: your spec's weights don't count it", "Armor and block only: ...
-- them". Nil when one of them has no words to say it in.
function Gear.UncountedText(keys)
    if not (keys and keys[1]) then return nil end
    local order, said, words = {}, {}, {}
    for i, e in ipairs(Gear.STAT_WORDS) do order[e[1]] = { i, e[2] } end
    local list = {}
    for _, key in ipairs(keys) do
        if not order[key] then return nil end
        list[#list + 1] = order[key]
    end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    for _, e in ipairs(list) do
        if not said[e[2]] then
            said[e[2]] = true
            words[#words + 1] = e[2]
        end
    end
    local named = words[1]
    if #words > 1 then named = table.concat(words, ", ", 1, #words - 1) .. " and " .. words[#words] end
    named = named:sub(1, 1):upper() .. named:sub(2)
    return named .. " only: your spec's weights don't count " .. (#words > 1 and "them" or "it")
end

-- A plan's option says its gains and losses (`gains`, `losses`, as above) when first asked: a slot
-- can have hundreds of options, and a page shows a few of them. Worked out from `changesFrom`, the
-- plan's { worn stats, weights, weapon place }, then kept on the option. A piece that's better has
-- no losses.
local LAZY_CHANGES = { __index = function(o, key)
    if key ~= "gains" and key ~= "losses" then return nil end
    local from = rawget(o, "changesFrom")
    if not from or (key == "losses" and rawget(o, "better")) then return nil end
    local text = key == "gains" and Gear.Gains(rawget(o, "stats"), from.worn, from.weights, from.dps)
        or Gear.Losses(rawget(o, "stats"), from.worn, from.weights, from.dps)
    rawset(o, key, text)
    return text
end }

-- A plan's first upgrade: its first option that's better than what you
-- wear. A piece you starred, added or carry comes first whatever it scores,
-- so this is the one to see to first, for the slot's line.
function Gear.Best(plan, skip)
    for _, o in ipairs(plan and plan.options or {}) do
        if o.better and not (skip and (o.id == skip or (Gear.Clash and Gear.Clash(o.id, skip)))) then return o end
    end
end

-- A plan's best upgrade for you: the option better than what you wear that
-- adds the most, the first of those in the list on a tie. The one tagged
-- "best for you", wherever the list puts it. Never one with no known source
-- (about one item in seven on Wowhead's lists): there's nowhere to send you for
-- it. It stays in the slot's list, where its source reads "Not known yet". Nor
-- one only a raid drops (`raid`): Run next near your level sends you to
-- dungeons alone, and the slot would have nothing there. Nor a craft that binds when made, of a
-- profession you don't have (`cant`): you can't wear it, so it's left in the list, not named best.
-- Nor one that asks a standing or a PvP rank you don't have (`unmet`): it stays in the list, marked.
-- What reads this (the slot's line, how many slots can be better, Run next) never names such a piece.
function Gear.Top(plan, skip)
    local top
    for _, o in ipairs(plan and plan.options or {}) do
        if o.better and not o.unknown and not o.raid and not o.cant and not o.unmet
            and not (skip and (o.id == skip or (Gear.Clash and Gear.Clash(o.id, skip))))
            and (not top or (o.share or 0) > (top.share or 0)) then top = o end
    end
    return top
end

-- Whether a plan has a better piece and every better piece is one only a raid drops (`raid`), so
-- Gear.Top names none: the slot's better pieces are all for the raids. A better piece with no known
-- source (`unknown`) is left out of the count: the raid piece is the only one there is to point at.
-- So is one that asks a standing or a PvP rank you don't have (`unmet`): it's no way to go either.
function Gear.OnlyRaidsBetter(plan)
    local found = false
    for _, o in ipairs(plan and plan.options or {}) do
        if o.better and not o.unknown and not o.unmet then
            if not o.raid then return false end
            found = true
        end
    end
    return found
end

-- Whether a plan has a better piece and every better piece with a known source asks a standing or a
-- PvP rank you don't have (`unmet`), so Gear.Top names none; then what they lack: "standing" where
-- each lacks a standing alone, "rank" where each lacks a PvP rank alone, else "both". Nil where any
-- other better piece is there (one you can get, one in your bags, a raid's, a craft you can't make):
-- that slot's line reads as it did. A piece whose standing or rank the game hasn't answered for isn't
-- `unmet`, so it's one of those.
function Gear.OnlyOutOfReachBetter(plan)
    local lacks
    for _, o in ipairs(plan and plan.options or {}) do
        if o.better and not o.unknown then
            if not o.unmet then return nil end
            local what = o.lacks or "both"
            if lacks ~= nil and lacks ~= what then
                -- A profession's skill and a standing or a rank between them: more than either says.
                local skilled = lacks == "skill" or lacks == "more" or what == "skill" or what == "more"
                what = skilled and "more" or "both"
            end
            lacks = what
        end
    end
    return lacks
end

-- Each place's upgrade for its line (`pick`: Gear.Top, the default, or Gear.Best), by its row's
-- key; `rows` are the page's places ({ key, slot }), `plans` their plans by key. Where both places
-- of a pair would take the same ring or trinket that can be worn only once, or two that can't be
-- worn together (Gear.Clash), the one that adds most there keeps its place, and the other place
-- takes its next that doesn't clash with it.
--
-- Main hand and Off hand are a pair too: where Main hand's top is a two-hander and Off hand has a
-- top, the two-hander's gain is weighed against the best one-hander's with the off hand's, and the
-- better pair is kept. Where the two-hander wins, the Off hand has no top and is the second value,
-- `taken` (its key), as it is under a two-hander you wear.
function Gear.Tops(rows, plans, pick)
    pick = pick or Gear.Top
    local tops, pairsOf, taken, hands = {}, {}, {}, {}
    for _, row in ipairs(rows) do
        tops[row.key] = plans[row.key] and pick(plans[row.key]) or nil
        if row.slot.key == "main" or row.slot.key == "off" then hands[row.slot.key] = row end
        if #row.slot.equip > 1 then
            pairsOf[row.slot.key] = pairsOf[row.slot.key] or {}
            table.insert(pairsOf[row.slot.key], row)
        end
    end
    for _, pair in pairs(pairsOf) do
        local a, b = pair[1], pair[2]
        local ta, tb = a and tops[a.key], b and tops[b.key]
        -- (Gear.Clash; where it isn't there, as when this is read on its own, the same piece alone.)
        if ta and tb and ((Gear.Clash and Gear.Clash(ta.id, tb.id)) or (ta.id == tb.id and Gear.Unique(ta.id))) then
            local keep, other = ta, b
            if (tb.share or 0) > (ta.share or 0) then keep, other = tb, a end
            tops[other.key] = pick(plans[other.key], keep.id)
        end
    end
    local main, off = hands.main, hands.off
    local two, hold = main and tops[main.key], off and tops[off.key]
    if two and hold and two.slotType == 17 and not plans[off.key].twoHand then
        local ones = {}
        for _, o in ipairs(plans[main.key].options) do
            if o.slotType ~= 17 then ones[#ones + 1] = o end
        end
        local one = pick({ options = ones })
        if (one and one.share or 0) + (hold.share or 0) > (two.share or 0) then
            tops[main.key] = one
        else
            tops[off.key], taken[off.key] = nil, true
        end
    end
    return tops, taken
end

---------------------------------------------------------------------------
-- The items that fit a slot for you, from GearData's text: your class and
-- side, near your level.
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Profession gear (an engineer's goggles): the skill it needs, from the
-- game's own tooltip ("Requires Engineering (210)"), read once per item and
-- only for crafted pieces whose required level is far below their item level.
-- It belongs to the level you can first train that skill at, not its
-- required level, and is marked for that profession only. A piece GearData
-- says needs a profession (Gear.SkillOf, from the game's ItemSparse) is
-- offered only to a character who has it (Gear.HasSkillFor).
---------------------------------------------------------------------------
local needs = {}
local skillPattern
local function SkillPattern()
    if skillPattern then return skillPattern end
    local text = type(ITEM_MIN_SKILL) == "string" and ITEM_MIN_SKILL or "Requires %s (%d)"
    text = text:gsub("([%(%)%.%[%]%+%-%*%?%^%$])", "%%%1")
    text = text:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    skillPattern = "^" .. text .. "$"
    return skillPattern
end

-- { name = "Engineering", skill = 210 }, false when it needs none, nil
-- while the game hasn't loaded the item, or once it's given up on (Gear.GivenUp): an item the
-- game never sends isn't asked for again. A piece GearData says needs a profession (Gear.SkillOf)
-- is that, with its skill line (`line`), and its tooltip isn't read.
function Gear.SkillNeed(id)
    local own = Gear.SkillOf(id)
    if own then return own end
    if needs[id] ~= nil then return needs[id] end
    if Gear.GivenUp(id) then return nil end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local tip = C_TooltipInfo and C_TooltipInfo.GetItemByID
    -- Asked once while it loads, as an item's stats are: each pass asked
    -- again for every crafted piece still loading.
    if Waiting(id) then return nil end
    if not (tip and get and get(id)) then
        if C_Item and C_Item.RequestLoadItemDataByID then
            Mark(id)
            C_Item.RequestLoadItemDataByID(id)
        end
        return nil
    end
    local data = tip(id)
    if not (data and data.lines) then
        -- Loaded, but the tooltip has no lines yet: counted as an ask, so it's looked at again in two
        -- seconds and given up on after five, not waited on for good.
        Mark(id)
        return nil
    end
    local found = false
    for _, line in ipairs(data.lines) do
        local name, skill = (line.leftText or ""):match(SkillPattern())
        if name then
            found = { name = name, skill = tonumber(skill) }
            break
        end
    end
    needs[id] = found
    return found
end

-- The level a profession's skill can first be trained to: Journeyman (to
-- 150) at 10, Expert (to 225) at 20, Artisan at 35.
function Gear.SkillLevel(skill)
    if skill <= 75 then return 1 end
    if skill <= 150 then return 10 end
    if skill <= 225 then return 20 end
    return 35
end

-- Whether you have a profession at a skill. The tooltip names the profession in the client's
-- language: it's matched against the game's own name as well as the data's English one.
function Gear.HasSkill(need)
    if need and need.line then
        local mine = Gear.MySkills()
        return (mine and (mine[need.line] or -1) >= (need.skill or 0)) and true or false
    end
    local P = ns.Professions
    if not (need and P and P.Mine) then return false end
    local ok, mine = pcall(P.Mine)
    local want = need.name:lower()
    for _, p in ipairs(ok and mine or {}) do
        local named = (p.name and p.name:lower() == want) or (type(p.game) == "string" and p.game:lower() == want)
        if named and (p.skill or 0) >= need.skill then return true end
    end
    return false
end

-- What a piece needs of a profession to be worn, from GearData's `skill` (the game's ItemSparse): Bloodvine
-- Goggles need Engineering 300. { line (the skill line: 202 Engineering), skill, name (`skillnames`, the game's
-- table's) }, nil for a piece that needs none. Read once. Told by the skill line, never a profession's name.
local skillOf
function Gear.SkillOf(id)
    local data = ns.GearData
    if not (skillOf and skillOf.data == data) then
        skillOf = { data = data, by = {}, steps = {} }
        local names = (data and data.skillnames) or {}
        for item, line, skill in ((data and data.skill) or ""):gmatch("(%d+):(%d+):(%d+)") do
            line, skill = tonumber(line), tonumber(skill)
            local name = names[line] or (ns.Professions and ns.Professions.Name and ns.Professions.Name(line)) or tostring(line)
            skillOf.by[tonumber(item)] = { line = line, skill = skill, name = name }
            local steps = skillOf.steps[line] or {}
            skillOf.steps[line] = steps
            steps[skill] = true
        end
    end
    return id and skillOf.by[id] or nil
end

-- How many of the skills GearData's pieces ask of a profession (`line`) a skill reaches: what a skill-up
-- can change in a plan. 0 for a line no piece asks.
function Gear.SkillSteps(line, skill)
    Gear.SkillOf()
    local n = 0
    for need in pairs(skillOf.steps[line] or {}) do
        if (skill or 0) >= need then n = n + 1 end
    end
    return n
end

-- Whether the game has given your professions yet. Right after logging in its list can come back empty before
-- your skills are in, and an empty list then isn't "none": it reads as not known, and no piece is hidden for it,
-- until the game says your skills changed (SKILL_LINES_CHANGED, Gear.Changed) or SKILLS_WAIT seconds after the
-- first empty list seen once you're in the world. Then the plans are made again, once, so what was made while it
-- wasn't known goes. No event is listened for to know it (with the Gear plan off, nothing is: Gear.HearChanges),
-- and the one timer runs only if an empty list was ever seen.
local SKILLS_WAIT = 5
local skillsIn, waitingSkills = false, false
local function SkillsKnown()
    if skillsIn then return true end
    if IsLoggedIn and not IsLoggedIn() then return false end
    if not waitingSkills then
        waitingSkills = true
        local C = ns.Compat
        if not (C and C.After) then
            skillsIn = true
            return true
        end
        C.After(SKILLS_WAIT, function()
            skillsIn = true
            Gear.PlansChanged()
            if ns.Window and ns.Window.Refresh then ns.Window.Refresh() end
        end)
    end
    return skillsIn
end

-- Your professions by skill line, each with your skill ({ [202] = 300 }): the crafts (Professions.Mine), the
-- gathering ones and Fishing (Professions.Gathering). While a beta pretends a profession, that one alone counts,
-- as on the Professions page (Pretend.Professions, Pretend.Fishing): your real Herbalism, Skinning and Fishing
-- don't. Nil when there's no way to ask, and while an empty list may only mean the game hasn't given it yet.
function Gear.MySkills()
    local P = ns.Professions
    if not (P and P.Mine) then return nil end
    local ok, mine = pcall(P.Mine)
    if not ok then return nil end
    local out, any = {}, false
    for _, p in ipairs(mine or {}) do
        if p.line then out[p.line], any = p.skill or 0, true end
    end
    local Pretend = ns.Pretend
    local pretending = Pretend and Pretend.Professions and Pretend.Professions() ~= nil
    if P.Gathering and not pretending then
        local fine, gathering = pcall(P.Gathering)
        for _, p in ipairs(fine and gathering or {}) do
            if p.line and not out[p.line] then out[p.line], any = p.skill or 0, true end
        end
    end
    local fishing = Pretend and Pretend.Fishing and Pretend.Fishing()
    if fishing and fishing.line then out[fishing.line], any = fishing.skill or 0, true end
    if not any and not pretending and not SkillsKnown() then return nil end
    return out
end

-- Whether you have what a piece asks of a profession (Gear.SkillOf): true; false with "none" where you don't
-- have the profession, "short" where your skill is under the piece's; nil where it asks none or the game
-- can't say. A piece whose profession you don't have is never offered; one your skill is short of is
-- listed, marked, and never named best or made a goal.
function Gear.HasSkillFor(id)
    local need = Gear.SkillOf(id)
    if not need then return nil end
    local mine = Gear.MySkills()
    if not mine then return nil end
    local skill = mine[need.line]
    if not skill then return false, "none" end
    if skill < need.skill then return false, "short" end
    return true
end

-- The pieces whose level no source gives (GearData's `nolevel`), read once. Their line says 0,
-- which isn't "any level": an item-level-60 piece Wowhead gives no level for is no level-1 piece.
local noLevel
function Gear.NoLevel(data, id)
    if not noLevel or noLevel.data ~= data then
        noLevel = { data = data, ids = {} }
        for n in ((data and data.nolevel) or ""):gmatch("%d+") do noLevel.ids[tonumber(n)] = true end
    end
    return noLevel.ids[id] == true
end

-- Where a bought piece Wowhead names no vendor for is sold (GearData's `sold`), read once: a list of
-- { zone = zone ID, side = 1 Alliance, 2 Horde, 0 both, name = the data's name for the zone }, most vendors
-- first; nil for none.
local sold
function Gear.SoldIn(data, id)
    if not sold or sold.data ~= data then
        sold = { data = data, ids = {} }
        local names = (data and data.soldzones) or {}
        for item, zones in ((data and data.sold) or ""):gmatch("(%d+):([%d/,]+)") do
            local list = {}
            for zone, side in zones:gmatch("(%d+)/(%d)") do
                list[#list + 1] = { zone = tonumber(zone), side = tonumber(side), name = names[tonumber(zone)] }
            end
            sold.ids[tonumber(item)] = list
        end
    end
    return sold.ids[id]
end

-- One of GearData's items as the plan uses it. A drop with no one place
-- to get it is a world drop. One whose level isn't known says so (`noLevel`).
-- A vendor's with no vendor named has the zones it's sold in (`sold`).
function Gear.Entry(data, id, req, ilvl, invType, q, kind, place)
    local e = { id = tonumber(id), req = tonumber(req), ilvl = tonumber(ilvl), slotType = invType,
                quality = tonumber(q), kind = data.kinds[tonumber(kind)] or "",
                place = data.places[tonumber(place)] or "" }
    if e.kind == "Drop" and e.place == "" then e.kind = "World drop" end
    if e.req == 0 and Gear.NoLevel(data, e.id) then e.noLevel = true end
    if e.kind == "Vendor" and e.place == "" then e.sold = Gear.SoldIn(data, e.id) end
    return e
end

-- One item from GearData by its ID, wherever it fits; nil when it isn't there.
-- What was found for an ID is kept (false for none: most bag items aren't
-- gear), and each call gets an entry of its own, as the plan marks its entries.
local looked = {}
function Gear.Lookup(id)
    local data = ns.GearData
    if not (data and id) then return nil end
    if looked.data ~= data then looked = { data = data } end
    local found = looked[id]
    if found == nil then
        found = Gear.Find(data, id) or false
        looked[id] = found
    end
    if found then return Gear.Entry(data, id, found[1], found[2], found[3], found[4], found[5], found[6]) end
end

-- Where GearData's text has an ID: its required level, item level, slot
-- type, quality, source kind and place, as text; nil when it isn't there.
function Gear.Find(data, id)
    -- Found where it starts, by plain search: going through a slot's items
    -- one by one took about a third of a millisecond an item, and a redraw
    -- looks up every bag item that fits, slot by slot.
    local key = id .. ","
    local pattern = "^" .. key .. "(%d+),(%d+),(%d+),(-?%d+),(%d+),(%d+),(%d+),(%d+),(%d+)$"
    for invType, line in pairs(data.items) do
        local from = 1
        while true do
            local at = line:find(key, from, true)
            if not at then break end
            -- A whole ID: at the line's start or after a ";", not the end of a longer one.
            if at == 1 or line:byte(at - 1) == 59 then
                local stop = line:find(";", at, true)
                local req, ilvl, _, _, _, _, q, kind, place = line:sub(at, (stop or 0) - 1):match(pattern)
                if req then return { req, ilvl, invType, q, kind, place } end
            end
            from = at + 1
        end
    end
end

-- Where else an item comes from, from jsal.ui's own data: the profession
-- that makes it, and the dungeon boss that drops it. Built once, when first
-- asked. A piece several bosses drop is named by the likeliest (the first in
-- the guide's order on a tie), and how many more drop it: "Hazzas +3 · The
-- Temple of Atal'Hakkar", as At 60's Run next names them.
-- `dropsIn`: for each item the guide's bosses or trash drop, whether a dungeon does (`dungeon`) and
-- whether a raid does (`raid`), by the guide's own mark on each (DungeonData's `raid`, from the game's
-- files). `raidPlace`: the guide's raids by the name it gives them, for a drop Wowhead names the place of.
local madeBy, droppedBy, instance, dropsIn, raidPlace
local function OtherSources()
    -- Read once, and again only if the data it was read from is replaced.
    if madeBy and madeBy.from == ns.ProfessionData and droppedBy.from == ns.DungeonLoot then return end
    madeBy, droppedBy, dropsIn, raidPlace = { from = ns.ProfessionData }, { from = ns.DungeonLoot }, {}, {}
    -- The places that are a dungeon or a raid: the dungeon guide's, and the ones Wowhead names that
    -- the guide lists under another name or not at all.
    instance = { ["Ahn'Qiraj"] = true, ["Ruins of Ahn'Qiraj"] = true, ["Naxxramas"] = true, ["Blackrock Spire"] = true,
                 ["Dire Maul"] = true, ["The Temple of Atal'Hakkar"] = true }
    for _, d in ipairs(ns.DungeonData or {}) do
        instance[d.name] = true
        if d.raid then raidPlace[d.name] = true end
    end
    for _, source in pairs(ns.ProfessionData or {}) do
        if type(source) == "table" and type(source.recipes) == "table" then
            for _, r in ipairs(source.recipes) do
                if r[6] and not madeBy[r[6]] then madeBy[r[6]] = source.name end
            end
        end
    end
    local bosses = {}
    local function In(id, d)
        local where = dropsIn[id] or {}
        dropsIn[id] = where
        where[d.raid and "raid" or "dungeon"] = true
    end
    for _, d in ipairs(ns.DungeonData or {}) do
        for _, b in ipairs(d.bosses or {}) do
            for _, drop in ipairs(ns.DungeonLoot and ns.DungeonLoot[b[1]] or {}) do
                local id, chance, had = drop[1], drop[2] or 0, bosses[drop[1]]
                In(id, d)
                if not had then
                    bosses[id] = { boss = b[3] or b[2], place = d.name, chance = chance, more = 0 }
                else
                    had.more = had.more + 1
                    if chance > had.chance then had.boss, had.place, had.chance = b[3] or b[2], d.name, chance end
                end
            end
        end
        -- A piece that drops all over a dungeon, from no one boss, names the dungeon alone, as a creature's drop does.
        for _, id in ipairs(ns.DungeonTrash and ns.DungeonTrash[d.id] or {}) do
            if not (droppedBy[id] or bosses[id]) then droppedBy[id] = d.name end
            In(id, d)
        end
    end
    for id, b in pairs(bosses) do
        if not droppedBy[id] then droppedBy[id] = b.boss .. (b.more > 0 and (" +" .. b.more) or "") .. " · " .. b.place end
    end
end

-- Who drops an item in a dungeon or raid, as its source names them ("Hazzas +3 · The Temple of
-- Atal'Hakkar"); nil for one no boss or dungeon of the guide drops.
function Gear.DroppedBy(id)
    OtherSources()
    return droppedBy[id]
end

-- The holiday a piece is had during alone, by its name ("Winter Veil"), or nil: the recipe sources keep the list.
function Gear.Holiday(id)
    local sources = ns.RecipeSourceText
    return id and sources and sources.HolidayItem and sources.HolidayItem(id) or nil
end

-- How an item's source reads: "Leatherworking · Crafted, or Gelihast ·
-- Blackfathom Deeps"; a drop says only where; "" when nothing is known. A
-- holiday's piece says so first: "Only during Winter Veil · World drop".
function Gear.Source(o)
    if o.held then return "In your bags" end
    local holiday = Gear.Holiday(o.id)
    if holiday then
        local rest = Gear.PlainSource(o)
        return ns.RecipeSourceText.During(holiday) .. (rest ~= "" and (" · " .. rest) or "")
    end
    return Gear.PlainSource(o)
end

-- The same without the holiday.
function Gear.PlainSource(o)
    OtherSources()
    local parts = {}
    local crafted = o.kind == "Crafted" or madeBy[o.id] ~= nil
    if crafted then
        -- A craft of what only a raid drops (GearData's kind Raid, its place the raid) says whose drops it
        -- needs: "Engineering · Crafted · needs Zul'Gurub drops".
        local raid = o.kind == "Raid" and (o.place or "") ~= "" and (" · needs " .. o.place .. " drops") or ""
        parts[#parts + 1] = (madeBy[o.id] and (madeBy[o.id] .. " · ") or "") .. "Crafted" .. raid
    end
    local boss = droppedBy[o.id]
    if boss then
        parts[#parts + 1] = boss
    elseif not crafted then
        local kind, place = o.kind or "", o.place or ""
        if kind == "Drop" and place ~= "" then kind = "" end
        local bits = {}
        if kind ~= "" then bits[#bits + 1] = kind end
        if place ~= "" then bits[#bits + 1] = place end
        if #bits > 0 then parts[#parts + 1] = table.concat(bits, " · ") end
    end
    return table.concat(parts, ", or ")
end

-- The kinds of source the Gear plan's filter offers, in the order its chips stand. A world drop
-- comes from anything, anywhere; a zone drop from one creature or one zone out in the world. A raid's
-- piece is one a raid drops, or one GearData gives kind Raid (a raid's by another road: a token's
-- reward, a craft of what only a raid drops); a dungeon's, one a dungeon drops.
Gear.SOURCE_KINDS = {
    { key = "dungeon", label = "Dungeon" }, { key = "raid", label = "Raid" }, { key = "quest", label = "Quest" },
    { key = "vendor", label = "Vendor" },
    { key = "crafted", label = "Crafted" }, { key = "world", label = "World drop" }, { key = "zone", label = "Zone drop" },
    { key = "pvp", label = "PvP" },
    { key = "unknown", label = "Unknown" },
}

-- Which of those an item is, as a list of keys: it follows Gear.Source, so an item that's crafted
-- and also on a boss's list is both, and "unknown" is exactly the item whose source reads "". Two
-- more that have no chip: "bags" for a piece you hold, "added" for one you added that nothing lists.
function Gear.SourceKinds(o)
    if o.held then return { "bags" } end
    OtherSources()
    local kinds = {}
    local crafted = o.kind == "Crafted" or madeBy[o.id] ~= nil
    if crafted then kinds[#kinds + 1] = "crafted" end
    if droppedBy[o.id] then
        local where = dropsIn[o.id] or { dungeon = true }
        if where.dungeon then kinds[#kinds + 1] = "dungeon" end
        if where.raid then kinds[#kinds + 1] = "raid" end
    elseif crafted then
        -- A craft of what only a raid drops is its raid's too.
        if o.kind == "Raid" then kinds[#kinds + 1] = "raid" end
    else
        local kind, place = o.kind or "", o.place or ""
        if kind == "Raid" then
            kinds[1] = "raid"
        elseif kind == "Quest" then
            kinds[1] = "quest"
        elseif kind == "Vendor" then
            kinds[1] = "vendor"
        elseif kind == "World drop" then
            kinds[1] = "world"
        elseif kind == "PvP" then
            kinds[1] = "pvp"
        elseif kind == "Added by you" then
            kinds[1] = "added"
        elseif place ~= "" then
            -- A drop with a place: "Gilnid · The Deadmines", or the place alone. A raid of the guide's is a
            -- raid; a place the guide has under another name or not at all, a dungeon (no piece of a raid
            -- not in the game is offered: Gear.NotYet).
            local where = place:match(" · (.*)$") or place
            kinds[1] = raidPlace[where] and "raid" or instance[where] and "dungeon" or "zone"
        else
            kinds[1] = kind == "" and "unknown" or "zone"
        end
    end
    return kinds
end

-- A slot's upgrades with only the kinds chosen (`on`: a set of keys; an empty one is all of them),
-- and how many of each kind the slot has. A piece in your bags and one you added always show:
-- they're yours already, whatever is chosen.
function Gear.BySource(options, on)
    local shown, counts = {}, {}
    local any = on and next(on) ~= nil
    for _, o in ipairs(options) do
        local pass = not any or o.held or o.added
        for _, kind in ipairs(Gear.SourceKinds(o)) do
            counts[kind] = (counts[kind] or 0) + 1
            if any and on[kind] then pass = true end
        end
        if pass then shown[#shown + 1] = o end
    end
    return shown, counts
end

-- An upgrade's share of all you wear, as the Gear plan's cards say it: "+3%", "under 1%" for a
-- hair-thin one, nil when there's no share to say. (The dungeon guide adds "for you".)
function Gear.ShareText(share)
    if not share or share <= 0 then return nil end
    local pct = math.floor(share * 100 + 0.5)
    return pct < 1 and "under 1%" or ("+" .. pct .. "%")
end

-- Rewards of quests you've done can't be had again: an item whose one
-- source is a quest carries that quest's ID, read once from GearData.
local questOf
function Gear.QuestOf(id)
    if not questOf then
        questOf = {}
        for item, quest in ((ns.GearData and ns.GearData.quests) or ""):gmatch("(%d+):(%d+)") do
            questOf[tonumber(item)] = tonumber(quest)
        end
    end
    return questOf[id]
end

function Gear.RewardTaken(id)
    local quest = Gear.QuestOf(id)
    if not quest then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(quest) and true or false end
    return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(quest) and true or false
end

-- A slot type's items that could be near a level and that you could wear,
-- read out of GearData's text once and kept until the level (or anything else
-- they're checked against) changes. Each redraw read all 11,000 items as text
-- for every slot, then checked each for your class, armor and side, about 23
-- ms of a 61 ms pass in game. A crafted piece's level can rise to its
-- skill's, so one is kept unless its required level is past the window, and
-- its level is worked out where it's used. A row: { id, req, ilvl, q, kind,
-- place (as text), at, crafted, lighter }.
local ROW = "^(%d+),(%d+),(%d+),(%d+),(-?%d+),(%d+),(%d+),(%d+),(%d+),(%d+)$"
local near = {}
local function Near(data, invType, level, classFile, classID, side)
    local line = data.items[invType] or ""
    local key = table.concat({ level, classFile or "", classID or 0, side or 0, Gear.DualWields(classFile, level) and 1 or 0 }, ":")
    local kept = near[invType]
    if kept and kept.key == key and kept.line == line then return kept end
    -- A new level brings other items: the stats kept for the last ones go, once.
    if level ~= statsLevel then statsOf, statsLevel = {}, level end
    kept = { key = key, line = line }
    near[invType] = kept
    local bit = classID and 2 ^ (classID - 1) or 0
    for entry in line:gmatch("[^;]+") do
        local id, req, ilvl, cls, sub, s, reqclass, q, kind, place = entry:match(ROW)
        if id then
            local r, il, rc, c, sb = tonumber(req), tonumber(ilvl), tonumber(reqclass), tonumber(cls), tonumber(sub)
            local at = Gear.LevelOf(r, il)
            local crafted = kind == "4" and il - math.max(r, 1) >= 12
            local mine = Gear.ForClass(classFile, level, c, sb, invType)
            if ((crafted and r <= level + Gear.ABOVE) or (at >= level - Gear.BELOW and at <= level + Gear.ABOVE))
                and (s == "0" or tonumber(s) == side)
                and (rc == 0 or math.floor(rc / bit) % 2 == 1)
                and (mine or Gear.CanWear(classFile, level, c, sb)) then
                -- Lighter than you wear: named, so it's a choice you see.
                kept[#kept + 1] = { id, req, ilvl, q, kind, place, at, crafted, not mine and Gear.ARMOR_NAMES[sb] or nil }
            end
        end
    end
    return kept
end

-- Whether a piece is of a raid that isn't in the game: the goal's own reading of where it
-- comes from (Goal.From), so the near-level plan and At 60 leave out the same pieces.
function Gear.NotYet(e)
    local Goal = ns.GearGoal
    return Goal and Goal.From(e).notYet or false
end

-- Whether a piece drops in raids alone, by the goal's own rule (Goal.InRaids): Run next near your
-- level, like At 60's before raids, has only dungeons to send you to.
function Gear.InRaids(e)
    local Goal = ns.GearGoal
    return Goal and Goal.InRaids and Goal.InRaids(e) or false
end

-- Whether a piece is one you can't get, as the goal reads it (Goal.CanGet): a craft that binds
-- when made, of a profession you don't have, or a piece that asks a standing or a PvP rank you
-- don't have (Gear.OutOfReach, below).
function Gear.CantGet(e)
    local Goal = ns.GearGoal
    return Goal and Goal.CanGet and not Goal.CanGet(e) or false
end

---------------------------------------------------------------------------
-- What a bought piece asks of you besides coin, and whether you have it: a standing with a
-- faction, or a PvP rank (GearData's `standing`, `rank` and `seal`). Every name is the game's, in
-- your language: the faction's from its ID, the standing's and the rank's from the game's own words.
---------------------------------------------------------------------------
-- A piece's asks by its ID, read once: `faction` and `standing` (the standing as the game numbers
-- it, 3 Neutral to 7 Exalted), `rank` (1 to 14), and for an honor vendor's epic upgrade `seal`, the
-- seal it takes, whose rank it has. Nil for a piece that asks nothing.
-- A battleground faction is asked of your own side: a piece both sides' quartermasters sell (Don Julio's
-- Band, at Alterac Valley's two) names the Alliance's faction in the data, and its tooltip asks each side
-- for its own (Exalted with Frostwolf Clan for the Horde). The Alliance's to the Horde's, and back.
local HORDE_OF = { [730] = 729, [509] = 510, [890] = 889 }
local ALLIANCE_OF = { [729] = 730, [510] = 509, [889] = 890 }
local requires
local function OwnSide(need)
    if not (need and need.faction) then return need end
    local mine = ns.Compat and ns.Compat.Faction and ns.Compat.Faction()
    local faction = (mine == "Horde" and HORDE_OF[need.faction]) or (mine == "Alliance" and ALLIANCE_OF[need.faction]) or nil
    if not faction then return need end
    requires.own = requires.own or {}
    local own = requires.own[need]
    if not (own and own.faction == faction) then
        own = {}
        for k, v in pairs(need) do own[k] = v end
        own.faction = faction
        requires.own[need] = own
    end
    return own
end
function Gear.Requires(id)
    local data = ns.GearData
    if not (requires and requires.from == data) then
        requires = { from = data, by = {} }
        local by = requires.by
        for item, faction, standing in ((data and data.standing) or ""):gmatch("(%d+):(%d+):(%d+)") do
            by[tonumber(item)] = { faction = tonumber(faction), standing = tonumber(standing) }
        end
        for item, rank in ((data and data.rank) or ""):gmatch("(%d+):(%d+)") do
            local need = by[tonumber(item)] or {}
            need.rank = tonumber(rank)
            by[tonumber(item)] = need
        end
        for item, seal in ((data and data.seal) or ""):gmatch("(%d+):(%d+)") do
            local need = by[tonumber(item)]
            if need then need.seal = tonumber(seal) end
        end
    end
    return OwnSide(id and requires.by[id] or nil)
end

-- Where you stand, as the game answers: kept once it has answered, until its events say it may have
-- changed (Gear.StandingMoved), so nothing is asked of the game while a page paints. `factions` by
-- ID, each { reaction (1 Hated to 8 Exalted, as the game counts), name }; `rank` your PvP rank, the
-- higher of the one you hold and the highest you've reached (0 for none). An empty answer (the game
-- has no data for it yet, as right after logging in, or no way to ask) is never kept: it's asked
-- again the next moment it's wanted and on the events below, and until then what the piece asks is
-- "not known yet": it reads as it did before, never as out of reach. Only a real answer below what
-- a piece asks puts it out of reach. `asked`: what was wanted, answered or not; `tried`: when an
-- empty answer came, so one moment's pass asks once.
local stand = { factions = {}, asked = {}, tried = {} }
-- Forever's PvP rank is a renown track of a faction of its own, the game's
-- Constants.MajorFactionsConsts.PVP_RANK_POINTS_FACTION_ID (2800 in its API documentation, the
-- number used only where the game has no such constant); its words are numbered from Rank_1 in the
-- game's list of ranks, so a piece's rank 1 is that one.
local function RankFaction()
    local consts = Constants and Constants.MajorFactionsConsts
    return tonumber(consts and consts.PVP_RANK_POINTS_FACTION_ID) or 2800
end
local RANK_1 = (Enum and Enum.PvPRanks and Enum.PvPRanks.Rank_1) or 5
local function Plain(v)
    local C = ns.Compat
    if C and C.Plain then return C.Plain(v) end
    return v
end
-- A faction's standing as the game gives it, nil for no answer.
local function ReadFaction(id)
    local get = C_Reputation and C_Reputation.GetFactionDataByID
    if not get then return nil end
    local ok, data = pcall(get, id)
    data = ok and type(data) == "table" and data or nil
    local reaction = data and tonumber(Plain(data.reaction)) or nil
    if not reaction or reaction < 1 or reaction > 8 then return nil end
    local name = Plain(data.name)
    return { reaction = reaction, name = type(name) == "string" and name ~= "" and name or nil }
end
-- Your PvP rank as the game gives it, nil when neither of its answers came.
local function ReadRank()
    local life = GetPVPLifetimeStats
    local renown = C_MajorFactions and C_MajorFactions.GetMajorFactionProgressionInfo
    local most
    if life then
        local ok, _, highest = pcall(life)
        highest = ok and tonumber(Plain(highest)) or nil
        if highest then most = highest >= RANK_1 and (highest - RANK_1 + 1) or 0 end
    end
    if renown then
        local ok, info = pcall(renown, RankFaction())
        local now = ok and type(info) == "table" and tonumber(Plain(info.renownLevel)) or nil
        if now and now > (most or -1) then most = now end
    end
    return most
end
-- A moment, to ask an unanswered thing once a pass.
local function Moment() return GetTime and GetTime() or 0 end
-- Heard from the first ask on (with nothing asked, nothing is listened for): a standing or the rank
-- moving, and coming into the world, when the game's data may only now be there.
local heardStand
local function Listen()
    if heardStand or not CreateFrame then return end
    heardStand = CreateFrame("Frame")
    for _, event in ipairs({ "UPDATE_FACTION", "PLAYER_PVP_RANK_CHANGED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED",
                             "PLAYER_ENTERING_WORLD" }) do
        pcall(heardStand.RegisterEvent, heardStand, event)
    end
    heardStand:SetScript("OnEvent", Guard(function() Gear.StandingMoved() end))
end
local function Faction(id)
    local f = stand.factions[id]
    if f then return f end
    Listen()
    stand.asked[id] = true
    local now = Moment()
    if stand.tried[id] == now then return nil end
    f = ReadFaction(id)
    if f then stand.factions[id] = f else stand.tried[id] = now end
    return f
end
local function Rank()
    if stand.rank then return stand.rank end
    Listen()
    stand.rankAsked = true
    local now = Moment()
    if stand.rankTried == now then return nil end
    stand.rank = ReadRank()
    if not stand.rank then stand.rankTried = now end
    return stand.rank
end

-- The game says a standing or your rank may have moved (UPDATE_FACTION comes with every bit of
-- reputation), or you've come into the world (its data may only now be there): a second later
-- everything wanted so far is asked again, and only a change makes the plans again. An empty answer
-- leaves a real one kept before as it was. `now`: at once, saying whether anything changed.
local looking = false
local function Look()
    looking = false
    local changed = false
    for id in pairs(stand.asked) do
        local now, was = ReadFaction(id), stand.factions[id]
        if now and not (was and was.reaction == now.reaction and was.name == now.name) then
            stand.factions[id], changed = now, true
        end
        stand.tried[id] = nil
    end
    if stand.rankAsked then
        local now = ReadRank()
        if now and now ~= stand.rank then stand.rank, changed = now, true end
        stand.rankTried = nil
    end
    if changed then
        Gear.PlansChanged()
        if ns.Window and ns.Window.Refresh then ns.Window.Refresh() end
    end
    return changed
end
function Gear.StandingMoved(now)
    if now then return Look() end
    if looking or not (next(stand.asked) or stand.rankAsked) then return end
    looking = true
    local C = ns.Compat
    if C and C.After then C.After(1, Look) else Look() end
end

-- The game's own words, in your language and your character's form of them: a standing's
-- ("FACTION_STANDING_LABEL6", Honored) and a PvP rank's ("PVP_RANK_8_1"). Kept once read; nil where
-- the game has none. The English standings are for that alone.
local said = {}
local STANDING_WORDS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local function GameWord(key)
    if said[key] == nil then
        local word
        if GetText then
            local ok, text = pcall(GetText, key, UnitSex and UnitSex("player") or 2)
            if ok and type(text) == "string" and text ~= "" then word = text end
        end
        if not word and type(_G[key]) == "string" and _G[key] ~= "" then word = _G[key] end
        said[key] = word or false
    end
    return said[key] or nil
end
local function StandingWord(reaction)
    return GameWord("FACTION_STANDING_LABEL" .. reaction) or STANDING_WORDS[reaction] or tostring(reaction)
end
-- A rank's word as your side says it, else its number.
local function RankWord(rank)
    local alliance = ns.Compat and ns.Compat.Faction and ns.Compat.Faction() == "Alliance"
    return GameWord("PVP_RANK_" .. (RANK_1 + rank - 1) .. "_" .. (alliance and 1 or 0)) or tostring(rank)
end

-- Whether you have each part of what a piece asks: the standing, then the rank; nil for a part it
-- doesn't ask, or the game hasn't answered for.
local function Has(need)
    local hasStanding, hasRank
    if need.faction then
        local f = Faction(need.faction)
        if f then hasStanding = f.reaction - 1 >= need.standing end
    end
    if need.rank then
        local rank = Rank()
        if rank then hasRank = rank >= need.rank end
    end
    return hasStanding, hasRank
end

-- Whether a piece (an entry, or its ID) asks a standing or a PvP rank the game says you don't have:
-- one you can't get now. False for one that asks nothing, or what the game hasn't answered for yet.
function Gear.OutOfReach(e)
    local id = type(e) == "table" and e.id or e
    -- Or a profession, or a profession's skill, you don't have (Gear.HasSkillFor).
    if Gear.HasSkillFor(id) == false then return true end
    local need = Gear.Requires(id)
    if not need then return false end
    local hasStanding, hasRank = Has(need)
    return hasStanding == false or hasRank == false
end

-- What a piece out of your reach lacks: "standing", "rank", or "both" where it asks both and you have
-- neither. Nil for one that asks nothing, one you have, or one the game hasn't answered for.
-- "skill" where it's a profession's skill alone, "more" where that and a standing or a rank.
function Gear.Lacks(e)
    local id = type(e) == "table" and e.id or e
    local need = Gear.Requires(id)
    local hasStanding, hasRank
    if need then hasStanding, hasRank = Has(need) end
    if Gear.HasSkillFor(id) == false then
        return (hasStanding == false or hasRank == false) and "more" or "skill"
    end
    if not need then return nil end
    if hasStanding == false and hasRank == false then return "both" end
    if hasStanding == false then return "standing" end
    if hasRank == false then return "rank" end
    return nil
end

-- What a piece asks, as its line in the Gear plan says it, and whether you have it: "Honored with
-- Silverwing Sentinels", true; "Honored with Stormpike Guard", false (the line puts "Needs" before
-- it); "PvP rank Master Sergeant". The part you don't have, where there's one; a faction the game
-- gives no name for, its standing alone. Nil for a piece that asks nothing, and for one the game
-- hasn't answered for: then its line reads as before, with nothing said either way.
-- A profession's skill you don't have: "Engineering 300", false, and "skill" third (its line says "needs
-- Engineering 300"); one you have says nothing here, its line saying the profession already.
function Gear.NeedText(id)
    if Gear.HasSkillFor(id) == false then
        local skill = Gear.SkillOf(id)
        return skill.name .. " " .. skill.skill, false, "skill"
    end
    local need = Gear.Requires(id)
    if not need then return nil end
    local hasStanding, hasRank = Has(need)
    local standing, rank
    if need.faction then
        local f = Faction(need.faction)
        local word = StandingWord(need.standing + 1)
        standing = (f and f.name) and (word .. " with " .. f.name) or word
    end
    if need.rank then rank = "PvP rank " .. RankWord(need.rank) end
    if hasStanding == false then return standing, false end
    if hasRank == false then return rank, false end
    if (need.faction and hasStanding == nil) or (need.rank and hasRank == nil) then return nil end
    return standing or rank, true
end

-- Where you stand against what a piece asks, for its tooltip, when you don't have it: "Not yet:
-- you're Friendly with Stormpike Guard", "Not yet: your highest PvP rank is Sergeant", "Not yet: you
-- have no PvP rank". Nil when you have it, it asks nothing, or the game can't say.
-- "Not yet: your Engineering is 250", "Not yet: you don't have Engineering", for a profession's skill.
function Gear.StandText(id)
    local has, why = Gear.HasSkillFor(id)
    if has == false then
        local skill = Gear.SkillOf(id)
        if why == "none" then return "Not yet: you don't have " .. skill.name end
        return "Not yet: your " .. skill.name .. " is " .. ((Gear.MySkills() or {})[skill.line] or 0)
    end
    local need = Gear.Requires(id)
    if not need then return nil end
    local hasStanding, hasRank = Has(need)
    if hasStanding == false then
        local f = Faction(need.faction)
        return "Not yet: you're " .. StandingWord(f.reaction) .. (f.name and (" with " .. f.name) or "")
    end
    if hasRank == false then
        local rank = Rank()
        return rank > 0 and ("Not yet: your highest PvP rank is " .. RankWord(rank)) or "Not yet: you have no PvP rank"
    end
    return nil
end

function Gear.Candidates(slot, level, classFile, classID, side)
    local data = ns.GearData
    local out = {}
    if not data then return out end
    local types = slot.types
    -- Once you dual wield, a one-handed weapon fits your off hand too.
    if slot.key == "off" and Gear.DualWields(classFile, level) then
        types = { 14, 22, 23, 13 }
    end
    for _, invType in ipairs(types) do
        for _, row in ipairs(Near(data, invType, level, classFile, classID, side)) do
            local id, req, ilvl, q, kind, place, at = row[1], row[2], row[3], row[4], row[5], row[6], row[7]
            local need
            if row[8] then
                need = Gear.SkillNeed(tonumber(id))
                if need then at = math.max(tonumber(req), Gear.SkillLevel(need.skill)) end
            end
            -- One that needs a profession you don't have (Bloodvine Goggles: Engineering) isn't offered at all.
            local _, why = Gear.HasSkillFor(tonumber(id))
            if why ~= "none" and at >= level - Gear.BELOW and at <= level + Gear.ABOVE
                and (kind ~= "2" or not Gear.RewardTaken(tonumber(id))) then
                local e = Gear.Entry(data, id, req, ilvl, invType, q, kind, place)
                e.needs = need or nil
                e.lighter = row[9]
                if not Gear.NotYet(e) then out[#out + 1] = e end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- A slot's plan: what you wear there and the items that would be better,
-- best first. Items whose stats haven't loaded yet can't be weighed: they're
-- kept apart (`unloaded`), listed after the rest until they come.
---------------------------------------------------------------------------
local function SideNumber()
    local faction = ns.Compat.Faction()
    return faction == "Alliance" and 1 or faction == "Horde" and 2 or 0
end

-- The game's own picture of an empty place, the character pane's (a grey head, a ring), for a slot's
-- place `equip`: the second of a pair is "Finger1Slot", the first "Finger0Slot". The function is
-- looked for first and then called, as `X and f(...)` would keep only its first value.
function Gear.EmptyPicture(slot, equip)
    if not GetInventorySlotInfo then return nil end
    local name = slot.empty
    if #slot.equip > 1 and equip == slot.equip[2] then name = name:gsub("0Slot$", "1Slot") end
    local _, texture = GetInventorySlotInfo(name)
    return texture
end

-- The two-hander in your main hand, when that's what is there: its link.
function Gear.TwoHander()
    local link = GetInventoryItemLink and GetInventoryItemLink("player", 16)
    if not link then return nil end
    -- The game's quick lookup first: it answers at once for any item,
    -- where the full one can come back empty until the item has loaded.
    local quick = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local equipLoc = quick and select(4, quick(link))
    if not equipLoc then
        local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        equipLoc = info and select(9, info(link))
    end
    return equipLoc == "INVTYPE_2HWEAPON" and link or nil
end

-- Whether a piece is better for you than what you wear where it goes: true (then its gain) or
-- false, or nil when that can't be told (it isn't worn, the game hasn't loaded it, or your spec has
-- no weights). For a dungeon's loot, which has the item's slot, class and subclass from the game. A
-- ring or trinket is measured against the weaker of your two, a two-hander against both hands (it
-- takes the off hand too), and a one-hander once you dual wield in whichever hand it does best in.
--
-- It's the Gear plan's answer: better when it scores more than what you wear, however little, and
-- then how much, as a share of all you wear's score (Gear.WornTotal), so the dungeon guide can say
-- "+16% for you" and a hair-thin upgrade reads as one. It was a share of the one piece it replaces,
-- and a hunter's two-hander, which counts only for its stats, made a polearm "+474%". Before, it
-- had to be a quarter of the best upgrade you could get, which hid a feral druid's Swine Fists, 22%
-- over his gloves; before that, any gain, which called a hunter's Strength legs "better" with
-- nothing to say by how little.
--
-- A dungeon's list asks this of every piece, and working a slot's plan out is most of what a
-- boss list takes to paint, so the plan is kept until something it's worked out from changes
-- (Gear.PlansChanged: your gear, bags, level, talents, skills, quests, spec, weights or stars),
-- for ten minutes at most. A plan still waiting on items the game hasn't sent is worked out
-- again once one of them has come, or when they can be asked for again (RETRY seconds on): made
-- again on every paint meanwhile, it came out the same and was most of a boss list's paint (9 ms
-- of 15, 28 at worst). And one asked for `lazy` (Gear.Better, for a boss list) isn't made again in
-- the asking at all: the plan as it stands is given, and the waiting ones are made again behind,
-- a slot at a time (Gear.Refill). Made in the paint when due, they were still 15 ms of it for the
-- ten seconds or so the game takes to send an item or never send it.
--
-- Your bags change with every thing looted, and a plan reads only the pieces in them you could
-- wear. So a bag change is only noted (Gear.bagsMoved), and the next plan asked for reads the
-- bags once: the plans go only when the wearable pieces there aren't the ones they were. Thrown
-- away on every bag change, the plans were rarely there for a boss list to use: its upgrade
-- checks took 14 ms of a paint, 33 at worst.
--
-- The Gear plan page asks for its plans here too, one for each place (`only`): a ring or a
-- trinket is measured against the one in that place, so each of a pair's places has a plan of its
-- own, kept beside the slot's (which measures against the weaker of the two). A slot with one
-- place shares the slot's. Kept for the level they were made at too: the level-up event can come
-- before the game gives the new level.
Gear.planStamp = 0
function Gear.PlansChanged() Gear.planStamp = Gear.planStamp + 1 end
-- The stamp, for whatever keeps something on it (the gear goal's cards and estimates, what you
-- wear's total): with the Gear plan off, reading it is an ask (Gear.Asked), so the next change of
-- gear, level or quest moves it and what was kept on it is worked out again.
function Gear.Stamp()
    if not Gear.running then Gear.Asked() end
    return Gear.planStamp
end
local PLAN_KEEP = 600
Gear.RETRY = RETRY
-- The plans kept now, with the moment: a fresh set when what they're made from has changed.
local function KeptNow()
    if not Gear.running then Gear.Asked() end
    if Gear.bagsMoved then
        Gear.bagsMoved = nil
        local wearable = Gear.BagsWearable()
        if wearable ~= Gear.bagsWearable then
            Gear.bagsWearable = wearable
            Gear.PlansChanged()
        end
    end
    local now = GetTime and GetTime()
    local level = Gear.Level()
    local kept = Gear.slotPlans
    if not (kept and now and kept.at and kept.stamp == Gear.planStamp and kept.level == level and now - kept.at < PLAN_KEEP) then
        kept = { at = now, stamp = Gear.planStamp, level = level }
        Gear.slotPlans = kept
    end
    return kept, now
end
-- A place's plan's name among the kept ones: the slot's own, or one place of a pair's.
local function PlaceKey(slot, only)
    if only and #slot.equip < 2 then only = nil end
    return only and (slot.key .. ":" .. only) or slot.key, only
end
-- Whether one of the items a plan gave up on (`gaveUp`) has come since it was made. Looked at once
-- for each new arrival.
local function CameBack(plan)
    if not plan.gaveUp or plan.arrived == Gear.arrived or plan.lookedAt == Gear.arrived then return false end
    for _, id in ipairs(plan.gaveUp) do
        if Gear.CameAfter(id, plan.arrived) then return true end
    end
    plan.lookedAt = Gear.arrived
    return false
end
-- Whether a kept plan is to be made again: it's waiting on items, and one of them has come or
-- they can be asked for again; or an item it gave up on has come after all.
local function Due(plan, now)
    if plan.madeAt == now then return false end
    if (plan.waiting or 0) > 0 then
        return plan.arrived ~= Gear.arrived or not (now and plan.madeAt) or now - plan.madeAt >= RETRY
    end
    return CameBack(plan)
end

-- A place's plan as it's kept, making nothing: nil when there's none yet, and true beside it when
-- it's to be made again. For a page that works its places out a few a frame.
function Gear.KeptPlan(slot, only)
    local kept, now = KeptNow()
    local plan = kept[(PlaceKey(slot, only))]
    if not plan then return nil end
    return plan, Due(plan, now)
end

-- What a place shows before its plan is made: what you wear there, and still checking; the off
-- hand under a two-hander, that it's taken, as its plan will say.
function Gear.Pending(slot, only)
    if slot.key == "off" then
        local both = Gear.TwoHander()
        if both then return { worn = { stats = {}, score = 0 }, options = {}, waiting = 0, twoHand = both, pending = true } end
    end
    local equip = only or slot.equip[1]
    local link = GetInventoryItemLink and GetInventoryItemLink("player", equip)
    return { worn = { link = link, equip = equip, stats = {}, score = 0 }, options = {}, waiting = 1, pending = true }
end

-- Every plan worth keeping ahead: each slot's (for tooltips and the dungeon guide), and each place
-- of a pair's (for the Gear plan's lines). { slot, only } each, in the slots' order. Made once for the slots.
local places
function Gear.Places()
    if places and places.from == Gear.SLOTS then return places end
    places = { from = Gear.SLOTS }
    for _, slot in ipairs(Gear.SLOTS) do
        places[#places + 1] = { slot = slot }
        if #slot.equip > 1 then
            for _, equip in ipairs(slot.equip) do places[#places + 1] = { slot = slot, only = equip } end
        end
    end
    return places
end

-- A plan can be put down part made and gone on with in a later frame: one in one go is a dozen
-- milliseconds, and a first open or the filling ahead makes thirty. The plans part made are kept by
-- place for as long as the kept plans they'll join are (`from`): a change to anything a plan is
-- worked out from drops them with those, so none goes on from what it read before the change.
local planJobs = {}
-- How many milliseconds of a frame the filling ahead gives a plan, the page's own measure.
local PLAN_MS = 6
Gear.PLAN_MS = PLAN_MS
-- When the plan being gone on with is to be put down (a debugprofilestop() reading).
local restUntil = math.huge
-- Handed to Gear.Plan, which calls it between pieces of its work: once the time given is up the
-- plan is put down here, and picks up from here when it's gone on with. Gives how long it was
-- away, so the plan's own timings leave that out.
local function Rest()
    local now = debugprofilestop()
    if now < restUntil then return 0 end
    coroutine.yield()
    return debugprofilestop() - now
end

-- With `ms`, at most about that many milliseconds go on the plan now: one that isn't made within
-- them is put down, and the plan as kept (an older one still waiting on items, or nil) comes back
-- with true beside it; the next ask goes on with it. Asked with no `ms`, a plan is made in the
-- asking, one part made finished there.
function Gear.SlotPlan(slot, lazy, only, ms)
    local kept, now = KeptNow()
    local key
    key, only = PlaceKey(slot, only)
    local plan = kept[key]
    local why
    if plan and Due(plan, now) then
        if lazy and Gear.Refill() then return plan end
        plan, why = nil, "waiting"
    end
    if not plan then
        -- How long plans made anew took and why, for whoever asks (the dungeon guide's paint,
        -- which empties Gear.made first): /jsal perf can then say a slow paint was this. "first"
        -- is a slot's first plan since the game loaded, "changed" one after something it's worked
        -- out from changed, "waiting" one made again for items still to come.
        local started = debugprofilestop()
        Gear.everMade = Gear.everMade or {}
        Gear.made = Gear.made or {}
        why = why or (Gear.everMade[key] and "changed" or "first")
        if planJobs.from ~= kept then planJobs = { from = kept } end
        local job = planJobs[key]
        if ms and not job then
            -- What had arrived when it was begun: an item that comes while it's part made may
            -- have been passed over already, so the plan counts as made before it came.
            job = { run = coroutine.create(Gear.Plan), arrived = Gear.arrived, why = why }
            planJobs[key] = job
        end
        local arrived = Gear.arrived
        if job then
            restUntil = ms and (started + ms) or math.huge
            local ok, made = coroutine.resume(job.run, slot, nil, only, Rest)
            restUntil = math.huge
            why = job.why
            Gear.made[why] = (Gear.made[why] or 0) + debugprofilestop() - started
            if not ok then
                planJobs[key] = nil
                error(made, 0)
            end
            if coroutine.status(job.run) ~= "dead" then return kept[key], true end
            planJobs[key] = nil
            plan, arrived = made, job.arrived
        else
            plan = Gear.Plan(slot, nil, only)
            Gear.made[why] = (Gear.made[why] or 0) + debugprofilestop() - started
        end
        plan.madeAt, plan.arrived = now, arrived
        plan.slot, plan.only = slot, only
        kept[key] = plan
        Gear.everMade[key] = true
    end
    return plan
end

-- What all you wear scores for a spec's weights: each slot's piece, each ring and trinket, its
-- weapon damage for where it goes. Kept as the slots' plans are: until something they're worked
-- out from changes, ten minutes at most. (It was kept for the one paint, and reading nineteen
-- pieces' stats again was part of every boss list's paint.) One made while a piece you wear
-- hadn't loaded is short of that piece, and is kept for the one moment only.
function Gear.WornTotal(weights)
    if not weights then return 0 end
    local now, stamp = GetTime and GetTime(), Gear.Stamp()
    local kept = Gear.wornTotal
    if kept and now and kept.at and kept.weights == weights
        and (kept.at == now or (not kept.short and kept.stamp == stamp and now - kept.at < PLAN_KEEP)) then
        return kept.total
    end
    local total, short = 0, false
    for _, slot in ipairs(Gear.SLOTS) do
        for _, equip in ipairs(slot.equip) do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", equip)
            local stats = link and Stats(link)
            if stats then total = total + (Gear.Score(stats, weights, slot.dps) or 0) end
            if link and not stats then short = true end
        end
    end
    Gear.wornTotal = { at = now, stamp = stamp, weights = weights, total = total, short = short }
    return total
end

-- Where a piece would go and its stats, for weighing it against what you wear there: false when
-- it isn't for you there (your class can't wear it, the off hand under a two-hander, or it's what
-- you wear), nil when that can't be told or it isn't loaded. Gear.Better and Gear.Uncounted both
-- start here, so they weigh the same pieces. The third value is the off hand, for a one-hander
-- once you dual wield (Gear.SlotsOf) and not under a two-hander: it's weighed there too.
local function Placed(id, equipLoc, classID, subclassID, quiet)
    local invType = Gear.INVTYPE[equipLoc or ""]
    local slots = invType and Gear.SlotsOf(invType) or {}
    local slot, other = slots[1], slots[2]
    if not slot then return nil end
    local classFile, level = ClassFile(), Gear.Level()
    if Gear.ForClass(classFile, level, classID, subclassID, invType) == false
        and not Gear.CanWear(classFile, level, classID, subclassID) then return false end
    -- Nor is a piece that needs a profession, or a profession's skill, you don't have.
    if Gear.HasSkillFor(id) == false then return false end
    -- Nothing goes in the off hand under a two-hander.
    if slot.key == "off" and Gear.TwoHander() then return false end
    if other and Gear.TwoHander() then other = nil end
    local weights = Gear.Weights()
    local stats = weights and Stats(id, quiet)
    if not stats then return nil end
    for _, s in ipairs(slots) do
        for _, equip in ipairs(s.equip) do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", equip)
            if link and tonumber(link:match("item:(%d+)")) == id then return false end
        end
    end
    return slot, stats, other
end

-- A piece weighed where it goes (Placed), by the slot's plan: whether it's better, its share, and
-- the slot and plan that say so. A one-hander once you dual wield is weighed in both hands and the
-- hand it does best in answers: better there before not, then the bigger share (a piece no worse
-- than one hand's before one worse than the other's).
local function Weighed(id, equipLoc, classID, subclassID, quiet)
    local slot, stats, other = Placed(id, equipLoc, classID, subclassID, quiet)
    if not slot then return slot end
    local kind = Gear.INVTYPE[equipLoc or ""]
    local plan = Gear.SlotPlan(slot, true)
    local better, share = false, nil
    if plan.Would then better, share = plan.Would(stats, kind) end
    local offPlan = other and Gear.SlotPlan(other, true)
    if offPlan and offPlan.Would then
        local b, s = offPlan.Would(stats, kind)
        if (b and not better) or (b == better and (s or 0) > (share or 0)) then
            slot, plan, better, share = other, offPlan, b, s
        end
    end
    return better, share, slot, plan, stats
end

-- The third value is the slot that answered (for a one-hander once you dual wield, the hand it
-- does best in), for Gear.ItemShare to find the plan's own row there.
function Gear.Better(id, equipLoc, classID, subclassID, quiet)
    local better, share, slot = Weighed(id, equipLoc, classID, subclassID, quiet)
    return better, share, slot
end

-- The stats a piece gains over what you wear, as keys, when every one of them is a stat your
-- spec's weights give nothing and it loses none: a shield with more armor for an Arms warrior.
-- Weighed against the same piece you wear as Gear.Better weighs it, so it can never be a piece
-- the marks call better or worse. Nil for any other piece, and while one isn't loaded.
function Gear.Uncounted(id, equipLoc, classID, subclassID, quiet)
    local _, _, slot, plan, stats = Weighed(id, equipLoc, classID, subclassID, quiet)
    if not slot then return nil end
    return plan.Uncounted and plan.Uncounted(stats, Gear.INVTYPE[equipLoc or ""]) or nil
end

-- Whether a piece is better than what you wear, and its share, as its Gear plan row says it: the
-- plan's own row where it has one, else Gear.Better. Nil while the item isn't loaded. The item's
-- tooltip and the quest reward arrows both read this, so a reward's arrow and its tooltip's
-- number can't disagree.
function Gear.ItemShare(id, equipLoc, classID, subclassID, quiet)
    local better, share, slot = Gear.Better(id, equipLoc, classID, subclassID, quiet)
    if better == nil then return nil end
    slot = slot or Gear.SlotOf(Gear.INVTYPE[equipLoc or ""] or 0)
    local plan = slot and Gear.SlotPlan(slot, true)
    for _, o in ipairs(plan and plan.options or {}) do
        if o.id == id then return o.better, o.share end
    end
    return better, share
end

-- The pieces in your bags that go in a slot and that you can wear: their
-- item IDs. A piece you took off, or a quest's reward you've had, is in no
-- list of upgrades to go and get, but it's the easiest one to put on. The
-- bags' wearable pieces, read once for a pass (the same moment) rather
-- than for every slot: 17 reads of every bag item a pass, about 15 ms in
-- game.
local bagsAt, bagItems
local function BagItems()
    local now, C = GetTime and GetTime(), ns.Compat
    if bagItems and now and bagsAt == now then return bagItems end
    bagsAt, bagItems = now, {}
    for bag = 0, 4 do
        for i = 1, C.BagSize(bag) do
            local item = C.BagItem(bag, i)
            local id = item and (item.itemID or (item.hyperlink and tonumber(item.hyperlink:match("item:(%d+)"))))
            local info = id and Gear.Info(id)
            local invType = info and Gear.INVTYPE[info.equipLoc or ""]
            if invType then bagItems[#bagItems + 1] = { id = id, info = info, invType = invType } end
        end
    end
    return bagItems
end

-- The wearable pieces in your bags, as one word: their item IDs in order.
function Gear.BagsWearable()
    local C = ns.Compat
    if not (C and C.BagSize and C.BagItem and Gear.Info) then return "" end
    local ids = {}
    for i, b in ipairs(BagItems()) do ids[i] = b.id end
    table.sort(ids)
    return table.concat(ids, " ")
end

-- The second value is each one's inventory type, by ID.
function Gear.Held(slot, classFile, level)
    local out, types, C = {}, {}, ns.Compat
    if not (C and C.BagSize and C.BagItem and Gear.Info) then return out, types end
    for _, b in ipairs(BagItems()) do
        local info, invType = b.info, b.invType
        if Fits(slot, invType, classFile, level)
            and (Gear.ForClass(classFile, level, info.classID, info.subclassID, invType) ~= false
                 or Gear.CanWear(classFile, level, info.classID, info.subclassID)) then
            out[#out + 1] = b.id
            types[b.id] = invType
        end
    end
    return out, types
end

-- How long each part of the plans took in one pass, added up over the slots,
-- for /jsal perf (the page clears it before a pass and reads it after). In
-- game a pass took up to 63 ms where the same work takes 9 ms on a stand-in,
-- so the parts are timed where they run.
Gear.spent = {}
local function Spent(part, started)
    local now = debugprofilestop()
    Gear.spent[part] = (Gear.spent[part] or 0) + now - started
    return now
end

-- `rest`, where given, is called between pieces of the work (after the items near your level are
-- listed, before each one is read and scored, before each upgrade's source is looked up): it may
-- put the plan down there until a later frame (Gear.SlotPlan's `ms`), and gives the milliseconds
-- it was away. The plan comes out the same either way.
function Gear.Plan(slot, spec, only, rest)
    -- With a two-hander in the main hand, nothing can go in the off hand,
    -- so nothing is better for it: the plan read the hand as empty and
    -- offered every off-hand piece as an upgrade. `twoHand` is the
    -- two-hander's link.
    if slot.key == "off" then
        local both = Gear.TwoHander()
        if both then return { worn = { stats = {}, score = 0 }, options = {}, waiting = 0, twoHand = both } end
    end
    local t = debugprofilestop()
    local weights = Gear.Weights(spec)
    local level = Gear.Level()
    local _, classFile, classID = UnitClass("player")
    -- What you wear: for rings and trinkets, the weaker of the two, as an
    -- upgrade replaces that one; or the one place asked for (`only`), when
    -- the page gives each ring and trinket its own row.
    local worn
    for _, equip in ipairs(only and { only } or slot.equip) do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", equip)
        local stats = link and Stats(link) or {}
        local score = link and Gear.Score(stats, weights, slot.dps) or 0
        if not worn or score < worn.score then worn = { link = link, equip = equip, stats = stats, score = score or 0 } end
    end
    local wornID = worn.link and tonumber(worn.link:match("item:(%d+)"))
    -- A two-hander takes the off hand too, so in the main hand it's weighed against what you wear in
    -- both: one that beats your one-hander but not it and your shield together is no upgrade. `Bar`
    -- is the score a piece of an inventory type must beat here.
    local offLink = slot.key == "main" and GetInventoryItemLink and GetInventoryItemLink("player", 17) or nil
    local offScore = offLink and Gear.Score(Stats(offLink) or {}, weights, "oh") or 0
    local function Bar(kind) return kind == 17 and worn.score + offScore or worn.score end
    -- A ring or trinket that can be worn only once, worn in the pair's other place, isn't an
    -- upgrade for this one, nor one that can't be worn beside it (Gear.Clash).
    local otherID
    if only and #slot.equip > 1 then
        for _, equip in ipairs(slot.equip) do
            local link = equip ~= only and GetInventoryItemLink and GetInventoryItemLink("player", equip)
            if link then otherID = tonumber(link:match("item:(%d+)")) end
        end
    end
    t = Spent("weights and what you wear", t)
    local stars, added = Gear.Starred(), Gear.Added()
    local options, waiting, seen, gaveUp, unloaded = {}, 0, {}, {}, {}
    local candidates = Gear.Candidates(slot, level, classFile, classID, SideNumber())
    t = Spent("the items near your level", t)
    if rest then t = t + rest() end
    -- Items you added by hand come in wherever they fit, at any level, even
    -- when they aren't better for this spec.
    for id, a in pairs(added) do
        if Fits(slot, a.t, classFile, level) then
            local c = Gear.Lookup(id) or { id = id, req = a.req or 0, kind = "", place = "", slotType = a.t }
            c.added = true
            candidates[#candidates + 1] = c
        end
    end
    -- What's in your bags that goes here, whatever its level or where it
    -- came from: you can put it on now.
    local held = {}
    local carried, carriedTypes = Gear.Held(slot, classFile, level)
    for _, id in ipairs(carried) do
        if not held[id] then
            held[id] = true
            candidates[#candidates + 1] = Gear.Lookup(id)
                or { id = id, req = 0, kind = "", place = "", slotType = carriedTypes and carriedTypes[id] }
        end
    end
    -- A piece you starred shows in its slot whatever its level, so its star can be taken off there:
    -- the plan's near-level lists leave out one you've outgrown or one far above you. One the gear
    -- data doesn't have isn't one to show (Gear.StarSlotType); its star stays saved.
    for id in pairs(stars) do
        local kind = Gear.StarSlotType(id)
        if kind and Fits(slot, kind, classFile, level) and not added[id] then
            candidates[#candidates + 1] = Gear.Lookup(id)
        end
    end
    t = Spent("your bags and added items", t)
    if rest then t = t + rest() end
    -- Any piece that scores more than what you wear is an upgrade, however little; its gain says
    -- how much ("+24% for you"), so a hair-thin one reads as one. Still left out, once anything
    -- adds what your spec wants most: a piece that only wins on Stamina or on what your spec barely
    -- values (Spell Power for a hunter). A main stat is one your spec weighs at least as much as
    -- Stamina and more than a twentieth of its top stat, or weapon damage. The top stat is a
    -- point's: crit, hit and the like are weighed per 1%, a dozen times a point's, and set the bar
    -- so high that a hunter's Attack Power wasn't a main stat.
    -- A tank's top stat is Stamina itself (Protection's weights): then Stamina is a main stat and
    -- the bar is a twentieth of it, so Defense, Block Value, Agility and armor count too. Held to
    -- the bar above, a tank's only main stats would be crit, dodge and the other ratings, and a
    -- Stamina, armor and Defense helm (Gyth's Skull) would be left out once another helm had dodge.
    local staWeight = weights and weights.stats.ITEM_MOD_STAMINA_SHORT or 0
    local top = 0
    for key, v in pairs(weights and weights.stats or {}) do
        if not PER_PERCENT[key] then top = math.max(top, v) end
    end
    local tank = staWeight > 0 and staWeight >= top
    local floor = tank and top * 0.05 or math.max(staWeight, top * 0.05)
    local function Main(stats)
        if not weights then return true end
        for key, value in pairs(stats) do
            if value > 0 and (tank or key ~= "ITEM_MOD_STAMINA_SHORT") then
                if key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then
                    if slot.dps and (weights.dps[slot.dps] or 0) > 0 then return true end
                elseif Weight(key, weights) >= floor and Weight(key, weights) > 0 then
                    return true
                end
            end
        end
        return false
    end
    -- Whether the spec weighs what a held-in-off-hand piece (an orb, a scepter) is for: Intellect,
    -- Spirit or spell power, as a main stat. One the game lists no stats for can't be weighed, so
    -- it's offered only to a spec that does; to the rest only when starred or in your bags.
    local casts = Main(CASTS)
    local asking = 0
    local changesFrom = { worn = worn.stats, weights = weights, dps = slot.dps }
    -- A two-hander's "+N" is against both hands too, as its share is (and the star's line,
    -- Gear.StarGains): the off hand's stats are lost with it, not its weapon damage.
    local changesFrom2H = changesFrom
    local offStats = offScore > 0 and Stats(offLink)
    if offStats then
        local both = {}
        for key, value in pairs(worn.stats or {}) do both[key] = value end
        for key, value in pairs(offStats) do
            if key ~= "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then both[key] = (both[key] or 0) + value end
        end
        changesFrom2H = { worn = both, weights = weights, dps = slot.dps }
    end
    for _, c in ipairs(candidates) do
        if rest then t = t + rest() end
        if c.id ~= wornID and not (otherID and Gear.Clash(c.id, otherID)) and not seen[c.id] then
            seen[c.id] = true
            c.held = held[c.id] or nil
            -- One you added counts as added wherever it comes first: the plan's own copy, no
            -- better than yours, was dropped, and the added one skipped as already seen.
            if added[c.id] then c.added = true end
            local s0 = debugprofilestop()
            local stats = Stats(c.id)
            asking = asking + debugprofilestop() - s0
            -- One the game lists no stats for (Gear.NoStats) can't be weighed: listed as not in, its stats
            -- unknown, not weighed as nothing and dropped.
            local unknown = stats ~= nil and next(stats) == nil and not c.added
            c.noStats = unknown or nil
            -- One the game never sent, given up on, isn't waited for, and isn't listed: there's no
            -- getting what the game won't send. It's still kept (`gaveUp`), so should it come after
            -- all, the plan is made again (Due) and it's listed then. One you starred, added or carry
            -- stays, its row saying the game hasn't sent it, so its star can still be taken off.
            c.gaveUp = (not stats and Gear.GivenUp(c.id)) or nil
            if not stats or unknown then
                if not unknown then
                    if c.gaveUp then gaveUp[#gaveUp + 1] = c.id else waiting = waiting + 1 end
                end
                -- Still a piece for the slot, by GearData (its level and where it's from): listed, with no
                -- gain, its name "..." till it's in. Left out, a piece whose stats the game was slow to
                -- send was missing from the slot's list with nothing to say it was there.
                -- One the game says it has none of isn't one to get, nor one with no stats held in the
                -- off hand for a spec that doesn't cast (see `casts`). One you starred, added or carry
                -- stays even so: Home counts its star, and here is where it can be taken off.
                local offered = not unknown or casts or c.slotType ~= 23 or stars[c.id] or held[c.id]
                local mine = stars[c.id] or held[c.id] or c.added
                local lost = c.gaveUp and not mine
                if offered and not lost and (unknown or mine or not Gear.Refused(c.id)) then
                    c.unloaded = true
                    c.soon = (c.req or 0) > level
                    c.starred = stars[c.id] == true
                    c.outgrown = c.starred and Gear.LevelOf(c.req, c.ilvl) < level - Gear.BELOW or nil
                    if c.added and c.kind == "" then c.kind = "Added by you" end
                    unloaded[#unloaded + 1] = c
                end
            else
                local score = Gear.Score(stats, weights, slot.dps) or 0
                local bar = Bar(c.slotType)
                if c.added or stars[c.id] or score > bar + 0.01 then
                    c.score, c.stats = score, stats
                    c.better = score > bar + 0.01
                    c.changesFrom = c.slotType == 17 and changesFrom2H or changesFrom
                    setmetatable(c, LAZY_CHANGES)
                    c.soon = (c.req or 0) > level
                    c.starred = stars[c.id] == true
                    -- A star on a piece well below your level, or worse than what you wear, reads outgrown.
                    c.outgrown = c.starred and (not c.better or Gear.LevelOf(c.req, c.ilvl) < level - Gear.BELOW) or nil
                    if c.added and c.kind == "" then c.kind = "Added by you" end
                    options[#options + 1] = c
                end
            end
        end
    end
    Gear.spent["item stats"] = (Gear.spent["item stats"] or 0) + asking
    t = Spent("scoring", t + asking)
    local anyMain = false
    -- How much better each is, as a share of all you wear's score: what the dungeon guide calls
    -- "+16% for you". None for a piece that isn't better (one you added), or when nothing you wear
    -- counts.
    local total = Gear.WornTotal(weights)
    for _, o in ipairs(options) do
        if rest then t = t + rest() end
        o.unknown = Gear.Source(o) == ""
        -- One in your bags is had already, wherever it drops.
        o.raid = not o.held and Gear.InRaids(o) or nil
        o.cant = not o.held and Gear.CantGet(o) or nil
        -- What it asks (a standing, a PvP rank), in the words its line says, and whether that's out of
        -- your reach now: such a piece stays in the list, marked, after all you can get (`unmet`).
        o.need, o.needMet, o.needKind = Gear.NeedText(o.id)
        o.unmet = not o.held and Gear.OutOfReach(o) or nil
        o.lacks = o.unmet and Gear.Lacks(o) or nil
        anyMain = anyMain or Main(o.stats)
        local bar = Bar(o.slotType)
        o.share = (total > 0 and o.score > bar + 0.01) and (o.score - bar) / total or nil
    end
    -- Whether a piece with these stats is an upgrade, then its gain as a share of all you wear's
    -- score (nil when you wear nothing that counts): for a dungeon's loot, which may not be in the
    -- plan's own lists of items. (See Gear.Better.)
    -- When it scores under what you wear, how much worse comes back with the
    -- no, as a share below nothing: for a piece you starred that what you
    -- wear has since passed. `kind`, its inventory type where known: a
    -- two-hander is weighed against both hands (Bar).
    local function Would(stats, kind)
        local gain = (Gear.Score(stats, weights, slot.dps) or 0) - Bar(kind)
        if gain <= 0.01 or not (Main(stats) or not anyMain) then
            if gain < -0.01 then
                local total = Gear.WornTotal(weights)
                return false, total > 0 and gain / total or nil
            end
            return false
        end
        local total = Gear.WornTotal(weights)
        return true, total > 0 and gain / total or nil
    end
    -- What a piece with these stats gains over what you wear in stats your spec's weights give
    -- nothing, as their keys, when that's all that changes: it loses nothing and gains no stat the
    -- weights count at all, however little. Such a piece scores the same as what you wear, so
    -- Would says it isn't better, and it isn't worse either. Nil for any other piece, and for a
    -- two-hander while you wear something in the off hand: it loses that.
    local function Uncounted(stats, kind)
        if not (weights and stats) or (kind == 17 and offLink) then return nil end
        local keys, gained = {}, {}
        for key in pairs(stats) do keys[key] = true end
        for key in pairs(worn.stats) do keys[key] = true end
        for key in pairs(keys) do
            local diff = (stats[key] or 0) - (worn.stats[key] or 0)
            if diff < 0 then return nil end
            if diff > 0 then
                if Weight(key, weights, slot.dps) ~= 0 then return nil end
                gained[#gained + 1] = key
            end
        end
        if not gained[1] then return nil end
        table.sort(gained)
        return gained
    end
    local kept = {}
    for _, o in ipairs(options) do
        if o.starred or o.held or o.added or Main(o.stats) or not anyMain then kept[#kept + 1] = o end
    end
    options = kept
    -- One you can go and get now comes before one you can't yet: above your
    -- level, or with no source known (about one item in seven on Wowhead's
    -- lists has none, Forever's new ones among them). Such a piece headed a
    -- slot as its best upgrade with nowhere to send you.
    local function Later(o) return (o.soon or o.unknown) and true or false end
    table.sort(options, function(a, b)
        if a.starred ~= b.starred then return a.starred end
        -- A piece in your bags comes next: nothing is nearer.
        if (a.held or false) ~= (b.held or false) then return a.held == true end
        -- One that asks a standing or a PvP rank you don't have comes after everything you can get.
        if (a.unmet or false) ~= (b.unmet or false) then return not a.unmet end
        if Later(a) ~= Later(b) then return not Later(a) end
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
    end)
    -- The pieces not in yet: the nearest your level first, as their level is all that's known of them.
    table.sort(unloaded, function(a, b)
        if a.starred ~= b.starred then return a.starred end
        local da, db = math.abs((a.req or 0) - level), math.abs((b.req or 0) - level)
        if da ~= db then return da < db end
        return a.id < b.id
    end)
    Spent("sources and sorting", t)
    return { worn = worn, options = options, waiting = waiting, gaveUp = gaveUp[1] and gaveUp or nil, Would = Would,
             Uncounted = Uncounted, unloaded = unloaded }
end

---------------------------------------------------------------------------
-- Stars: the items you want, kept per character. Items you add by hand are
-- starred too, and kept with their slot: { [item ID] = { t = inventory
-- type, req = required level } }. Unstarring one you added removes it.
---------------------------------------------------------------------------
function Gear.Starred()
    if not ns.char then return {} end
    ns.char.gearStars = type(ns.char.gearStars) == "table" and ns.char.gearStars or {}
    return ns.char.gearStars
end

-- The inventory type of a starred item the plan can show: the one you added it as, else GearData's;
-- nil for a star on an item neither knows (it stays saved, but there's nothing to list or count).
function Gear.StarSlotType(id)
    local added = Gear.Added()[id]
    local kind = added and added.t
    if not kind then
        local known = Gear.Lookup(id)
        kind = known and known.slotType
    end
    return kind and Gear.SlotOf(kind) and kind or nil
end

-- How many stars the Gear plan shows in its slots, as Home's card counts them.
function Gear.StarsShown()
    local n = 0
    for id in pairs(Gear.Starred()) do
        if Gear.StarSlotType(id) then n = n + 1 end
    end
    return n
end

function Gear.Added()
    if not ns.char then return {} end
    ns.char.gearAdded = type(ns.char.gearAdded) == "table" and ns.char.gearAdded or {}
    return ns.char.gearAdded
end

-- Repaints whatever shows stars (the gear plan, the dungeon guide).
local function StarsChanged()
    Gear.PlansChanged()
    if ns.Window and ns.Window.Refresh then ns.Window.Refresh() end
end

function Gear.ToggleStar(id)
    if not ns.char then return end
    local stars = Gear.Starred()
    stars[id] = (not stars[id]) or nil
    if not stars[id] then Gear.Added()[id] = nil end
    StarsChanged()
end

function Gear.Unstar(id)
    Gear.Starred()[id] = nil
    Gear.Added()[id] = nil
    StarsChanged()
end

ns.Command("gear", function() if ns.Window then ns.Window.Open("gear") end end)

---------------------------------------------------------------------------
-- A button beside the game's character pane (C) that opens the gear plan:
-- jsal.ui's shield in a square, just outside the pane's right edge, on its
-- Character tab only.
---------------------------------------------------------------------------
local button
local function Button()
    local pane = PaperDollFrame or CharacterFrame
    if button or not (pane and CharacterFrame) then return button end
    local Style = ns.Style
    button = CreateFrame("Button", "jsalUIGearPlanButton", pane)
    button:SetSize(34, 34)
    button:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 4, -36)
    Style.Fill(button, "window")
    local edges = Style.Border(button, "lineStrong")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexture("Interface\\AddOns\\jsalUI\\Media\\Icons\\gear")
    button:SetScript("OnClick", Guard(function() if ns.Window then ns.Window.Open("gear") end end))
    button:SetScript("OnEnter", Guard(function(self)
        Style.SetBorder(edges, "gold")
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Gear plan")
        GameTooltip:AddLine("Your best upgrades near your level, and where to get them.", 1, 1, 1, true)
        GameTooltip:Show()
    end))
    button:SetScript("OnLeave", Guard(function()
        Style.SetBorder(edges, "lineStrong")
        GameTooltip:Hide()
    end))
    return button
end
Gear.CharacterButton = Button

-- The lists the Gear plan keeps (the items near your level, and their stats) are too slow to
-- fill in the one frame of its first open after logging in or a level up. So they're filled
-- ahead, a plan every few frames, starting a while after you log in or level, and waiting out
-- a fight: each slot's (the dungeon guide and tooltips ask for those) and each ring's and
-- trinket's place (the Gear plan's lines). Then the ones still waiting on items the game is
-- sending are made again as the items come (Gear.Refill), so a first open finds them made.
-- The page works out anything still missing, a few places a frame. No plan takes more than
-- PLAN_MS of a frame here: one that needs longer is gone on with frame after frame.
local WARM_AFTER, WARM_STEP = 8, 0.25
local warmRun = 0
function Gear.Warm(after)
    warmRun = warmRun + 1
    local run, i, Compat = warmRun, 1, ns.Compat
    local function Step()
        if run ~= warmRun or not Gear.running then return end
        if Compat.InCombat() then return Compat.After(5, Step) end
        local place = Gear.Places()[i]
        if not place then
            Gear.Refill()
            return
        end
        -- A plan gets PLAN_MS of a frame: one not made within them goes on in the next frame, and the
        -- next place waits its turn after it.
        local started = debugprofilestop()
        local _, _, more = xpcall(Gear.SlotPlan, ns.Report, place.slot, false, place.only, PLAN_MS)
        ns.Timed("Gear plan, filled ahead: " .. place.slot.label .. (place.only and (" " .. place.only) or ""), started)
        if more then return Compat.After(0, Step) end
        i = i + 1
        Compat.After(WARM_STEP, Step)
    end
    Compat.After(after or WARM_AFTER, Step)
end

-- The kept plans still waiting on items, made again behind the page (and one an item it gave up on
-- has come for): one plan a step, a step every REFILL_STEP seconds, until none is waiting (an item
-- never sent is given up on after a few asks), and not in a fight. True when that's under way, false where it can't be. It stops
-- after REFILL_MOST steps whatever is left: the next ask for a plan starts it again.
local REFILL_STEP, REFILL_MOST = 0.5, 120
function Gear.Refill()
    local Compat = ns.Compat
    -- Only while the module runs: that is when an item never sent is given up on, and this ends.
    if not (Compat and Compat.After and Gear.running) then return false end
    if Gear.refilling then return true end
    Gear.refilling = true
    local steps = 0
    local function Step()
        steps = steps + 1
        if Compat.InCombat and Compat.InCombat() then return Compat.After(5, Step) end
        local kept = Gear.slotPlans or {}
        local now = GetTime and GetTime()
        local any, more
        for _, place in ipairs(Gear.Places()) do
            local plan = kept[(PlaceKey(place.slot, place.only))]
            local due = plan and Due(plan, now)
            if plan and ((plan.waiting or 0) > 0 or due) then
                any = true
                if due then
                    -- PLAN_MS of a frame at most: one not made within them is this place's again
                    -- next frame, and isn't counted as a step until it's made.
                    local started = debugprofilestop()
                    local _, _, unmade = xpcall(Gear.SlotPlan, ns.Report, place.slot, false, place.only, PLAN_MS)
                    more = unmade
                    ns.Timed("Gear plan, made again for items still to come: " .. place.slot.label, started)
                    break
                end
            end
        end
        if more and Gear.running then
            steps = steps - 1
            return Compat.After(0, Step)
        end
        if not any or not Gear.running or steps >= REFILL_MOST then
            Gear.refilling = nil
            return
        end
        Compat.After(REFILL_STEP, Step)
    end
    Compat.After(REFILL_STEP, Step)
    return true
end

-- For a page that asks about many pieces at once (the dungeon guide's cards, through Gear.Better):
-- makes the slots' plans that aren't kept, `ms` milliseconds at most now, and says whether every
-- slot's is made. A plan needing longer is put down part made, and the next call goes on with
-- it. With 0 it makes nothing and only says. One kept but waiting on items counts as made: it's
-- made again behind (Gear.Refill).
function Gear.FillSlots(ms)
    local started = debugprofilestop()
    for _, slot in ipairs(Gear.SLOTS) do
        if not Gear.KeptPlan(slot) then
            local left = ms - (debugprofilestop() - started)
            if left <= 0 then return false end
            local _, more = Gear.SlotPlan(slot, false, nil, left)
            if more then return false end
        end
    end
    return true
end

local levels
function Gear:OnEnable()
    local b = Button()
    if b then b:Show() end
    if Gear.StartStars then Gear.StartStars(self) end
    Gear.running = true
    Gear.HearChanges(true)
    Gear.Warm()
end

function Gear:OnDisable()
    if button then button:Hide() end
    if Gear.StopStars then Gear.StopStars(self) end
    Gear.running = false
    -- Not heard from here on: the plans kept are let go, and the next one asked for listens again.
    Gear.HearChanges(false)
    Gear.PlansChanged()
end

-- What a slot's plan is worked out from changing: the plans kept between paints go (see
-- Gear.SlotPlan). A new level also fills the lists ahead again, a moment after the event, once
-- the level is the game's. With the Gear plan on, these are heard all the time. With it off,
-- only the dungeon guide and the quest reward marks ask for plans, so they're heard only once
-- one has been asked for (Gear.Asked): the first change that makes the plans again lets the
-- frame go quiet until the next ask, and a bag change, only noted, quiets its own event until
-- the next ask reads it.
local CHANGES = { "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED",
    "QUEST_TURNED_IN", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_ENTERING_WORLD" }
levels = CreateFrame("Frame")
local hearing, heard = {}, 0
local function Hear(event, on)
    if (hearing[event] == true) == on then return end
    hearing[event] = on or nil
    heard = heard + (on and 1 or -1)
    if on then
        levels:RegisterEvent(event)
        -- Bags not heard for a while are read again at the next ask.
        if event == "BAG_UPDATE_DELAYED" then Gear.bagsMoved = true end
    else
        levels:UnregisterEvent(event)
    end
end
function Gear.HearChanges(on)
    for _, event in ipairs(CHANGES) do Hear(event, on) end
end
-- What a change of skills can change in a plan: which professions you have (a profession's gear
-- is a goal for you alone) and whether you dual wield. A weapon skill going up changes neither,
-- and the game says skills changed for that too.
local function Skills()
    local parts = { Gear.DualWields(ClassFile(), Gear.Level()) and "dual wield" or "" }
    local P = ns.Professions
    local ok, mine = pcall(function() return P and P.Mine and P.Mine() end)
    for _, p in ipairs(ok and mine or {}) do parts[#parts + 1] = tostring(p.name) end
    -- And how many of the skills the gear asks each of your professions reaches (Gear.SkillSteps): a skill-up
    -- that reaches a piece's (Engineering 300 for Bloodvine Goggles) offers it; any other changes nothing.
    for line, skill in pairs(Gear.MySkills() or {}) do
        local steps = Gear.SkillSteps(line, skill)
        if steps > 0 then parts[#parts + 1] = line .. ":" .. steps end
    end
    table.sort(parts)
    return table.concat(parts, ",")
end
-- Whether a quest's reward is in the lists (GearData's quests): turning one in takes its reward
-- off them. Read once.
local rewardQuests
local function RewardQuest(id)
    if not rewardQuests then
        rewardQuests = {}
        for quest in ((ns.GearData and ns.GearData.quests) or ""):gmatch("%d+:(%d+)") do rewardQuests[tonumber(quest)] = true end
    end
    return rewardQuests[id] == true
end
-- A plan asked for with the Gear plan off: the changes are heard from now, weighed against where
-- skills stand now.
function Gear.Asked()
    if heard == #CHANGES then return end
    if heard == 0 then Gear.skillsSeen = Skills() end
    Gear.HearChanges(true)
end
-- `a`: the event's first value (for QUEST_TURNED_IN, the quest).
function Gear.Changed(event, a)
    if event == "BAG_UPDATE_DELAYED" then
        Gear.bagsMoved = true
        return
    end
    if event == "SKILL_LINES_CHANGED" then
        -- The game has your skills now: an empty list of professions from here on is none (Gear.MySkills).
        skillsIn = true
        local now = Skills()
        if now == Gear.skillsSeen then return end
        Gear.skillsSeen = now
    elseif event == "QUEST_TURNED_IN" and tonumber(a) and not RewardQuest(tonumber(a)) then
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Where skills stand as you come in, so the first skill change after is weighed against it.
        Gear.skillsSeen = Skills()
    end
    Gear.PlansChanged()
    if event == "PLAYER_LEVEL_UP" and Gear.running then Gear.Warm(3) end
end
levels:SetScript("OnEvent", Guard(function(_, event, a)
    a = ns.Compat.Plain(a)
    local stamp = Gear.planStamp
    Gear.Changed(event, a)
    if Gear.running or heard == 0 then return end
    if Gear.planStamp ~= stamp then
        Gear.HearChanges(false)
    elseif event == "BAG_UPDATE_DELAYED" then
        Hear(event, false)
    end
end))
