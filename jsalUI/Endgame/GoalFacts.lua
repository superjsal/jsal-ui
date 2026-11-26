-- The Endgame page's goal at 60, below level 60, worked out from the Gear plan's own reading of your set
-- (GearGoal.Summary, the one YOUR SET and Home at 60 read) and its sources (GearGoal.From): the pieces you
-- don't wear yet, each with the level it needs; where they come from, by kind; the one sentence on how far
-- the first one is; how many open at each level from yours to 60; and the next few, each with where it's got.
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
Facts.NO_VENDOR = "A vendor, where isn't known"
local function VendorOf(place, e)
    local named = (place or ""):match("^(.-) · ") or (place ~= "" and place)
    if named then return named end
    local city = Facts.SoldCity(e)
    return city and ("A vendor in " .. city) or Facts.NO_VENDOR
end

-- A piece's level as the card's lists show it: the level, "any" for one that needs none, "not known"
-- for one no source gives a level for.
function Facts.LevelText(p)
    if p.unknown then return "not known" end
    return p.req > 0 and tostring(p.req) or "any"
end

-- A vendor's line: the highest level its pieces need, of those whose level is known.
function Facts.VendorLevel(v)
    if v.level > 0 then return ("at %d"):format(v.level) end
    return v.unknown and "level not known" or "any level"
end

local function ByLevel(a, b)
    if a.req ~= b.req then return a.req < b.req end
    return a.id < b.id
end

