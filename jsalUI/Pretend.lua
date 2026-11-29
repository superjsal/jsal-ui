-- Pretend to be level 60, in a beta only (a version that says "beta"; a release has no such
-- command): /jsal pretend 60 and /jsal pretend off. While it's on, the pages that show what's
-- built for level 60 (Endgame, Home's top card, the Journal's Summary and Characters tabs) draw made-up answers
-- in the game's own fonts and layout: this character at 60 with 9 of 16 slots of its set, two
-- made-up alts with raids saved and cooldowns ready and running, some raid consumables held.
--
-- This is the one place those pages ask: their level, the characters, what's in the bags for raid
-- night, where the set stands, raid night's own choices, and whether the shopping list may be
-- changed. Off, each answer is the game's or the saved one, unchanged. On, nothing is saved:
-- the made-up answers are kept in memory, raid night's choices too, the shopping list is left
-- alone, and none of it goes to the guild (nothing here is ever sent). It's off again after a
-- /reload, and the dashboard's title bar says "pretend 60" while it's on.
--
-- /jsal pretend horde (or alliance) makes Compat.Faction give the pages that side: the dungeon
-- guide's order, the gear plan's sets, recipe labels and the profession road, the nearest trainer.
-- What is kept or sent asks the game (Compat.Faction(true)): the flight bar's times and what it
-- shares or hears. The profession road's passed steps and step in hand, and the shopping list, are
-- kept in memory while it's on. It goes with pretend 60, and /jsal pretend off or a /reload ends both.
--
-- /jsal pretend skill <profession> <skill> ("cooking 190", or the skill line's number, "185 190")
-- makes Professions.Mine give that one profession at that skill, its rank's cap the next above it,
-- knowing what its trainers teach up to there and nothing else; what's in your bags is your own. The
-- Professions page, the road and the shopping list draw from it; what's kept (the Journal's
-- characters and ranks, crafting profit's recipes, rank reminders) asks the game's list, and the
-- road's steps and the shopping list are kept in memory as for a side. Off as the others are.
--
-- /jsal pretend dungeon <name> ("stockade", "sm", "brd") makes the one door for a dungeon's quests in your log
-- (Dungeons.Held, Dungeons.Here) answer as if you were inside that dungeon holding up to six of its real quests,
-- with their real objectives from the data (its items by name, its creatures to kill, each count): a third of them
-- ready to hand in, the rest part way. The dungeon quest log shows them, and the Dungeon guide's map marks and boss
-- sheet. /jsal pretend dungeon step does the next objective still to do, and a quest whose last it was is ready to
-- hand in. Nothing is read into your quest log or saved; off as the others are.
local _, ns = ...
local Compat = ns.Compat

-- on: pretending to be level 60. faction: the side pretended ("Horde" or "Alliance"), else nil.
-- skill: the profession pretended, { line, skill, cap }, else nil.
local Pretend = { on = false, faction = nil, skill = nil }
ns.Pretend = Pretend

local LEVEL = 60
-- What's in the bags while pretending: a night's flasks and Greater Mageblood, four of a night's
-- steaks, a stack of Major Mana Potions.
local HELD = { [274274] = 2, [250341] = 6, [250072] = 4, [13444] = 5 }
-- The made-up next run when your set has nothing left to get: Stratholme, with three pre-raid pieces that drop
-- there (Cape of the Black Baron and Seal of Rivendare from Baron Rivendare, 12% and 16%; Plaguehound Leggings from
-- a Crypt Beast, no count), so a piece pictured beside a run's name always drops in it.
local MADE_RUN = { name = "Stratholme", chance = { 12, 16 },
                   pieces = { { 13340, "Back", "Baron Rivendare", 12 }, { 13345, "Finger 1", "Baron Rivendare", 16 },
                              { 18736, "Legs", "Crypt Beast" } } }

-- This character's level.
function Pretend.Level()
    if Pretend.on then return LEVEL end
    return UnitLevel("player") or 1
end

-- How many of an item you have, in your bags (and bank).
function Pretend.ItemCount(item, bank)
    if Pretend.on then return HELD[item] or 0 end
    return Compat.ItemCount(item, bank)
end

local made

-- The pretended characters, made once until pretend is turned off.
local function MakeCharacters(J, me)
    local now = Compat.ServerTime()
    made = {}
    for name, c in pairs(J and J.Characters() or {}) do
        local copy = {}
        for k, v in pairs(c) do copy[k] = v end
        copy.lockouts, copy.cooldowns = nil, nil
        made[name] = copy
    end
    local _, classFile = UnitClass("player")
    local mine = made[me] or { name = me, class = UnitClass("player"), classFile = classFile, updated = now }
    mine.level = LEVEL
    mine.lockouts = { { "Molten Core", now + 2 * 86400 + 15 * 3600, 4, 10 } }
    mine.cooldowns = { ["Salt Shaker"] = now + 14 * 3600 }
    made[me] = mine
    made.Corwen = { name = "Corwen", class = "Mage", classFile = "MAGE", level = LEVEL, zone = "Undercity", money = 882000,
                    professions = { { name = "Alchemy", skill = 300, cap = 300 }, { name = "Herbalism", skill = 300, cap = 300 } },
                    rep = { id = 529, name = "Argent Dawn", reaction = 6, have = 4200, need = 12000 },
                    cooldowns = { ["Transmute"] = now + 33 * 3600 }, updated = now - 86400 }
    made.Liesl = { name = "Liesl", class = "Priest", classFile = "PRIEST", level = LEVEL, zone = "Blackrock Mountain", money = 412000,
                   professions = { { name = "Tailoring", skill = 300, cap = 300 }, { name = "Alchemy", skill = 285, cap = 300 } },
                   lockouts = { { "Blackwing Lair", now + 2 * 86400 + 15 * 3600, 3, 8 }, { "Onyxia's Lair", now + 86400 + 15 * 3600, 1, 1 } },
                   cooldowns = { ["Transmute"] = 0, ["Mooncloth"] = 0 }, updated = now - 3 * 86400 }
end

-- Every character the Journal has seen, to show. Off: this character's line saved afresh first,
-- as the Characters tab always has. On: copies, this one at 60 with a cooldown running, and two
-- made-up 60s with a raid each and cooldowns; nothing saved is read into or written. The copies
-- are made once, but this character's reputation is the game's own each time it's asked, so one
-- picked in the Reputation window shows on its card while pretending.
function Pretend.Characters()
    local J = ns.Journal
    if not Pretend.on then
        if J and J.SaveCharacter then J.SaveCharacter() end
        return J and J.Characters() or {}
    end
    local me = Compat.MyName() or "Tamsin"
    if not made then MakeCharacters(J, me) end
    local rep = J and J.MyRep and J.MyRep()
    if rep ~= nil then made[me].rep = rep end
    return made
end

-- The made-up next run, in Goal.Runs' shape: its pieces, and the share of runs that bring at least one.
local function MadeRun()
    local pieces, miss = {}, 1
    for _, p in ipairs(MADE_RUN.pieces) do
        pieces[#pieces + 1] = { row = { label = p[2], goal = { id = p[1] } }, boss = p[3], chance = p[4] }
    end
    for _, chance in ipairs(MADE_RUN.chance) do miss = miss * (1 - chance / 100) end
    return { name = MADE_RUN.name, any = 1 - miss, pieces = pieces }
end

-- Where your pre-raid set stands (GearGoal.Summary's shape), nil without one. On: your own set at 60, about nine
-- of its sixteen slots worn. What's next is your set's own, as the Gear plan's WHERE TO GO has it: the runs with
-- the pieces that drop in each, the pieces got another way, those with no known source. Only where that has
-- nothing left to get (no set, or every piece worn) is the next run made up.
function Pretend.GoalSummary()
    local Goal = ns.GearGoal
    if not Pretend.on then
        return Goal and Goal.running and Goal.Summary and Goal.Summary() or nil
    end
    local real
    if Goal and Goal.Summary then
        local ok, s = pcall(Goal.Summary)
        if ok then real = s end
    end
    local runs, other, unknown = real and real.runs or {}, real and real.other or {}, real and real.unknown or 0
    local made = #runs == 0 and #other == 0 and unknown == 0
    if made then runs, other, unknown = { MadeRun() }, {}, 0 end
    local of = real and (real.of or 0) > 0 and real.of or 16
    -- Short of done: what's next always has a piece to get.
    local left = made and #runs[1].pieces or 1
    return { at = math.max(0, math.min(of - left, math.floor(of * 9 / 16 + 0.5))), of = of,
             name = real and real.name or "Pre-raid", own = real and real.own or nil, rows = real and real.rows or {},
             places = real and real.places or nil, waitingIds = real and real.waitingIds or nil,
             runs = runs, other = other, unknown = unknown }
end

-- The Journal's nights and bosses (Journal\Nights.lua's shape): the saved ones; while pretending,
-- three weeks at 60 made up, a dungeon night every day or two with made-up groupmates.
local madeJournal
local GROUP = { "Odrin", "Maelis", "Fenwick", "Sorrel", "Brannoc", "Ysolde", "Wren" }
local RUNS = { { "Stratholme", 9 }, { "Lower Blackrock Spire", 7 }, { "Scholomance", 8 }, { "Upper Blackrock Spire", 5 } }
function Pretend.JournalData()
    local N = ns.Journal and ns.Journal.Nights
    if not Pretend.on then return N and N.Data() or { nights = {}, bosses = {} } end
    if madeJournal then return madeJournal end
    local now = Compat.ServerTime()
    local byName = {}
    for _, d in ipairs(ns.DungeonData or {}) do byName[d.name] = d end
    local since = now - 21 * 86400
    local nights, bosses = {}, {}
    for day = 20, 0, -1 do
        if day % 2 == 0 or day == 0 or day == 1 then
            local run = RUNS[(day % #RUNS) + 1]
            local d = byName[run[1]]
            local at = now - day * 86400 - 2 * 3600
            local n = { at = at, place = run[1], map = d and d.map, secs = 3600 + (day * 397) % 4000, kills = 0, bosses = {},
                        wipes = (day * 7) % 4, deaths = day % 5 == 0 and 1 or 0, gold = 180000 + day * 3100, items = {}, left = at + 5000,
                        lv = LEVEL, with = { GROUP[(day % 7) + 1], GROUP[((day + 2) % 7) + 1], GROUP[((day + 4) % 7) + 1],
                                             GROUP[((day + 5) % 7) + 1], others = 4, guild = 2, hidden = 0 } }
            for k, b in ipairs(d and d.bosses or {}) do
                if k <= run[2] - (day % 3) then
                    n.kills = n.kills + 1
                    n.bosses[#n.bosses + 1] = b[1]
                    local rec = bosses[b[1]] or { kills = 0, wipes = 0, first = at + k * 600, fight = 50 + (k * 37) % 140, lv = LEVEL,
                                                    with = { n.with[1], n.with[2], n.with[3], n.with[4], others = 4, guild = 2, hidden = 0 } }
                    rec.kills, rec.last = rec.kills + 1, at + k * 600
                    if k == 3 and n.wipes > 0 then rec.wipes = rec.wipes + 1 end
                    bosses[b[1]] = rec
                end
            end
            nights[#nights + 1] = n
        end
    end
    madeJournal = { nights = nights, bosses = bosses, since60 = since }
    return madeJournal
end

-- Raid night's own choices: the saved ones, or while pretending, ones kept in memory.
local night = {}
function Pretend.RaidNight()
    if Pretend.on then return night end
    if type(ns.char.raidNight) ~= "table" then ns.char.raidNight = {} end
    return ns.char.raidNight
end

-- Whether the shopping list may be changed from a page: not while pretending.
function Pretend.Listable()
    return not Pretend.on
end

-- What's kept in memory while pretending a side or a skill: the profession road's passed steps and the
-- step in hand, and the shopping list, so nothing worked out for what's pretended is saved.
local kept = {}
local function Aside() return Pretend.faction ~= nil or Pretend.skill ~= nil end

-- A table kept in memory in place of the saved one of that name (ns.char.profRoad, ns.char.roadHand)
-- while pretending a side or a skill; nil otherwise, and the saved one is used.
function Pretend.Kept(name)
    if not Aside() then return nil end
    kept[name] = kept[name] or {}
    return kept[name]
end

local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end

-- The shopping list: nil (the saved one is used) unless pretending a side or a skill, then a copy of
-- the saved one made the first time it's asked for, changed in memory only.
function Pretend.ShoppingList()
    if not Aside() then return nil end
    if not kept.shopping then
        kept.shopping = Copy(ns.char and type(ns.char.shopping) == "table" and ns.char.shopping or {})
    end
    return kept.shopping
end

-- Fishing has no crafting data: its own page reads the pretended skill through Pretend.Fishing.
local FISHING = 356

-- The skill line a profession's name or number is ("cooking", "first aid", "185"), else nil.
local function LineOf(word)
    local data = ns.ProfessionData or {}
    local n = tonumber(word)
    if n and type(data[n]) == "table" then return n end
    if word == "fishing" or n == FISHING then return FISHING end
    for line, p in pairs(data) do
        if type(p) == "table" and type(p.name) == "string" and p.name:lower() == word then return line end
    end
end

-- Each profession's name as the command takes it, in order.
local function Names()
    local out = {}
    for _, p in pairs(ns.ProfessionData or {}) do
        if type(p) == "table" and type(p.name) == "string" then out[#out + 1] = p.name:lower() end
    end
    table.sort(out)
    out[#out + 1] = "fishing"
    return out
end

-- A spell of each profession that has its picture, for the made-up one's tile.
local PICTURE = { [171] = 2259, [164] = 2018, [333] = 7411, [202] = 4036, [165] = 2108, [197] = 3908,
                  [186] = 2575, [185] = 2550, [129] = 3273 }

-- The professions to show while pretending a skill: the one pretended, else nil (the game's).
function Pretend.Professions()
    local s = Pretend.skill
    if not s then return nil end
    -- Fishing is shown as its own tile (Pretend.Fishing), so the crafts are none.
    if s.line == FISHING then return {} end
    local data = ns.ProfessionData and ns.ProfessionData[s.line]
    local icon
    for _, p in ipairs(ns.Professions and ns.Professions.Mine and ns.Professions.Mine(true) or {}) do
        if p.line == s.line then icon = p.icon end
    end
    if not icon and PICTURE[s.line] and Compat.SpellInfo then
        local _, picture = Compat.SpellInfo(PICTURE[s.line])
        icon = picture
    end
    local name = data and data.name or tostring(s.line)
    return { { line = s.line, name = name, game = name, icon = icon, skill = s.skill, cap = s.cap, pretend = true } }
end

-- Fishing as the Professions page reads it (Fishing.Mine's shape) while Fishing is pretended, else nil.
function Pretend.Fishing()
    local s = Pretend.skill
    if not (s and s.line == FISHING) then return nil end
    local icon
    if Compat.SpellInfo then
        local _, picture = Compat.SpellInfo(7620)
        icon = picture
    end
    return { line = FISHING, name = "Fishing", icon = icon, skill = s.skill, cap = s.cap, bonus = 0, pretend = true }
end

-- The title bar's words while pretending, else nil: "pretend 60", "pretend Horde", "pretend 60, Horde",
-- "pretend Cooking 190", "pretend The Stockade".
function Pretend.Words()
    local parts = {}
    if Pretend.on then parts[#parts + 1] = "60" end
    if Pretend.faction then parts[#parts + 1] = Pretend.faction end
    if Pretend.skill then
        local data = ns.ProfessionData and ns.ProfessionData[Pretend.skill.line]
        local name = Pretend.skill.line == FISHING and "Fishing" or data and data.name or tostring(Pretend.skill.line)
        parts[#parts + 1] = name .. " " .. Pretend.skill.skill
    end
    if Pretend.dungeon then parts[#parts + 1] = Pretend.dungeon.d.name end
    if #parts == 0 then return nil end
    return "pretend " .. table.concat(parts, ", ")
end

-- Every open page and window drawn again, once, with what's worked out for the old answers let go.
local function Repaint()
    if ns.Gear and ns.Gear.PlansChanged then ns.Gear.PlansChanged() end
    -- The Training Planner's reading names your side's weapon masters.
    if ns.Training and ns.Training.Forget then ns.Training.Forget() end
    local panel = ns.modules and ns.modules.professionpanel
    if panel and panel.Forget then panel.Forget() end
    if panel and panel.Refresh then panel.Refresh() end
    if ns.Shopping and ns.Shopping.Refresh then ns.Shopping.Refresh() end
    if ns.Window and ns.Window.Refresh then ns.Window.Refresh() end
    -- The dungeon quest log, for a dungeon pretended or let go.
    if ns.DungeonLog and ns.DungeonLog.Check then ns.DungeonLog.Check() end
end

-- A dungeon to pretend to be in (/jsal pretend dungeon <name>): { d = the dungeon (ns.DungeonData's), quests = the
-- made-up quests in your log, in Dungeons.Held's shape }, else nil.
Pretend.dungeon = nil

-- What players call a dungeon, for the command: typed words, so English is fine here.
local CALLED = {
    rfc = "Ragefire Chasm", wc = "Wailing Caverns", dm = "The Deadmines", vc = "The Deadmines", sfk = "Shadowfang Keep",
    bfd = "Blackfathom Deeps", stocks = "The Stockade", gnomer = "Gnomeregan", rfk = "Razorfen Kraul", sm = "Scarlet Monastery",
    rfd = "Razorfen Downs", uld = "Uldaman", zf = "Zul'Farrak", mara = "Maraudon", st = "Sunken Temple",
    brd = "Blackrock Depths", lbrs = "Lower Blackrock Spire", ubrs = "Upper Blackrock Spire", strat = "Stratholme",
    scholo = "Scholomance", dme = "Dire Maul: East", dmw = "Dire Maul: West", dmn = "Dire Maul: North",
    mc = "Molten Core", ony = "Onyxia's Lair", bwl = "Blackwing Lair", zg = "Zul'Gurub",
}

-- A dungeon's words, lower case, letters and digits only.
local function Plainly(text)
    local out = {}
    for word in tostring(text or ""):lower():gsub("'", ""):gmatch("[%w]+") do out[#out + 1] = word end
    return out
end

-- The dungeon the player's words mean, loosely ("stockade", "sm lib", "brd"); nil for none.
function Pretend.FindDungeon(typed)
    local said = Plainly(typed)
    if #said == 0 then return nil end
    local byName = {}
    for _, d in ipairs(ns.DungeonData or {}) do byName[d.name] = byName[d.name] or d end
    local whole = table.concat(said, " ")
    if CALLED[whole] and byName[CALLED[whole]] then return byName[CALLED[whole]] end
    local best, most = nil, 0
    for _, d in ipairs(ns.DungeonData or {}) do
        local own = Plainly(d.name)
        local plain = table.concat(own, " ")
        if plain == whole or plain == "the " .. whole then return d end
        -- A point for each word that is one of its names' short forms, or starts a word of its name.
        local score = 0
        for i, word in ipairs(said) do
            local hit = CALLED[word] == d.name
            for _, w in ipairs(own) do
                if not hit and w ~= "the" and w:sub(1, #word) == word and (#word >= 3 or w == word) then hit = true end
            end
            if hit then
                score = score + 1
            elseif i == 1 then
                score = -1
                break
            end
        end
        if score > most then best, most = d, score end
    end
    return best
end

-- Every dungeon's name, for the line that lists them.
local function DungeonNames()
    local out = {}
    for _, d in ipairs(ns.DungeonData or {}) do
        if not d.raid then out[#out + 1] = d.name end
    end
    return table.concat(out, ", ")
end

-- An item's name where the game has it loaded, asking it to load one it hasn't.
local function ItemName(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = get and get(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name
end

-- A quest's objectives from the data (ns.DungeonQuestNeeds), none done yet: an item by ID or a creature to kill by
-- name, each with how many (one where the data doesn't know).
local function Needs(id)
    local needs = ns.DungeonQuestNeeds and ns.DungeonQuestNeeds[id] or {}
    local out = {}
    for i = 1, #needs - 1, 2 do
        local what, need = needs[i], needs[i + 1]
        need = need > 0 and need or 1
        if type(what) == "number" then
            out[#out + 1] = { item = what, kind = "item", have = 0, need = need, done = false }
        else
            out[#out + 1] = { name = what, kind = "monster", have = 0, need = need, done = false }
        end
    end
    return out
end

-- The kinds of line a quest's objectives make on the dungeon quest log: "boss", "kill", "mobs", "object",
-- "unknown", or "talk" for a quest with none.
local function Kinds(d, objectives)
    local kinds, bosses = {}, {}
    for _, b in ipairs(d.bosses or {}) do
        bosses[(b[3] or b[2]):lower()], bosses[b[2]:lower()] = true, true
    end
    for _, o in ipairs(objectives) do
        local from = o.item and ns.DungeonItemFrom and ns.DungeonItemFrom[o.item]
        if o.kind == "monster" then
            kinds[bosses[o.name:lower()] and "boss" or "kill"] = true
        elseif type(from) == "number" then
            kinds.boss = true
        elseif type(from) == "string" then
            kinds[from:find("^click") and "object" or "mobs"] = true
        else
            kinds.unknown = true
        end
    end
    if #objectives == 0 then kinds.talk = true end
    return kinds
end

-- The quests in your log while pretending dungeon `d`: up to six of its real quests for your side (the other
-- side's after, where it has fewer), first one of each kind of line so the card shows each, then the rest in the
-- data's order, those with objectives before those without. A third of them are ready to hand in, each one whose
-- kinds of line the others show too; the rest are part way: the first objective of several done, the others
-- about two fifths through their count.
local function MadeQuests(d)
    local faction = Compat.Faction and Compat.Faction()
    local mine = faction == "Alliance" and 1 or faction == "Horde" and 2 or 0
    local own, rest = {}, {}
    for _, q in ipairs(ns.DungeonQuests and ns.DungeonQuests[d.id] or {}) do
        local made = { id = q[1], name = q[2], pretend = true, ready = false, objectives = Needs(q[1]) }
        made.kinds = Kinds(d, made.objectives)
        if q[5] == 3 or q[5] == mine then own[#own + 1] = made else rest[#rest + 1] = made end
    end
    local picked, shown, chosen = {}, {}, {}
    local function Take(q)
        if chosen[q] or #picked >= 6 then return end
        chosen[q] = true
        picked[#picked + 1] = q
        for kind in pairs(q.kinds) do shown[kind] = true end
    end
    for _, q in ipairs(own) do
        for kind in pairs(q.kinds) do
            if not shown[kind] then Take(q) end
        end
    end
    for _, list in ipairs({ own, rest }) do
        for _, q in ipairs(list) do if not q.kinds.talk then Take(q) end end
        for _, q in ipairs(list) do Take(q) end
    end
    -- In the data's order again.
    local order = {}
    for i, q in ipairs(own) do order[q] = i end
    for i, q in ipairs(rest) do order[q] = #own + i end
    table.sort(picked, function(a, b) return order[a] < order[b] end)
    local readies = math.floor(#picked / 3)
    for _, q in ipairs(picked) do
        local others = {}
        for _, other in ipairs(picked) do
            if other ~= q and not other.ready then
                for kind in pairs(other.kinds) do others[kind] = true end
            end
        end
        local covered = #q.objectives > 0
        for kind in pairs(q.kinds) do
            if not others[kind] then covered = false end
        end
        if readies > 0 and covered then
            q.ready, readies = true, readies - 1
        end
    end
    for _, q in ipairs(picked) do
        for i, o in ipairs(q.objectives) do
            if q.ready or (i == 1 and #q.objectives > 1) then
                o.have, o.done = o.need, true
            else
                o.have = math.floor(o.need * 2 / 5)
            end
        end
        q.kinds = nil
    end
    return picked
end

-- An objective as the game words it: "Red Wool Bandana: 4/10", "Defias Convict slain: 3/8". An item the game
-- hasn't loaded yet is "Quest item" until it has.
local function Words(o)
    local count = ("%d/%d"):format(o.have, o.need)
    if o.kind == "monster" then return ("%s slain: %s"):format(o.name, count) end
    local name = ItemName(o.item)
    return ("%s: %s"):format(name or "Quest item", count), name ~= nil
end

-- The dungeon pretended, or nil.
function Pretend.Dungeon()
    return Pretend.dungeon and Pretend.dungeon.d or nil
end

-- The pretended quests in your log for `d` while it's pretended (copies, so a reader's marks stay its own), each
-- objective worded as the game words it, else nil. An item whose name the game is still loading is drawn again a
-- moment later, once.
function Pretend.DungeonHeld(d)
    local p = Pretend.dungeon
    if not (p and p.d == d) then return nil end
    local out, waiting = {}, false
    for i, q in ipairs(p.quests) do
        local copy = { objectives = {} }
        for k, v in pairs(q) do if k ~= "objectives" then copy[k] = v end end
        for j, o in ipairs(q.objectives) do
            local oc = {}
            for k, v in pairs(o) do oc[k] = v end
            local text, named = Words(o)
            oc.text = text
            if o.kind == "item" and not named then waiting = true end
            copy.objectives[j] = oc
        end
        out[i] = copy
    end
    if waiting and not p.waited and Compat.After then
        p.waited = true
        Compat.After(1, function() if Pretend.dungeon == p then Repaint() end end)
    end
    return out
end

-- A made-up quest by its ID while a dungeon is pretended, else nil.
function Pretend.DungeonQuest(id)
    local p = Pretend.dungeon
    if not p then return nil end
    for _, q in ipairs(p.quests) do
        if q.id == id then return q end
    end
    return nil
end

-- Pretends to be in dungeon `d`, holding its made-up quests; nil lets it go. False for a dungeon with no quests.
function Pretend.SetDungeon(d)
    if d == nil then
        Pretend.dungeon = nil
        Repaint()
        return true
    end
    local quests = MadeQuests(d)
    if #quests == 0 then return false end
    Pretend.dungeon = { d = d, quests = quests }
    Repaint()
    return true
end

-- The next objective still to do is done, in the first quest still to do; a quest with none left (its last just
-- done, or a talk-to quest) is ready to hand in. Returns the quest, and the objective done, or nil for none left.
function Pretend.StepDungeon()
    local p = Pretend.dungeon
    if not p then return nil end
    for _, q in ipairs(p.quests) do
        if not q.ready then
            local did
            for _, o in ipairs(q.objectives) do
                if not o.done then
                    o.have, o.done, did = o.need, true, o
                    break
                end
            end
            local left = false
            for _, o in ipairs(q.objectives) do left = left or not o.done end
            q.ready = not left
            Repaint()
            return q, did
        end
    end
    return nil
end

function Pretend.Set(on)
    Pretend.on = on and true or false
    made, night, madeJournal = nil, {}, nil
    Repaint()
end

-- A side to pretend ("Horde" or "Alliance"), or nil for the game's own.
function Pretend.SetFaction(faction)
    if faction ~= Pretend.faction then kept = {} end
    Pretend.faction = faction
    Repaint()
end

-- A profession to pretend at a skill (1 to 300), its rank's cap the next one above the skill (300 at
-- 300), or nil for the game's own. Returns false for a line the data hasn't or a skill out of reach.
function Pretend.SetSkill(line, skill)
    if line == nil then
        if Pretend.skill then kept = {} end
        Pretend.skill = nil
        Repaint()
        return true
    end
    skill = tonumber(skill)
    local known = line == FISHING or ns.ProfessionData and type(ns.ProfessionData[line]) == "table"
    if not known or not skill or skill < 1 or skill > 300
        or skill ~= math.floor(skill) then
        return false
    end
    local cap = 300
    for _, rank in ipairs(ns.Professions and ns.Professions.RANKS or {}) do
        if rank.cap > skill then cap = rank.cap break end
    end
    local was = Pretend.skill
    if not (was and was.line == line and was.skill == skill) then kept = {} end
    Pretend.skill = { line = line, skill = skill, cap = cap }
    Repaint()
    return true
end

-- Everything pretended let go: pretend off.
function Pretend.Off()
    Pretend.on, Pretend.faction, Pretend.skill, kept = false, nil, nil, {}
    Pretend.dungeon = nil
    made, night, madeJournal = nil, {}, nil
    Repaint()
end

if ns.IsBeta(ns.version) then
    ns.Command("pretend 60", function()
        Pretend.Set(true)
        ns.Print("Pretending to be level 60 until /jsal pretend off or a /reload. Nothing is saved meanwhile.")
    end)
    for word, side in pairs({ horde = "Horde", alliance = "Alliance" }) do
        ns.Command("pretend " .. word, function()
            Pretend.SetFaction(side)
            ns.Print(("Pretending to be %s until /jsal pretend off or a /reload. Pages show what %s %s character sees; what's saved and what your guild hears stay your own side's.")
                :format(side, side == "Alliance" and "an" or "a", side))
        end)
    end
    local function SkillHelp()
        ns.Print("Pretend which profession, at what skill? /jsal pretend skill <profession> <skill>, e.g. /jsal pretend skill cooking 190. Professions: "
            .. table.concat(Names(), ", ") .. " (or its skill line number).")
    end
    -- (Core.lua's /jsal gives a command the words after it; a copy loaded on its own may lack it.)
    local WithWords = ns.CommandWithWords or function() end
    WithWords("pretend skill", function(rest)
        local word, skill = (rest or ""):match("^(.-)%s+(%d+)$")
        local line = word and LineOf(word)
        if not line or not Pretend.SetSkill(line, tonumber(skill)) then return SkillHelp() end
        local s = Pretend.skill
        ns.Print(("Pretending to have %s at %d of %d until /jsal pretend off or a /reload, knowing what its trainers teach up to there. Nothing is saved meanwhile.")
            :format(line == FISHING and "Fishing" or ns.ProfessionData[line].name, s.skill, s.cap))
    end)
    -- /jsal pretend dungeon <name>: in that dungeon with up to six of its quests; /jsal pretend dungeon step: the next
    -- objective done.
    WithWords("pretend dungeon", function(rest)
        rest = rest or ""
        if rest == "step" then
            if not Pretend.dungeon then
                return ns.Print("Pretend a dungeon first: /jsal pretend dungeon <name>, e.g. /jsal pretend dungeon stockade.")
            end
            local q, o = Pretend.StepDungeon()
            if q and q.ready then return ns.Print(("Pretend quest ready to hand in: %s."):format(q.name)) end
            if q then return ns.Print(("Pretend objective done: %s, for %s."):format((Words(o):gsub(":%s*%d+/%d+$", "")), q.name)) end
            return ns.Print("Every pretend quest is done. /jsal pretend off ends it.")
        end
        local d = Pretend.FindDungeon(rest)
        if not d then
            return ns.Print("Pretend which dungeon? /jsal pretend dungeon <name>, e.g. stockade, sm or brd. Dungeons: " .. DungeonNames() .. ".")
        end
        if not Pretend.SetDungeon(d) then return ns.Print(("%s has no quests to pretend. Try another."):format(d.name)) end
        ns.Print(("Pretending to be in %s with %d of its quests until /jsal pretend off or a /reload. /jsal pretend dungeon step does the next objective. Nothing is saved meanwhile.")
            :format(d.name, #Pretend.dungeon.quests))
    end)
    ns.Command("pretend off", function()
        Pretend.Off()
        ns.Print("Pretending no more.")
    end)
end
