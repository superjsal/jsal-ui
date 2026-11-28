-- Professions: where you stand in each, and a road to the next rank. The
-- road takes, level by level, the recipe that gets the next point for the
-- least worth of materials: one that's orange always gives a point; a
-- yellow or green one gives it less often the nearer it is to grey.
local _, ns = ...
local Compat = ns.Compat

-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end

local Professions = {}
ns.Professions = Professions

local Data = ns.ProfessionData

-- How many of an item your bags and bank hold. While the one road is worked out (Professions.OneRoad), each
-- count it reads is kept (`bagReads`), so a bag change that touches none of them leaves the road as it was.
local bagReads
local function Count(item)
    local n = Compat.ItemCount(item, true) or 0
    if bagReads then bagReads[item] = n end
    return n
end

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

-- The gathering professions, which have no recipes and no road, so Mine() leaves them out:
-- Herbalism and Skinning are primaries, Fishing a secondary.
local GATHERING = { [182] = "Herbalism", [393] = "Skinning", [356] = "Fishing" }

-- Your gathering professions from the game's list, in Mine's shape. For the cards that name
-- a character's professions; nothing that reads Mine() sees them.
function Professions.Gathering()
    local out = {}
    if not GetProfessions then return out end
    local count, places = Places(GetProfessions())
    for i = 1, count do
        local index = places[i]
        if index then
            local name, icon, skill, cap, _, _, line = GetProfessionInfo(index)
            if line and GATHERING[line] then
                out[#out + 1] = { line = line, name = GATHERING[line], game = name, icon = icon, skill = skill or 0, cap = cap or 0 }
            end
        end
    end
    return out
end

-- Where a profession sits on a card with room for few: crafting primaries first (they have a road
-- to 300), then the gathering ones, then Cooking, Fishing and First Aid. Both primaries are
-- always shown, and First Aid, which isn't one, gives way last.
local CARD_ORDER = { Herbalism = 2, Skinning = 3, Cooking = 4, Fishing = 5, ["First Aid"] = 6 }
-- A list of { name = ... } in that order. A copy; what's saved by an older version, with no
-- gathering in it, sorts the same.
function Professions.CardOrder(list)
    local out = {}
    for i, p in ipairs(list or {}) do out[i] = { p = p, at = i, rank = CARD_ORDER[p.name] or 1 } end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.at < b.at
    end)
    for i, o in ipairs(out) do out[i] = o.p end
    return out
end

