-- Crafting profit: every recipe your characters know, with what it costs to
-- make, what it sells for and what's left after the auction house's cut. It
-- has a page of its own, sorted as you choose (ProfitPage.lua). The road to
-- each profession's cap, the cheapest or the one counting what its crafts sell
-- for, is the Professions page's.
--
-- Prices come from ItemPrices: Auctionator's when it's installed, else your
-- own auction house searches. Each material costs the least of buying it
-- (vendor or auction house) and making it from a recipe one of your
-- characters knows, unless that recipe waits on a long cooldown. A recipe
-- missing any price shows no profit at all, and says which item nobody has
-- seen.
local _, ns = ...
local Compat, Professions = ns.Compat, ns.Professions

local CraftProfit = ns.NewModule("craftprofit", {
    title = "Crafting profit",
    note = "A dashboard page of every recipe your characters know, by what it earns at the auction house after its cut. Prices from Auctionator when it's installed, else from your own auction house searches. /jsal profit",
    options = {
        { key = "road", title = "Price the road to the next rank", default = true,
          note = "The steps on the profession panel's and the Professions page's road say what their materials cost at these prices. The road itself is always the cheapest way at these prices." },
    },
})
ns.CraftProfit = CraftProfit

-- What the Leveling tab that was kept, let go: its option ("craftprofit.level") and the page opening on it
-- (craftView.tab "level"). Its number in the "Sell [10] of each at auction" box moves to the Professions page's
-- road (roadCopies), where that box is now, unless that has one. Run again, it changes nothing.
function CraftProfit.DropLeveling(db)
    if type(db) ~= "table" then return end
    if type(db.options) == "table" then db.options["craftprofit.level"] = nil end
    local view = db.craftView
    if type(view) == "table" then
        if view.tab == "level" then view.tab = nil end
        if view.copies ~= nil then
            if db.roadCopies == nil then db.roadCopies = view.copies end
            view.copies = nil
        end
    end
end
if ns.OnLoad then ns.OnLoad(function() CraftProfit.DropLeveling(ns.db) end) end

local Data = ns.ProfessionData

---------------------------------------------------------------------------
-- What each of your characters knows, kept for the whole account so every
-- character's recipes count wherever you are: ns.db.craftKnown[realm][name]
-- = { [line] = { spell, ... } }. Copied from what the character saw in its
-- profession window, at login and whenever that changes. A few hundred
-- numbers a character.
---------------------------------------------------------------------------
local priceMakers

-- What's seen before the game gives any realm's name is kept under this key, and joins the
-- realm's list once the name comes.
local NO_REALM = ""

-- This realm's list. Until the game gives the realm's name it's the one kept under no realm,
-- so the page shows what's kept; once the name comes, that one joins the realm's here.
local function Characters()
    local realm = Compat.Realm() or NO_REALM
    local all = type(ns.db.craftKnown) == "table" and ns.db.craftKnown or {}
    ns.db.craftKnown = all
    if realm ~= NO_REALM and all[NO_REALM] ~= nil then
        CraftProfit.MergeRealms(ns.db, realm)
        priceMakers = nil
        CraftProfit.changes = (CraftProfit.changes or 0) + 1
    end
    all[realm] = type(all[realm]) == "table" and all[realm] or {}
    return all[realm]
end
CraftProfit.Characters = Characters

-- A character not logged in for this long leaves the list (a deleted one would stay for
-- good); logging it in again brings it back.
local FORGET = 90 * 86400

