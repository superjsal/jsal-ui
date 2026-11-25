-- Professions: where you stand in each, and a road to the next rank. The
-- road takes, level by level, the recipe that gets the next point for the
-- least worth of materials: one that's orange always gives a point; a
-- yellow or green one gives it less often the nearer it is to grey.
local _, ns = ...
local Compat = ns.Compat

local Professions = {}
ns.Professions = Professions

local Data = ns.ProfessionData

-- The ranks: each one's cap, and the skill and level to learn the next.
local RANKS = {
    { cap = 75, name = "Apprentice", next = "Journeyman", at = 50, level = 10 },
    { cap = 150, name = "Journeyman", next = "Expert", at = 125, level = 20 },
    { cap = 225, name = "Expert", next = "Artisan", at = 200, level = 35 },
    { cap = 300, name = "Artisan" },
}
Professions.RANKS = RANKS

-- A recipe from the data, as a table.
local function Recipe(flat)
    local r = { spell = flat[1], learn = flat[2], yellow = flat[3], grey = flat[4], how = flat[5],
                item = flat[6] ~= 0 and flat[6] or nil, makes = flat[7], reagents = {} }
    for i = 8, #flat - 1, 2 do
        r.reagents[#r.reagents + 1] = { item = flat[i], count = flat[i + 1] }
    end
    return r
end

-- Each profession's recipes as tables, made the first time any page asks. Held on the module
-- too, so /jsal mem weighs them with the Professions that keep them, not with each page whose
-- rows name one.
local cache = {}
Professions.recipeTables = cache
function Professions.Recipes(line)
    if cache[line] then return cache[line] end
    local source = Data[line]
    if not source then return nil end
    local list = {}
    for i, flat in ipairs(source.recipes) do list[i] = Recipe(flat) end
    cache[line] = list
    return list
end

-- The profession's skill line from its name, as the game names it.
function Professions.LineByName(name)
    for line, source in pairs(Data) do
        if type(source) == "table" and source.name == name then return line end
    end
end

function Professions.Name(line)
    return Data[line] and Data[line].name
end

function Professions.Rank(cap)
    for _, rank in ipairs(RANKS) do
        if cap <= rank.cap then return rank end
    end
    return RANKS[#RANKS]
end

-- What this character knows in a profession, as last seen in its window:
-- { skill, cap, known = { [spell] = true }, seen }.
function Professions.Remember(line, skill, cap, spells)
    ns.char.professions = type(ns.char.professions) == "table" and ns.char.professions or {}
    local known, count = {}, 0
    for _, spell in ipairs(spells) do
        if not known[spell] then known[spell], count = true, count + 1 end
    end
    -- The panel remembers on every repaint, mostly with nothing new: the rest is told only
    -- when the skill, the cap or a recipe has changed.
    local was = ns.char.professions[line]
    local same = type(was) == "table" and was.skill == skill and was.cap == cap and type(was.known) == "table"
    if same then
        local had = 0
        for spell in pairs(was.known) do
            had = had + 1
            if not known[spell] then same = false break end
        end
        same = same and had == count
    end
    ns.char.professions[line] = { skill = skill, cap = cap, known = known, seen = Compat.ServerTime() }
    if same then return end
    -- Guild crafters tells the guild when what you can make has changed.
    if ns.Crafters and ns.Crafters.Changed then ns.Crafters.Changed() end
    -- Crafting profit keeps every character's recipes for the whole account.
    if ns.CraftProfit and ns.CraftProfit.Changed then ns.CraftProfit.Changed() end
end

function Professions.Remembered(line)
    local all = type(ns.char.professions) == "table" and ns.char.professions or {}
    return all[line]
end

-- Your professions, from the game's own list: each one's skill line, name,
-- icon, skill and cap, for the ones jsal.ui has recipes for (and `pretend` on one a beta made up). `name` is the
-- data's English name; `game` is the game's own, in the client's language,
-- for matching what the game writes (a tooltip's "Requires Engineering (210)").
-- The game's list has a place for each kind (two main ones, then fishing, cooking and
-- so on) and leaves a gap for one you don't have: so every place is looked
-- at, not only those before the first gap. Stopping at the gap left out
-- whatever came after it.
local function Places(...) return select("#", ...), { ... } end

-- `real`: the game's list even while a beta pretends a skill (Pretend.Professions), for what's kept.
function Professions.Mine(real)
    local pretend = not real and ns.Pretend and ns.Pretend.Professions and ns.Pretend.Professions()
    if pretend then return pretend end
    local out = {}
    if not GetProfessions then return out end
    local count, places = Places(GetProfessions())
    for i = 1, count do
        local index = places[i]
        if index then
            local name, icon, skill, cap, _, _, line = GetProfessionInfo(index)
            line = (line and Data[line] and line) or Professions.LineByName(name)
            if line then
                out[#out + 1] = { line = line, name = Data[line].name, game = name, icon = icon, skill = skill or 0, cap = cap or 0 }
            end
        end
    end
    return out
end

-- The chance a craft at this skill gives a point: always while orange, then
-- falling to nothing at grey.
local function Chance(recipe, skill)
    if skill >= recipe.grey then return 0 end
    if skill < recipe.yellow then return 1 end
    return (recipe.grey - skill) / (recipe.grey - recipe.yellow)
end
Professions.Chance = Chance

-- What makes an item within a profession (a bolt from cloth, a bar from ore): every recipe that does, in
-- the data's order, as an Essence of Earth is transmuted two ways. MadeBy is the first of them.
local madeBy = {}
local NONE = {}
local function MadeByAll(line, item)
    if not madeBy[line] then
        local all = {}
        for _, recipe in ipairs(Professions.Recipes(line) or {}) do
            if recipe.item then
                local list = all[recipe.item] or {}
                all[recipe.item] = list
                list[#list + 1] = recipe
            end
        end
        madeBy[line] = all
    end
    return madeBy[line][item] or NONE
end
Professions.MadeByAll = MadeByAll
local function MadeBy(line, item)
    return MadeByAll(line, item)[1]
end
Professions.MadeBy = MadeBy

-- Tools: the rod an enchant needs. Each recipe's kinds of tool, from the data, read once.
local toolsOf
local function ToolsOf(spell)
    if not toolsOf then
        toolsOf = {}
        for kind, spells in pairs(Data.tools or {}) do
            for _, needing in ipairs(spells) do
                local list = toolsOf[needing] or {}
                list[#list + 1] = kind
                toolsOf[needing] = list
            end
        end
    end
    return spell and toolsOf[spell] or nil
end

-- Whether every bit set in `need` is set in `mask`.
local function Holds(mask, need)
    while need > 0 do
        if need % 2 == 1 and mask % 2 ~= 1 then return false end
        mask, need = math.floor(mask / 2), math.floor(need / 2)
    end
    return true
end

-- Whether a tool of one kind does the work of another: the same type, and its mask holds the
-- other's (a Runed Golden Rod does a Copper or Silver one's).
local function Does(kind, need)
    local kinds = Data.toolKinds or {}
    local a, b = kinds[kind], kinds[need]
    return a ~= nil and b ~= nil and a[1] == b[1] and Holds(a[2], b[2])
end

-- Whether one of `kinds` does the work of `need`.
local function Covered(kinds, need)
    for _, kind in ipairs(kinds) do
        if Does(kind, need) then return true end
    end
    return false
end

-- The kinds of tool in your bags and bank. A rod in the bank counts: making a second would waste it.
function Professions.ToolsHeld()
    local held = {}
    for item, kind in pairs(Data.toolItems or {}) do
        if (Compat.ItemCount(item, true) or 0) > 0 then held[#held + 1] = kind end
    end
    return held
end

-- Whether what you hold does the work of every tool a recipe needs. `held` is ToolsHeld's, or
-- it's looked at now.
function Professions.HasTools(recipe, held)
    local needs = ToolsOf(recipe and recipe.spell)
    if not needs then return true end
    held = held or Professions.ToolsHeld()
    for _, need in ipairs(needs) do
        if not Covered(held, need) then return false end
    end
    return true
end

-- The recipe of a profession that makes the lowest tool doing the work of `need` (the least
-- mask), or nil when none of its recipes makes one. Kept per profession.
local toolMakers = {}
local function ToolMaker(line, need)
    local mine = toolMakers[line]
    if not mine then
        mine = {}
        toolMakers[line] = mine
    end
    local found = mine[need]
    if found == nil then
        found = false
        local least
        for _, recipe in ipairs(Professions.Recipes(line) or {}) do
            local kind = recipe.item and Data.toolItems and Data.toolItems[recipe.item]
            local mask = kind and Does(kind, need) and Data.toolKinds[kind][2]
            if mask and (not least or mask < least) then found, least = recipe, mask end
        end
        mine[need] = found
    end
    return found or nil
end
Professions.ToolMaker = ToolMaker

-- What an item is worth, in copper: a vendor's price for thread or dye, the worth the data
-- gives every other material, or what it's made from where that's less (a bolt from cloth, a
-- bar from ore). Materials used to count one each, so the road went through forty hides, sixty
-- elixirs or a dozen Righteous Orbs as readily as through leather.
--
-- With Crafting profit's "Price the road" on, a material is worth what it costs you to buy (a
-- vendor's price, else the auction price from ItemPrices) where that's known, and the data's
-- worth only where it isn't. What a craft would sell for doesn't count: the road is the cheapest
-- way to the cap in what you buy, not a bet on selling forty pieces of armour. Set for one road
-- at a time by Plan, with its own memory of what it has looked up.
--
-- Real prices are weighed only against real prices. A material nobody has a price for was
-- weighed by the data's rough worth, far below an auction price, so the road took a recipe for
-- being unknown. Now, step by step (Plan sets `priced`): the recipes whose materials all have
-- prices are weighed against each other by them, and one with a price missing is left out; a
-- step where none has them all goes by the rough worth, every recipe alike.
local priced, seen, whole
-- Set by Plan for Crafting profit's Leveling tab (`how.every`): the road may take every recipe you can
-- get, none that waits on a long cooldown, and a priced step is judged by its cost a point alone.
local every = false
-- Set by Plan for a way on from where the Professions page's road forks (Fork): "coin" opens the patterns
-- bought at the auction house, "standing" the ones a vendor sells for a standing; neither takes a recipe that
-- waits on a long cooldown, as `every` doesn't. With "standing", `openFaction` (a faction's ID, from `how.faction`)
-- keeps it to that faction's patterns.
local opening, openFaction

-- A wait longer than this, in seconds, is a long one: Mooncloth's four days, the Arcanite transmute's
-- two. The elemental transmutes' 23 hours and the quick ones (an hour, minutes) aren't.
Professions.LONG = 86400

local function LongWait(recipe)
    local wait = Professions.Wait(recipe)
    return wait ~= nil and wait > Professions.LONG
end
Professions.LongWait = LongWait

-- Whether an item comes only from a recipe with a long wait, in any profession (Mooncloth, an Arcanite
-- Bar): worked out once from the data, as it never changes.
local slowMade
local function SlowMade(item)
    if not slowMade then
        slowMade = {}
        local quick = {}
        for _, source in pairs(Data) do
            if type(source) == "table" and type(source.recipes) == "table" then
                for _, flat in ipairs(source.recipes) do
                    local made = flat[6]
                    if made and made ~= 0 then
                        local wait = Data.cooldown and Data.cooldown[flat[1]]
                        if wait and wait > Professions.LONG then slowMade[made] = true else quick[made] = true end
                    end
                end
            end
        end
        for made in pairs(quick) do slowMade[made] = nil end
    end
    return slowMade[item] == true
end
Professions.SlowMade = SlowMade

-- Whether the Leveling tab's road leaves a recipe out for a long cooldown: its own, or one its
-- materials come from. Kept a recipe, as it never changes.
local barred = {}
local function Barred(recipe)
    local known = barred[recipe]
    if known == nil then
        known = LongWait(recipe)
        for _, reagent in ipairs(recipe.reagents) do
            if SlowMade(reagent.item) then known = true end
        end
        barred[recipe] = known
    end
    return known
end
Professions.Barred = Barred

-- What makes an item, as the road counts it: on the Leveling tab's roads, nothing with a long wait
-- (Mooncloth from Felcloth would be one every four days).
local function Maker(line, item)
    local recipe = MadeBy(line, item)
    if recipe and (every or opening) and LongWait(recipe) then return nil end
    return recipe
end

local function Priced()
    return ns.CraftProfit ~= nil and ns.CraftProfit.running == true and ns.ItemPrices ~= nil
        and ns.OptionOn("craftprofit", "road")
end
Professions.Priced = Priced

-- How many copies of one item a road counting sales counts at its auction price: the first ten made,
-- over the whole road, unless the road is asked for another number (Crafting profit's Leveling tab
-- has a box for it). A road that counted every copy went through 41 pieces of Turtle Scale armour,
-- and an auction house takes a few of one thing, not forty. The rest count at a vendor's price.
Professions.AUCTION_COPIES = 10

-- What a vendor pays for each item a recipe makes (`Data.sells`, in copper) and the ones that can't go
-- to the auction house (`Data.bound`) ship as one string, `Data.sellsPacked`, and become those two
-- tables the first time either is read; the dropped recipes' pattern items (`Data.patternsPacked`) become
-- `patterns` the same way. Only a road counting what its crafts sell for reads them
-- (Crafting profit's Leveling tab), so until that tab is shown they cost that string and no table. By item ID, each entry is the step from the item before in base
-- 36, then "." and the price in base 36 where a vendor pays anything, then "!" for one that's bound.
local function Unpack(data, key)
    if key == "patterns" then
        local packed = rawget(data, "patternsPacked")
        if type(packed) ~= "string" then return nil end
        local patterns, spell = {}, 0
        for step, item in packed:gmatch("(%w+)%.(%w+)") do
            spell = spell + tonumber(step, 36)
            patterns[spell] = tonumber(item, 36)
        end
        rawset(data, "patterns", patterns)
        rawset(data, "patternsPacked", nil)
        return patterns
    end
    if key ~= "sells" and key ~= "bound" then return nil end
    local packed = rawget(data, "sellsPacked")
    if type(packed) ~= "string" then return nil end
    local sells, bound, item = {}, {}, 0
    for step, price, mark in packed:gmatch("(%w+)%.?(%w*)(!?)") do
        item = item + tonumber(step, 36)
        if price ~= "" then sells[item] = tonumber(price, 36) end
        if mark ~= "" then bound[item] = true end
    end
    rawset(data, "sells", sells)
    rawset(data, "bound", bound)
    rawset(data, "sellsPacked", nil)
    return rawget(data, key)
end
if Data then setmetatable(Data, { __index = Unpack }) end

-- While a road counts sales, or adds up what its crafts would bring back (Plan sets these): whether it
-- picks by them, what each item it makes sells for (looked up once a road), the materials the road
-- keeps for itself while it picks its steps (`inside`: what a step of it makes and a step of it uses,
-- a bolt, Heavy Leather, a bar), and how many copies of one item count at the auction price.
local selling, sales, inside, copies = false, nil, nil, Professions.AUCTION_COPIES

-- What one of an item a recipe makes sells for: the auction price less the house's cut, where one
-- was seen in the last few days (ItemPrices.OLD) and it beats the vendor's, else false; and what a
-- vendor pays for it (0 when nothing). The listing's deposit isn't taken off: it comes back when
-- the item sells.
local function SaleOf(item)
    local kept = sales and sales[item]
    if kept then return kept[1], kept[2] end
    local vendor = Data.sells and Data.sells[item] or 0
    local net = false
    local prices = ns.ItemPrices
    if prices and prices.Auction then
        local price, age = prices.Auction(item)
        if price and (age or 0) <= (prices.OLD or 0) then
            local after = math.floor(price * (1 - (prices.CUT or 0)))
            if after > vendor then net = after end
        end
    end
    if sales then sales[item] = { net, vendor } end
    return net, vendor
end

-- What one more copy of an item you make brings back, in copper, and how: "auction" for one of the
-- first AUCTION_COPIES when an auction price beats the vendor's, else "vendor". `made` is how many
-- copies were counted before it, `n` how many count at the auction price (AUCTION_COPIES when left
-- out). Nil for one that can't be sold (bound when made, a quest's) or that nobody pays for.
function Professions.Back(item, made, n)
    if not item or (Data.bound and Data.bound[item]) then return nil end
    local net, vendor = SaleOf(item)
    if net and (made or 0) < (n or Professions.AUCTION_COPIES) then return net, "auction" end
    if vendor > 0 then return vendor, "vendor" end
end

-- What `crafts` crafts of a recipe bring back on the road, `made` copies of its item counted before
-- them: the road's first `copies` at the auction price, the rest at a vendor's. Nothing for a recipe
-- that makes no item (an enchant, a vein), one the road keeps for itself while it picks (`inside`), a
-- tool (a rod), or one that can't be sold. Also how many copies were counted at the auction price, and
-- that price after the cut (false where none beats a vendor's).
local function Credit(recipe, made, crafts)
    local item = recipe.item
    if not item or recipe.vein or (inside and inside[item]) or (Data.toolItems and Data.toolItems[item])
        or (Data.bound and Data.bound[item]) then
        return 0, 0, false
    end
    local net, vendor = SaleOf(item)
    local count = crafts * math.max(1, recipe.makes or 1)
    local first = net and math.max(0, math.min(count, copies - (made or 0))) or 0
    local back = (count - first) * vendor
    if first > 0 then back = back + first * net end
    return back, first, net
end

-- What a pattern costs at the cheapest vendor who sells it to your side, in
-- copper, or nil when that isn't known.
local function PatternPrice(spell)
    local sources = ns.RecipeSourceText
    if not (sources and sources.Vendors) then return nil end
    local vendor = sources.Vendors(spell, Compat.Faction() or nil)[1]
    return vendor and vendor.copper and vendor.copper > 0 and vendor.copper or nil
end

-- What getting a recipe's pattern costs on the Leveling tab's road, in copper, or nil where no price is
-- known: the cheapest vendor's who sells it to your side, else, for a dropped pattern, what it was
-- seen for at the auction house (ItemPrices).
local function PatternCost(recipe)
    local price = PatternPrice(recipe.spell)
    if price then return price end
    local item = Data.patterns and Data.patterns[recipe.spell]
    local prices = ns.ItemPrices
    if item and prices and prices.Auction then
        local seenFor = prices.Auction(item)
        if seenFor and seenFor > 0 then return seenFor end
    end
    return nil
end
Professions.PatternCost = PatternCost

-- Whether an item has a real price: one to buy it at, or one for all it's made from.
local function HasPrice(line, item, depth)
    if ns.ItemPrices.Of(item) then return true end
    local recipe = (depth or 0) < 2 and Maker(line, item)
    if not recipe then return false end
    for _, reagent in ipairs(recipe.reagents) do
        if not HasPrice(line, reagent.item, (depth or 0) + 1) then return false end
    end
    return true
end

-- Whether every material of a recipe has one, looked up once a road.
local function AllPriced(line, recipe)
    local known = whole[recipe]
    if known == nil then
        known = true
        for _, reagent in ipairs(recipe.reagents) do
            if not HasPrice(line, reagent.item) then known = false break end
        end
        whole[recipe] = known
    end
    return known
end

-- What an item is worth from the data alone, by profession: it never changes, so it's worked out
-- once. Not kept, it would be worked out again for every material of every recipe at every point
-- of the road, two makings deep: a third of Leatherworking's road, which took 24 ms to plan and
-- hitched the Professions page on every switch. Priced, the road's own `seen` keeps it, as prices
-- can change between roads.
-- The Leveling tab's roads keep theirs apart (`every`), where what has a long wait isn't made.
local plainWorth, everyWorth = {}, {}
local function ItemWeight(line, item, depth)
    local key = (depth or 0) == 0 and priced and seen and item
    if key and seen[key] then return seen[key] end
    local worths = (every or opening) and everyWorth or plainWorth
    local plain = (depth or 0) == 0 and not priced and worths[line]
    if plain and plain[item] then return plain[item] end
    local rough = Data.vendor[item] or (Data.value and Data.value[item]) or 100
    local recipe = (depth or 0) < 2 and Maker(line, item)
    local made
    if recipe then
        local w, real = 0, true
        for _, reagent in ipairs(recipe.reagents) do
            if priced and not HasPrice(line, reagent.item, (depth or 0) + 1) then real = false end
            w = w + reagent.count * ItemWeight(line, reagent.item, (depth or 0) + 1)
        end
        -- Priced, making it counts only when all it's made from has a price.
        if real then made = w / math.max(1, recipe.makes or 1) end
    end
    local own
    if priced then
        local buy = ns.ItemPrices.Of(item)
        own = (buy and made) and math.min(buy, made) or buy or made or rough
    else
        own = made and math.min(rough, made) or rough
    end
    if key then seen[key] = own end
    if (depth or 0) == 0 and not priced then
        worths[line] = worths[line] or {}
        worths[line][item] = own
    end
    return own
end

-- The recipe that makes an item, where making it is how you'd come by it:
-- a bolt from cloth, a cured hide from a hide. A leather that's also
-- skinned as it is (heavy leather, or five medium) is worth less than what
-- it would be made from, and is asked for as itself: the road's list read
-- 105 Heavy Leather and 588 Medium and 444 Light for the same crafts.
local function Makes(line, item)
    if Data.gathered and Data.gathered[item] then return nil end
    local recipe = Maker(line, item)
    -- Nor is one made with a tool you don't hold: a Mote of Magic is made with the rod it goes into.
    if recipe and not Professions.HasTools(recipe) then return nil end
    return recipe
end
Professions.Makes = Makes

-- Every recipe that makes an item as you'd come by it, in the data's order: Makes's rule for each one, so a
-- first one made with a tool you don't hold leaves the next to make it. None for a leather that's skinned.
function Professions.MakesAll(line, item)
    if Data.gathered and Data.gathered[item] then return NONE end
    local out
    for _, recipe in ipairs(MadeByAll(line, item)) do
        if not (every and LongWait(recipe)) and Professions.HasTools(recipe) then
            out = out or {}
            out[#out + 1] = recipe
        end
    end
    return out or NONE
end

-- Where a rank comes from when it isn't a trainer: First Aid's Expert is a
-- book a vendor sells, and its Artisan a quest. Cooking's are the same two
-- ways: its trainers teach Apprentice and Journeyman and no more, and the
-- panel named any cook for Expert. Returns what to do, a line about it, and
-- who to see for it where that's known, shaped like a trainer for the map
-- pin; or nil for a rank a trainer teaches. Who: Shandrina sells the book
-- to the Alliance in Ashenvale and Wulan to the Horde in Desolace, a gold
-- each; Dirge Quikcleave in Gadgetzan gives and takes the quest, for both
-- sides, from level 35.
local FIRST_AID, COOKING, ENCHANTING, FISHING = 129, 185, 333, 356
local OTHER_RANKS = {
    -- Enchanting's Artisan is a trainer's, but one inside a dungeon: Annora, Master Enchanter,
    -- in Uldaman, for both sides. No trainer outside teaches it, and the row said jsal.ui
    -- didn't know one.
    [ENCHANTING] = {
        Artisan = { "train Artisan inside Uldaman", "Annora, Master Enchanter, teaches it there" },
    },
    [COOKING] = {
        Expert = { "learn Expert from a book", "The Expert Cookbook, sold by",
                   a = { npc = 3955, name = "Shandrina", map = 1440, x = 0.494, y = 0.67 },
                   h = { npc = 12033, name = "Wulan", map = 1443, x = 0.262, y = 0.698 } },
        Artisan = { "learn Artisan from the quest Clamlette Surprise", "from level 35, given by",
                    a = { npc = 8125, name = "Dirge Quikcleave", map = 1446, x = 0.526, y = 0.28 } },
    },
    -- First Aid's: Deneb Walker in Arathi Highlands sells the book to the
    -- Alliance and Balai Lok'Wein in Dustwallow Marsh to the Horde; Triage is
    -- Doctor Gustaf VanHowzen's in Dustwallow Marsh for the Alliance and
    -- Doctor Gregory Victor's in Arathi Highlands for the Horde, from level
    -- 35.
    [FIRST_AID] = {
        Expert = { "learn Expert from a book", "Expert First Aid - Under Wraps, sold by",
                   a = { npc = 2805, name = "Deneb Walker", map = 1417, x = 0.27, y = 0.588 },
                   h = { npc = 13476, name = "Balai Lok'Wein", map = 1445, x = 0.364, y = 0.304 } },
        Artisan = { "learn Artisan from the quest Triage", "from level 35, given by",
                    a = { npc = 12939, name = "Doctor Gustaf VanHowzen", map = 1445, x = 0.676, y = 0.488 },
                    h = { npc = 12920, name = "Doctor Gregory Victor", map = 1417, x = 0.734, y = 0.364 } },
    },
    -- Fishing's, for both sides: the book "Expert Fishing - The Bass and You" (item 16083, Fishing 125,
    -- level 20), which Old Man Heming sells in Booty Bay for a gold (where players saw him, EG Link); and
    -- Nat Pagle's quest "Nat Pagle, Angler Extreme" (6607), from level 35 (EG Link), whose reward teaches
    -- Artisan. Nat Pagle stands on the island south of Theramore: his spot is the written guides', as no
    -- player's data has him yet.
    [FISHING] = {
        Expert = { "learn Expert from a book", "The Bass and You, sold by",
                   a = { npc = 2626, name = "Old Man Heming", map = 1434, x = 0.274, y = 0.772 } },
        Artisan = { "learn Artisan from Nat Pagle's quest", "from level 35, given by",
                    a = { npc = 12919, name = "Nat Pagle", map = 1445, x = 0.586, y = 0.6 } },
    },
}
-- The skill a rank's next one is learned at, where it isn't the usual. First Aid's Artisan is the
-- quest Triage, which follows Alliance Trauma or Horde Trauma, and those are given at First Aid
-- 225, not 200: "She wouldn't give me the quest when I was lvl 36 with First Aid 210, but I
-- received it right after I hit 225". The row said "At 200". Cooking's Artisan is the same: the
-- quest Clamlette Surprise follows To Gadgetzan You Go, and that chain starts at Cooking 225.
-- Fishing's Artisan is Nat Pagle's quest, given at Fishing 225: the written guides for Forever say so,
-- as Forever's own data gives only its level (35).
local OTHER_AT = {
    [FIRST_AID] = { Expert = 225 },
    [COOKING] = { Expert = 225 },
    [FISHING] = { Expert = 225 },
}
function Professions.At(line, rank)
    local other = line and OTHER_AT[line]
    return other and rank and other[rank.name] or (rank and rank.at)
end

function Professions.RankFrom(line, name)
    local ranks = OTHER_RANKS[line]
    local from = ranks and ranks[name]
    if not from then return end
    -- The Horde's, where each side has its own; the one there is, where
    -- both share it.
    local who = from.a
    if from.h and Compat.Faction() == "Horde" then who = from.h end
    return from[1], from[2], who
end

-- A craft's cost: its materials, plus a little for the craft itself, so a
-- recipe that only sometimes gives a point isn't picked just for being cheap.
-- What it sells for isn't taken off: a road that counted on selling what it
-- made went through 41 pieces of Turtle Scale armour where Thick Leather and
-- Silken Thread take you to the same skill for far less.
-- A vein is no craft: its ore is only its icon.
local everyWeight = {}
local function Weight(line, recipe)
    if priced then
        if seen[recipe] then return seen[recipe] end
    elseif every or opening then
        if everyWeight[recipe] then return everyWeight[recipe] end
    elseif recipe.weight then
        return recipe.weight
    end
    local w = 100
    for _, reagent in ipairs(recipe.reagents) do
        w = w + reagent.count * ItemWeight(line, reagent.item)
    end
    if priced then
        seen[recipe] = w
    elseif every or opening then
        everyWeight[recipe] = w
    else
        recipe.weight = w
    end
    return w
end

-- A craft's cost on a road that counts sales: its materials less what it brings back (Credit), never
-- below the little a craft itself counts for, so a craft that more than pays for itself costs that
-- and no less: one that earned more by giving its point less surely would look the better, and the
-- road would chase the worst chance of a point for profit. Its own weight otherwise, and on a step
-- weighed by the rough worth, where a sale's copper can't be weighed. `w`, where given, is the
-- craft's cost with what you own already taken off: the floor holds after that too.
local function Net(line, recipe, made, w)
    w = w or Weight(line, recipe)
    if not (selling and priced) then return w end
    local back = Credit(recipe, made, 1)
    if back <= 0 then return w end
    return 100 + math.max(0, w - 100 - back)
end

-- How much dearer the recipe in hand may be than the best one before the
-- road changes to the other.
Professions.STAY = 1.15
-- How much of its worth a material you already have is let off, on a road by the rough worth.
Professions.OWNED = 0.95

-- How much of a material's worth comes off for one you already have. Priced, one you own is
-- worth what selling it would bring, its auction price less the house's cut, so only the cut
-- comes off: the road is the cheapest way at auction prices whatever is in your bags, and what
-- you have settles only a near tie. By the rough worth, what you have is nearly free, so it is
-- spent before anything is made or bought.
local function LetOff()
    return priced and ns.ItemPrices.CUT or Professions.OWNED
end
-- The chance of a point at which a recipe turns green in the game's list:
-- half way from yellow to grey. The road takes a green recipe only when
-- nothing yellow or orange can be made. Leftovers count as nearly free, so
-- a green recipe that used them up looked cheapest: at 121 the road said
-- Light Leather Pants, three chances in ten, for 40 Light Leather and four
-- Cured Light Hide, and nine of them gave no point at all.
Professions.GREEN = 0.5
-- The least chance of a point a recipe may have and still be on the road.
Professions.LEAST = 0.1
-- A step shorter than this many points is folded into the step before or after it, where that
-- recipe still gives a point as surely as a yellow one over those skills and costs at most
-- DETOUR times as much there: a pattern bought for four points, three of one thing between two
-- runs of another, are trips and switches a road to the cap is better without.
Professions.SHORT = 5
Professions.DETOUR = 1.5
-- A short step of a recipe you'd first have to learn is folded where the neighbour costs up to
-- TRIP times as much: its few points come with a trip to a trainer or a vendor, and a switch
-- away from a recipe and back to it, and the road's cost counts neither: three points of Thick
-- Leather between two runs of Guardian Gloves, for being half the Gloves' cost.
Professions.TRIP = 3

-- What a recipe costs over the skills from `from` to `to`, or nil where it can't give a point
-- as surely as a green one there, isn't open to you yet or has a wait. `made`: copies of its item
-- the road had counted before, when it counts sales.
local function Over(line, recipe, from, to, open, known, made)
    if recipe.vein or Professions.Wait(recipe) then return nil end
    local mine = known(recipe.spell)
    local total = 0
    for s = from, to - 1 do
        local chance = Chance(recipe, s)
        if chance < Professions.GREEN or not open(recipe, mine, s) then return nil end
        total = total + Net(line, recipe, made) / chance
    end
    return total
end

-- Folds the road's short steps into a neighbour, then joins the steps that are one recipe again.
-- A step isn't folded across `breakAt`, where the road stops to say the next rank is due.
-- With `pricing`, a short step and a neighbour are weighed by real prices only when both
-- recipes have them for every material, and by the rough worth otherwise: like against like,
-- as on the road itself.
-- The step in hand (`held`), when the road starts on it, is never folded away: it runs to its
-- own end however few points are left, as you're making it; a short step after it can still
-- fold into it.
local function FoldShort(line, steps, open, known, breakAt, pricing, held)
    local i = 1
    while i <= #steps do
        local step = steps[i]
        local before, after = steps[i - 1], steps[i + 1]
        local into
        local inHand = i == 1 and held ~= nil and step.recipe == held
        if not inHand and step.to - step.from < Professions.SHORT and not step.recipe.vein and (before or after) then
            local most = step.learn and Professions.TRIP or Professions.DETOUR
            local best
            for _, side in ipairs({ before or false, after or false }) do
                local crosses = side and ((side == before and step.from == breakAt) or (side == after and step.to == breakAt))
                if side and not crosses then
                    priced = pricing and AllPriced(line, step.recipe) and AllPriced(line, side.recipe) or false
                    local own = 0
                    for s = step.from, step.to - 1 do
                        own = own + Net(line, step.recipe, step.made) / math.max(Professions.LEAST, Chance(step.recipe, s))
                    end
                    local cost = Over(line, side.recipe, step.from, step.to, open, known, side.made)
                    -- The side that costs least against the step's own cost, weighed the same way.
                    local share = cost and cost / own
                    if share and share <= most and (not best or share < best) then
                        best, into = share, side
                    end
                end
            end
        end
        if into then
            local recipe = into.recipe
            for s = step.from, step.to - 1 do
                local chance = Chance(recipe, s)
                into.exact = into.exact + 1 / chance
                into.spread = into.spread + (1 - chance) / (chance * chance)
            end
            into.from, into.to = math.min(into.from, step.from), math.max(into.to, step.to)
            table.remove(steps, i)
            i = math.max(1, i - 1)
        else
            i = i + 1
        end
    end
    -- Two runs of one recipe that now meet are one step.
    i = 2
    while i <= #steps do
        local a, b = steps[i - 1], steps[i]
        if a.recipe == b.recipe and a.to == b.from and b.from ~= breakAt then
            a.to, a.exact, a.spread = b.to, a.exact + b.exact, a.spread + b.spread
            table.remove(steps, i)
        else
            i = i + 1
        end
    end
end

-- How long before a recipe can be made again, in seconds, or nil: the
-- transmutes, Mooncloth. The road takes one only when nothing else gives a
-- point. It took them as readily as any other: Tailoring's road from 230 to
-- 286 was 63 Mooncloth, one every four days, and Alchemy's from 225 to 261
-- was 45 transmutes of iron to gold, one an hour.
function Professions.Wait(recipe)
    return Data.cooldown and recipe.spell and Data.cooldown[recipe.spell] or nil
end

function Professions.IsVendor(item)
    return Data.vendor[item]
end

-- Whether a pattern can simply be bought on your side: a vendor of your
-- faction, or one who sells to both, has it for coin alone. One only the
-- other faction's vendors sell, one that wants a standing with a faction or
-- a currency of its own, and one no vendor is known to sell count on the
-- road only once you have it, as a dropped pattern does. Without the list
-- of who sells what, every vendor pattern counts. `faction` is the game's
-- token, "Alliance" or "Horde"; left out, it's yours, and while the game
-- hasn't said which yet a vendor of either side counts. The answer is kept
-- for each side, since the road asks at every point of the way.
local buyable = {}
function Professions.Buyable(spell, faction)
    local data = ns.RecipeSources
    if not (data and data.recipes) then return true end
    local entry = data.recipes[spell]
    if not (entry and entry.v and entry.n == nil) then return false end
    local sources = ns.RecipeSourceText
    if not (sources and sources.Vendors) then return true end
    if faction == nil then faction = Compat.Faction() or nil end
    local side = faction == "Alliance" and "Alliance" or faction == "Horde" and "Horde" or "either"
    local kept = buyable[side]
    if not kept then kept = {} buyable[side] = kept end
    local yes = kept[spell]
    if yes == nil then
        yes = sources.Vendors(spell, side ~= "either" and side or nil)[1] ~= nil
        kept[spell] = yes
    end
    return yes
end

-- Whether a recipe you don't know can be got, for the Leveling tab's road: a pattern a vendor of your
-- side sells for coin, or for coin and a standing (Friendly to Exalted; not one that wants another
-- currency); or a dropped pattern that can be bought at the auction house (Data.patterns: not bound
-- when picked up). A quest's, and one only the other side's vendors sell, count once you have them.
function Professions.Gettable(recipe, faction)
    local how = recipe.how
    if how ~= 2 and how ~= 3 then return false end
    local data = ns.RecipeSources
    local entry = data and data.recipes and data.recipes[recipe.spell]
    if how == 2 or (entry and entry.v) then
        if Professions.Buyable(recipe.spell, faction) then return true end
        local sources = ns.RecipeSourceText
        if entry and entry.v and (entry.n or 0) >= 4 and sources and sources.Vendors
            and sources.Vendors(recipe.spell, faction)[1] ~= nil then
            return true
        end
    end
    return how == 3 and Data.patterns ~= nil and Data.patterns[recipe.spell] ~= nil
end

-- Whether a recipe you don't know is open to one way on from a fork in the Professions page's road: a pattern a
-- vendor of your side sells for coin alone, as on the road anywhere; and for "coin", a dropped pattern bought
-- at the auction house (Data.patterns: not bound when picked up), or for "standing", one a vendor of your side
-- sells for coin and a standing (RecipeSourceText.Asks); with `only` (a faction's ID), a standing with that
-- faction. Never one only the other side's vendors sell.
function Professions.Opens(recipe, kind, faction, only)
    local how = recipe.how
    if how ~= 2 and how ~= 3 then return false end
    if how == 2 and Professions.Buyable(recipe.spell, faction) then return true end
    if kind == "coin" then return how == 3 and Data.patterns ~= nil and Data.patterns[recipe.spell] ~= nil end
    local sources = ns.RecipeSourceText
    if kind ~= "standing" or not (sources and sources.Asks) then return false end
    local least, with = sources.Asks(recipe.spell, faction)
    return least ~= nil and (only == nil or with == only)
end

-- How many of a recipe the bags hold enough for.
function Professions.CanMake(recipe)
    local most
    for _, reagent in ipairs(recipe.reagents) do
        local have = Compat.ItemCount(reagent.item, false)
        local n = math.floor(have / reagent.count)
        most = most and math.min(most, n) or n
    end
    return most or 0
end

-- Mining's skill comes from mining ore, not from smelting, so its road is
-- the veins to mine: each from the skill classic WoW sets, a sure point for
-- its first 25 skill, then fewer until it's grey 100 past it. Only the
-- common veins; the ore names the icon. Each is shaped like a recipe.
local MINING = 186
local VEINS = {
    { "Copper Vein", 1, 2770 }, { "Tin Vein", 65, 2771 }, { "Iron Deposit", 125, 2772 },
    { "Mithril Deposit", 175, 3858 }, { "Small Thorium Vein", 245, 10620 }, { "Rich Thorium Vein", 275, 10620 },
}
local veins
local function Veins()
    if not veins then
        veins = {}
        for i, v in ipairs(VEINS) do
            veins[i] = { label = v[1], learn = v[2], yellow = v[2] + 25, grey = v[2] + 100, item = v[3], reagents = {}, how = 1, vein = true }
        end
    end
    return veins
end

function Professions.IsGathering(line) return line == MINING end

-- The specialisation a recipe needs before a trainer will teach it (Goblin
-- or Gnomish Engineer, Armorsmith, Tribal Leatherworking and the rest), as
-- that specialisation's spell, or nil. The road counted these as any
-- trainer's recipes: Blacksmithing's went through Truesilver Breastplate, an
-- Armorsmith's, and Leatherworking's through Frostsaber Boots, a Tribal
-- Leatherworker's. Now one is on the road only once you know it.
function Professions.Needs(recipe)
    return Data.needs and recipe.spell and Data.needs[recipe.spell] or nil
end

-- The tools a road makes. Where a step needs a tool that nothing you hold (`held`), and no tool made
-- earlier on the road, does the work of, the lowest tool that does is made first: a step of its own
-- in front of it, marked `tool` (its kind). Put in once the cheapest road is found, so no other step
-- moves. While it's orange there it gives a point, and the step it's in front of starts a point
-- later; past that it counts none, from and to the same skill. `toolFor` is how far the road needs
-- it: the end of the last step needing it before the road makes a higher one.
local function AddTools(line, steps, known, held)
    if not Data.tools then return steps end
    local have, out = {}, {}
    for i, kind in ipairs(held) do have[i] = kind end
    for _, step in ipairs(steps) do
        for _, need in ipairs(ToolsOf(step.recipe.spell) or {}) do
            local tool = not Covered(have, need) and ToolMaker(line, need)
            if tool then
                local at = step.from
                local point = Chance(tool, at) >= 1 and 1 or 0
                -- The Runed Copper Rod's recipe comes with the profession: nothing to learn.
                local learn = not known(tool.spell) and tool.how ~= 0
                local kind = Data.toolItems[tool.item]
                out[#out + 1] = { from = at, to = at + point, recipe = tool, exact = 1, spread = 0, learn = learn,
                                  buy = learn and tool.how == 2, tool = kind }
                have[#have + 1] = kind
                if point == 1 then
                    local chance = Chance(step.recipe, at)
                    step.from = at + 1
                    step.exact = math.max(0, step.exact - 1 / chance)
                    step.spread = math.max(0, step.spread - (1 - chance) / (chance * chance))
                end
            end
        end
        if step.from < step.to then out[#out + 1] = step end
    end
    for i, step in ipairs(out) do
        if step.tool then
            local to = step.to
            for j = i + 1, #out do
                local later = out[j]
                if later.tool then break end
                for _, need in ipairs(ToolsOf(later.recipe.spell) or {}) do
                    if Does(step.tool, need) then to = later.to end
                end
            end
            step.toolFor = to
        end
    end
    return out
end

-- Each material's total over a road's steps (by their `crafts`), and a bolt or bar you're short of adds what
-- it's made from: the first result, then those it adds.
local function Totals(line, steps)
    local totals = {}
    for _, step in ipairs(steps) do
        for _, reagent in ipairs(step.recipe.reagents) do
            totals[reagent.item] = (totals[reagent.item] or 0) + reagent.count * step.crafts
        end
    end
    local made = {}
    for item, need in pairs(totals) do
        local recipe = Makes(line, item)
        local short = need - Compat.ItemCount(item, true)
        if recipe and short > 0 then
            local times = math.ceil(short / math.max(1, recipe.makes or 1))
            for _, reagent in ipairs(recipe.reagents) do
                made[reagent.item] = (made[reagent.item] or 0) + reagent.count * times
            end
        end
    end
    for item, need in pairs(made) do totals[item] = (totals[item] or 0) + need end
    return totals, made
end

-- The road from skill to target. known(spell) says whether a recipe is
-- learned; trainer recipes can be learned along the way, and a pattern a
-- vendor sells for coin can be bought (it counts as half again as costly,
-- so it's picked only when it's clearly better or nothing else gives a
-- point). Dropped and quest patterns, ones a vendor wants more than coin
-- for, and ones that need a specialisation count only once you have them. `breakAt` is a skill no step
-- runs across (the one the next rank is learned at), so the road can say
-- what to do there. Returns the steps ({ from, to, recipe, crafts, safe,
-- learn, buy }: crafts is how many it takes on average, safe how many
-- cover nine times in ten), each reagent's total, the skill where it
-- stopped short if it did, and the materials added for bolts and bars
-- you're short of. A tool a step needs (an enchant's rod) is a step of its own (AddTools).
--
-- `sell` true counts what the crafts sell for and picks by it; left out or false, it doesn't, and the
-- Professions page, the panel and the fishing guide never ask it to. Only on a priced road. `how`,
-- for Crafting profit's Leveling tab, may hold: `priced`, to price the road whatever "Price the road"
-- says; `copies`, how many of one item count at the auction price (AUCTION_COPIES when left out);
-- `tally`, to add up what the crafts would bring back on a road that doesn't pick by it (the cheapest
-- road, so the two can be weighed); and `keep` false, to leave the step in hand as it was, so the tab
-- never moves the Professions page's road; and `every`, for that tab alone: the road may take every
-- recipe you can get (Gettable), none whose materials wait on a long cooldown (Barred), and on a priced
-- step a green recipe where its cost a point beats the yellow one's; a pattern to get is counted once,
-- its step's `pattern` (copper, or false where no price is known). Counting or adding up, each step also has `spent` (what
-- its crafts' materials cost, as Crafting profit prices a craft; nil while one has no price), `back`
-- (what its crafts bring back when sold), `auction` (whether any of that is at the auction price, not
-- only a vendor's), `atAuction` (how many copies are), `kept` (how many the road's own steps use as a
-- material, so not sold) and `net` (its item's auction price after the cut, false where none beats a
-- vendor's); and a fifth result has the road's `spent` and `back` added
-- up, with `unpriced`, how many steps had no cost.
function Professions.Plan(line, skill, target, known, breakAt, sell, how)
    how = type(how) == "table" and how or {}
    local pricing = Priced() or (how.priced == true and ns.ItemPrices ~= nil)
    priced, seen, whole = pricing, pricing and {} or nil, {}
    every = how.every == true
    opening = (how.open == "coin" or how.open == "standing") and how.open or nil
    openFaction = opening == "standing" and tonumber(how.faction) or nil
    selling = pricing and sell == true
    local tally = selling or (pricing and how.tally == true)
    copies = math.max(0, math.floor(tonumber(how.copies) or Professions.AUCTION_COPIES))
    sales, inside = tally and {} or nil, nil
    -- Only the recipes that could be a step of this road: one still short of a few points a craft at
    -- the skill it starts from (a recipe only gets less likely to give a point as you go), and one
    -- you know or could learn before the cap. At 158 most of Leatherworking's are neither, and
    -- looking at them all at every point of the road made a switch between professions lag. The
    -- road it finds is the same.
    local recipes = {}
    for _, recipe in ipairs(line == MINING and Veins() or Professions.Recipes(line) or {}) do
        if Chance(recipe, skill) >= Professions.LEAST and (recipe.vein or recipe.learn < target or known(recipe.spell)) then
            recipes[#recipes + 1] = recipe
        end
    end
    -- Nothing is kept back while the road is first found: a craft counts as sold unless the road
    -- itself uses it, which is known once the road is (below). Counting every material of every
    -- recipe it could take as kept left the Rugged Armor Kit unsold, as two recipes nobody's road
    -- takes use it.
    if tally then inside = {} end
    -- The step in hand, as the last road had it, until the skill reaches its end: the road
    -- starts on it and keeps it unless another beats it by STAY, the rule a road already keeps
    -- to from one point to the next. So two near-equal steps don't trade places from one look to
    -- the next, or across a /reload. One that's grey, no longer known or no longer priced isn't
    -- among what the road may take, and is let go.
    -- Kept in memory instead while a beta pretends a side or a skill (Pretend.Kept).
    local pretendHands = ns.Pretend and ns.Pretend.Kept and ns.Pretend.Kept("roadHand")
    local hands = pretendHands or (type(ns.char) == "table" and type(ns.char.roadHand) == "table" and ns.char.roadHand or nil)
    -- Counting sales, the road keeps a step in hand of its own, so turning the option off gives
    -- back the road as it was without it.
    local slot = selling and ("sell" .. line) or line
    -- A fork's way starts from no step in hand: the page's road keeps its own.
    local hand = not opening and hands and type(hands[slot]) == "table" and hands[slot] or nil
    local held
    if hand and type(hand.to) == "number" and hand.to > skill then
        for _, recipe in ipairs(recipes) do
            if recipe.spell == hand.spell then held = recipe break end
        end
    end
    -- A recipe that needs a tool you'd have to make is open only from the skill that tool is
    -- learned at: some of Enchanting's are learned before the Arcanite rod they need.
    local holding = Professions.ToolsHeld()
    local toolFrom = {}
    for _, recipe in ipairs(recipes) do
        for _, need in ipairs(ToolsOf(recipe.spell) or {}) do
            local tool = not Covered(holding, need) and ToolMaker(line, need)
            if tool and not known(tool.spell) then toolFrom[recipe] = math.max(toolFrom[recipe] or 0, tool.learn) end
        end
    end
    -- What's in your bags and bank comes off a craft's cost until the road has used it up: by
    -- the rough worth nearly all of it, priced only the auction house's cut (LetOff). Not
    -- counting, it's all bought.
    local function Stock(counting)
        return setmetatable({}, { __index = function(t, item)
            local n = counting and Compat.ItemCount(item, true) or 0
            rawset(t, item, n)
            return n
        end })
    end
    -- A recipe the road may take at a skill: one you know, or one a trainer teaches or a
    -- vendor of your side sells for coin, once your skill reaches it.
    -- On the Leveling tab's roads (`every`), also one you can get otherwise (Gettable), and never one
    -- that waits on a long cooldown, known or not.
    local faction = Compat.Faction() or nil
    local gettable = {}
    local function Open(recipe, mine, at)
        if (toolFrom[recipe] or 0) > at then return false end
        if (every or opening) and Barred(recipe) then return false end
        if mine then return true end
        if Professions.Needs(recipe) or recipe.learn > at then return false end
        if recipe.how == 1 then return true end
        if opening then
            local can = gettable[recipe]
            if can == nil then
                can = Professions.Opens(recipe, opening, faction, openFaction)
                gettable[recipe] = can
            end
            return can
        end
        if every then
            local can = gettable[recipe]
            if can == nil then
                can = Professions.Gettable(recipe, faction)
                gettable[recipe] = can
            end
            return can
        end
        return recipe.how == 2 and Professions.Buyable(recipe.spell, faction)
    end
    -- A recipe whose pattern is got, not learned at a trainer; and what that costs, looked up once a road.
    local function Fetched(recipe)
        return recipe.how == 2 or ((every or opening) and recipe.how == 3)
    end
    local costs = {}
    local function Pattern(recipe)
        if not (every or opening) then return PatternPrice(recipe.spell) end
        local cost = costs[recipe]
        if cost == nil then
            cost = PatternCost(recipe) or false
            costs[recipe] = cost
        end
        return cost or nil
    end
    -- The road a point at a time from `stock`: its steps, the skill it reached, and whether
    -- anything you have made a recipe cheaper.
    local function Walk(stock)
        local used = false
        -- Counting sales: how many of each item the road has made so far.
        local counted = {}
        local function Cost(recipe)
            local w = Weight(line, recipe)
            for _, reagent in ipairs(recipe.reagents) do
                local owned = math.min(stock[reagent.item], reagent.count)
                if owned > 0 and not Data.vendor[reagent.item] then
                    used = true
                    w = w - owned * ItemWeight(line, reagent.item) * LetOff()
                end
            end
            -- Counting sales, what it brings back comes off too, to the floor and no further.
            w = Net(line, recipe, counted[recipe.item], w)
            -- Never below 1. Priced, a craft that sells for what goes in costs next to nothing
            -- before what you own comes off, and a cost below nothing made the recipe with the
            -- smaller chance of a point look the better one.
            return math.max(1, w)
        end
        local steps = {}
        local s = skill
        local staying = held
        while s < target do
            local best, bestCost
            local fair, fairCost
            local slow, slowCost
            local stayCost, stayFair, staySlow
            -- Real prices decide this step if any recipe it could take has them all.
            if pricing then
                priced = false
                for _, recipe in ipairs(recipes) do
                    if Open(recipe, recipe.vein or known(recipe.spell), s) and Chance(recipe, s) >= Professions.LEAST
                        and AllPriced(line, recipe) then
                        priced = true
                        break
                    end
                end
            end
            for _, recipe in ipairs(recipes) do
                local mine = recipe.vein or known(recipe.spell)
                -- A recipe you know counts whatever skill the data says it's
                -- learned at (some are taught earlier than that); one from a
                -- trainer counts once your skill reaches it.
                if Open(recipe, mine, s) then
                    local chance = Chance(recipe, s)
                    -- The last few points before a recipe goes grey take ten
                    -- crafts or more each: that's no way forward, so the road
                    -- stops there and says so.
                    if chance >= Professions.LEAST and (not priced or AllPriced(line, recipe)) then
                        local cost = Cost(recipe) / chance + (mine and 0 or 0.01)
                        if not mine and Fetched(recipe) then
                            -- Priced, a pattern to buy adds its price, shared by the
                            -- points it can give before it turns green; else it
                            -- counts half again as costly.
                            local pattern = priced and Pattern(recipe)
                            if pattern then
                                cost = cost + pattern / math.max(1, math.floor((recipe.yellow + recipe.grey) / 2) - s)
                            else
                                cost = cost * 1.5
                            end
                        end
                        local wait = Professions.Wait(recipe)
                        if wait then
                            if not slow or cost < slowCost then slow, slowCost = recipe, cost end
                        else
                            if not best or cost < bestCost then best, bestCost = recipe, cost end
                            if chance >= Professions.GREEN and (not fair or cost < fairCost) then fair, fairCost = recipe, cost end
                        end
                        if recipe == staying then stayCost, stayFair, staySlow = cost, chance >= Professions.GREEN, wait end
                    end
                end
            end
            -- One with a wait only when nothing else gives a point, and the one in
            -- hand isn't kept for being in hand if it has a wait.
            if best then
                if staySlow then stayCost = nil end
            else
                best, bestCost = slow, slowCost
            end
            if not best then break end
            -- Yellow and orange before green: a green one only as a last resort,
            -- and the one in hand isn't kept once it has gone green. Not on the Leveling tab's
            -- priced steps, where the cost a point decides: Runecloth Cuffs at under half a chance
            -- cost a few silver a point, the Mooncloth Robe that was taken for being yellow 205g a craft.
            if fair and not (every and priced) then
                best, bestCost = fair, fairCost
                if not stayFair then stayCost = nil end
            end
            -- The recipe already being made is kept while it costs little more
            -- than the best, so the road is a few long steps, not one craft of
            -- this between two runs of that.
            if stayCost and stayCost <= bestCost * Professions.STAY then best = staying end
            staying = best
            local chance = Chance(best, s)
            local crafts = 1 / chance
            -- How far the count can stray: each point takes one craft in
            -- `chance`, so the spread of a point is (1 - chance) / chance^2.
            local spread = (1 - chance) / (chance * chance)
            for _, reagent in ipairs(best.reagents) do
                stock[reagent.item] = math.max(0, stock[reagent.item] - reagent.count * crafts)
            end
            local made = selling and best.item and (counted[best.item] or 0) or nil
            if made then counted[best.item] = made + crafts * math.max(1, best.makes or 1) end
            local last = steps[#steps]
            if last and last.recipe == best and s ~= breakAt then
                last.to, last.exact, last.spread = s + 1, last.exact + crafts, last.spread + spread
            else
                local learn = not best.vein and not known(best.spell)
                steps[#steps + 1] = { from = s, to = s + 1, recipe = best, exact = crafts, spread = spread,
                                      learn = learn, buy = learn and Fetched(best) }
                if selling then steps[#steps].made = made end
            end
            s = s + 1
        end
        FoldShort(line, steps, Open, known, breakAt, pricing, held)
        return steps, s, used
    end
    -- What a road comes to, counting what you have once, in the order the road uses it: the
    -- same measure for either road. A pattern to buy adds its price, or half again.
    local function Spend(steps, mode)
        priced = mode
        local left, total = Stock(true), 0
        local counted = {}
        for _, step in ipairs(steps) do
            local recipe = step.recipe
            local before = total
            total = total + 100 * step.exact
            for _, reagent in ipairs(recipe.reagents) do
                local need = reagent.count * step.exact
                local owned = Data.vendor[reagent.item] and 0 or math.min(left[reagent.item], need)
                left[reagent.item] = left[reagent.item] - owned
                total = total + (need - owned * LetOff()) * ItemWeight(line, reagent.item)
            end
            -- Counting sales, what the step's crafts bring back comes off its materials, to nothing at most.
            if selling and mode and recipe.item then
                local made = counted[recipe.item] or 0
                local back = Credit(recipe, made, step.exact)
                counted[recipe.item] = made + step.exact * math.max(1, recipe.makes or 1)
                if back > 0 then total = before + 100 * step.exact + math.max(0, total - before - 100 * step.exact - back) end
            end
            if step.buy then
                total = total + (mode and Pattern(recipe) or 0.5 * Weight(line, recipe) * step.exact)
            end
        end
        return total
    end
    -- Spending what you have as soon as a recipe can use it isn't always where it saves most: at
    -- 158 Leatherworking took 34 Thick Leather you had for Thick Armor Kit at 175, while
    -- Guardian Gloves still gave a point a craft, went back to the Gloves, then bought Thick
    -- Leather for the same Kits at 194. So where what you have changed the road and it goes back
    -- to a recipe it left, the road is found again as if you had nothing, and the one that comes
    -- to less, counting what you have either way, is kept. Only then: finding it twice every
    -- time took twice as long.
    local steps, s, used = Walk(Stock(true))
    -- Counting sales, a road that sold what it then uses (bolts it makes, then a robe of them) is
    -- found once more with those materials kept: they come back as a robe, not as bolts sold.
    if selling then
        local makes, keep, again = {}, {}, false
        for _, step in ipairs(steps) do
            if step.recipe.item then makes[step.recipe.item] = true end
        end
        for _, step in ipairs(steps) do
            for _, reagent in ipairs(step.recipe.reagents) do
                if makes[reagent.item] then keep[reagent.item], again = true, true end
            end
        end
        if again then
            inside = keep
            steps, s, used = Walk(Stock(true))
        end
    end
    local back = false
    if used then
        local left = {}
        for i, step in ipairs(steps) do
            if left[step.recipe] then back = true break end
            if steps[i + 1] and steps[i + 1].recipe ~= step.recipe then left[step.recipe] = true end
        end
    end
    if back then
        local plain, plainAt = Walk(Stock(false))
        if plainAt >= s then
            local mode = pricing
            for _, list in ipairs({ steps, plain }) do
                for _, step in ipairs(list) do
                    if mode and not AllPriced(line, step.recipe) then mode = false end
                end
            end
            if Spend(plain, mode) < Spend(steps, mode) then steps, s = plain, plainAt end
        end
    end
    steps = AddTools(line, steps, known, holding)
    for _, step in ipairs(steps) do
        step.crafts = math.ceil(step.exact - 0.01)
        -- Enough for nine tries in ten: the average and 1.28 spreads more.
        step.safe = math.max(step.crafts, math.ceil(step.exact + 1.2816 * math.sqrt(step.spread) - 0.01))
    end
    local totals, made = Totals(line, steps)
    -- Counting sales, or adding them up: each step's two numbers, gold spent on materials and gold
    -- back, and the road's.
    -- Copies the road's own steps use as a material are kept back (`kept`), as many as they use; the
    -- rest sell as any craft does.
    local sale
    if tally then
        sale = { spent = 0, back = 0, unpriced = 0, patterns = 0 }
        local counted, uses, fetched = {}, {}, {}
        for _, step in ipairs(steps) do
            for _, reagent in ipairs(step.recipe.reagents) do
                uses[reagent.item] = (uses[reagent.item] or 0) + reagent.count * step.crafts
            end
        end
        inside = nil
        local price = ns.CraftProfit and ns.CraftProfit.CraftPrice
        for _, step in ipairs(steps) do
            local recipe = step.recipe
            local cost = price and not recipe.vein and price(recipe) or nil
            step.spent = cost and cost * step.crafts or nil
            -- On the Leveling tab's roads, a pattern to get is counted once, with the first step of it.
            if every and step.buy and not fetched[recipe] then
                fetched[recipe] = true
                local pattern = Pattern(recipe)
                step.pattern = pattern or false
                if pattern then
                    sale.patterns = sale.patterns + 1
                    if step.spent then step.spent = step.spent + pattern else sale.spent = sale.spent + pattern end
                end
            end
            local each = math.max(1, recipe.makes or 1)
            local count = step.crafts * each
            local kept = recipe.item and math.min(count, uses[recipe.item] or 0) or 0
            if kept > 0 then uses[recipe.item] = uses[recipe.item] - kept end
            local back, first, net = Credit(recipe, recipe.item and counted[recipe.item] or 0, (count - kept) / each)
            step.back, step.auction, step.atAuction, step.net = math.floor(back + 0.5), first > 0, first, net
            step.kept = kept
            if recipe.item then counted[recipe.item] = (counted[recipe.item] or 0) + count - kept end
            if step.spent then sale.spent = sale.spent + step.spent else sale.unpriced = sale.unpriced + 1 end
            sale.back = sale.back + step.back
        end
    end
    priced = false
    -- What's in hand now, for the next road: one a profession. Never a tool: it's put in afresh.
    local first
    for _, step in ipairs(steps) do
        if not step.tool then
            first = step
            break
        end
    end
    local inHand = first and first.recipe.spell and { spell = first.recipe.spell, to = first.to } or nil
    local keep = how.keep ~= false
    if keep and pretendHands then
        pretendHands[slot] = inHand
    elseif keep and type(ns.char) == "table" then
        ns.char.roadHand = hands or {}
        ns.char.roadHand[slot] = inHand
    end
    selling, sales, inside, copies, every, opening = false, nil, nil, Professions.AUCTION_COPIES, false, nil
    openFaction = nil
    return steps, totals, s < target and s or nil, made, sale
end

-- A fork in the Professions page's road. From the first step that takes a recipe with a long wait in it (the
-- Mooncloth Robe: four days a Mooncloth), or from where the road stops short, a way on by the patterns
-- bought at the auction house too, where that takes the road at least as far: the way that needs no
-- standing. Its first step is the fork's stretch, and after it is that way's road again. Over the stretch,
-- a way more for each faction whose vendors sell your side a pattern that could be a step of it, with that
-- faction's patterns alone, where it makes the whole stretch; only where no faction makes it alone, one way
-- with every faction's patterns (`mixed`), if that does. The road forks where there are two ways or more;
-- nowhere else does it change, and the planner runs for a faction only where the auction way has found a
-- stretch.
-- `steps` and `stuck` are what Plan gave for the other arguments. Nil where there's no fork; else { from, to,
-- before (the road's steps up to `from`), ways, after (the steps from `to` on), stuck, key, runs }. `ways` is
-- the list of ways from `from` to `to`, cheapest first (one with a price not seen after those with all
-- seen; at the same cost the auction way, then by faction ID), each { id ("auction", the faction's ID, or a
-- mixed way's IDs joined by "+"), faction (its ID; nil for the auction and a mixed way), factions (the IDs it
-- needs, lowest first), standing (the highest it asks, 4 Friendly to 7 Exalted; nil where none), mixed,
-- steps (its stops), cost (copper: materials and patterns), unseen (true where a price in it wasn't seen, so
-- the cost leaves it out), crafts, needs = { { standing, faction, vendor } }, standings (how many factions),
-- taken }: the first is marked taken until ForkPick moves the mark. `key` is which stretch it is, so a way
-- picked is dropped when the stretch changes; `runs` how many times the planner ran for it (the auction way's,
-- one a faction in `tried`, and one more where a mixed way was looked for).
function Professions.Fork(line, skill, target, known, breakAt, steps, stuck)
    if line == MINING or not Data or not Professions.Recipes(line) then return nil end
    local from, cut
    for i, step in ipairs(steps) do
        if not step.recipe.vein and Barred(step.recipe) then
            from, cut = step.from, i
            break
        end
    end
    if not from then from, cut = stuck, #steps + 1 end
    if not from or from >= target or from < skill then return nil end
    local coin = { Professions.Plan(line, from, target, known, breakAt, false, { keep = false, open = "coin" }) }
    local tail, reach = coin[1], coin[3] or target
    if #tail == 0 or reach < (stuck or target) then return nil end
    -- The stretch: the way on's first step (with a rod it needs first).
    local last
    for i, step in ipairs(tail) do
        if not step.tool then last = i break end
    end
    if not last or tail[last].to <= from then return nil end
    local to = tail[last].to
    local faction = Compat.Faction() or nil
    local sources = ns.RecipeSourceText
    local price = ns.CraftProfit and ns.CraftProfit.running and ns.CraftProfit.CraftPrice
    local function Way(list)
        local way = { steps = list, cost = 0, unseen = false, crafts = 0, needs = {}, standings = 0, factions = {},
                      mixed = false, taken = false }
        local seenFaction = {}
        for _, step in ipairs(list) do
            local recipe = step.recipe
            way.crafts = way.crafts + step.crafts
            local each = price and price(recipe) or nil
            if each then way.cost = way.cost + each * step.crafts else way.unseen = true end
            if step.buy then
                local pattern = PatternCost(recipe)
                if pattern then way.cost = way.cost + pattern else way.unseen = true end
                local least, with, who
                if sources and sources.Asks then least, with, who = sources.Asks(recipe.spell, faction) end
                if least then
                    way.needs[#way.needs + 1] = { standing = least, faction = with, vendor = who }
                    way.standing = math.max(way.standing or 0, least)
                    -- Factions by their ID; one the data doesn't name counts by its vendor.
                    local id = with or ("vendor " .. tostring(who and who.id))
                    if not seenFaction[id] then
                        seenFaction[id] = true
                        way.standings = way.standings + 1
                        if with then way.factions[#way.factions + 1] = with end
                    end
                end
            end
        end
        table.sort(way.factions)
        return way
    end
    local stretch, after = {}, {}
    for i, step in ipairs(tail) do
        if i <= last then stretch[#stretch + 1] = step else after[#after + 1] = step end
    end
    local auction = Way(stretch)
    auction.id = "auction"
    local ways, runs = { auction }, 1
    -- The factions worth a run: those whose vendors sell your side a pattern you don't know that could be a
    -- step of the stretch (learned before its end, still giving a point at its start, no long wait in it, no
    -- specialisation needed); `loose`, one such pattern whose faction the data doesn't name.
    local candidates, listed, loose = {}, {}, false
    if sources and sources.Asks then
        for _, recipe in ipairs(Professions.Recipes(line)) do
            if (recipe.how == 2 or recipe.how == 3) and recipe.learn < to and not known(recipe.spell)
                and Chance(recipe, from) >= Professions.LEAST and not Professions.Needs(recipe) and not Barred(recipe) then
                local least, with = sources.Asks(recipe.spell, faction)
                if least and with and not listed[with] then
                    listed[with] = true
                    candidates[#candidates + 1] = with
                elseif least and not with then
                    loose = true
                end
            end
        end
    end
    table.sort(candidates)
    -- A way over the stretch with one faction's patterns (`id`), or every faction's (nil); nil where it falls
    -- short or takes none of them.
    local function Standing(id)
        runs = runs + 1
        local list = Professions.Plan(line, from, to, known, breakAt, false, { keep = false, open = "standing", faction = id })
        if #list == 0 or list[#list].to < to then return nil end
        local way = Way(list)
        return way.standings > 0 and way or nil
    end
    for _, id in ipairs(candidates) do
        local way = Standing(id)
        if way then
            way.id, way.faction = id, id
            ways[#ways + 1] = way
        end
    end
    if #ways == 1 and (#candidates > 1 or loose) then
        local way = Standing(nil)
        if way and way.standings == 1 and way.factions[1] then
            way.id, way.faction = way.factions[1], way.factions[1]
        elseif way then
            way.id, way.mixed = #way.factions > 0 and table.concat(way.factions, "+") or "standing", true
        end
        ways[#ways + 1] = way
    end
    if #ways < 2 then return nil end
    local function Order(way) return type(way.id) == "number" and way.id or (way.id == "auction" and -1 or math.huge) end
    table.sort(ways, function(a, b)
        if a.unseen ~= b.unseen then return b.unseen end
        if not a.unseen and a.cost ~= b.cost then return a.cost < b.cost end
        if Order(a) ~= Order(b) then return Order(a) < Order(b) end
        return tostring(a.id) < tostring(b.id)
    end)
    ways[1].taken = true
    local before = {}
    for i = 1, cut - 1 do before[i] = steps[i] end
    -- The stretch is known by where its ways meet: the same as you go along it, though its start moves with you.
    return { from = from, to = to, before = before, ways = ways, after = after, stuck = coin[3], key = tostring(to), runs = runs,
             tried = candidates }
end

-- Which of a fork's ways a pick saved for it names, as its place in `fork.ways`, and that way marked taken. A
-- pick is { key, way }: the stretch (the fork's `key`) and what the way is (its `id`: "auction" or a faction's
-- ID). One saved when a fork had two ways, { key, taken = 1 or 2 }, is converted in place first: 1 the
-- auction way, 2 the cheapest of the others; read again it's already converted. The cheapest (the first)
-- where the pick names a way the fork no longer has, or none; and where it's for another stretch, the second
-- result is false, so it can be dropped.
function Professions.ForkPick(fork, pick)
    local index, same = 1, type(pick) == "table" and pick.key == fork.key
    if same then
        if pick.way == nil and pick.taken ~= nil then
            local way = "auction"
            if pick.taken == 2 then
                for _, w in ipairs(fork.ways) do
                    if w.id ~= "auction" then way = w.id break end
                end
            end
            pick.way, pick.taken = way, nil
        end
        for i, w in ipairs(fork.ways) do
            if w.id == pick.way then index = i break end
        end
    end
    for i, w in ipairs(fork.ways) do w.taken = i == index end
    return index, same
end

-- The road's steps with a fork's way `taken` (its place in `fork.ways`; left out, the way marked taken) in
-- place of its stretch; and its totals and stopping point, as Plan gives them. A way that goes on with the
-- recipe the road was making when the ways part (Runecloth Cuffs to 285 before Venomspew Gloves) is one step
-- of it with the one before, not two stops of the same recipe side by side.
function Professions.ForkRoad(line, fork, taken)
    local way = fork.ways[taken]
    if not way then
        for _, w in ipairs(fork.ways) do if w.taken then way = w break end end
    end
    way = way or fork.ways[1]
    local steps = {}
    for _, step in ipairs(fork.before) do steps[#steps + 1] = step end
    for i, step in ipairs(way.steps) do
        local last = steps[#steps]
        if i == 1 and last and last.recipe == step.recipe and last.to == step.from and not last.tool and not step.tool
            and last.exact and step.exact then
            local exact, spread = last.exact + step.exact, (last.spread or 0) + (step.spread or 0)
            local crafts = math.ceil(exact - 0.01)
            steps[#steps] = { from = last.from, to = step.to, recipe = step.recipe, exact = exact, spread = spread, crafts = crafts,
                              safe = math.max(crafts, math.ceil(exact + 1.2816 * math.sqrt(spread) - 0.01)),
                              learn = last.learn, buy = last.buy }
        else
            steps[#steps + 1] = step
        end
    end
    for _, step in ipairs(fork.after) do steps[#steps + 1] = step end
    local totals = Totals(line, steps)
    return steps, totals, fork.stuck
end

-- Crafting profit's Leveling tab's two roads, each as Plan's results in a list: the cheapest to buy,
-- its sales only added up, and the one counting what its crafts sell for. Both weigh every recipe you
-- can get and none that waits on a long cooldown (`every`). The counting road never ends dearer than
-- the cheapest after selling: each is found a point at a time and priced whole after, so on a few price
-- sets it could (Tailoring: 2g to 28g dearer, red "more in the end"), and where it would, the cheapest
-- is the road too, and the tab says counting sales changes nothing here. Neither moves the page's road.
function Professions.LevelRoads(line, skill, cap, known, rankAt, copies)
    local cheap = { Professions.Plan(line, skill, cap, known, rankAt, false,
        { priced = true, tally = true, copies = copies, keep = false, every = true }) }
    local road = { Professions.Plan(line, skill, cap, known, rankAt, true, { priced = true, copies = copies, every = true }) }
    local a, b = cheap[5], road[5]
    if a and b and a.unpriced == 0 and b.unpriced == 0 and b.spent - b.back > a.spent - a.back then road = cheap end
    return cheap, road
end

-- Where two roads over the same skills part (the one counting sales, `road`, against the cheapest,
-- `other`): for each step of `road`, what of `other` it takes the place of. A list a step, empty
-- where `other` takes the same recipe over those skills; each entry is `other`'s recipe over the
-- skills the two share (`from`, `to`), with `whole` and `crafts` where all of that step of `other`
-- falls inside this one, so it can be named by its count, and part of one by its skills. A step
-- that gives no point (a rod made past orange) takes nothing's place. Also whether the two are the
-- same road throughout: the same steps, recipes and skills.
local function RecipeKey(recipe) return recipe and (recipe.spell or recipe.label) end
function Professions.InPlaceOf(road, other)
    road, other = road or {}, other or {}
    local marks, same = {}, #road == #other
    for i, step in ipairs(road) do
        local list = {}
        for _, o in ipairs(other) do
            local from, to = math.max(step.from, o.from), math.min(step.to, o.to)
            if to > from and RecipeKey(o.recipe) ~= RecipeKey(step.recipe) then
                local all = o.from >= step.from and o.to <= step.to
                list[#list + 1] = { recipe = o.recipe, from = from, to = to, whole = all, crafts = all and o.crafts or nil }
            end
        end
        marks[i] = list
        local twin = other[i]
        if not (twin and RecipeKey(twin.recipe) == RecipeKey(step.recipe) and twin.from == step.from and twin.to == step.to) then
            same = false
        end
    end
    return marks, same
end