-- What a character's cards list: its professions, gathering ones too, in the cards' order.
-- `real`: the game's list even while a beta pretends a skill.
function Professions.Cards(real)
    local mine = Professions.Mine(real)
    local pretend = not real and ns.Pretend and ns.Pretend.Professions and ns.Pretend.Professions()
    if pretend then return mine end
    local all = {}
    for _, p in ipairs(mine) do all[#all + 1] = p end
    for _, p in ipairs(Professions.Gathering()) do all[#all + 1] = p end
    return Professions.CardOrder(all)
end

-- The skill lines this character has now, as { [line] = true }: what it has kept of a profession it
-- has dropped isn't one. Nil when the game's list is empty (it can be, early at login), and then
-- what's kept all counts.
function Professions.Lines()
    local has
    for _, p in ipairs(Professions.Mine(true)) do
        has = has or {}
        has[p.line] = true
    end
    return has
end

-- When the game says the skills changed and the set of lines is not the one last seen, what is
-- shared with the guild and kept for crafting profit is made again, so a dropped profession goes
-- without opening a profession window.
local linesSeen
local function LinesKey()
    local list = {}
    for line in pairs(Professions.Lines() or {}) do list[#list + 1] = line end
    table.sort(list)
    return table.concat(list, ",")
end
if CreateFrame then
    local frame = CreateFrame("Frame")
    local function OnSkills()
        local key = LinesKey()
        if linesSeen == nil then
            linesSeen = key
            return
        end
        if key == linesSeen then return end
        linesSeen = key
        if ns.Crafters and ns.Crafters.Changed then ns.Crafters.Changed() end
        if ns.CraftProfit and ns.CraftProfit.Changed then ns.CraftProfit.Changed() end
    end
    frame:SetScript("OnEvent", Guard(OnSkills))
    pcall(frame.RegisterEvent, frame, "SKILL_LINES_CHANGED")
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

-- Tools: the rod an enchant needs, the Arclight Spanner an engineer's gadgets need, the Blacksmith Hammer a
-- smith's and an engineer's metalwork needs. Each recipe's kinds of tool, from the data, read once.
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
        if Count(item) > 0 then held[#held + 1] = kind end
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

-- The tool a vendor sells that does the work of `need` (the least mask, then the cheapest): its item and price
-- in copper, or nil where no vendor sells one (an Arclight Spanner is made). A Blacksmith Hammer is 18 copper
-- from a trade supplier. Kept per kind.
local toolShops = {}
local function ToolShop(need)
    local found = toolShops[need]
    if found == nil then
        found = false
        local least, price
        for item, copper in pairs(Data.toolShop or {}) do
            local kind = Data.toolItems and Data.toolItems[item]
            local mask = kind and Does(kind, need) and Data.toolKinds[kind][2]
            if mask and (not least or mask < least or (mask == least and (copper < price or (copper == price and item < found)))) then
                found, least, price = item, mask, copper
            end
        end
        toolShops[need] = found
    end
    if not found then return nil end
    return found, Data.toolShop[found]
end
Professions.ToolShop = ToolShop

-- A tool bought from a vendor, as a step's recipe: the item, nothing to make it of, and no point from it.
local boughtTools = {}
local function BoughtTool(item)
    local recipe = boughtTools[item]
    if not recipe then
        recipe = { item = item, reagents = {}, learn = 0, yellow = 0, grey = 0, how = 0, shop = true }
        boughtTools[item] = recipe
    end
    return recipe
end

-- Whether a recipe that makes a material can be made as the road would come by it: every tool it needs is one
-- you hold, one a vendor sells, or one the profession makes from something else. A Mote of Magic can't: it's
-- made with the Runed Copper Rod it goes into. (A Handful of Copper Bolts can, with the hammer the road buys.)
local function Workable(line, recipe)
    local needs = ToolsOf(recipe and recipe.spell)
    if not needs then return true end
    local held
    for _, need in ipairs(needs) do
        if not ToolShop(need) then
            local maker = ToolMaker(line, need)
            local circular = maker == nil or maker == recipe
            for _, reagent in ipairs(maker and maker.reagents or {}) do
                if reagent.item == recipe.item then circular = true end
            end
            if circular then
                held = held or Professions.ToolsHeld()
                if not Covered(held, need) then return false end
            end
        end
    end
    return true
end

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
-- Set by Plan for the one road and its Most profit way (`how.every`): the road may take every recipe you can
-- get, none that waits on a long cooldown, and a priced step is judged by its cost a point alone.
local every = false
-- Set by Plan for a way on from where the Professions page's road forks (Fork): "coin" opens the patterns
-- bought at the auction house, "standing" the ones a vendor sells for a standing, "plain" neither (a trainer's
-- recipes and a coin vendor's patterns alone); none takes a recipe that waits on a long cooldown, as `every`
-- doesn't. With "standing", `openFaction` (a faction's ID, from `how.faction`) keeps it to that faction's patterns.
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

-- Whether the one road leaves a recipe out for a long cooldown: its own, or one its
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

-- What makes an item, as the road counts it: on the one road and a fork's ways, nothing with a long wait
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
-- over the whole road, unless the road is asked for another number (the Professions page's road has a
-- box for it, Professions.Copies). A road that counted every copy went through 41 pieces of Turtle Scale armour,
-- and an auction house takes a few of one thing, not forty. The rest count at a vendor's price.
Professions.AUCTION_COPIES = 10

-- What a vendor pays for each item a recipe makes (`Data.sells`, in copper) and the ones that can't go
-- to the auction house (`Data.bound`) ship as one string, `Data.sellsPacked`, and become those two
-- tables the first time either is read; the dropped recipes' pattern items (`Data.patternsPacked`) become
-- `patterns` the same way, and every other recipe's pattern item (`Data.papersPacked`) `papers`. Only a road that counts or adds up what its crafts sell for, or takes a dropped
-- pattern, reads them, so until one is worked out they cost that string and no table. By item ID, each entry is the step from the item before in base
-- 36, then "." and the price in base 36 where a vendor pays anything, then "!" for one that's bound.
local function Unpack(data, key)
    if key == "patterns" or key == "papers" then
        local packed = rawget(data, key .. "Packed")
        if type(packed) ~= "string" then return nil end
        local patterns, spell = {}, 0
        for step, item in packed:gmatch("(%w+)%.(%w+)") do
            spell = spell + tonumber(step, 36)
            patterns[spell] = tonumber(item, 36)
        end
        rawset(data, key, patterns)
        rawset(data, key .. "Packed", nil)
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

-- What getting a recipe's pattern costs on the one road, in copper, or nil where no price is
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
-- The one road (`every`) and a fork's ways (`opening`), at a step no real price decides, count instead (Counted).
local plainWorth = {}
-- At a step no real price decides, on the one road and a fork's ways (Counting), a recipe is weighed by three
-- numbers a point that are never added together: the coin that's known (a vendor's price for a material, an
-- auction price where one was seen, and a pattern's price shared over its points), how many materials of no
-- price known it takes, and how many crafts. One is left out only where another is no worse in both the coin and
-- the count and better in one (Beats); of the rest, the one with the fewest crafts a point, as the guides break a
-- tie (Pick). So a material of no price known is never a guess at copper, and known coin is never traded against
-- materials of no price: at 1g a material, First Aid's road bought an 8g pattern for its last nine points to
-- save one Runecloth a craft; with the coin first, a spool of thread outweighed any number of cloth, and
-- Tailoring's and Leatherworking's roads left the guides' pieces for ones of more cloth or more hides.
local function Counting()
    return (not priced) and (every or opening) and true or false
end
-- An item on the one road at a step no real price decides, as two numbers: its known coin and how many of no
-- price known it comes to. Its price where one is known (a vendor's, the auction house's), and none of no price;
-- else what it's made of, where that's how you'd come by it (a bolt is two cloth); else one of no price. Made
-- only where that's known to cost less than its own price: making it from cloth of no price would trade coin
-- for them. Kept for the road (`tallied`), as prices can change between roads.
local tallied
local function Counted(line, item, depth)
    depth = depth or 0
    local kept = depth == 0 and tallied and tallied[item]
    if kept then return kept[1], kept[2] end
    local buy = ns.ItemPrices and ns.ItemPrices.Of(item) or Data.vendor[item]
    -- (Made only as you'd come by it, Makes: a leather that's skinned as it is counts as one, not five of another.)
    local recipe = depth < 2 and Professions.Makes(line, item)
    local coin, count
    if recipe then
        coin, count = 0, 0
        for _, reagent in ipairs(recipe.reagents) do
            local c, n = Counted(line, reagent.item, depth + 1)
            coin, count = coin + reagent.count * c, count + reagent.count * n
        end
        local makes = math.max(1, recipe.makes or 1)
        coin, count = coin / makes, count / makes
    end
    if buy and not (coin and count == 0 and coin < buy) then coin, count = buy, 0 end
    if not coin then coin, count = 0, 1 end
    if depth == 0 and tallied then tallied[item] = { coin, count } end
    return coin, count
end
-- A craft's materials as Counting weighs them: their known coin and their count of no price known.
local function Pair(line, recipe)
    local kept = tallied[recipe]
    if kept then return kept[1], kept[2] end
    local coin, count = 0, 0
    for _, reagent in ipairs(recipe.reagents) do
        local c, n = Counted(line, reagent.item)
        coin, count = coin + reagent.count * c, count + reagent.count * n
    end
    tallied[recipe] = { coin, count }
    return coin, count
end
-- Whether `a` beats `b` as Counting weighs them ({ coin, count, crafts }): no worse in the coin or the count and
-- better in one. With `slack`, only by more than that many times over (the recipe in hand is kept that far).
local function Beats(a, b, slack)
    slack = slack or 1
    local coin, count = a[1] * slack, a[2] * slack
    return coin <= b[1] and count <= b[2] and (coin < b[1] or count < b[2])
end
-- Of recipes weighed by Counting, the one to take: one no other beats; of those, the fewest crafts a point; on a
-- tie, one you know, then the data's order, as on any road. Not the less coin or the fewer of no price: either
-- would trade one for the other again wherever two recipes are orange, and most are.
local function Before(a, b)
    if math.abs(a[3] - b[3]) > 1e-9 then return a[3] < b[3] end
    return a.mine and not b.mine
end
local function Pick(list)
    local best
    for _, a in ipairs(list) do
        if not best or Before(a, best) then
            local beaten = false
            for _, b in ipairs(list) do
                if b ~= a and Beats(b, a) then beaten = true break end
            end
            if not beaten then best = a end
        end
    end
    return best
end
local function ItemWeight(line, item, depth)
    local key = (depth or 0) == 0 and priced and seen and item
    if key and seen[key] then return seen[key] end
    local worths = plainWorth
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
    -- Nor is one made with a tool you don't hold and can't come by but through it: a Mote of Magic is made with
    -- the rod it goes into (Workable).
    if recipe and not Workable(line, recipe) then return nil end
    return recipe
end
Professions.Makes = Makes

-- Every recipe that makes an item as you'd come by it now, in the data's order, for the shopping list: a first
-- one made with a tool you don't hold (a transmute without a Philosopher's Stone) leaves the next to make it. (The
-- road's Makes counts too a tool the road would buy or make; the list is what you can make as you are.) None for
-- a leather that's skinned.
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

-- What a craft itself counts for, in copper, on top of its materials (CraftCost): on the plain road a little,
-- PLAIN_CRAFT; on the one road, Cheapest and Most profit alike, and a fork's ways, CRAFT, so the road trades a little
-- gold for fewer crafts as the guides do: a recipe is made while it's orange or yellow and left once it's green,
-- unless nothing better is open. A green craft gives its point less often, so its point takes more crafts and costs
-- more of this. With a single silver a craft, the road ran cheap recipes deep into green for a few copper a point
-- (Plain Ol' Paletusk x90 for 43 points, Hi-Impact Mithril Slugs x80 for 35) and took 11 to 82 crafts more than the
-- road before it in every profession. At 17 silver, from 1 to 300 on the data's own worth of every material, the
-- eight take 372 crafts fewer between them (3239 to 2867), each fewer than that road but Blacksmithing, whose road
-- from 225 to 265 has only recipes near grey once the Arcanite Skeleton Key is left out for its cooldown; the gold is
-- within 2g of before in each (Tailoring and Blacksmithing come out cheaper). Only for weighing one recipe against
-- another: what a road costs is still what its materials and patterns cost.
Professions.PLAIN_CRAFT = 100
Professions.CRAFT = 1700
local function CraftCost()
    return (every or opening) and Professions.CRAFT or Professions.PLAIN_CRAFT
end

-- A craft's cost: its materials, plus what the craft itself counts for (CraftCost), so a
-- recipe that only sometimes gives a point isn't picked just for being cheap.
-- What it sells for isn't taken off: a road that counted on selling what it
-- made went through 41 pieces of Turtle Scale armour where Thick Leather and
-- Silken Thread take you to the same skill for far less.
-- A vein is no craft: its ore is only its icon.
-- (A step Counting weighs is weighed by Pair instead.)
local function Weight(line, recipe)
    if priced then
        if seen[recipe] then return seen[recipe] end
    elseif recipe.weight and not (every or opening) then
        return recipe.weight
    end
    local w = CraftCost()
    for _, reagent in ipairs(recipe.reagents) do
        w = w + reagent.count * ItemWeight(line, reagent.item)
    end
    if priced then
        seen[recipe] = w
    elseif not (every or opening) then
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
    local craft = CraftCost()
    return craft + math.max(0, w - craft - back)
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
-- the road had counted before, when it counts sales. Weighed by Counting, two numbers: its known
-- coin and its count of no price known.
local function Over(line, recipe, from, to, open, known, made)
    if recipe.vein or Professions.Wait(recipe) then return nil end
    local mine = known(recipe.spell)
    local counting = Counting()
    local total, count = 0, 0
    for s = from, to - 1 do
        local chance = Chance(recipe, s)
        if chance < Professions.GREEN or not open(recipe, mine, s) then return nil end
        if counting then
            local c, n = Pair(line, recipe)
            total, count = total + c / chance, count + n / chance
        else
            total = total + Net(line, recipe, made) / chance
        end
    end
    return total, count
end
-- How many times `own` the other costs, for folding: nothing where it costs nothing, without end where only it
-- costs anything.
local function Times(other, own)
    if other <= 0 then return 0 end
    if own <= 0 then return math.huge end
    return other / own
end

-- Folds the road's short steps into a neighbour, then joins the steps that are one recipe again.
-- A step isn't folded across `breakAt`, where the road stops to say the next rank is due.
-- With `pricing`, a short step and a neighbour are weighed by real prices only when both
-- recipes have them for every material, and by the rough worth otherwise: like against like,
-- as on the road itself.
-- The step in hand (`held`), when the road starts on it, is never folded away: it runs to its
-- own end however few points are left, as you're making it; a short step after it can still
-- fold into it. `blind(recipe)`, where given, says a recipe's pattern has no price seen: a step that
-- isn't one never folds into one, so no more of the road rests on a price nobody has seen.
local function FoldShort(line, steps, open, known, breakAt, pricing, held, blind)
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
                if side and blind and blind(side.recipe) and not blind(step.recipe) then crosses = true end
                if side and not crosses then
                    priced = pricing and AllPriced(line, step.recipe) and AllPriced(line, side.recipe) or false
                    local counting = Counting()
                    local own, ownCount = 0, 0
                    for s = step.from, step.to - 1 do
                        local chance = math.max(Professions.LEAST, Chance(step.recipe, s))
                        if counting then
                            local c, n = Pair(line, step.recipe)
                            own, ownCount = own + c / chance, ownCount + n / chance
                        else
                            own = own + Net(line, step.recipe, step.made) / chance
                        end
                    end
                    local cost, count = Over(line, side.recipe, step.from, step.to, open, known, side.made)
                    -- The side that costs least against the step's own cost, weighed the same way. Weighed by
                    -- Counting, the more times over of its coin and its count; and a side costs too much only where
                    -- it's more than `most` times over in both, as a recipe is left out of a step only where another
                    -- beats it in both: a 0c step of cloth never folded into one with a spool of thread, and the
                    -- road went Azure Silk Hood, two points of a bag, the Hood again.
                    local share = cost and cost / own
                    if cost and counting then
                        share = math.max(Times(cost, own), Times(count, ownCount))
                        if share > most and not Beats({ own, ownCount }, { cost, count }, most) then share = most end
                    end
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

-- The item that teaches a recipe (its pattern, formula, plans...), by its spell: a dropped one's that can go
-- to the auction house, else any other's. Nil for a trainer's.
function Professions.Paper(spell)
    if not (Data and spell) then return nil end
    return (Data.patterns and Data.patterns[spell]) or (Data.papers and Data.papers[spell]) or nil
end

-- The recipe a pattern item teaches, by the item: made the first time it's asked.
local taughtBy
function Professions.PaperSpell(item)
    if not (Data and item) then return nil end
    if not taughtBy then
        taughtBy = {}
        for _, key in ipairs({ "papers", "patterns" }) do
            for spell, paper in pairs(Data[key] or {}) do taughtBy[paper] = spell end
        end
    end
    return taughtBy[item]
end

-- Whether a recipe is had during a holiday alone (Winter Veil's Gingerbread Cookie, the Lunar Festival's Festival
-- Dress: the recipe sources' `h`). It is never a step of a road, known or not: its pattern, and often what it is
-- made of, can be had only then.
function Professions.Holiday(spell)
    local data = ns.RecipeSources
    local entry = data and data.recipes and data.recipes[spell]
    return entry ~= nil and entry.h ~= nil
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
    if not (entry and entry.v and entry.n == nil and entry.h == nil) then return false end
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

-- Whether a recipe you don't know can be got, for the one road: a pattern a vendor of your
-- side sells for coin, or for coin and a standing (Friendly to Exalted; not one that wants another
-- currency); or a dropped pattern that can be bought at the auction house (Data.patterns: not bound
-- when picked up). A quest's, and one only the other side's vendors sell, count once you have them.
function Professions.Gettable(recipe, faction)
    local how = recipe.how
    if (how ~= 2 and how ~= 3) or Professions.Holiday(recipe.spell) then return false end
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
-- vendor of your side sells for coin alone, as on the road anywhere (also one the data has as a drop that a vendor
-- sells too: Enchant Cloak - Minor Agility, Cooked Crab Claw); and for "coin", a dropped pattern bought
-- at the auction house (Data.patterns: not bound when picked up), or for "standing", one a vendor of your side
-- sells for coin and a standing (RecipeSourceText.Asks); with `only` (a faction's ID), a standing with that
-- faction. Never one only the other side's vendors sell. Any other `kind` ("plain") opens the coin vendor's alone.
function Professions.Opens(recipe, kind, faction, only)
    local how = recipe.how
    if (how ~= 2 and how ~= 3) or Professions.Holiday(recipe.spell) then return false end
    if Professions.Buyable(recipe.spell, faction) then return true end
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

-- Mining's road is the veins to mine: each from the skill classic WoW sets, a
-- sure point for its first 25 skill, then fewer until it's grey 100 past it
-- (Tin Vein 65/90/165). A vein learned at 1 counts those from 0, as the game's
-- colours do: Copper Vein is yellow at 25 and grey at 100. Only the common
-- veins; the ore names the icon. Each is shaped like a recipe.
-- Smelting gives Mining points too, until each bar is grey, but how much ore a
-- vein gives isn't steady (a vein left half mined gives less), so no smelt is
-- counted on the road: a vein step says to smelt its ore (SmeltUntil).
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
            local from = v[2] == 1 and 0 or v[2]
            veins[i] = { label = v[1], learn = v[2], yellow = from + 25, grey = from + 100, item = v[3], reagents = {}, how = 1, vein = true }
        end
    end
    return veins
end

function Professions.IsGathering(line) return line == MINING end

-- Where a vein step's own ore still smelts for points: the skill its smelt is grey at (Smelt Copper 70, Tin 75,
-- Iron 140), for a smelt of that ore learned and short of grey somewhere in the step's span. Nil for any other
-- step, and where every smelt of the ore is grey (Mithril, Thorium: none past 185).
function Professions.SmeltUntil(step)
    local recipe = step and step.recipe
    if not (recipe and recipe.vein and recipe.item) then return nil end
    local til
    for _, smelt in ipairs(Professions.Recipes(MINING) or {}) do
        for _, reagent in ipairs(smelt.reagents) do
            if reagent.item == recipe.item and math.max(smelt.learn, step.from) < math.min(smelt.grey, step.to)
                and Chance(smelt, math.max(smelt.learn, step.from)) > 0 then
                til = math.max(til or 0, smelt.grey)
            end
        end
    end
    return til
end

-- The specialisation a recipe needs before a trainer will teach it (Goblin
-- or Gnomish Engineer, Armorsmith, Tribal Leatherworking and the rest), as
-- that specialisation's spell, or nil. The road counted these as any
-- trainer's recipes: Blacksmithing's went through Truesilver Breastplate, an
-- Armorsmith's, and Leatherworking's through Frostsaber Boots, a Tribal
-- Leatherworker's. Now one is on the road only once you know it.
function Professions.Needs(recipe)
    return Data.needs and recipe.spell and Data.needs[recipe.spell] or nil
end

-- The tools a road makes or buys, in every profession: an enchant's rod, the Arclight Spanner and the
-- Gyromatic Micro-Adjustor an engineer makes, the Blacksmith Hammer a smith or an engineer buys. Where a step
-- needs a tool that nothing you hold (`held`), and no tool made or bought earlier on the road, does the work
-- of, the road gets the lowest that does, once, before that step: bought where a vendor sells one, a step of
-- its own with its price (`bought`, in copper) that gives no point; else made, a step of its own. Either is
-- marked `tool` (its kind). Put in once the cheapest road is found, so no other step changes but the one a made
-- tool is in front of. A made one in front of the step needing it gives a point while it's orange there, and
-- that step starts a point later; where it would give none there, it goes in front of the first step from the
-- skill it's learned at where it's still orange, for that point (the guides make the Arclight Spanner at 50,
-- not at Standard Scope's 137, where it's grey); where it's orange nowhere before, it's made where it's needed,
-- from and to the same skill. `toolFor` is how far the road needs it: the end of the last step needing it
-- before the road gets one that does its work too. `all` false (the plain road, which nothing shows now): an
-- enchant's rods alone, each in front of the step needing it, as that road had them.
local function Rod(kind)
    local about = Data.toolKinds and Data.toolKinds[kind]
    return about ~= nil and about[1] == 3
end
local function AddTools(line, steps, known, held, all)
    if not Data.tools then return steps end
    local have, out = {}, {}
    for i, kind in ipairs(held) do have[i] = kind end
    -- A step starting a point later, for a made tool's point in front of it.
    local function Later(step)
        local chance = Chance(step.recipe, step.from)
        step.from = step.from + 1
        step.exact = math.max(0, step.exact - 1 / chance)
        step.spread = math.max(0, step.spread - (1 - chance) / (chance * chance))
    end
    for _, step in ipairs(steps) do
        for _, need in ipairs(ToolsOf(step.recipe.spell) or {}) do
            local shop, copper = nil, nil
            local wanted = (all or Rod(need)) and not Covered(have, need)
            if wanted then shop, copper = ToolShop(need) end
            local tool = wanted and not shop and ToolMaker(line, need)
            if shop then
                local kind = Data.toolItems[shop]
                out[#out + 1] = { from = step.from, to = step.from, recipe = BoughtTool(shop), exact = 1, spread = 0,
                                  learn = false, buy = false, tool = kind, bought = copper }
                have[#have + 1] = kind
            elseif tool then
                -- The Runed Copper Rod's recipe comes with the profession: nothing to learn.
                local learn = not known(tool.spell) and tool.how ~= 0
                local kind = Data.toolItems[tool.item]
                local made = { recipe = tool, exact = 1, spread = 0, learn = learn, buy = learn and tool.how == 2, tool = kind }
                have[#have + 1] = kind
                local host, place
                if all and Chance(tool, step.from) < 1 then
                    -- (Only in front of a step of two points or more, so none is left with nothing.)
                    for j, earlier in ipairs(out) do
                        if not earlier.tool and earlier.from >= tool.learn and earlier.to - earlier.from >= 2
                            and Chance(tool, earlier.from) >= 1 then
                            host, place = earlier, j
                            break
                        end
                    end
                end
                host = host or step
                local point = Chance(tool, host.from) >= 1 and 1 or 0
                made.from, made.to = host.from, host.from + point
                if point == 1 then Later(host) end
                if place then table.insert(out, place, made) else out[#out + 1] = made end
            end
        end
        if step.from < step.to then out[#out + 1] = step end
    end
    for i, step in ipairs(out) do
        if step.tool then
            local to = step.to
            for j = i + 1, #out do
                local later = out[j]
                if later.tool and Does(later.tool, step.tool) then break end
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
        local short = need - Count(item)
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

-- What a road's steps come to, added up (Plan's `tally`): each step's `spent`, `back`, `auction`, `atAuction`, `net`
-- and `kept`, and the road's { spent, back, unpriced, patterns }. Copies the road's own steps use as a material
-- are kept back (`kept`), as many as they use; the rest sell as any craft does. With `patterns`, a pattern to get
-- is counted once, with the first step of it (`pattern`: copper, or false where no price is known, counted in
-- the road's `unseen`). A step with a material of no price known counts what is known of it in the road's
-- `spent` (never a guess at the rest), and how many of each such material it takes in `missing` (item -> count);
-- `seen` says whether any material of the road had an auction price at all. Reads `copies` and `sales`, as Plan
-- has set them. A material the road's own steps make and keep (a bolt made as a step, then used by a later one) is
-- paid for once, as what it's made of on the step that makes it: the step using it isn't charged for those copies
-- again (Supplied, StepCost).
--
-- What a road's own steps make for its other steps: for each step, how many of what it makes are kept for them (as
-- many as the road uses, the first made first), and for each step, how many of each material come from those
-- (item -> count, nil where none), so it isn't bought.
local function Supplied(steps)
    local uses, pool, keptOf, from = {}, {}, {}, {}
    for _, step in ipairs(steps) do
        for _, reagent in ipairs(step.recipe.reagents) do
            uses[reagent.item] = (uses[reagent.item] or 0) + reagent.count * step.crafts
        end
    end
    for _, step in ipairs(steps) do
        local recipe = step.recipe
        local count = step.crafts * math.max(1, recipe.makes or 1)
        local kept = recipe.item and math.min(count, uses[recipe.item] or 0) or 0
        if kept > 0 then
            uses[recipe.item] = uses[recipe.item] - kept
            pool[recipe.item] = (pool[recipe.item] or 0) + kept
        end
        keptOf[step] = kept
    end
    for _, step in ipairs(steps) do
        for _, reagent in ipairs(step.recipe.reagents) do
            local n = math.min(pool[reagent.item] or 0, reagent.count * step.crafts)
            if n > 0 then
                pool[reagent.item] = pool[reagent.item] - n
                from[step] = from[step] or {}
                from[step][reagent.item] = (from[step][reagent.item] or 0) + n
            end
        end
    end
    return keptOf, from
end
Professions.Supplied = Supplied

-- What a step's crafts' materials cost (Crafting profit's price of a craft), less what the road's own steps make for
-- it (`got`, Supplied's): those copies are paid for on the step that makes them. Nil while a material still to buy has
-- no price. `price` is CraftProfit.CraftPrice, or nil.
local function StepCost(step, got, price)
    local recipe = step.recipe
    if step.bought then return step.bought end
    local cost = price and not recipe.vein and price(recipe) or nil
    local parts = ns.CraftProfit and ns.CraftProfit.Parts
    if not (got and parts) or recipe.vein then return cost and cost * step.crafts or nil end
    local sum = 0
    for _, part in ipairs(parts(recipe)) do
        local n = part.count * step.crafts - (got[part.item] or 0)
        if n > 0 then
            if not part.each then return nil end
            sum = sum + part.each * n
        end
    end
    return sum
end

local function Tally(steps, patterns)
    local sale = { spent = 0, back = 0, unpriced = 0, patterns = 0, unseen = 0, missing = {}, seen = false }
    local parts = ns.CraftProfit and ns.CraftProfit.Parts
    local counted, fetched = {}, {}
    local keptOf, from = Supplied(steps)
    local price = ns.CraftProfit and ns.CraftProfit.CraftPrice
    for _, step in ipairs(steps) do
        local recipe = step.recipe
        -- A tool bought from a vendor costs its price, once.
        local got = from[step]
        step.spent = StepCost(step, got, price)
        if patterns and step.buy and not fetched[recipe] then
            fetched[recipe] = true
            local pattern = PatternCost(recipe)
            step.pattern = pattern or false
            if pattern then
                sale.patterns = sale.patterns + 1
                if step.spent then step.spent = step.spent + pattern else sale.spent = sale.spent + pattern end
            else
                sale.unseen = sale.unseen + 1
            end
        end
        local each = math.max(1, recipe.makes or 1)
        local count = step.crafts * each
        local kept = keptOf[step]
        local back, first, net = Credit(recipe, recipe.item and counted[recipe.item] or 0, (count - kept) / each)
        step.back, step.auction, step.atAuction, step.net = math.floor(back + 0.5), first > 0, first, net
        step.kept = kept
        if recipe.item then counted[recipe.item] = (counted[recipe.item] or 0) + count - kept end
        if step.spent then sale.spent = sale.spent + step.spent else sale.unpriced = sale.unpriced + 1 end
        if parts and not recipe.vein and not step.bought then
            for _, part in ipairs(parts(recipe)) do
                if part.how == "auction" then sale.seen = true end
                -- (Copies the road's own steps make aren't bought, priced or not.)
                local n = part.count * step.crafts - (got and got[part.item] or 0)
                if n > 0 and not part.each then
                    sale.missing[part.item] = (sale.missing[part.item] or 0) + n
                elseif n > 0 and not step.spent then
                    sale.spent = sale.spent + part.each * n
                end
            end
        end
        sale.back = sale.back + step.back
    end
    return sale
end

-- A road's receipt taken apart, for the Professions page's receipt line and its breakdown: worked out once with
-- the road (from OneRoad's result, `one`), never at a draw. What the road chooses is untouched by it: the road is
-- picked at auction prices, what you hold let off by the auction house's cut alone (LetOff). Here, a material you
-- already hold (in your bags or your bank, as the road counts them) is no gold still to spend: it comes off the
-- cost, and `held` says what it's worth at the price the cost counts it at. Nil for a road with no receipt.
--   spent: the cost shown, the road's own (its materials, patterns and tools; Tally's `spent`) less `held`;
--     matsCost of it is the materials' and tools', patternsCost the patterns'. back: what its crafts bring back.
--   mats: a line a material its crafts take, the dearest first, those with no price seen last: { item, need, have
--     (what you hold of it, up to the need), each (copper; nil with no price seen), how ("vendor", "auction",
--     "craft"), cost (copper, for what you don't hold), bought (a tool bought from a vendor) }, and for one you make,
--     `made`: a line a material it's made from, { item, need, have, each }, what you hold of that off the cost too.
--   patterns: a line a pattern to get, { recipe, price (copper, or false with none seen) }.
--   sold: a line a craft that brings something back, in the road's order: { recipe, count (copies made), kept (used
--     by the road's own later steps), auction (copies sold at auction), net (one's auction price after the cut),
--     vendor (what a vendor pays for one, 0 for nothing), back }.
--   crafts: how many crafts the road takes.
function Professions.Bill(one)
    local sale = one and one.sale
    if not sale then return nil end
    local parts = ns.CraftProfit and ns.CraftProfit.Parts
    local bill = { mats = {}, patterns = {}, sold = {}, held = 0, patternsCost = 0, back = sale.back, crafts = 0 }
    local byItem, soldBy, fetched = {}, {}, {}
    -- What the road's own steps make for its later ones is paid for as what it's made of, and has no line.
    local _, from = Supplied(one.steps or {})
    local function Line(item)
        local m = byItem[item]
        if not m then
            m = { item = item, need = 0, have = 0, cost = 0 }
            byItem[item] = m
            bill.mats[#bill.mats + 1] = m
        end
        return m
    end
    for _, step in ipairs(one.steps or {}) do
        local recipe = step.recipe
        if step.bought then
            local m = Line(recipe.item)
            m.need, m.each, m.how, m.bought = m.need + 1, step.bought, "vendor", true
        elseif not recipe.vein then
            bill.crafts = bill.crafts + step.crafts
            local got = from[step]
            for _, part in ipairs(parts and parts(recipe) or {}) do
                local n = part.count * step.crafts - (got and got[part.item] or 0)
                if n > 0 then
                    local m = Line(part.item)
                    m.need = m.need + n
                    if part.each then m.each, m.how, m.maker = part.each, part.how, part.made end
                end
            end
        end
        -- A pattern is got once, at the first step of its recipe, as Tally counts it.
        if step.buy and step.pattern ~= nil and not fetched[recipe] then
            fetched[recipe] = true
            bill.patterns[#bill.patterns + 1] = { recipe = recipe, price = step.pattern }
            if step.pattern then bill.patternsCost = bill.patternsCost + step.pattern end
        end
        if (step.back or 0) > 0 and recipe.item then
            local s = soldBy[recipe]
            if not s then
                local vendor, how = Professions.Back(recipe.item, math.huge)
                s = { recipe = recipe, count = 0, kept = 0, auction = 0, back = 0, net = step.net,
                      vendor = how == "vendor" and vendor or 0 }
                soldBy[recipe] = s
                bill.sold[#bill.sold + 1] = s
            end
            s.count = s.count + step.crafts * math.max(1, recipe.makes or 1)
            s.kept, s.auction, s.back = s.kept + (step.kept or 0), s.auction + (step.atAuction or 0), s.back + step.back
        end
    end
    -- What you hold: of each material, up to what the road takes; then what's left of it for what a material
    -- you make is made from.
    local left = setmetatable({}, { __index = function(t, item)
        local n = Compat.ItemCount(item, true) or 0
        rawset(t, item, n)
        return n
    end })
    for _, m in ipairs(bill.mats) do
        if not m.bought then
            m.have = math.min(left[m.item], m.need)
            left[m.item] = left[m.item] - m.have
        end
        if m.each then
            m.cost = (m.need - m.have) * m.each
            bill.held = bill.held + m.have * m.each
        end
    end
    for _, m in ipairs(bill.mats) do
        local rest = m.need - m.have
        if m.how == "craft" and m.maker and rest > 0 then
            m.made = {}
            local makes = math.max(1, m.maker.makes or 1)
            for _, part in ipairs(parts(m.maker, 1)) do
                local need = part.count * rest / makes
                local have = math.min(left[part.item], math.floor(need))
                left[part.item] = left[part.item] - have
                m.made[#m.made + 1] = { item = part.item, need = need, have = have, each = part.each }
                local worth = have * (part.each or 0)
                -- Never below nothing: what it's made from, held, can't be worth more than making it costs.
                worth = math.min(worth, m.cost)
                m.cost, bill.held = m.cost - worth, bill.held + worth
            end
        end
    end
    table.sort(bill.mats, function(a, b)
        if (a.each ~= nil) ~= (b.each ~= nil) then return a.each ~= nil end
        if a.cost ~= b.cost then return a.cost > b.cost end
        if a.need ~= b.need then return a.need > b.need end
        return a.item < b.item
    end)
    bill.held = math.floor(bill.held + 0.5)
    bill.spent = math.max(0, sale.spent - bill.held)
    bill.matsCost = math.max(0, bill.spent - bill.patternsCost)
    return bill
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
-- for the one road and its Most profit way, may hold: `priced`, to price the road whatever "Price the road"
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
    -- `how.memo`, where given, keeps what materials and recipes come to between roads worked out together for one
    -- look at the road (the cheapest and its fork's ways): the same prices, so the same numbers.
    local memo = type(how.memo) == "table" and how.memo or nil
    if memo and pricing then
        memo.seen, memo.whole = memo.seen or {}, memo.whole or {}
        priced, seen, whole = pricing, memo.seen, memo.whole
    else
        priced, seen, whole = pricing, pricing and {} or nil, {}
    end
    every = how.every == true
    opening = (how.open == "coin" or how.open == "standing" or how.open == "plain") and how.open or nil
    tallied = (memo and memo.counted) or {}
    if memo then memo.counted = tallied end
    openFaction = opening == "standing" and tonumber(how.faction) or nil
    selling = pricing and sell == true
    local tally = selling or (pricing and how.tally == true)
    copies = math.max(0, math.floor(tonumber(how.copies) or Professions.AUCTION_COPIES))
    sales, inside = tally and {} or nil, nil
    -- Only the recipes that could be a step of this road: one still short of a few points a craft at
    -- the skill it starts from (a recipe only gets less likely to give a point as you go), and one
    -- you know or could learn before the cap. At 158 most of Leatherworking's are neither, and
    -- looking at them all at every point of the road made a switch between professions lag. The
    -- road it finds is the same. On the one road and a fork's ways, never a tool (a rod, a spanner, a Philosopher's
    -- Stone) for its points: one is made where the road needs it (AddTools), and no more. With no auction prices, the
    -- stone, which takes no vendor's material, was 29 crafts of Alchemy's road.
    local recipes = {}
    for _, recipe in ipairs(line == MINING and Veins() or Professions.Recipes(line) or {}) do
        local tool = (every or opening) and recipe.item ~= nil and Data.toolItems ~= nil and Data.toolItems[recipe.item] ~= nil
        if not tool and Chance(recipe, skill) >= Professions.LEAST and (recipe.vein or recipe.learn < target or known(recipe.spell)) then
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
    -- (A fork's way holds too what the road made or bought before the fork, `how.tools`.)
    local holding = Professions.ToolsHeld()
    for _, kind in ipairs(type(how.tools) == "table" and how.tools or {}) do holding[#holding + 1] = kind end
    local toolFrom = {}
    for _, recipe in ipairs(recipes) do
        for _, need in ipairs(ToolsOf(recipe.spell) or {}) do
            local tool = (every or opening or Rod(need)) and not Covered(holding, need) and not ToolShop(need)
                and ToolMaker(line, need)
            if tool and not known(tool.spell) then toolFrom[recipe] = math.max(toolFrom[recipe] or 0, tool.learn) end
        end
    end
    -- What's in your bags and bank comes off a craft's cost until the road has used it up: by
    -- the rough worth nearly all of it, priced only the auction house's cut (LetOff). Not
    -- counting, it's all bought.
    local function Stock(counting)
        return setmetatable({}, { __index = function(t, item)
            local n = counting and Count(item) or 0
            rawset(t, item, n)
            return n
        end })
    end
    -- A recipe the road may take at a skill: one you know, or one a trainer teaches or a
    -- vendor of your side sells for coin, once your skill reaches it; never a holiday's.
    -- On the one road (`every`), also one you can get otherwise (Gettable), and never one
    -- that waits on a long cooldown, known or not.
    local faction = Compat.Faction() or nil
    -- All of that but the skill, a recipe each, worked out once a road: the road asks it of every recipe at
    -- every point, twice, and that was a third of the time a fork's ways took. (Whether you know a recipe,
    -- `mine`, is the same all the way along one road.)
    local gettable = {}
    local function Open(recipe, mine, at)
        if (toolFrom[recipe] or 0) > at then return false end
        local can = gettable[recipe]
        if can == nil then
            if Professions.Holiday(recipe.spell) or ((every or opening) and Barred(recipe)) then
                can = false
            elseif mine then
                can = true
            elseif Professions.Needs(recipe) then
                can = false
            elseif recipe.how == 1 then
                can = true
            elseif opening then
                can = Professions.Opens(recipe, opening, faction, openFaction)
            elseif every then
                can = Professions.Gettable(recipe, faction)
            else
                can = recipe.how == 2 and Professions.Buyable(recipe.spell, faction)
            end
            gettable[recipe] = can
        end
        if not can then return false end
        -- A vein is mined from its skill on, as the game lets you: a Tin Vein from 65.
        return (mine and not recipe.vein) or recipe.learn <= at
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
    -- A recipe whose pattern you'd get with no price known for it (never seen at the auction house): on
    -- the cheapest road and a fork's ways, it isn't priced by a guess. It's taken only where no recipe
    -- whose cost is known gives the next point, so the road is what can be trusted wherever it can be.
    local function Blind(recipe)
        return (every or opening) and not known(recipe.spell) and Fetched(recipe) and Pattern(recipe) == nil
    end
    -- The road a point at a time from `stock`: its steps, the skill it reached, and whether
    -- anything you have made a recipe cheaper. On the one road and a fork's ways (`every`, `opening`), a recipe
    -- the road has learned or whose pattern it has bought (`had`) is known from then on: its pattern isn't paid
    -- for again at every later point. Paid again, the Runecloth Cuffs bought at 254 carried 5g a point at 278,
    -- and Tailoring's road left them early. (The plain road, which nothing shows now, is as it was.)
    local function Walk(stock)
        local used = false
        local had = {}
        local function Mine(recipe)
            return recipe.vein or known(recipe.spell) or ((every or opening) and had[recipe] == true)
        end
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
        -- A recipe at a step Counting weighs, a point: { coin, count, crafts }, what you have off its materials
        -- as Cost takes it off, and its pattern's price shared over the points it can give.
        local function Counts(recipe, chance, mine, at)
            local coin, count = Pair(line, recipe)
            for _, reagent in ipairs(recipe.reagents) do
                local owned = math.min(stock[reagent.item], reagent.count)
                if owned > 0 and not Data.vendor[reagent.item] then
                    used = true
                    local c, n = Counted(line, reagent.item)
                    coin, count = coin - owned * c * LetOff(), count - owned * n * LetOff()
                end
            end
            coin, count = math.max(0, coin) / chance, math.max(0, count) / chance
            if at then
                local pattern = Pattern(recipe)
                if pattern then
                    coin = coin + pattern / math.max(1, math.floor((recipe.yellow + recipe.grey) / 2) - at)
                end
            end
            return { coin, count, 1 / chance, recipe = recipe, mine = mine }
        end
        local steps = {}
        local s = skill
        local staying = held
        while s < target do
            local best, bestCost
            local fair, fairCost
            local slow, slowCost
            local dark, darkCost
            local stayCost, stayFair, staySlow, stayDark
            -- Real prices decide this step if any recipe it could take has them all.
            if pricing then
                priced = false
                for _, recipe in ipairs(recipes) do
                    if Open(recipe, Mine(recipe), s) and Chance(recipe, s) >= Professions.LEAST
                        and AllPriced(line, recipe) then
                        priced = true
                        break
                    end
                end
            end
            -- Weighed by Counting, each class of recipe is a list (Pick): yellow and orange (`fairs`, also in
            -- `rest`), the rest, ones whose pattern has no price seen, ones with a wait.
            local counting = Counting()
            local fairs, rest, darks, slows = {}, {}, {}, {}
            for _, recipe in ipairs(recipes) do
                local mine = Mine(recipe)
                -- A recipe you know counts whatever skill the data says it's
                -- learned at (some are taught earlier than that); one from a
                -- trainer counts once your skill reaches it.
                if Open(recipe, mine, s) then
                    local chance = Chance(recipe, s)
                    -- The last few points before a recipe goes grey take ten
                    -- crafts or more each: that's no way forward, so the road
                    -- stops there and says so.
                    if counting and chance >= Professions.LEAST then
                        local unseen = not mine and Blind(recipe)
                        local wait = Professions.Wait(recipe)
                        local entry = Counts(recipe, chance, mine, (not mine and Fetched(recipe) and not unseen) and s or nil)
                        if unseen and not wait then
                            darks[#darks + 1] = entry
                        elseif wait then
                            slows[#slows + 1] = entry
                        else
                            rest[#rest + 1] = entry
                            if chance >= Professions.GREEN then fairs[#fairs + 1] = entry end
                        end
                    elseif chance >= Professions.LEAST and (not priced or AllPriced(line, recipe)) then
                        local cost = Cost(recipe) / chance + (mine and 0 or 0.01)
                        local unseen = not mine and Blind(recipe)
                        if not mine and Fetched(recipe) and not unseen then
                            -- Priced, a pattern to buy adds its price, shared by the
                            -- points it can give before it turns green (so does one Counting weighs, in its
                            -- coin: Counts); else it counts DETOUR times as costly. Only the plain road comes
                            -- here: on the one road and a fork's ways a pattern of no price is Blind.
                            local pattern = priced and Pattern(recipe)
                            if pattern then
                                cost = cost + pattern / math.max(1, math.floor((recipe.yellow + recipe.grey) / 2) - s)
                            else
                                cost = cost * Professions.DETOUR
                            end
                        end
                        local wait = Professions.Wait(recipe)
                        if unseen and not wait then
                            -- Its pattern's price unseen: weighed by its materials alone, against the others like it.
                            if not dark or cost < darkCost then dark, darkCost = recipe, cost end
                        elseif wait then
                            if not slow or cost < slowCost then slow, slowCost = recipe, cost end
                        else
                            if not best or cost < bestCost then best, bestCost = recipe, cost end
                            if chance >= Professions.GREEN and (not fair or cost < fairCost) then fair, fairCost = recipe, cost end
                        end
                        if recipe == staying then
                            stayCost, stayFair, staySlow, stayDark = cost, chance >= Professions.GREEN, wait, unseen and not wait
                        end
                    end
                end
            end
            -- Weighed by Counting: yellow and orange first, then the rest, then one whose pattern has no price
            -- seen, then one with a wait, as below; the one in hand is kept while it's of the list taken and
            -- comes to at most STAY times the pick's coin, count and crafts.
            if counting then
                local list = (#fairs > 0 and fairs) or (#rest > 0 and rest) or (#darks > 0 and darks) or slows
                local pick = Pick(list)
                if pick then
                    best = pick.recipe
                    for _, entry in ipairs(list) do
                        if entry.recipe == staying and entry[1] <= pick[1] * Professions.STAY
                            and entry[2] <= pick[2] * Professions.STAY and entry[3] <= pick[3] * Professions.STAY then
                            best = staying
                        end
                    end
                end
            -- One whose pattern has no price seen only when nothing priced gives a point, one with a wait
            -- only when nothing else does; the one in hand isn't kept for being in hand past those.
            elseif best then
                if staySlow or stayDark then stayCost = nil end
            elseif dark then
                best, bestCost = dark, darkCost
                if staySlow then stayCost = nil end
            else
                best, bestCost = slow, slowCost
            end
            if not best then break end
            -- Yellow and orange before green: a green one only as a last resort,
            -- and the one in hand isn't kept once it has gone green. Not on the one road's
            -- priced steps, where the cost a point decides: Runecloth Cuffs at under half a chance
            -- cost a few silver a point, the Mooncloth Robe that was taken for being yellow 205g a craft. Nor on a
            -- fork's ways, planned as the road is: one that went green where the road didn't parted from it there,
            -- and the road forked at a step every way took alike.
            if fair and not counting and not ((every or opening) and priced) then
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
                local learn = not Mine(best)
                if learn then had[best] = true end
                steps[#steps + 1] = { from = s, to = s + 1, recipe = best, exact = crafts, spread = spread,
                                      learn = learn, buy = learn and Fetched(best) }
                if selling then steps[#steps].made = made end
            end
            s = s + 1
        end
        FoldShort(line, steps, Open, known, breakAt, pricing, held, (every or opening) and Blind or nil)
        -- On the one road and a fork's ways, a recipe you don't know is learned or bought at its first step and
        -- only there. A short step that carried the mark could fold into its neighbour, and the recipe's later
        -- step, which the road already counted as learned, said nothing of a trainer or a pattern.
        if every or opening then
            local learned = {}
            for _, step in ipairs(steps) do
                local recipe = step.recipe
                local learn = not (recipe.vein or known(recipe.spell) or learned[recipe])
                learned[recipe] = true
                step.learn, step.buy = learn, learn and Fetched(recipe)
            end
        end
        return steps, s, used
    end
    -- What a road comes to, counting what you have once, in the order the road uses it: the
    -- same measure for either road. A pattern to buy adds its price, or half again.
    -- Weighed by Counting, it's { coin, count, crafts }, as a step is.
    local function Spend(steps, mode)
        priced = mode
        local counting = Counting()
        local craft = CraftCost()
        local left, total = Stock(true), 0
        local coin, count, crafts = 0, 0, 0
        local counted = {}
        for _, step in ipairs(steps) do
            local recipe = step.recipe
            local before = total
            total = total + craft * step.exact
            crafts = crafts + step.exact
            for _, reagent in ipairs(recipe.reagents) do
                local need = reagent.count * step.exact
                local owned = Data.vendor[reagent.item] and 0 or math.min(left[reagent.item], need)
                left[reagent.item] = left[reagent.item] - owned
                if counting then
                    local c, n = Counted(line, reagent.item)
                    coin, count = coin + (need - owned * LetOff()) * c, count + (need - owned * LetOff()) * n
                else
                    total = total + (need - owned * LetOff()) * ItemWeight(line, reagent.item)
                end
            end
            -- Counting sales, what the step's crafts bring back comes off its materials, to nothing at most.
            if selling and mode and recipe.item then
                local made = counted[recipe.item] or 0
                local back = Credit(recipe, made, step.exact)
                counted[recipe.item] = made + step.exact * math.max(1, recipe.makes or 1)
                if back > 0 then total = before + craft * step.exact + math.max(0, total - before - craft * step.exact - back) end
            end
            if step.buy and counting then
                coin = coin + (Pattern(recipe) or 0)
            elseif step.buy then
                total = total + (mode and Pattern(recipe) or 0.5 * Weight(line, recipe) * step.exact)
            end
        end
        if counting then return { coin, count, crafts } end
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
            local other, own = Spend(plain, mode), Spend(steps, mode)
            -- Weighed by Counting, the road found again only where it beats the first (or ties it in fewer crafts).
            local better
            if type(other) == "table" then
                better = Beats(other, own) or (other[1] == own[1] and other[2] == own[2] and other[3] < own[3])
            else
                better = other < own
            end
            if better then steps, s = plain, plainAt end
        end
    end
    steps = AddTools(line, steps, known, holding, every or opening)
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
        inside = nil
        sale = Tally(steps, every)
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
    openFaction, tallied = nil, nil
    return steps, totals, s < target and s or nil, made, sale
end

-- The cheapest way to the cap, the one road jsal.ui shows: the Professions page's (before its fork, and its
-- way taken until you pick another), the profession panel's, the one the fishing guide reads Cooking's fish
-- from (OneRoad). Priced whatever "Price the road" says: a material at
-- what it costs you, a vendor's price where a vendor sells it, else the auction price seen, and the data's
-- rough worth where neither is known (Plan's `priced`); every recipe you can get (`every`: a trainer's, a
-- pattern a vendor of your side sells for coin or for a standing, a dropped one at the auction house), and
-- none that waits on a long cooldown or takes what one makes (the Mooncloth Robe). What its crafts would sell
-- for is added up (`tally`, `copies` of an item at the auction price), never picked by. It keeps the step in
-- hand as the page's road does; asked with `keep` false, it reads that step in hand and
-- leaves it as it was, so it gives the same road and never moves the page's.
function Professions.Cheapest(line, skill, cap, known, rankAt, copies, keep, memo)
    return Professions.Plan(line, skill, cap, known, rankAt, false,
        { priced = true, tally = true, copies = copies, every = true, keep = keep, memo = memo })
end

-- Whether a step of a road takes a pattern you'd have to find past a trainer and a coin vendor of your side:
-- a dropped one bought at the auction house, or one a vendor sells for a standing. A tool's step never.
function Professions.Found(step, faction)
    local recipe = step and step.recipe
    if not (recipe and step.buy) or recipe.vein or step.tool then return false end
    return not Professions.Buyable(recipe.spell, faction)
end

-- A fork in the road. Where the cheapest road takes a pattern you'd have to find (Found: a dropped one bought at
-- the auction house, or one a vendor sells for a standing), it may fork, and it never chooses a way for you:
-- buying a pattern at the auction house and spending the time a standing takes are yours to weigh, so the road
-- stops there until you pick one (OneRoad). Only two ways or more are a choice: where the road's own is the only
-- way on, it carries on with that pattern (its step says where the pattern is got and its price), and the road's
-- next step of such a pattern is tried in its place. The steps every way begins with alike are the
-- road's, before the fork: the road forks where the ways first differ. Each way runs from there to the cap,
-- planned as the road is (priced, nothing with a long wait), with some of those patterns and none of the others:
--   "auction"   dropped patterns bought at the auction house, and no standing;
--   a faction's ID: that faction's patterns for a standing, and none from the auction house;
--   "plain"     a trainer's recipes and a coin vendor's patterns alone;
-- one with every faction's patterns for their standings, where more than one faction could give a step; and the
-- cheapest road's own way on; each named by what it asks: "auction" where it needs no standing, its faction's ID
-- where it needs one, the IDs joined by "+" (`mixed`) where it needs more. Where another way is of the same
-- kind, the cheapest road's takes its place. A way is kept where it gets as far as the road does; two with the
-- same steps are one. A faction is tried only where its vendors sell your side a pattern you don't know that could
-- be a step on the way (learned before the cap, still giving a point at the fork, no long wait in it, no
-- specialisation needed).
-- `steps` and `stuck` are what Cheapest gave for the other arguments. Nil where the road takes no such pattern;
-- else { from (where the ways part), to (the cap), before (the road's steps up to `from`), ways, after (none: each
-- way runs to the cap), stuck, key, runs, tried }. `ways` is the list of ways, cheapest first (one with a price not
-- seen after those with all seen; at the same cost the auction way, the plain one, then by faction ID), each { id
-- ("auction", "plain", a faction's ID, or a mixed way's IDs joined by "+"), faction (its ID; nil for the others),
-- factions (the IDs it needs, lowest first), standing (the highest it asks, 4 Friendly to 7 Exalted; nil where
-- none), mixed, cheapest (the cheapest road's own), auction (whether it takes a pattern from the auction house), steps, cost (copper: materials and patterns), unseen (true
-- where a price in it wasn't seen, so the cost leaves it out), crafts, needs = { { standing, faction, vendor } },
-- standings (how many factions), taken }: none is taken until ForkPick finds your pick. `key` is the cap the ways
-- run to: a pick holds until then. `runs` is how many times the planner ran for it, over every stretch tried.
function Professions.Fork(line, skill, target, known, breakAt, steps, stuck, memo)
    if line == MINING or not Data or not Professions.Recipes(line) then return nil end
    memo = memo or {}
    local faction = Compat.Faction() or nil
    local sources = ns.RecipeSourceText
    local price = ns.CraftProfit and ns.CraftProfit.running and ns.CraftProfit.CraftPrice
    local function Way(list)
        local way = { steps = list, cost = 0, unseen = false, crafts = 0, needs = {}, standings = 0, factions = {},
                      mixed = false, taken = false, cheapest = false }
        local seenFaction = {}
        -- (A material its own steps make is paid for once, as what it's made of: Supplied.)
        local _, from = Supplied(list)
        for _, step in ipairs(list) do
            local recipe = step.recipe
            way.crafts = way.crafts + step.crafts
            local cost = (step.bought or price) and StepCost(step, from[step], price) or nil
            if cost then
                way.cost = way.cost + cost
            else
                way.unseen = true
            end
            if step.buy then
                local pattern = PatternCost(recipe)
                if pattern then way.cost = way.cost + pattern else way.unseen = true end
                local least, with, who
                if sources and sources.Asks then least, with, who = sources.Asks(recipe.spell, faction) end
                if not least and Professions.Found(step, faction) then way.auction = true end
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
    -- What a way's steps are, to tell two ways with the same steps apart from two that differ.
    local function Shape(way)
        local out = {}
        for _, step in ipairs(way.steps) do
            out[#out + 1] = tostring(step.recipe.spell or step.recipe.label) .. ":" .. step.from .. "-" .. step.to
        end
        return table.concat(out, ",")
    end
    -- A way's name by what it asks: "auction" where no standing, a faction's ID, or the IDs joined by "+".
    local function Name(way)
        if way.standings == 0 then
            way.id = "auction"
        elseif way.standings == 1 and way.factions[1] then
            way.id, way.faction = way.factions[1], way.factions[1]
        else
            way.id, way.mixed = #way.factions > 0 and table.concat(way.factions, "+") or "standing", true
        end
    end
    local runs, reach = 0, stuck or target
    -- Where a kind of way stopped short, tried from an earlier step: tried again from a step before there, it
    -- would stop at the same wall (Blacksmithing's trainer and vendor at 253, from 235, 241 and 245 alike), so
    -- the planner isn't run for it again until a step past it.
    local wall = {}
    -- The fork where the stretch of such patterns starting at the road's `cut`-th step begins, or nil where
    -- the road's own is the only way on from there.
    local function At(cut)
        local from = steps[cut].from
        -- What the road has by the fork: the recipes it learned and the patterns it bought on the way there are
        -- known to every way (none pays for the Runecloth Cuffs bought at 254 again), and the tools it made or
        -- bought on the way there are held (none makes the Arclight Spanner again).
        local had, tools = {}, {}
        for i = 1, cut - 1 do
            local step = steps[i]
            if step.learn and step.recipe.spell then had[step.recipe.spell] = true end
            if step.tool then tools[#tools + 1] = step.tool end
        end
        local function knownThen(spell) return known(spell) or had[spell] == true end
        -- The cheapest road's own way on, from the fork.
        local own = {}
        for i = cut, #steps do own[#own + 1] = steps[i] end
        local road = Way(own)
        road.cheapest = true
        Name(road)
        local ways, shapes = { road }, { [Shape(road)] = true }
        -- A way with some patterns alone; nil where it falls short of the road, is the same kind as the cheapest
        -- road's, or has the same steps as a way already found.
        local function Try(open, id, as)
            -- (The planner isn't run for a way of a kind already found: the cheapest road's takes its place.)
            for _, other in ipairs(ways) do
                if as ~= nil and other.id == as then return end
            end
            local kind = open .. ":" .. tostring(id)
            if wall[kind] and wall[kind] > from then return end
            runs = runs + 1
            local list, _, short = Professions.Plan(line, from, target, knownThen, breakAt, false,
                { keep = false, open = open, faction = id, priced = true, memo = memo, tools = tools })
            if #list == 0 or (short or target) < reach then
                wall[kind] = short or from
                return
            end
            local way = Way(list)
            if open == "standing" and way.standings == 0 then return end
            -- Every faction's patterns at once: named by the factions it takes, as the cheapest road's is.
            if as == nil then
                if way.standings == 1 and way.factions[1] then
                    as = way.factions[1]
                else
                    as, way.mixed = #way.factions > 0 and table.concat(way.factions, "+") or "standing", true
                end
            end
            way.id = as
            for _, other in ipairs(ways) do
                if other.id == as then return end
            end
            local shape = Shape(way)
            if shapes[shape] then return end
            shapes[shape] = true
            if type(as) == "number" then way.faction = as end
            ways[#ways + 1] = way
        end
        Try("coin", nil, "auction")
        Try("plain", nil, "plain")
        -- The factions worth a run: those whose vendors sell your side a pattern that could be a step on the way.
        local candidates, listed = {}, {}
        if sources and sources.Asks then
            for _, recipe in ipairs(Professions.Recipes(line)) do
                if (recipe.how == 2 or recipe.how == 3) and recipe.learn < target and not knownThen(recipe.spell)
                    and Chance(recipe, from) >= Professions.LEAST and not Professions.Needs(recipe) and not Barred(recipe) then
                    local least, with = sources.Asks(recipe.spell, faction)
                    if least and with and not listed[with] then
                        listed[with] = true
                        candidates[#candidates + 1] = with
                    end
                end
            end
        end
        table.sort(candidates)
        for _, id in ipairs(candidates) do Try("standing", id, id) end
        -- And one with every faction's patterns, where more than one faction could give a step: Timbermaw Hold's
        -- Wisdom of the Timbermaw to 285, then the Cenarion Circle's Venomspew to the cap.
        if #candidates > 1 then Try("standing", nil, nil) end
        local function Order(way)
            if way.id == "auction" then return -2 end
            if way.id == "plain" then return -1 end
            return type(way.id) == "number" and way.id or math.huge
        end
        if #ways < 2 then return nil end
        -- The steps every way begins with alike (the same recipe over the same skills) are the road's own: the
        -- ways part after them, and each is reckoned again from there.
        local same = 0
        while true do
            local first = road.steps[same + 1]
            local alike = first ~= nil
            for _, way in ipairs(ways) do
                local step = way.steps[same + 1]
                if not (first and step and step.recipe == first.recipe and step.from == first.from and step.to == first.to) then
                    alike = false
                    break
                end
            end
            if not alike then break end
            same = same + 1
        end
        local before = {}
        for i = 1, cut - 1 + same do before[i] = steps[i] end
        if same > 0 then
            for i, way in ipairs(ways) do
                local rest = {}
                for j = same + 1, #way.steps do rest[#rest + 1] = way.steps[j] end
                local again = Way(rest)
                again.cheapest = way.cheapest
                again.id, again.faction, again.mixed = way.id, way.faction, way.mixed
                ways[i] = again
            end
            -- One that asks no standing and, from where the ways part, no pattern from the auction house either
            -- is a trainer's and a coin vendor's way now: so it's named, unless a way is already.
            local ids = {}
            for _, way in ipairs(ways) do ids[way.id] = true end
            for _, way in ipairs(ways) do
                if way.standings == 0 and not way.auction and way.id == "auction" and not ids.plain then
                    way.id, ids.plain = "plain", true
                end
            end
            from = ways[1].steps[1].from
        end
        table.sort(ways, function(a, b)
            if a.unseen ~= b.unseen then return b.unseen end
            if not a.unseen and a.cost ~= b.cost then return a.cost < b.cost end
            if Order(a) ~= Order(b) then return Order(a) < Order(b) end
            return tostring(a.id) < tostring(b.id)
        end)
        return { from = from, to = target, before = before, ways = ways, after = {}, stuck = stuck, key = tostring(target),
                 runs = runs, tried = candidates }
    end
    -- From each step of such a pattern along the road, first to last, until one is a choice: other ways may
    -- join the road's only further on (Blacksmithing's from 250, past its drops from 235).
    for i, step in ipairs(steps) do
        if step.from >= skill and step.from < target and Professions.Found(step, faction) then
            local fork = At(i)
            if fork then
                fork.runs = runs
                return fork
            end
        end
    end
    return nil
end

-- Which of a fork's ways your pick names, as its place in `fork.ways`, and that way marked taken; nil, none
-- taken, where you haven't picked one or the pick names a way the fork no longer has: the road never picks for
-- you. A pick is { key, way }: the fork's `key` and what the way is (its `id`). One saved when a fork had two
-- ways, { key, taken = 1 or 2 }, is converted in place first: 1 the auction way, 2 the cheapest of the others;
-- read again it's already converted. Where the pick is for another fork, the second result is false, so it can be
-- dropped.
function Professions.ForkPick(fork, pick)
    local index, same = nil, type(pick) == "table" and pick.key == fork.key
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
-- place of what came after the fork; and its totals and stopping point, as Plan gives them. With no way taken,
-- the road up to the fork, and a fourth result true: it waits there for your pick. A way that goes on with the
-- recipe the road was making when the ways part (Runecloth Cuffs to 285 before Venomspew Gloves) is one step of
-- it with the one before, not two stops of the same recipe side by side.
function Professions.ForkRoad(line, fork, taken)
    local way = taken and fork.ways[taken]
    if not way then
        for _, w in ipairs(fork.ways) do if w.taken then way = w break end end
    end
    local steps = {}
    for _, step in ipairs(fork.before) do steps[#steps + 1] = step end
    if not way then return steps, (Totals(line, steps)), nil, true end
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
    return steps, totals, fork.stuck, false
end

-- How many different materials a fork's way `taken` (its place in `fork.ways`) takes, with the steps before the
-- fork: what the page's materials box has to have room for.
local ForkRoad = Professions.ForkRoad
function Professions.ForkMaterials(line, fork, taken)
    local n = 0
    for _ in pairs((select(2, ForkRoad(line, fork, taken)))) do n = n + 1 end
    return n
end

-- Your picks at forks, a profession each: ns.char.roadFork[line] = { key, way } (kept in memory instead while a
-- beta pretends a side or a skill). One a profession, so they stay few.
function Professions.Picks()
    local kept = ns.Pretend and ns.Pretend.Kept and ns.Pretend.Kept("roadFork")
    if kept then return kept end
    if type(ns.char) ~= "table" then return nil end
    if type(ns.char.roadFork) ~= "table" then ns.char.roadFork = {} end
    return ns.char.roadFork
end

-- Your pick at a profession's fork, in a few letters, for a page's memory of the road it worked out.
function Professions.PickKey(line)
    local picks = Professions.Picks()
    local pick = picks and picks[line]
    if type(pick) ~= "table" then return "" end
    return tostring(pick.key) .. "/" .. tostring(pick.way or pick.taken)
end

-- What's heard when the road shown changes by your hand: the Cheapest | Most profit switch flipped, a fork's way
-- picked, the number sold at auction typed. One message, and the Professions page and the profession panel both
-- listen: one that's open draws its road again there and then; a closed one reads the choice when it opens.
-- `line` is the profession it's for, nil for every one.
local listeners = {}
function Professions.OnRoadChange(fn) listeners[#listeners + 1] = fn end
function Professions.RoadChanged(line)
    for _, fn in ipairs(listeners) do
        if ns.Report then xpcall(function() fn(line) end, ns.Report) else fn(line) end
    end
end

-- Which way a profession's road is shown, kept per character (ns.char.roadWay[line]): "profit", the road counting
-- what its crafts sell for (Most profit), or "cheapest", where the switch starts.
function Professions.Way(line)
    local ways = type(ns.char) == "table" and ns.char.roadWay
    return (type(ways) == "table" and ways[line] == "profit") and "profit" or "cheapest"
end
function Professions.SetWay(line, way)
    if type(ns.char) ~= "table" or Professions.Way(line) == way then return end
    if type(ns.char.roadWay) ~= "table" then ns.char.roadWay = {} end
    ns.char.roadWay[line] = way == "profit" and "profit" or nil
    Professions.RoadChanged(line)
end

-- Your pick of a way at a profession's fork (`key`, the fork's; `way`, the way's id), the same pick from the page
-- or the panel.
function Professions.PickWay(line, key, way)
    local all = Professions.Picks()
    if not all then return end
    all[line] = { key = key, way = way }
    Professions.RoadChanged(line)
end

-- How many of each item a road counts at its auction price, the rest at a vendor's: the account's number, from
-- 0 to MOST_COPIES (more copies of one item than any step of a road makes, so "all of them"), else AUCTION_COPIES.
Professions.MOST_COPIES = 99
function Professions.Copies()
    local n = type(ns.db) == "table" and tonumber(ns.db.roadCopies)
    if n and n >= 0 and n <= Professions.MOST_COPIES and n == math.floor(n) then return n end
    return Professions.AUCTION_COPIES
end
function Professions.SetCopies(n)
    if type(ns.db) ~= "table" or n == Professions.Copies() then return end
    ns.db.roadCopies = n
    Professions.RoadChanged(nil)
end

-- Everything of your choosing a road is worked out from, in a few letters, for a page's memory of it: the pick at
-- its fork, the way shown and the number sold at auction.
function Professions.RoadKey(line)
    return Professions.PickKey(line) .. "|" .. Professions.Way(line) .. "|" .. Professions.Copies()
end

-- Whether two roads take the same recipes over the same skills.
local function SameSteps(a, b)
    if #a ~= #b then return false end
    for i, step in ipairs(a) do
        local other = b[i]
        if other.recipe ~= step.recipe or other.from ~= step.from or other.to ~= step.to then return false end
    end
    return true
end

local OneRoad, Solve
-- The one road last worked out, kept for each profession and way (Cheapest, Most profit), with what it was worked
-- out from: your skill, cap and recipes, the number sold at auction, the prices, your side, your pick at its fork,
-- the step in hand it starts from, and how many of each item in your bags and bank it read. The Professions page,
-- the profession panel and the fishing guide all ask for it here, so with the page and the panel both open a flip or
-- a bag change works it out once, not once for each (Most profit took up to 73 ms, Tailoring from 1); and a bag
-- change of an item it never read leaves it as it is.
local solved = {}
local function Hand(slot)
    local pretend = ns.Pretend and ns.Pretend.Kept and ns.Pretend.Kept("roadHand")
    local hands = pretend or (type(ns.char) == "table" and type(ns.char.roadHand) == "table" and ns.char.roadHand) or nil
    local hand = hands and hands[slot]
    if type(hand) ~= "table" then return "-" end
    return tostring(hand.spell) .. "-" .. tostring(hand.to)
end
-- What every road of a profession is worked out from, past your pick and the step in hand, in a few letters.
local function FromKey(line, skill, cap, known, rankAt, how)
    local marks = {}
    for i, recipe in ipairs(Professions.Recipes(line) or {}) do marks[i] = known(recipe.spell) and "1" or "0" end
    local prices = ns.ItemPrices
    return table.concat({ skill, cap, tostring(rankAt), table.concat(marks), math.floor(tonumber(how.copies) or Professions.AUCTION_COPIES),
        tostring(Priced()), prices and prices.seen or 0, prices and prices.scans or 0, tostring(prices and prices.useAuctionator),
        tostring(Compat.Faction()), tostring(Professions.Plan), tostring(Professions.Fork), Professions.CRAFT }, ";")
end
local function SolvedKey(line, skill, cap, known, rankAt, how)
    return FromKey(line, skill, cap, known, rankAt, how) .. ";" .. Professions.PickKey(line) .. ";" .. Hand(line) .. ";"
        .. (how.profit and Hand("sell" .. line) or "")
end
-- Whether the bags and bank still hold what a road read of them.
local function Unmoved(bags)
    for item, n in pairs(bags) do
        if (Compat.ItemCount(item, true) or 0) ~= n then return false end
    end
    return true
end
-- What the planner made of a road, before your pick at its fork is put in: the road (Plan's results) and its fork,
-- kept for each profession and way apart from the pick, so picking a way, or going back to one, only joins that
-- way onto the road and adds it up again; and the cheapest road Most profit is weighed against is the one Cheapest
-- shows. Its key is the one road's without the pick, with the step in hand its own planner starts from (Most
-- profit keeps one of its own). `halves` holds a road whose fork isn't worked out yet (Prepare). One of each a
-- profession and way, so they stay few.
local planned, halves = {}, {}
-- While a road is asked with `peek` (OneRoad): nothing is worked out, only what's kept is used.
local peeking = false
local function Slot(line, how)
    return tostring(line) .. (how.profit and ":profit" or ":cheapest") .. (how.keep == false and ":asked" or "")
end
local function PlanKey(line, skill, cap, known, rankAt, how)
    return FromKey(line, skill, cap, known, rankAt, how) .. ";" .. Hand(how.profit and ("sell" .. line) or line)
end
local function Fresh(kept, key) return kept ~= nil and kept.key == key and Unmoved(kept.bags) end
-- The planner's road for `how`, the first half of what's kept: { key, bags, plan (Plan's results), memo }.
local function Half(line, skill, cap, known, rankAt, how)
    local reads = bagReads
    bagReads = {}
    -- What materials and recipes come to, worked out once for the road and every way at its fork.
    local memo = {}
    local plan
    if how.profit then
        plan = { Professions.Plan(line, skill, cap, known, rankAt, true,
            { priced = true, copies = how.copies, every = true, keep = how.keep, memo = memo }) }
    else
        plan = { Professions.Cheapest(line, skill, cap, known, rankAt, how.copies, how.keep, memo) }
    end
    -- (Its key is taken once it's worked out: that sets the step in hand.)
    local half = { key = PlanKey(line, skill, cap, known, rankAt, how), bags = bagReads, plan = plan, memo = memo }
    bagReads = reads
    return half
end
-- And its fork, worked out from the half: { key, bags, plan, fork }.
local function Whole(line, skill, cap, known, rankAt, half)
    local reads = bagReads
    bagReads = half.bags
    local plan = half.plan
    local fork = Professions.Fork and Professions.Fork(line, skill, cap, known, rankAt, plan[1], plan[3], half.memo) or nil
    bagReads = reads
    return { key = half.key, bags = half.bags, plan = plan, fork = fork }
end
local function Planned(line, skill, cap, known, rankAt, how)
    local slot = Slot(line, how)
    local kept = planned[slot]
    if not Fresh(kept, PlanKey(line, skill, cap, known, rankAt, how)) then
        if peeking then return nil end
        local half = halves[slot]
        if not Fresh(half, PlanKey(line, skill, cap, known, rankAt, how)) then half = Half(line, skill, cap, known, rankAt, how) end
        halves[slot] = nil
        kept = Whole(line, skill, cap, known, rankAt, half)
        planned[slot] = kept
    end
    -- What it read of the bags counts for the road it goes into.
    if bagReads then
        for item, n in pairs(kept.bags) do bagReads[item] = n end
    end
    return kept
end
-- A piece of the planner's work on a road not shown yet, so showing it later costs no solve: its road one call,
-- its fork the next (each about half of it), and for Most profit the cheapest road it's weighed against too. True
-- once it's all kept. The Professions page asks it a frame at a time for the way its switch isn't on.
function Professions.Prepare(line, skill, cap, known, rankAt, how)
    how = type(how) == "table" and how or {}
    local list = how.profit and { how, { copies = how.copies, keep = how.keep } } or { how }
    for _, one in ipairs(list) do
        local slot = Slot(line, one)
        local key = PlanKey(line, skill, cap, known, rankAt, one)
        if not Fresh(planned[slot], key) then
            local half = halves[slot]
            if Fresh(half, key) then
                planned[slot], halves[slot] = Whole(line, skill, cap, known, rankAt, half), nil
            else
                halves[slot] = Half(line, skill, cap, known, rankAt, one)
            end
            return false
        end
    end
    return true
end

-- The one road, as the Professions page, the profession panel and the fishing guide show it: the cheapest way
-- (Cheapest) up to a fork; past the fork, the way you picked there, and until you pick one, nothing: the road
-- stops and waits. { steps, totals, stuck, sale (Tally's: what its materials and patterns cost and what its
-- crafts bring back, `copies` of an item at the auction price), made (what the bolts and bars it's short of
-- add, as Plan's fourth result), fork (nil where the road doesn't fork), taken
-- (the way's place in `fork.ways`, nil until you pick), waits (true while it stops at the fork), at (the skill
-- it runs to: the fork while it waits, else the cap), whole (Plan's results for the road before any fork) }. A
-- pick saved for another fork is dropped. `how` may hold `copies`; `keep` false, to leave the step in hand as it
-- was (Cheapest); and `profit`, for the same from the road counting what its crafts sell for ("Most profit", Plan's
-- `sell`, with its own step in hand) in place of the cheapest. It forks where its own road takes a pattern you'd have
-- to find, as the cheapest does: where both take one at the same place, at the same fork (Tailoring's Cenarion
-- Circle patterns at 285); where it takes none, it doesn't fork, as there's no choice to put to you (Blacksmithing
-- past 280: the cheapest wants Girdle of the Dawn for an Argent Dawn standing, Most profit the Huge Thorium
-- Battleaxe, a coin vendor's, to the cap). Making it stop at the cheapest's fork would have it wait for a pick it
-- doesn't need, offering a way that isn't the most profitable.
-- Most profit never ends dearer than the cheapest after selling: each is found a point at a time and priced whole
-- after, so on a few price sets it could (Tailoring: 2g to 28g dearer); where it would, it's the cheapest road,
-- and `same` says so (also where the two simply take the same steps). Not while either waits at a fork, as then
-- they don't reach the same skill.
function Professions.OneRoad(line, skill, cap, known, rankAt, how)
    how = type(how) == "table" and how or {}
    local slot = tostring(line) .. (how.profit and ":profit" or ":cheapest") .. (how.keep == false and ":asked" or "")
    local kept = solved[slot]
    if kept and kept.key == SolvedKey(line, skill, cap, known, rankAt, how) and Unmoved(kept.bags) then return kept.road end
    -- `peek`: only what the planner has already made of it, nil where it hasn't (the page sizes a box by the other
    -- way's road without working that out for it).
    bagReads = {}
    peeking = how.peek == true
    local road = Solve(line, skill, cap, known, rankAt, how)
    peeking = false
    -- (Its key is taken once it's worked out: that sets the step in hand, and drops a pick for another fork.)
    if road then solved[slot] = { key = SolvedKey(line, skill, cap, known, rankAt, how), bags = bagReads, road = road } end
    bagReads = nil
    return road
end

function Solve(line, skill, cap, known, rankAt, how)
    local out = OneRoad(line, skill, cap, known, rankAt, how)
    if not (out and how.profit) then return out end
    local cheap = OneRoad(line, skill, cap, known, rankAt, { copies = how.copies, keep = how.keep })
    if not cheap then return nil end
    local a, b = cheap.sale, out.sale
    if not (out.waits or cheap.waits) and a and b and a.unpriced == 0 and b.unpriced == 0 and b.spent - b.back > a.spent - a.back then
        cheap.same = true
        return cheap
    end
    out.same = SameSteps(out.steps, cheap.steps)
    return out
end

-- The road for `how`'s way with your pick put in: a table of its own each time, with the fork and its ways copied
-- (a pick marks one taken), over the planner's steps.
function OneRoad(line, skill, cap, known, rankAt, how)
    local made = Planned(line, skill, cap, known, rankAt, how)
    if not made then return nil end
    local plan = made.plan
    local out = { steps = plan[1], totals = plan[2], stuck = plan[3], made = plan[4], sale = plan[5], waits = false, at = cap, whole = plan }
    if not made.fork then return out end
    local fork, ways = {}, {}
    for k, v in pairs(made.fork) do fork[k] = v end
    for i, way in ipairs(made.fork.ways) do
        local copy = {}
        for k, v in pairs(way) do copy[k] = v end
        ways[i] = copy
    end
    fork.ways = ways
    local picks = Professions.Picks()
    local pick = picks and picks[line]
    local taken, same = Professions.ForkPick(fork, pick)
    if pick ~= nil and not same then picks[line] = nil end
    out.fork, out.taken = fork, taken
    out.steps, out.totals, out.stuck, out.waits = Professions.ForkRoad(line, fork, taken)
    out.made = select(2, Totals(line, out.steps))
    if out.waits then out.at = fork.from end
    -- Added up again: the road is now the steps up to the fork, or those and the way taken.
    local copiesWanted = how.copies
    copies = math.max(0, math.floor(tonumber(copiesWanted) or Professions.AUCTION_COPIES))
    sales, inside = {}, nil
    out.sale = Tally(out.steps, true)
    sales, copies = nil, Professions.AUCTION_COPIES
    return out
end
