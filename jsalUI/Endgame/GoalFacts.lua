-- The Endgame page's goal at 60, below level 60, worked out from the Gear plan's own reading of your set
-- (GearGoal.Summary, the one YOUR SET and Home at 60 read) and its sources (GearGoal.From): the pieces you
-- don't wear yet, each with the level it needs; the one sentence on how far the first one is; how many open
-- at each level from yours to 60; and the next few, each with where it's got. Only what the card draws.
local _, ns = ...
local Compat = ns.Compat

local Facts = {}
ns.EndgameGoalFacts = Facts

Facts.CAP = 60
Facts.EDGE = 11           -- room at either end of the level line, so a count over 60 or your level stays inside it

-- Where a piece Wowhead names no vendor for is sold (Gear.Entry's `sold`, by zone ID): the city of your side's
-- where both sides' vendors sell it (Ironforge for the Alliance, Orgrimmar for the Horde), else the first, the
-- one with the most vendors (a city of one side only is still where it's sold). Its name is the game's, else
-- the data's; nil when nothing says.
function Facts.SoldCity(e)
    local zones = e and e.sold
    if not zones or #zones == 0 then return nil end
    local side = Compat and Compat.Faction and Compat.Faction()
    local mine = (side == "Alliance" and 1) or (side == "Horde" and 2) or nil
    local pick = zones[1]
    for i = #zones, 1, -1 do
        if mine and zones[i].side == mine then pick = zones[i] end
    end
    local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(pick.zone)
    if Compat and Compat.Plain then name = Compat.Plain(name) end
    if type(name) ~= "string" or name == "" then name = pick.name end
    return name
end

-- A vendor's name, from its place ("Creeg Bothunk · The Barrens"). Wowhead names no vendor for some
-- pieces: the city it's sold in ("A vendor in Ironforge"), else said so, never a bare "A vendor".
Facts.NO_VENDOR = "A vendor, place not known"
local function VendorOf(place, e)
    local named = (place or ""):match("^(.-) · ") or (place ~= "" and place)
    if named then return named end
    local city = Facts.SoldCity(e)
    return city and ("A vendor in " .. city) or Facts.NO_VENDOR
end

-- The level a dungeon's piece can first be had at: the piece's own level, or the level its dungeon opens at when
-- that is later (the line under its name says "from level 54"). nil for one whose level isn't known.
function Facts.OpensAt(p)
    if p.unknown then return nil end
    local run = p.from and p.from.kind == "run" and p.from.runs and p.from.runs[1]
    local open = run and run.dungeon and tonumber(run.dungeon.level) or 0
    return math.max(p.req, open)
end

-- The one level a piece goes by anywhere on the page (its row, the sentence, the strip, what can be had now): the
-- level it opens at, and 60 for one whose level isn't known.
function Facts.At(p)
    return Facts.OpensAt(p) or Facts.CAP
end

-- A piece's level as its row on the card says it: "level 58", "any level" for one that needs none, "level not
-- known" for one no source gives a level for.
function Facts.LevelWords(p)
    local level = Facts.OpensAt(p)
    if not level then return "level not known" end
    return level > 0 and ("level %d"):format(level) or "any level"
end

local function ByLevel(a, b)
    if Facts.At(a) ~= Facts.At(b) then return Facts.At(a) < Facts.At(b) end
    return a.id < b.id
end

-- The goal from a summary: { name, own, of, at, empty, chosen, open (slots with no piece chosen),
-- pieces = { { id, e, req, quality, label, from, how } } }, lowest level first (`how` is the extra line on a
-- piece's tooltip). A piece with no known level (GearData's `nolevel`, or one it doesn't have) is `unknown`:
-- it counts at 60 on the line and is never one that can be had now.
function Facts.Read(s)
    local Goal = ns.GearGoal
    local chosen = s.chosen or s.of or 0
    local out = { name = s.name, own = s.own, of = s.of or 0, at = s.at or 0, empty = s.empty, pieces = {},
                  chosen = chosen, open = math.max(0, (s.of or 0) - chosen) }
    for _, row in ipairs(s.rows or {}) do
        local e = row.goal and row.goal.e
        if e and e.id then
            local from = Goal and Goal.From and Goal.From(e) or { kind = "unknown", runs = {} }
            local req = not e.noLevel and tonumber(e.req) or nil
            local p = { id = e.id, e = e, req = req or Facts.CAP, unknown = req == nil or nil,
                        quality = tonumber(e.quality) or 1, label = row.label, equip = row.equip, from = from }
            out.pieces[#out.pieces + 1] = p
            local place = e.place or ""
            if from.kind == "run" then
                local run = from.runs and from.runs[1]
                p.how = run and run.boss
            elseif from.kind == "crafted" then
                p.how = (from.craft and from.craft ~= "") and from.craft or "Crafted"
            elseif from.kind == "quest" then
                p.how = place ~= "" and place or "a quest"
            elseif (from.kind == "zone" and place ~= "") or from.kind == "pvp" then
                p.how = from.text
            end
            -- What it takes that you don't have yet (a profession, a standing, a PvP rank), after how it's got:
            -- such a piece is never one that can be had now, nor the biggest win (`takes`, Goal.Takes).
            local takes = Goal and Goal.Takes and Goal.Takes(e.id)
            if takes then
                p.takes = takes
                p.how = (p.how and (p.how .. " \194\183 ") or "") .. "needs " .. takes
            end
        end
    end
    table.sort(out.pieces, ByLevel)
    return out
end

-- An item's name as the Endgame page draws it: the game's (the gear data ships none), or nil while the
-- game hasn't loaded the item. Each one drawn without is noted, and the page draws again when it comes in.
ns.EndgameMissing = ns.EndgameMissing or {}
-- Items the game said it has no such thing for (ITEM_DATA_LOAD_RESULT, false): never asked for again.
ns.EndgameRefused = ns.EndgameRefused or {}
function ns.EndgameItemName(id)
    if id and ns.EndgameRefused[id] then return nil end
    local name = Compat.ItemName(id)
    if not name and id then ns.EndgameMissing[id] = true end
    return name
end

-- An item's name, or "a piece" while the game hasn't loaded it.
local function Named(id)
    return ns.EndgameItemName(id) or "a piece"
end

-- How far the first piece is, in one sentence, from what can be had now: "Your first piece: Mark of
-- Fordring at 52, 8 levels away. Most come at levels 56 to 60." `link(id, name)` writes a piece's name (in
-- its colour on the card).
function Facts.Sentence(g, level, link)
    link = link or function(_, name) return name end
    if g.empty then return "Your set has no pieces yet: choose them in the Gear plan." end
    local pieces = g.pieces
    local open = g.open or 0
    -- A set of yours with places still empty says so, and where to fill them.
    local rest = open > 0 and (" %d slot%s still empty: choose %s in the Gear plan."):format(open, open == 1 and " is" or "s are",
        open == 1 and "its piece" or "their pieces") or ""
    if #pieces == 0 then
        if open == 0 then return "You wear every piece of it." end
        local chosen = g.chosen or 0
        return ("You wear the %s chosen."):format(chosen == 1 and "piece" or (chosen .. " pieces")) .. rest
    end
    return Facts.SentenceOf(g, pieces, level, link) .. rest
end

-- The sentence for the pieces still to get. One whose level isn't known is never counted as one that can be
-- had now, nor as the first: the sentence says how many such there are, after the rest. Nor is one whose level
-- you have but that takes what you don't have yet (`takes`: a profession, a standing, a PvP rank): the sentence
-- names it last, with what it needs.
function Facts.SentenceOf(g, pieces, level, link)
    local now, later, unknown, waits = {}, {}, {}, {}
    for _, p in ipairs(pieces) do
        if p.unknown then unknown[#unknown + 1] = p
        elseif p.takes and Facts.At(p) <= level then waits[#waits + 1] = p
        elseif Facts.At(p) <= level then now[#now + 1] = p else later[#later + 1] = p end
    end
    local function Waits(words)
        if #waits == 0 then return words end
        local first = link(waits[1].id, Named(waits[1].id))
        local tail = #waits == 1 and ("%s needs %s first."):format(first, waits[1].takes)
            or ("%s needs %s first, and %d more need%s something you don't have yet."):format(first, waits[1].takes,
                #waits - 1, #waits == 2 and "s" or "")
        return words and (words .. " " .. tail) or tail
    end
    local known = #now + #later
    -- Most of what's left: from the first quarter of it on, to the last.
    local function Most(list)
        if #list == 0 then return nil end
        local low, high = Facts.At(list[math.max(1, math.floor(#list / 4) + 1)]), Facts.At(list[#list])
        if #list == 1 then return ("It comes at %d."):format(high) end
        if low == high then return ("%s come at %d."):format(#list == known and "All" or "The rest", high) end
        return ("%s come at levels %d to %d."):format(#list == known and "Most" or "The rest", low, high)
    end
    local function Unknown(words)
        if #unknown == 0 then return words end
        local tail
        if known == 0 then
            tail = #unknown == 1 and ("%s has no known level yet."):format(link(unknown[1].id, Named(unknown[1].id)))
                or ("None of the %d has a known level yet."):format(#unknown)
        else
            tail = #unknown == 1 and ("%s has no known level."):format(link(unknown[1].id, Named(unknown[1].id)))
                or ("%d have no known level."):format(#unknown)
        end
        return words and (words .. " " .. tail) or tail
    end
    if known == 0 then return Waits(Unknown(nil)) end
    if #now == 0 then
        local first = later[1]
        local at = Facts.At(first)
        local away = at - level
        local words = ("Your first piece: %s at %d, %d level%s away."):format(link(first.id, Named(first.id)), at, away, away == 1 and "" or "s")
        local rest = {}
        for i = 2, #later do rest[#rest + 1] = later[i] end
        local most = Most(#rest > 0 and later or {})
        return Waits(Unknown(most and (words .. " " .. most) or words))
    end
    if #later == 0 then
        return Waits(Unknown(#now == 1 and ("You can get %s now."):format(link(now[1].id, Named(now[1].id)))
            or ("You can get all %d now, starting with %s."):format(#now, link(now[1].id, Named(now[1].id)))))
    end
    local lead = #now == 1 and ("You can get %s now."):format(link(now[1].id, Named(now[1].id)))
        or ("You can get %d now, starting with %s."):format(#now, link(now[1].id, Named(now[1].id)))
    return Waits(Unknown(lead .. " " .. Most(later)))
end

-- How many pieces open at each level from `level` to 60: { [level] = count }. One that can be had now counts
-- at your level, one whose level isn't known at 60, and so does one whose level you have that takes what you
-- don't have yet (`takes`): it isn't one you can get now.
function Facts.Counts(pieces, level)
    local from = math.min(level, Facts.CAP - 1)
    local at = {}
    for _, p in ipairs(pieces) do
        local l = math.max(from, math.min(Facts.CAP, Facts.At(p)))
        if p.takes and Facts.At(p) <= level then l = Facts.CAP end
        at[l] = (at[l] or 0) + 1
    end
    return at
end

-- Where a level stands on the line from `level` to 60, in a strip `width` wide.
function Facts.LevelX(l, level, width)
    local from = math.min(level, Facts.CAP - 1)
    return (l - from) / (Facts.CAP - from) * (width - 2 * Facts.EDGE) + Facts.EDGE
end

-- Where a piece comes from, in the words under its name on the card: "Blackrock Depths, from level 48",
-- "Quest: In Dreams", "Crafted, Blacksmithing", "Sold by Pix Xizzix in Stranglethorn Vale", "A vendor in
-- Ironforge", "A drop: Dragonmaw Centurion, Wetlands", "Where it comes from isn't known".
function Facts.Where(p)
    local from, e = p.from or {}, p.e or {}
    local place = e.place or ""
    if from.kind == "run" then
        local run = from.runs and from.runs[1] or {}
        local level = run.dungeon and run.dungeon.level
        local name = run.name or (run.dungeon and run.dungeon.name) or "A dungeon"
        return level and ("%s, from level %d"):format(name, level) or name
    elseif from.kind == "crafted" then
        return from.text or ((from.craft and from.craft ~= "") and ("Crafted, " .. from.craft) or "Crafted")
    elseif from.kind == "quest" then
        return place ~= "" and ("Quest: " .. place) or "A quest"
    elseif from.kind == "vendor" then
        local who, where = place:match("^(.-) · (.*)$")
        if who then return ("Sold by %s in %s"):format(who, where) end
        if place ~= "" then return "Sold by " .. place end
        return VendorOf(place, e)
    elseif from.kind == "zone" and place ~= "" then
        return "A drop: " .. (place:gsub(" · ", ", "))
    elseif from.kind == "pvp" then
        return from.text or "PvP"
    end
    -- What none of those words (a world drop, a drop with no place) is read as the Gear plan reads it, through
    -- its one door for an item's source: the card never says "isn't known" for a piece the plan has a source for.
    local plain = ns.Gear and ns.Gear.PlainSource and p.e and ns.Gear.PlainSource(p.e) or ""
    if plain ~= "" then return plain end
    return "Where it comes from isn't known"
end

-- The pieces the card names: the `n` soonest by the level they open at (one that takes what you don't have yet
-- after those, one whose level isn't known after the rest), a level's ties by ID. Returns them, and how many
-- of all the pieces can be had now (never one that takes something).
function Facts.Next(g, level, n)
    local list, now = {}, 0
    for _, p in ipairs(g.pieces) do
        list[#list + 1] = p
        if not p.unknown and not p.takes and Facts.At(p) <= level then now = now + 1 end
    end
    table.sort(list, function(a, b)
        if (a.unknown and 1 or 0) ~= (b.unknown and 1 or 0) then return not a.unknown end
        if (a.takes and 1 or 0) ~= (b.takes and 1 or 0) then return not a.takes end
        if Facts.At(a) ~= Facts.At(b) then return Facts.At(a) < Facts.At(b) end
        return a.id < b.id
    end)
    for i = #list, n + 1, -1 do list[i] = nil end
    return list, now
end

-- Where a piece comes from, short, for the words beside its name on the goal's next pieces: a dungeon's name
-- (the level it opens at is at the line's right), else as Where says it.
function Facts.Short(p)
    if p.takes then return "needs " .. p.takes end
    local from = p.from or {}
    if from.kind == "run" then
        local run = from.runs and from.runs[1] or {}
        return run.name or (run.dungeon and run.dungeon.name) or "A dungeon"
    end
    return Facts.Where(p)
end

-- A vendor's group for the VENDORS card: "Pix Xizzix, Stranglethorn Vale" for a named one; the city it's sold in
-- where Wowhead names none ("Vendors in Ironforge", VendorOf's city); else "Other vendors".
Facts.OTHER_VENDORS = "Other vendors"
local function VendorGroup(p)
    local e = p.e or {}
    local place = e.place or ""
    local who, where = place:match("^(.-) · (.*)$")
    if who then return who .. ", " .. where end
    if place ~= "" then return place end
    local city = Facts.SoldCity(e)
    if city and VendorOf(place, e) ~= Facts.NO_VENDOR then return "Vendors in " .. city end
    return Facts.OTHER_VENDORS
end

-- Which of the three cards' groups a piece goes in: "run", "vendor", "quest", "crafted", "pvp", "drop" (a drop with
-- a place, a world drop, or what the Gear plan's PlainSource names for a source not otherwise known), or "unknown".
function Facts.Group(p)
    local kind = p.from and p.from.kind or "unknown"
    if kind == "run" or kind == "vendor" or kind == "quest" or kind == "crafted" or kind == "pvp" then return kind end
    -- A piece of a raid not open yet (Goal.From's "raid", which a set may keep) is a raid's piece, as one of a raid
    -- in the guide is.
    if kind == "raid" then return "run" end
    if kind == "unknown" then
        local plain = ns.Gear and ns.Gear.PlainSource and p.e and ns.Gear.PlainSource(p.e) or ""
        if plain == "" then return "unknown" end
    end
    return "drop"
end

-- Where the goal's pieces come from, grouped for the three cards under the goal, from the summary `s` and its
-- goal `g` (Facts.Read): `runs`, a line a piece in the summary's order of dungeons (most pieces first), each
-- { p, dungeon, chance } with the chance only where counted; `vendors`, a group a vendor { name, pieces },
-- named ones in the order their pieces come, "Other vendors" last; `quests`, `crafted`, `drops` (a drop with
-- a place, a world drop) and `pvp`, lists of pieces; and `unknown`, how many no source is known for. Each
-- piece is in one place only, lowest level first.
function Facts.Sources(s, g)
    local byId = {}
    for _, p in ipairs(g.pieces) do byId[p.id] = p end
    local out = { runs = {}, vendors = {}, quests = {}, crafted = {}, drops = {}, pvp = {}, unknown = 0 }
    local seen = {}
    for _, run in ipairs(s and s.runs or {}) do
        for _, piece in ipairs(run.pieces or {}) do
            local id = piece.row and piece.row.goal and piece.row.goal.id
            local p = id and byId[id]
            if p and not seen[id] then
                seen[id] = true
                out.runs[#out.runs + 1] = { p = p, dungeon = run.name, chance = piece.chance }
            end
        end
    end
    local groups, other = {}, nil
    for _, p in ipairs(g.pieces) do
        local kind = not seen[p.id] and Facts.Group(p) or nil
        if kind == "run" then
            local run = p.from.runs and p.from.runs[1] or {}
            out.runs[#out.runs + 1] = { p = p, dungeon = run.name or (run.dungeon and run.dungeon.name) or p.from.raid }
        elseif kind == "vendor" then
            local name = VendorGroup(p)
            local group = groups[name]
            if not group then
                group = { name = name, pieces = {} }
                groups[name] = group
                if name == Facts.OTHER_VENDORS then other = group else out.vendors[#out.vendors + 1] = group end
            end
            group.pieces[#group.pieces + 1] = p
        elseif kind == "quest" then
            out.quests[#out.quests + 1] = p
        elseif kind == "crafted" then
            out.crafted[#out.crafted + 1] = p
        elseif kind == "pvp" then
            out.pvp[#out.pvp + 1] = p
        elseif kind == "unknown" then
            out.unknown = out.unknown + 1
        elseif kind == "drop" then
            out.drops[#out.drops + 1] = p
        end
    end
    if other then out.vendors[#out.vendors + 1] = other end
    return out
end

-- A piece's kind in a word, for the line under BIGGEST WIN AT 60's piece ("Chest · Vendor"): the group the three
-- cards put it in (Facts.Group), so the two never disagree.
local KIND = { run = "Dungeon", quest = "Quest", crafted = "Crafted", vendor = "Vendor", drop = "Drop", pvp = "PvP" }
function Facts.Kind(p)
    return KIND[Facts.Group(p)] or "Where isn't known"
end

-- The goal's piece you don't wear that adds the most over what you wear, from At 60's kept read (Goal.KeptRead:
-- its rows' `share`): { id, e, quality, label, equip, from, share }, or nil where none adds anything. Only one of
-- the pieces the goal card counts (`g`, Facts.Read): never a place At 60 fills with its own estimate (a piece
-- only the other side can get stands in by your stat weights there), which the card leaves out; nor one that
-- takes what you don't have yet (`takes`), which you can't go and get.
function Facts.Biggest(read, g)
    local stage = read and read[ns.GearGoal and ns.GearGoal.BEFORE or 1]
    local counted = {}
    for _, p in ipairs(g and g.pieces or {}) do counted[p.id] = not p.takes end
    local best
    for _, row in ipairs(stage and stage.rows or {}) do
        local share = row.goal and not row.done and not row.estimate and row.goal.id and counted[row.goal.id] and row.share
        if type(share) == "number" and share > 0 and (not best or share > best.share) then
            best = { row = row, share = share }
        end
    end
    if not best then return nil end
    local row, Goal = best.row, ns.GearGoal
    local e = row.goal.e or { id = row.goal.id }
    return { id = row.goal.id, e = e, quality = tonumber(e.quality) or 1, label = row.label, equip = row.equip,
             from = Goal and Goal.From and Goal.From(e) or { kind = "unknown", runs = {} }, share = best.share }
end

-- A share as the Gear plan writes it: "+86%", at least +1%.
function Facts.Percent(share)
    return ("+%d%%"):format(math.max(1, math.floor(share * 100 + 0.5)))
end
