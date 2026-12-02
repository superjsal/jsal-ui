-- The dashboard's first page, Home: who you are and how far through the
-- level, what's new in this version in a strip under that, what's ready for
-- you right now (a trainer visit, a talent point, a better piece in your
-- bags, a profession rank to learn), then YOUR PLANS: your build, your gear
-- and the dungeons. Your professions, the Journal, the guild and today's
-- games are a strip at its foot that opens their cards in a side sheet.
-- ns.Today works out what's waiting; the side menu's badges ask it too.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

-- What's new in this version, two or three things, written with each
-- release: a few words on it, what a click on it does, and where that goes
-- (a page's key, or "welcome"). They show once per version, until put away.
local NEWS = {
    { "Recipes follow the 1 Dec hotfixes", "Open Professions", "professions" },
    { "Wear one of the two Don bands", "Open Gear plan", "gear" },
}

local function NewsWanted()
    return #NEWS > 0 and ns.db.newsSeen ~= ns.version
end

local OWN = "Interface\\AddOns\\jsalUI\\Media\\Icons\\"

---------------------------------------------------------------------------
-- What's waiting. Each answer is nil when its part is off or has nothing.
---------------------------------------------------------------------------
local Today = {}
ns.Today = Today

local function Plural(n, word)
    return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- The next trainer visit, counted as the Training Planner counts it: the
-- spells you can learn at your level and haven't skipped, a hunter's pet
-- abilities ready to teach, and the gold the trainer will ask for. A quest or
-- book spell isn't sold by a trainer, so it is neither counted nor priced.
function Today.Training()
    local data = ns.Training and ns.Training.Read()
    if not data then return nil end
    local level = UnitLevel("player") or 1
    local count, cost = 0, 0
    for _, spell in ipairs(data.spells) do
        if not spell.known and not spell.skipped and spell.level <= level
            and spell.via ~= "quest" and spell.via ~= "book" then
            count = count + 1
            if spell.cost then cost = cost + spell.cost end
        end
    end
    local pet = ns.Training.Pet()
    for _, row in ipairs(pet and pet.rows or {}) do
        if row.state == "ready" and not row.skipped then count = count + 1 end
    end
    if count == 0 then return nil end
    return count, cost
end

-- Talent points to spend, and the plan's next talent when it has one.
function Today.Talents()
    local points = Compat.UnspentTalentPoints() or 0
    if points <= 0 then return nil end
    local Tree = ns.TalentTree
    local data = Tree and Tree.Read()
    if not data then return points end
    local order = Tree.Replay(data, Tree.Active().order or {})
    local id, rank = Tree.Next(data, order)
    return points, id and data.nodes[id], rank
end

-- Your build: its name, the points taken of the points planned, and the
-- next talent with the level it comes at.
function Today.Build()
    local Tree = ns.TalentTree
    local data = Tree and Tree.Read()
    if not data then return nil end
    local build = Tree.Active()
    local order = Tree.Replay(data, build.order or {})
    local id, rank, index = Tree.Next(data, order)
    return {
        name = build.name, planned = #order, taken = (index or (#order + 1)) - 1,
        next = id and data.nodes[id], rank = rank, level = index and Tree.Level(index),
    }
end

-- A chess game waiting on you: a challenge to answer, or your move.
function Today.Chess()
    local chess = ns.Chess
    if not (chess and chess.running) then return nil end
    for _, game in ipairs(chess.Games()) do
        if game.status == "asked" then return game.opp .. " wants a game of chess" end
        if chess.MyTurn(game) then return "Your move against " .. game.opp end
    end
end

-- Today's daily games not played yet.
function Today.Games()
    local list = {}
    for _, entry in ipairs({
        { game = ns.DailyWord, label = "Daily Word", icon = "word" },
        { game = ns.IconGuess, label = "Icon Guess", icon = "icons" },
        { game = ns.PalRun, label = "Pal run", icon = "run" },
    }) do
        if entry.game and entry.game.running and not entry.game.DailyDone() then list[#list + 1] = entry end
    end
    return list
end

-- Whether a slot's place counts: the off hand doesn't while a two-hander takes both hands.
local function Counts(slot, twoHand)
    return not (twoHand and slot.key == "off")
end

-- Gear slots with nothing in them, and how many items you've starred.
function Today.Gear()
    local G = ns.Gear
    if not (G and G.running) then return nil end
    local empty = 0
    local twoHand = G.TwoHander and G.TwoHander() ~= nil
    for _, slot in ipairs(G.SLOTS) do
        if Counts(slot, twoHand) then
            for _, id in ipairs(slot.equip) do
                if not GetInventoryItemLink("player", id) then empty = empty + 1 end
            end
        end
    end
    -- Only the stars the Gear plan can show in a slot: one on an item its data doesn't have isn't counted.
    if G.StarsShown then return empty, G.StarsShown() end
    local starred = 0
    for _ in pairs(G.Starred()) do starred = starred + 1 end
    return empty, starred
end

-- The dungeons right for your level (from the level each is tuned to, up to
-- five above), the one nearest your level first; the next one coming; and every
-- one still ahead of you, the nearest first (the next one coming is its first).
-- Of two at one level, your side's comes first (the guide's own order,
-- Dungeons.InOrder).
function Today.Dungeons()
    if not (ns.Dungeons and ns.Dungeons.running) then return nil end
    local level = UnitLevel("player") or 1
    local faction = Compat.Faction()
    local fits, coming, ahead, place = {}, nil, {}, {}
    local list = ns.Dungeons.InOrder and ns.Dungeons.InOrder(faction) or ns.DungeonData or {}
    for i, d in ipairs(list) do
        place[d] = i
        if not d.raid and (not d.faction or d.faction == faction) then
            if level >= d.level and level <= d.level + 5 then
                fits[#fits + 1] = d
            elseif d.level > level then
                ahead[#ahead + 1] = d
                if not coming or d.level < coming.level then coming = d end
            end
        end
    end
    table.sort(fits, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return place[a] < place[b]
    end)
    table.sort(ahead, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return place[a] < place[b]
    end)
    return fits, coming, ahead
end

-- The plans Home waits for, { slot, only } each (`only`: one place of a ring or trinket pair): made
-- after Home has painted, one at a time and within the Gear plan's own budget a frame (Gear.PLAN_MS),
-- then Home is painted again. So no plan is made inside Home's paint. False where that can't be done
-- (no timer), and the caller makes them then.
local planning
local function PlanLater(wanted)
    local G = ns.Gear
    if not (Compat.After and G.PLAN_MS) then return false end
    if planning then
        for _, w in ipairs(wanted) do planning[#planning + 1] = w end
        return true
    end
    planning = {}
    for i, w in ipairs(wanted) do planning[i] = w end
    local erred = false
    local function Step()
        -- Not in a fight: it waits it out, as the Gear plan's own filling does.
        if Compat.InCombat() then return Compat.After(1, Step) end
        local w = planning[1]
        if w then
            -- A plan that errors is reported and dropped, so the rest still come and the queue never sticks.
            local ok, _, more = xpcall(function() return G.SlotPlan(w.slot, true, w.only, G.PLAN_MS) end, ns.Report)
            erred = erred or not ok
            if not ok or not more then table.remove(planning, 1) end
        end
        if planning[1] then return Compat.After(0, Step) end
        planning = nil
        -- After an error, Home isn't painted again from here, so a plan that always errors isn't asked for
        -- again every frame; the next paint of Home asks once more.
        if not erred and Window.IsOpen("home") then Window.Refresh() end
    end
    Compat.After(0, Step)
    return true
end

-- A piece in your bags the Gear plan calls better than what you wear, that you can put on now: the
-- plan's own row for it, the one its slot list marks "wear it now", scored on WoWSims' weights as
-- every gain the plan shows. The one that adds most, with its name, quality, slot, the place it goes
-- (for a ring or trinket, the weaker one's, which the plan weighs it against) and its gain. Nil with
-- the Gear plan off or nothing better carried. Only the slots a carried piece goes in are looked at,
-- and only their plans as the Gear plan keeps them: one not kept yet is made after the paint. A slot in
-- `skip` (its key: true) is left out: at 60, one your set has a piece for (Today.SetUpgrade).
function Today.Upgrade(skip)
    local G = ns.Gear
    if not (G and G.running and G.BagsWearable and G.SlotPlan and G.Info and G.SlotOf and G.INVTYPE) then return nil end
    local level = UnitLevel("player") or 1
    local best, seen, later = nil, {}, {}
    local function Weigh(id, info, slot, plan)
        local place = plan and plan.worn and plan.worn.equip or slot.equip[1]
        -- A ring or trinket that can be worn only once isn't offered beside the same one (or one that
        -- shares its limit) worn in the pair's other place: the game would refuse it.
        if G.Clash and #slot.equip > 1 then
            for _, equip in ipairs(slot.equip) do
                local link = equip ~= place and GetInventoryItemLink("player", equip)
                local other = link and tonumber(link:match("item:(%d+)"))
                if other and G.Clash(id, other) then return end
            end
        end
        for _, o in ipairs(plan and plan.options or {}) do
            if o.id == id and o.held and o.better and not o.soon and (o.share or 0) > (best and best.share or -1) then
                best = { id = id, name = info.name, quality = info.quality, slot = slot, place = place, share = o.share or 0 }
            end
        end
    end
    for word in G.BagsWearable():gmatch("%d+") do
        local id = tonumber(word)
        local info = not seen[id] and G.Info(id) or nil
        seen[id] = true
        -- A one-hander once you dual wield is weighed in both hands (Gear.SlotsOf).
        local kind = info and G.INVTYPE[info.equipLoc or ""] or 0
        local slots = not info and {} or G.SlotsOf and G.SlotsOf(kind) or { G.SlotOf(kind) }
        for _, slot in ipairs(slots) do
            -- The game won't put on a piece above your level, whatever level a beta pretends.
            if (info.req or 0) <= level and not (skip and skip[slot.key]) then
                local plan, due
                if G.KeptPlan then plan, due = G.KeptPlan(slot) end
                if due and G.Refill then G.Refill() end
                if plan or not G.KeptPlan then
                    Weigh(id, info, slot, plan or G.SlotPlan(slot, true))
                else
                    later[#later + 1] = { id = id, info = info, slot = slot }
                end
            end
        end
    end
    if #later > 0 then
        local wanted, asked = {}, {}
        for _, l in ipairs(later) do
            if not asked[l.slot] then wanted[#wanted + 1], asked[l.slot] = { slot = l.slot }, true end
        end
        if not PlanLater(wanted) then
            for _, l in ipairs(later) do Weigh(l.id, l.info, l.slot, G.SlotPlan(l.slot, true)) end
        end
    end
    return best
end
-- Where to go for your upgrades: the Gear plan's own Run next (Gear.NearRuns over the plans it keeps
-- for each place, Gear.PlaceRows), the dungeon with the most upgrades for you first. Nil with the
-- Gear plan off; nil and true while plans it hasn't kept yet are made after the paint; true beside an
-- empty Run next while items are still on their way.
function Today.Runs()
    local G = ns.Gear
    if not (G and G.running and G.NearRuns and G.PlaceRows and G.KeptPlan and G.Pending and ns.GearGoal) then return nil end
    local rows, plans, later, stale = G.PlaceRows(), {}, {}, false
    for _, row in ipairs(rows) do
        local plan, due = G.KeptPlan(row.slot, row.equip)
        if not plan then later[#later + 1] = { slot = row.slot, only = row.equip } end
        stale = stale or due
        plans[row.key] = plan or G.Pending(row.slot, row.equip)
    end
    -- One due to be made again (the items it waited for have come) is shown as kept meanwhile, and the
    -- Gear plan's own remaking is started: Home never started it, and "Checking..." could stay.
    if stale and G.Refill then G.Refill() end
    if #later > 0 then
        if PlanLater(later) then
            -- Still to come, unless the timer ran at once and they're made already.
            for _, row in ipairs(rows) do
                local plan = G.KeptPlan(row.slot, row.equip)
                if not plan then return nil, true end
                plans[row.key] = plan
            end
        else
            for _, row in ipairs(rows) do plans[row.key] = G.SlotPlan(row.slot, true, row.equip) end
        end
    end
    -- With none yet while the game is still sending items, it's still checking, not empty.
    local result, waiting = G.NearRuns(rows, plans), false
    for _, plan in pairs(plans) do waiting = waiting or (plan.waiting or 0) > 0 end
    return result, waiting and #(result.runs or {}) == 0
end

-- The guild's orders waiting on you, as the guild card's "N for you" counts them (Today.Orders): ones you
-- accepted and are making for someone, and yours that were sent to you, to mark received. Nil with none,
-- or Guild Crafts off.
function Today.ForYou()
    local O = ns.Orders
    if not (O and O.running) then return nil end
    local todo, sent = O.ForMe().todo, O.Mine().sent
    if #todo + #sent == 0 then return nil end
    return todo, sent
end

-- Your professions whose next rank you can learn now: at the skill it's learned at and the level it
-- asks, as Home's profession card tags it "train" and the Professions page's next rank reads "ready
-- to train". Each with what to do ("Train Journeyman Leatherworking"), who teaches it, and where, from
-- the page's own words for the rank (Road.RankWords): a trainer, or a book's seller or a quest's giver.
function Today.Ranks()
    local P, Road = ns.Professions, ns.Road
    if not (P and P.Rank and P.At and P.RANKS) then return {} end
    local level = UnitLevel("player") or 1
    local out = {}
    for _, p in ipairs(P.Cards and P.Cards() or P.Mine()) do
        local rank = P.Rank(p.cap)
        local at = rank and rank.next and P.At(p.line, rank)
        if at and level >= (rank.level or 0) and p.skill >= at then
            local index = 1
            for i, r in ipairs(P.RANKS) do if r == rank then index = i end end
            local doing, trainer, words = "train " .. rank.next, nil, nil
            if Road and Road.RankWords then doing, trainer, words = Road.RankWords(p.line, rank, index, at) end
            doing = (doing:gsub(rank.next, rank.next .. " " .. p.name, 1))
            -- The line under it names who teaches it and where; a book's or a quest's whole words ("The
            -- Expert Cookbook, sold by Shandrina") are its tooltip.
            local place = trainer and ns.Trainers and ns.Trainers.Zone and ns.Trainers.Zone(trainer)
            local who = trainer and trainer.name or words or ""
            out[#out + 1] = { title = doing:sub(1, 1):upper() .. doing:sub(2), trainer = trainer, name = p.name,
                              sub = who .. (place and (", " .. place) or ""), short = place and who or nil,
                              tip = words ~= who and words or nil }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- What the next level brings. A part of its own, so it has a switch.
---------------------------------------------------------------------------
local NextLevel = ns.NewModule("nextlevel", {
    title = "What your next level brings",
    note = "Shows what your next level brings under your XP on Home, and if you can afford it.",
})
ns.NextLevel = NextLevel

-- Nothing to set up: the page asks Today.NextLevel() each time it opens.
function NextLevel:OnEnable() end

local LAST_LEVEL = 60

-- The levels a dungeon is right for, as the Dungeon guide says them: from the level it's tuned to, up to five
-- above, never past the last level ("21 to 26", "58 to 60", a level 60 one "60"). Its top comes second.
function Today.DungeonLevels(d)
    local top = math.min(d.level + 5, LAST_LEVEL)
    return top > d.level and ("%d to %d"):format(d.level, top) or tostring(d.level), top
end

-- Whether you're at the last level, or pretending to be: there Home's cards switch.
local function AtCap()
    return (ns.Pretend and ns.Pretend.Level() or UnitLevel("player") or 0) >= LAST_LEVEL
end

-- Where your pre-raid set stands (GearGoal.Summary, or its made-up one while pretending to be 60): the
-- pieces you don't wear yet (`rows`), the places with a piece (`places`), and the runs for them. Nil with
-- the gear goal off or no set for your tree.
function Today.Goal()
    local ok, s = pcall(function()
        if ns.Pretend then return ns.Pretend.GoalSummary() end
        local Goal = ns.GearGoal
        return Goal and Goal.running and Goal.Summary and Goal.Summary() or nil
    end)
    if not ok then ns.Report(s) end
    return ok and s or nil
end

-- At 60's own row for a piece of your set at its place, as the Gear plan last worked it out (Goal.KeptRead:
-- its `share`, and WoWSims' own piece as `base`). Nil where At 60 hasn't worked it out: nothing is worked
-- out for Home.
-- And the set it's a row of (Goal.Read's `set`), second.
function Today.KeptRow(equip, id)
    local Goal = ns.GearGoal
    if not (Goal and Goal.running and Goal.KeptRead) then return nil end
    local ok, read = pcall(Goal.KeptRead)
    if not ok then ns.Report(read) end
    local stage = ok and read and read[Goal.BEFORE]
    for _, row in ipairs(stage and stage.rows or {}) do
        if row.equip == equip and row.goal and row.goal.id == id then return row, read.set end
    end
    return nil
end

-- At the last level, the Equip card follows your set: a piece of it in your bags that you don't wear yet,
-- the one that adds most by At 60's share (Today.KeptRow), in its own place. Also the slots your set has
-- a piece for, which the Gear plan's upgrades near your level then leave alone (Today.Upgrade's `skip`);
-- a slot your set leaves empty is offered as below 60. Nil and nil with the Gear plan off or no set.
function Today.SetUpgrade()
    local G, s = ns.Gear, Today.Goal()
    if not (G and G.running and G.Info and G.SLOTS and G.BagsWearable and s) then return nil, nil end
    local skip, places = {}, s.places or {}
    for _, slot in ipairs(G.SLOTS) do
        for _, equip in ipairs(slot.equip) do
            if places[equip] then skip[slot.key] = true end
        end
    end
    -- What's in your bags, as the Gear plan reads them.
    local carried = {}
    for word in G.BagsWearable():gmatch("%d+") do carried[tonumber(word)] = true end
    local level, best = UnitLevel("player") or 1, nil
    for _, row in ipairs(s.rows or {}) do
        local id = row.goal and row.goal.id
        local info = id and carried[id] and G.Info(id) or nil
        -- The game won't put on a piece above your level, whatever level a beta pretends.
        if info and (info.req or 0) <= level then
            local kept = Today.KeptRow(row.equip, id)
            local share = kept and kept.share or nil
            if not best or (share or 0) > (best.share or 0) then
                best = { id = id, name = info.name, quality = info.quality, slot = row.slot, place = row.equip, share = share, set = true }
            end
        end
    end
    return best, skip
end

-- A long cooldown's profession by its skill line, where the game doesn't name it.
local COOLDOWN_SKILL = { [171] = "Alchemy", [202] = "Engineering", [165] = "Leatherworking", [197] = "Tailoring" }

-- This character's long profession cooldowns that are ready to use again (Lockouts, over CooldownData), in
-- CooldownData's order: each with its name, its profession's name, and how often it comes round in days.
-- Another character's can't be used from this one, so it isn't here. Empty with the Journal off.
function Today.Cooldowns()
    local J = ns.Journal
    if not (J and J.running and J.Characters and ns.CooldownData and Compat.ServerTime) then return {} end
    local P = ns.Pretend
    local all = P and P.on and P.Characters() or J.Characters()
    local mine = all and all[Compat.MyName() or ""]
    local saved = mine and type(mine.cooldowns) == "table" and mine.cooldowns or {}
    local now, out = Compat.ServerTime(), {}
    for _, cd in ipairs(ns.CooldownData) do
        local ends = tonumber(saved[cd.name])
        if ends and ends <= now then
            local name = Compat.ProfessionName and Compat.ProfessionName(cd.skill)
            out[#out + 1] = { name = cd.name, profession = name or COOLDOWN_SKILL[cd.skill] or "Profession",
                              days = math.max(1, math.floor((cd.seconds or 0) / 86400 + 0.5)) }
        end
    end
    return out
end

-- Spells at an odd level are trained on the next even one, as the Training
-- Planner counts its stops.
local function Stop(level)
    if level <= 1 then return 1 end
    return level + level % 2
end

-- What the next level brings: the talent your plan takes with its point, the
-- trainer visit (or the next one after it, when that level has nothing to
-- buy), a dungeon that becomes right for you, a profession rank you can
-- train, and the gold you have. Nil at the last level, with the part off, or
-- when there's nothing to say.
function Today.NextLevel()
    if not NextLevel.running then return nil end
    local level = UnitLevel("player") or 1
    if level >= LAST_LEVEL then return nil end
    local info = { level = level + 1, money = GetMoney() }

    -- The plan's talent for that level's point: the one after the points
    -- you already have to spend.
    local Tree = ns.TalentTree
    local data = Tree and Tree.Read()
    if data and info.level >= Tree.FIRST_LEVEL then
        local waiting, seen = Compat.UnspentTalentPoints() or 0, {}
        for _, id in ipairs(Tree.Replay(data, Tree.Active().order or {})) do
            seen[id] = (seen[id] or 0) + 1
            local node = data.nodes[id]
            if node and node.learned < seen[id] then
                if waiting == 0 then
                    info.talent, info.rank = node, seen[id]
                    break
                end
                waiting = waiting - 1
            end
        end
    end

    -- Trainer visits ahead of you, by the level you'd make each. A spell no
    -- trainer has shown yet has no price, so the total is "from" that much.
    local training = ns.Training and ns.Training.Read()
    if training then
        local visits = {}
        for _, spell in ipairs(training.spells) do
            if not spell.known and not spell.skipped and spell.level > level
                and spell.via ~= "quest" and spell.via ~= "book" then
                local stop = Stop(spell.level)
                local visit = visits[stop] or { level = stop, count = 0, cost = 0, unpriced = 0 }
                visits[stop] = visit
                visit.count = visit.count + 1
                if spell.cost then visit.cost = visit.cost + spell.cost else visit.unpriced = visit.unpriced + 1 end
            end
        end
        info.visit = visits[info.level]
        if not info.visit then
            for stop, visit in pairs(visits) do
                if not info.later or stop < info.later.level then info.later = visit end
            end
        end
    end

    local _, coming = Today.Dungeons()
    if coming and coming.level == info.level then info.dungeon = coming.name end

    local P = ns.Professions
    for _, mine in ipairs(P and P.Mine() or {}) do
        local rank = P.Rank(mine.cap)
        if rank.next and rank.level == info.level and mine.skill >= P.At(mine.line, rank) then
            info.profession = ("%s %s"):format(rank.next, mine.name)
            break
        end
    end

    if not (info.talent or info.visit or info.later or info.dungeon or info.profession) then return nil end
    return info
end

local function VisitText(visit)
    local text = Plural(visit.count, "spell")
    if visit.cost > 0 then
        text = text .. (visit.unpriced > 0 and " from " or " for ") .. Compat.Money(visit.cost)
    end
    return text
end

-- The game's tick and cross, for whether you have the gold.
local CHECK_YES, CHECK_NO = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady"

-- What the next level brings, a row for each thing: its picture, what it
-- is, and a word more at the right (what the visit costs and whether you
-- have it, say). It was three right-aligned lines of text.
function Today.NextLevelRows(info)
    local rows = {}
    if info.talent then
        rows[#rows + 1] = { icon = info.talent.icon, detail = "next talent",
            label = info.rank > 1 and ("%s, rank %d"):format(info.talent.name, info.rank) or info.talent.name }
    end
    if info.visit then
        local detail = VisitText(info.visit)
        if info.visit.cost > 0 then
            local short = info.visit.cost - info.money
            -- A green tick says you have it; short, a red cross and how much.
            detail = detail .. " · " .. (short > 0 and (Style.Tint("red") .. "|T" .. CHECK_NO .. ":12|t " .. Compat.Money(short) .. " short|r")
                or (Style.Tint("green") .. "|T" .. CHECK_YES .. ":12|t|r"))
        end
        rows[#rows + 1] = { icon = OWN .. "training", label = ("Trainer visit at %d"):format(info.level), detail = detail }
    elseif info.later then
        rows[#rows + 1] = { icon = OWN .. "training", label = ("Trainer visit at %d"):format(info.later.level), detail = VisitText(info.later) }
    end
    if info.dungeon then
        rows[#rows + 1] = { icon = OWN .. "dungeons", label = info.dungeon, detail = "a new dungeon for your level" }
    end
    if info.profession then
        rows[#rows + 1] = { icon = OWN .. "professions", label = info.profession, detail = "learn it at your trainer" }
    end
    return rows
end

-- A number with its thousands apart: 47,000.
local function Thousands(n)
    local text = tostring(math.floor(n or 0)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (text:gsub("^,", ""))
end

-- Today's date, as "Friday 13 November".
local function DateText()
    if not date then return "" end
    return ("%s %d %s"):format(date("%A"), tonumber(date("%d")) or 0, date("%B"))
end

-- Your companion, when it wants something from you: what to say, and its
-- picture. Nil when it's fine, asleep, or the part is off.
function Today.Pet()
    return ns.Pet and ns.Pet.Wants() or nil
end

-- The number beside a menu entry: things to do there now.
function Today.Badge(key)
    local n
    if key == "pet" then
        n = Today.Pet() and 1 or nil
    elseif key == "training" then
        n = Today.Training()
    elseif key == "build" then
        n = Today.Talents()
    elseif key == "games" then
        n = #Today.Games()
    elseif key == "chess" then
        n = Today.Chess() and 1 or nil
    elseif key == "guildcrafts" then
        -- Orders you accepted, and ones you could accept that you haven't looked at yet.
        n = ns.Orders and ns.Orders.Badge(true) or nil
    end
    return n and n > 0 and n or nil
end

---------------------------------------------------------------------------
-- What the cards show. Each answer is nil when its part is off.
---------------------------------------------------------------------------
-- The plan's next talents, `most` of them at most: each with the rank it
-- becomes and the level its point comes at.
function Today.Queue(most)
    local Tree = ns.TalentTree
    local data = Tree and Tree.Read()
    if not data then return {} end
    local order = Tree.Replay(data, Tree.Active().order or {})
    local _, _, index = Tree.Next(data, order)
    local out, seen = {}, {}
    if not index then return out end
    for i, id in ipairs(order) do
        seen[id] = (seen[id] or 0) + 1
        local node = data.nodes[id]
        if i >= index and #out < most and node then
            out[#out + 1] = { node = node, rank = seen[id], level = Tree.Level(i) }
        end
    end
    return out
end

-- What you wear, slot by slot in the Gear plan's order: its picture and
-- quality, or that it's empty (with the game's own picture of the empty place),
-- and whether something you've starred goes there. No off hand under a two-hander.
function Today.Slots()
    local G = ns.Gear
    if not (G and G.running) then return nil end
    local twoHand = G.TwoHander and G.TwoHander() ~= nil
    local wanted = {}
    -- A star is kept by the item's ID; the slot type it goes in comes from the Gear plan.
    for id in pairs(G.Starred()) do
        local kind = G.StarSlotType and G.StarSlotType(id)
        if kind then wanted[kind] = true end
    end
    local out = {}
    for _, slot in ipairs(G.SLOTS) do
        local starred = false
        for _, kind in ipairs(slot.types or {}) do starred = starred or wanted[kind] == true end
        for _, id in ipairs(Counts(slot, twoHand) and slot.equip or {}) do
            local worn = GetInventoryItemLink("player", id) ~= nil
            out[#out + 1] = {
                empty = not worn, starred = starred,
                texture = worn and GetInventoryItemTexture and GetInventoryItemTexture("player", id) or nil,
                quality = worn and GetInventoryItemQuality and GetInventoryItemQuality("player", id) or nil,
                picture = not worn and G.EmptyPicture and G.EmptyPicture(slot, id) or nil,
            }
        end
    end
    return out
end

-- Guildmates online now, yourself aside, each with their class. Nil outside
-- a guild.
function Today.Guildmates()
    if not (IsInGuild and IsInGuild()) then return nil end
    local me, out = Compat.MyName(), {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        local name = full and Ambiguate(full, "none")
        if name and online and name ~= me then out[#out + 1] = { name = name, class = class } end
    end
    return out
end

-- The guild's orders that touch you, counted by where they stand: waiting on
-- you, asked (waiting for a crafter), being made. Nil with none, or the part off.
function Today.Orders()
    local O = ns.Orders
    if not (O and O.running) then return nil end
    local mine, forMe = O.Mine(), O.ForMe()
    local out = { you = #forMe.todo + #mine.sent, waiting = #mine.waiting + O.Acceptable(forMe.waiting), making = #mine.making }
    if out.you + out.waiting + out.making == 0 then return nil end
    return out
end

-- Today's daily games that are switched on, each with where it stands in a
-- word or two and the colour for it: gold to play, green done, red missed.
function Today.GameTiles()
    local out = {}
    local word = ns.DailyWord
    if word and word.running then
        local day, score
        if word.Result then day, score = word.Result() end
        out[#out + 1] = { icon = "word", label = "Daily Word", game = word,
            state = not day and "Play" or (score == "X" and "missed" or ("solved in " .. tostring(score))),
            tone = not day and "gold" or (score == "X" and "red" or "green") }
    end
    local icons = ns.IconGuess
    if icons and icons.running then
        local day, score
        if icons.Result then day, score = icons.Result() end
        out[#out + 1] = { icon = "icons", label = "Icon Guess", game = icons,
            state = day and (tostring(score) .. " right") or "Play", tone = day and "green" or "gold" }
    end
    local run = ns.PalRun
    if run and run.running then
        local day, best
        if run.Result then day, best = run.Result() end
        local clock = day and ns.PalRunRules and ns.PalRunRules.Clock and ns.PalRunRules.Clock(best)
        local used = not day and run.DailyDone()
        out[#out + 1] = { icon = "run", label = "Pal run", game = run,
            state = clock or (day and "done") or (used and "no time") or "Play",
            tone = day and "green" or (used and "muted" or "gold") }
    end
    return out
end

-- The time each of your last `most` levels took, oldest first, as the Journal
-- kept it, and whether you died on it. Nil with the Journal off.
function Today.Levels(most)
    local J = ns.Journal
    if not (J and J.running and J.Book) then return nil end
    local levels = J.Book().levels
    if type(levels) ~= "table" then return nil end
    local level, out = UnitLevel("player") or 1, {}
    for l = math.max(1, level - most + 1), level do
        local row = levels[l]
        out[#out + 1] = { level = l, seconds = row and row.seconds or 0, deaths = row and row.deaths or 0 }
    end
    return out
end

-- Your pace, in XP a second, as the Journal's Summary works it out: over the
-- level you're on and the two before it, once that's ten minutes of play.
function Today.Pace()
    local J = ns.Journal
    if not (J and J.running and J.Book) then return nil end
    local levels, level = J.Book().levels, UnitLevel("player") or 1
    if type(levels) ~= "table" then return nil end
    local xp, seconds = 0, 0
    for l = level, level - 2, -1 do
        local row = levels[l]
        if row then xp, seconds = xp + (row.xp or 0), seconds + (row.seconds or 0) end
    end
    return seconds >= 600 and xp > 0 and xp / seconds or nil
end

-- The Ready now cards, most pressing first. Each: its icon, a title, a line
-- under it (with the talent it's about, when it is), an amount, and what a
-- click does in a word or two. The daily games have a card of their own.
local function Ready()
    local rows = {}
    local function Add(row) rows[#rows + 1] = row end
    local function Try(fn) xpcall(fn, ns.Report) end
    -- At the last level: a long profession cooldown that's ready comes first, a guild order before the piece
    -- to put on, and none of them is the page's one main action, so no card has the gold button.
    local cap = AtCap()

    if cap then
        Try(function()
            for _, cd in ipairs(Today.Cooldowns()) do
                Add({
                    icon = "professions", title = cd.name .. " ready",
                    sub = cd.profession .. " \194\183 " .. (cd.days == 1 and "every day" or ("every %d days"):format(cd.days)),
                    short = cd.profession, button = "Open Endgame", click = function() Window.Open("endgame") end,
                })
            end
        end)
    end

    Try(function()
        local points, node, rank = Today.Talents()
        if not points then return end
        Add({
            icon = "build", title = Plural(points, "talent point"),
            sub = node and node.name or "Your build has no next talent yet", node = node, rank = rank,
            tip = node and ("Next in your build: %s, rank %d of %d"):format(node.name, rank, node.max) or nil,
            button = "Open Build", click = function() Window.Open("build") end,
        })
    end)

    -- A better piece in your bags: a click puts it on, in the place the Gear plan weighed it against.
    -- In a fight, where the game won't, it opens the Gear plan. At 60, a piece of your set first.
    local function Equip()
        local up, skip
        if cap then up, skip = Today.SetUpgrade() end
        up = up or Today.Upgrade(skip)
        if not up then return end
        local share = ns.Gear.ShareText and ns.Gear.ShareText(up.share)
        Add({
            icon = "gear", title = ("Equip |cff%s%s|r"):format(Style.Quality(up.quality or 1), up.name or ""),
            sub = up.slot.label .. (share and (" \194\183 " .. share .. " for you") or (up.set and " \194\183 piece of your set" or "")),
            tip = up.set and "In your bags, and a piece of your set for 60" or "In your bags, and better than what you wear by your Gear plan",
            button = "Put it on",
            click = function()
                if Compat.InCombat() or not (Compat.EquipItem and Compat.EquipItem(up.id, up.place)) then Window.Open("gear") end
            end,
        })
    end
    if not cap then Try(Equip) end

    Try(function()
        local count, cost = Today.Training()
        if not count then return end
        local _, _, classID = UnitClass("player")
        local nearest = classID and ns.Trainers and ns.Trainers.Nearest("class" .. classID)
        local place = nearest and ns.Trainers.Zone(nearest)
        Add({
            icon = "training", title = "Trainer visit",
            sub = Plural(count, "spell") .. " · " .. (nearest and (nearest.name .. (place and (", " .. place) or "")) or "no trainer found nearby"),
            -- Where the place doesn't fit beside the trainer, it's left out whole rather than cut short.
            short = nearest and place and (Plural(count, "spell") .. " · " .. nearest.name) or nil,
            value = cost > 0 and Compat.Money(cost) or nil,
            button = nearest and "Show on map" or "Open Training", primary = true,
            click = function()
                if nearest then ns.Trainers.Pin(nearest) else Window.Open("training") end
            end,
        })
    end)

    -- A profession's next rank to learn: a click puts whoever teaches it on the map.
    Try(function()
        for _, r in ipairs(Today.Ranks()) do
            Add({
                icon = "professions", title = r.title, sub = r.sub, short = r.short, tip = r.tip,
                button = r.trainer and "Show on map" or "Open Professions",
                click = function()
                    if r.trainer and ns.Trainers then ns.Trainers.Pin(r.trainer) else Window.Open("professions") end
                end,
            })
        end
    end)

    -- A guild order waiting on you: one to make, or one sent to you to mark received; several, counted.
    Try(function()
        local todo, sent = Today.ForYou()
        if not todo then return end
        local n = #todo + #sent
        local one = n == 1 and (todo[1] or sent[1]) or nil
        local name = one and ns.Orders.Name and ns.Orders.Name(one) or nil
        local title, sub
        if one and todo[1] then
            title = "Make " .. (name or "a guild order") .. ((one.n or 1) > 1 and (" x" .. one.n) or "")
            sub = ("for %s \194\183 you accepted it"):format(one.by or "a guildmate")
        elseif one then
            title = "Mark " .. (name or "your order") .. " received"
            sub = ("sent by %s"):format(one.c or "a guildmate")
        else
            title = Plural(n, "guild order") .. " for you"
            local parts = {}
            if #todo > 0 then parts[#parts + 1] = #todo .. " to make" end
            if #sent > 0 then parts[#parts + 1] = #sent .. " to mark received" end
            sub = table.concat(parts, " \194\183 ")
        end
        Add({ icon = "crafts", title = title, sub = sub, button = "Open Guild Crafts",
            click = function() Window.Open("guildcrafts") end })
    end)
    if cap then Try(Equip) end

    Try(function()
        local waiting = Today.Chess()
        if not waiting then return end
        Add({ icon = "chess", title = waiting, sub = "Guild chess",
            button = "Open chess", click = function() Window.Open("chess") end })
    end)

    Try(function()
        local state = ns.Installer.State()
        if state ~= "ready" and state ~= "update" then return end
        Add({
            icon = "install",
            title = state == "update" and "A newer look is ready" or "The look is ready to install",
            sub = "One click and a reload",
            button = "Open Install", click = function() Window.Open("install") end,
        })
    end)
    if cap then
        for _, row in ipairs(rows) do row.primary = nil end
    end
    return rows
end

---------------------------------------------------------------------------
-- The page's building blocks.
---------------------------------------------------------------------------
local GAP, PAD = 16, 16
local HERO_H, READY_H, IDLE_H, LOW_H = 148, 100, 44, 140
-- A section's cards start this far under the top of its heading: the heading's line and 10 under it.
local HEAD_H = 24
-- A line of a card's title (15) and of its smaller words (12 and 13), for a name that takes two.
local TITLE_LINE, NAME_LINE = 20, 17
-- The strip at Home's foot; the side sheet it opens, its width and the room between its cards; and
-- each card's height there.
local STRIP_H, SHEET_W, SHEET_GAP = 60, 420, 12
local SHEET_H = { gear = 158, dungeons = 250, professions = 170, journal = 150, guild = 182, games = 188 }
-- Every profession a character has: two primaries, then Cooking, First Aid and Fishing. The professions card is
-- a line apart for each (PROF_LINE), and taller than its height above by a line for each past three.
local PROF_MOST, PROF_LINE = 5, 42
local WHO_W, PAL_W = 252, 242
local REST_MIN = 2   -- the least width, in pixels, a rested bar has to be to get its key
local NAME_LEAST = 15   -- the smallest a long name in the top card steps down to before it's cut
-- A profession's skill on Home, widest first: the plain words, then the tinted ones shown.
local SKILL_FORMS = { { "%d / %d", "%d |cff9a9688/ %d|r" }, { "%d/%d", "%d|cff9a9688/%d|r" }, { "%d", "%d" } }
local MEDIA = "Interface\\AddOns\\jsalUI\\Media\\"
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Caps(parent, text, colorKey)
    local t = Style.Text(parent, 11, colorKey or "gold", nil, true)
    t:SetText(text)
    return t
end

-- How many lines words take in `room`, then given the room to wrap in: measured whole first (a text
-- with a width set measures no wider than it), and where that's wider, a word at a time, laid out as
-- the game wraps them, at the spaces. A name too long for its line wraps, never cut.
local function Lines(text, room, guess)
    room = math.max(1, room)
    text:SetWidth(0)
    local need = Style.Wide(text, guess)
    if need <= room then
        text:SetWidth(room)
        return 1
    end
    local whole = text:GetText() or ""
    local widths, sum = {}, 0
    for word in whole:gmatch("%S+") do
        text:SetText(word)
        widths[#widths + 1] = Style.Wide(text, #word * 7)
        sum = sum + widths[#widths]
    end
    text:SetText(whole)
    text:SetWidth(room)
    local space = #widths > 1 and math.max(0, (need - sum) / (#widths - 1)) or 0
    local lines, at = 1, 0
    for _, w in ipairs(widths) do
        if at > 0 and at + space + w > room then
            lines, at = lines + 1, w
        else
            at = at + (at > 0 and space or 0) + w
        end
    end
    return lines
end

-- A thin bar: how far along something is.
local function Meter(parent)
    local track = CreateFrame("Frame", nil, parent)
    track:SetHeight(6)
    Style.Fill(track, "window")
    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT")
    fill:SetPoint("BOTTOMLEFT")
    fill:SetColorTexture(Style.Color("gold"))
    function track:Set(part, width)
        fill:SetWidth(math.max(1, width * math.max(0, math.min(1, part))))
    end
    return track
end

-- One of the game's own icons in a thin line, its baked-in border trimmed. The line is a square
-- behind the icon (Style.Lined), one picture where it was four: the icon covers the rest, and
-- with `fillKey` (a gear slot, which can be empty) the inside is filled for when it doesn't.
local function GameIcon(parent, size, fillKey)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.edges = Style.Lined(f, "lineStrong", fillKey)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    function f:Set(texture) self.icon:SetTexture(texture or UNKNOWN) end
    return f
end

-- The small square before a count, in the shape its state has everywhere:
-- full for what waits on you, an outline for what waits on someone else, half
-- for what's under way.
local function Sign(parent, colorKey, shape)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(8, 8)
    if shape ~= "full" then Style.Border(f, colorKey) end
    if shape ~= "outline" then
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(Style.Color(colorKey))
        t:SetPoint("TOPLEFT")
        t:SetPoint("BOTTOMLEFT")
        t:SetWidth(shape == "half" and 4 or 8)
    end
    return f
end

-- Six hex digits as the three parts of a colour.
local function Parts(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- The code that starts words in a class's colour.
local function ClassTint(classFile)
    local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
    if not c then return Style.Tint("text") end
    local function Part(v) return math.floor((v or 1) * 255 + 0.5) end
    return ("|cff%02x%02x%02x"):format(Part(c.r), Part(c.g), Part(c.b))
end

-- Seconds as "46m" or "1h 52m".
local function Took(seconds)
    local minutes = math.floor((seconds or 0) / 60 + 0.5)
    if minutes < 60 then return minutes .. "m" end
    return ("%dh %dm"):format(math.floor(minutes / 60), minutes % 60)
end

-- A card that opens a page: the page's tile and name at its top, a word at
-- the right of them, and a line for when it has nothing to show.
local function PageCard(parent, key, label, icon, width, height)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(width, height)
    c.edges = { Style.Box(c, 6, "well", "cardLine").line }
    local tile = c:CreateTexture(nil, "ARTWORK")
    tile:SetTexture(OWN .. icon)
    tile:SetSize(22, 22)
    tile:SetPoint("TOPLEFT", PAD, -14)
    c.label = Caps(c, label, "muted")
    c.label:SetPoint("LEFT", tile, "RIGHT", 8, 0)
    c.note = Style.Text(c, 12, "muted")
    c.note:SetPoint("TOPRIGHT", -PAD, -17)
    c.note:SetJustifyH("RIGHT")
    c.empty = Style.Text(c, 12, "muted")
    c.empty:SetPoint("TOPLEFT", PAD, -52)
    c.empty:SetWidth(width - PAD * 2)
    c:SetScript("OnClick", Guard(function() Window.Open(key) end))
    c:SetScript("OnEnter", Guard(function(self) Style.SetBorder(self.edges, "gold") end))
    c:SetScript("OnLeave", Guard(function(self) Style.SetBorder(self.edges, "cardLine") end))
    Style.Hover(c, 0, 6)
    return c
end

---------------------------------------------------------------------------
-- The top card: who you are, this level and what the next one brings, and
-- your pal in its pen. Returns the function that paints it.
---------------------------------------------------------------------------
local function Hero(page, width)
    local hero = CreateFrame("Frame", nil, page)
    hero:SetSize(width, HERO_H)
    hero:SetPoint("TOPLEFT")
    Style.Box(hero, 6, "well", "cardLine")

    -- Who you are: your portrait in a line of your class's colour, your
    -- name, level and class, your gold, and the day.
    local face = CreateFrame("Frame", nil, hero)
    face:SetSize(66, 66)
    face:SetPoint("TOPLEFT", 20, -20)
    face.edges = Style.Lined(face, "lineStrong", "titleBar")
    face.picture = face:CreateTexture(nil, "ARTWORK")
    face.picture:SetPoint("TOPLEFT", 1, -1)
    face.picture:SetPoint("BOTTOMRIGHT", -1, 1)
    local name = Style.Text(hero, 23, "text", nil, true)
    name:SetPoint("TOPLEFT", face, "TOPRIGHT", 14, 3)
    name:SetWidth(WHO_W - 20 - 66 - 14 - 6)
    name:SetWordWrap(false)
    name.size = select(2, name:GetFont())
    local who = Style.Text(hero, 13, "secondary")
    who:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
    local money = Style.Text(hero, 13, "text", nil, true)
    money:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -7)
    local day = Style.Text(hero, 12, "muted")
    day:SetPoint("BOTTOMLEFT", 20, 16)

    -- Your pal, in the pen of the land you're in: what it wants, or its name
    -- when it's content. A click opens its pen.
    local pal = CreateFrame("Button", nil, hero)
    pal:SetPoint("TOPRIGHT")
    pal:SetPoint("BOTTOMRIGHT")
    pal:SetWidth(PAL_W)
    Style.Rule(pal, "LEFT", "line")
    pal.scene = pal:CreateTexture(nil, "ARTWORK")
    pal.scene:SetSize(220, 100)
    pal.scene:SetPoint("TOPLEFT", 11, -10)
    -- A scene's picture is 256 by 128 with the scene in its top left 220 by 100.
    pal.scene:SetTexCoord(0, 220 / 256, 0, 100 / 128)
    pal.picture = pal:CreateTexture(nil, "OVERLAY")
    pal.picture:SetPoint("BOTTOM", pal.scene, "BOTTOM", 0, 6)
    pal.title = Style.Text(pal, 13, "gold", nil, true)
    pal.title:SetPoint("BOTTOMLEFT", 11, 11)
    pal.title:SetWordWrap(false)
    pal.sub = Style.Text(pal, 12, "muted")
    pal.sub:SetPoint("BOTTOMRIGHT", -11, 11)
    pal.sub:SetJustifyH("RIGHT")
    pal.sub:SetWordWrap(false)
    pal:SetScript("OnClick", Guard(function() Window.Open("pet") end))
    Style.Hover(pal)
    -- Both lines whole, for when the second has no room beside the first.
    pal:HookScript("OnEnter", Guard(function(self)
        if not self.said then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.said)
        if self.more and self.more ~= "" then GameTooltip:AddLine(self.more, 0.6, 0.59, 0.53, true) end
        GameTooltip:Show()
    end))
    pal:HookScript("OnLeave", Guard(function() GameTooltip:Hide() end))

    -- This level: how far through it you are, the rested part in blue, and
    -- how long the rest takes at your pace.
    local level = CreateFrame("Frame", nil, hero)
    level:SetPoint("TOPLEFT", WHO_W, 0)
    level:SetPoint("BOTTOMLEFT", WHO_W, 0)
    Style.Rule(level, "LEFT", "line")
    local now = CreateFrame("Frame", nil, level)
    now:SetHeight(62)
    now.head = Caps(now, "")
    now.head:SetPoint("TOPLEFT")
    now.pace = Style.Text(now, 12, "muted")
    now.pace:SetPoint("TOPRIGHT")
    now.pace:SetJustifyH("RIGHT")
    now.track = CreateFrame("Frame", nil, now)
    now.track:SetHeight(12)
    now.track:SetPoint("TOPLEFT", 0, -26)
    now.track:SetPoint("TOPRIGHT", 0, -26)
    Style.Fill(now.track, "line")
    now.fill = now.track:CreateTexture(nil, "ARTWORK")
    now.fill:SetPoint("TOPLEFT")
    now.fill:SetPoint("BOTTOMLEFT")
    now.fill:SetColorTexture(Style.Color("gold"))
    now.rest = now.track:CreateTexture(nil, "ARTWORK")
    now.rest:SetPoint("TOPLEFT", now.fill, "TOPRIGHT")
    now.rest:SetPoint("BOTTOMLEFT", now.fill, "BOTTOMRIGHT")
    now.rest:SetColorTexture(Style.Color("blue"))
    now.xp = Style.Text(now, 12, "text")
    now.xp:SetPoint("TOPLEFT", 0, -45)
    now.rested = Style.Text(now, 12, "muted")
    now.rested:SetPoint("TOPRIGHT", 0, -45)
    now.rested:SetText("rested")
    now.restSign = Sign(now, "blue", "full")
    now.restSign:SetPoint("RIGHT", now.rested, "LEFT", -6, 0)

    -- What the next level brings, under a rule: the talent your plan takes
    -- and its ranks, then the trainer visit and whether your gold covers it.
    -- The whole of it is in its tooltip.
    local soon = CreateFrame("Frame", nil, level)
    soon:SetHeight(42)
    soon:SetPoint("BOTTOMLEFT", 24, 0)
    Style.Rule(soon, "TOP", "line")
    soon.head = Caps(soon, "", "muted")
    soon.head:SetPoint("LEFT", 0, -1)
    soon.icon = GameIcon(soon, 24)
    soon.icon:SetPoint("LEFT", soon.head, "RIGHT", 12, 0)
    soon.name = Style.Text(soon, 13, "text")
    soon.name:SetPoint("LEFT", soon.icon, "RIGHT", 8, 0)
    soon.name:SetWordWrap(false)
    soon.pips = Style.Pips(soon)
    soon.pips:SetPoint("LEFT", soon.name, "RIGHT", 8, 0)
    soon.enough = Style.Text(soon, 12, "green", nil, true)
    soon.enough:SetPoint("RIGHT", 0, -1)
    soon.cost = Style.Text(soon, 13, "text", nil, true)
    soon.cost:SetPoint("RIGHT", soon.enough, "LEFT", -8, 0)
    soon.spells = Style.Text(soon, 13, "text")
    soon.spells:SetPoint("RIGHT", soon.cost, "LEFT", -8, 0)
    soon.tile = soon:CreateTexture(nil, "ARTWORK")
    soon.tile:SetTexture(OWN .. "training")
    soon.tile:SetSize(24, 24)
    soon.tile:SetPoint("RIGHT", soon.spells, "LEFT", -8, 0)
    soon:EnableMouse(true)
    soon:SetScript("OnEnter", Guard(function(self)
        if not self.rows then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.title or "")
        for _, row in ipairs(self.rows) do
            GameTooltip:AddLine(row.label .. (row.detail and row.detail ~= "" and ("  |cff9a9688" .. row.detail .. "|r") or ""), 1, 1, 1)
        end
        GameTooltip:Show()
    end))
    soon:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))

    -- At the last level, with the gear goal on: where your pre-raid set stands in the level bar's
    -- place (how many slots, a pip a slot, which set), and in the next level's, what to run next
    -- for what's left. Made the first time it shows, so a character below the cap never has it.
    local goal
    local function OpenGoal()
        if ns.Gear then ns.Gear.openAt60 = true end
        Window.Open("gear")
    end
    local function GoalParts()
        if goal then return goal end
        goal = CreateFrame("Frame", nil, level)
        goal:SetPoint("TOPLEFT", 24, -17)
        goal:SetHeight(72)
        goal.count = Style.Text(goal, 26, "gold", nil, true)
        goal.count:SetPoint("TOPLEFT")
        goal.label = Style.Text(goal, 15, "secondary")
        goal.tick = goal:CreateTexture(nil, "ARTWORK")
        goal.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        goal.tick:SetSize(16, 16)
        goal.tick:SetPoint("LEFT", goal.label, "RIGHT", 8, 0)
        -- Quiet gold words to the At 60 view, lit under the pointer.
        goal.open = CreateFrame("Button", nil, goal)
        goal.open.text = Style.Text(goal.open, 13, "gold", nil, true)
        goal.open.text:SetPoint("RIGHT")
        goal.open.text:SetText("Open Gear plan")
        goal.open:SetSize(Style.Wide(goal.open.text, 100), 20)
        goal.open:SetPoint("TOPRIGHT", 0, -4)
        goal.open:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("text")) end))
        goal.open:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
        goal.open:SetScript("OnClick", Guard(OpenGoal))
        goal.pips = {}
        for i = 1, 17 do
            local t = goal:CreateTexture(nil, "ARTWORK")
            t:SetSize(12, 12)
            t:SetPoint("TOPLEFT", (i - 1) * 16, -37)
            goal.pips[i] = t
        end
        goal.set = Style.Text(goal, 12, "muted")
        goal.set:SetPoint("TOPLEFT", 0, -57)
        goal.set:SetWordWrap(false)
        -- What to run next, in the next level's place; a click goes to the At 60 view, and the
        -- whole of it is in its tooltip.
        local nextRow = CreateFrame("Frame", nil, level)
        nextRow:SetHeight(42)
        nextRow:SetPoint("BOTTOMLEFT", 24, 0)
        Style.Rule(nextRow, "TOP", "line")
        nextRow.head = Caps(nextRow, "NEXT", "muted")
        nextRow.head:SetPoint("LEFT", 0, -1)
        nextRow.icons = {}
        for i = 1, 3 do
            local icon = GameIcon(nextRow, 24, "window")
            icon:SetPoint("LEFT", nextRow.head, "RIGHT", 14 + (i - 1) * 28, 0)
            icon:EnableMouse(true)
            icon:SetScript("OnEnter", Guard(function(self)
                if not self.item then return end
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:SetItemByID(self.item)
                GameTooltip:Show()
            end))
            icon:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
            icon:SetScript("OnMouseUp", Guard(OpenGoal))
            nextRow.icons[i] = icon
        end
        nextRow.line = Style.Text(nextRow, 13, "text")
        nextRow.line:SetWordWrap(false)
        nextRow:EnableMouse(true)
        nextRow:SetScript("OnEnter", Guard(function(self)
            if not self.title then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.title)
            for _, line in ipairs(self.lines or {}) do GameTooltip:AddLine(line, 1, 1, 1) end
            GameTooltip:Show()
        end))
        nextRow:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        nextRow:SetScript("OnMouseUp", Guard(OpenGoal))
        goal.next = nextRow
        return goal
    end

    -- The next row's words: the first that fits whole of `list`, the first part in text colour
    -- and the rest muted.
    local function Fits(text, list, room)
        for _, words in ipairs(list) do
            text:SetText(words[1] .. (words[2] ~= "" and ("|cff9a9688" .. words[2] .. "|r") or ""))
            if Style.Wide(text, #(words[1] .. words[2]) * 6.5) <= room then return end
        end
    end

    -- At the last level: paints the set's place and returns true, or false where there's no set to
    -- show (the gear goal off, a tree WoWSims has no set for), for the level's card as before.
    local function PaintGoal(room)
        local Goal = ns.GearGoal
        local ok, s = pcall(function()
            if ns.Pretend then return ns.Pretend.GoalSummary() end
            return Goal and Goal.running and Goal.Summary and Goal.Summary()
        end)
        if not ok then ns.Report(s) end
        if not (ok and s) then
            if goal then goal:Hide() goal.next:Hide() end
            return false
        end
        GoalParts()
        goal:Show()
        goal.next:Show()
        goal:SetWidth(room)
        goal.next:SetWidth(room)
        local done = s.of > 0 and s.at >= s.of
        goal.label:ClearAllPoints()
        if s.empty then
            goal.count:SetText("")
            goal.label:SetPoint("TOPLEFT", 0, -4)
            goal.label:SetText("Your set has no pieces yet")
        else
            goal.count:SetText(s.at)
            goal.label:SetPoint("BOTTOMLEFT", goal.count, "BOTTOMRIGHT", 8, 3)
            goal.label:SetText(("of %d pre-BiS piece%s worn"):format(s.of, s.of == 1 and "" or "s"))
        end
        goal.tick:SetShown(done)
        for i, t in ipairs(goal.pips) do
            t:SetShown(i <= s.of)
            t:SetColorTexture(Style.Color(i <= s.at and "gold" or "lineStrong"))
        end
        goal.set:SetWidth(room)
        goal.set:SetText((s.own and s.name or ("WoWSims' " .. (s.name or "") .. " set")) .. ", before raids")
        -- What's next.
        local nextRow = goal.next
        local run, piece = s.runs and s.runs[1], s.other and s.other[1]
        local ids = {}
        if not (s.empty or done) then
            if run then
                for i, p in ipairs(run.pieces) do if i <= 3 then ids[i] = p.row.goal.id end end
            elseif piece then
                ids[1] = piece.goal.id
            end
        end
        for i, icon in ipairs(nextRow.icons) do
            local id = ids[i]
            icon:SetShown(id ~= nil)
            icon.item = id
            if id then
                icon:Set(Compat.ItemIcon(id))
                local e = ns.Gear and ns.Gear.Lookup and ns.Gear.Lookup(id)
                local hex = Style.Quality(e and e.quality or 1)
                icon.edges[1]:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
            end
        end
        nextRow.line:ClearAllPoints()
        if #ids > 0 then
            nextRow.line:SetPoint("LEFT", nextRow.icons[#ids], "RIGHT", 10, 0)
        else
            nextRow.line:SetPoint("LEFT", nextRow.head, "RIGHT", 14, 0)
        end
        local lineRoom = room - Style.Wide(nextRow.head, 30) - 14 - (#ids > 0 and (#ids * 28 + 6) or 0)
        nextRow.line:SetWidth(0)
        nextRow.title, nextRow.lines = nil, nil
        if s.empty then
            Fits(nextRow.line, { { "", "Choose its pieces in the Gear plan" } }, lineRoom)
        elseif done then
            Fits(nextRow.line, { { "Your set is done", " \194\183 Raid gear shows once raid loot is known" }, { "Your set is done", "" } }, lineRoom)
        elseif run then
            local n = #run.pieces
            local pieces = (" \194\183 %d piece%s"):format(n, n == 1 and "" or "s")
            local share = run.any and (" \194\183 %d%% chance a run"):format(math.max(1, math.floor(run.any * 100 + 0.5))) or ""
            Fits(nextRow.line, { { run.name, pieces .. share }, { run.name, pieces }, { run.name, "" } }, lineRoom)
            nextRow.title = run.name .. pieces .. share
            nextRow.lines = {}
            for _, p in ipairs(run.pieces) do
                nextRow.lines[#nextRow.lines + 1] = p.row.label .. (p.boss and (" \194\183 " .. p.boss) or "")
                    .. (p.chance and (" \194\183 %d%%"):format(math.floor(p.chance + 0.5)) or "")
            end
        elseif piece then
            local from = ns.GearGoal.From(piece.goal.e)
            local how = piece.takes and ("needs " .. piece.takes) or from.text or ""
            Fits(nextRow.line, { { piece.label, " \194\183 " .. how }, { piece.label, "" } }, lineRoom)
        elseif (s.unknown or 0) > 0 then
            Fits(nextRow.line, { { "", ("%d piece%s: where to get %s isn't known yet"):format(s.unknown, s.unknown == 1 and "" or "s", s.unknown == 1 and "it" or "them") } }, lineRoom)
        else
            -- Every piece chosen is worn; a set of yours has places still empty.
            Fits(nextRow.line, { { "", "Pick the rest in the Gear plan" } }, lineRoom)
        end
        return true
    end

    local function PaintWho()
        local _, classFile = UnitClass("player")
        local colour = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
        if colour then
            for _, edge in ipairs(face.edges) do edge:SetColorTexture(colour.r, colour.g, colour.b) end
        end
        if SetPortraitTexture then SetPortraitTexture(face.picture, "player") end
        -- The whole name, as the Journal and the guild pages give it, not the first name alone.
        -- A name too long for its room (two words, say) steps down in size until it fits, and is cut
        -- only below NAME_LEAST.
        local path, _, flags = name:GetFont()
        local size = name.size
        if path and size then name:SetFont(path, size, flags or "") end
        name:SetText(Compat.MyName and Compat.MyName() or UnitName("player") or "")
        while path and size and size > NAME_LEAST and Style.Wide(name, 0) > name:GetWidth() do
            size = size - 1
            name:SetFont(path, size, flags or "")
        end
        who:SetText(("Level %d %s"):format(ns.Pretend and ns.Pretend.Level() or UnitLevel("player") or 0, UnitClass("player") or ""))
        money:SetText(Compat.Money(GetMoney and GetMoney() or 0))
        day:SetText(DateText())
    end

    -- Returns whether the pal's block shows.
    local function PaintPal()
        local Pet = ns.Pet
        local portrait = Pet and Pet.Portrait and Pet.Portrait() or nil
        local wants = Today.Pet()
        local shown = portrait ~= nil or wants ~= nil
        pal:SetShown(shown)
        if not shown then return false end
        local scene = Pet.Scene and Pet.Scene(Pet.where) or "meadow"
        pal.scene:SetTexture(MEDIA .. "Pet\\" .. scene .. ".png", "CLAMP", "CLAMP", "NEAREST")
        -- Its picture at its own size, so every pixel stays square; the two
        -- largest at half theirs, to stand inside the scene.
        local size = portrait and portrait.size or 64
        if size > 96 then size = size / 2 end
        pal.picture:SetSize(size, size)
        pal.picture:SetTexture(wants and wants.texture or portrait.texture, "CLAMP", "CLAMP", "NEAREST")
        local said, more = wants and wants.title or (portrait.name or "Your pal"), wants and wants.sub or (portrait.form or "")
        pal.said, pal.more = said, more
        pal.title:SetWidth(0)
        pal.title:SetText(said)
        pal.title:SetTextColor(Style.Color(wants and "gold" or "text"))
        local titleW = math.min(Style.Wide(pal.title, #said * 7), PAL_W - 22)
        pal.title:SetWidth(titleW)
        -- The second line only where it fits whole beside the first: a few
        -- letters of it say nothing. It's in the tooltip either way.
        pal.sub:SetText(more)
        pal.sub:SetShown(more ~= "" and Style.Wide(pal.sub, #more * 6) <= PAL_W - 22 - titleW - 10)
        return true
    end

    local function PaintSoon(info, room)
        soon:SetShown(info ~= nil)
        if not info then return end
        soon:SetWidth(room)
        soon.title = ("At level %d"):format(info.level)
        soon.rows = Today.NextLevelRows(info)
        soon.head:SetText(("AT %d"):format(info.level))
        local first = soon.rows[1]
        soon.icon:Set(info.talent and info.talent.icon or nil)
        soon.icon:SetShown(info.talent ~= nil)
        soon.pips:SetShown(info.talent ~= nil)
        soon.name:ClearAllPoints()
        if info.talent then
            soon.name:SetPoint("LEFT", soon.icon, "RIGHT", 8, 0)
            soon.name:SetText(info.talent.name)
            soon.pips:Set(info.rank - 1, info.talent.max or info.rank, 1)
        else
            soon.name:SetPoint("LEFT", soon.head, "RIGHT", 12, 0)
            soon.name:SetText(first and first.label or "")
        end
        -- The visit at the right, when there's a talent to its left to leave
        -- it the room; with no talent the first row's words say it already.
        local visit = info.talent and (info.visit or info.later) or nil
        for _, region in ipairs({ soon.enough, soon.cost, soon.spells, soon.tile }) do region:SetShown(visit ~= nil) end
        -- The name is shown whole, as wide as its words. Where the visit's
        -- words would leave it too little room they're cut to the level it's
        -- at, or left out: the tooltip has them all.
        soon.name:SetWidth(0)
        local need = Style.Wide(soon.name, 40)
        local before = Style.Wide(soon.head, 40) + 12 + (info.talent and (24 + 8 + 8 + soon.pips.wide + 14) or 0)
        local used = 0
        if visit then
            local cost = visit.cost > 0 and Compat.Money(visit.cost) or ""
            local short = visit.cost - info.money
            local sure = info.visit ~= nil and visit.cost > 0
            -- A green tick says you have it; short, a red cross and the word.
            local enough = not sure and "" or (short > 0 and ("|T" .. CHECK_NO .. ":12|t short") or ("|T" .. CHECK_YES .. ":12|t"))
            soon.cost:SetText(cost)
            soon.enough:SetText(enough)
            soon.enough:SetTextColor(Style.Color(short > 0 and "red" or "green"))
            local function Takes(words)
                soon.spells:SetText(words)
                return 24 + 8 + (words ~= "" and Style.Wide(soon.spells, #words * 7) + 8 or 0)
                    + (cost ~= "" and Style.Wide(soon.cost, 50) + 8 or 0) + (enough ~= "" and Style.Wide(soon.enough, 44) or 0)
            end
            used = Takes(Plural(visit.count, "spell") .. (info.visit and "" or (" at " .. visit.level)))
            if need > room - before - used then used = Takes(info.visit and "" or ("at " .. visit.level)) end
            -- Still too little, though the name would fit with no visit at all: the price and the
            -- tick go, then the tile. The name stays whole.
            if need > room - before - used and need <= room - before then
                for _, region in ipairs({ soon.enough, soon.cost, soon.spells }) do region:Hide() end
                used = 24 + 8
                if need > room - before - used then
                    soon.tile:Hide()
                    used = 0
                end
            end
        end
        soon.name:SetWidth(math.max(40, math.min(need, room - before - used)))
    end

    return function()
        PaintWho()
        local hasPal = PaintPal()
        local room = width - WHO_W - (hasPal and PAL_W or 0) - 48
        level:SetWidth(room + 48)
        -- At the last level, where your set stands takes the level's place.
        local atGoal = (ns.Pretend and ns.Pretend.Level() or UnitLevel("player") or 0) >= LAST_LEVEL and PaintGoal(room)
        -- Below it (pretending 60 just switched off), whatever the set's place showed goes.
        if not atGoal and goal then goal:Hide() goal.next:Hide() end
        now:SetShown(not atGoal)
        if atGoal then
            soon:Hide()
            return
        end
        local ok, info = pcall(Today.NextLevel)
        if not ok then
            ns.Report(info)
            info = nil
        end
        PaintSoon(info, room)
        now:ClearAllPoints()
        now:SetPoint("TOPLEFT", 24, info and -19 or -43)
        now:SetWidth(room)
        local mine = UnitLevel("player") or 0
        now.head:SetText(("LEVEL %d"):format(mine))
        local xp, most = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
        local known = (most or 0) > 0
        for _, region in ipairs({ now.track, now.xp, now.pace }) do region:SetShown(known) end
        local rested = known and GetXPExhaustion and GetXPExhaustion() or 0
        local part = known and math.max(0, math.min(1, (xp or 0) / most)) or 0
        -- The key names a bar you can see: under REST_MIN pixels the bar is a speck.
        local seen = known and room * math.min(1 - part, (rested or 0) / most) >= REST_MIN
        now.rested:SetShown(seen)
        now.restSign:SetShown(seen)
        if not known then return end
        now.fill:SetWidth(math.max(1, room * part))
        now.rest:SetWidth(math.max(0.001, room * math.min(1 - part, (rested or 0) / most)))
        now.rest:SetShown((rested or 0) > 0 and part < 1)
        now.xp:SetText(("%s |cff9a9688of %s XP|r"):format(Thousands(xp), Thousands(most)))
        local rate = Today.Pace()
        now.pace:SetText(rate and ("~%s to %d at your recent pace"):format(Took((most - xp) / rate), mine + 1) or "")
    end
end

---------------------------------------------------------------------------
-- Ready now: a card for each thing waiting, three across (four when there
-- are four). Returns the box the cards are in, for what's under it to hang
-- from, and the function that paints it.
---------------------------------------------------------------------------
local function ReadyCards(page, width)
    local head = Caps(page, "READY NOW")
    local count = Style.Text(page, 11, "muted", nil, true)
    count:SetPoint("LEFT", head, "RIGHT", 8, 0)
    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -HEAD_H)
    box:SetWidth(width)
    local idle = CreateFrame("Frame", nil, box)
    idle:SetAllPoints()
    Style.Box(idle, 6, "well", "cardLine")
    local nothing = Style.Text(idle, 12, "muted")
    nothing:SetPoint("LEFT", PAD, 0)
    nothing:SetText("Nothing is waiting on you right now.")

    local cards = {}
    local function Card(i)
        if cards[i] then return cards[i] end
        local c = CreateFrame("Button", nil, box)
        c.edges = { Style.Box(c, 6, "well", "cardLine").line }
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(40, 40)
        c.icon:SetPoint("TOPLEFT", 14, -14)
        c.title = Style.Text(c, 15, "text", nil, true)
        c.title:SetPoint("TOPLEFT", 66, -13)
        c.title:SetWordWrap(true)
        c.value = Style.Text(c, 15, "gold", nil, true)
        c.value:SetPoint("TOPRIGHT", -PAD, -13)
        c.value:SetJustifyH("RIGHT")
        c.talent = GameIcon(c, 18)
        c.talent:SetPoint("TOPLEFT", 66, -37)
        c.sub = Style.Text(c, 12, "muted")
        c.sub:SetWordWrap(false)
        c.pips = Style.Pips(c)
        c.pips:SetPoint("LEFT", c.sub, "RIGHT", 8, 0)
        -- What a click does: quiet words, or for the page's one main action
        -- the gold button.
        c.action = Style.Text(c, 12, "gold", nil, true)
        c.action:SetPoint("BOTTOMRIGHT", -PAD, 15)
        c.button = Style.Button(c, "", "primary", 110)
        c.button:SetHeight(26)
        c.button:SetPoint("BOTTOMRIGHT", -14, 13)
        local function Click()
            if not c.click then return end
            xpcall(c.click, ns.Report)
            Window.Refresh()
        end
        c:SetScript("OnClick", Guard(Click))
        c.button:SetScript("OnClick", Guard(Click))
        c:SetScript("OnEnter", Guard(function(self)
            Style.SetBorder(self.edges, "gold")
            if self.tip then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end))
        c:SetScript("OnLeave", Guard(function(self)
            Style.SetBorder(self.edges, "cardLine")
            GameTooltip:Hide()
        end))
        Style.Hover(c, 0, 6)
        cards[i] = c
        return c
    end

    local function Paint()
        local ready = Ready()
        local across = math.max(3, math.min(4, #ready))
        local cardW = math.floor((width - GAP * (across - 1)) / across)
        -- How much taller than READY_H the cards are: a title or a line that takes two lines grows them.
        local grow = 0
        for i = 1, #ready do
            local item, c = ready[i], Card(i)
            c.click, c.tip = item.click, item.tip
            c.icon:SetTexture(OWN .. item.icon)
            c.value:SetText(item.value or "")
            c.title:SetText(item.title)
            -- A title too long for its line (an item's or a profession's name) wraps, never cut.
            local drop = (Lines(c.title, cardW - 66 - PAD - (item.value and (Style.Wide(c.value, 60) + 10) or 0), #item.title * 8) - 1) * TITLE_LINE
            -- The line under it starts with the talent's picture when it's about one.
            c.talent:SetShown(item.node ~= nil)
            c.pips:SetShown(item.node ~= nil)
            c.talent:ClearAllPoints()
            c.talent:SetPoint("TOPLEFT", 66, -37 - drop)
            c.sub:ClearAllPoints()
            c.sub:SetText(item.sub or "")
            c.sub:SetWordWrap(item.node == nil)
            if item.node then
                c.talent:Set(item.node.icon)
                c.sub:SetPoint("LEFT", c.talent, "RIGHT", 7, 0)
                c.pips:Set(item.rank - 1, item.node.max or item.rank, 1)
                -- The talent's name whole, its ranks' pips after it where they fit; where they don't, the
                -- pips give way (the tooltip has the rank), and a name too long still wraps.
                local room = cardW - 66 - 25 - PAD
                c.sub:SetWidth(0)
                local need = Style.Wide(c.sub, #(item.sub or "") * 6)
                local pips = need + 8 + (c.pips.wide or 52) <= room
                c.pips:SetShown(pips)
                if pips then
                    c.sub:SetWidth(need)
                else
                    c.sub:SetWordWrap(true)
                    drop = drop + (Lines(c.sub, room, #(item.sub or "") * 6) - 1) * NAME_LINE
                end
            else
                c.sub:SetPoint("TOPLEFT", 66, -38 - drop)
                -- Its short form where the whole doesn't fit on one line; where neither does, two lines.
                local room = cardW - 66 - PAD
                local lines = Lines(c.sub, room, #(item.sub or "") * 6)
                if lines > 1 and item.short then
                    c.sub:SetText(item.short)
                    lines = Lines(c.sub, room, #item.short * 6)
                end
                drop = drop + (lines - 1) * NAME_LINE
            end
            grow = math.max(grow, drop)
            c.action:SetShown(not item.primary)
            c.button:SetShown(item.primary == true)
            if item.primary then
                c.button:SetLabel(item.button)
                c.button:SetWidth(Style.Wide(c.button.label, 90) + 28)
            else
                c.action:SetText(item.button)
            end
            c:Show()
        end
        -- Every card is drawn: past a row's worth, the next row, the same size, and what's under moves down.
        local cardH = READY_H + grow
        for i = 1, #ready do
            local c = cards[i]
            c:SetSize(cardW, cardH)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", ((i - 1) % across) * (cardW + GAP), -math.floor((i - 1) / across) * (cardH + GAP))
        end
        for i = #ready + 1, #cards do cards[i]:Hide() end
        idle:SetShown(#ready == 0)
        count:SetText(#ready > 0 and tostring(#ready) or "")
        local rows = math.ceil(#ready / across)
        box:SetHeight(#ready == 0 and IDLE_H or (rows * cardH + (rows - 1) * GAP))
    end
    return box, Paint, head
end

---------------------------------------------------------------------------
-- Your build and gear (on Home, under YOUR PLANS), and your professions and
-- the Journal (in the side sheet). Each builder returns its card, `width`
-- wide and `height` tall, and the function that paints it.
---------------------------------------------------------------------------
local function BuildCard(parent, width, height)
    local c = PageCard(parent, "build", "BUILD", "build", width, height)
    local inner = width - PAD * 2
    c.title = Style.Text(c, 15, "text", nil, true)
    c.title:SetPoint("TOPLEFT", PAD, -46)
    c.title:SetWidth(inner)
    c.title:SetWordWrap(false)
    c.count = Style.Text(c, 12, "text")
    c.count:SetPoint("TOPRIGHT", -PAD, -72)
    c.count:SetJustifyH("RIGHT")
    c.meter = Meter(c)
    c.meter:SetPoint("TOPLEFT", PAD, -77)
    c.say = Style.Text(c, 12, "muted")
    c.say:SetPoint("TOPLEFT", PAD, -98)
    c.say:SetWidth(inner)
    -- The build's next talents, the level each comes at under it; the first
    -- in a gold line. The next one's name is on READY NOW when a point is
    -- waiting and beside the XP bar's next level when not, so it isn't said
    -- here again.
    -- As many a row as the card's width holds, and as many rows as its height does (c.high, where
    -- it's given; five in one row where it isn't): made as they're first shown.
    c.queue = {}
    local across = math.max(1, math.floor((width - PAD * 2 + 10) / 44))
    local function Q(i)
        if c.queue[i] then return c.queue[i] end
        local q = GameIcon(c, 34)
        q:SetPoint("TOPLEFT", PAD + ((i - 1) % across) * 44, -106 - math.floor((i - 1) / across) * 56)
        q.level = Style.Text(q, 11, i == 1 and "gold" or "muted", nil, i == 1)
        q.level:SetPoint("TOP", q, "BOTTOM", 0, -3)
        q.level:SetJustifyH("CENTER")
        if i == 1 then Style.SetBorder(q.edges, "gold") end
        c.queue[i] = q
        return q
    end

    return c, function()
        local b = Today.Build()
        -- Only rows that fit the card whole, level numbers and all: none where it's too short for one.
        local rows = c.high and math.max(0, math.floor((c.high - 106 - 12 + 4) / 56)) or 1
        local most = c.high and across * rows or 5
        local queue = b and b.next and Today.Queue(most) or {}
        for i = 1, math.min(#queue, most) do Q(i) end
        local planned = b ~= nil and b.planned > 0
        c.empty:SetText(b and "" or "No talent trees for this class yet.")
        -- A build with no points planned is no build yet, whatever it's called: it's said so, greyed.
        c.title:SetText(b and (planned and (b.name or "Your build") or "Build not set") or "")
        c.title:SetTextColor(Style.Color(planned and "text" or "muted"))
        c.meter:SetShown(planned)
        c.count:SetText(planned and ("%d |cff9a9688of %d|r"):format(b.taken, b.planned) or "")
        if planned then
            local meterW = inner - Style.Wide(c.count, 50) - 10
            c.meter:SetWidth(meterW)
            c.meter:Set(b.taken / b.planned, meterW)
        end
        c.say:SetText(not b and "" or (not planned and "No points planned. Plan a build or copy one.")
            or (not b.next and "You've learned every talent in your build.") or "")
        for i, q in ipairs(c.queue) do
            local step = queue[i]
            q:SetShown(step ~= nil)
            if step then
                q:Set(step.node.icon)
                q.level:SetText(tostring(step.level or ""))
            end
        end
    end
end

local function GearCard(parent, width, height)
    local c = PageCard(parent, "gear", "GEAR", "gear", width, height)
    c.slots = {}
    -- As many slots a row as the card's width holds.
    local across = math.max(1, math.floor((width - PAD * 2 + 6) / 36))
    local function Slot(i)
        if c.slots[i] then return c.slots[i] end
        local s = GameIcon(c, 30, "titleBar")
        s:SetPoint("TOPLEFT", PAD + ((i - 1) % across) * 36, -50 - math.floor((i - 1) / across) * 36)
        -- A gold corner: something you've starred goes in this slot.
        s.star = s:CreateTexture(nil, "OVERLAY")
        s.star:SetSize(7, 7)
        s.star:SetPoint("TOPRIGHT", -2, -2)
        s.star:SetColorTexture(Style.Color("gold"))
        c.slots[i] = s
        return s
    end
    c.emptySign = Sign(c, "red", "outline")
    c.emptySign:SetPoint("BOTTOMLEFT", PAD, 16)
    c.emptyText = Style.Text(c, 12, "red")
    c.emptyText:SetPoint("LEFT", c.emptySign, "RIGHT", 6, 0)
    c.filled = Style.Text(c, 12, "muted")
    c.filled:SetPoint("BOTTOMLEFT", PAD, 13)
    c.filled:SetText("Every slot filled")
    c.starText = Style.Text(c, 12, "gold")
    c.starText:SetPoint("BOTTOMRIGHT", -PAD, 13)
    c.starText:SetJustifyH("RIGHT")
    c.starSign = Sign(c, "gold", "full")
    c.starSign:SetPoint("RIGHT", c.starText, "LEFT", -6, 0)

    return c, function()
        local slots = Today.Slots()
        local empty, starred = Today.Gear()
        c.empty:SetText(slots and "" or "Gear plan is off. Turn it on in Settings.")
        for i, slot in ipairs(slots or {}) do
            local s = Slot(i)
            -- An empty place: the game's own picture of it, dimmed, inside the red edge.
            s.icon:SetShown(not slot.empty or slot.picture ~= nil)
            s.icon:SetAlpha(slot.empty and 0.6 or 1)
            if not slot.empty then s:Set(slot.texture) elseif slot.picture then s:Set(slot.picture) end
            s.star:SetShown(slot.starred)
            local r, g, b = Style.Color("red")
            if not slot.empty then r, g, b = Parts(Style.Quality(slot.quality)) end
            for _, edge in ipairs(s.edges) do edge:SetColorTexture(r, g, b, slot.empty and 1 or 0.6) end
            s:Show()
        end
        for i = #(slots or {}) + 1, #c.slots do c.slots[i]:Hide() end
        local some = slots ~= nil and (empty or 0) > 0
        c.emptySign:SetShown(some)
        c.emptyText:SetText(some and (empty .. " empty") or "")
        c.filled:SetShown(slots ~= nil and not some)
        local stars = slots ~= nil and (starred or 0) > 0
        c.starSign:SetShown(stars)
        c.starText:SetText(stars and (starred .. " starred, still to get") or "")
    end
end

local function ProfessionsCard(parent, width, height)
    local c = PageCard(parent, "professions", "PROFESSIONS", "professions", width, height)
    local barW = width - PAD * 2 - 28 - 10
    c.lines = {}
    for i = 1, PROF_MOST do
        local l = { icon = GameIcon(c, 28), name = Style.Text(c, 13, "text", nil, true), count = Style.Text(c, 12, "text"), meter = Meter(c) }
        local y = -48 - (i - 1) * PROF_LINE
        l.icon:SetPoint("TOPLEFT", PAD, y)
        l.name:SetPoint("TOPLEFT", PAD + 38, y + 2)
        l.name:SetWordWrap(false)
        l.count:SetPoint("TOPRIGHT", -PAD, y + 1)
        l.count:SetJustifyH("RIGHT")
        l.meter:SetPoint("TOPLEFT", PAD + 38, y - 22)
        l.meter:SetWidth(barW)
        -- At the top of its rank with the next one open to you: a gold tag
        -- in place of the count.
        l.train = Style.Tag(c, "train", true)
        l.train:SetPoint("TOPRIGHT", -PAD, y + 4)
        c.lines[i] = l
    end

    return c, function()
        local P = ns.Professions
        local mine = P and (P.Cards and P.Cards() or P.Mine()) or {}
        local level = UnitLevel("player") or 1
        c.empty:SetText(#mine == 0 and "No professions yet. Learn one to see its road here." or "")
        -- The names are written whole and the counts give way to them, all in one form so the card
        -- reads alike: "158 / 225" on every line, else "158/225", else the skill alone, whose share of
        -- the cap the bar under it shows.
        local rooms = {}
        for i, l in ipairs(c.lines) do
            local p = mine[i]
            for _, region in ipairs({ l.icon, l.name, l.count, l.meter, l.train }) do region:SetShown(p ~= nil) end
            if p then
                l.icon:Set(p.icon)
                l.name:SetText(p.name)
                l.meter:Set(p.cap > 0 and p.skill / p.cap or 0, barW)
                local rank = P.Rank and P.Rank(p.cap) or nil
                local open = rank ~= nil and rank.next ~= nil and level >= (rank.level or 0)
                    and p.skill >= (P.At and P.At(p.line, rank) or p.cap)
                l.train:SetShown(open)
                l.name:SetWidth(0)
                rooms[i] = not open and (barW - l.name:GetStringWidth() - 8) or nil
            end
        end
        local chosen = SKILL_FORMS[#SKILL_FORMS]
        for _, form in ipairs(SKILL_FORMS) do
            local fits = true
            for i, l in ipairs(c.lines) do
                local p = mine[i]
                if p and rooms[i] then
                    l.count:SetText(form[1]:format(p.skill, p.cap))
                    if l.count:GetStringWidth() > rooms[i] then fits = false end
                end
            end
            if fits then chosen = form break end
        end
        for i, l in ipairs(c.lines) do
            local p = mine[i]
            if p then
                local right, words = l.train:GetWidth(), ""
                if rooms[i] then
                    l.count:SetText(chosen[1]:format(p.skill, p.cap))
                    right, words = l.count:GetStringWidth(), chosen[2]:format(p.skill, p.cap)
                end
                l.count:SetText(words)
                l.name:SetWidth(math.max(40, barW - right - 8))
            end
        end
    end
end

---------------------------------------------------------------------------
-- The dungeons, the guild and today's games. Each card is as tall as it's
-- given (c.high, set before each paint: the room over the strip on Home, its
-- own height in the side sheet), and shows as much as that holds.
---------------------------------------------------------------------------
-- A dungeon for your level, its name over its band; a line of COMING UP.
local DUNGEON_ROW, AHEAD_ROW = 44, 28

-- The dungeons for your level, a line each with the levels it's right for as a band and a gold mark
-- where you stand; then COMING UP, a line a dungeon still ahead with the level it's right from, the
-- nearest first, as many as the card holds, and "and N more" past that.
local function DungeonsCard(parent, width)
    local c = PageCard(parent, "dungeons", "DUNGEONS", "dungeons", width, LOW_H)
    local bandW = width - PAD * 2 - 66
    c.rows = {}
    for i = 1, 3 do
        local r = { name = Style.Text(c, 13, "text", nil, true), range = Style.Text(c, 12, "muted"), band = CreateFrame("Frame", nil, c) }
        local y = -44 - (i - 1) * DUNGEON_ROW
        r.name:SetPoint("TOPLEFT", PAD, y)
        r.name:SetWidth(width - PAD * 2)
        r.name:SetWordWrap(false)
        -- The six levels it's right for, how far into them you are, and a
        -- gold mark where you stand.
        r.band:SetSize(bandW, 6)
        r.band:SetPoint("TOPLEFT", PAD, y - 26)
        Style.Fill(r.band, "window")
        r.past = r.band:CreateTexture(nil, "ARTWORK")
        r.past:SetPoint("TOPLEFT")
        r.past:SetPoint("BOTTOMLEFT")
        r.past:SetColorTexture(Style.Color("lineStrong"))
        r.mark = r.band:CreateTexture(nil, "OVERLAY")
        r.mark:SetSize(3, 12)
        r.mark:SetColorTexture(Style.Color("gold"))
        r.range:SetPoint("RIGHT", c, "TOPRIGHT", -PAD, y - 29)
        r.range:SetJustifyH("RIGHT")
        c.rows[i] = r
    end
    c.more = Style.Text(c, 12, "muted")
    c.aheadHead = Caps(c, "COMING UP", "muted")
    c.aheadRule = c:CreateTexture(nil, "ARTWORK")
    c.aheadRule:SetColorTexture(Style.Color("line"))
    c.aheadRule:SetHeight(1)
    c.ahead = {}
    local function Ahead(i)
        if c.ahead[i] then return c.ahead[i] end
        local a = { name = Style.Text(c, 13, "text"), at = Style.Text(c, 12, "muted") }
        a.name:SetWordWrap(true)
        a.name:SetJustifyH("LEFT")
        a.at:SetJustifyH("RIGHT")
        a.at:SetWordWrap(false)
        c.ahead[i] = a
        return a
    end
    c.aheadMore = Style.Text(c, 12, "muted")

    return c, function()
        local fits, coming, ahead = Today.Dungeons()
        local level = UnitLevel("player") or 1
        c.note:SetText(fits and #fits > 0 and ("for level %d"):format(level) or "")
        -- With nothing for your level, the next one is the card's first line, and COMING UP the rest.
        c.empty:SetText(not fits and "Dungeon guide is off. Turn it on in Settings."
            or (#fits == 0 and (coming and ("Next: %s at %d"):format(coming.name, coming.level) or "Nothing for your level right now.")) or "")
        if fits and #fits == 0 and coming then
            local rest = {}
            for i = 2, #ahead do rest[#rest + 1] = ahead[i] end
            ahead = rest
        end
        -- Where the next thing starts, from the card's top, and the lowest any words may reach. A row for
        -- your level shows only where its band fits over that; the rest are "and N more".
        local y = fits and #fits == 0 and (52 + NAME_LINE + 6) or 44
        local bottom, rows = (c.high or LOW_H) - 12, 0
        for i, r in ipairs(c.rows) do
            local d = fits and fits[i]
            if d and 76 + (i - 1) * DUNGEON_ROW > bottom then d = nil end
            if d then rows = i end
            for _, region in ipairs({ r.name, r.range, r.band }) do region:SetShown(d ~= nil) end
            if d then
                r.name:SetText(d.name)
                local words, top = Today.DungeonLevels(d)
                r.range:SetText(words)
                local part = top > d.level and math.max(0, math.min(1, (level - d.level) / (top - d.level))) or 1
                r.past:SetWidth(math.max(0.001, bandW * part))
                r.mark:ClearAllPoints()
                r.mark:SetPoint("LEFT", (bandW - 3) * part, 0)
                y = 44 + i * DUNGEON_ROW
            end
        end
        local more = fits and #fits - rows or 0
        if y + NAME_LINE > bottom then more = 0 end
        c.more:SetText(more > 0 and ("and %d more for your level"):format(more) or "")
        c.more:ClearAllPoints()
        c.more:SetPoint("TOPLEFT", PAD, -y)
        if more > 0 then y = y + NAME_LINE + 6 end
        -- COMING UP: each line's name wraps in the room its level leaves, and a line shows only where
        -- it fits whole over the card's foot, with room left for "and N more" while more follow.
        -- Only where there's room for its heading and a line, and for "and N more" under it while more follow.
        local all = ahead
        ahead = fits and y + 38 + NAME_LINE + (#ahead > 1 and AHEAD_ROW or 0) <= bottom and ahead or {}
        local any = #ahead > 0
        c.aheadHead:SetShown(any)
        c.aheadRule:SetShown(any)
        local shown = 0
        if any then
            y = y + 8
            c.aheadHead:ClearAllPoints()
            c.aheadHead:SetPoint("TOPLEFT", PAD, -y)
            c.aheadRule:ClearAllPoints()
            c.aheadRule:SetPoint("TOPLEFT", PAD, -(y + 20))
            c.aheadRule:SetPoint("TOPRIGHT", -PAD, -(y + 20))
            y = y + 30
            for i, d in ipairs(ahead) do
                local a = Ahead(i)
                a.at:SetText(("at %d"):format(d.level))
                a.name:SetText(d.name)
                local lines = Lines(a.name, width - PAD * 2 - Style.Wide(a.at, 36) - 12, #d.name * 7)
                if y + lines * NAME_LINE + (i < #ahead and AHEAD_ROW or 0) > bottom then break end
                a.name:ClearAllPoints()
                a.name:SetPoint("TOPLEFT", PAD, -y)
                a.at:ClearAllPoints()
                a.at:SetPoint("TOPRIGHT", -PAD, -(y + 1))
                a.name:Show()
                a.at:Show()
                y = y + AHEAD_ROW + (lines - 1) * NAME_LINE
                shown = i
            end
        end
        for i = shown + 1, #c.ahead do
            c.ahead[i].name:Hide()
            c.ahead[i].at:Hide()
        end
        -- A first name too long to fit takes the heading with it: never COMING UP over "and N more" alone.
        if shown == 0 then
            c.aheadHead:Hide()
            c.aheadRule:Hide()
        end
        local left = shown > 0 and #ahead - shown or 0
        c.aheadMore:SetText(left > 0 and ("and %d more"):format(left) or "")
        c.aheadMore:ClearAllPoints()
        c.aheadMore:SetPoint("TOPLEFT", PAD, -y)
        -- No room for COMING UP: the next one alone, in one line under the rows, as the empty card says it.
        local soon = all and all[1]
        if shown == 0 and soon and fits and #fits > 0 and y + 8 + NAME_LINE <= bottom then
            c.aheadMore:SetText(("Next: %s at %d"):format(soon.name, soon.level))
            c.aheadMore:ClearAllPoints()
            c.aheadMore:SetPoint("TOPLEFT", PAD, -(y + 8))
        end
    end
end
-- The guild's orders that touch you, as the guild card counts them.
local ORDER_SIGNS = {
    { key = "you", color = "gold", shape = "full", words = "%d for you" },
    -- Guild Crafts' own step names: asked, being made.
    { key = "waiting", color = "amber", shape = "outline", words = "%d asked" },
    { key = "making", color = "sky", shape = "half", words = "%d being made" },
}

-- A guildmate's line, from one to the next.
local MATE_ROW = 24

-- Who's on: a name a line in two columns, in their class's colours, the first filled before the
-- second; "and N more" past the room. The guild's orders that touch you under a rule at its foot.
local function GuildCard(parent, width)
    local c = PageCard(parent, "games", "GUILD", "guild", width, LOW_H)
    local colW = math.floor((width - PAD * 2 - 16) / 2)
    c.names = {}
    local function Name(i)
        if c.names[i] then return c.names[i] end
        local n = { dot = Style.Dot(c, 9), text = Style.Text(c, 13, "text") }
        n.dot:Paint("green")
        n.text:SetWordWrap(true)
        n.text:SetJustifyH("LEFT")
        c.names[i] = n
        return n
    end
    c.more = Style.Text(c, 12, "muted")
    -- The guild's orders that touch you, each count with its state's sign
    -- and colour, under a rule.
    c.orders = CreateFrame("Frame", nil, c)
    c.orders:SetPoint("BOTTOMLEFT", PAD, 0)
    c.orders:SetSize(width - PAD * 2, 38)
    Style.Rule(c.orders, "TOP", "line")
    local tile = c.orders:CreateTexture(nil, "ARTWORK")
    tile:SetTexture(OWN .. "crafts")
    tile:SetSize(18, 18)
    tile:SetPoint("LEFT", 0, 0)
    c.signs = {}
    for i, sign in ipairs(ORDER_SIGNS) do
        local s = { sign = Sign(c.orders, sign.color, sign.shape), text = Style.Text(c.orders, 12, sign.color) }
        s.text:SetPoint("LEFT", s.sign, "RIGHT", 6, 0)
        c.signs[i] = s
    end

    return c, function()
        local mates = Today.Guildmates()
        local orders = Today.Orders()
        c.orders:SetShown(orders ~= nil)
        local x = 28
        for i, sign in ipairs(ORDER_SIGNS) do
            local s, n = c.signs[i], orders and orders[sign.key] or 0
            s.sign:SetShown(n > 0)
            s.text:SetText(n > 0 and sign.words:format(n) or "")
            if n > 0 then
                s.sign:ClearAllPoints()
                s.sign:SetPoint("LEFT", x, 0)
                x = x + 14 + Style.Wide(s.text, 60) + 14
            end
        end
        c.empty:SetText(not mates and "You're not in a guild." or "")
        c.note:SetText(not mates and "" or (#mates == 0 and "nobody else online") or (Style.Tint("green") .. #mates .. " online|r"))
        local list = mates or {}
        local top, bottom = 48, (c.high or LOW_H) - (orders and 38 or 0) - 12
        local col, y, shown = 0, top, 0
        -- Whether a name `lines` tall fits at y: in the second column, with room for "and N more" under it
        -- while names follow.
        local function Fits(i, lines)
            return y + lines * NAME_LINE + ((col == 1 and i < #list) and MATE_ROW or 0) <= bottom
        end
        for i, mate in ipairs(list) do
            local n = Name(i)
            n.text:SetText(ClassTint(mate.class) .. mate.name .. "|r")
            local lines = Lines(n.text, colW - 14, #mate.name * 7)
            if col == 0 and not Fits(i, lines) then col, y = 1, top end
            if not Fits(i, lines) then break end
            local at = PAD + col * (colW + 16)
            n.dot:ClearAllPoints()
            n.dot:SetPoint("TOPLEFT", c, "TOPLEFT", at, -(y + 4))
            n.text:ClearAllPoints()
            n.text:SetPoint("TOPLEFT", c, "TOPLEFT", at + 14, -y)
            n.dot:Show()
            n.text:Show()
            y, shown = y + MATE_ROW + (lines - 1) * NAME_LINE, i
        end
        for i = shown + 1, #c.names do
            c.names[i].dot:Hide()
            c.names[i].text:Hide()
        end
        local left = #list - shown
        c.more:SetText(left > 0 and ("and %d more"):format(left) or "")
        c.more:ClearAllPoints()
        c.more:SetPoint("TOPLEFT", c, "TOPLEFT", PAD + col * (colW + 16), -y)
    end
end

-- Today's games, a row a game: its tile, its name, and where it stands at the right (Play in gold until
-- it's played). A click on a row opens the game.
local function GamesCard(parent, width)
    local c = PageCard(parent, "games", "TODAY'S GAMES", "games", width, LOW_H)
    c.tiles = {}
    for i = 1, 3 do
        local t = CreateFrame("Button", nil, c)
        t.edges = { Style.Box(t, 5, "titleBar", "line").line }
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(28, 28)
        t.icon:SetPoint("LEFT", 14, 0)
        t.name = Style.Text(t, 13, "text")
        t.name:SetPoint("LEFT", 54, 0)
        t.name:SetWordWrap(false)
        t.state = Style.Text(t, 13, "gold", nil, true)
        t.state:SetPoint("RIGHT", -16, 0)
        t.state:SetJustifyH("RIGHT")
        t.state:SetWordWrap(false)
        t:SetScript("OnClick", Guard(function(self)
            if self.game and self.game.Open then xpcall(self.game.Open, ns.Report) end
        end))
        t:SetScript("OnEnter", Guard(function(self) Style.SetBorder(self.edges, "gold") end))
        t:SetScript("OnLeave", Guard(function(self) Style.SetBorder(self.edges, "line") end))
        c.tiles[i] = t
    end

    return c, function()
        local games = Today.GameTiles()
        c.empty:SetText(#games == 0 and "Daily games are off. Turn them on in Settings." or "")
        c.note:SetText(#games > 0 and ns.Games and ns.Games.Until and ("new games in " .. ns.Games.Until(true)) or "")
        -- Three rows share the card's room under its heading, 60 tall at most; on a short card they close
        -- up, 24 tall and 4 apart at least.
        local gapH = (c.high or LOW_H) >= 200 and 10 or 4
        local rowH = math.max(24, math.min(60, math.floor(((c.high or LOW_H) - 48 - 12 - gapH * 2) / 3)))
        for i, t in ipairs(c.tiles) do
            local game = games[i]
            t:SetShown(game ~= nil)
            if game then
                t:SetSize(width - PAD * 2, rowH)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", PAD, -(48 + (i - 1) * (rowH + gapH)))
                t.icon:SetSize(math.min(28, rowH - 4), math.min(28, rowH - 4))
                t.game = game.game
                t.icon:SetTexture(OWN .. game.icon)
                t.name:SetText(game.label)
                t.state:SetText(game.state)
                t.state:SetTextColor(Style.Color(game.tone))
                t.name:SetWidth(math.max(40, width - PAD * 2 - 54 - 16 - Style.Wide(t.state, #game.state * 7) - 12))
            end
        end
    end
end
-- The raid skull: a death, in place of the word.
local DEATH_SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

local function JournalCard(parent, width, height)
    local c = PageCard(parent, "journal", "JOURNAL", "journal", width, height)
    local MOST, BAR_GAP, CHART_H = 12, 7, 52
    -- The bars share the card's width.
    local BAR_W = math.floor((width - PAD * 2 - BAR_GAP * (MOST - 1)) / MOST)
    -- A bar for each of your last levels, as tall as the time it took: this
    -- one in gold, a raid skull over one you died on.
    c.bars = {}
    for i = 1, MOST do
        local b = { fill = c:CreateTexture(nil, "ARTWORK"), dot = c:CreateTexture(nil, "ARTWORK") }
        b.fill:SetWidth(BAR_W)
        b.fill:SetPoint("BOTTOMLEFT", PAD + (i - 1) * (BAR_W + BAR_GAP), 34)
        b.dot:SetSize(9, 9)
        b.dot:SetTexture(DEATH_SKULL)
        b.dot:SetPoint("BOTTOM", b.fill, "TOP", 0, 2)
        -- The skull has the road's tooltip (Journal\Page.lua's Tip): the level and its deaths.
        b.hit = CreateFrame("Frame", nil, c)
        b.hit:SetAllPoints(b.dot)
        b.hit:EnableMouse(true)
        b.hit:SetScript("OnEnter", Guard(function(self) if ns.JournalRoad and ns.JournalRoad.Tip then ns.JournalRoad.Tip(self) end end))
        b.hit:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        c.bars[i] = b
    end
    c.span = Style.Text(c, 12, "muted")
    c.span:SetPoint("BOTTOMLEFT", PAD, 11)
    c.deaths = Style.Text(c, 12, "muted")
    c.deaths:SetPoint("BOTTOMRIGHT", -PAD, 11)
    c.deaths:SetJustifyH("RIGHT")

    return c, function()
        local rows = Today.Levels(MOST)
        local top, died = 0, 0
        for _, row in ipairs(rows or {}) do top, died = math.max(top, row.seconds), died + row.deaths end
        local any = rows ~= nil and top > 0
        c.empty:SetText(any and "" or (rows and "Nothing here yet. It fills in as you play." or "Journal is off. Turn it on in Settings."))
        for i, b in ipairs(c.bars) do
            local row = any and rows[i] or nil
            b.fill:SetShown(row ~= nil)
            b.dot:SetShown(row ~= nil and row.deaths > 0)
            b.hit:SetShown(row ~= nil and row.deaths > 0)
            b.hit.tip = row and { "Level " .. row.level, (row.deaths == 1 and "1 death" or row.deaths .. " deaths") } or nil
            if row then
                b.fill:SetHeight(math.max(2, CHART_H * row.seconds / top))
                b.fill:SetColorTexture(Style.Color(i == #rows and "gold" or "lineStrong"))
            end
        end
        local last = any and rows[#rows] or nil
        c.note:SetText(last and (Style.Tint("text") .. Took(last.seconds) .. "|r on this level") or "")
        c.span:SetText(any and (#rows > 1 and ("levels %d to %d"):format(rows[1].level, last.level) or ("level %d"):format(last.level)) or "")
        c.deaths:SetText(any and died > 0 and ("|T" .. DEATH_SKULL .. ":12|t " .. died) or "")
    end
end

---------------------------------------------------------------------------
-- What's new: a strip under the top card with the gold edge, a segment for
-- each new thing. A segment says the thing and, in gold, what a click on it
-- does; nothing is behind a tooltip. Its cross puts it away for this version.
---------------------------------------------------------------------------
local NEWS_H = 60

-- Where a new thing's click goes: the welcome (the dashboard closes for it),
-- or a page.
local function NewsGo(target)
    if target == "welcome" then
        if not (ns.Setup and ns.Setup.Open) then return end
        Window.Toggle()
        return ns.Setup.Open()
    end
    Window.Open(target)
end

local function News(page, width, onAway)
    local news = CreateFrame("Frame", nil, page)
    news:SetPoint("TOPLEFT", 0, -(HERO_H + GAP))
    news:SetSize(width, NEWS_H)
    Style.Box(news, 6, "well", "cardLine")
    Style.Edge(news, 6)
    local head = Caps(news, "NEW IN " .. ns.version, "gold")
    head:SetPoint("TOPLEFT", 18, -15)
    local count = Style.Text(news, 12, "muted")
    count:SetPoint("TOPLEFT", 18, -33)
    count:SetText(#NEWS == 1 and "1 thing" or (#NEWS .. " things"))
    -- The heading has the room it needs (a beta's version is long); the
    -- segments share the rest, short of the cross.
    local left = math.max(130, 18 + Style.Wide(head, (#ns.version + 7) * 7) + 18)
    local each = math.floor((width - left - 44) / math.max(1, #NEWS))
    for i, item in ipairs(NEWS) do
        local b = CreateFrame("Button", nil, news)
        b:SetSize(each, NEWS_H)
        b:SetPoint("TOPLEFT", left + (i - 1) * each, 0)
        Style.Rule(b, "LEFT", "line")
        b.title = Style.Text(b, 13, "text", nil, true)
        b.title:SetPoint("TOPLEFT", 16, -14)
        b.title:SetWidth(each - 32)
        b.title:SetWordWrap(false)
        b.title:SetText(item[1])
        b.action = Style.Text(b, 12, "gold", nil, true)
        b.action:SetPoint("TOPLEFT", 16, -33)
        b.action:SetWidth(each - 32)
        b.action:SetWordWrap(false)
        b.action:SetText(item[2])
        b.target = item[3]
        b:SetScript("OnClick", Guard(function() NewsGo(item[3]) end))
        Style.Hover(b)
    end
    Style.CloseButton(news, 32, function()
        ns.db.newsSeen = ns.version
        onAway()
    end):SetPoint("RIGHT", -6, 0)
    return news
end

---------------------------------------------------------------------------
-- RAID NIGHT, in your build's place at the last level: Endgame's card folded for Home. How many to get and
-- what they cost, FOR ONE NIGHT / GET / COSTS with a line for each one short, what you have enough of as
-- dimmed pictures, and whether it's on your shopping list; the nights and Simple or Max DPS at its heading's
-- right. Its lines and prices are the Endgame card's own (RaidNight.Lines, EndgameNightCost). With nothing
-- short it says so in one line. A click opens Endgame, where it's changed.
---------------------------------------------------------------------------
-- The items a card drew without a name (the game hadn't sent them yet): asked of the game after the paint,
-- and Home paints again when they're in. Each is waited for once a session, so one the game never sends
-- doesn't keep Home painting.
local unnamed, waitedFor = {}, {}
local function Unnamed(id)
    if id and not waitedFor[id] then unnamed[#unnamed + 1] = id end
end

-- A line, and one whose name takes two; the GET and COSTS columns' widths; the most pictures of what you
-- have enough of.
local NIGHT = { row = 30, tall = 46, get = 40, cost = 72, enough = 10 }

local function RaidCard(parent, width, height)
    local c = PageCard(parent, "endgame", "RAID NIGHT", "endgame", width, height)
    local inner = width - PAD * 2
    local nameW = inner - 28 - NIGHT.get - 6 - NIGHT.cost
    -- "4 to get" with the total at its right, or the one line that says nothing is short.
    c.get = Style.Text(c, 15, "text")
    c.get:SetPoint("TOPLEFT", PAD, -46)
    c.get:SetWordWrap(false)
    c.total = Style.Text(c, 15, "text", nil, true)
    c.total:SetPoint("TOPRIGHT", -PAD, -46)
    c.total:SetJustifyH("RIGHT")
    c.heads = { Caps(c, "FOR ONE NIGHT", "muted"), Caps(c, "GET", "muted"), Caps(c, "COSTS", "muted") }
    c.heads[1]:SetPoint("TOPLEFT", PAD, -80)
    c.heads[2]:SetPoint("TOP", c, "TOPRIGHT", -(PAD + NIGHT.cost + 6 + NIGHT.get / 2), -80)
    c.heads[3]:SetPoint("TOPRIGHT", -PAD, -80)
    -- A line each one short, made as it's first shown: its picture, its name (on two lines where one won't hold
    -- it), how many to get and what that costs.
    c.rows = {}
    local function Row(i)
        if c.rows[i] then return c.rows[i] end
        local r = CreateFrame("Frame", nil, c)
        r:SetWidth(inner)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT")
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = Style.Text(r, 13, "text")
        r.name:SetPoint("LEFT", 28, 0)
        r.name:SetJustifyH("LEFT")
        r.get = Style.Text(r, 13, "text")
        r.get:SetPoint("CENTER", r, "RIGHT", -(NIGHT.cost + 6 + NIGHT.get / 2), 0)
        r.cost = Style.Text(r, 12, "text")
        r.cost:SetPoint("RIGHT")
        r.cost:SetJustifyH("RIGHT")
        r.cost:SetWidth(NIGHT.cost)
        r.cost:SetWordWrap(false)
        c.rows[i] = r
        return r
    end
    c.more = Style.Text(c, 12, "muted")
    c.enoughLabel = Style.Text(c, 12, "muted")
    c.enoughLabel:SetText("You have enough of")
    c.enough = {}
    local function Enough(i)
        if c.enough[i] then return c.enough[i] end
        local t = c:CreateTexture(nil, "ARTWORK")
        t:SetSize(18, 18)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:SetAlpha(0.45)
        c.enough[i] = t
        return t
    end
    c.enoughMore = Style.Text(c, 12, "muted")
    -- At its foot, whether it's on your shopping list.
    c.footRule = c:CreateTexture(nil, "ARTWORK")
    c.footRule:SetColorTexture(Style.Color("line"))
    c.footRule:SetHeight(1)
    c.footRule:SetPoint("BOTTOMLEFT", PAD, 44)
    c.footRule:SetPoint("BOTTOMRIGHT", -PAD, 44)
    c.tick = c:CreateTexture(nil, "ARTWORK")
    c.tick:SetTexture(CHECK_YES)
    c.tick:SetSize(14, 14)
    c.tick:SetPoint("BOTTOMLEFT", PAD, 15)
    c.listed = Style.Text(c, 12, "text")

    -- At `y` from the card's top.
    local function At(region, x, y)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", PAD + x, -y)
    end
    return c, function()
        local RN = ns.RaidNight
        local high = c.high or height
        local spec, list
        if RN then spec, list = RN.Spec() end
        local saved = RN and RN.Saved()
        local lines = list and RN.Lines() or {}
        local short, full = {}, {}
        for _, line in ipairs(lines) do
            if line.short > 0 then short[#short + 1] = line else full[#full + 1] = line end
        end
        local open = list ~= nil and #lines > 0
        c.empty:SetText(not RN and "" or (not list and "WoWSims has no raid consumables for your spec yet.")
            or (#lines == 0 and "You've taken every line off. Endgame puts them back.") or "")
        c.note:SetText(open and ("%d night%s \194\183 %s"):format(saved.nights, saved.nights == 1 and "" or "s", saved.max and (RN.MaxWords and RN.MaxWords(spec) or "Max DPS") or "Simple") or "")
        -- The shopping list's line at its foot, where the card has room for it under the count.
        local foot = open and high >= 120
        c.get:SetShown(open)
        c.footRule:SetShown(foot)
        c.listed:SetShown(foot)
        c.total:SetShown(open and #short > 0)

        -- The lines short, as many as fit over the foot, then "and N more" where that fits; what you have
        -- enough of only in the room they leave. The count and the total are all of them.
        local toGet, total, unpriced, shown = 0, 0, 0, 0
        local y = 98
        local bottom = foot and high - 50 or high - 8
        for i, line in ipairs(short) do
            toGet = toGet + line.short
            local words, cost = ns.EndgameNightCost(line)
            -- Each cost as its line writes it, then added, as Endgame's total is.
            if cost then total = total + ns.EndgameNightRounded(cost) else unpriced = unpriced + 1 end
            if shown == i - 1 then
                local r = Row(i)
                local name = ns.EndgameItemName(line.item)
                if not name then Unnamed(line.item); name = "..." end
                r.name:SetWidth(0)
                r.name:SetText(name)
                local two = Style.Wide(r.name, #name * 7) > nameW
                r.name:SetWidth(nameW)
                r.name:SetWordWrap(two)
                local h = two and NIGHT.tall or NIGHT.row
                if y + h + (i < #short and 22 or 0) <= bottom then
                    r:SetHeight(h)
                    r.icon:SetTexture(Compat.ItemIcon(line.item))
                    r.get:SetText(line.short)
                    r.cost:SetText(words)
                    At(r, 0, y)
                    r:Show()
                    shown, y = i, y + h
                end
            end
        end
        for i = shown + 1, #c.rows do c.rows[i]:Hide() end
        local more = open and shown < #short and y + 22 <= bottom
        c.more:SetShown(more)
        if more then
            c.more:SetText(("and %d more"):format(#short - shown))
            At(c.more, 0, y + 4)
            y = y + 22
        end
        -- The columns' heads only over lines: a card too short for one has the count and the total alone.
        local heads = open and (shown > 0 or more)
        for _, head in ipairs(c.heads) do head:SetShown(heads) end
        local nights = saved and saved.nights or 1
        if #short > 0 then
            c.get:SetText(("%s%d|r to get"):format(Style.Tint("gold"), toGet))
            c.total:SetText(total > 0 and Compat.Money(total) or (unpriced > 0 and (Style.Tint("muted") .. "not priced|r")) or "")
            c.heads[1]:SetText(nights == 1 and "FOR ONE NIGHT" or ("FOR %d NIGHTS"):format(nights))
        else
            c.get:SetText(nights == 1 and "You hold all of it for one night" or ("You hold all of it for %d nights"):format(nights))
        end
        if not heads then y = 80 end

        -- What you have enough of, where there's room: as many pictures as fit after the words, then "+N".
        local enough = open and #full > 0 and y + 30 <= bottom
        c.enoughLabel:SetShown(enough)
        local start = math.floor(Style.Wide(c.enoughLabel, 112) + 10)
        local fits = enough and math.max(1, math.min(NIGHT.enough, math.floor((inner - start - 28) / 22))) or 0
        local pictures = math.min(#full, fits)
        for i = 1, pictures do
            local t = Enough(i)
            t:SetTexture(Compat.ItemIcon(full[i].item))
            At(t, start + (i - 1) * 22, y + 8)
            t:Show()
        end
        for i = pictures + 1, #c.enough do c.enough[i]:Hide() end
        c.enoughMore:SetShown(enough and #full > pictures)
        if enough then
            At(c.enoughLabel, 0, y + 11)
            c.enoughMore:SetText(("+%d"):format(#full - pictures))
            At(c.enoughMore, start + pictures * 22, y + 11)
        end

        local listed = foot and RN.Listed()
        c.tick:SetShown(listed)
        c.listed:SetText(listed and "On your shopping list" or "Not on your shopping list")
        c.listed:SetTextColor(Style.Color(listed and "text" or "muted"))
        c.listed:ClearAllPoints()
        c.listed:SetPoint("BOTTOMLEFT", PAD + (listed and 20 or 0), 16)
    end
end

---------------------------------------------------------------------------
-- RUN NEXT: the dungeon the Gear plan's Run next sends you to for your upgrades,
-- its levels, the best of them there (its picture, name and +N%) and how many
-- more; then the next two dungeons with how many each holds for you; your empty
-- slots in red at the foot. A click opens the Gear plan on Run next; a
-- dungeon's name opens it in the Dungeon guide. At the last level it reads
-- the At 60 plan for your set, and a click opens At 60.
---------------------------------------------------------------------------
-- The Dungeon guide on a dungeon, its bosses and loot.
local function OpenDungeon(d)
    if not (d and ns.Dungeons) then return Window.Open("dungeons") end
    ns.Dungeons.want, ns.Dungeons.wantTab = d, "bosses"
    Window.Open("dungeons")
end

-- Words that open a dungeon in the guide: lit under the pointer.
local function DungeonLink(parent, size, bold)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, size, "text", nil, bold)
    b.text:SetPoint("LEFT")
    b.text:SetWordWrap(false)
    b:SetHeight(size + 6)
    b:SetScript("OnClick", Guard(function(self) OpenDungeon(self.dungeon) end))
    b:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("goldHover")) end))
    b:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("text")) end))
    function b:Say(words, d, room)
        self.dungeon = d
        self.text:SetWidth(0)
        self.text:SetText(words)
        local w = math.min(Style.Wide(self.text, #words * 8), room)
        self.text:SetWidth(w)
        self:SetWidth(w)
    end
    return b
end

-- A piece line of RUN NEXT, and a dungeon line under THEN.
local PIECE_ROW, ALSO_ROW, PIECES_MOST = 30, 26, 4

local function RunCard(parent, width)
    local c = PageCard(parent, "gear", "RUN NEXT", "dungeons", width, LOW_H)
    c:SetScript("OnClick", Guard(function()
        -- At 60, on At 60; below it, on Near your level's Run next, whatever was shown last.
        if ns.Gear and c.at60 then
            ns.Gear.openAt60, ns.Gear.openNear = true, nil
        elseif ns.Gear then
            ns.Gear.openAt60, ns.Gear.openNear, ns.Gear.openPlace = nil, true, false
        end
        Window.Open("gear")
    end))
    c.name = DungeonLink(c, 17, true)
    c.name:SetPoint("TOPLEFT", PAD, -42)
    c.levels = Style.Text(c, 13, "muted")
    c.levels:SetPoint("LEFT", c.name, "RIGHT", 10, 0)
    -- "3 pieces · 67% a run": the run's odds as the Gear plan's Run next works them out (Goal.Runs).
    c.odds = Style.Text(c, 12, "muted")
    c.odds:SetPoint("TOPRIGHT", -PAD, -46)
    c.odds:SetJustifyH("RIGHT")
    c.odds:SetWordWrap(false)
    -- A line a piece: its picture, its name in its quality's colour, what it adds, its boss, and the chance
    -- a run brings it. A click opens the Gear plan on its place.
    c.pieces = {}
    local function Line(i)
        if c.pieces[i] then return c.pieces[i] end
        local l = CreateFrame("Button", nil, c)
        l:SetHeight(PIECE_ROW - 4)
        l.icon = GameIcon(l, 24, "window")
        l.icon:SetPoint("LEFT")
        l.name = Style.Text(l, 13, "text")
        l.name:SetPoint("LEFT", 34, 0)
        l.name:SetWordWrap(false)
        l.gain = Style.Text(l, 13, "green", nil, true)
        l.gain:SetPoint("LEFT", l.name, "RIGHT", 8, 0)
        l.boss = Style.Text(l, 12, "muted")
        l.boss:SetPoint("LEFT", l.gain, "RIGHT", 8, 0)
        l.boss:SetWordWrap(false)
        l.chance = Style.Text(l, 12, "text")
        l.chance:SetPoint("RIGHT")
        l.chance:SetJustifyH("RIGHT")
        l:SetScript("OnClick", Guard(function(self)
            if not ns.Gear then return end
            -- At 60, At 60 on the piece's place; below it, Near your level on it.
            if c.at60 then
                ns.Gear.openAt60, ns.Gear.openNear = self.place or true, nil
            else
                ns.Gear.openAt60, ns.Gear.openNear, ns.Gear.openPlace = nil, true, self.place
            end
            Window.Open("gear")
        end))
        l:SetScript("OnEnter", Guard(function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetItemByID(self.item)
            if self.sims then GameTooltip:AddLine("WoWSims tested this piece in full. Stat weights can't measure what it does.", Style.Color("muted")) end
            GameTooltip:Show()
        end))
        l:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        Style.Hover(l)
        c.pieces[i] = l
        return l
    end
    c.rule = c:CreateTexture(nil, "ARTWORK")
    c.rule:SetColorTexture(Style.Color("line"))
    c.rule:SetHeight(1)
    c.alsoHead = Caps(c, "THEN", "muted")
    c.also = {}
    for i = 1, 2 do
        local a = { name = DungeonLink(c, 13, false), levels = Style.Text(c, 12, "muted"), count = Style.Text(c, 12, "text") }
        a.levels:SetPoint("LEFT", a.name, "RIGHT", 8, 0)
        a.count:SetJustifyH("RIGHT")
        c.also[i] = a
    end
    c.emptySign = Sign(c, "red", "outline")
    c.emptySign:SetPoint("BOTTOMLEFT", PAD, 16)
    c.emptyText = Style.Text(c, 12, "red")
    c.emptyText:SetPoint("LEFT", c.emptySign, "RIGHT", 6, 0)

    -- "3 pieces", "1 piece".
    local function Pieces(n) return n == 1 and "1 piece" or (n .. " pieces") end
    -- What a piece adds, and whether it's WoWSims' pick: below 60 its row's own share. At 60, At 60's for it as
    -- the Gear plan last worked it out (Today.KeptRow), "sims' pick" for WoWSims' own piece the weights can't
    -- rank, and nothing where At 60 hasn't worked it out yet. Nor on a set of yours that didn't start from one of
    -- WoWSims' builds (started empty, or from a Wowhead link): its pieces aren't WoWSims' picks, whatever it shares.
    local function Gain(p, at60)
        local G = ns.Gear
        if not at60 then return G.ShareText and G.ShareText(p.row.share) or "", false end
        local kept, set = Today.KeptRow(p.row.equip, p.row.goal.id)
        -- At 60's own where it's worked out, else the summary's (the same measure, worked out without it).
        local share = G.ShareText and G.ShareText(kept and kept.share or p.row.share)
        if share then return share, false end
        local sims = not (set and set.own and not set.from)
        if sims and kept and not kept.estimate and kept.base and kept.base.id == p.row.goal.id then return "sims' pick", true end
        return "", false
    end

    return c, function()
        -- At the last level with a set, its runs as the At 60 plan has them (Today.Goal); else the Gear
        -- plan's Run next for your level.
        local s = AtCap() and Today.Goal() or nil
        local result, checking
        if s then
            result = { runs = s.runs or {} }
        else
            result, checking = Today.Runs()
        end
        c.at60 = s ~= nil
        -- Set pieces whose stats the game hasn't sent: their worth orders the runs, so Home paints again then.
        for _, id in ipairs(s and s.waitingIds or {}) do Unnamed(id) end
        local runs = result and result.runs or {}
        local run = runs[1]
        -- Still checking: looked at again in a couple of seconds while Home shows, as the Gear plan does, once
        -- at a time; it stops when nothing is waited on.
        if checking and not c.again and Compat.After then
            c.again = true
            Compat.After(2.5, function()
                c.again = false
                if Window.IsOpen("home") then Window.Refresh() end
            end)
        end
        if s then
            c.empty:SetText((s.empty and "Choose your set's pieces in the Gear plan.")
                or ((s.of or 0) > 0 and (s.at or 0) >= s.of and "Your set is done.")
                or (not run and "Nothing left for your set in dungeons.") or "")
        else
            c.empty:SetText((not ns.Gear or not ns.Gear.running) and "Gear plan is off. Turn it on in Settings."
                or (checking and "Checking your gear plan...") or (not run and "Nothing to chase in dungeons at your level.") or "")
        end
        for _, region in ipairs({ c.name, c.levels, c.odds }) do region:SetShown(run ~= nil) end
        c.note:SetText(run and (s and "for your set" or ("for level %d"):format(UnitLevel("player") or 1)) or "")
        local room = width - PAD * 2
        local slots = Today.Slots()
        local empty = Today.Gear()
        local some = slots ~= nil and (empty or 0) > 0
        -- The lowest any line may reach: over the empty slots' line where it shows.
        local bottom = (c.high or LOW_H) - (some and 40 or 14)
        local y, shown = 74, 0
        if run then
            local d = run.dungeon
            c.levels:SetText(d and d.level and (Today.DungeonLevels(d)) or "")
            c.odds:SetText(Pieces(#run.pieces) .. " \194\183 " .. (run.any and ("%d%% a run"):format(math.max(1, math.floor(run.any * 100 + 0.5))) or "chance not known yet"))
            c.name:Say(run.name, d, room - Style.Wide(c.levels, 70) - 10 - Style.Wide(c.odds, 120) - 12)
            for i, p in ipairs(run.pieces) do
                if i > PIECES_MOST or y + PIECE_ROW > bottom then break end
                local l = Line(i)
                local id = p.row.goal.id
                local name, quality
                if ns.Gear.ItemInfo then
                    local n, _, q = ns.Gear.ItemInfo(id)
                    name, quality = n, q
                end
                if not name then Unnamed(id) end
                l.item, l.place = id, p.row.equip
                l.icon:Set(Compat.ItemIcon and Compat.ItemIcon(id) or nil)
                local hex = Style.Quality(quality or 1)
                for _, edge in ipairs(l.icon.edges) do edge:SetColorTexture(Parts(hex)) end
                l.name:SetText(name and ("|cff%s%s|r"):format(hex, name) or (p.row.label .. " upgrade"))
                local gain, sims = Gain(p, s ~= nil)
                l.gain:SetText(gain)
                l.gain:SetTextColor(Style.Color(sims and "muted" or "green"))
                l.sims = sims
                l.boss:SetText(p.boss or "")
                l.chance:SetText(p.chance and ("%d%%"):format(math.max(1, math.floor(p.chance + 0.5))) or "")
                -- The name whole where it can be; the boss gives way first.
                local after = 34 + Style.Wide(l.gain, 40) + 8 + Style.Wide(l.chance, 30) + 12
                l.name:SetWidth(0)
                l.name:SetWidth(math.min(Style.Wide(l.name, 160), room - after))
                l.boss:SetWidth(math.max(1, room - after - l.name:GetWidth() - 8))
                l.boss:SetShown(room - after - l.name:GetWidth() - 8 >= Style.Wide(l.boss, 60))
                l:SetWidth(room)
                l:ClearAllPoints()
                l:SetPoint("TOPLEFT", PAD, -y)
                l:Show()
                y, shown = y + PIECE_ROW, i
            end
        end
        for i = shown + 1, #c.pieces do c.pieces[i]:Hide() end
        -- THEN: the next two dungeons, where the card has room for them.
        local also = 0
        local top = y + 8
        for i, a in ipairs(c.also) do
            local r = runs[i + 1]
            local fits = r ~= nil and top + 26 + (i - 1) * ALSO_ROW + NAME_LINE <= bottom
            for _, region in ipairs({ a.name, a.levels, a.count }) do region:SetShown(fits) end
            if fits then
                also = i
                a.levels:SetText(r.dungeon and r.dungeon.level and (Today.DungeonLevels(r.dungeon)) or "")
                a.count:SetText(Pieces(#r.pieces))
                a.name:Say(r.name, r.dungeon, room - Style.Wide(a.count, 80) - Style.Wide(a.levels, 70) - 26)
                a.name:ClearAllPoints()
                a.name:SetPoint("TOPLEFT", PAD, -(top + 26 + (i - 1) * ALSO_ROW))
                a.count:ClearAllPoints()
                a.count:SetPoint("TOPRIGHT", -PAD, -(top + 30 + (i - 1) * ALSO_ROW))
            end
        end
        c.rule:SetShown(also > 0)
        c.alsoHead:SetShown(also > 0)
        c.rule:ClearAllPoints()
        c.rule:SetPoint("TOPLEFT", PAD, -top)
        c.rule:SetPoint("TOPRIGHT", -PAD, -top)
        c.alsoHead:ClearAllPoints()
        c.alsoHead:SetPoint("TOPLEFT", PAD, -(top + 6))
        c.emptySign:SetShown(some)
        c.emptyText:SetText(some and (empty .. " empty") or "")
    end
end
---------------------------------------------------------------------------
-- More for today, folded into a strip at Home's foot in New in's shape: a
-- segment each, its page's tile and name over a picture and a number (the
-- profession bars, the Journal's last twelve levels as a tiny chart, how many
-- guildmates are on, how many of today's games are left to play), and a gold
-- arrow at the right. A segment opens the side sheet with its card at the top;
-- the arrow opens it in order. Returns the strip and its paint.
---------------------------------------------------------------------------
local MORE = {
    { key = "gear", label = "Gear", icon = "gear", make = GearCard },
    { key = "dungeons", label = "Dungeons", icon = "dungeons", make = DungeonsCard },
    { key = "professions", label = "Professions", icon = "professions", make = ProfessionsCard },
    { key = "journal", label = "Journal", icon = "journal", make = JournalCard },
    { key = "guild", label = "Guild", icon = "guild", make = GuildCard },
    { key = "games", label = "Games", icon = "games", make = GamesCard },
}
local CHART_MOST, CHART_W, CHART_GAP, CHART_H = 12, 4, 2, 14

local function Strip(page, width, open)
    local strip = CreateFrame("Frame", nil, page)
    strip:SetSize(width, STRIP_H)
    Style.Box(strip, 6, "well", "cardLine")
    -- Six segments take the whole width: the sheet's own heading names them together.
    local LEFT, ARROW = 0, 48
    local each = math.floor((width - LEFT - ARROW) / #MORE)
    local seg = {}
    for i, part in ipairs(MORE) do
        local b = CreateFrame("Button", nil, strip)
        b:SetSize(each, STRIP_H)
        b:SetPoint("TOPLEFT", LEFT + (i - 1) * each, 0)
        if i > 1 then Style.Rule(b, "LEFT", "line") end
        local tile = b:CreateTexture(nil, "ARTWORK")
        tile:SetTexture(OWN .. part.icon)
        tile:SetSize(22, 22)
        tile:SetPoint("LEFT", 16, 0)
        b.title = Style.Text(b, 13, "text", nil, true)
        b.title:SetPoint("TOPLEFT", 48, -13)
        b.title:SetText(part.label)
        b.say = Style.Text(b, 12, "text")
        b.say:SetWordWrap(false)
        b.plan = part.key
        b:SetScript("OnClick", Guard(function() open(part.key) end))
        Style.Hover(b)
        seg[part.key] = b
    end
    -- Gear: its empty slots in red with their sign.
    local gear = seg.gear
    gear.sign = Sign(gear, "red", "outline")
    gear.sign:SetPoint("TOPLEFT", 48, -38)
    -- Professions: a bar each, no words.
    local prof = seg.professions
    prof.bars = {}
    for j = 1, PROF_MOST do
        local m = Meter(prof)
        m:SetWidth(28)
        m:SetHeight(4)
        m:SetPoint("TOPLEFT", 48 + (j - 1) * 34, -39)
        prof.bars[j] = m
    end
    -- The Journal: a bar a level, as tall as its time, this one gold.
    local journal = seg.journal
    journal.bars = {}
    for j = 1, CHART_MOST do
        local t = journal:CreateTexture(nil, "ARTWORK")
        t:SetWidth(CHART_W)
        t:SetPoint("BOTTOMLEFT", journal, "TOPLEFT", 48 + (j - 1) * (CHART_W + CHART_GAP), -48)
        journal.bars[j] = t
    end
    -- The guild: a green dot, and how many are on.
    local guild = seg.guild
    guild.dot = Style.Dot(guild, 9)
    guild.dot:Paint("green")
    guild.dot:SetPoint("LEFT", guild, "TOPLEFT", 48, -41)
    -- The arrow: the sheet in order.
    local arrow = CreateFrame("Button", nil, strip)
    arrow:SetSize(ARROW, STRIP_H)
    arrow:SetPoint("TOPRIGHT")
    Style.Rule(arrow, "LEFT", "line")
    arrow.text = Style.Text(arrow, 20, "gold", nil, true)
    arrow.text:SetPoint("CENTER", 0, 1)
    arrow.text:SetText("\226\128\185")
    arrow:SetScript("OnClick", Guard(function() open(nil) end))
    arrow:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("goldHover")) end))
    arrow:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    strip.arrow, strip.seg = arrow, seg

    -- A segment's words: what it says, in its colour, after `x` from its left.
    local function Say(b, words, colorKey, x)
        b.say:SetText(words)
        b.say:SetTextColor(Style.Color(colorKey))
        b.say:ClearAllPoints()
        b.say:SetPoint("LEFT", b, "TOPLEFT", x, -41)
        b.say:SetShown(words ~= "")
    end

    return strip, function()
        -- Gear and Dungeons in their cards' own words.
        local slots = Today.Slots()
        local empty = Today.Gear()
        local some = slots ~= nil and (empty or 0) > 0
        gear.sign:SetShown(some)
        Say(gear, some and (empty .. " empty") or (slots and "Every slot filled" or "Turned off"), some and "red" or "muted", some and 48 + 14 or 48)
        local fits = Today.Dungeons()
        Say(seg.dungeons, not fits and "Turned off" or (#fits > 0 and (#fits .. " for your level") or "None for your level"),
            fits and #fits > 0 and "text" or "muted", 48)
        local P = ns.Professions
        local mine = P and (P.Cards and P.Cards() or P.Mine()) or {}
        -- Up to three, a bar 28 wide and 34 apart; four or five share the segment's room after its tile.
        local step = math.min(34, math.floor((each - 48 - 10 + 6) / math.max(1, math.min(#mine, PROF_MOST))))
        for j, m in ipairs(prof.bars) do
            local p = mine[j]
            m:SetShown(p ~= nil)
            if p then
                m:ClearAllPoints()
                m:SetPoint("TOPLEFT", 48 + (j - 1) * step, -39)
                m:SetWidth(step - 6)
                m:Set(p.cap > 0 and p.skill / p.cap or 0, step - 6)
            end
        end
        Say(prof, #mine == 0 and "None yet" or "", "muted", 48)
        local rows = Today.Levels(CHART_MOST)
        local top = 0
        for _, row in ipairs(rows or {}) do top = math.max(top, row.seconds) end
        for j, t in ipairs(journal.bars) do
            local row = top > 0 and rows[j] or nil
            t:SetShown(row ~= nil)
            if row then
                t:SetHeight(math.max(2, CHART_H * row.seconds / top))
                t:SetColorTexture(Style.Color(j == #rows and "gold" or "lineStrong"))
            end
        end
        Say(journal, top > 0 and "" or (rows and "Nothing yet" or "Turned off"), "muted", 48)
        -- The guild card's own count, in its words.
        local mates = Today.Guildmates()
        local on = mates ~= nil and #mates > 0
        -- Orders waiting on you come first, in gold: the one to-do the guild card has.
        local orders = Today.Orders()
        local forYou = orders and orders.you or 0
        guild.dot:SetShown(on and forYou == 0)
        if forYou > 0 then
            Say(guild, forYou .. " for you", "gold", 48)
        else
            Say(guild, not mates and "Not in a guild" or (on and (#mates .. " online") or "nobody else online"), on and "green" or "muted", on and 48 + 14 or 48)
        end
        -- Today's games not played yet, gold while any wait on you.
        local tiles, left = Today.GameTiles(), #Today.Games()
        Say(seg.games, #tiles == 0 and "Turned off" or (left > 0 and (left .. " to play") or "All played"),
            left > 0 and "gold" or "muted", 48)
    end
end

---------------------------------------------------------------------------
-- The page: the top card, what's new, Ready now, YOUR PLANS (your build, your
-- gear and the dungeons), and the strip of more for today at its foot, which
-- opens its cards in a side sheet over the page's right. It has the whole
-- width of the dashboard.
---------------------------------------------------------------------------
local Home = {}
ns.Home = Home

Window.Page("home", function(page)
    local width = Window.fullWidth
    local paints = {}
    paints[#paints + 1] = Hero(page, width)

    local ready, paintReady, readyHead = ReadyCards(page, width)

    local plansHead = Caps(page, "YOUR PLANS")
    local plans = CreateFrame("Frame", nil, page)
    plans:SetWidth(width)
    -- Your build, narrow, and RUN NEXT the rest of the width.
    local lowW = math.floor((width - GAP * 2) / 3)
    local planCards = {}
    local build, paintBuild = BuildCard(plans, lowW, LOW_H)
    build:SetPoint("TOPLEFT")
    local run, paintRun = RunCard(plans, width - lowW - GAP)
    run:SetPoint("TOPLEFT", lowW + GAP, 0)
    planCards[1], planCards[2] = build, run
    -- At the last level RAID NIGHT takes your build's place: made the first time it shows, so a character
    -- below it never has it.
    local raid, paintRaid
    paints[#paints + 1] = function()
        local cap = AtCap()
        if cap and not raid then
            raid, paintRaid = RaidCard(plans, lowW, LOW_H)
            raid:SetPoint("TOPLEFT")
            raid:SetHeight(build.high or LOW_H)
            raid.high = build.high
            planCards[#planCards + 1] = raid
        end
        build:SetShown(not cap)
        if raid then raid:SetShown(cap) end
        if cap then paintRaid() else paintBuild() end
    end
    paints[#paints + 1] = paintRun

    -- The side sheet: its cards are made the first time it opens, and painted only while it's open.
    -- `first` is the card at its top (nil: in order). A card's height there: the professions card's
    -- grows with how many you have.
    local made, first
    local function High(key)
        if key ~= "professions" then return SHEET_H[key] end
        local P = ns.Professions
        local mine = P and (P.Cards and P.Cards() or P.Mine()) or {}
        return SHEET_H.professions + PROF_LINE * math.max(0, math.min(#mine, PROF_MOST) - 3)
    end
    local function Fill(sheet)
        sheet:Title("More for today")
        sheet:Note("A card opens its page.")
        if not made then
            made = {}
            for _, part in ipairs(MORE) do
                local high = SHEET_H[part.key]
                local card, paint = part.make(sheet.body, sheet.bodyWidth, high)
                card:SetHeight(high)
                card.high = high
                made[part.key] = { card = card, paint = paint }
            end
        end
        local order = { first }
        for _, part in ipairs(MORE) do
            if part.key ~= first then order[#order + 1] = part.key end
        end
        local y = 0
        for i, key in ipairs(order) do
            local part = made[key]
            local high = High(key)
            part.card:ClearAllPoints()
            part.card:SetPoint("TOPLEFT", 0, -y)
            part.card:SetHeight(high)
            part.card.high = high
            xpcall(part.paint, ns.Report)
            y = y + high + (i < #order and SHEET_GAP or 0)
        end
        return y
    end
    -- Opens the sheet with `key`'s card at the top; the same again closes it (`keep`: it stays open).
    local function Open(key, keep)
        local open = Style.Sheet.IsOpen("home")
        if open and first == key and not keep then return Style.Sheet.Close() end
        first = key
        if open then return Style.Sheet.Refresh() end
        Style.Sheet.Open(page, SHEET_W, Fill, "home")
    end
    Home.OpenSheet = function(key) Open(key, true) end
    Home.SheetMade = function() return made ~= nil end

    local strip, paintStrip = Strip(page, width, Open)
    paints[#paints + 1] = paintStrip

    -- What you wear or carry changed while Home shows (a piece put on from Ready now): Home is painted
    -- again a frame later, once the Gear plan has heard of it too, so the Equip card goes. Listened for
    -- only while Home is on screen.
    local watch, due = CreateFrame("Frame"), false
    local function Watch(on)
        if on then
            watch:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
            watch:RegisterEvent("BAG_UPDATE_DELAYED")
        else
            watch:UnregisterAllEvents()
        end
    end
    watch:SetScript("OnEvent", Guard(function()
        if due or not Compat.After then return end
        due = true
        Compat.After(0, function()
            due = false
            if Window.IsOpen("home") then Window.Refresh() end
        end)
    end))
    page:HookScript("OnShow", Guard(function() Watch(true) end))
    page:HookScript("OnHide", Guard(function() Watch(false) end))
    Watch(true)

    -- With what's new showing, the sections under it sit a little closer. YOUR PLANS' cards take the
    -- room between Ready now (as tall as its cards are) and the strip at the page's foot.
    local news
    local function Lay()
        local showing = NewsWanted()
        local gap = showing and GAP or 24
        news:SetShown(showing)
        local readyY = HERO_H + (showing and (GAP + NEWS_H) or 0) + gap
        readyHead:ClearAllPoints()
        readyHead:SetPoint("TOPLEFT", 0, -readyY)
        local plansY = readyY + HEAD_H + ready:GetHeight() + gap
        plansHead:ClearAllPoints()
        plansHead:SetPoint("TOPLEFT", 0, -plansY)
        plans:ClearAllPoints()
        plans:SetPoint("TOPLEFT", 0, -(plansY + HEAD_H))
        local stripY = Window.contentHeight - STRIP_H
        strip:ClearAllPoints()
        strip:SetPoint("TOPLEFT", 0, -stripY)
        -- Never over the strip: with Ready now on two rows, YOUR PLANS' cards are shorter and show less.
        local high = math.max(80, stripY - gap - plansY - HEAD_H)
        plans:SetHeight(high)
        for _, card in ipairs(planCards) do
            card:SetHeight(high)
            card.high = high
        end
    end
    news = News(page, width, function() page.Refresh() end)

    page.Refresh = function()
        paintReady()
        Lay()
        for _, paint in ipairs(paints) do xpcall(paint, ns.Report) end
        if Style.Sheet.IsOpen("home") then Style.Sheet.Refresh() end
        if #unnamed > 0 and Compat.ItemsReady then
            local ids = unnamed
            unnamed = {}
            for _, id in ipairs(ids) do waitedFor[id] = true end
            Compat.ItemsReady(ids, function()
                if page:IsVisible() then page.Refresh() end
            end)
        end
    end
end, nil, true)
