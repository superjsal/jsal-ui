-- The Gear plan's goal for the last level: for each slot, the best piece for your spec that a
-- level 60 can get, in two stages (before raids, then raids), which of them you already wear,
-- and where the rest come from, a dungeon's pieces together. It can be asked at any level:
-- everything here is worked out as a level 60 of your class would have it.
local _, ns = ...
local Gear = ns.Gear

local Goal = ns.NewModule("geargoal", {
    title = "Gear goal for 60",
    note = "An At 60 tab in the Gear plan: the best piece for each slot at 60, which you wear, and where to get the rest.",
})
ns.GearGoal = Goal
Goal.LEVEL = 60
-- The stages: what's had before raids (dungeons, quests, vendors, crafting), then with raids.
Goal.BEFORE, Goal.RAIDS = 1, 2

function Goal:OnEnable() end
function Goal:OnDisable() end

---------------------------------------------------------------------------
-- Where a piece comes from, as the goal needs it: the bosses that drop it
-- with their chances, and whether that's in the game.
---------------------------------------------------------------------------
-- Raids Wowhead's lists name that the dungeon guide doesn't have: their pieces aren't to be
-- had, so they're no goal. One the guide gains (the game's own tables put it there) counts
-- from then on.
local NOT_YET = { ["Naxxramas"] = true, ["Ahn'Qiraj"] = true, ["Ruins of Ahn'Qiraj"] = true }

-- The dungeon guide's dungeons by name.
local guide
local function Guide()
    if guide and guide.data == ns.DungeonData then return guide.by end
    local by = {}
    guide = { data = ns.DungeonData, by = by }
    for _, d in ipairs(ns.DungeonData or {}) do by[d.name] = d end
    return by
end

