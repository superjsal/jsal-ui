-- The Journal's Summary at level 60: its road goes on past 60 as one more stretch, SINCE 60, a dot a
-- night (a day with time in a dungeon or raid) as big as that time, the night with the most bosses green,
-- a red mark for each death; pointing at one says where, the bosses, the time and the wipes. Its time is
-- the time in dungeons each night, over the days kept. The nights come from Journal\Nights.lua (or,
-- pretending to be 60, made up). Also the Story's words for a night.
local _, ns = ...
local Compat = ns.Compat

local S60 = { DAYS = 60 }
ns.JournalSince60 = S60

local Hours = Compat.Hours
S60.Hours = Hours

-- "1 boss", "13 bosses".
function S60.Bosses(n)
    n = n or 0
    return ("%d boss%s"):format(n, n == 1 and "" or "es")
end

-- "no wipes", "1 wipe", "3 wipes".
function S60.Wipes(n)
    n = n or 0
    if n == 0 then return "no wipes" end
    return ("%d wipe%s"):format(n, n == 1 and "" or "s")
end

-- "died once", "died twice", "died 3 times", or nil.
function S60.Died(n)
    n = n or 0
    if n == 0 then return nil end
    return n == 1 and "died once" or n == 2 and "died twice" or ("died %d times"):format(n)
end

local function DayKey(t) return date("%Y%m%d", t) end

-- The days from the one you reached 60 to today (the last 60 of them at most), each with its nights:
-- { t, key, secs, kills, wipes, deaths, places = { names }, nights = { nights } }.
function S60.Days(data, now)
    now = now or Compat.ServerTime()
    local since = data.since60 or now
    local first = math.max(since, now - (S60.DAYS - 1) * 86400)
    local days, byKey = {}, {}
    local t = first
    while DayKey(t) <= DayKey(now) and #days < S60.DAYS do
        local d = { t = t, key = DayKey(t), secs = 0, kills = 0, wipes = 0, deaths = 0, places = {}, nights = {} }
        days[#days + 1] = d
        byKey[d.key] = d
        t = t + 86400
    end
    for _, n in ipairs(data.nights or {}) do
        local d = byKey[DayKey(n.at or 0)]
        if d then
            d.secs = d.secs + (n.secs or 0)
            d.kills, d.wipes, d.deaths = d.kills + (n.kills or 0), d.wipes + (n.wipes or 0), d.deaths + (n.deaths or 0)
            d.nights[#d.nights + 1] = n
            local seen = false
            for _, p in ipairs(d.places) do if p == n.place then seen = true end end
            if not seen and n.place then d.places[#d.places + 1] = n.place end
        end
    end
    return days
end

-- How many nights since 60, of those kept.
function S60.NightsSince(data)
    local n = 0
    for _, night in ipairs(data.nights or {}) do
        if not data.since60 or (night.at or 0) >= data.since60 then n = n + 1 end
    end
    return n
end

-- Kills of the bosses kept (the Summary's count is never less).
function S60.Kills(data)
    local n = 0
    for _, b in pairs(data.bosses or {}) do n = n + (b.kills or 0) end
    return n
end

-- Bosses killed for the first time at 60.
function S60.FirstKills(data)
    local n = 0
    for _, b in pairs(data.bosses or {}) do
        if b.first and (b.lv or 0) >= 60 then n = n + 1 end
    end
    return n
end

-- The road's SINCE 60 stretch: the nights (each a day of the chart that had one, oldest first, with its
-- time, bosses, wipes, deaths and places, the one with the most bosses marked `best`), and over all of
-- them the time, bosses and deaths, the place with the most time ("mostly"), and the bosses first killed
-- at 60 (their names from the dungeon data, a raid's marked).
function S60.Road(data, now)
    now = now or Compat.ServerTime()
    local out = { nights = {}, secs = 0, kills = 0, deaths = 0, firsts = {} }
    local byPlace, best = {}, nil
    for _, d in ipairs(S60.Days(data, now)) do
        if #d.nights > 0 then
            out.nights[#out.nights + 1] = d
            out.secs, out.kills, out.deaths = out.secs + d.secs, out.kills + d.kills, out.deaths + d.deaths
            if d.kills > 0 and (not best or d.kills >= best.kills) then best = d end
            for _, n in ipairs(d.nights) do
                if n.place then byPlace[n.place] = (byPlace[n.place] or 0) + (n.secs or 0) end
            end
        end
    end
    if best then best.best = true end
    local most = 0
    for place, secs in pairs(byPlace) do
        if secs > most or (secs == most and out.mostly and place < out.mostly) then out.mostly, most = place, secs end
    end
    local N = ns.Journal and ns.Journal.Nights
    for id, b in pairs(data.bosses or {}) do
        local known = N and N.Boss and N.Boss(id)
        if type(b) == "table" and b.first and (b.lv or 0) >= 60 and known and known.name then
            out.firsts[#out.firsts + 1] = { t = b.first, key = DayKey(b.first), name = known.name, id = id, raid = known.dungeon and known.dungeon.raid or nil,
                                            place = known.dungeon and known.dungeon.name or nil }
        end
    end
    table.sort(out.firsts, function(a, b) return a.t < b.t end)
    return out
end

S60.DayKey = DayKey

---------------------------------------------------------------------------
-- The Story's words for a night and its moments.
---------------------------------------------------------------------------
local MUTED, SECONDARY = "|cff9a9688", "|cffc4bfb0"

-- A night's record, by the time it began.
local function NightOf(e)
    local N = ns.Journal and ns.Journal.Nights
    for _, n in ipairs(N and N.List() or {}) do
        if n.at == e.night then return n end
    end
    return nil
end

-- A row's words: a night is "Lower Blackrock Spire · 8 bosses in 1h 52m"; inside a night, a first kill
-- is "First kill: X", with the wipes before it; loot is "Found: X"; a death says what you were fighting.
function S60.StoryText(it)
    local e = it.e
    if e.k == "night" then
        return ("%s  %s·  %s in %s|r"):format(e.s or "A dungeon", SECONDARY, S60.Bosses(e.b), Hours((e.m or 0) * 60))
    end
    if not it.inNight then return it.text end
    if e.k == "boss" and e.boss then
        local wipes = e.wipes or 0
        return ("First kill: %s%s"):format(e.boss, wipes > 0 and ("  %s%s|r"):format(MUTED, wipes == 1 and "after a wipe" or ("after %d wipes"):format(wipes)) or "")
    end
    if e.k == "loot" then return ((it.text or ""):gsub("^[^:]+: ", "Found: ")) end
    if e.k == "death" and e.vs then return ("%s  %sfighting %s|r"):format(it.text or "Died", MUTED, e.vs) end
    return it.text
end

-- The line under a night: who with, wipes, deaths, gold looted.
function S60.StoryMore(e)
    local n = NightOf(e)
    if not n then return nil end
    local parts = {}
    local N = ns.Journal.Nights
    local with = N.With(n.with)
    if with then parts[#parts + 1] = "with " .. with end
    parts[#parts + 1] = S60.Wipes(n.wipes)
    parts[#parts + 1] = S60.Died(n.deaths)
    if (n.gold or 0) > 0 then parts[#parts + 1] = Compat.Coins(n.gold) .. " looted" end
    return table.concat(parts, "  ·  ")
end
