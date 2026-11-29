-- The Professions page at a profession's cap: what's left once there's no next rank. RECIPES TO FIND (what you
-- know of the profession's recipes, and the rest by where they're had: at a trainer, from a vendor, in a dungeon,
-- world drops, a holiday, raids, a quest, in a container, or where isn't known), FOR ENDGAME (its crafts on your Gear plan, and on
-- the Endgame page's raid-night list) and WORTH MAKING (the crafts you know that earn the most at the auction house,
-- by Crafting profit's numbers). This file works the lists out; AtCapPage.lua draws them. Each list is worked out
-- once for what it's worked out from and kept until that changes, never for each drawing.
local _, ns = ...
local Compat = ns.Compat
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end

local AtCap = {}
ns.AtCap = AtCap

-- When Forever's raids open (midnight, Central time, on their first day): until then a raid's recipes are dimmed,
-- with RAIDS_WORDS.
AtCap.RAIDS_OPEN = 1796796000
AtCap.RAIDS_WORDS = "opens 9 Dec"

-- The instances a drop's zone (its area ID in RecipeSources) can be: the dungeons, then the raids.
local DUNGEONS = { [2437] = true, [1581] = true, [718] = true, [209] = true, [719] = true, [717] = true, [491] = true,
    [721] = true, [796] = true, [722] = true, [1337] = true, [1176] = true, [2100] = true, [1477] = true, [1584] = true,
    [1583] = true, [2557] = true, [2057] = true, [2017] = true }
local RAIDS = { [2717] = true, [2159] = true, [2677] = true, [1977] = true, [3429] = true, [3428] = true, [3456] = true }
AtCap.DUNGEONS, AtCap.RAIDS = DUNGEONS, RAIDS

-- The groups, in the order the card and the sheet list them: `title` on the card, `note` at the sheet's heading.
AtCap.GROUPS = {
    { key = "trainer", title = "At a trainer", note = "ones you passed on the way" },
    { key = "vendor", title = "From a vendor", note = "price, and the standing it needs" },
    { key = "dungeon", title = "In a dungeon", note = "who drops it, and where" },
    { key = "world", title = "World drops", note = "from creatures out in the world" },
    { key = "holiday", title = "A holiday", note = "only while it's on" },
    { key = "raid", title = "Raids", note = "who drops it" },
    { key = "quest", title = "From a quest", note = "the quest that gives it" },
    { key = "container", title = "In a container", note = "what it comes out of" },
    { key = "unknown", title = "Where isn't known", note = "not in Wowhead's lists yet" },
}

-- What a profession calls its recipe's paper: "formula to find".
local PAPER = { [333] = "formula", [164] = "plans", [202] = "schematic", [165] = "pattern", [197] = "pattern",
    [171] = "recipe", [185] = "recipe", [129] = "manual" }
function AtCap.Paper(line) return PAPER[line] or "recipe" end

local ENCHANTING = 333
AtCap.ENCHANTING = ENCHANTING

function AtCap.RaidsOpen()
    return (Compat.ServerTime and Compat.ServerTime() or 0) >= AtCap.RAIDS_OPEN
end

local function Sources() return ns.RecipeSourceText end
local function Data() return ns.RecipeSources end

-- A zone's name, the game's, from its area ID.
local function Area(area)
    local S = Sources()
    return S and S.Area and S.Area(area) or nil
end
local function With(name, area)
    local zone = Area(area)
    return zone and (name .. ", " .. zone) or name
end

-- What a list kept here can't see by itself: your standing changing, and what you wear (a piece of your Gear plan
-- you put on leaves FOR ENDGAME).
local stamp, worn = 0, 0
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "UPDATE_FACTION")
pcall(events.RegisterEvent, events, "PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", Guard(function(_, event)
    if event == "PLAYER_EQUIPMENT_CHANGED" then worn = worn + 1 else stamp = stamp + 1 end
end))