-- The goal from a summary: { name, own, of, at, empty, chosen, open (slots with no piece chosen),
-- pieces = { { id, e, req, quality, label, from, how } },
-- dungeons = { { name, level, dungeon, pieces } }, quests, crafted, vendors = { { name, level, pieces } },
-- elsewhere, unknown }. A piece with no known level (GearData's `nolevel`, or one it doesn't have) is
-- `unknown`: it stands at 60 on the road and is never one that can be had now.
function Facts.Read(s)
    local Goal = ns.GearGoal
    local chosen = s.chosen or s.of or 0
    local out = { name = s.name, own = s.own, of = s.of or 0, at = s.at or 0, empty = s.empty, pieces = {},
                  chosen = chosen, open = math.max(0, (s.of or 0) - chosen),
                  dungeons = {}, quests = {}, crafted = {}, vendors = {}, elsewhere = {}, unknown = {} }
    local dungeons, vendors = {}, {}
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
                -- The first place it drops; a dungeon's level is the one it's tuned to.
                local run = from.runs[1]
                local d = dungeons[run.name]
                if not d then
                    d = { name = run.name, level = run.dungeon and run.dungeon.level, dungeon = run.dungeon, pieces = {} }
                    dungeons[run.name] = d
                    out.dungeons[#out.dungeons + 1] = d
                end
                p.how = run.boss
                d.pieces[#d.pieces + 1] = p
            elseif from.kind == "crafted" then
                p.how = (from.craft and from.craft ~= "") and from.craft or "Crafted"
                out.crafted[#out.crafted + 1] = p
            elseif from.kind == "quest" then
                p.how = place ~= "" and place or "a quest"
                out.quests[#out.quests + 1] = p
            elseif from.kind == "vendor" then
                local name = VendorOf(place, e)
                local v = vendors[name]
                if not v then
                    v = { name = name, place = place, level = 0, pieces = {} }
                    vendors[name] = v
                    out.vendors[#out.vendors + 1] = v
                end
                if p.unknown then v.unknown = true else v.level = math.max(v.level, p.req) end
                v.pieces[#v.pieces + 1] = p
            elseif (from.kind == "zone" and place ~= "") or from.kind == "pvp" then
                p.how = from.text
                out.elsewhere[#out.elsewhere + 1] = p
            else
                -- A drop with no place, or no source at all: said as such, never guessed.
                out.unknown[#out.unknown + 1] = p
            end
        end
    end
    table.sort(out.pieces, ByLevel)
    for _, list in ipairs({ out.quests, out.crafted, out.elsewhere, out.unknown }) do table.sort(list, ByLevel) end
    for _, group in ipairs(out.dungeons) do table.sort(group.pieces, ByLevel) end
    for _, group in ipairs(out.vendors) do table.sort(group.pieces, ByLevel) end
    table.sort(out.dungeons, function(a, b)
        if (a.level or 99) ~= (b.level or 99) then return (a.level or 99) < (b.level or 99) end
        return a.name < b.name
    end)
    table.sort(out.vendors, function(a, b) return a.name < b.name end)
    return out
end

-- An item's name as the Endgame page draws it: the game's (the gear data ships none), or nil while the
-- game hasn't loaded the item. Each one drawn without is noted, and the page draws again when it comes in.
ns.EndgameMissing = ns.EndgameMissing or {}
function ns.EndgameItemName(id)
    local name = Compat.ItemName(id)
    if not name and id then ns.EndgameMissing[id] = true end
    return name
end

-- An item's name, or "a piece" while the game hasn't loaded it.
local function Named(id)
    return ns.EndgameItemName(id) or "a piece"
end

-- How far the first piece is, in one sentence, from what can be had now: "The first is 8 levels away:
-- Mark of Fordring at 52. Most open from 56 to 60." `link(id, name)` writes a piece's name (in its
-- colour on the card).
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
-- had now, nor as the first: the sentence says how many such there are, after the rest.
function Facts.SentenceOf(g, pieces, level, link)
    local now, later, unknown = {}, {}, {}
    for _, p in ipairs(pieces) do
        if p.unknown then unknown[#unknown + 1] = p
        elseif p.req <= level then now[#now + 1] = p else later[#later + 1] = p end
    end
    local known = #now + #later
    -- Most of what's left: from the first quarter of it on, to the last.
    local function Most(list)
        if #list == 0 then return nil end
        local low, high = list[math.max(1, math.floor(#list / 4) + 1)].req, list[#list].req
        if #list == 1 then return ("It opens at %d."):format(high) end
        if low == high then return ("%s open at %d."):format(#list == known and "All" or "The rest", high) end
        return ("%s open from %d to %d."):format(#list == known and "Most" or "The rest", low, high)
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
    if known == 0 then return Unknown(nil) end
    if #now == 0 then
        local first = later[1]
        local away = first.req - level
        local words = ("The first is %d level%s away: %s at %d."):format(away, away == 1 and "" or "s", link(first.id, Named(first.id)), first.req)
        local rest = {}
        for i = 2, #later do rest[#rest + 1] = later[i] end
        local most = Most(#rest > 0 and later or {})
        return Unknown(most and (words .. " " .. most) or words)
    end
    if #later == 0 then
        return Unknown(#now == 1 and ("%s can be had now."):format(link(now[1].id, Named(now[1].id)))
            or ("All %d can be had now, starting with %s."):format(#now, link(now[1].id, Named(now[1].id))))
    end
    local lead = #now == 1 and ("%s can be had now."):format(link(now[1].id, Named(now[1].id)))
        or ("%d can be had now, %s first."):format(#now, link(now[1].id, Named(now[1].id)))
    return Unknown(lead .. " " .. Most(later))
end

-- How many pieces open at each level from `level` to 60: { [level] = count }. One that can be had now counts
-- at your level, one whose level isn't known at 60.
function Facts.Counts(pieces, level)
    local from = math.min(level, Facts.CAP - 1)
    local at = {}
    for _, p in ipairs(pieces) do
        local l = math.max(from, math.min(Facts.CAP, p.req))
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
    return "Where it comes from isn't known"
end

-- The pieces the card names: the `n` soonest by level (one whose level isn't known after the rest), a level's
-- ties going to the one whose place opens soonest (a dungeon's level), then by ID. Returns them, and how many
-- of all the pieces can be had now.
function Facts.Next(g, level, n)
    local list, now = {}, 0
    for _, p in ipairs(g.pieces) do
        list[#list + 1] = p
        if not p.unknown and p.req <= level then now = now + 1 end
    end
    local function Opens(p)
        local run = p.from and p.from.kind == "run" and p.from.runs and p.from.runs[1]
        return run and run.dungeon and run.dungeon.level or p.req
    end
    table.sort(list, function(a, b)
        if (a.unknown and 1 or 0) ~= (b.unknown and 1 or 0) then return not a.unknown end
        if a.req ~= b.req then return a.req < b.req end
        if Opens(a) ~= Opens(b) then return Opens(a) < Opens(b) end
        return a.id < b.id
    end)
    for i = #list, n + 1, -1 do list[i] = nil end
    return list, now
end
