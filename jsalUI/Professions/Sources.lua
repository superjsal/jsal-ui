-- Where a recipe comes from, by name: the vendor who sells it and for how
-- much, the quest that gives it, the mob that drops it, or the container it
-- comes out of. The profession
-- panel's "Not learned yet" list uses it for the line under each recipe, the
-- tooltip and the map pin. The data is in RecipeSources.lua.
local _, ns = ...
local Compat = ns.Compat

local Sources = {}
ns.RecipeSourceText = Sources

local SIDE = { Alliance = 1, Horde = 2 }
local OTHER = { [1] = "Horde", [2] = "Alliance" }

local function Data() return ns.RecipeSources end

-- A zone's name from its area ID, as the game names it.
function Sources.Area(area)
    if not area or area <= 0 then return nil end
    local name = C_Map and C_Map.GetAreaInfo and Compat.Plain(C_Map.GetAreaInfo(area))
    return name ~= "" and name or nil
end

local function With(name, area)
    local zone = Sources.Area(area)
    return zone and (name .. ", " .. zone) or name
end

-- A drop chance kept in tenths of a percent, as words: "4.1%", "under 0.1%".
local function Percent(tenths)
    if tenths < 1 then return "under 0.1%" end
    return ("%d.%d%%"):format(math.floor(tenths / 10), tenths % 10)
end