-- Where an unknown recipe is had, for your side: { key (a group's), recipe, ... } with what the card and the sheet
-- say of it. Nil for one only the other side can get.
local function Place(recipe, faction)
    local S, data = Sources(), Data()
    local entry = data and data.recipes and data.recipes[recipe.spell]
    local p = { recipe = recipe }
    if not entry then
        -- Not in the lists: the profession's own data still says what kind of place. A pattern with no other
        -- source known (how 2) counts as a vendor's there, but no list names a vendor for it: where isn't known.
        local how = recipe.how
        p.key = (how == 1 and "trainer") or (how == 3 and "world") or (how == 4 and "quest") or "unknown"
        -- Where exactly isn't said: listed after the ones that say.
        p.vague = p.key ~= "trainer"
        if how == 2 then p.where = "where isn't known yet" end
        if p.key == "world" then p.where = "a drop, where isn't in the lists yet" end
        if p.key == "quest" then p.where = "a quest not in the lists yet" end
        if p.key == "unknown" and how ~= 2 then p.where = "where isn't in Wowhead's lists yet" end
        return p
    end
    if entry.h then
        p.key = "holiday"
        local name = S and S.EventName and S.EventName(entry.h)
        p.where = name and ("during " .. name) or "during a holiday"
        return p
    end
    local mine, others = {}, 0
    if S and S.Vendors then mine, others = S.Vendors(recipe.spell, faction) end
    if mine[1] then
        p.key = "vendor"
        -- The vendor that asks least: one for coin alone, else the easiest standing.
        local least, with, who
        if S.Asks then least, with, who = S.Asks(recipe.spell, faction) end
        local v = who or mine[1]
        p.vendor = v
        p.price = (v.copper or 0) > 0 and v.copper or nil
        if least then
            p.asks, p.faction = least, with
            local yours = with and S.YourStanding and S.YourStanding(with)
            p.yours = yours
            p.held = yours ~= nil and yours >= least
        elseif entry.n == 1 then
            p.notGold = true
        end
        return p
    end
    if entry.d and RAIDS[entry.d[2]] then
        p.key, p.area, p.where = "raid", entry.d[2], With(entry.d[1], entry.d[2])
        return p
    end
    if entry.q then
        local theirs = entry.q[3] or 0
        local side = faction == "Alliance" and 1 or (faction == "Horde" and 2 or nil)
        if theirs == 0 or not side or theirs == side then
            p.key, p.where = "quest", With(entry.q[1], entry.q[2])
            return p
        end
    end
    local box = S and S.Box and S.Box(recipe.spell)
    if box then
        p.key, p.where = "container", S.FoundIn(box)
        return p
    end
    if entry.d then
        p.key = DUNGEONS[entry.d[2]] and "dungeon" or "world"
        p.where = With(entry.d[1], entry.d[2])
        return p
    end
    if entry.w then
        p.key, p.where = "world", S and S.DropLine and S.DropLine(entry.w) or "from creatures anywhere"
        return p
    end
    if others > 0 or entry.q then return nil end
    p.key = recipe.how == 1 and "trainer" or "unknown"
    if p.key == "unknown" then p.where, p.vague = "where isn't in Wowhead's lists yet", true end
    return p
end
AtCap.Place = Place

-- The most worth finding first: the ones whose place is known, then the recipes learned highest, then by their
-- spell.
local function Order(a, b)
    if (a.vague == true) ~= (b.vague == true) then return not a.vague end
    if a.recipe.learn ~= b.recipe.learn then return a.recipe.learn > b.recipe.learn end
    return a.recipe.spell < b.recipe.spell
end

-- RECIPES TO FIND for a profession, from `known` (spell -> true, as seen in its window): { known = N, total = M,
-- find = K, groups = { { key, title, note, list = { place, ... } }, ... } } with only the groups that have any,
-- in GROUPS' order, each list most worth finding first. Kept until the recipes known, your side or a standing
-- change.
local found, foundKey
function AtCap.Find(line, known)
    local count = 0
    for _ in pairs(known) do count = count + 1 end
    local faction = Compat.Faction and Compat.Faction() or nil
    local key = table.concat({ line, count, tostring(faction), stamp }, ";")
    if foundKey == key and found and found.known == known then return found end
    local recipes = ns.Professions.Recipes(line) or {}
    local byKey = {}
    local have, find = 0, 0
    for _, recipe in ipairs(recipes) do
        if known[recipe.spell] then
            have = have + 1
        else
            local p = Place(recipe, faction)
            if p then
                find = find + 1
                byKey[p.key] = byKey[p.key] or {}
                local list = byKey[p.key]
                list[#list + 1] = p
            end
        end
    end
    local groups = {}
    for _, g in ipairs(AtCap.GROUPS) do
        local list = byKey[g.key]
        if list then
            table.sort(list, Order)
            groups[#groups + 1] = { key = g.key, title = g.title, note = g.note, list = list }
        end
    end
    found, foundKey = { known = known, have = have, total = have + find, find = find, groups = groups }, key
    return found
end

-- Whether you know a recipe, can learn it at a trainer, or have its paper still to find: "know", "trainer" or
-- "find"; nil while what you know hasn't been seen (`known` nil).
local function Learn(recipe, known, faction)
    if not known then return nil end
    if known[recipe.spell] then return "know" end
    local p = Place(recipe, faction)
    if p and p.key == "trainer" then return "trainer", p end
    return "find", p
end
AtCap.Learn = Learn

-- How many crafts of a recipe the bags hold the materials for, and where it's none, the first material short and
-- how many of it one craft still needs.
function AtCap.MatsFor(recipe)
    local most, short, missing
    for _, reagent in ipairs(recipe.reagents or {}) do
        local have = Compat.ItemCount(reagent.item, false) or 0
        local n = math.floor(have / math.max(1, reagent.count))
        if not most or n < most then most = n end
        if have < reagent.count and not short then short, missing = reagent.item, reagent.count - have end
    end
    return most or 0, short, missing
end

-- FOR ENDGAME: the profession's crafts on your Gear plan ({ recipe, slot ("your chest"), learn }) and on your
-- raid-night list ({ recipe, item, learn, place, want, short }), each as the Gear plan and the Endgame page have
-- them now (a line's want and short as raid night counts them at this call). An
-- enchant has no place on the Gear plan, so Enchanting's first list is nil. `known` is nil until the profession's
-- window has been seen: the lists are the same, with no `learn`. Kept until the recipes known, the Gear plan, what
-- you wear, your standing or the raid-night list change: a repaint with none of them changed reads only the list.
local ended, endedKey
function AtCap.Endgame(line, known)
    local faction = Compat.Faction and Compat.Faction() or nil
    local Goal, Gear, RN = ns.GearGoal, ns.Gear, ns.RaidNight
    local lines
    if RN and RN.Lines then
        local ok, got = pcall(RN.Lines)
        lines = ok and type(got) == "table" and got or nil
    end
    local count = 0
    for _ in pairs(known or {}) do count = count + 1 end
    local items, counts = {}, {}
    for i, l in ipairs(lines or {}) do
        items[i] = tostring(l.item)
        counts[l.item] = l
    end
    local planOn = Goal ~= nil and Goal.running and Goal.Wanted ~= nil
    local planStamp = planOn and Gear and ((Gear.Stamp and Gear.Stamp()) or Gear.planStamp) or nil
    local key = table.concat({ line, tostring(known ~= nil), count, tostring(faction), stamp, worn, tostring(planOn),
        tostring(planStamp), table.concat(items, ",") }, ";")
    if endedKey == key and ended and ended.known == known then
        for _, e in ipairs(ended.night) do
            local l = counts[e.item]
            e.want, e.short = l and l.want, l and l.short
        end
        return ended.plan, ended.night
    end
    local recipes = ns.Professions.Recipes(line) or {}
    local makes = {}
    for _, recipe in ipairs(recipes) do
        if recipe.item and not makes[recipe.item] then makes[recipe.item] = recipe end
    end
    local plan
    if line ~= ENCHANTING then
        plan = {}
        if planOn then
            local seen = {}
            for item, recipe in pairs(makes) do
                local ok, slot = pcall(Goal.Wanted, item)
                if ok and type(slot) == "string" and not seen[item] then
                    seen[item] = true
                    local learn, p = Learn(recipe, known, faction)
                    plan[#plan + 1] = { recipe = recipe, item = item, slot = "your " .. slot:lower(), learn = learn, place = p }
                end
            end
        end
        table.sort(plan, function(a, b)
            if a.slot ~= b.slot then return a.slot < b.slot end
            return a.item < b.item
        end)
    end
    local night = {}
    for _, l in ipairs(lines or {}) do
        local recipe = makes[l.item]
        if recipe then
            local learn, p = Learn(recipe, known, faction)
            night[#night + 1] = { recipe = recipe, item = l.item, learn = learn, place = p, want = l.want, short = l.short }
        end
    end
    ended, endedKey = { known = known, plan = plan, night = night }, key
    return plan, night
end

-- WORTH MAKING: the crafts you know that earn the most at the auction house after its cut, by Crafting profit's
-- numbers (its own CraftPrice, from your auction searches or Auctionator's), in its order: most profit first,
-- then by name. Each { recipe, profit, age (of its oldest price, its materials' and its own, as Crafting profit's
-- row has it), from (where its own price came from: "auctionator" or "searched") }. Kept until the recipes known or
-- the prices change. Nil while Crafting profit is off.
local worth, worthKey
function AtCap.Worth(line, known)
    local CP, prices = ns.CraftProfit, ns.ItemPrices
    if not (CP and CP.running and CP.CraftPrice and prices and prices.Auction) then return nil end
    local count = 0
    for _ in pairs(known) do count = count + 1 end
    local key = table.concat({ line, count, prices.seen or 0, prices.scans or 0, tostring(prices.useAuctionator),
        CP.changes or 0 }, ";")
    if worthKey == key and worth and worth.known == known then return worth.rows end
    local rows = {}
    for _, recipe in ipairs(ns.Professions.Recipes(line) or {}) do
        if known[recipe.spell] and recipe.item then
            local cost, sells, _, age = CP.CraftPrice(recipe)
            if cost and sells then
                local profit = math.floor(sells * (1 - (prices.CUT or 0))) - cost
                if profit > 0 then
                    local _, _, from = prices.Auction(recipe.item)
                    rows[#rows + 1] = { recipe = recipe, profit = profit, age = age or 0, from = from,
                                        name = ns.Road and ns.Road.RecipeName(recipe) or tostring(recipe.spell) }
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.name:lower() < b.name:lower()
    end)
    worth, worthKey = { known = known, rows = rows }, key
    return rows
end