-- Every boss in the guide that drops an item: { boss, name (the dungeon's), dungeon, chance, raid, encounter }, and
-- each dungeon a piece drops all over, as { name, dungeon, raid } with no boss.
local drops
local function Drops()
    if drops and drops.loot == ns.DungeonLoot and drops.data == ns.DungeonData then return drops.by end
    local by = {}
    drops = { loot = ns.DungeonLoot, data = ns.DungeonData, by = by }
    for _, d in ipairs(ns.DungeonData or {}) do
        for _, b in ipairs(d.bosses or {}) do
            for _, drop in ipairs(ns.DungeonLoot and ns.DungeonLoot[b[1]] or {}) do
                local list = by[drop[1]] or {}
                by[drop[1]] = list
                list[#list + 1] = { boss = b[3] or b[2], name = d.name, dungeon = d, chance = drop[2], raid = d.raid and true or false,
                                    encounter = b[1] }
            end
        end
        -- A piece that drops all over the dungeon: the dungeon, with no boss and no chance.
        for _, id in ipairs(ns.DungeonTrash and ns.DungeonTrash[d.id] or {}) do
            local list = by[id] or {}
            by[id] = list
            list[#list + 1] = { name = d.name, dungeon = d, raid = d.raid and true or false }
        end
    end
    return by
end

-- The crafts that bind when made (ProfessionData's `bound`), by the item, each with the professions
-- that make it as their skill line IDs ("197", or "164,197"): only a character of one of those can
-- wear it. Read once. The marks come from ProfessionData's own table where Professions.lua has
-- unpacked it, else from the packed string it ships in (Professions.lua's Unpack reads it the same
-- way), the marks alone: the vendor prices packed with them stay packed until a road counts sales.
local madeLines
local function MadeLines(id)
    local data = ns.ProfessionData
    if not (madeLines and madeLines.data == data) then
        madeLines = { data = data, by = {} }
        local bound = data and rawget(data, "bound")
        if not bound then
            bound = {}
            local packed, item = data and rawget(data, "sellsPacked"), 0
            for step, _, mark in (type(packed) == "string" and packed or ""):gmatch("(%w+)%.?(%w*)(!?)") do
                item = item + tonumber(step, 36)
                if mark ~= "" then bound[item] = true end
            end
        end
        for line, source in pairs(data or {}) do
            if type(line) == "number" and type(source) == "table" and type(source.recipes) == "table" then
                for _, r in ipairs(source.recipes) do
                    local item = r[6]
                    if item and bound[item] then
                        local had = madeLines.by[item]
                        madeLines.by[item] = had and (had .. "," .. line) or tostring(line)
                    end
                end
            end
        end
    end
    return madeLines.by[id]
end

-- A craft that binds when made: { line, name, skill } of the profession that makes it (the lowest
-- skill line ID where several do) and the skill its recipe is learned at; nil for anything else.
local madeInfo = {}
function Goal.MadeOnly(id)
    local lines = id and MadeLines(id)
    if not lines then return nil end
    local kept = madeInfo[id]
    if kept and kept.lines == lines then return kept end
    local best
    for n in lines:gmatch("%d+") do
        local line = tonumber(n)
        if not best or line < best then best = line end
    end
    local source = ns.ProfessionData[best]
    local info = { lines = lines, line = best, name = source.name }
    for _, r in ipairs(source.recipes) do
        if r[6] == id then info.skill = r[2] break end
    end
    madeInfo[id] = info
    return info
end

-- Whether you can get a piece: not one that asks a standing, a PvP rank, or a profession's skill you don't
-- have now (Gear.OutOfReach: Bloodvine Goggles need Engineering 300), so At 60 never makes it a goal and a set's piece of it is stood in for; and, as
-- far as who makes it goes, anything but a craft that binds when made, which only its maker can wear,
-- so only a character with a profession that makes it (by its skill line ID, never its name) can get
-- it. One that also drops, or comes another way, is anyone's; one that waits for a raid only for what
-- it's made of (GearData's kind Raid: its run is `byRoad`) is still its maker's alone. Never one had during a
-- holiday alone (the Winter Veil hats): it can't be gone after the rest of the year.
function Goal.CanGet(e)
    if Gear.OutOfReach and Gear.OutOfReach(e) then return false end
    if Gear.Holiday and Gear.Holiday(e.id) then return false end
    local lines = MadeLines(e.id)
    if not lines then return true end
    local from = Goal.From(e)
    if from.kind ~= "crafted" and not from.byRoad then return true end
    local P = ns.Professions
    if not (P and P.Mine) then return false end
    local ok, mine = pcall(P.Mine)
    for _, p in ipairs(ok and mine or {}) do
        if p.line and ("," .. lines .. ","):find("," .. p.line .. ",", 1, true) then return true end
    end
    return false
end

-- An item's source: `kind` is "run" (a dungeon or raid), "crafted", "quest", "vendor", "zone",
-- "world" or "unknown"; `runs` the places it drops in a run; `text` how the others read
-- ("Crafted, Leatherworking"); `notYet` for a piece of a raid that isn't in the game, kind "raid", which reads its
-- raid ("Raid · Ruins of Ahn'Qiraj": WoWSims' set may keep one, and the plan says where it is from); `bound` for
-- a craft that binds when made, whose text says whose it is ("Crafted, Tailoring 295 only", as
-- profession gear says it); `byRoad` for a run that's a raid's by another road (GearData's kind Raid),
-- not a drop. Worked out once for an entry and kept on it.
function Goal.From(e)
    if e.from then return e.from end
    local from = { runs = {} }
    for _, d in ipairs(Drops()[e.id] or {}) do from.runs[#from.runs + 1] = d end
    local set = {}
    for _, kind in ipairs(Gear.SourceKinds(e)) do set[kind] = true end
    local place = e.place or ""
    -- A raid's piece by another road (GearData's kind Raid: a token's reward, a craft of what only a raid drops) is
    -- its raid's, where a profession makes it too: Icebane Bracers wait for Naxxramas.
    if #from.runs == 0 and (set.dungeon or set.raid or e.kind == "Raid") then
        -- Named on Wowhead's list alone: "Darkmaster Gandling · Scholomance", or the place.
        local boss, name = place:match("^(.-) · (.*)$")
        name = name or place
        local d = Guide()[name]
        if NOT_YET[name] and not d then
            from.notYet, from.raid = true, name
        else
            from.runs[1] = { boss = boss, name = name, dungeon = d, raid = d and d.raid and true or false }
            from.byRoad = e.kind == "Raid" or nil
        end
    end
    if set.crafted then from.craft = Gear.Source(e):match("^(.-) · Crafted") or "" end
    if #from.runs > 0 then
        from.kind = "run"
    elseif set.crafted then
        from.kind, from.text = "crafted", "Crafted" .. (from.craft ~= "" and (", " .. from.craft) or "")
        local only = Goal.MadeOnly(e.id)
        if only then
            from.bound = true
            from.text = "Crafted, " .. only.name .. (only.skill and (" " .. only.skill) or "") .. " only"
        end
    elseif from.notYet then
        from.kind, from.text = "raid", "Raid · " .. from.raid
    elseif set.quest then
        from.kind, from.text = "quest", "Quest" .. (place ~= "" and (", " .. place) or "")
    elseif set.vendor then
        from.kind, from.text = "vendor", "Vendor" .. (place ~= "" and (", " .. place) or "")
    elseif set.zone then
        from.kind, from.text = "zone", place ~= "" and place or "Drop"
    elseif set.world then
        from.kind, from.text = "world", "World drop"
    elseif set.pvp then
        from.kind, from.text = "pvp", "PvP"
    else
        from.kind, from.text = "unknown", ""
    end
    e.from = from
    return from
end

-- The pieces got by a quest, a vendor or a craft that need a raid first (GearData's `raid`):
-- a raid's quest or trader, a craft of what only drops in a raid. Read once.
local raidOnly
local function RaidOnly(id)
    if not raidOnly then
        raidOnly = {}
        for n in ((ns.GearData and ns.GearData.raid) or ""):gmatch("%d+") do raidOnly[tonumber(n)] = true end
    end
    return raidOnly[id] == true
end

-- A piece of one side's quartermaster in the Barrens and its twin from the other's (GearData's
-- `twins`, "Horde:Alliance"): a WoWSims set's piece your side can't buy is its twin. Read once.
local twinOf
local function Twin(id, side)
    if not twinOf then
        twinOf = { {}, {} }
        for h, a in ((ns.GearData and ns.GearData.twins) or ""):gmatch("(%d+):(%d+)") do
            twinOf[1][tonumber(h)] = tonumber(a)
            twinOf[2][tonumber(a)] = tonumber(h)
        end
    end
    return twinOf[side] and twinOf[side][id] or id
end

-- The side GearData gives a piece (1 Alliance, 2 Horde, 0 both), 0 for one it doesn't list. Read
-- once a piece.
local sideOf = {}
local function SideOf(id)
    local data = ns.GearData
    if sideOf.data ~= data then sideOf = { data = data } end
    local found = sideOf[id]
    if found == nil then
        found = 0
        local key = id .. ","
        for _, line in pairs(data and data.items or {}) do
            local from = 1
            while found == 0 do
                local at = line:find(key, from, true)
                if not at then break end
                -- A whole ID: at the line's start or after a ";", not the end of a longer one.
                if at == 1 or line:byte(at - 1) == 59 then
                    found = tonumber(line:match("^%d+,%d+,%d+,%d+,%-?%d+,(%d+)", at)) or 0
                end
                from = at + 1
            end
            if found ~= 0 then break end
        end
        sideOf[id] = found
    end
    return found
end

-- Whether only the other side can get a piece: a quest or a vendor of theirs.
local function OtherSides(id, side)
    local its = id > 0 and side ~= 0 and SideOf(id) or 0
    return its ~= 0 and its ~= side
end

-- Whether every place a piece drops in a run is a raid: a goal of the raids' stage alone, and no
-- run before raids (Goal.Runs). The near-level plan asks the same (Gear.InRaids), so its best for
-- you is a piece its Run next can send you for.
function Goal.InRaids(e)
    local from = Goal.From(e)
    if from.kind ~= "run" then return false end
    for _, r in ipairs(from.runs) do
        if not r.raid then return false end
    end
    return true
end

-- The first stage a piece can be a goal in, nil for never. A boss the guide lists outside a
-- raid is before raids; one in a raid waits for the raids, and so does a piece that needs a
-- raid first by another road (up to the same item level: past it, it's a raid's still to
-- come). Anything else (a craft, a quest, a vendor, PvP, a drop out in
-- the world) has nothing that says it's in the game, and Wowhead lists pieces of raids still to
-- come, so it counts only up to the item level dungeons give (`ceiling`): above that it's a
-- raid's piece by another road.
function Goal.Stage(e, ceiling)
    local from = Goal.From(e)
    if from.notYet then return nil end
    if RaidOnly(e.id) then return (e.ilvl or 0) <= ceiling and Goal.RAIDS or nil end
    if from.kind == "run" then return Goal.InRaids(e) and Goal.RAIDS or Goal.BEFORE end
    return (e.ilvl or 0) <= ceiling and Goal.BEFORE or nil
end

---------------------------------------------------------------------------
-- The pieces a level 60 of your class could wear, a slot type at a time,
-- read out of GearData's text once and kept.
---------------------------------------------------------------------------
local ROW = "^(%d+),(%d+),(%d+),(%d+),(-?%d+),(%d+),(%d+),(%d+),(%d+),(%d+)$"
local pools = {}
local function Pool(ctx, invType)
    local data = ctx.data
    local line = data.items[invType] or ""
    local kept = pools[invType]
    if kept and kept.key == ctx.key and kept.line == line then return kept end
    kept = { key = ctx.key, line = line, byId = {} }
    pools[invType] = kept
    local bit = ctx.classID and 2 ^ (ctx.classID - 1) or 0
    local level, classFile = Goal.LEVEL, ctx.classFile
    for entry in line:gmatch("[^;]+") do
        local id, req, ilvl, cls, sub, s, reqclass, q, kind, place = entry:match(ROW)
        if id then
            local r, il, rc, c, sb = tonumber(req), tonumber(ilvl), tonumber(reqclass), tonumber(cls), tonumber(sub)
            local at = Gear.LevelOf(r, il)
            -- An off-hand weapon is asked about as a one-hander when a 60 of the class dual
            -- wields: the game's own answer is for the level you are.
            local mine = Gear.ForClass(classFile, level, c, sb, (invType == 22 and ctx.dual) and 13 or invType)
            if r <= level and at >= level - Gear.BELOW and at <= level + Gear.ABOVE
                and (s == "0" or tonumber(s) == ctx.side)
                and (rc == 0 or bit == 0 or math.floor(rc / bit) % 2 == 1)
                and (mine or Gear.CanWear(classFile, level, c, sb)) then
                local e = Gear.Entry(data, id, req, ilvl, invType, q, kind, place)
                e.lighter = not mine and Gear.ARMOR_NAMES[sb] or nil
                -- Profession gear (an engineer's goggles): asked of its tooltip when it's scored.
                e.skilled = kind == "4" and il - math.max(r, 1) >= 12 or nil
                kept[#kept + 1] = e
                kept.byId[e.id] = e
            end
        end
    end
    return kept
end

-- The slot types that fit a slot at 60: a one-hander in the off hand too, for a class that
-- dual wields by then.
local function Types(slot, ctx)
    if slot.key == "off" and ctx.dual then return { 14, 22, 23, 13 } end
    return slot.types
end

-- The highest item level a boss outside a raid drops for your class: what "before raids" goes up to.
local function Ceiling(ctx)
    local top
    for _, slot in ipairs(Gear.SLOTS) do
        for _, invType in ipairs(slot.types) do
            for _, e in ipairs(Pool(ctx, invType)) do
                if (e.ilvl or 0) > (top or 0) then
                    for _, r in ipairs(Goal.From(e).runs) do
                        if r.dungeon and not r.raid then
                            top = e.ilvl
                            break
                        end
                    end
                end
            end
        end
    end
    return top or (Goal.LEVEL + Gear.ABOVE)
end

-- The professions that make an item, as the skill line IDs ("," .. 202 .. ","), from ProfessionData's
-- recipes. Read once.
local makers
local function Makers(id)
    local data = ns.ProfessionData
    if not (makers and makers.data == data) then
        makers = { data = data, by = {} }
        for line, source in pairs(data or {}) do
            if type(line) == "number" and type(source) == "table" and type(source.recipes) == "table" then
                for _, r in ipairs(source.recipes) do
                    local item = r[6]
                    if item then
                        local had = makers.by[item] or ","
                        if not had:find("," .. line .. ",", 1, true) then makers.by[item] = had .. line .. "," end
                    end
                end
            end
        end
    end
    return makers.by[id]
end

-- Whether you have a profession at all: its gear is a goal for you alone. The profession is told by its
-- skill line ID: the lines of the professions that make the piece (`id`) against your professions' lines,
-- so it holds when the game words "Engineering" in another language. A piece no recipe names falls back
-- to the tooltip's `name` against your professions' names, the data's and the game's own.
function Goal.Have(name, id)
    local P = ns.Professions
    if not (name and P and P.Mine) then return false end
    local ok, mine = pcall(P.Mine)
    local lines = id and Makers(id)
    local want = name:lower()
    for _, p in ipairs(ok and mine or {}) do
        if lines then
            if p.line and lines:find("," .. p.line .. ",", 1, true) then return true end
        elseif (p.name and p.name:lower() == want) or (type(p.game) == "string" and p.game:lower() == want) then
            return true
        end
    end
    return false
end

-- An item a goal waits on the game for: counted in ctx.waiting, and kept by its ID with its stage in
-- the table being filled (ctx.owing), so what the stage before raids waits on is told apart from what
-- only the raids' stage does.
local function Owe(ctx, id, stage)
    ctx.waiting = ctx.waiting + 1
    if ctx.owing then ctx.owing[id] = stage or Goal.BEFORE end
end
-- An item the goal has given up waiting for (Gear.GivenUp), kept as owed ones are (ctx.dropping, ID:
-- stage): the page asks for it again now and then, and the goal is worked out again if it comes.
local function Dropped(ctx, id, stage)
    if ctx.dropping then ctx.dropping[id] = stage or Goal.BEFORE end
end

-- One of a slot's pieces with its worth for your spec: { e, id, stats, score, stage, unknown }. nil
-- for one that's no goal up to stage `upTo`, and for one the game hasn't sent yet, which is owed (Owe).
-- A piece the game never sent is given up on, as the slots' own are, and left out.
local function Piece(e, slot, ctx, upTo)
    local stage = Goal.Stage(e, ctx.ceiling)
    if not stage or stage > upTo then return nil end
    local need = false
    if e.skilled then need = Gear.SkillNeed(e.id) end
    if need == nil then
        if Gear.GivenUp(e.id) then Dropped(ctx, e.id, stage) else Owe(ctx, e.id, stage) end
        return nil
    end
    if (need and not Goal.Have(need.name, e.id)) or (e.kind == "Quest" and Gear.RewardTaken(e.id)) then return nil end
    if not Goal.CanGet(e) then return nil end
    local stats = Gear.Stats(e.id)
    if not stats then
        if Gear.GivenUp(e.id) then Dropped(ctx, e.id, stage) else Owe(ctx, e.id, stage) end
        return nil
    end
    -- One the game lists no stats for (Gear.NoStats) is left out, not ranked as worth 0.
    if Gear.NoStats(e.id) then return nil end
    return { e = e, id = e.id, stats = stats, score = Gear.Score(stats, ctx.weights, slot.dps) or 0,
             stage = stage, unknown = Goal.From(e).kind == "unknown" }
end

-- A slot's pieces that are a goal up to stage `upTo`, best first. Only those are asked of the game:
-- a list for before raids leaves the raids' own pieces alone.
local function Scored(slot, ctx, upTo)
    local list = {}
    for _, invType in ipairs(Types(slot, ctx)) do
        for _, e in ipairs(Pool(ctx, invType)) do
            local c = Piece(e, slot, ctx, upTo)
            if c then list[#list + 1] = c end
        end
    end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
    end)
    return list
end

-- A slot's scored pieces up to a stage ({ slot, list, upTo, owed }), scored the first time they're
-- asked for and kept on the context (ctx.lists): a goal asks the game only for the slots it shows.
-- One still owed items by the game is kept while the goal is worked out (ctx.done not yet set), and
-- scored again when asked after, as the items come. `owing` is what it waits on (ID: stage).
local function ListOf(ctx, slot, upTo)
    local have = ctx.lists[slot.key]
    if have and have.upTo >= upTo and not (have.owed and ctx.done) then return have end
    local before, outer, outerDropped = ctx.waiting, ctx.owing, ctx.dropping
    upTo = math.max(upTo, have and have.upTo or upTo)
    ctx.owing, ctx.dropping = {}, {}
    local made = { slot = slot, upTo = upTo }
    made.list = Scored(slot, ctx, upTo)
    made.owing, ctx.owing = ctx.owing, outer
    made.dropped, ctx.dropping = ctx.dropping, outerDropped
    made.owed = ctx.waiting > before
    ctx.lists[slot.key] = made
    return made
end

-- The slot of Gear.SLOTS with a key ("off").
local function SlotNamed(key)
    for _, slot in ipairs(Gear.SLOTS) do
        if slot.key == key then return slot end
    end
end

-- What you wear in one of the game's equipment places, with its worth where it sits.
local function Worn(equip, slot, ctx)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", equip)
    local stats = link and Gear.Stats(link) or {}
    return { equip = equip, link = link, id = link and tonumber(link:match("item:(%d+)")) or nil, stats = stats,
             score = link and (Gear.Score(stats, ctx.weights, slot.dps) or 0) or 0 }
end

---------------------------------------------------------------------------
-- Choosing: for the places of one slot, the best of what you wear and what
-- you could get.
---------------------------------------------------------------------------
-- `worn` is the slot's places as you wear them, `list` its scored pieces. A piece you wear
-- keeps its place (the row is done) while nothing with a known source beats it; the best
-- pieces take the weakest places. A place nothing known beats, that a piece of no known
-- source does, has that piece as its goal, marked. Rows come back in the places' own order.
function Goal.Choose(worn, list, stage, skip)
    -- Two pieces of one name (a ring of a quest chain's several, a unique one) can't be worn
    -- together: only the best of a name is offered, and none of the name of one you wear.
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local function Named(id) return id and get and get(id) or nil end
    local wearing, names = {}, {}
    for _, w in ipairs(worn) do
        if w.id then
            wearing[w.id] = true
            local name = Named(w.id)
            if name then names[name] = true end
        end
    end
    -- Nor two that can't be worn together in a pair (Gear.Clash: a piece you can wear only once,
    -- two of a limit category, two rewards of one quest): the one of a place's pieces that scores
    -- most keeps it, and the other is passed over, as it is for one you wear.
    local pair = #worn > 1
    local chosen = {}
    for _, w in ipairs(worn) do
        if w.id then chosen[#chosen + 1] = w.id end
    end
    local known, unknown = {}, {}
    for _, c in ipairs(list) do
        if c.stage <= stage and not wearing[c.id] and c.id ~= skip then
            local name = Named(c.id)
            local clash = false
            for _, id in ipairs(pair and chosen or {}) do
                if Gear.Clash(c.id, id) then clash = true end
            end
            if not clash and not (name and names[name]) then
                if name then names[name] = true end
                chosen[#chosen + 1] = c.id
                if c.unknown then unknown[#unknown + 1] = c else known[#known + 1] = c end
            end
        end
    end
    local order = {}
    for i, w in ipairs(worn) do order[i] = w end
    table.sort(order, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.equip < b.equip
    end)
    local taken, keep = 0, 0
    for _ = 1, #order do
        local c, w = known[taken + 1], order[keep + 1]
        if c and c.score > w.score + 0.01 then taken = taken + 1 else keep = keep + 1 end
    end
    local rows, nextUnknown = {}, 1
    for i, w in ipairs(order) do
        local row = { equip = w.equip, worn = w }
        if i > keep then
            row.goal = known[i - keep]
        else
            local u = unknown[nextUnknown]
            if u and u.score > w.score + 0.01 then
                row.goal, row.unknown = u, true
                nextUnknown = nextUnknown + 1
            elseif w.link then
                row.done = true
            else
                -- Nothing worn and nothing found to wear: not a slot to count.
                row.none = true
            end
        end
        rows[#rows + 1] = row
    end
    table.sort(rows, function(a, b) return a.equip < b.equip end)
    return rows
end

-- The best piece of a list for a stage with a known source, leaving out one item and what you wear.
local function Top(list, stage, skip, wearing)
    for _, c in ipairs(list) do
        if c.stage <= stage and not c.unknown and c.id ~= skip and not (wearing and wearing[c.id]) then return c end
    end
end

-- Your hands: a two-hander, or a one-hander with something in the off hand, whichever is
-- worth more for your spec. With a two-hander as the goal the off hand is taken, and isn't a
-- slot to fill.
local function Hands(ctx, stage, main, off)
    local mainSlot, offSlot = main.slot, off.slot
    local wornMain, wornOff = Worn(16, mainSlot, ctx), Worn(17, offSlot, ctx)
    local both = Gear.TwoHander() ~= nil
    local twos, ones = {}, {}
    for _, c in ipairs(main.list) do
        if c.e.slotType == 17 then twos[#twos + 1] = c else ones[#ones + 1] = c end
    end
    local wearing = {}
    if wornMain.id then wearing[wornMain.id] = true end
    if wornOff.id then wearing[wornOff.id] = true end
    local bestTwo, bestOne = Top(twos, stage, nil, wearing), Top(ones, stage, nil, wearing)
    local asTwo = math.max(bestTwo and bestTwo.score or 0, both and wornMain.score or 0)
    local oneScore = math.max(bestOne and bestOne.score or 0, both and 0 or wornMain.score)
    -- The same one-hander can't be in both hands.
    local mainPick = bestOne and bestOne.score > (both and 0 or wornMain.score) + 0.01 and bestOne.id or nil
    local bestOff = Top(off.list, stage, mainPick, wearing)
    local asPair = oneScore + math.max(bestOff and bestOff.score or 0, wornOff.score)
    -- What you hold already wins a tie.
    local two = both and asTwo >= asPair - 0.01 or (not both and asTwo > asPair + 0.01)
    local idle = { equip = 16, link = wornMain.link, id = wornMain.id, stats = wornMain.stats, score = 0 }
    -- A weapon of the other kind is no rival for the place (it counts as nothing there), but
    -- it's still what the row says you wear.
    if two then
        local row = Goal.Choose({ both and wornMain or idle }, twos, stage)[1]
        row.worn = wornMain
        return row, { equip = 17, worn = wornOff, taken = true }
    end
    local mainRow = Goal.Choose({ both and idle or wornMain }, ones, stage)[1]
    mainRow.worn = wornMain
    -- What's in the main hand, or is to be, isn't offered for the other one.
    local offRow = Goal.Choose({ wornOff }, off.list, stage, mainRow.goal and mainRow.goal.id or wornMain.id)[1]
    return mainRow, offRow
end

---------------------------------------------------------------------------
-- Where to go: the rows still to fill, a dungeon's pieces together.
---------------------------------------------------------------------------
-- A piece worth this share of all you wear or more puts its run before runs of pieces worth less.
local MATTERS = 0.01

-- From a stage's rows: `runs`, a dungeon or raid each with its pieces ({ row, boss, more,
-- chance, places: how many places it fills }) and the share of runs that bring at least one
-- (`any`, from the chances known);
-- `other`, the rows got another way; and how many have no known source. Before raids only
-- dungeons are runs; with raids, both.
-- The order: most pieces, then the likelier `any`, then the larger sum of the pieces' known
-- chances, then the lower dungeon level (a place the guide has no level for after those it has),
-- then the name. With `worth` (a row's share of all you wear, or nil), the runs with a piece of
-- known worth then trade places among themselves: a run with a piece worth 1% or more before one
-- whose pieces are all worth less, then by what a run is worth (each piece's chance times its
-- share, added up; a chance not known adds nothing), then by the rule before. A run with no piece
-- of known worth (WoWSims' own pick the weights can't rank) keeps its place by the rule before.
-- The same item in both places of a pair (two of one ring) is one piece, at its own chance.
function Goal.Runs(rows, stage, worth)
    local by, runs, other, unknown, had = {}, {}, {}, 0, {}
    for _, row in ipairs(rows) do
        local from = row.goal and Goal.From(row.goal.e)
        if from and not row.done then
            if from.kind == "unknown" then
                unknown = unknown + 1
            elseif from.kind == "run" then
                local pieces = {}
                for _, r in ipairs(from.runs) do
                    if stage == Goal.RAIDS or not r.raid then
                        local piece = pieces[r.name]
                        if piece == nil then
                            -- The same item for another place of a pair: the piece it is fills one more.
                            local key = r.name .. ":" .. tostring(row.goal.id)
                            local same = had[key]
                            if same then
                                same.places, piece = same.places + 1, false
                            else
                                piece = { row = row, boss = r.boss, best = r.chance or 0, more = -1, miss = 1, places = 1 }
                                had[key] = piece
                                local run = by[r.name]
                                if not run then
                                    run = { name = r.name, dungeon = r.dungeon, raid = r.raid, pieces = {} }
                                    by[r.name] = run
                                    runs[#runs + 1] = run
                                end
                                run.pieces[#run.pieces + 1] = piece
                            end
                            pieces[r.name] = piece
                        end
                        -- Several bosses of one dungeon: named by the likeliest, the chances together.
                        if piece then
                            piece.more = piece.more + 1
                            if (r.chance or 0) > piece.best then piece.boss, piece.best = r.boss, r.chance end
                            if r.chance and r.chance > 0 then
                                piece.miss = piece.miss * (1 - math.min(r.chance, 100) / 100)
                                piece.known = true
                            end
                        end
                    end
                end
            else
                other[#other + 1] = row
            end
        end
    end
    for _, run in ipairs(runs) do
        local miss, known = 1, false
        for _, piece in ipairs(run.pieces) do
            if piece.known then
                piece.chance = (1 - piece.miss) * 100
                miss, known = miss * piece.miss, true
            end
        end
        run.any = known and (1 - miss) or nil
        table.sort(run.pieces, function(a, b)
            if (a.chance or -1) ~= (b.chance or -1) then return (a.chance or -1) > (b.chance or -1) end
            return a.row.equip < b.row.equip
        end)
    end
    local sum, level = {}, {}
    for _, run in ipairs(runs) do
        sum[run] = 0
        for _, piece in ipairs(run.pieces) do sum[run] = sum[run] + (piece.chance or 0) end
        level[run] = run.dungeon and run.dungeon.level or math.huge
    end
    table.sort(runs, function(a, b)
        if #a.pieces ~= #b.pieces then return #a.pieces > #b.pieces end
        if (a.any or 0) ~= (b.any or 0) then return (a.any or 0) > (b.any or 0) end
        if sum[a] ~= sum[b] then return sum[a] > sum[b] end
        if level[a] ~= level[b] then return level[a] < level[b] end
        return a.name < b.name
    end)
    if worth then
        local at, weighed, value, place, matters = {}, {}, {}, {}, {}
        for i, run in ipairs(runs) do
            local total, known, big = 0, false, false
            for _, piece in ipairs(run.pieces) do
                local share = worth(piece.row)
                if share and share > 0 then
                    known = true
                    if share >= MATTERS then big = true end
                    if piece.chance then total = total + piece.chance / 100 * share end
                end
            end
            if known then
                at[#at + 1], weighed[#weighed + 1] = i, run
                value[run], place[run], matters[run] = total, i, big
            end
        end
        table.sort(weighed, function(a, b)
            if matters[a] ~= matters[b] then return matters[a] end
            if value[a] ~= value[b] then return value[a] > value[b] end
            return place[a] < place[b]
        end)
        for k, i in ipairs(at) do runs[i] = weighed[k] end
    end
    return runs, other, unknown
end

-- A row's worth to Goal.Runs, as At 60 works it out: its share of all you wear. Before raids,
-- where Home's and Endgame's cards (Goal.Summary) follow At 60's first run; the raids' stage keeps
-- pieces first.
local function Share(row) return row.share end

---------------------------------------------------------------------------
-- The goal, both stages: kept until something it's worked out from changes
-- (Gear.PlansChanged), and while items are still arriving worked out again once one of them has
-- come, or when they can be asked for again (Gear.RETRY seconds on), as the slots' plans are.
---------------------------------------------------------------------------
local Context
local function Side()
    local faction = ns.Compat.Faction()
    return faction == "Alliance" and 1 or faction == "Horde" and 2 or 0
end

-- A stage's rows, in the slots' order, each with its label, what it adds and how much better
-- it is as a share of all you wear.
local function StageRows(ctx, stage)
    local rows = {}
    local function Add(row, slot, label)
        row.slot, row.label = slot, label
        if row.goal then
            row.gains = Gear.Gains(row.goal.stats, row.worn.stats, ctx.weights, slot.dps)
            row.share = ctx.total > 0 and (row.goal.score - row.worn.score) / ctx.total or nil
        end
        rows[#rows + 1] = row
    end
    for _, slot in ipairs(Gear.SLOTS) do
        if slot.key == "main" then
            local offSlot = SlotNamed("off")
            local mainRow, offRow = Hands(ctx, stage, ListOf(ctx, slot, stage), ListOf(ctx, offSlot, stage))
            Add(mainRow, slot, slot.label)
            Add(offRow, offSlot, offSlot.label)
        elseif slot.key ~= "off" then
            local worn = {}
            for i, equip in ipairs(slot.equip) do worn[i] = Worn(equip, slot, ctx) end
            for i, row in ipairs(Goal.Choose(worn, ListOf(ctx, slot, stage).list, stage)) do
                Add(row, slot, #slot.equip > 1 and (slot.label .. " " .. i) or slot.label)
            end
        end
    end
    local done, slots = 0, 0
    for _, row in ipairs(rows) do
        if not (row.taken or row.none) then
            slots = slots + 1
            if row.done then done = done + 1 end
        end
    end
    local runs, other, unknown = Goal.Runs(rows, stage, stage == Goal.BEFORE and Share or nil)
    return { rows = rows, done = done, slots = slots, runs = runs, other = other, unknown = unknown }
end

---------------------------------------------------------------------------
-- WoWSims Forever's pre-raid sets (GearData.prebis): the goal before raids
-- where your class has one, from its sims, which know what weights can't
-- (the hit cap, a weapon and a bow picked as a pair). The weights' own best
-- for each slot are kept as its other choices.
---------------------------------------------------------------------------
-- The game's equipment places, in the sets' order.
local SET_EQUIP = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

-- Your class's builds with a set, and the one your talent tree starts on (nil for a tree
-- WoWSims has no set for).
function Goal.Builds(classFile, spec)
    local all = ns.GearData and ns.GearData.prebis and ns.GearData.prebis[classFile or ""]
    if not all then return nil end
    local start = all.default and all.default[spec or 1]
    return all, start or nil
end

-- The builds that go with a talent tree (each build's `specs`; one without them goes with every
-- tree), the tree's own first, then in the data's order; and the tree's own build's key. A hunter's
-- builds are ways to play, so each of his trees has all three; a mage's tree has its own alone.
-- nil for a class WoWSims has no sets for.
function Goal.SpecBuilds(classFile, spec)
    local all, start = Goal.Builds(classFile, spec)
    if not all then return nil end
    local out = {}
    for _, b in ipairs(all) do
        if b.key == start then out[1] = b end
    end
    for _, b in ipairs(all) do
        local fits = b.specs == nil
        for _, s in ipairs(b.specs or {}) do
            if s == (spec or 1) then fits = true end
        end
        if fits and b.key ~= start then out[#out + 1] = b end
    end
    return out, start
end

-- The set kept for the character (ns.char.prebis) as a talent tree shows it: a set of yours
-- whatever the tree; WoWSims' build kept, where it goes with the tree; else nil, the tree's own
-- build. A build kept under another tree that doesn't go with this one isn't carried over.
-- Nothing saved changes: the build stays kept, and shows again under a tree it goes with.
function Goal.KeptBuild(spec)
    local kept = ns.char and type(ns.char.prebis) == "table" and ns.char.prebis or {}
    local want = kept.build or kept.base
    if want == nil then return nil end
    if Goal.OwnSet(want) then return want end
    local _, classFile = UnitClass("player")
    for _, b in ipairs(Goal.SpecBuilds(classFile, spec or Gear.Spec()) or {}) do
        if b.key == want then return want end
    end
    return nil
end

-- A set's piece for a slot: as the slot's scored pieces have it (from its list where that's scored,
-- else that one piece scored alone, so a set asks the game for its own pieces and no others), else
-- one made for it.
local function SetPiece(id, slot, ctx)
    local have = ctx.lists[slot.key]
    for _, c in ipairs(have and have.list or {}) do
        if c.id == id then return c end
    end
    local owed = false
    for _, invType in ipairs(Types(slot, ctx)) do
        local e = Pool(ctx, invType).byId[id]
        if e then
            local before = ctx.waiting
            local c = Piece(e, slot, ctx, Goal.RAIDS)
            if c then return c end
            owed = ctx.waiting > before
        end
    end
    local e = Gear.Lookup(id) or { id = id, ilvl = 0, kind = "", place = "" }
    local stats = Gear.Stats(id)
    -- Waited on while it's coming (once: a piece already counted as owed above isn't again); one the
    -- game never sends is given up on, as the slots' own are.
    if not stats and not owed then
        if Gear.GivenUp(id) then Dropped(ctx, id, Goal.BEFORE) else Owe(ctx, id, Goal.BEFORE) end
    end
    stats = stats or {}
    return { e = e, id = id, stats = stats, score = Gear.Score(stats, ctx.weights, slot.dps) or 0, stage = Goal.BEFORE,
             noStats = Gear.NoStats(id) or nil }
end

-- The rows of a stage whose goal is a set (`ids`, 17 in the sets' order): each place has the
-- set's piece; one you wear is done, in either place of a pair; an empty off hand under a
-- two-hander is taken.
-- `base`, where given, is WoWSims' set for the same places: each row keeps its piece (`base`),
-- the way back to it from a piece of yours. `estimated` and `baseEstimated` (place: true) mark
-- the places of `ids` and of `base` that are the weights' estimate (IdsOf).
local function SetRows(ctx, ids, own, base, estimated, baseEstimated)
    local slotOf, worn = {}, {}
    for _, slot in ipairs(Gear.SLOTS) do
        for _, equip in ipairs(slot.equip) do slotOf[equip] = slot end
    end
    for _, equip in ipairs(SET_EQUIP) do worn[equip] = Worn(equip, slotOf[equip], ctx) end
    local main = ids[15] or 0
    local _, _, _, loc
    if main > 0 and C_Item and C_Item.GetItemInfoInstant then _, _, _, loc = C_Item.GetItemInfoInstant(main) end
    local mainEntry = main > 0 and Gear.Lookup(main) or nil
    local twoHand = loc == "INVTYPE_2HWEAPON" or (mainEntry and mainEntry.slotType == 17) or false
    local rows = {}
    for i, equip in ipairs(SET_EQUIP) do
        local slot, id = slotOf[equip], ids[i] or 0
        local pair = #slot.equip > 1
        local row = { equip = equip, worn = worn[equip], slot = slot,
                      label = pair and (slot.label .. " " .. (equip == slot.equip[1] and 1 or 2)) or slot.label,
                      estimate = id > 0 and estimated and estimated[i] or nil,
                      baseEstimate = baseEstimated and baseEstimated[i] or nil }
        if id == 0 then
            -- A place of a set of yours left empty is one to fill: it counts, and has picks.
            if equip == 17 and twoHand then row.taken = true elseif own then row.open = true else row.none = true end
        else
            local piece = SetPiece(id, slot, ctx)
            row.pick = piece
            local wearing = worn[equip].id == id
            for _, other in ipairs(pair and slot.equip or {}) do
                if worn[other].id == id then wearing = true end
            end
            if wearing then
                row.done = true
            else
                row.goal = piece
                row.gains = Gear.Gains(piece.stats, row.worn.stats, ctx.weights, slot.dps)
                -- (a set's piece with no stats has no share: it isn't worth 0)
                row.share = ctx.total > 0 and not piece.noStats and (piece.score - row.worn.score) / ctx.total or nil
            end
        end
        local baseId = base and base[i] or 0
        if baseId > 0 then row.base = baseId == id and row.pick or SetPiece(baseId, slot, ctx) end
        rows[#rows + 1] = row
    end
    local done, slots = 0, 0
    for _, row in ipairs(rows) do
        if not (row.taken or row.none) then
            slots = slots + 1
            if row.done then done = done + 1 end
        end
    end
    local runs, other, unknown = Goal.Runs(rows, Goal.BEFORE, Share)
    return { rows = rows, done = done, slots = slots, runs = runs, other = other, unknown = unknown }
end

-- A slot's other choices: the weights' best for the slot in a stage (before raids by
-- default), leaving out the goal's own pieces and anything of their names, up to `n`, each
-- with what it adds over what you wear there, as the slot's own line has it (`against`, a share
-- of your gear's total by your weights: 0.05 is +5%). Not against the slot's pick: a pick the
-- weights barely count (a tank's bow) made every other piece read as hundreds of percent.
function Goal.Others(read, row, n, stage)
    stage = stage or Goal.BEFORE
    local out = {}
    local pick = row and (row.pick or row.goal)
    local total, worn = read.ctx and read.ctx.total, row and row.worn
    local function Against(c)
        if pick and total and total > 0 and worn and worn.score then return (c.score - worn.score) / total end
    end
    local list
    if pick or (row and row.open) then
        list = read.ctx and ListOf(read.ctx, row.slot, stage) or (read.lists and read.lists[row.slot.key])
    end
    if not list then return out end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local skip, names = {}, {}
    for _, r in ipairs(read[stage] and read[stage].rows or {}) do
        local own = r.pick or r.goal
        if r.slot == row.slot and own then
            skip[own.id] = true
            local name = get and get(own.id)
            if name then names[name] = true end
        end
    end
    -- WoWSims' piece for the place first, where it isn't the pick: the way back to it.
    local base = row.base
    if base and not (pick and pick.id == base.id) then
        skip[base.id] = true
        local name = get and get(base.id)
        if name then names[name] = true end
        out[1] = { piece = base, base = true, estimate = row.baseEstimate, against = Against(base) }
    end
    local first = #out
    for _, c in ipairs(list.list) do
        local name = get and get(c.id)
        if c.stage <= stage and not c.unknown and not skip[c.id] and not (name and names[name]) then
            if name then names[name] = true end
            out[#out + 1] = { piece = c, against = Against(c) }
            if #out - first >= (n or 3) then break end
        end
    end
    return out
end

-- Whether a slot's line has other choices, for its arrow: Goal.Others' own answer where the slot's
-- pieces are scored and in, else read from the pieces a 60 could have there before raids, asking the
-- game for nothing (a line is scored, and its items asked for, only when it's clicked).
function Goal.HasOthers(read, row)
    local pick = row and (row.pick or row.goal)
    if not (pick or (row and row.open)) then return false end
    local ctx = read.ctx
    local have = ctx and ctx.lists[row.slot.key]
    if not ctx or (have and not have.owed) then return #Goal.Others(read, row, 1) > 0 end
    if row.base and not (pick and pick.id == row.base.id) then return true end
    local skip = {}
    for _, r in ipairs(read[Goal.BEFORE] and read[Goal.BEFORE].rows or {}) do
        local own = r.pick or r.goal
        if r.slot == row.slot and own then skip[own.id] = true end
    end
    for _, invType in ipairs(Types(row.slot, ctx)) do
        for _, e in ipairs(Pool(ctx, invType)) do
            if not skip[e.id] and Goal.Stage(e, ctx.ceiling) == Goal.BEFORE and Goal.From(e).kind ~= "unknown"
                and not Gear.GivenUp(e.id) and not (e.kind == "Quest" and Gear.RewardTaken(e.id))
                and not (Gear.OutOfReach and Gear.OutOfReach(e)) then
                return true
            end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Sets of your own, kept for the character (ns.char.prebisSets): each a
-- name, its 17 item IDs in the sets' order, the build it was started from,
-- and a key ("own" and a number) that stays when it's renamed.
---------------------------------------------------------------------------
function Goal.OwnSets()
    if not ns.char then return {} end
    ns.char.prebisSets = type(ns.char.prebisSets) == "table" and ns.char.prebisSets or {}
    return ns.char.prebisSets
end

function Goal.OwnSet(key)
    for _, set in ipairs(Goal.OwnSets()) do
        if set.key == key then return set end
    end
end

local function Changed() Gear.PlansChanged() end
-- The plans' stamp, read as an ask (Gear.Stamp): with the Gear plan off and this part on, what's
-- kept on it here (Home's and Endgame's cards, the set's estimates, the drop alert's list) still
-- follows a piece put on.
local function PlanStamp()
    if Gear.Stamp then return Gear.Stamp() end
    return Gear.planStamp
end

-- A new set from `ids` (copied; nil for an empty one), named `name` or "My set" and the
-- lowest number no set of yours has; its key, which is never used again.
function Goal.NewSet(ids, from, name)
    local sets = Goal.OwnSets()
    ns.char.prebisNext = (tonumber(ns.char.prebisNext) or 0) + 1
    local copy = {}
    for i = 1, #SET_EQUIP do copy[i] = tonumber(ids and ids[i]) or 0 end
    if not name then
        local taken = {}
        for _, set in ipairs(sets) do taken[set.name] = true end
        local n = 1
        while taken["My set " .. n] do n = n + 1 end
        name = "My set " .. n
    end
    local set = { key = "own" .. ns.char.prebisNext, name = name, ids = copy, from = from }
    sets[#sets + 1] = set
    Changed()
    return set.key
end

function Goal.RenameSet(key, name)
    local set = Goal.OwnSet(key)
    name = name and name:match("^%s*(.-)%s*$") or ""
    if set and name ~= "" then
        set.name = ns.CutLetters(name, 24)
        Changed()
    end
end

function Goal.DeleteSet(key)
    local sets = Goal.OwnSets()
    for i, set in ipairs(sets) do
        if set.key == key then
            table.remove(sets, i)
            Changed()
            return
        end
    end
end

-- Puts an item in place `i` of a set of your own (the sets' order).
function Goal.SetSlot(key, i, id)
    local set = Goal.OwnSet(key)
    if set and i and i >= 1 and i <= #SET_EQUIP then
        set.ids[i] = tonumber(id) or 0
        Changed()
    end
end

-- A set of yours given `ids` (copied) in place of its own: a change saved over it.
function Goal.SaveSet(key, ids)
    local set = Goal.OwnSet(key)
    if not set then return end
    for i = 1, #SET_EQUIP do set.ids[i] = tonumber(ids and ids[i]) or 0 end
    Changed()
end

-- A Wowhead gear planner link, read for the gear in it: the sets menu turns one into a
-- set of your own (Goal.ImportLink, below). Only the item in each place is kept; enchants, gems
-- and the rest are read past. In a block of its own, its names kept to it.
--
-- The link is wowhead.com/forever/gear-planner/<class>/<race>/<code> (or /classic/...). The code's
-- first character, in the alphabet below, is its format: 5 ("F") is what Forever's planner writes,
-- each character six bits and each number as long as its leading bits say; 0 to 4 ("A" to "E") are
-- the older form the Classic planner's guides still link, the code being the bytes in URL-safe
-- base64. A higher one is newer than this reader and is refused.
-- Read as WoWSims Forever's importer reads it (github.com/wowsims/forever,
-- ui/features/import-export/importers/wowhead_gear_planner.ts and wowhead_hash.ts; MIT licence,
-- Copyright (c) 2022 wowsims team), written again here in Lua 5.1 with plain arithmetic.
do
    local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    local NEWEST = 5        -- the newest format read here
    local OLD_NEWEST = 4    -- and the newest of the byte form
    local VALUE = {}
    for i = 1, #ALPHABET do VALUE[ALPHABET:sub(i, i)] = i - 1 end
    -- The powers of two the reads shift by, as whole numbers.
    local POW = {}
    for k = 0, 30 do POW[k] = k == 0 and 1 or POW[k - 1] * 2 end

    -- The code's characters as their values (0 to 63), from the one at `from`.
    local function Values(code, from)
        local out = {}
        for i = from, #code do out[#out + 1] = VALUE[code:sub(i, i)] or 0 end
        return out
    end

    ---------------------------------------------------------------------------
    -- The planner's own form (version 5).
    ---------------------------------------------------------------------------
    -- The next number: its first character's leading one-bits say how many more characters it has; each
    -- more character adds six bits, and the lengths are offset so each number has one way to be written.
    -- Past the end it reads 0, as WoWSims' does.
    local function Number(r)
        local v = r.v[r.i]
        if not v then return 0 end
        r.i = r.i + 1
        local extra = 0
        while extra < 6 and math.floor(v / POW[5 - extra]) % 2 == 1 do extra = extra + 1 end
        local value = extra <= 5 and v % POW[5 - extra] or 0
        local offset = 0
        for n = 1, extra do
            offset = offset + POW[5 * n]
            value = value * 64 + (r.v[r.i] or 0)
            r.i = r.i + 1
        end
        return value + offset
    end

    local function Flag(flags, bit) return math.floor(flags / POW[bit]) % 2 == 1 end

    -- After the version: the data env (16 is Forever), gender, level, three talent trees (a count, then the
    -- talents seven to a number), two strings (the talents' version, the old calculator's), then the items.
    -- Each item: its flags (bit 7 a random suffix, 6 an upgrade, 5 a reforge, 4-2 how many gems, 1-0 how
    -- many enchants), its slot and item ID, then each value its flags mark. The read stops where the
    -- characters do, whatever count a garbled link states.
    local function ReadCurrent(code)
        local r = { v = Values(code, 2), i = 1 }
        local left = function() return r.i <= #r.v end
        local out = { version = NEWEST, items = {} }
        out.env = Number(r)
        Number(r)
        out.level = Number(r)
        for _ = 1, 3 do
            local count = Number(r)
            while count > 0 and left() do
                Number(r)
                count = count - math.min(7, count)
            end
        end
        for _ = 1, 2 do
            local length = Number(r)
            r.i = r.i + length
        end
        local count = Number(r)
        while count > 0 and left() do
            local flags = Number(r)
            local slot, id = Number(r), Number(r)
            local skip = math.floor(flags / 4) % 8 + flags % 4
            for _, bit in ipairs({ 7, 6, 5 }) do
                if Flag(flags, bit) then skip = skip + 1 end
            end
            for _ = 1, skip do Number(r) end
            out.items[#out.items + 1] = { slot = slot, id = id }
            count = count - 1
        end
        return out
    end

    ---------------------------------------------------------------------------
    -- The byte form (versions 0 to 4).
    ---------------------------------------------------------------------------
    -- URL-safe base64 with no padding, as bytes: four characters make three.
    local function Bytes(code)
        local v, out = Values(code, 1), {}
        for i = 1, #v, 4 do
            local a, b, c, d = v[i], v[i + 1], v[i + 2], v[i + 3]
            if not b then break end
            local n = ((a * 64 + b) * 64 + (c or 0)) * 64 + (d or 0)
            out[#out + 1] = math.floor(n / 65536) % 256
            if c then out[#out + 1] = math.floor(n / 256) % 256 end
            if d then out[#out + 1] = n % 256 end
        end
        return out
    end

    -- The version byte, the level (from 1), the talents (from 2: a length, then that many bytes), another
    -- length and its bytes (from 3), then items to the end: a slot byte (its low five bits the slot; 128
    -- marks an enchant, 64 a random suffix, 32 a second enchant), the item ID in two bytes (three from 4),
    -- then each ID it marks in the same width.
    local function ReadOld(code)
        local b = Bytes(code)
        local i = 1
        local function Byte()
            local x = b[i]
            i = i + 1
            return x or 0
        end
        local version = Byte()
        if version > OLD_NEWEST then return nil, "newer" end
        local out = { version = version, items = {} }
        if version > 0 then out.level = Byte() end
        if version > 1 then
            i = i + Byte()
            if version > 2 then i = i + Byte() end
        end
        local function Id()
            local id = 0
            if version > 3 then id = Byte() * 65536 end
            return id + Byte() * 256 + Byte()
        end
        while #b - i + 1 >= 3 do
            local slot = Byte()
            out.items[#out.items + 1] = { slot = slot % 32, id = Id() }
            for _, bit in ipairs({ 7, 6, 5 }) do
                if Flag(slot, bit) then Id() end
            end
        end
        return out
    end

    -- A pasted link read: { class = "hunter", race = "night-elf", version, level, env, items = { { slot, id }
    -- ... } }, the slots the game's equipment slots (1 head ... 18 ranged), in the link's order. Else nil and
    -- why: "link" (not a gear planner link), "empty" (a planner link with no gear in it) or "newer" (a format
    -- newer than this reader).
    function Gear.ReadPlannerLink(text)
        text = tostring(text or "")
        local class, race, code = text:match("gear%-planner[/=]([%a%-]+)/([%a%-]+)/([%w_%-]+)")
        if not code then
            return nil, text:find("gear-planner", 1, true) and "empty" or "link"
        end
        local version = VALUE[code:sub(1, 1)]
        if version > NEWEST then return nil, "newer" end
        local out, why
        if version == NEWEST then out = ReadCurrent(code) else out, why = ReadOld(code) end
        if not out then return nil, why end
        out.class, out.race = class:lower(), race:lower()
        if #out.items == 0 then return nil, "empty" end
        return out
    end
end

-- A Wowhead gear planner link (Gear.ReadPlannerLink, above) made a set of your own, named
-- "Wowhead set" and the lowest number none of yours has: each piece in its place, and a place the link
-- leaves out empty. A piece the game's client doesn't know (GetItemInfoInstant has nothing for it: it
-- isn't in Forever) leaves its place empty too. Only the item IDs are kept, as in every set of yours.
-- Returns the new set's key, how many pieces went in and how many the link holds in the set's places;
-- else nil and why, with nothing saved: Gear.ReadPlannerLink's "link", "empty" or "newer", "class" (a
-- set for another class, named third, as the link writes it) or "none" (none of its pieces are in Forever).
function Goal.ImportLink(text)
    local link, why = Gear.ReadPlannerLink(text)
    if not link then return nil, why end
    local _, classFile = UnitClass("player")
    if link.class:gsub("%-", ""):upper() ~= classFile then return nil, "class", (link.class:gsub("%-", " ")) end
    local place = {}
    for i, equip in ipairs(SET_EQUIP) do place[equip] = i end
    local known = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ids, seen, got, of = {}, {}, 0, 0
    for i = 1, #SET_EQUIP do ids[i] = 0 end
    for _, item in ipairs(link.items) do
        local i = place[item.slot]
        if i and not seen[i] and item.id > 0 then
            seen[i] = true
            of = of + 1
            if not known or known(item.id) then
                ids[i] = item.id
                got = got + 1
            end
        end
    end
    if of == 0 then return nil, "empty" end
    if got == 0 then return nil, "none" end
    local taken, n = {}, 1
    for _, set in ipairs(Goal.OwnSets()) do taken[set.name] = true end
    while taken["Wowhead set " .. n] do n = n + 1 end
    return Goal.NewSet(ids, nil, "Wowhead set " .. n), got, of
end

-- Whether an item fits place `i` (the sets' order): its kind of slot, or for the off hand
-- what a hand holds. Nil while the game hasn't sent it.
function Goal.Fits(id, i)
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    if not loc then return nil end
    local invType = Gear.INVTYPE and Gear.INVTYPE[loc]
    local equip = SET_EQUIP[i]
    for _, slot in ipairs(Gear.SLOTS) do
        for _, e in ipairs(slot.equip) do
            if e == equip then
                for _, t in ipairs(slot.types) do
                    if t == invType then return true end
                end
                if equip == 17 and (invType == 13 or invType == 21) then return true end
                return false
            end
        end
    end
    return false
end

-- The set that's your goal before raids, as the view chooses it: one of yours, or WoWSims'
-- build (the one kept for the character, else your default, else the tree's own; full or
-- cheap). Its 17 IDs and its name; nil with none.
-- The slot place `i` of a set is in (the sets' order).
local function SlotOfPlace(i)
    local equip = SET_EQUIP[i]
    for _, slot in ipairs(Gear.SLOTS) do
        for _, e in ipairs(slot.equip) do
            if e == equip then return slot end
        end
    end
end

-- The weights' best piece before raids for place `i` of a set, from its slot's scored pieces
-- (`list`, best first; your side's only), leaving out the set's other pieces and any of their
-- names: one of a name can be worn once.
local function BestFor(list, i, ids)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local skip, names = {}, {}
    for k, id in ipairs(ids) do
        if k ~= i and id > 0 then
            skip[id] = true
            local name = get and get(id)
            if name then names[name] = true end
        end
    end
    for _, c in ipairs(list or {}) do
        local name = get and get(c.id)
        if c.stage <= Goal.BEFORE and not c.unknown and not skip[c.id] and not (name and names[name]) then return c.id end
    end
end

-- For the set's IDs alone (Home, the Endgame cards, the drop alert), with no goal worked out: one
-- slot's pieces scored, in a context kept until the plans or the spec change. A slot still waiting
-- on the game is scored again when next asked.
local light
local function LightEstimate(i, ids)
    local spec = Gear.Spec()
    local stamp = PlanStamp() .. ":" .. tostring(spec)
    if not (light and light.stamp == stamp) then
        local weights = Gear.Weights(spec)
        if not (weights and ns.GearData) then return nil end
        light = Context(weights)
        light.stamp = stamp
        light.ceiling = Ceiling(light)
        light.done = true
    end
    return BestFor(ListOf(light, SlotOfPlace(i), Goal.BEFORE).list, i, ids)
end

-- A WoWSims build's set (full or cheap) as 17 IDs, each from your side's quartermaster. WoWSims
-- names one set for both sides; a piece of it only the other side can get, with no twin from yours,
-- is the weights' best your side can get there, as a spec with no set has, and marked in the
-- second table returned (place: true). `Estimate(i, ids)` picks it; IDs alone are scored by one
-- slot (LightEstimate). With nothing to pick, the place is empty (0).
-- Every other piece of WoWSims' set stays, as WoWSims gives it ("if its prebis it should show"): a
-- craft that binds when made, of a profession you don't have, and a piece that asks a standing or a
-- PvP rank you don't have yet, each row saying what it takes (Goal.Takes); the slot's options still
-- offer what you can get now.
local function IdsOf(build, cheap, side, Estimate)
    local ids, estimated = {}, {}
    for n in ((cheap and build.cheap) or build.full or ""):gmatch("%d+") do ids[#ids + 1] = Twin(tonumber(n), side) end
    for i, id in ipairs(ids) do
        if OtherSides(id, side) then
            estimated[i] = true
            ids[i] = (Estimate or LightEstimate)(i, ids) or 0
        end
    end
    return ids, estimated
end

-- What a piece takes that you don't have yet, in a player's words: the standing or the PvP rank it asks
-- ("Exalted with Frostwolf Clan", "PvP rank Sergeant"), a profession's skill to wear it ("Engineering
-- 300"), or, for a craft that binds when made, the profession and skill that makes it ("Enchanting
-- 300"). Nil for a piece you can get now, or where the game hasn't answered yet.
function Goal.Takes(id)
    if not id or id <= 0 then return nil end
    local need, met
    if Gear.NeedText then need, met = Gear.NeedText(id) end
    if need and met == false then return need end
    local only = Goal.MadeOnly(id)
    if only and not Goal.CanGet((Gear.Lookup and Gear.Lookup(id)) or { id = id, kind = "", place = "" }) then
        return only.name .. (only.skill and (" " .. only.skill) or "")
    end
    return nil
end

function Goal.ChosenSet()
    local keptChoice = ns.char and type(ns.char.prebis) == "table" and ns.char.prebis or {}
    local want = Goal.KeptBuild()
    local own = want and Goal.OwnSet(want)
    if own then return own.ids, own.name end
    local _, classFile = UnitClass("player")
    local builds, start = Goal.SpecBuilds(classFile, Gear.Spec())
    local chosen
    for _, b in ipairs(builds or {}) do
        if b.key == want then chosen = b end
    end
    for _, b in ipairs(chosen and {} or builds or {}) do
        if b.key == start then chosen = b end
    end
    if not chosen then return nil end
    local ids, estimated = IdsOf(chosen, keptChoice.cheap, Side())
    return ids, chosen.name, estimated
end

-- The WoWSims build your At 60 set is (or a set of yours started from), and its name: for the
-- Build Planner's YOUR SET. nil for a set of yours started empty, or a tree with no set.
function Goal.SetKey()
    local want = Goal.KeptBuild()
    local own = want and Goal.OwnSet(want)
    local _, classFile = UnitClass("player")
    -- A set of yours names the build it was started from, any of your class's.
    local builds, start = Goal.Builds(classFile, Gear.Spec())
    local key = own and own.from or want
    for _, b in ipairs(builds or {}) do
        if b.key == key then return b.key, b.name end
    end
    if own then return nil end
    for _, b in ipairs(builds or {}) do
        if b.key == start then return b.key, b.name end
    end
end

-- Whether an item is in your set and not worn: the slot it's for ("Trinket 1"), else nil. For
-- the drop alert: worked out again only when the plans change.
local wantedStamp, wanted
function Goal.Wanted(id)
    local stamp = PlanStamp()
    if wantedStamp ~= stamp then
        wantedStamp, wanted = stamp, {}
        local ids = Goal.ChosenSet()
        for i, n in ipairs(ids or {}) do
            local equip = SET_EQUIP[i]
            for _, slot in ipairs(Gear.SLOTS) do
                for k, e in ipairs(slot.equip) do
                    if e == equip and n > 0 then wanted[n] = #slot.equip > 1 and (slot.label .. " " .. k) or slot.label end
                end
            end
        end
    end
    local slot = id and wanted[id]
    local equipped = C_Item and C_Item.IsEquippedItem
    if slot and equipped and equipped(id) then return nil end
    return slot
end

-- Where your set stands before raids, for Home's card at 60, without working the goal out: which
-- of the set's pieces you wear, and where the rest are got. Places are counted as the At 60 view
-- counts them. The runs are in At 60's order: only the set's pieces still to get are scored, each
-- against what you wear in its place, for its share of all you wear (the slot's "+N%"), and no
-- slot's other pieces. A piece the game hasn't sent yet has no worth until it comes, and the
-- summary is worked out again when next asked. Kept until the plans or the set chosen change. nil
-- for a tree WoWSims has no set for.
-- { at, of, chosen (the slots with a piece chosen; the rest of `of` are a set of yours' empty places), name,
-- own, empty (a set of yours with no pieces yet), places (each place with a piece chosen: true), runs, other,
-- unknown }
local summary, summaryKey
function Goal.Summary()
    local keptChoice = ns.char and type(ns.char.prebis) == "table" and ns.char.prebis or {}
    local key = table.concat({ PlanStamp(), Gear.Spec(), tostring(keptChoice.build), tostring(keptChoice.base),
                               tostring(keptChoice.cheap) }, ":")
    if summaryKey == key then return summary end
    summaryKey, summary = key, nil
    local ids, name, estimated = Goal.ChosenSet()
    if not ids then return nil end
    estimated = estimated or {}
    -- The cards drawn from this open At 60 on this set: its pieces are asked of the game ahead, as Near
    -- your level asks them (Goal.AskOwn, once a set), so At 60 opened from a card has its names in.
    if Goal.AskOwn then Goal.AskOwn(Gear.Spec(), keptChoice.build or keptChoice.base, keptChoice.cheap) end
    local own = keptChoice.build and Goal.OwnSet(keptChoice.build) ~= nil
    local slotOf = {}
    for _, slot in ipairs(Gear.SLOTS) do
        for _, equip in ipairs(slot.equip) do slotOf[equip] = slot end
    end
    local main = ids[15] or 0
    local loc
    if main > 0 and C_Item and C_Item.GetItemInfoInstant then loc = select(4, C_Item.GetItemInfoInstant(main)) end
    local mainEntry = main > 0 and Gear.Lookup(main) or nil
    local twoHand = loc == "INVTYPE_2HWEAPON" or (mainEntry and mainEntry.slotType == 17) or false
    local out = { at = 0, of = 0, name = name, own = own, rows = {}, places = {} }
    local pieces, waiting = 0, false
    for i, equip in ipairs(SET_EQUIP) do
        local slot, id = slotOf[equip], ids[i] or 0
        local pair = #slot.equip > 1
        if id > 0 then
            pieces = pieces + 1
            out.places[equip] = true
            out.of = out.of + 1
            local wearing = false
            for _, place in ipairs(pair and slot.equip or { equip }) do
                local link = GetInventoryItemLink and GetInventoryItemLink("player", place)
                if link and tonumber(link:match("item:(%d+)")) == id then wearing = true end
            end
            if wearing then
                out.at = out.at + 1
            else
                local label = pair and (slot.label .. " " .. (equip == slot.equip[1] and 1 or 2)) or slot.label
                out.rows[#out.rows + 1] = { equip = equip, slot = slot, label = label,
                    goal = { id = id, e = Gear.Lookup(id) or { id = id, ilvl = 0, kind = "", place = "" } } }
            end
        elseif (own or estimated[i]) and not (equip == 17 and twoHand) then
            -- A set of yours' empty place, or a stand-in still waiting on the game: a place all the same,
            -- as At 60 counts it.
            out.of = out.of + 1
            if estimated[i] then waiting = true end
        end
    end
    out.empty = pieces == 0
    out.chosen = pieces
    -- Each piece's share, as At 60 works it out (SetRows): what it adds over what you wear in its
    -- place, of all you wear. One with no stats has none.
    local weights = Gear.Weights(Gear.Spec())
    local total = weights and Gear.WornTotal(weights) or 0
    local scoring = { weights = weights }
    for _, row in ipairs(total > 0 and out.rows or {}) do
        local id = row.goal.id
        local stats = Gear.Stats(id)
        if stats and not Gear.NoStats(id) then
            local worn = Worn(row.equip, row.slot, scoring)
            row.share = ((Gear.Score(stats, weights, row.slot.dps) or 0) - worn.score) / total
        elseif not stats and not Gear.GivenUp(id) then
            waiting = true
            -- Home and Endgame paint again when it comes (Home's Unnamed, Endgame's EndgameMissing), so
            -- the runs' order doesn't wait for something else to repaint them.
            out.waitingIds = out.waitingIds or {}
            out.waitingIds[#out.waitingIds + 1] = id
            if ns.EndgameMissing then ns.EndgameMissing[id] = true end
        end
    end
    out.runs, out.other, out.unknown = Goal.Runs(out.rows, Goal.BEFORE, Share)
    -- What's next from elsewhere is a piece you can get now first: one that takes a profession, a standing or a
    -- rank you don't have yet (Goal.Takes, kept as the row's `takes`) comes after, and its line says what it takes.
    local now, later = {}, {}
    for _, row in ipairs(out.other or {}) do
        row.takes = Goal.Takes(row.goal.id)
        if row.takes then later[#later + 1] = row else now[#now + 1] = row end
    end
    for _, row in ipairs(later) do now[#now + 1] = row end
    out.other = now
    summary = out
    -- A stand-in or a piece still waiting is worked out again when next asked, once they're in.
    if waiting then summaryKey = nil end
    return out
end

-- The goals kept, one a spec: picking another spec on the Gear plan's top and coming back finds the
-- first one's goal as it was, with nothing worked out or asked of the game again.
local keptBy = {}
local KEEP = 600
-- The build a tree's goal is on: the one asked for where it goes with the tree, else the tree's own.
-- nil where WoWSims has no set for the tree.
local function SpecBuild(specBuilds, start, build)
    local chosen
    for _, b in ipairs(specBuilds or {}) do
        if b.key == build then chosen = b end
    end
    for _, b in ipairs(chosen and {} or specBuilds or {}) do
        if b.key == start then chosen = b end
    end
    return chosen
end
-- Whether the game has an item loaded.
local function Cached(id)
    local cached = C_Item and C_Item.IsItemDataCachedByID
    if cached then return cached(id) and true or false end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return (get and get(id)) ~= nil
end

-- Of the items a goal owes (ID: anything), those still on their way from the game: not loaded as it was
-- worked out (true), and those loaded and still owed (a tooltip without lines yet, or stats that come
-- back empty): "loaded", which only arriving or being given up on settles, as loading alone doesn't.
local function Coming(ids)
    local out = {}
    for id in pairs(ids) do
        out[id] = Cached(id) and "loaded" or true
    end
    return out
end

-- The rest of a goal: the set's rows or the weights' before raids, then, where `raids` asks for it, the
-- raids'. Each slot's pieces are scored as they're needed (ListOf).
local function Finish(out, ctx, spec, build, cheap, draft, classFile, raids)
    out.lists, out.ctx = ctx.lists, ctx
    -- What the stage before raids waits on the game for, by ID: what working it out owes (a set's own
    -- pieces), and the pieces owed for before raids in the slots it reads whole (where the weights
    -- estimate a set's place, or with no set every slot). With the raids' stage the slots are scored up to
    -- the raids, and the rest they owe is the raids' alone.
    local owedBefore, reads, droppedBefore = {}, {}, {}
    ctx.owing, ctx.dropping = owedBefore, droppedBefore
    -- Your class's builds (a set of yours names the one it was started from), and the tree's, for the
    -- sets menu.
    local builds, start = Goal.Builds(classFile, spec)
    local specBuilds = Goal.SpecBuilds(classFile, spec) or {}
    -- The build asked for where it goes with the tree, else the tree's own: none of WoWSims' (a set of
    -- yours, or one deleted), or one kept under another tree (as Goal.KeptBuild).
    local chosen = SpecBuild(specBuilds, start, build)
    local own = build and Goal.OwnSet(build)
    local function Estimate(i, ids)
        return BestFor(ListOf(ctx, SlotOfPlace(i), Goal.BEFORE).list, i, ids)
    end
    if own then
        local fromName
        for _, b in ipairs(builds or {}) do
            if b.key == own.from then fromName = b.name end
        end
        out.set = { builds = specBuilds, start = start, key = own.key, name = own.name, own = true, from = fromName, ids = own.ids, hasCheap = false }
        -- WoWSims' set it was started from (else the tree's), for the way back to its pieces.
        local from
        for _, b in ipairs(builds or {}) do
            if b.key == own.from then from = b end
        end
        for _, b in ipairs(from and {} or builds or {}) do
            if b.key == start then from = b end
        end
        local back, estimated
        if from then back, estimated = IdsOf(from, false, ctx.side, Estimate) end
        out[Goal.BEFORE] = SetRows(ctx, draft or own.ids, true, back, nil, estimated)
        for i in pairs(estimated or {}) do reads[SlotOfPlace(i).key] = true end
        chosen = own
    elseif chosen then
        local ids, estimated = IdsOf(chosen, cheap, ctx.side, Estimate)
        local count = 0
        for _ in pairs(estimated) do count = count + 1 end
        out.set = { builds = specBuilds, start = start, key = chosen.key, name = chosen.name, cheap = cheap and chosen.cheap ~= nil, hasCheap = chosen.cheap ~= nil,
                    ids = ids, estimated = count }
        out[Goal.BEFORE] = SetRows(ctx, draft or ids, nil, ids, not draft and estimated or nil, estimated)
        for i in pairs(estimated) do reads[SlotOfPlace(i).key] = true end
    else
        out[Goal.BEFORE] = StageRows(ctx, Goal.BEFORE)
        for key in pairs(ctx.lists) do reads[key] = true end
    end
    ctx.owing, ctx.dropping = nil, nil
    for key in pairs(reads) do
        for id, stage in pairs(ctx.lists[key] and ctx.lists[key].owing or {}) do
            if stage <= Goal.BEFORE then owedBefore[id] = true end
        end
        for id, stage in pairs(ctx.lists[key] and ctx.lists[key].dropped or {}) do
            if stage <= Goal.BEFORE then droppedBefore[id] = true end
        end
    end
    -- What the stage before raids owes: the card's line waits on these alone.
    local owed = 0
    for _ in pairs(owedBefore) do owed = owed + 1 end
    out.waitingBefore, out.owedBefore = owed, owedBefore
    -- Done: what it owes in all, and what of that and of the stage before raids' is still on its way
    -- (Goal.Settled).
    local function Done()
        local all, dropped = {}, {}
        for id in pairs(owedBefore) do all[id] = true end
        for id in pairs(droppedBefore) do dropped[id] = true end
        for _, list in pairs(ctx.lists) do
            for id in pairs(list.owing or {}) do all[id] = true end
            for id in pairs(list.dropped or {}) do dropped[id] = true end
        end
        out.coming, out.comingBefore = Coming(all), Coming(owedBefore)
        -- What it gave up waiting for, as lists (Gear.ReaskGivenUp reads a plan's `gaveUp`): all of it,
        -- and the stage before raids' own.
        out.gaveUp, out.gaveUpBefore = {}, {}
        for id in pairs(dropped) do out.gaveUp[#out.gaveUp + 1] = id end
        for id in pairs(droppedBefore) do out.gaveUpBefore[#out.gaveUpBefore + 1] = id end
        table.sort(out.gaveUp)
        table.sort(out.gaveUpBefore)
        out.waiting, out.ceiling, ctx.done = ctx.waiting, ctx.ceiling, true
    end
    if not raids then return Done() end
    out[Goal.RAIDS] = StageRows(ctx, Goal.RAIDS)
    -- With raids, nothing of the set is given up for a raid's piece the weights think less of.
    if chosen then
        local raids, changed = out[Goal.RAIDS], false
        for i, row in ipairs(raids.rows) do
            local pick = out[Goal.BEFORE].rows[i] and out[Goal.BEFORE].rows[i].pick
            if pick and row.goal and row.goal.score < pick.score then
                row.goal, row.pick, row.unknown, changed = pick, pick, nil, true
                row.gains = Gear.Gains(pick.stats, row.worn.stats, ctx.weights, row.slot.dps)
                row.share = ctx.total > 0 and (pick.score - row.worn.score) / ctx.total or nil
            end
        end
        if changed then raids.runs, raids.other, raids.unknown = Goal.Runs(raids.rows, Goal.RAIDS) end
    end
    Done()
end

-- What a goal is worked out with: the gear data, your weights, class and side, and whether a 60
-- of the class dual wields.
Context = function(weights)
    local _, classFile, classID = UnitClass("player")
    local class = Gear.CLASS_GEAR[classFile or ""]
    local ctx = { data = ns.GearData, weights = weights, classFile = classFile, classID = classID, side = Side(), waiting = 0, lists = {},
                  dual = (class and class.dualWield and Goal.LEVEL >= class.dualWield) or Gear.DualWields(classFile, Goal.LEVEL) }
    ctx.key = table.concat({ classFile or "", classID or 0, ctx.side, ctx.dual and 1 or 0 }, ":")
    return ctx
end

-- Whether a goal before raids is a set (one of yours, or one of WoWSims' builds for the tree), as
-- Finish chooses it: a set asks the game for its own pieces, the weights' goal for every slot's.
local function HasSet(classFile, spec, build)
    if build and Goal.OwnSet(build) then return true end
    local specBuilds, start = Goal.SpecBuilds(classFile, spec)
    for _, b in ipairs(specBuilds or {}) do
        if b.key == build or b.key == start then return true end
    end
    return false
end

-- Working a goal out, as steps run in order: each slot type's pieces read out of GearData, the
-- item level dungeons go up to, each slot's pieces scored where the goal shows every slot (the
-- raids' stage, or the weights' goal before raids), then the rest (Finish). Run in one go, or a few
-- a frame (Goal.Read with `later`). { key, out, steps, i, raids }; nil steps for a goal there's
-- nothing to work out for (no weights).
local function Job(spec, build, cheap, draft, key, now, raids)
    local weights = Gear.Weights(spec)
    local _, classFile, classID = UnitClass("player")
    local out = { stamp = Gear.planStamp, goalStamp = key.goalStamp, spec = spec, build = build, cheap = cheap, drafted = key.drafted,
                  at = now, waiting = 0, arrived = Gear.arrived }
    local job = { key = key, out = out, i = 1, raids = raids }
    if not (weights and ns.GearData) then
        out.noWeights = true
        return job
    end
    local ctx = Context(weights)
    local steps, types = {}, {}
    for _, slot in ipairs(Gear.SLOTS) do
        for _, list in ipairs({ slot.types, Types(slot, ctx) }) do
            for _, invType in ipairs(list) do
                if not types[invType] then
                    types[invType] = true
                    steps[#steps + 1] = function() Pool(ctx, invType) end
                end
            end
        end
    end
    steps[#steps + 1] = function()
        ctx.ceiling = Ceiling(ctx)
        ctx.total = Gear.WornTotal(weights)
    end
    local upTo = raids and Goal.RAIDS or (not HasSet(classFile, spec, build) and Goal.BEFORE) or nil
    for _, slot in ipairs(upTo and Gear.SLOTS or {}) do
        steps[#steps + 1] = function() ListOf(ctx, slot, upTo) end
    end
    steps[#steps + 1] = function() Finish(out, ctx, spec, build, cheap, draft, classFile, raids) end
    job.steps = steps
    return job
end

-- Runs a job's steps: all of them, or while `ms` haven't gone (one at least). True once it's done.
local function Run(job, ms)
    local started = debugprofilestop()
    local steps = job.steps or {}
    while job.i <= #steps do
        steps[job.i]()
        job.i = job.i + 1
        if ms and debugprofilestop() - started >= ms then break end
    end
    return job.i > #steps
end

-- Whether a goal (or a job's key) is for what `key` asks: the same plans (as Stamp counts them), spec,
-- set and change.
local function Same(read, key)
    return read and read.goalStamp == key.goalStamp and read.spec == key.spec and read.build == key.build and read.cheap == key.cheap
        and read.drafted == key.drafted
end

-- What a kept goal is checked against: Gear.planStamp, which moves with anything the plans are worked
-- out from. Picking another spec moves it too, as the plans near your level are weighed by the spec,
-- but a goal is for one spec and kept for it apart, and a spec picked changes nothing a spec's goal is
-- worked out from (the set it's put on is the one Goal.Read is asked for): so a move made by picking a
-- spec alone leaves every spec's kept goal good, and any other move makes them all out of date.
local goalStamp, seenStamp = 0, nil
local function Stamp()
    local stamp = PlanStamp()
    if stamp ~= seenStamp then goalStamp, seenStamp = goalStamp + 1, stamp end
    return goalStamp
end
local setSpec = Gear.SetSpec
if setSpec then
    function Gear.SetSpec(...)
        Stamp()
        setSpec(...)
        seenStamp = Gear.planStamp
    end
end

-- The goal being worked out a few steps a frame, and those to tell when it's done.
local job, told
local SPREAD_MS = 6

-- Whether a kept goal still holds while the game owes it items: nothing owed for what's shown (the stage
-- before raids alone where `beforeOnly`, else the whole goal), or worked out this very frame, or under
-- Gear.RETRY seconds old with nothing it waits on come since. Before raids that's one of that stage's own
-- pieces: the raids' stage asks for about 2,000, and the stage before raids isn't worked out for each.
-- A goal's moment (`at`) is when it was done, so the page drawn as it's told the goal is in has it kept.
local function Fresh(read, now, beforeOnly)
    local owed = read.waiting
    if beforeOnly and read.waitingBefore then owed = read.waitingBefore end
    if read.at == now then return true end
    if Goal.Revived(read, beforeOnly) then return false end
    if owed == 0 then return true end
    if now - read.at >= (Gear.RETRY or 0) then return false end
    if beforeOnly and read.owedBefore and Gear.CameAfter then
        for id in pairs(read.owedBefore) do
            if Gear.CameAfter(id, read.arrived) then return false end
        end
        return true
    end
    return read.arrived == Gear.arrived
end

-- Whether everything a kept goal waits on from the game has come since it was worked out (or been given
-- up on, or is loaded now): it's then out of date, and worked out again once, before it's shown. The stage
-- before raids alone where `beforeOnly`. False for a goal that waits on nothing on its way.
function Goal.Settled(read, beforeOnly)
    local ids = read and (beforeOnly and read.comingBefore or read.coming)
    if not ids or next(ids) == nil then return false end
    for id, how in pairs(ids) do
        if not (Gear.CameAfter(id, read.arrived) or Gear.GivenUp(id) or (how ~= "loaded" and Cached(id))) then return false end
    end
    return true
end

-- The pieces a kept goal gave up waiting for (before raids alone where `beforeOnly`), as a list.
local function GivenUpOf(read, beforeOnly)
    return read and (beforeOnly and read.gaveUpBefore or read.gaveUp) or nil
end
-- Whether a piece a kept goal gave up waiting for has come since it was worked out: it's then worked
-- out again with it. Nothing is looked at while nothing asked for has come.
function Goal.Revived(read, beforeOnly)
    local ids = GivenUpOf(read, beforeOnly)
    if not (ids and ids[1]) or read.arrived == Gear.arrived then return false end
    for _, id in ipairs(ids) do
        if Gear.CameAfter(id, read.arrived) then return true end
    end
    return false
end
-- The pieces a kept goal gave up waiting for, asked for again a few at a time, now and then, a few
-- times over (Gear.ReaskGivenUp): the game may only have been slow, and nothing else asked for them,
-- so their names said "..." for good. True while some are still to be asked for later.
function Goal.AskGivenUp(read, beforeOnly)
    local ids = GivenUpOf(read, beforeOnly)
    if not (ids and ids[1] and Gear.ReaskGivenUp) then return false end
    return Gear.ReaskGivenUp({ { gaveUp = ids } })
end

-- What a kept goal waits on and hasn't come asked of the game again (once its last ask has had its two
-- seconds), so a piece the game never sends is given up on in the end, and the goal can settle.
function Goal.AskAgain(read, beforeOnly)
    local ids = read and (beforeOnly and read.comingBefore or read.coming)
    for id, how in pairs(ids or {}) do
        if not (Gear.CameAfter(id, read.arrived) or Gear.GivenUp(id) or (how ~= "loaded" and Cached(id))) then
            -- One already loaded gives no event: each look counts as an ask, so it's given up on in the
            -- end, and once it reads it's like one that came (the goal can settle on it).
            if how == "loaded" then
                local entry = Gear.Lookup(id)
                local need = (entry and entry.skilled) and Gear.SkillNeed(id) or false
                if Gear.Stats(id) and need ~= nil then ids[id] = true end
            else
                Gear.Stats(id)
            end
        end
    end
end

-- { [Goal.BEFORE] = stage, [Goal.RAIDS] = stage, waiting, waitingBefore, ceiling, set, lists }, or
-- { noWeights = true } for a spec with no weights. `waiting` counts the items still owed by the game,
-- `waitingBefore` those the stage before raids owes. A stage: { rows, done, slots, runs, other,
-- unknown }; a row: { slot, label, equip, worn, goal, done, taken, none, unknown, gains, share,
-- pick (a set's piece) }. `build` and `cheap` choose the set (the tree's own build, full, by
-- default); `set` says which it is: { builds, key, name, cheap, hasCheap }, nil with none.
-- `draft`, where given, is 17 IDs in the sets' order: a change to the set not yet saved, read in
-- the set's place.
--
-- With `later` (a function), a goal that isn't kept is worked out a few steps a frame, SPREAD_MS
-- at most a frame, rather than in the asking: what's kept for the same set meanwhile is given (one
-- still waiting on items), or nil when there's none, and `later` is called once it's done. A goal
-- in one go was 30 to 60 ms in one frame.
--
-- `raids` false leaves the raids' stage out (no [Goal.RAIDS]) where it isn't kept already: it scores
-- every piece a 60 of your class could wear, about 2,000 items to ask the game for, where the set
-- before raids asks for its own 17. nil works out both. Asked for the stage before raids alone, a kept
-- goal holds while only its raids' stage owes items (Fresh).
--
-- `asKept` (the page): one kept for the same plans, spec, set and change is given as it is while the game
-- is still sending what it waits on, and worked out again once everything has come (Goal.Settled): never
-- for each item, and the goal given is then the new one, nil until it's in. A switch to another stage or
-- spec works nothing out where its goal is kept.
--
-- The second value is true where what's given is the kept goal while a newer one is worked out (`later`
-- is then called once it's in).
function Goal.Read(spec, build, cheap, draft, later, raids, asKept)
    spec = spec or Gear.Spec()
    cheap = cheap and true or false
    local key = { goalStamp = Stamp(), spec = spec, build = build, cheap = cheap, drafted = draft and table.concat(draft, ",") or "" }
    local now = GetTime and GetTime()
    local kept = keptBy[spec]
    local beforeOnly = raids == false
    -- A goal kept with its raids' stage keeps it when it's worked out again.
    raids = raids ~= false or (Same(kept, key) and kept[Goal.RAIDS] ~= nil)
    local function Has(read) return Same(read, key) and (not raids or read.noWeights or read[Goal.RAIDS] ~= nil) end
    local settled = false
    if Has(kept) and now and kept.at and now - kept.at < KEEP then
        if asKept then
            settled = Goal.Settled(kept, beforeOnly) or Goal.Revived(kept, beforeOnly)
            if not settled then return kept end
        elseif Fresh(kept, now, beforeOnly) then
            return kept
        end
    end
    if not (job and Same(job.key, key) and (job.raids or not raids)) then
        job, told = Job(spec, build, cheap, draft, key, now, raids), {}
    end
    local Compat = ns.Compat
    if not (later and Compat and Compat.After) then
        Run(job)
        kept, job = job.out, nil
        keptBy[spec] = kept
        return kept
    end
    told[#told + 1] = later
    if not job.going then
        job.going = true
        local mine = job
        local function Step()
            if job ~= mine then return end
            local started = debugprofilestop()
            local done = Run(mine, SPREAD_MS)
            if ns.Timed then ns.Timed("Gear goal, working out", started) end
            if not done then return Compat.After(0, Step) end
            if GetTime then mine.out.at = GetTime() end
            keptBy[mine.key.spec], job = mine.out, nil
            local list = told
            told = {}
            -- Each asker once, however often it asked meanwhile.
            local called = {}
            for _, fn in ipairs(list) do
                if not called[fn] then
                    called[fn] = true
                    fn()
                end
            end
        end
        Compat.After(0, Step)
    end
    kept = keptBy[spec]
    if Has(kept) and not settled then return kept, true end
    return nil
end

-- The goal At 60 last worked out for the set chosen now (the Gear plan's spec, the build and full or cheap
-- kept for the character, no change waiting), while nothing it's worked out from has moved since; else nil.
-- Nothing is worked out or asked of the game: for a card that shows only what At 60 already has.
function Goal.KeptRead()
    local spec = Gear.Spec()
    local keptChoice = ns.char and type(ns.char.prebis) == "table" and ns.char.prebis or {}
    local read = keptBy[spec]
    local key = { goalStamp = Stamp(), spec = spec, build = keptChoice.build or keptChoice.base,
                  cheap = keptChoice.cheap and true or false, drafted = "" }
    if read and not read.noWeights and Same(read, key) and read[Goal.BEFORE] then return read end
    return nil
end

-- Sets before raids asked of the game ahead, so At 60 has their pieces' names and stats in when it's
-- shown, rather than asking for them as it's drawn and showing "..." until the game sends them.
-- Each set once a session, full or cheap as you have it; a place only the other side can get is left
-- out, as the piece standing in for it is the weights' best there, worked out only when the set is
-- shown. An item already in is not asked for, nothing is scored, and the sets are asked a set a frame.
local askedAhead = {}
local function NoEstimate() return nil end
-- A set's IDs to ask for, the first time it's asked: one of WoWSims' builds from your side.
local function AheadIds(classFile, b, cheap, side)
    local key = table.concat({ classFile or "", b.key, side, (cheap and b.cheap) and 1 or 0 }, ":")
    if askedAhead[key] then return nil end
    askedAhead[key] = true
    return (IdsOf(b, cheap, side, NoEstimate))
end
-- Asks for each list of IDs in `sets`, one list a frame.
local function AskSets(sets)
    local load = C_Item.RequestLoadItemDataByID
    local cached = C_Item.IsItemDataCachedByID
    local get = C_Item.GetItemInfo or GetItemInfo
    local function Ask(n)
        for _, id in ipairs(sets[n]) do
            local have = (cached and cached(id)) or (not cached and get and get(id))
            if id > 0 and not have then load(id) end
        end
        local function Next() Ask(n + 1) end
        if sets[n + 1] then ns.Compat.After(0, ns.Safe and ns.Safe(Goal, Next) or Next) end
    end
    if sets[1] then Ask(1) end
end

-- The set At 60 will show first, asked for while the Gear plan shows Near your level (the page calls
-- this as it paints it, for the spec on the Gear plan's top): the set as the goal chooses it, one of
-- yours or WoWSims' build for the tree, the same 16 or 17 IDs. Picking At 60 then finds its names in.
function Goal.AskOwn(spec, build, cheap)
    if not (C_Item and C_Item.RequestLoadItemDataByID) then return end
    cheap = cheap and true or false
    local own = build and Goal.OwnSet(build)
    local ids
    if own then
        local key = "own:" .. table.concat(own.ids or {}, ",")
        if not askedAhead[key] then
            askedAhead[key] = true
            ids = own.ids or {}
        end
    else
        local _, classFile = UnitClass("player")
        local specBuilds, start = Goal.SpecBuilds(classFile, spec)
        local chosen = SpecBuild(specBuilds, start, build)
        ids = chosen and AheadIds(classFile, chosen, cheap, Side())
    end
    if ids then AskSets({ ids }) end
end

-- The other specs' sets, asked for while At 60 has what it shows (the page calls this once nothing
-- before raids is owed): picking a spec on the Gear plan's top puts At 60 on that spec's own WoWSims
-- build, and its pieces are then in already. Each spec's own set alone (16 or 17 items).
function Goal.AskAhead(spec, cheap)
    if not (C_Item and C_Item.RequestLoadItemDataByID) then return end
    cheap = cheap and true or false
    local _, classFile = UnitClass("player")
    local side = Side()
    local sets = {}
    for other = 1, 3 do
        if other ~= spec then
            local builds, start = Goal.SpecBuilds(classFile, other)
            for _, b in ipairs(builds or {}) do
                local ids = b.key == start and AheadIds(classFile, b, cheap, side)
                if ids then sets[#sets + 1] = ids end
            end
        end
    end
    AskSets(sets)
end