-- A drop from many's creatures, likeliest first, as { name, zone, chance } each: RecipeSources' w gives how it's
-- worded, then each creature's number in its mobs (every creature kept once, as a name and a zone) and its chance.
local function Droppers(w)
    local data, out = Data(), {}
    local mobs = data and data.mobs or {}
    for i = 2, #w - 1, 2 do
        local name = mobs[w[i] * 2 - 1]
        if name then out[#out + 1] = { name, mobs[w[i] * 2], w[i + 1] } end
    end
    return out
end

-- What a drop from many says, from the chances Wowhead gives (RecipeSources' w): a few creatures by name, bosses,
-- or many with none at 1%, worded from the likeliest's chance ("each" only where every one shown is under 0.1%). Nil
-- where no chance is known (w = true). `names` is how many creatures to name.
local function DropWords(w, names)
    if type(w) ~= "table" then return nil end
    local list = Droppers(w)
    if not list[1] then return nil end
    if w[1] == 3 then
        if list[1][3] < 1 then return "Rare drop from many mobs, under 0.1% each" end
        return ("Rare drop from many mobs, %s at best"):format(Percent(list[1][3]))
    end
    local parts = {}
    for i = 1, math.min(#list, names) do parts[i] = list[i][1] .. " " .. Percent(list[i][3]) end
    return (w[1] == 2 and "Drops from bosses: " or "Drops from ") .. table.concat(parts, ", ")
end

-- The same, short, for the line under a recipe: the likeliest two by name. Nil where no chance is known.
function Sources.DropLine(w) return DropWords(w, 2) end

-- The holidays' names as the game's calendar gives them, in the player's language, by the game's ID for each:
-- read from the calendar's next twelve months the first time a name is asked for, and again a minute on while one
-- is missing (the calendar fills in once the game has sent it). Its words are never compared: a holiday is known
-- by its ID.
local calendarNames, calendarRead, calendarOpened = {}, nil, false
local function ReadCalendar()
    local C = C_Calendar
    if not (C and C.GetNumDayEvents and C.GetDayEvent) then return end
    local now = GetTime and GetTime() or 0
    if calendarRead and now - calendarRead < 60 then return end
    calendarRead = now
    if not calendarOpened and C.OpenCalendar then
        calendarOpened = true
        pcall(C.OpenCalendar)
    end
    for offset = 0, 12 do
        for day = 1, 31 do
            local ok, count = pcall(C.GetNumDayEvents, offset, day)
            count = ok and Compat.Plain(count) or 0
            for i = 1, type(count) == "number" and count or 0 do
                local got, event = pcall(C.GetDayEvent, offset, day, i)
                if got and type(event) == "table" and Compat.Plain(event.calendarType) == "HOLIDAY" then
                    local id, title = Compat.Plain(event.eventID), Compat.Plain(event.title)
                    if type(id) == "number" and type(title) == "string" and title ~= "" then calendarNames[id] = title end
                end
            end
        end
    end
end

-- A holiday's name by the game's ID for it: the calendar's, else the English one the data keeps.
function Sources.EventName(id)
    if not id then return nil end
    if not calendarNames[id] then ReadCalendar() end
    local data = Data()
    return calendarNames[id] or (data and data.events and data.events[id]) or nil
end

-- Whether a holiday is on now, by the game's ID for it: today's events on the game's calendar, read at most once a
-- minute. Today is found by its month, as the calendar may be turned to another, and on a holiday's first and last
-- days by its hours. False where the calendar has nothing for today (not sent yet, or no calendar), so what is
-- offered only during a holiday is left out rather than offered out of season.
local onToday, todayRead = {}, nil
local function Stamp(t)
    if type(t) ~= "table" then return nil end
    local y, m, d = Compat.Plain(t.year), Compat.Plain(t.month), Compat.Plain(t.monthDay)
    if type(y) ~= "number" or type(m) ~= "number" or type(d) ~= "number" then return nil end
    local hour, minute = tonumber(Compat.Plain(t.hour)) or 0, tonumber(Compat.Plain(t.minute)) or 0
    return ((y * 100 + m) * 100 + d) * 10000 + hour * 100 + minute
end
local function ReadToday()
    onToday = {}
    local C, D = C_Calendar, C_DateAndTime
    if not (C and C.GetNumDayEvents and C.GetDayEvent and C.GetMonthInfo and D and D.GetCurrentCalendarTime) then return end
    if not calendarOpened and C.OpenCalendar then
        calendarOpened = true
        pcall(C.OpenCalendar)
    end
    local okNow, today = pcall(D.GetCurrentCalendarTime)
    local now = okNow and Stamp(today) or nil
    local okShown, shown = pcall(C.GetMonthInfo, 0)
    if not (now and okShown and type(shown) == "table" and type(shown.year) == "number" and type(shown.month) == "number") then return end
    local offset, day = (today.year - shown.year) * 12 + today.month - shown.month, today.monthDay
    local ok, count = pcall(C.GetNumDayEvents, offset, day)
    count = ok and Compat.Plain(count) or 0
    for i = 1, type(count) == "number" and count or 0 do
        local got, event = pcall(C.GetDayEvent, offset, day, i)
        if got and type(event) == "table" and Compat.Plain(event.calendarType) == "HOLIDAY" then
            local id, from, to = Compat.Plain(event.eventID), Stamp(event.startTime), Stamp(event.endTime)
            if type(id) == "number" and (not from or from <= now) and (not to or now <= to) then onToday[id] = true end
        end
    end
end
function Sources.HolidayOn(id)
    if not id then return false end
    local now = GetTime and GetTime() or 0
    if not todayRead or now - todayRead >= 60 then
        todayRead = now
        ReadToday()
    end
    return onToday[id] == true
end

-- The holiday a recipe is had during alone, by its name ("Winter Veil"), or nil.
function Sources.Holiday(spell)
    local data = Data()
    local entry = data and data.recipes and data.recipes[spell]
    return entry and entry.h and Sources.EventName(entry.h) or nil
end

-- The same for a piece of gear, by its item ID.
function Sources.HolidayItem(item)
    local data = Data()
    local event = data and data.holiday and data.holiday[item]
    return event and Sources.EventName(event) or nil
end

-- What a holiday's recipe or piece says first: "Only during Winter Veil".
function Sources.During(name) return "Only during " .. name end

-- A recipe's quest as a line, and whether your side can take it.
local function Quest(entry, faction)
    if not entry.q then return nil, false end
    local side, theirs = SIDE[faction], entry.q[3] or 0
    return "Quest: " .. With(entry.q[1], entry.q[2]), theirs == 0 or not side or theirs == side
end

local function OtherSide(faction) return OTHER[SIDE[faction]] or "other side" end

-- The standing a vendor asks for, by the data's number for it.
local STANDING = { [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }

-- A faction's name by its ID: the game's, in the player's language, else the English one the data keeps.
function Sources.FactionName(id)
    if not id then return nil end
    local get = C_Reputation and C_Reputation.GetFactionDataByID
    local info = get and get(id)
    local name = type(info) == "table" and info.name or nil
    if type(name) == "string" and name ~= "" then return name end
    local data = Data()
    return data and data.factions and data.factions[id] or nil
end

-- What the easiest of your side's vendors of a recipe asks besides coin: the standing (4 Friendly to 7
-- Exalted), the faction's ID (nil where the data has none) and that vendor. Nil when one of them sells it for
-- coin alone, when they all want another currency, and when your side has none (an Alliance vendor's
-- standing is nothing a Horde player can use).
function Sources.Asks(spell, faction)
    local data = Data()
    local entry = data and data.recipes[spell]
    if not (entry and entry.s) then return nil end
    local at = {}
    for i = 1, #entry.s, 3 do at[entry.s[i]] = i end
    local least, with, who
    for _, v in ipairs((Sources.Vendors(spell, faction))) do
        local i = at[v.id]
        local asks = i and entry.s[i + 1] or 0
        if asks == 0 then return nil end
        if asks >= 4 and (not least or asks < least) then least, with, who = asks, entry.s[i + 2], v end
    end
    if not (least and STANDING[least]) then return nil end
    return least, with and with > 0 and with or nil, who
end

-- A standing by the data's number for it: "Friendly" to "Exalted".
function Sources.StandingWord(n) return STANDING[n] end

-- Any standing by the data's number for it, the game's own less one: 0 Hated to 7 Exalted.
local STANDINGS = { [0] = "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
function Sources.StandingName(n) return STANDINGS[n] end

-- Your standing with a faction, by its ID, on the data's numbers (3 Neutral, 4 Friendly to 7 Exalted), from the
-- game; nil where the game doesn't say.
function Sources.YourStanding(id)
    if not id then return nil end
    local reaction
    local get = C_Reputation and C_Reputation.GetFactionDataByID
    local info = get and get(id)
    if type(info) == "table" then reaction = info.reaction end
    if type(reaction) ~= "number" or reaction < 1 or reaction > 8 then return nil end
    return reaction - 1
end

-- The same in a few words: "needs Honored with Cenarion Circle", or the standing alone where the faction
-- isn't known.
function Sources.Standing(spell, faction)
    local least, with = Sources.Asks(spell, faction)
    if not least then return nil end
    local name = with and Sources.FactionName(with) or nil
    return name and ("needs %s with %s"):format(STANDING[least], name) or ("needs " .. STANDING[least])
end

-- The vendors that sell a recipe to your side, the ones that never run out
-- first and then the cheapest, and how many sell it only to the other side.
-- One who takes something other than coin has `amount` and `paid` where the
-- data knows what (RecipeSources' x: an item's ID, or a currency's negated).
function Sources.Vendors(spell, faction)
    local data = Data()
    local entry = data and data.recipes[spell]
    local mine, others = {}, 0
    if not (entry and entry.v) then return mine, others end
    local side = SIDE[faction]
    local takes = {}
    for i = 1, #(entry.x or {}), 3 do takes[entry.x[i]] = i end
    for i = 1, #entry.v, 3 do
        local npc = data.npcs[entry.v[i]]
        if npc then
            if npc[3] == 0 or not side or npc[3] == side then
                local at = takes[entry.v[i]]
                mine[#mine + 1] = { id = entry.v[i], name = npc[1], area = npc[2], map = npc[4], x = npc[5], y = npc[6],
                                    copper = entry.v[i + 1], stock = entry.v[i + 2],
                                    amount = at and entry.x[at + 1] or nil, paid = at and entry.x[at + 2] or nil }
            else
                others = others + 1
            end
        end
    end
    table.sort(mine, function(a, b)
        local la, lb = a.stock > 0, b.stock > 0
        if la ~= lb then return lb end
        if a.copper ~= b.copper then return a.copper < b.copper end
        -- The same token for fewer: 15 Carved Centaur Totem before 60.
        if a.paid and a.paid == b.paid and a.amount ~= b.amount then return (a.amount or 0) < (b.amount or 0) end
        return a.id < b.id
    end)
    return mine, others
end

-- What a vendor asks for a pattern, in words: its coin ("2g 31s"), else what
-- they take instead and how many ("30 Merchant's Favor"), its name the game's.
-- Nil where the data has no amount for that vendor; "30 ..." while the game
-- hasn't named the item yet (asking it to), as other names not in yet read.
function Sources.Price(v)
    if not v then return nil end
    if (v.copper or 0) > 0 then return Compat.Money(v.copper) end
    if not (v.amount and v.paid) then return nil end
    -- (A currency by its own door, an item by the item door: never one's ID asked of the other.)
    local get
    if v.paid < 0 then get = Compat.CurrencyName else get = Compat.ItemName end
    local name = get and get(math.abs(v.paid)) or nil
    return v.amount .. " " .. (name or "...")
end

-- The container a recipe comes out of, by name: the game's, else the English
-- one the data keeps while the game hasn't sent it. Nil for none.
function Sources.Box(spell)
    local data = Data()
    local entry = data and data.recipes and data.recipes[spell]
    local box = entry and entry.b
    if not box then return nil end
    return (Compat.ItemName and Compat.ItemName(box)) or (data.boxes and data.boxes[box]) or nil
end

-- What a container's recipe says: "Found in Small Brown-wrapped Package".
function Sources.FoundIn(name) return "Found in " .. name end

-- How a recipe is come by, for sorting the ones not learned yet: "vendor"
-- (someone sells it to your side for coin alone; that vendor comes back
-- too), "other" (only the other side can get it), or "hard" (a drop, a
-- quest, a container, a vendor who wants a standing or another currency, or
-- nothing known).
function Sources.Kind(spell, faction)
    local data = Data()
    local entry = data and data.recipes[spell]
    if not entry or entry.h then return "hard" end
    local mine, others = Sources.Vendors(spell, faction)
    if entry.n == nil then
        for _, v in ipairs(mine) do
            if v.copper > 0 then return "vendor", v end
        end
    end
    if mine[1] then return "hard" end
    local quest, open = Quest(entry, faction)
    if (quest and open) or entry.d or entry.w or entry.b then return "hard" end
    if others > 0 or quest then return "other" end
    return "hard"
end

-- The one line under a recipe: the first thing you can act on. Nil when
-- the data has nothing more exact than the kind of source. A holiday's
-- recipe says so first: "Only during Winter Veil · Sold by ...".
local Where
function Sources.Line(spell, faction)
    local line, holiday = Where(spell, faction), Sources.Holiday(spell)
    if not holiday then return line end
    return line and (Sources.During(holiday) .. " · " .. line) or Sources.During(holiday)
end

function Where(spell, faction)
    local data = Data()
    local entry = data and data.recipes[spell]
    if not entry then return nil end
    local mine, others = Sources.Vendors(spell, faction)
    if mine[1] then
        local v = mine[1]
        local line = "Sold by " .. With(v.name, v.area)
        local price = Sources.Price(v)
        if price then line = line .. " · " .. price end
        if v.stock > 0 then line = line .. " · limited" end
        if #mine > 1 then line = line .. (" · +%d more"):format(#mine - 1) end
        return line
    end
    local quest, open = Quest(entry, faction)
    if quest and open then return quest end
    local box = Sources.Box(spell)
    if box then return Sources.FoundIn(box) end
    if entry.d then return "Drops from " .. With(entry.d[1], entry.d[2]) end
    if entry.w then return DropWords(entry.w, 2) or "World drop" end
    if others > 0 then return ("Sold to the %s only"):format(OtherSide(faction)) end
    if quest then return ("From a %s quest only"):format(OtherSide(faction)) end
    return nil
end

-- The note under a step of the road whose pattern has to be bought: who
-- sells it to you, where and for how much; or, when no vendor sells it to
-- your side, the quest or drop it comes from. Nil with the switch off or
-- nothing known, so the road keeps its plain note.
function Sources.BuyNote(spell)
    if not (ns.ProfWindow and ns.ProfWindow.On("sources")) then return nil end
    local faction = Compat.Faction() or nil
    local v = Sources.Vendors(spell, faction)[1]
    if not v then return Sources.Line(spell, faction) end
    local note = "Buy the pattern from " .. With(v.name, v.area)
    local price = Sources.Price(v)
    if price then note = note .. " · " .. price end
    if v.stock > 0 then note = note .. " · limited" end
    return note
end

-- The same in its parts, for a tooltip that gives each a line: who sells it
-- to you and where, the price when there is one, whether their stock runs
-- out, and what they take instead of coin, in words, where known ("30
-- Merchant's Favor"). Nil with the switch off, or when no vendor sells it to
-- your side.
function Sources.BuyFrom(spell)
    if not (ns.ProfWindow and ns.ProfWindow.On("sources")) then return nil end
    local v = Sources.Vendors(spell, Compat.Faction() or nil)[1]
    if not v then return nil end
    return With(v.name, v.area), v.copper > 0 and v.copper or nil, v.stock > 0, v.copper <= 0 and Sources.Price(v) or nil
end

-- Who the map pin for a pattern would go on: the first vendor who sells it
-- to you, when their spot is known, and the side asked for. Nil with the
-- switch off.
function Sources.Seller(spell)
    if not (ns.ProfWindow and ns.ProfWindow.On("sources")) then return nil end
    local faction = Compat.Faction() or nil
    local v = Sources.Vendors(spell, faction)[1]
    if v and v.map and v.map > 0 and v.x then return v.name, faction end
    return nil
end

-- Everything known about a recipe's sources, for its tooltip.
function Sources.Tooltip(tooltip, spell, faction)
    local data = Data()
    local entry = data and data.recipes[spell]
    if not entry then return false end
    local mine, others = Sources.Vendors(spell, faction)
    local added = false
    local function Add(text, r, g, b)
        tooltip:AddLine(text, r or 0.85, g or 0.84, b or 0.81, true)
        added = true
    end
    local holiday = entry.h and Sources.EventName(entry.h)
    if holiday then Add(Sources.During(holiday), 1, 0.82, 0) end
    for i, v in ipairs(mine) do
        if i > 6 then Add(("and %d more %s"):format(#mine - 6, (#mine - 6 == 1 and "vendor" or "vendors")), 0.6, 0.59, 0.53); break end
        local line = "Sold by " .. With(v.name, v.area)
        local price = Sources.Price(v)
        if price then line = line .. " · " .. price end
        if v.stock > 0 then line = line .. (" · only %d in stock"):format(v.stock) end
        Add(line)
    end
    if not mine[1] and others > 0 then
        Add(("Sold to the %s only"):format(OtherSide(faction)), 0.6, 0.59, 0.53)
    end
    local quest, open = Quest(entry, faction)
    if quest and open then
        Add(quest)
    elseif quest then
        Add(("From a %s quest only"):format(OtherSide(faction)), 0.6, 0.59, 0.53)
    end
    local box = Sources.Box(spell)
    if box then Add(Sources.FoundIn(box)) end
    if entry.d then Add("Drops from " .. With(entry.d[1], entry.d[2])) end
    local list = type(entry.w) == "table" and Droppers(entry.w) or {}
    if list[1] then
        -- Each creature kept, with its zone and chance, under one heading; then that the chances are early.
        local kind = entry.w[1]
        Add(kind == 3 and DropWords(entry.w, 0) or (kind == 2 and "Drops from bosses" or "Drops from"))
        if kind == 3 then Add("Likeliest from", 0.6, 0.59, 0.53) end
        for _, m in ipairs(list) do Add(With(m[1], m[2]) .. " · " .. Percent(m[3])) end
        Add("Chances from Wowhead, still early", 0.6, 0.59, 0.53)
    elseif entry.w then
        Add("World drop")
    end
    return added
end

-- Puts the map pin on the first vendor who sells it to you. False when
-- there's no vendor, or no spot is known for them.
function Sources.Pin(spell, faction)
    return Sources.PinVendor(Sources.Vendors(spell, faction)[1])
end

-- Puts the map pin on a vendor as Sources.Vendors gives them. False when no
-- spot is known for them.
function Sources.PinVendor(v)
    if not (v and v.map and v.map > 0 and v.x) then return false end
    local set = ns.Waypoint and ns.Waypoint.Set or function(map, x, y) return Compat.SetWaypoint(map, x, y) end
    local zone = Sources.Area(v.area) or "?"
    if set(v.map, v.x / 100, v.y / 100, v.name, "vendor") then
        ns.Print(("Map pin set on %s, %s."):format(v.name, zone))
    else
        ns.Print(("%s is at %.0f, %.0f in %s."):format(v.name, v.x, v.y, zone))
    end
    return true
end