-- This character's recipes, copied into the account's list with when (`t`): only the
-- professions it has now, so one it dropped goes too.
local function Copy()
    local name = Compat.MyName()
    if not name then return end
    local has = Professions.Lines and Professions.Lines()
    local mine = { t = Compat.ServerTime() }
    local all = type(ns.char.professions) == "table" and ns.char.professions or {}
    for line, p in pairs(all) do
        if type(p) == "table" and type(p.known) == "table" and (not has or has[line]) then
            local list = {}
            for spell in pairs(p.known) do list[#list + 1] = spell end
            table.sort(list)
            mine[line] = list
        end
    end
    local list = Characters()
    list[name] = mine
    for who, entry in pairs(list) do
        if who ~= name and type(entry) == "table" then
            -- One saved before the time was kept starts its count now.
            entry.t = tonumber(entry.t) or mine.t
            if mine.t - entry.t > FORGET then list[who] = nil end
        end
    end
    priceMakers = nil
    CraftProfit.changes = (CraftProfit.changes or 0) + 1
end

-- Whether the rows worked out at `stamp` still hold: no recipe learned and no price seen since,
-- and not at the auction house, where Auctionator's prices can change at any moment.
function CraftProfit.Stamp()
    return (CraftProfit.changes or 0) .. ":" .. (ns.ItemPrices.seen or 0)
end
function CraftProfit.Holds(stamp)
    return stamp == CraftProfit.Stamp() and not CraftProfit.atAuction
end

-- The page's rows took 32 ms to work out on its first open after a reload, even once they were
-- kept between opens. They're worked out ahead now: a while after logging in, and a few seconds
-- after the auction house closes. Not at the auction house, where they aren't kept, and not in a
-- fight. A newer wait replaces an older one. Not after Changed: that comes with every skill
-- point while you craft, and working them out there was a 32 ms stutter a few seconds after each.
-- The page starts them here and goes on with them a few milliseconds a frame (ProfitPage's Warm).
local warmRun = 0
function CraftProfit.WarmSoon(after)
    warmRun = warmRun + 1
    local run = warmRun
    local function Try()
        if run ~= warmRun or not CraftProfit.running or CraftProfit.atAuction then return end
        if Compat.InCombat() then return Compat.After(5, Try) end
        local page = ns.CraftProfitPage
        if not (page and page.Warm) then return end
        local started = debugprofilestop()
        xpcall(page.Warm, ns.Report)
        ns.Timed("Crafting profit, worked out ahead", started)
    end
    Compat.After(after, Try)
end

function CraftProfit.Changed()
    if not CraftProfit.running then return end
    Copy()
    if ns.Window and ns.Window.IsOpen and ns.Window.IsOpen("craftprofit") then ns.Window.Refresh() end
end

-- One list a realm. A list kept under the realm's name written another way ("Some Realm", from
-- GetRealmName) joins the one under its key ("SomeRealm"), and with this realm's key (`realm`) given,
-- the one kept while no realm was known ("") joins it too: a character there that's kept under
-- another realm and not this one goes to that one, as a name is on one realm only. Where both have a
-- character, the copy saved last (`t`) stays. Gives how many characters moved; run again, it changes
-- nothing.
local function Newer(a, b)
    if type(b) ~= "table" then return true end
    if type(a) ~= "table" then return false end
    return (tonumber(a.t) or 0) > (tonumber(b.t) or 0)
end
local function Join(all, from, to)
    local source = all[from]
    all[from] = nil
    if type(source) ~= "table" then return 0 end
    local list = type(all[to]) == "table" and all[to] or {}
    all[to] = list
    local moved = 0
    for name, entry in pairs(source) do
        if Newer(entry, list[name]) then list[name] = entry end
        moved = moved + 1
    end
    return moved
end
function CraftProfit.MergeRealms(db, realm)
    local all = type(db) == "table" and db.craftKnown
    if type(all) ~= "table" or not Compat.RealmKey then return 0 end
    local moved, keys = 0, {}
    for key in pairs(all) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
        local to = key ~= NO_REALM and (Compat.RealmKey(key) or NO_REALM)
        if to and to ~= key then moved = moved + Join(all, key, to) end
    end
    local blank = all[NO_REALM]
    realm = Compat.RealmKey(realm)
    if not realm or blank == nil then return moved end
    if type(blank) == "table" then
        for name, entry in pairs(blank) do
            local home = realm
            if not (type(all[realm]) == "table" and all[realm][name] ~= nil) then
                for key, list in pairs(all) do
                    if key ~= NO_REALM and type(list) == "table" and list[name] ~= nil then home = key end
                end
            end
            blank[name] = nil
            all[home] = type(all[home]) == "table" and all[home] or {}
            if Newer(entry, all[home][name]) then all[home][name] = entry end
            moved = moved + 1
        end
    end
    all[NO_REALM] = nil
    return moved
end
if ns.OnLoad then ns.OnLoad(function() CraftProfit.MergeRealms(ns.db) end) end
if ns.OnRealm then ns.OnRealm(function() Characters() end) end

-- Every recipe known on this realm: { [spell] = { line, who = { names } } },
-- and the names of the characters that know any.
function CraftProfit.Known()
    local known, names = {}, {}
    for name, lines in pairs(Characters()) do
        if type(lines) == "table" then
            local any = false
            for line, list in pairs(lines) do
                if type(list) == "table" then
                    for _, spell in ipairs(list) do
                        local k = known[spell]
                        if not k then k = { line = line, who = {} }; known[spell] = k end
                        k.who[#k.who + 1] = name
                        any = true
                    end
                end
            end
            if any then names[#names + 1] = name end
        end
    end
    table.sort(names)
    return known, names
end

-- The professions your characters know recipes of, as a set by line, from the kept lists alone: no
-- recipe is looked up, so the page's buttons can be laid out without working out its rows.
function CraftProfit.Lines()
    local lines = {}
    for _, entry in pairs(Characters()) do
        if type(entry) == "table" then
            for line, list in pairs(entry) do
                if type(list) == "table" and #list > 0 then lines[line] = true end
            end
        end
    end
    return lines
end

---------------------------------------------------------------------------
-- Costing.
---------------------------------------------------------------------------
-- The recipes by their spell, and each one's profession, a profession at a time: only those
-- your characters have are made into tables (the Professions' own, shared by every page), not
-- every profession's few thousand. The profession is kept here, not written on the recipe: one
-- more field on each would double the room each takes.
local bySpell, lineOf, indexed, absent = {}, {}, {}, {}
local function Index(line)
    indexed[line] = true
    for _, recipe in ipairs(Professions.Recipes(line) or {}) do
        lineOf[recipe] = lineOf[recipe] or line
        bySpell[recipe.spell] = recipe
    end
end
-- `line`, where it's known, is the profession to look in first.
local function RecipeBySpell(spell, line)
    if line ~= nil and not indexed[line] and type(Data[line]) == "table" and type(Data[line].recipes) == "table" then
        Index(line)
    end
    local found = bySpell[spell]
    if found == nil and spell ~= nil and not absent[spell] then
        -- Found in the data's own lists, which cost nothing to read, and that profession made into tables.
        for other, source in pairs(Data) do
            if not indexed[other] and type(source) == "table" and type(source.recipes) == "table" then
                for _, flat in ipairs(source.recipes) do
                    if flat[1] == spell then Index(other) break end
                end
            end
        end
        found = bySpell[spell]
        if found == nil then absent[spell] = true end
    end
    return found
end
CraftProfit.RecipeBySpell = RecipeBySpell

-- How deep making a material from another recipe goes: a bolt from cloth,
-- a cured hide from a hide; no further.
local DEPTH = 2

-- What one of an item costs you, in copper: the least of buying it and
-- making it from `makers` (item -> a known recipe that makes it). Returns
-- the cost, how ("vendor", "auction" or "craft") and the age of the oldest
-- price behind it, and the recipe where it's made; or nil and the item nobody has a price for.
local Cost
-- Whether a recipe takes something being made further up (`making`): two recipes that make each
-- other (a transmute and its way back) costed a material from the very thing being made.
local function Circular(recipe, making)
    if not making then return false end
    for _, reagent in ipairs(recipe.reagents) do
        if making[reagent.item] then return true end
    end
    return false
end
local function ItemCost(item, makers, depth, making)
    local best, how, age = ns.ItemPrices.Of(item)
    local maker
    -- Every known recipe that makes it is tried, and the cheapest counts. Not one that waits on a long
    -- cooldown (the one road's rule, Professions.LongWait): an Arcanite Bar comes once in two days, so
    -- the three an Arcanite Rod takes, and every rod after, are bought.
    for _, recipe in ipairs(depth < DEPTH and makers[item] or {}) do
        if not Professions.LongWait(recipe) and not Circular(recipe, making) then
            local made, missing, madeAge = Cost(recipe, makers, depth + 1, making)
            if not missing then
                made = made / math.max(1, recipe.makes or 1)
                if not best or made < best then best, how, age, maker = made, "craft", madeAge, recipe end
            end
        end
    end
    if not best then return nil, item end
    return best, how, age or 0, how == "craft" and maker or nil
end

-- What a craft's materials cost, the first material with no price, and the
-- age of the oldest price used.
function Cost(recipe, makers, depth, making)
    local total, missing, oldest = 0, nil, 0
    making = making or {}
    local mine = recipe.item and not making[recipe.item]
    if mine then making[recipe.item] = true end
    for _, reagent in ipairs(recipe.reagents) do
        local each, how, age = ItemCost(reagent.item, makers, depth or 0, making)
        if each then
            total = total + each * reagent.count
            oldest = math.max(oldest, age)
        else
            missing = missing or how
        end
    end
    if mine then making[recipe.item] = nil end
    return math.floor(total + 0.5), missing, oldest
end
CraftProfit.Cost = Cost

-- Which known recipes make each item: all of them, in the same order every time. One was
-- kept, whichever came first, so an item two recipes make (a bar smelted or transmuted) was
-- costed by either, and not always the same one.
local function Makers(known)
    local makers = {}
    for spell, k in pairs(known) do
        local recipe = RecipeBySpell(spell, k.line)
        if recipe and recipe.item then
            local list = makers[recipe.item] or {}
            makers[recipe.item] = list
            list[#list + 1] = recipe
        end
    end
    for _, list in pairs(makers) do
        table.sort(list, function(a, b) return a.spell < b.spell end)
    end
    return makers
end

-- What a row's recipe already says, the row reads from it rather than keeping: its profession
-- (`line`), what it makes (`item`), and whether its prices are old (`old`, from `age`).
local ROW = { __index = function(row, key)
    local recipe = rawget(row, "recipe")
    if key == "line" then return recipe and lineOf[recipe] end
    if key == "item" then return recipe and recipe.item end
    if key == "old" then return (rawget(row, "age") or 0) > ns.ItemPrices.OLD end
end }

-- A recipe as a row of the page: what it makes, what that costs and sells
-- for, the profit after the cut, how old its prices are, and what's missing.
-- A page keeps a row for every recipe, a few thousand with All recipes, so a row holds only what
-- the list is drawn and sorted by; what its tooltip says is worked out when it's asked for
-- (CraftProfit.Parts, CraftProfit.KnownBy).
local function Row(spell, recipe, makers)
    local row = setmetatable({ spell = spell, recipe = recipe }, ROW)
    local cost, missing, age = Cost(recipe, makers, 0)
    row.cost, row.missing = not missing and cost or nil, missing
    if recipe.item then
        local unit, sold = ns.ItemPrices.Auction(recipe.item)
        if unit then
            row.sells = unit * math.max(1, recipe.makes or 1)
            age = math.max(age, sold)
        end
    end
    row.age = age
    if row.cost and row.sells then
        row.profit = math.floor(row.sells * (1 - ns.ItemPrices.CUT)) - row.cost
    end
    return row
end

-- One craft priced, for the profession panel's road: what its materials cost
-- (the item nobody has a price for instead, if any) and what it sells for,
-- by the same reckoning as the page's rows, and how old its oldest price is (the
-- page's SEEN), in seconds.
--
-- Who makes what is kept for the one paint: the panel asks for each step of its road, and each
-- ask read every character's every recipe over again.
local function PriceMakers()
    local now = GetTime and GetTime()
    if not priceMakers or not now or priceMakers.at ~= now then
        priceMakers = { at = now, makers = Makers((CraftProfit.Known())) }
    end
    return priceMakers.makers
end

function CraftProfit.CraftPrice(recipe)
    local row = Row(recipe.spell, recipe, PriceMakers())
    return row.cost, row.sells, row.missing, row.age
end

-- What goes into one craft, for a row's tooltip: each material, how many, what one costs and how
-- ("vendor", "auction" or "craft"), by the same reckoning as the row; for one that's made, the recipe it's
-- made with (`made`). `depth` is how many makings deep the craft already is (0 when left out): the parts of
-- what one made material is made from are Parts(made, 1), priced as that material's own price was.
function CraftProfit.Parts(recipe, depth)
    local makers, parts = PriceMakers(), {}
    local making = recipe.item and { [recipe.item] = true } or nil
    for _, reagent in ipairs(recipe.reagents) do
        local each, how, _, made = ItemCost(reagent.item, makers, depth or 0, making)
        parts[#parts + 1] = { item = reagent.item, count = reagent.count, each = each, how = each and how or nil, made = made }
    end
    return parts
end

-- Who on this realm knows a recipe, in the order CraftProfit.Known lists them.
function CraftProfit.KnownBy(spell)
    local who = {}
    for name, lines in pairs(Characters()) do
        if type(lines) == "table" then
            for _, list in pairs(lines) do
                if type(list) == "table" then
                    for _, known in ipairs(list) do
                        if known == spell then who[#who + 1] = name end
                    end
                end
            end
        end
    end
    return who
end

-- The page's rows as a piece of work that can stop and go on: costing every recipe in one go was
-- the longest frame the page had. What's to cost is listed here, in the order the rows come out
-- in, and nothing is costed yet: `lines` are the professions whose recipes are still to be made
-- into tables, `spells` the known recipes (Recipes you know), and `rows` fills as
-- CraftProfit.Work goes.
local function Job(all)
    local known, names = CraftProfit.Known()
    local job = { all = all, known = known, names = names, rows = {}, lines = {}, stage = 1, at = 0 }
    if all then
        local has = {}
        for _, k in pairs(known) do has[k.line] = true end
        for line, source in pairs(Data) do
            if has[line] and type(source) == "table" and type(source.recipes) == "table" then
                job.lines[#job.lines + 1] = line
            end
        end
    else
        local spells, seen = {}, {}
        for spell, k in pairs(known) do
            spells[#spells + 1] = spell
            local line = k.line
            if not seen[line] then
                seen[line] = true
                if type(Data[line]) == "table" and type(Data[line].recipes) == "table" then
                    job.lines[#job.lines + 1] = line
                end
            end
        end
        job.spells = spells
    end
    return job
end

-- Goes on with a job for `ms` milliseconds at most (to its end with none), and says whether it's
-- done. It can stop after any one profession made into tables and after any one row, so a call
-- runs over by one of those at most. The rows are the same however the work is cut: each is
-- costed from the same recipes and prices, in the same order.
function CraftProfit.Work(job, ms)
    if job.stage == 4 then return true end
    local clock = debugprofilestop
    local started = ms and clock()
    -- Each profession's recipes made into tables, one profession a step.
    while job.stage == 1 do
        job.at = job.at + 1
        local line = job.lines[job.at]
        if not line then
            job.stage, job.at = 2, 0
        elseif not indexed[line] then
            Index(line)
            if ms and clock() - started >= ms then return false end
        end
    end
    -- Who makes what: one pass over what's known, with every recipe already a table.
    if job.stage == 2 then
        job.makers = Makers(job.known)
        job.stage, job.at, job.within = 3, 1, 1
        if ms and clock() - started >= ms then return false end
    end
    local rows, known, makers = job.rows, job.known, job.makers
    if job.all then
        -- Every recipe of each profession, a row each.
        while job.lines[job.at] do
            local line = job.lines[job.at]
            local recipe = (Professions.Recipes(line) or {})[job.within]
            if recipe then
                job.within = job.within + 1
                local spell = recipe.spell
                local row = Row(spell, RecipeBySpell(spell, line) or recipe, makers)
                if not known[spell] then row.known = false end
                rows[#rows + 1] = row
                if ms and clock() - started >= ms then return false end
            else
                job.at, job.within = job.at + 1, 1
            end
        end
    else
        local spells = job.spells
        while spells[job.at] do
            local spell = spells[job.at]
            job.at = job.at + 1
            local recipe = RecipeBySpell(spell, known[spell].line)
            if recipe then
                rows[#rows + 1] = Row(spell, recipe, makers)
                if ms and clock() - started >= ms then return false end
            end
        end
    end
    -- Done: only the rows and the names are kept.
    job.stage, job.known, job.makers, job.spells, job.lines = 4, nil, nil, nil, nil
    return true
end

-- Every recipe your characters know, one row each. With `spread`, nothing is costed yet: the rows
-- given are empty and fill as the job, the third value, is handed to CraftProfit.Work.
function CraftProfit.ProfitRows(spread)
    local job = Job(false)
    if not spread then CraftProfit.Work(job) end
    return job.rows, job.names, job
end

-- Every recipe of the professions your characters have, known or not, so the
-- most profitable one to learn can be found. Each player sees their own
-- professions'. A row's `known` is false for one none of your characters has.
-- `spread` as for ProfitRows.
function CraftProfit.AllRows(spread)
    local job = Job(true)
    if not spread then CraftProfit.Work(job) end
    return job.rows, job.names, job
end

---------------------------------------------------------------------------
-- Starting.
---------------------------------------------------------------------------
function CraftProfit:OnEnable()
    ns.ItemPrices.useAuctionator = true
    local events = CreateFrame("Frame")
    -- The shopping list hears the auction house too: while it runs, its ear is enough and no search
    -- is read twice (below). Heard here always, so prices are still kept once it's switched off.
    for _, event in ipairs(ns.ItemPrices.EVENTS) do pcall(events.RegisterEvent, events, event) end
    -- Items arriving are heard here only where there's no door for many at once: with it
    -- (Compat.ItemsReady) the page asks for a list's names in one go and hears of them there, so
    -- nothing of this runs for every item the game loads while you play.
    if not Compat.ItemsReady then
        pcall(events.RegisterEvent, events, "GET_ITEM_INFO_RECEIVED")
        pcall(events.RegisterEvent, events, "ITEM_DATA_LOAD_RESULT")
    end
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:RegisterEvent("AUCTION_HOUSE_CLOSED")
    local naming = false
    events:SetScript("OnEvent", ns.Safe(CraftProfit, function(_, event, arg1)
        arg1 = Compat.Plain(arg1)
        if event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
            -- Whatever Auctionator scanned there is in the next rows.
            CraftProfit.atAuction = event == "AUCTION_HOUSE_SHOW"
            CraftProfit.changes = (CraftProfit.changes or 0) + 1
            if not CraftProfit.atAuction then CraftProfit.WarmSoon(3) end
        elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
            -- A name or quality comes a moment after it's first asked for:
            -- paint once for a burst of them.
            if not naming and ns.Window.IsOpen("craftprofit") then
                naming = true
                Compat.After(0.3, ns.Safe(CraftProfit, function()
                    naming = false
                    -- Only the rows on screen are drawn again, with their names.
                    local page = ns.CraftProfitPage
                    if page and page.PaintList and ns.Window.IsOpen("craftprofit") then page.PaintList() end
                end))
            end
        elseif not (ns.Shopping and ns.Shopping.running) then
            ns.ItemPrices.OnAuctionEvent(event, arg1)
        end
    end))
    self.events = events
    -- Copied here and now: Changed waits for the part to be running, which it only is once
    -- this returns, so a character's recipes weren't kept until its profession window opened.
    Copy()
    -- After the Gear plan has filled ahead (it starts at 8 seconds), so the two don't meet.
    CraftProfit.WarmSoon(15)
end

function CraftProfit:OnDisable()
    ns.ItemPrices.useAuctionator = false
    if self.events then self.events:UnregisterAllEvents() end
end


ns.Command("profit", function()
    if CraftProfit.running then
        ns.Window.Open("craftprofit")
    else
        ns.Print("Crafting profit is off. Turn it on in Settings, under Professions.")
    end
end)
