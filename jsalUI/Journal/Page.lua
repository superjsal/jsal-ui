-- The Journal page, in five tabs: Summary (who you are, how far to the
-- next level, your numbers, your road: a stretch for each zone you levelled in, a dot a level, your
-- highlights under it, and at 60 a stretch of nights since), Story (the moments by day,
-- newest first, by kind, a night in a dungeon as one row), By level (what each level took, and brought), By boss
-- (each dungeon's bosses, Journal\ByBoss.lua) and Characters
-- (every character on the account, a card each: level, where it is, its
-- gold, its professions and its rested XP).
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

local Hours = Compat.Hours

local function Count(n)
    n = math.floor(n or 0)
    local s = tostring(n)
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return s
end

-- A count and its word, the word singular at one: "1 kill", "2 kills".
local function Counted(n, word)
    return Count(n) .. " " .. word .. (math.floor(n or 0) == 1 and "" or "s")
end

-- A guild's name in a Story note, in angle brackets as the game writes it: "<Made-up Band>". A saved
-- note may carry "the guild " before it, or the brackets already.
local function GuildNamed(g)
    g = g:gsub("^the guild ", "")
    return g:find("^<.*>$") and g or "<" .. g .. ">"
end

-- The raid skull: on each death on the road, and beside a count of deaths in a line of words.
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local SKULL_TEXT = "|T" .. SKULL .. ":12|t"

local function Miles(yards)
    local miles = (yards or 0) / 1760
    if miles < 1 then return ("%d yd"):format(math.floor(yards or 0)) end
    return ("%.1f mi"):format(miles)
end

local function Gold(copper)
    return ("%dg"):format(math.floor((copper or 0) / 10000))
end

-- "today", "yesterday" or "2 Nov".
local function Day(t)
    local now = Compat.ServerTime()
    local today = date("%Y%m%d", now)
    if date("%Y%m%d", t) == today then return "today" end
    if date("%Y%m%d", t + 86400) == today then return "yesterday" end
    return (date("%d %b", t):gsub("^0", ""))
end

-- How long ago a time was, in the words you'd use: "today", "3 days ago",
-- "2 weeks ago", "4 months ago".
local function Ago(t)
    local days = math.floor((Compat.ServerTime() - t) / 86400)
    if days < 14 then return Compat.DaysAgo(days) end
    if days < 60 then return math.floor(days / 7) .. " weeks ago" end
    return math.floor(days / 30) .. " months ago"
end

-- The time of day, by the clock the game is set to show.
local function Clock(t)
    local h, m = tonumber(date("%H", t)) or 0, date("%M", t)
    if GetCVarBool and GetCVarBool("timeMgrUseMilitaryTime") then return ("%d:%s"):format(h, m) end
    return ("%d:%s %s"):format((h + 11) % 12 + 1, m, h < 12 and "am" or "pm")
end

local function ClassColor(classFile)
    local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
    return c and ("|cff%02x%02x%02x"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) or "|cffece6d6"
end

---------------------------------------------------------------------------
-- The Summary's road, worked out apart from how it's drawn: a stretch for
-- each zone you levelled in, a level's records, the highlights that stand
-- under it, and which stretches are in view.
---------------------------------------------------------------------------
local Road = {
    -- The capitals' maps (Stormwind, Orgrimmar, Ironforge, Thunder Bluff, Darnassus, Undercity): a city
    -- is the bank and the trainer, not levelling, so it never has a stretch of its own.
    CITIES = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true },
    CITY = {},
    -- Azeroth and its two continents, whose maps hold every zone's.
    WORLDS = { 947, 1414, 1415 },
    ICONS = "Interface\\Icons\\",
    -- A stretch is at least MIN_W wide, so its name and time fit; a level takes LEVEL_W of it, a level
    -- from before the Journal BEFORE_W, a night NIGHT_W. A stretch longer than the road can show is cut
    -- into parts of at most MAX_LEVELS levels, or MAX_NIGHTS nights.
    MIN_W = 164, LEVEL_W = 40, BEFORE_W = 16, NIGHT_W = 36, MAX_LEVELS = 17, MAX_BEFORE = 40, MAX_NIGHTS = 23,
    -- A stretch is also as wide as its name, and, where a level has more than two highlights (a dungeon's
    -- bosses), as its highlights side by side: a picture PIC_W, LIGHT_GAP between, two to a place (one over
    -- the road, one under). Up to MAX_W, the width of MAX_LEVELS levels, so it still fits beside the road
    -- ahead; past that the least telling are left out.
    MAX_W = 680, PIC_W = 42, PIC_H = 32, LIGHT_GAP = 8,
    -- A dungeon's bosses on one level stand as one block of their faces, FACE_STEP apart (a face and the line
    -- beside it).
    FACE_STEP = 30,
    -- The road ahead to 60, and a card for what's behind you or later.
    AHEAD_W = 176, CARD_W = 76, NAME_W = 176,
}
ns.JournalRoad = Road

-- A zone's picture behind its stretch (Media\Zones, teebling's wallpapers, made dim and muted by
-- tools\build_zone_art.py), by the zone's map ID, so every client language gets the same one. The six starting
-- zones have none of their own and show their race's capital. A zone not here keeps its map.
Road.ART = "Interface\\AddOns\\jsalUI\\Media\\Zones\\"
Road.PICTURES = {
    [1416] = "AlteracMountains", [1417] = "ArathiHighlands", [1418] = "Badlands", [1419] = "BlastedLands",
    [1421] = "SilverpineForest", [1422] = "WesternPlaguelands", [1423] = "EasternPlaguelands", [1424] = "HillsbradFoothills",
    [1425] = "TheHinterlands", [1427] = "SearingGorge", [1428] = "BurningSteppes", [1431] = "Duskwood", [1432] = "LochModan",
    [1433] = "RedridgeMountains", [1434] = "StranglethornVale", [1435] = "SwampOfSorrows", [1436] = "Westfall", [1437] = "Wetlands",
    [1413] = "TheBarrens", [1439] = "Darkshore", [1440] = "Ashenvale", [1441] = "ThousandNeedles", [1442] = "StonetalonMountains",
    [1443] = "Desolace", [1444] = "Feralas", [1445] = "DustwallowMarsh", [1446] = "Tanaris", [1447] = "Azshara", [1448] = "Felwood",
    [1449] = "UnGoroCrater", [1451] = "Silithus", [1452] = "Winterspring",
    -- Elwynn Forest, Dun Morogh, Teldrassil, Durotar, Mulgore, Tirisfal Glades.
    [1429] = "Stormwind", [1426] = "Ironforge", [1438] = "Darnassus", [1411] = "Orgrimmar", [1412] = "ThunderBluff", [1420] = "Undercity",
}
Road.CREDIT = "Zone pictures by teebling, barrens.chat"

-- A dungeon's or raid's picture behind its stretch (Media\Dungeons, teebling's too, made by
-- tools\build_dungeon_art.py), one line a place: the instance's map ID (GetInstanceInfo's, what the Journal
-- keeps), then the place's maps, every floor and wing (Classic's map IDs, for a client that has them). The two
-- kinds of ID are looked up apart: 229 is Blackrock Spire's instance and a floor of Gnomeregan. Upper
-- Blackrock Spire shares the lower spire's instance and maps, so it is told by its bosses (`wing`: its ID in
-- Dungeons\DungeonData.lua). Forever's own dungeons are in Road.FOREVER below.
Road.DUNGEON_ART = "Interface\\AddOns\\jsalUI\\Media\\Dungeons\\"
Road.DUNGEONS = {
    ragefire = { 389, 213 },
    wailingcaverns = { 43, 279 },
    deadmines = { 36, 291, 292 },
    shadowfang = { 33, 310, 311, 312, 313, 314, 315, 316 },
    blackfathom = { 48, 221, 222, 223 },
    stockade = { 34, 225 },
    gnomeregan = { 90, 226, 227, 228, 229 },
    razorfenkraul = { 47, 301 },
    scarletmonastery = { 189, 302, 303, 304, 305 },
    razorfendowns = { 129, 300 },
    uldaman = { 70, 230, 231 },
    zulfarrak = { 209, 219 },
    maraudon = { 349, 280, 281 },
    sunkentemple = { 109, 220 },
    blackrockdepths = { 230, 242, 243 },
    lowerblackrockspire = { 229, 250, 251, 252, 253, 254, 255 },
    upperblackrockspire = { 229, wing = 43 },
    diremaul = { 429, 234, 235, 236, 237, 238, 239, 240 },
    scholomance = { 289, 306, 307, 308, 309 },
    stratholme = { 329, 317, 318 },
    moltencore = { 409, 232 },
    onyxia = { 249, 248 },
    blackwinglair = { 469, 287, 288, 289, 290 },
    zulgurub = { 309, 233 },
    ruinsofahnqiraj = { 509, 247 },
    templeofahnqiraj = { 531, 319, 320, 321 },
    naxxramas = { 533, 162, 163, 164, 165, 166, 167 },
}
-- The same, looked up: a map's place, an instance's place, and each wing with the instance it shares.
Road.DUNGEON_MAP, Road.INSTANCE, Road.WING = {}, {}, {}
for name, ids in pairs(Road.DUNGEONS) do
    if ids.wing then
        Road.WING[ids.wing] = { name = name, instance = ids[1] }
    else
        Road.INSTANCE[ids[1]] = name
        for k = 2, #ids do Road.DUNGEON_MAP[ids[k]] = name end
    end
end

-- Forever's own dungeons, which have no picture of teebling's: each shows the first floor of Santiago Reyes's map of
-- it, made dim and muted as the others are (Media\Maps\Road, tools\build_forever_art.py). One entry a dungeon, by
-- its instance's map ID: its picture (`file`, in Media\Maps\Road) and its own credit, said under the road while the
-- picture is in view (none for one that needs none). Another picture for one dungeon is a change to its entry alone.
Road.FOREVER_ART = "Interface\\AddOns\\jsalUI\\Media\\Maps\\Road\\"
Road.REYES = "Dungeon maps by Santiago Reyes \194\183 Atlas de Azeroth: Forever \194\183 sreyesmaps.com"
Road.FOREVER = {
    [3065] = { file = "hallofthanes", credit = Road.REYES },    -- Hall of Thanes
    [2999] = { file = "lordaeron", credit = Road.REYES },    -- Ruins of Lordaeron
    [2998] = { file = "excavation", credit = Road.REYES },    -- Excavation Site: Wetlands
    [2959] = { file = "dalaran", credit = Road.REYES },    -- City of Dalaran
    [2970] = { file = "drowned", credit = Road.REYES },    -- The Drowned City
    [3039] = { file = "kroldok", credit = Road.REYES },    -- Krol'dok Stronghold
    [2994] = { file = "alcaz", credit = Road.REYES },    -- Alcaz Prison
    [2974] = { file = "blackmaw", credit = Road.REYES },    -- Blackmaw Hold
    [3001] = { file = "shaper", credit = Road.REYES },    -- The Shaper's Terrace
}

-- Whose a picture is, said under the road while it's in view: a Forever dungeon's own credit (nil for none),
-- else teebling's.
function Road.CreditOf(file)
    for _, e in pairs(Road.FOREVER) do
        if e.file and file == Road.FOREVER_ART .. e.file .. ".jpg" then return e.credit end
    end
    return Road.CREDIT
end

-- Whether one of `bosses` (encounter IDs) is fought in dungeon `wing` (its ID in Dungeons\DungeonData.lua).
function Road.InWing(wing, bosses)
    for _, d in ipairs(ns.DungeonData or {}) do
        if d.id == wing then
            for _, b in ipairs(d.bosses or {}) do
                for _, id in ipairs(bosses or {}) do if b[1] == id then return true end end
            end
        end
    end
    return false
end

-- A place's picture file, or a wing's of the same instance when one of `bosses` is the wing's. Nil for none.
function Road.DungeonFile(name, bosses)
    if not name then return nil end
    for wing, w in pairs(Road.WING) do
        if w.instance == Road.DUNGEONS[name][1] and Road.InWing(wing, bosses) then name = w.name end
    end
    return Road.DUNGEON_ART .. name .. ".jpg"
end

-- The file of a zone's or a dungeon's picture, by its map ID, or nil for one with none.
function Road.Picture(id, bosses)
    local name = id and Road.PICTURES[id]
    if name then return Road.ART .. name .. ".jpg" end
    return Road.DungeonFile(id and Road.DUNGEON_MAP[id], bosses)
end

-- A dungeon's picture by its instance's map ID (Forever's own as Road.FOREVER says), or nil.
function Road.InstancePicture(map, bosses)
    local own = map and Road.FOREVER[map]
    if own then return own.file and (Road.FOREVER_ART .. own.file .. ".jpg") or nil end
    return Road.DungeonFile(map and Road.INSTANCE[map], bosses)
end

-- A dungeon's instance map ID, by the name the game gave the place: kept as it was played (`instances`), else
-- the game's own name for each instance above (GetRealZoneText of its ID), so every client language finds it.
-- A name two instances give is no one's. Asked once a session.
local instanceNames
function Road.InstanceOf(zone, book)
    if type(zone) ~= "string" then return nil end
    local kept = book and type(book.instances) == "table" and book.instances[zone]
    if kept then return kept end
    if not instanceNames then
        instanceNames = {}
        local twice = {}
        for _, places in ipairs({ Road.INSTANCE, Road.FOREVER }) do
            for map in pairs(places) do
                local ok, name = pcall(function() return GetRealZoneText and GetRealZoneText(map) end)
                name = ok and Compat.Plain(name) or nil
                if type(name) == "string" and name ~= "" then
                    if instanceNames[name] and instanceNames[name] ~= map then twice[name] = true end
                    instanceNames[name] = map
                end
            end
        end
        for name in pairs(twice) do instanceNames[name] = nil end
    end
    return instanceNames[zone]
end

-- A zone's map ID, by the name the game gave it: kept as it was played, else found among the game's own
-- maps by their names in the player's language. Looked up once a session.
local mapIndex
function Road.MapOf(zone, book)
    if type(zone) ~= "string" then return nil end
    local kept = book and type(book.maps) == "table" and book.maps[zone]
    if kept then return kept end
    if not mapIndex then
        mapIndex = {}
        local Map = C_Map
        for _, world in ipairs(Road.WORLDS) do
            local ok, list = pcall(function() return Map and Map.GetMapChildrenInfo and Map.GetMapChildrenInfo(world, nil, true) end)
            for _, m in ipairs(ok and type(list) == "table" and list or {}) do
                local name, id, kind = Compat.Plain(m.name), Compat.Plain(m.mapID), Compat.Plain(m.mapType)
                if type(name) == "string" and id and (not mapIndex[name] or kind == 3) then mapIndex[name] = id end
            end
        end
    end
    return mapIndex[zone]
end

-- The capitals' names as the game gives them, by asking it for each capital's map: only for a moment
-- whose zone has no map ID. Never an English name, which a German or Russian client doesn't send.
local cityNames
local function CityNames()
    if not cityNames then
        cityNames = {}
        local Map = C_Map
        for id in pairs(Road.CITIES) do
            local ok, info = pcall(function() return Map and Map.GetMapInfo and Map.GetMapInfo(id) end)
            local name = ok and type(info) == "table" and Compat.Plain(info.name)
            if type(name) == "string" then cityNames[name] = true end
        end
    end
    return cityNames
end

-- The game's maps asked again (a test changes the game's language), and how many times they have been, so a road
-- worked out with the old answers is worked out again.
local asked = 0
function Road.ForgetMaps() mapIndex, cityNames, instanceNames, asked = nil, nil, nil, asked + 1 end
function Road.Asked() return asked end

-- A stretch's picture, by the name of the place it was in: the zone's or dungeon's by its map, else a
-- dungeon's by its instance (`bosses` tell a wing). Nil for a place with none.
function Road.PlacePicture(zone, book, bosses)
    if type(zone) ~= "string" then return nil end
    return Road.Picture(Road.MapOf(zone, book), bosses) or Road.InstancePicture(Road.InstanceOf(zone, book), bosses)
end

-- Since 60's picture: the dungeon or raid with the most time in the nights kept (a night's place by its
-- instance's map ID, a wing by the bosses killed that night). Nil when that place has none.
function Road.NightsPicture(since)
    local secs = {}
    for _, d in ipairs(type(since) == "table" and since.nights or {}) do
        for _, n in ipairs(d.nights or {}) do
            local map = tonumber(n.map)
            if map then
                local key = Road.InstancePicture(map, type(n.bosses) == "table" and n.bosses or nil) or ("none:" .. map)
                secs[key] = (secs[key] or 0) + (tonumber(n.secs) or 0)
            end
        end
    end
    local most
    for key, s in pairs(secs) do
        if not most or s > secs[most] or (s == secs[most] and key < most) then most = key end
    end
    return most and not most:find("^none:") and most or nil
end

function Road.IsCity(zone, book)
    local id = Road.MapOf(zone, book)
    if id then return Road.CITIES[id] == true end
    return type(zone) == "string" and CityNames()[zone] == true
end

-- Where a level was mostly spent: the zone with the most time on it that isn't a city, Road.CITY for one
-- spent only in cities, or for a level kept before zones were, the zone it was left in, else where its
-- moments put it. With `lv`, a level left in a city (or never noted) takes the zone the level began in
-- (where the one before it was left); the second answer is then true: a guess from where it began. A level with
-- none of that takes the zone its deaths were in (the first that isn't a city; only a city's: Road.CITY); the
-- second answer is then "died", a guess from where you died. nil where none of that is a zone, or isn't known.
function Road.LevelZone(row, book, lv)
    if type(row) ~= "table" then return nil end
    if type(row.zones) == "table" and next(row.zones) then
        local best, most = nil, -1
        for zone, s in pairs(row.zones) do
            if not Road.IsCity(zone, book) and (s > most or (s == most and zone < best)) then best, most = zone, s end
        end
        return best or Road.CITY
    end
    if type(row.left) == "string" and not Road.IsCity(row.left, book) then return row.left end
    if type(row.seen) == "string" and not Road.IsCity(row.seen, book) then return row.seen end
    local levels = lv and type(book) == "table" and type(book.levels) == "table" and book.levels or nil
    local before = levels and levels[lv - 1]
    if type(before) == "table" and type(before.left) == "string" and not Road.IsCity(before.left, book) then
        return before.left, true
    end
    local city = false
    for _, zone in ipairs(lv and Road.DiedIn(book, lv) or {}) do
        if not Road.IsCity(zone, book) then return zone, "died" end
        city = true
    end
    if city then return Road.CITY end
    return nil
end

-- The zones a level's deaths were in, as the Journal kept them, in the order you died; each once.
function Road.DiedIn(book, lv)
    local out, seen = {}, {}
    for _, e in ipairs(type(book) == "table" and type(book.events) == "table" and book.events or {}) do
        if type(e) == "table" and e.k == "death" and tonumber(e.lv) == lv and type(e.z) == "string" and e.z ~= "" and not seen[e.z] then
            seen[e.z] = true
            out[#out + 1] = e.z
        end
    end
    return out
end

-- The stretches from level 1 to `top`, oldest first: { key, zone, levels, from, to, seconds, deaths },
-- `plain` for levels whose zone isn't known, `before` for the levels before the Journal began. A level
-- spent only in cities joins the stretch before it (at the start, the one after it).
function Road.Stretches(book, top)
    local levels = type(book.levels) == "table" and book.levels or {}
    local first = top
    for lv in pairs(levels) do if type(lv) == "number" and lv >= 1 and lv < first then first = lv end end
    local out, waiting = {}, {}
    local function Into(key, zone, lv, guess)
        local s = out[#out]
        if not s or s.key ~= key then
            s = { key = key, zone = zone, plain = key == "plain" or nil, before = key == "before" or nil, levels = {}, seconds = 0, deaths = 0, sure = 0, unsure = 0 }
            out[#out + 1] = s
        end
        if guess == true then s.unsure = s.unsure + 1 elseif guess == false then s.sure = s.sure + 1 end
        -- A stretch is a guess when every level in it was placed by where it began.
        s.guess = (s.unsure > 0 and s.sure == 0) or nil
        local row = levels[lv]
        s.levels[#s.levels + 1] = lv
        if type(row) == "table" then s.seconds, s.deaths = s.seconds + (row.seconds or 0), s.deaths + (row.deaths or 0) end
        s.from, s.to = s.from or lv, lv
    end
    for lv = 1, top do
        if lv < first then
            Into("before", nil, lv)
        else
            local zone, guess = Road.LevelZone(levels[lv], book, lv)
            local last = out[#out]
            if zone == Road.CITY and last and not last.before then
                Into(last.key, last.zone, lv)
            elseif zone == Road.CITY then
                waiting[#waiting + 1] = lv
            else
                local key = zone and ("zone:" .. zone) or "plain"
                for _, w in ipairs(waiting) do Into(key, zone, w) end
                waiting = {}
                -- (A level placed by its deaths is neither: it says nothing of where the stretch began.)
                local told
                if zone and guess ~= "died" then told = guess == true end
                Into(key, zone, lv, told)
            end
        end
    end
    for _, w in ipairs(waiting) do Into("plain", nil, w) end
    return out
end

-- A level's records, of the levels seen start to end (not the one you're on, nor one the Journal began
-- partway through, nor one under a minute): the quickest and the longest, when they differ; and the one
-- with the most deaths, two or more.
function Road.Records(levels, level)
    local quick, long, worst
    for lv, row in pairs(levels or {}) do
        local took = type(row) == "table" and row.seconds or 0
        if type(row) == "table" and lv ~= level and lv < 60 and not row.partial and took >= 60 then
            if not quick or took < levels[quick].seconds or (took == levels[quick].seconds and lv < quick) then quick = lv end
            if not long or took > levels[long].seconds or (took == levels[long].seconds and lv < long) then long = lv end
        end
        local died = type(row) == "table" and row.deaths or 0
        if lv < 60 and died >= 2 and (not worst or died > levels[worst].deaths or (died == levels[worst].deaths and lv < worst)) then worst = lv end
    end
    if quick == long then quick, long = nil, nil end
    return { quick = quick, long = long, worst = worst }
end

-- A moment as a highlight: { rank, label, name, icon, colour }, or nil for one that isn't (a level-up, a
-- duel, a pal's, a night). The words are the Journal's own ("First kill: X (rare)", "Defeated X in Y",
-- "New blue: X", "Journeyman Mining", "Joined X"), so they're read back the way they were written.
function Road.Moment(e)
    local s, I = tostring(e.s or ""), Road.ICONS
    if e.k == "kill" then
        local name = s:match("^First kill: (.+) %([^%)]*%)$") or s:match("^First kill: (.+)$")
        return name and { rank = 3, label = "First kill", name = name, icon = I .. "Ability_DualWield", pic = true }
    elseif e.k == "boss" then
        local name = e.boss or s:match("^Defeated (.+) in ") or s:match("^Defeated (.+)$")
        if not name then return nil end
        -- Where, as the words say it ("Defeated X in Y"), so a dungeon's bosses on one level stand together.
        local lead = "Defeated " .. tostring(name) .. " in "
        local place = s:sub(1, #lead) == lead and s:sub(#lead + 1) or ""
        return { rank = 1, label = "Dungeon boss", name = name, icon = I .. "INV_Misc_Head_Dragon_01", pic = true, id = tonumber(e.id),
                 place = place ~= "" and place or nil }
    elseif e.k == "loot" then
        local name, q = s:match(": (.+)$"), tonumber(e.q) or 3
        local icon = e.item and C_Item and C_Item.GetItemIconByID and Compat.Plain(C_Item.GetItemIconByID(e.item))
        return name and { rank = q >= 4 and 1 or 5, label = q >= 5 and "Legendary" or (q == 4 and "New epic" or "New blue"), name = name,
                          icon = icon or (I .. "INV_Misc_QuestionMark"), quality = q, pic = true, item = tonumber(e.item) }
    elseif e.k == "prof" then
        local rank, prof = s:match("^(%S+) (.+)$")
        if not rank then return nil end
        local icon
        for _, p in ipairs(ns.Professions and ns.Professions.Mine and ns.Professions.Mine(true) or {}) do
            if p.name == prof then icon = p.icon end
        end
        return { rank = 4, label = rank, name = prof, icon = icon or (I .. "INV_Misc_Note_01") }
    elseif e.k == "guild" then
        local word, guild = s:match("^(%S+) the guild (.+)$")
        if not guild then word, guild = s:match("^(%S+) (.+)$") end
        return guild and { rank = 4, label = word, name = guild, icon = I .. "INV_Shirt_GuildTabard_01" }
    end
    return nil
end

-- A dungeon boss's face: its creature display ID, by the game's encounter ID (never by name), for its
-- flat portrait: every boss's table, else the model the Dungeons page's map keeps for a boss it places.
-- Nil for a boss none is known for.
function Road.Face(id)
    if not id then return nil end
    if ns.BossFaces and ns.BossFaces[id] then return ns.BossFaces[id] end
    for _, d in pairs(ns.DungeonMaps or {}) do
        local b = type(d.bosses) == "table" and d.bosses[id]
        if b and b[4] then return b[4] end
    end
    return nil
end

-- A block of `n` faces: how many across and how many rows (one row up to three, else two, the last row
-- centred), and how wide and high it stands, a line around each face.
function Road.Block(n)
    local rows = n > 3 and 2 or 1
    local across = math.ceil(n / rows)
    return across, rows, 2 + across * Road.FACE_STEP, 2 + rows * Road.FACE_STEP
end

-- Whether a highlight is a block of faces two rows high.
function Road.Tall(h)
    if not h.bosses then return false end
    local _, rows = Road.Block(#h.bosses)
    return rows > 1
end

-- The bosses of one place on one level (or night) as one highlight: their faces in a block on one stem,
-- named for the place, in the order they fell, where the first of them stood. A lone boss, or one whose
-- place isn't known, stays as it is. `lights`: lists of highlights, by level or by night, changed in place.
function Road.Group(lights)
    for key, list in pairs(lights or {}) do
        local count, made, out = {}, {}, {}
        for _, h in ipairs(list) do
            if h.place then count[h.place] = (count[h.place] or 0) + 1 end
        end
        for _, h in ipairs(list) do
            local many = h.place ~= nil and count[h.place] > 1
            if many and made[h.place] then
                table.insert(made[h.place].bosses, h)
            elseif many then
                made[h.place] = { rank = h.rank, label = h.label, name = h.place, place = h.place, pic = true, icon = h.icon,
                                  bosses = { h }, lv = h.lv, order = h.order, t = h.t, where = h.where }
                out[#out + 1] = made[h.place]
            else
                out[#out + 1] = h
            end
        end
        lights[key] = out
    end
    return lights
end

-- Bosses that fall one after another in one place, each within an hour of the last and on its level or the
-- next, are one run.
Road.RUN_GAP = 3600

-- A run of a dungeon's bosses that went over a level-up stands at one level, so its block sits in the
-- dungeon's own stretch: the first of its levels the road puts in that place (the same instance by its map ID,
-- or the game's same name for it), else the level its first boss fell on. `run`: { place, zone, list }.
function Road.OneRun(byLevel, run, book)
    local at, lvs = nil, {}
    for _, h in ipairs(run.list) do
        if lvs[#lvs] ~= h.lv then lvs[#lvs + 1] = h.lv end
    end
    if #lvs < 2 then return end
    local levels = type(book.levels) == "table" and book.levels or {}
    local map = Road.InstanceOf(run.place, book) or Road.InstanceOf(run.zone, book)
    for _, lv in ipairs(lvs) do
        local zone = Road.LevelZone(levels[lv], book, lv)
        local same = zone and (zone == run.place or zone == run.zone or (map and Road.InstanceOf(zone, book) == map))
        if not at and same then at = lv end
    end
    at = at or lvs[1]
    for _, h in ipairs(run.list) do
        if h.lv ~= at then
            local from = byLevel[h.lv] or {}
            for i = #from, 1, -1 do if from[i] == h then table.remove(from, i) end end
            if #from == 0 then byLevel[h.lv] = nil end
            h.lv = at
            byLevel[at] = byLevel[at] or {}
            table.insert(byLevel[at], h)
        end
    end
    table.sort(byLevel[at], function(a, b) return a.order < b.order end)
end

-- The highlights below 60, by level: the moments that make the story, each under the level it happened on
-- (a moment kept before levels were, with no level worked out, has no place; a dungeon run's bosses stand
-- together, Road.OneRun); the level records; and the first death, when the Journal has seen every one. Also
-- the places each level's deaths were.
function Road.Highlights(book, level, records)
    local levels, byLevel, diedIn = type(book.levels) == "table" and book.levels or {}, {}, {}
    local order = 0
    local function Add(lv, h)
        order = order + 1
        h.lv, h.order = lv, order
        byLevel[lv] = byLevel[lv] or {}
        table.insert(byLevel[lv], h)
    end
    local I = Road.ICONS
    if records.quick then Add(records.quick, { rank = 2, label = "Quickest level", name = Hours(levels[records.quick].seconds), colour = "green", icon = I .. "Ability_Rogue_Sprint" }) end
    if records.long then Add(records.long, { rank = 2, label = "Longest level", name = Hours(levels[records.long].seconds), icon = I .. "INV_Misc_PocketWatch_01" }) end
    if records.worst then Add(records.worst, { rank = 2, label = "Worst level", name = Counted(levels[records.worst].deaths, "death"), icon = I .. "INV_Misc_Bone_HumanSkull_01" }) end
    local events = type(book.events) == "table" and book.events or {}
    -- The first death is the first only if nothing before it was trimmed and the Journal began at level 1.
    local whole = events[1] ~= nil and events[1].k == "start" and (book.startLevel or 1) <= 1
    local died = false
    local runs, run = {}, nil
    for _, e in ipairs(events) do
        local lv = type(e) == "table" and tonumber(e.lv)
        if lv and lv < 60 and lv <= level then
            if e.k == "death" then
                if e.z then
                    diedIn[lv] = diedIn[lv] or {}
                    local seen = false
                    for _, z in ipairs(diedIn[lv]) do if z == e.z then seen = true end end
                    if not seen then table.insert(diedIn[lv], e.z) end
                end
                if not died and whole then
                    Add(lv, { rank = 5, label = "First death", name = e.z or "", icon = I .. "Ability_Rogue_FeignDeath", t = e.t })
                end
                died = true
            else
                local h = Road.Moment(e)
                if h then
                    h.t = e.t
                    Add(lv, h)
                end
                if h and e.k == "boss" and h.place then
                    local t = tonumber(e.t)
                    local mine = { place = h.place, zone = e.z, map = Road.RunMap(e, book) }
                    local on = run and Road.SamePlace(run, mine) and t and run.t
                        and ((run.till and t <= run.till + 60) or (t - run.t <= Road.RUN_GAP and h.lv - run.lv <= 1))
                    if not on then
                        run = { place = h.place, zone = e.z, map = mine.map, list = {}, first = t, lvs = {} }
                        runs[#runs + 1] = run
                    end
                    run.t, run.lv = t, h.lv
                    run.last = math.max(run.last or t or 0, t or 0)
                    if run.lvs[#run.lvs] ~= h.lv then run.lvs[#run.lvs + 1] = h.lv end
                    table.insert(run.list, h)
                elseif e.k == "night" then
                    -- A night in a dungeon (noted at its first fight): a run from going in to leaving, with or
                    -- without a first kill in it.
                    local t = tonumber(e.night) or tonumber(e.t)
                    run = { place = e.s, zone = e.z, map = Road.RunMap(e, book), list = {}, first = t, t = tonumber(e.t) or t, lv = lv, lvs = { lv },
                            till = tonumber(e.till), night = true, secs = (tonumber(e.m) or 0) * 60 }
                    run.last = math.max(run.till or 0, run.t or 0, t or 0)
                    runs[#runs + 1] = run
                elseif e.k == "boss" then
                    run = nil
                end
            end
        end
    end
    for _, r in ipairs(runs) do Road.OneRun(byLevel, r, book) end
    return Road.Group(byLevel), diedIn, runs
end

-- A run's dungeon, by its instance's map ID: a boss's by its encounter ID (the dungeon data's), a night's as the
-- Journal kept it, else the instance the game (or the Journal) names so. Nil when none is known.
local bossMaps
function Road.RunMap(e, book)
    if not bossMaps then
        bossMaps = {}
        for _, d in ipairs(ns.DungeonData or {}) do
            for _, b in ipairs(d.map and d.bosses or {}) do bossMaps[b[1]] = d.map end
        end
    end
    local map = tonumber(e.id) and bossMaps[tonumber(e.id)]
    if map then return map end
    if e.k == "night" then
        for _, n in ipairs(type(book) == "table" and type(book.nights) == "table" and book.nights or {}) do
            if type(n) == "table" and n.at == e.night and tonumber(n.map) then return tonumber(n.map) end
        end
    end
    return Road.InstanceOf(e.z, book) or Road.InstanceOf(e.k == "night" and e.s or nil, book)
end

-- Whether two places are one dungeon: by the instance's map ID when both know it, else by the same words (the
-- game's name for where you were, or the place the Journal wrote). `a`, `b`: { place, zone, map }.
function Road.SamePlace(a, b)
    if a.map and b.map then return a.map == b.map end
    return (a.place ~= nil and a.place == b.place) or (a.zone ~= nil and a.zone == b.zone)
end

-- When each level ended, by level: the time of the note of the level after it ("Reached level N+1"). Nil for a
-- level whose note was trimmed, or from before the Journal.
function Road.LevelEnds(book)
    local ends = {}
    for _, e in ipairs(type(book.events) == "table" and book.events or {}) do
        local lv = type(e) == "table" and e.k == "level" and tonumber(e.lv)
        if lv and tonumber(e.t) and not ends[lv - 1] then ends[lv - 1] = tonumber(e.t) end
    end
    return ends
end

-- The road's stretches in the order you went: Road.Stretches' zones, cut by your dungeon runs. Each level
-- stands where it ended; a dungeon run is a stretch of its own where it happened, with its bosses (one block, the
-- order they fell). A level that ended during a run stands in the run's stretch, and so does one spent in that
-- dungeon beside it or on the run's level. Two runs of one dungeon with nothing between them share a stretch,
-- and a zone's stretch with a run in it is two, before and after. A run stretch has `run` (its runs' bosses,
-- places, first and last times, `secs` from its nights) and `lights` (its highlights). Every stretch's time and
-- deaths are its levels' own, as by level; a run's with no level in it has its nights' time, else none.
-- `runs`: Road.Highlights' third answer; their bosses leave `byLevel`.
-- `current`: the level you're on below 60, which stands at the end (you).
function Road.Journey(book, top, runs, current, byLevel)
    local stretches = Road.Stretches(book, top)
    if type(runs) ~= "table" or #runs == 0 then return stretches end
    local levels, ends, items = type(book.levels) == "table" and book.levels or {}, Road.LevelEnds(book), {}
    for _, s in ipairs(stretches) do
        for _, lv in ipairs(s.levels) do
            items[#items + 1] = { lv = lv, t = (lv ~= current and ends[lv]) or math.huge, s = s, n = #items }
        end
    end
    local taken = {}
    for _, r in ipairs(runs) do
        if r.lvs and r.lvs[1] and r.first then
            items[#items + 1] = { lv = r.lvs[1], t = r.first, run = r, n = #items }
            for _, h in ipairs(r.list) do taken[h] = true end
        end
    end
    table.sort(items, function(a, b)
        if a.lv ~= b.lv then return a.lv < b.lv end
        if a.t ~= b.t then return a.t < b.t end
        if (a.run ~= nil) ~= (b.run ~= nil) then return a.run ~= nil end
        return a.n < b.n
    end)
    local out = {}
    local function Place(zone) return { zone = zone, place = zone, map = Road.InstanceOf(zone, book) } end
    local function Named(s) return not s.before and not s.plain and type(s.zone) == "string" end
    local function Level(p, lv)
        p.levels[#p.levels + 1] = lv
        local row = levels[lv]
        if type(row) == "table" then p.seconds, p.deaths = p.seconds + (row.seconds or 0), p.deaths + (row.deaths or 0) end
        p.from, p.to = math.min(p.from or lv, lv), math.max(p.to or lv, lv)
    end
    -- A run joins a stretch: the stretch becomes the dungeon's.
    local function Join(p, r)
        if not p.run then
            p.run = { place = r.place, zone = r.zone, map = r.map, list = {}, lvs = {}, secs = 0 }
            p.key, p.guess = "run:" .. (#out), nil
            p.zone = r.zone or p.zone or r.place
        end
        local m = p.run
        m.map = m.map or r.map
        m.first, m.last = math.min(m.first or r.first, r.first), math.max(m.last or r.last or r.first, r.last or r.first)
        m.secs = m.secs + (r.secs or 0)
        for _, h in ipairs(r.list) do m.list[#m.list + 1] = h end
        for _, lv in ipairs(r.lvs) do
            m.lvs[#m.lvs + 1] = lv
            p.from, p.to = math.min(p.from or lv, lv), math.max(p.to or lv, lv)
        end
    end
    for _, it in ipairs(items) do
        local cur = out[#out]
        if it.run then
            local here = cur and (cur.run or (Named(cur) and Place(cur.zone)))
            if not (here and Road.SamePlace(here, it.run)) then
                cur = { levels = {}, seconds = 0, deaths = 0 }
                out[#out + 1] = cur
            end
            Join(cur, it.run)
        else
            local s = it.s
            local there = Named(s) and Place(s.zone)
            local p
            if cur and cur.run and (it.t >= cur.run.first and it.t <= cur.run.last or (there and Road.SamePlace(cur.run, there))) then
                p = cur
            elseif cur and not cur.run and cur.of == s then
                p = cur
            elseif there and it.lv ~= current then
                -- A level spent in a dungeon that was run on that level stands in that run's stretch.
                for i = #out, 1, -1 do
                    local o = out[i]
                    if o.run and Road.SamePlace(o.run, there) then
                        for _, lv in ipairs(o.run.lvs) do if lv == it.lv then p = o end end
                    end
                    if p then break end
                end
            end
            if not p then
                p = { key = s.key, zone = s.zone, plain = s.plain, before = s.before, guess = s.guess, levels = {}, seconds = 0, deaths = 0, of = s }
                out[#out + 1] = p
            end
            -- (A run's stretch named only by the Journal's words takes the game's name for it.)
            if p.run and there and not p.run.zone and p.zone == p.run.place and Road.SamePlace(p.run, there) then p.zone = s.zone end
            Level(p, it.lv)
        end
    end
    for _, p in ipairs(out) do
        p.of = nil
        table.sort(p.levels)
        local m = p.run
        if m then
            if #p.levels == 0 then p.seconds = m.secs end
            local list, h = m.list, m.list[1]
            if #list > 1 then
                p.lights = { { rank = h.rank, label = h.label, name = h.place or p.zone, place = h.place, pic = true, icon = h.icon, bosses = list,
                               lv = h.lv, order = h.order, t = h.t, where = h.where } }
            else
                p.lights = list
            end
        end
    end
    -- The bosses stand in their runs' stretches now, not on their levels.
    for lv, list in pairs(type(byLevel) == "table" and byLevel or {}) do
        local keep = {}
        for _, h in ipairs(list) do
            local mine = taken[h]
            for _, b in ipairs(h.bosses or {}) do mine = mine or taken[b] end
            if not mine then keep[#keep + 1] = h end
        end
        byLevel[lv] = #keep > 0 and keep or nil
    end
    return out
end

-- The nights since 60 as the road's stretches: each night (one stay in a dungeon or raid) a stop, oldest first,
-- and the nights in one place one after another one stretch. A stop: { t, key, secs, kills, wipes, deaths, places,
-- nights, map, place, left }, the one with the most bosses `best`; a stretch: { place, map, list (its stops), nights }.
function Road.NightRuns(since)
    local stops = {}
    for _, d in ipairs(type(since) == "table" and type(since.nights) == "table" and since.nights or {}) do
        for _, n in ipairs(type(d.nights) == "table" and d.nights or {}) do
            local t = tonumber(n.at) or d.t
            stops[#stops + 1] = { t = t, key = "night:" .. tostring(t) .. ":" .. #stops, secs = n.secs or 0, kills = n.kills or 0, wipes = n.wipes or 0,
                                  deaths = n.deaths or 0, places = { n.place }, nights = { n }, map = tonumber(n.map), place = n.place, left = tonumber(n.left) }
        end
    end
    table.sort(stops, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.key < b.key
    end)
    local best
    for _, s in ipairs(stops) do
        if s.kills > 0 and (not best or s.kills >= best.kills) then best = s end
    end
    if best then best.best = true end
    local out = {}
    for _, s in ipairs(stops) do
        local g = out[#out]
        if not (g and Road.SamePlace(g, s)) then
            g = { place = s.place, map = s.map, list = {}, nights = {} }
            out[#out + 1] = g
        end
        g.map = g.map or s.map
        g.list[#g.list + 1] = s
        g.nights[#g.nights + 1] = s.nights[1]
    end
    return out, stops
end

-- The night since 60 a moment at `t` belongs to: the one it happened in (or ten minutes either side), else the
-- last one begun before it that day, else the first one after it that day. Nil for a day with none.
function Road.NightOf(stops, t)
    t = tonumber(t)
    if not t then return nil end
    local day = date("%Y%m%d", t)
    local before, after
    for _, s in ipairs(stops or {}) do
        local till = math.max(s.left or 0, s.t + (s.secs or 0))
        if t >= s.t - 600 and t <= till + 600 then return s end
        if date("%Y%m%d", s.t) == day then
            if s.t <= t then before = s elseif not after then after = s end
        end
    end
    return before or after
end

-- How wide a highlight stands before its words are measured: a picture PIC_W, a block of faces its own width
-- with the same room beside it, words about as wide as they read.
function Road.LightW(h)
    if h.bosses then
        local _, _, w = Road.Block(#h.bosses)
        return w + Road.PIC_W - Road.PIC_H
    end
    if h.pic then return Road.PIC_W end
    return math.min(Road.NAME_W, math.max(24, #(h.label or "") * 6, #(h.name or "") * 7)) + 2
end

-- A place's highlights two to a column (one over the road, one under), in the order they came: { w, h... },
-- `w` the wider one's (measured, or else as LightW guesses). A block two faces high starts a column, since
-- it always stands under the road and the next one over it.
function Road.Columns(list)
    local out = {}
    for _, h in ipairs(list or {}) do
        if #out == 0 or #out[#out] == 2 or Road.Tall(h) then out[#out + 1] = { w = 0 } end
        local c = out[#out]
        c[#c + 1] = h
        c.w = math.max(c.w, h.w or Road.LightW(h))
    end
    return out
end

-- Widens a unit so its name shows whole and, where one of its places has more than two highlights, so they
-- all stand side by side: up to MAX_W, never narrower than its stops make it. `fit`: the highlights by level
-- (`byLevel`) and by night (`byDay`), and `name(u)`, how wide the unit's name needs it to be.
function Road.Fit(u, fit)
    if type(fit) ~= "table" then return end
    local lights = (u.kind == "nights" and fit.byDay or fit.byLevel) or {}
    local lists = {}
    -- (A run's stretch has its bosses' place of its own, first.)
    if u.lights then lists[1] = u.lights end
    for _, stop in ipairs(u.stops) do lists[#lists + 1] = lights[u.kind == "nights" and stop.key or stop] or {} end
    local need, crowded = 0, false
    for _, list in ipairs(lists) do
        crowded = crowded or #list > 2
        for _, c in ipairs(Road.Columns(list)) do need = need + c.w + Road.LIGHT_GAP end
    end
    need = crowded and need + Road.LIGHT_GAP or 0
    u.natural = math.max(u.natural, math.min(Road.MAX_W, math.max(need, fit.name and fit.name(u) or 0)))
end

-- Columns { w, at } moved as little as they can to stand LIGHT_GAP apart between lo and hi; evenly spaced when
-- they can't all fit, so the most telling win the room when they're placed. Each highlight takes its column's x.
function Road.Pack(cols, lo, hi)
    local n, G = #cols, Road.LIGHT_GAP
    local total = -G
    for _, c in ipairs(cols) do total = total + c.w + G end
    if total > hi - lo then
        for i, c in ipairs(cols) do c.at = lo + (hi - lo) * (i - 0.5) / n end
    else
        for i, c in ipairs(cols) do
            local least = (i == 1) and (lo + c.w / 2) or (cols[i - 1].at + (cols[i - 1].w + c.w) / 2 + G)
            c.at = math.max(c.at, least)
        end
        for i = n, 1, -1 do
            local c = cols[i]
            local most = (i == n) and (hi - c.w / 2) or (cols[i + 1].at - (cols[i + 1].w + c.w) / 2 - G)
            c.at = math.min(c.at, most)
        end
    end
    for _, c in ipairs(cols) do
        for _, h in ipairs(c) do h.x = math.floor(c.at + 0.5) end
    end
end

-- In a unit where a place has more than two highlights (a dungeon's bosses on one level), spreads them side by
-- side across it, in the order they came, each place's around its dot and none over another; a unit with no
-- place so crowded keeps every highlight on its dot. `groups`: by unit, { lo, hi, { x = the stop's x, list } }.
function Road.Spread(groups)
    for _, g in pairs(groups) do
        local crowded = false
        for _, stop in ipairs(g) do crowded = crowded or #stop.list > 2 end
        if crowded then
            local cols = {}
            for _, stop in ipairs(g) do
                local mine = Road.Columns(stop.list)
                local span = -Road.LIGHT_GAP
                for _, c in ipairs(mine) do span = span + c.w + Road.LIGHT_GAP end
                local x = stop.x - span / 2
                for _, c in ipairs(mine) do
                    c.at = x + c.w / 2
                    x = x + c.w + Road.LIGHT_GAP
                    cols[#cols + 1] = c
                end
            end
            Road.Pack(cols, g.lo, g.hi)
        end
    end
end

-- A stop's highlights, for Spread: in its unit's group, at the stop's x.
function Road.Join(g, x, list)
    if g and list and #list > 0 then g[#g + 1] = { x = x, list = list } end
end

-- The road's units, oldest first: each stretch to your level (at 60, to 59; pretending to be 60, to the
-- level you are, `real`) as it fits, then at 60 the nights since, the newest part beside you. Each has its
-- stops (levels, or nights), its natural width (wider for its name and its highlights, with `fit`: Road.Fit),
-- and its own time and deaths.
function Road.Units(book, level, since, real, fit)
    local levels, units = type(book.levels) == "table" and book.levels or {}, {}
    local top = since and math.min(59, real or 59) or level
    -- With the runs (`fit.runs`), in the order you went (Road.Journey); else by level alone.
    local stretches = type(fit) == "table" and fit.runs and Road.Journey(book, top, fit.runs, not since and level or nil, fit.byLevel)
        or Road.Stretches(book, top)
    for _, s in ipairs(stretches) do
        local per = s.before and Road.MAX_BEFORE or Road.MAX_LEVELS
        local parts = math.max(s.run and 1 or 0, math.ceil(#s.levels / per))
        for p = 1, parts do
            local u = { kind = "levels", stretch = s, stops = {}, seconds = 0, deaths = 0, part = parts > 1 and p or nil }
            for i = (p - 1) * per + 1, math.min(#s.levels, p * per) do
                local lv = s.levels[i]
                local row = levels[lv]
                u.stops[#u.stops + 1] = lv
                if type(row) == "table" then u.seconds, u.deaths = u.seconds + (row.seconds or 0), u.deaths + (row.deaths or 0) end
            end
            -- A run's stretch: its own time and deaths, its levels, and its bosses' place before its dots.
            if s.run and p == 1 then u.seconds, u.deaths, u.lights, u.from, u.to = s.seconds, s.deaths, s.lights, s.from, s.to end
            u.natural = math.max(Road.MIN_W, (#u.stops + (u.lights and 1 or 0)) * (s.before and Road.BEFORE_W or Road.LEVEL_W))
            Road.Fit(u, fit)
            units[#units + 1] = u
        end
    end
    if since then
        -- Since 60: each place's nights one after another are a stretch of their own (`run`: Road.NightRuns'
        -- stretch), as a dungeon's run is below 60, a dot a night (one stay in a dungeon or raid), cut into parts
        -- of MAX_NIGHTS. The first stands beside the gold 60. With no nights yet, one empty stretch.
        local runs = type(fit) == "table" and fit.nightRuns or Road.NightRuns(since)
        local cuts = {}
        for _, g in ipairs(runs) do
            local to, mine = #g.list, {}
            repeat
                local from = math.max(1, to - Road.MAX_NIGHTS + 1)
                table.insert(mine, 1, { from, to, g })
                to = from - 1
            until to < 1
            for _, c in ipairs(mine) do cuts[#cuts + 1] = c end
        end
        if #cuts == 0 then cuts[1] = { 1, 0 } end
        for i, c in ipairs(cuts) do
            local u = { kind = "nights", since = since, run = c[3], stops = {}, seconds = 0, kills = 0, deaths = 0, newest = i == #cuts, first = i == 1 }
            for k = c[1], c[2] do
                local d = c[3].list[k]
                u.stops[#u.stops + 1] = d
                u.seconds, u.kills, u.deaths = u.seconds + d.secs, u.kills + d.kills, u.deaths + d.deaths
            end
            u.natural = math.max(u.run and Road.MIN_W or 220, (#u.stops + 1) * Road.NIGHT_W + 24)
            Road.Fit(u, fit)
            units[#units + 1] = u
        end
    end
    return units
end

-- What's in view of a road `width` wide, ending at unit `last`: as many units before it as fit whole, a card
-- at the left for the rest, and at the right the road ahead to 60 (below 60, with you in view) or a card for
-- what's later. The units share the room in their natural proportions. A new character's few stretches keep
-- a modest width, and the road ahead has the rest.
function Road.View(units, last, width, below60)
    local n = #units
    last = math.max(1, math.min(last or n, n))
    local right = (last < n and Road.CARD_W) or (below60 and Road.AHEAD_W) or 0
    local room = width - right - Road.CARD_W
    local first, used = last, units[last].natural
    while first > 1 and used + units[first - 1].natural <= room do
        first = first - 1
        used = used + units[first].natural
    end
    local behind = first > 1
    local left = behind and Road.CARD_W or 0
    local area = width - right - left
    if not behind and last == n and below60 then
        area = math.min(width - Road.AHEAD_W, math.max(used, math.floor(used * 1.6)))
        right = width - area
    end
    local v = { first = first, last = last, behind = behind, later = last < n, left = left, area = area, right = right, widths = {} }
    local x = left
    for i = first, last do
        local w = (i == last) and (left + area - x) or math.floor(units[i].natural * area / used)
        v.widths[i] = w
        x = x + w
    end
    return v
end

-- The unit the road opens at, its right end: you, at the end; at 60, the newest unit that still has the first
-- of your nights in view, so the gold 60 where you reached it is on the first screen.
function Road.Opening(units, width, below60)
    local n = #units
    local sixty
    for i, u in ipairs(units) do
        if u.kind == "nights" and u.first then sixty = i; break end
    end
    if below60 or not sixty then return n end
    for last = n, sixty + 1, -1 do
        if Road.View(units, last, width, below60).first <= sixty then return last end
    end
    return sixty
end

-- Highlights under the road, in up to `rows` rows: the most telling first (by `rank`, then left to right),
-- each in the first row where neither it nor its stem crosses one already placed, kept between `lo` and
-- `hi`. One that fits nowhere is left out: By level and the Story have it. Each has `x` (its stop) and
-- `w`; a placed one gets `row` and `left`.
function Road.Place(list, lo, hi, rows)
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.x ~= b.x then return a.x < b.x end
        return (a.order or 0) < (b.order or 0)
    end)
    local taken = {}
    for r = 1, rows do taken[r] = {} end
    local function Free(r, l, rt)
        for _, s in ipairs(taken[r]) do if l < s[2] and rt > s[1] then return false end end
        return true
    end
    local placed = {}
    for _, h in ipairs(list) do
        h.row = nil
        local l = math.max(lo, math.min(h.x - h.w / 2, hi - h.w))
        for r = 1, math.min(rows, h.rows or rows) do
            local ok = Free(r, l - 6, l + h.w + 6)
            for up = 1, r - 1 do ok = ok and Free(up, h.x - 3, h.x + 3) end
            if ok then
                h.row, h.left = r, l
                table.insert(taken[r], { l, l + h.w })
                for up = 1, r - 1 do table.insert(taken[up], { h.x - 3, h.x + 3 }) end
                placed[#placed + 1] = h
                break
            end
        end
    end
    return placed
end

Window.Page("journal", function(page)
    local J = ns.Journal
    -- The nights since 60 (Journal\Since60.lua).
    local S60 = ns.JournalSince60
    local width, height = Window.fullWidth, Window.contentHeight
    local views, current = {}, "summary"

    -- A tab's page, under the tabs, with the dashboard's whole width.
    local function View(key)
        local v = CreateFrame("Frame", nil, page)
        v:SetPoint("TOPLEFT", 0, -44)
        v:SetSize(width, height - 52)
        v:Hide()
        views[key] = v
        return v
    end

    local Paint
    local tabs = Style.Tabs(page, { { "summary", "Summary" }, { "story", "Story" }, { "levels", "By level" }, { "bosses", "By boss" }, { "characters", "Characters" } },
        function(key)
            current = key
            Paint()
        end)
    tabs:SetPoint("TOPLEFT")

    -- A moment's colour, by its kind: the Story's rows and filters wear it,
    -- and the Summary's latest moments.
    local TINT = { level = { Style.Color("gold") }, kill = { Style.Color("red") }, boss = { Style.Color("red") },
                   loot = { 0.30, 0.62, 1 }, death = { Style.Color("muted") }, pet = { 0.94, 0.42, 0.54 },
                   night = { 0.62, 0.54, 0.96 } }
    local OTHER = { 0.36, 0.76, 0.69 }

    -----------------------------------------------------------------
    -- Summary.
    -----------------------------------------------------------------
    local summary = View("summary")
    -- Summary, across the whole width: who you are and how far to the next
    -- level, four numbers, your road (a stretch a zone, a dot a level, the
    -- highlights under it; at 60 it goes on past the gold 60, a stretch for each
    -- place's nights one after another, a dot a night), your
    -- most used moves, and six small counts.
    local M = { ICONS = "Interface\\Icons\\", HERO_H = 112, PANEL_Y = 146, GAP = 4, HEAD_END = 84, LIGHT_H = 58, PIC_H = Road.PIC_H, PIC_W = Road.PIC_W, ROW_H = 66, STEM_UP = 34, STEM_DOWN = 36, TIE_UP = 2, TIE_DOWN = 2,
                panels = {}, stops = {}, lights = {}, signs = {}, nums = {}, counts = {}, chips = {}, artCache = {},
                CIRCLE = "Interface\\AddOns\\jsalUI\\Media\\Round\\circle" }
    -- Under the road, UNDER for whose the pictures are, then the card of moves and counts (CARD_H).
    M.UNDER, M.CARD_H = 20, 158
    M.PANEL_H = height - 52 - M.PANEL_Y - M.UNDER - M.CARD_H
    -- The road runs along the middle of the room under a stretch's heading block.
    M.ROAD_Y = math.floor((M.HEAD_END + M.PANEL_H) / 2)
    -- Rows of highlights that fit above the road (under the heading block) and below it (above the foot).
    M.ROWS_UP = math.max(1, math.floor((M.ROAD_Y - M.STEM_UP - M.HEAD_END + (M.ROW_H - M.LIGHT_H)) / M.ROW_H))
    M.ROWS_DOWN = math.max(1, math.floor((M.PANEL_H - 4 - M.ROAD_Y - M.STEM_DOWN + (M.ROW_H - M.LIGHT_H)) / M.ROW_H))
    M.COUNT_ICON = { "Ability_Hunter_AspectOfTheMonkey", "Ability_Hunter_EagleEye", "INV_Misc_Coin_02", "INV_Misc_Coin_01",
                     "INV_Misc_Head_Dragon_01", "Ability_Rogue_FeignDeath" }
    -- A zone's quiet colour where its map can't be drawn, picked by its map (or name) so it's the same each
    -- time; and the dungeons' red, behind the nights since 60.
    M.WASH = { { 0.42, 0.58, 0.38 }, { 0.60, 0.50, 0.34 }, { 0.40, 0.50, 0.64 }, { 0.64, 0.58, 0.40 }, { 0.62, 0.40, 0.34 },
               { 0.38, 0.58, 0.58 }, { 0.52, 0.44, 0.62 } }
    M.DUNGEON = { 0.66, 0.30, 0.26 }
    -- Every level the Journal saw has a dot of one size: its time is in its tooltip, and By level compares them.
    M.LEVEL_DOT = 12
    -- The dark band behind a pictured stretch's heading block (which ends 76 down): solid, then fading out.
    M.BAND_H, M.FADE_H, M.BAND_A = 78, 40, 0.55

    -- A picture cut to a circle, where the game can.
    function M.Mask(frame, picture)
        if not (frame.CreateMaskTexture and picture.AddMaskTexture and Style.Rounded()) then return end
        local mask = frame:CreateMaskTexture()
        mask:SetAllPoints(picture)
        mask:SetTexture(M.CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        picture:AddMaskTexture(mask)
    end
    -- Your face in a ring: the ring gold at 60.
    function M.Face(parent, size, inset)
        local f = CreateFrame("Frame", nil, parent)
        f:SetSize(size, size)
        f.ring = Style.Dot(f, size, "BACKGROUND")
        f.ring:SetPoint("CENTER")
        f.ring:Paint("lineStrong")
        f.well = Style.Dot(f, size - 2 * inset, "BORDER")
        f.well:SetPoint("CENTER")
        f.well:Paint("well")
        f.pic = f:CreateTexture(nil, "ARTWORK")
        f.pic:SetSize(size - 2 * inset, size - 2 * inset)
        f.pic:SetPoint("CENTER")
        M.Mask(f, f.pic)
        return f
    end
    M.face = M.Face(summary, 80, 3)
    M.face:SetPoint("TOPLEFT", 0, -4)

    local name = Style.Text(summary, 20, "text", nil, true)
    name:SetPoint("TOPLEFT", 96, -10)
    local who = Style.Text(summary, 13, "secondary")
    who:SetPoint("TOPLEFT", 96, -40)
    -- The time on record, and the pal you keep.
    M.record = Style.Text(summary, 12, "muted")
    M.record:SetPoint("TOPLEFT", 96, -62)
    M.record:SetWidth(360)
    M.record:SetWordWrap(false)
    -- How far to the next level, and how long at your pace; at 60, when you reached it.
    M.track = CreateFrame("Frame", nil, summary)
    M.track:SetSize(340, 6)
    M.track:SetPoint("TOPLEFT", 96, -84)
    Style.Fill(M.track, "line")
    M.fill = M.track:CreateTexture(nil, "ARTWORK")
    M.fill:SetPoint("TOPLEFT")
    M.fill:SetPoint("BOTTOMLEFT")
    M.fill:SetColorTexture(Style.Color("gold"))
    M.toNext = Style.Text(summary, 12, "text")
    M.toNext:SetPoint("TOPLEFT", 96, -96)
    M.pace = Style.Text(summary, 12, "muted")
    M.pace:SetPoint("LEFT", M.toNext, "RIGHT", 0, 0)
    -- Your pace, in XP a second: over the level you're on and the two
    -- before it, once that's ten minutes of play (a level begun with hours of
    -- standing about made the next one a week away by this level alone).
    function M.Pace(levels, level)
        local xp, seconds = 0, 0
        for l = level, level - 2, -1 do
            local row = levels[l]
            if row then xp, seconds = xp + (row.xp or 0), seconds + (row.seconds or 0) end
        end
        return seconds >= 600 and xp > 0 and xp / seconds or nil
    end
    -- At 60: "Reached 60 on 4 December, after 212h 36m" (the time played to it, when the Journal saw it from
    -- level 1; else the part of it on record), and how many days since.
    function M.Reached(levels, book, since60)
        local seconds = 0
        for lv, row in pairs(levels) do if lv < 60 then seconds = seconds + (row.seconds or 0) end end
        local on = since60 and (" on " .. (date("%d %B", since60):gsub("^0", ""))) or ""
        if seconds <= 0 then return "Reached 60" .. on end
        if (book.startLevel or 1) <= 1 then return ("Reached 60%s, after %s"):format(on, Hours(seconds)) end
        return ("Reached 60%s  ·  %s of it on record"):format(on, Hours(seconds))
    end

    -- Four numbers at the right: the number, what it counts, a few words under it.
    M.NUM_X = 470
    M.numW = math.floor((width - M.NUM_X) / 4)
    for i = 1, 4 do
        local x = M.NUM_X + (i - 1) * M.numW
        local c = CreateFrame("Frame", nil, summary)
        c:SetSize((i == 4 and width - x or M.numW - 18), 80)
        c:SetPoint("TOPLEFT", x, -4)
        if i > 1 then
            local rule = summary:CreateTexture(nil, "ARTWORK")
            rule:SetColorTexture(Style.Color("line"))
            rule:SetSize(1, 68)
            rule:SetPoint("TOPLEFT", x - 14, -10)
        end
        c.n = Style.Text(c, 24, "gold", nil, true)
        c.n:SetPoint("TOPLEFT", 0, -6)
        c.label = Style.Text(c, 13, "text")
        c.label:SetPoint("TOPLEFT", 0, -40)
        c.note = Style.Text(c, 11, "muted")
        c.note:SetPoint("TOPLEFT", 0, -58)
        for _, line in ipairs({ c.n, c.label, c.note }) do
            line:SetWidth(c:GetWidth())
            line:SetWordWrap(false)
        end
        M.nums[i] = c
    end

    -- The road's heading: what it is and how to read it.
    M.roadHead = Style.Text(summary, 12, "gold", nil, true)
    M.roadHead:SetPoint("TOPLEFT", 0, -(M.PANEL_Y - 22))
    M.legend = Style.Text(summary, 11, "muted")
    M.legend:SetPoint("LEFT", M.roadHead, "RIGHT", 14, 0)
    -- Whose the pictures are, one line at the page's foot, bottom right, under the card of moves: always
    -- shown, saying the credit for every picture the road can show (teebling's first, then each dungeon
    -- map's maker once).
    M.credit = Style.Text(summary, 11, "muted")
    M.credit:SetPoint("TOPRIGHT", 0, -(height - 52 + 6))
    M.credit:SetWidth(width)
    M.credit:SetJustifyH("RIGHT")
    M.credit:SetWordWrap(false)
    function M.ShowCredit()
        local credits, said = { Road.CREDIT }, { [Road.CREDIT] = true }
        local ids = {}
        for id in pairs(Road.FOREVER) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local credit = Road.FOREVER[id].credit
            if credit and not said[credit] then
                said[credit] = true
                credits[#credits + 1] = credit
            end
        end
        M.credit:SetText(table.concat(credits, "  ·  "))
        M.credit:Show()
    end

    -- The road itself: the stretches behind, and over them the road, its dots, you, and the highlights.
    -- The wheel moves along it a stretch at a time.
    M.road = CreateFrame("Frame", nil, summary)
    M.road:SetPoint("TOPLEFT", 0, -M.PANEL_Y)
    M.road:SetSize(width, M.PANEL_H)
    M.road:EnableMouseWheel(true)
    -- Opening the Journal works the road out again.
    page:HookScript("OnShow", Guard(function() M.roadKey = nil end))
    M.layer = CreateFrame("Frame", nil, M.road)
    M.layer:SetAllPoints()
    M.layer:SetFrameLevel((M.road:GetFrameLevel() or 1) + 6)
    M.line = M.layer:CreateTexture(nil, "ARTWORK")
    M.line:SetColorTexture(Style.Color("gold"))
    M.ahead = M.layer:CreateTexture(nil, "ARTWORK")
    M.ahead:SetColorTexture(Style.Color("lineStrong"))
    M.toGo = Style.Text(M.layer, 11, "muted")
    M.hint = Style.Text(M.layer, 12, "muted")
    M.hint:SetJustifyH("LEFT")
    M.hint:SetWidth(440)
    -- Measures a highlight's words before it's placed.
    M.measureLabel = Style.Text(summary, 11, "muted")
    M.measureName = Style.Text(summary, 12, "text", nil, true)
    M.measureLabel:SetAlpha(0)
    M.measureName:SetAlpha(0)
    -- And a stretch's name and line under it, before the stretch is given its width.
    M.measureTitle = Style.Text(summary, 13, "text", nil, true)
    M.measureTitle:SetAlpha(0)
    M.measureSub = Style.Text(summary, 12, "muted")
    M.measureSub:SetAlpha(0)
    -- You on the road, with your pal beside you; and the gold 60.
    M.head = M.Face(M.layer, 44, 3)
    M.pal = M.layer:CreateTexture(nil, "ARTWORK")
    M.pal:SetSize(30, 30)
    M.pal:SetPoint("BOTTOMLEFT", M.head, "RIGHT", 2, -4)
    M.sixty = CreateFrame("Frame", nil, M.layer)
    M.sixty:SetSize(30, 30)
    M.sixty.ring = Style.Dot(M.sixty, 30, "BACKGROUND")
    M.sixty.ring:SetPoint("CENTER")
    M.sixty.ring:Paint("gold")
    M.sixty.well = Style.Dot(M.sixty, 26, "BORDER")
    M.sixty.well:SetPoint("CENTER")
    M.sixty.well:Paint("window")
    M.sixty.text = Style.Text(M.sixty, 11, "gold", nil, true)
    M.sixty.text:SetPoint("CENTER", 0, 0)
    M.sixty.text:SetText("60")

    -- The cards at the ends, for what's behind you and what's later: a click goes there.
    function M.Card()
        local b = CreateFrame("Button", nil, M.layer)
        b:SetSize(Road.CARD_W - M.GAP, M.PANEL_H)
        Style.Fill(b, "well")
        b.arrow = Style.Text(b, 15, "secondary", nil, true)
        b.arrow:SetPoint("TOP", 0, -14)
        b.what = Style.Text(b, 11, "secondary")
        b.what:SetPoint("TOP", 0, -40)
        b.word = Style.Text(b, 11, "muted")
        b.word:SetPoint("TOP", b.what, "BOTTOM", 0, -2)
        for _, line in ipairs({ b.what, b.word }) do
            line:SetWidth(Road.CARD_W - M.GAP - 6)
            line:SetJustifyH("CENTER")
        end
        return b
    end
    M.behind, M.later = M.Card(), M.Card()
    M.behind:SetPoint("TOPLEFT", 0, 0)
    M.later:SetPoint("TOPRIGHT", 0, 0)
    M.behind.arrow:SetText("‹")
    M.later.arrow:SetText("›")
    M.behind:SetScript("OnClick", Guard(function() M.Scroll(M.view.first - 1 - M.view.last) end))
    M.later:SetScript("OnClick", Guard(function() M.Scroll(M.view.last - M.view.first + 1) end))
    M.road:SetScript("OnMouseWheel", Guard(function(_, delta) M.Scroll(delta > 0 and -1 or 1) end))
    function M.Scroll(step)
        local n = #(M.units or {})
        if n == 0 then return end
        local was = M.last
        M.last = math.max(1, math.min(n, (M.last or n) + step))
        if M.last ~= was then M.PaintRoad() end
    end

    -- A tooltip of a few lines, the first the title.
    function M.Tip(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.tip[1])
        for i = 2, #self.tip do
            if i == 2 then GameTooltip:AddLine(self.tip[i], 1, 1, 1) else GameTooltip:AddLine(self.tip[i], 0.77, 0.75, 0.69) end
        end
        GameTooltip:Show()
    end
    M.Untip = function() GameTooltip:Hide() end
    -- At 60, pointing at the gold 60 says what all the nights since add up to.
    M.sixty:EnableMouse(true)
    M.sixty:SetScript("OnEnter", Guard(M.Tip))
    M.sixty:SetScript("OnLeave", Guard(M.Untip))
    function M.SinceTip()
        local since = M.since
        if not since then return nil end
        local n = 0
        for _, g in ipairs(M.nightRuns or {}) do n = n + #g.list end
        if n == 0 then return { "Since 60", "no nights in a dungeon yet" } end
        local tip = { "Since 60", Hours(since.secs) .. " in dungeons so far",
                      M.Join(Counted(n, "night"), S60.Bosses(since.kills), S60.Died(since.deaths) or "") }
        if since.mostly then tip[#tip + 1] = "mostly in " .. since.mostly end
        return tip
    end
    -- The Home page's Journal card gives its skull this same tooltip.
    Road.Tip = M.Tip

    -- A highlight's tooltip, what its words said: the kind and the name. An item shows the game's own item
    -- tooltip when it has the link (its name in its quality's colour), the kind and where under it; without
    -- the link, the kind and the name in the quality's colour.
    function M.LightTip(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local rest = 2
        if self.item and GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(self.item)
            if (GameTooltip:NumLines() or 0) > 0 then
                GameTooltip:AddLine(self.kind or "", 0.77, 0.75, 0.69)
            else
                self.item = nil
            end
        end
        if not (self.item and GameTooltip:NumLines() > 0) then
            if self.bosses then
                -- A dungeon's bosses: the place, then each boss in the order they fell.
                GameTooltip:SetText(self.tip[1], Style.Color("gold"))
                for _, name in ipairs(self.bosses) do GameTooltip:AddLine(name, Style.Color("text")) end
                -- A blank line between the bosses and the level and date under them.
                if self.tip[2] then GameTooltip:AddLine(" ") end
            elseif self.quality then
                local hex = Style.Quality(self.quality)
                GameTooltip:SetText(self.kind or "")
                GameTooltip:AddLine(self.words or "", tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
            else
                GameTooltip:SetText(self.tip[1])
            end
        end
        for i = rest, #self.tip do
            GameTooltip:AddLine(self.tip[i], 0.77, 0.75, 0.69)
        end
        GameTooltip:Show()
    end

    -- A stretch: its zone behind it, its name, its time and what it held.
    function M.Panel(i)
        local p = M.panels[i]
        if p then return p end
        p = CreateFrame("Frame", nil, M.road)
        if p.SetClipsChildren then p:SetClipsChildren(true) end
        Style.Fill(p, "well")
        -- The map's tiles and the wash are the stretch's own textures, at the back, so every word draws over them.
        p.tiles = {}
        -- A picture is the stretch's own (under its words, not over them like the map's frame), cut to its size.
        p.pic = p:CreateTexture(nil, "BACKGROUND", nil, 1)
        p.pic:SetAllPoints()
        p.pic:Hide()
        -- Over a picture, the panel's colour behind the zone's name, time and levels, fading out under them.
        p.band = p:CreateTexture(nil, "BORDER")
        p.band:SetPoint("TOPLEFT")
        p.band:SetPoint("TOPRIGHT")
        p.band:SetHeight(M.BAND_H)
        p.fade = p:CreateTexture(nil, "BORDER")
        p.fade:SetPoint("TOPLEFT", p.band, "BOTTOMLEFT")
        p.fade:SetPoint("TOPRIGHT", p.band, "BOTTOMRIGHT")
        p.fade:SetHeight(M.FADE_H)
        local r, g, b = Style.Color("well")
        p.band:SetColorTexture(r, g, b, M.BAND_A)
        if p.fade.SetGradient and CreateColor then
            p.fade:SetColorTexture(1, 1, 1, 1)
            p.fade:SetGradient("VERTICAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, M.BAND_A))
        else
            p.fade:SetColorTexture(r, g, b, M.BAND_A / 2)
        end
        p.band:Hide()
        p.fade:Hide()
        p.wash = p:CreateTexture(nil, "BACKGROUND", nil, 2)
        p.wash:SetAllPoints()
        p.name = Style.Text(p, 13, "text", nil, true)
        p.name:SetPoint("TOPLEFT", 14, -16)
        p.time = Style.Text(p, 18, "text", nil, true)
        p.time:SetPoint("TOPLEFT", 14, -36)
        p.soFar = Style.Text(p, 12, "muted")
        p.soFar:SetPoint("BOTTOMLEFT", p.time, "BOTTOMRIGHT", 7, 2)
        p.sub = Style.Text(p, 12, "muted")
        p.sub:SetPoint("TOPLEFT", 14, -62)
        for _, line in ipairs({ p.name, p.sub }) do
            line:SetWordWrap(false)
            line:SetJustifyH("LEFT")
        end
        M.panels[i] = p
        return p
    end

    -- A zone's own map, from the game's files (as its world map draws it): the tiles of its first layer.
    -- Asked once a map.
    function M.MapTiles(id)
        if not id then return nil end
        local c = M.artCache[id]
        if c == nil then
            c = false
            local Map = C_Map
            if Map and Map.GetMapArtLayers and Map.GetMapArtLayerTextures then
                local ok, layers = pcall(Map.GetMapArtLayers, id)
                local layer = ok and type(layers) == "table" and layers[1]
                local okT, tex = pcall(Map.GetMapArtLayerTextures, id, 1)
                if type(layer) == "table" and okT and type(tex) == "table" and #tex > 0 and (layer.tileWidth or 0) > 0 and (layer.tileHeight or 0) > 0 then
                    c = { w = layer.layerWidth, h = layer.layerHeight, tw = layer.tileWidth, th = layer.tileHeight, tex = tex }
                end
            end
            M.artCache[id] = c
        end
        return c or nil
    end

    -- A stretch's backdrop, one place to change how a zone looks. A zone with a picture (`pictured` asks for
    -- one) shows it, cut from its middle to cover the stretch; the file is already dim and muted, so it is
    -- drawn as it is, with the dark band behind the words. Else its zone's map, desaturated, darkened and
    -- see-through over the stretch's fill so every word over it reads, under a faint wash of the zone's
    -- colour; where the game gives no map (or the zone isn't known), the wash alone, a little stronger;
    -- for levels whose zone isn't known, nothing.
    -- `pictured`: true for the map's own picture, or the picture's file itself.
    function M.ZoneArt(p, id, tint, pictured)
        local file
        if tint and pictured == true then file = Road.Picture(id) elseif tint and pictured then file = pictured end
        if file then
            -- The file is 2 wide to 1 tall: a narrower stretch shows its middle, a wider one a band across it.
            local aspect = p:GetWidth() / M.PANEL_H
            p.pic:SetTexture(file)
            if aspect <= 2 then
                p.pic:SetTexCoord(0.5 - aspect / 4, 0.5 + aspect / 4, 0, 1)
            else
                p.pic:SetTexCoord(0, 1, 0.5 - 1 / aspect, 0.5 + 1 / aspect)
            end
            p.pic:Show()
        elseif p.pic:IsShown() then
            p.pic:Hide()
            p.pic:SetTexture(nil)
        end
        p.band:SetShown(file and true or false)
        p.fade:SetShown(file and true or false)
        p.pictured = file or nil
        local art = tint and not file and M.MapTiles(id)
        local used = 0
        if art then
            local pw, ph = p:GetWidth(), M.PANEL_H
            local scale = math.max(pw / art.w, ph / art.h)
            local ox, oy = (pw - art.w * scale) / 2, (ph - art.h * scale) / 2
            local cols = math.ceil(art.w / art.tw)
            for k, file in ipairs(art.tex) do
                local t = p.tiles[k]
                if not t then
                    t = p:CreateTexture(nil, "BACKGROUND", nil, 1)
                    p.tiles[k] = t
                end
                local col, row = (k - 1) % cols, math.floor((k - 1) / cols)
                t:SetTexture(file)
                t:SetSize(art.tw * scale, art.th * scale)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", p, "TOPLEFT", ox + col * art.tw * scale, -(oy + row * art.th * scale))
                if t.SetDesaturated then t:SetDesaturated(true) end
                t:SetVertexColor(tint[1] * 0.55, tint[2] * 0.55, tint[3] * 0.55)
                t:SetAlpha(0.3)
                t:Show()
                used = k
            end
        end
        for k = used + 1, #p.tiles do p.tiles[k]:Hide() end
        p.wash:SetShown(tint ~= nil and not file)
        if tint and not file then p.wash:SetColorTexture(tint[1], tint[2], tint[3], art and 0.06 or 0.09) end
    end

    function M.Tint(zone, id)
        local key = id or 0
        if not id then for i = 1, #zone do key = key + zone:byte(i) * i end end
        return M.WASH[key % #M.WASH + 1]
    end

    -- A stop on the road: a dot (a level's all one size, a night's as big as its time), its number or date
    -- under it, a skull a death over it.
    function M.Stop(i)
        local s = M.stops[i]
        if s then return s end
        s = CreateFrame("Frame", nil, M.layer)
        s:SetSize(24, 40)
        s.dot = Style.Dot(s, 12, "ARTWORK")
        s.dot:SetPoint("CENTER", s, "TOP", 0, -14)
        s.num = Style.Text(s, 11, "muted")
        s.num:SetPoint("TOP", 0, -26)
        s.marks = {}
        s:EnableMouse(true)
        s:SetScript("OnEnter", Guard(M.Tip))
        s:SetScript("OnLeave", Guard(M.Untip))
        M.stops[i] = s
        return s
    end
    -- One skull over a stop that had a death, as big as the room between stops allows (14 at most), and for
    -- more than one death a small "x N" just right of it, the pair centred over the stop.
    function M.Marks(s, deaths, room, r)
        local size = math.min(14, math.max(9, math.floor(room - 4)))
        local m = s.marks[1]
        if not m then
            m = s:CreateTexture(nil, "ARTWORK")
            m:SetTexture(SKULL)
            s.marks[1] = m
        end
        if not s.times then
            s.times = Style.Text(s, 9, "muted")
        end
        local many = deaths > 1
        s.times:SetText(many and ("\195\151" .. deaths) or "")
        local wide = size + (many and (2 + (s.times:GetStringWidth() or 0)) or 0)
        m:SetSize(size, size)
        m:SetShown(deaths > 0)
        s.times:SetShown(many)
        m:ClearAllPoints()
        m:SetPoint("BOTTOMLEFT", s, "TOP", -wide / 2, -(14 - r - 5))
        s.times:ClearAllPoints()
        s.times:SetPoint("LEFT", m, "RIGHT", 2, 0)
    end

    -- A highlight: its stem from the road, its picture, a quiet word for what it is, and the name.
    function M.Light(i)
        local h = M.lights[i]
        if h then return h end
        h = CreateFrame("Frame", nil, M.layer)
        h.stem = h:CreateTexture(nil, "BACKGROUND")
        -- Two pixels of gold, half faded, so it reads and still sits behind the road's stops.
        local sr, sg, sb = Style.Color("gold")
        h.stem:SetColorTexture(sr, sg, sb, 0.5)
        h.stem:SetWidth(2)
        h.edge = h:CreateTexture(nil, "BORDER")
        h.icon = h:CreateTexture(nil, "ARTWORK")
        h.icon:SetSize(24, 24)
        h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        h.label = Style.Text(h, 11, "muted")
        h.label:SetPoint("TOP", 0, -28)
        h.name = Style.Text(h, 12, "text", nil, true)
        h.name:SetPoint("TOP", 0, -43)
        for _, line in ipairs({ h.label, h.name }) do
            line:SetWordWrap(false)
            line:SetJustifyH("CENTER")
        end
        h:EnableMouse(true)
        h:SetScript("OnEnter", Guard(M.LightTip))
        h:SetScript("OnLeave", Guard(M.Untip))
        M.lights[i] = h
        return h
    end

    -- A day as a highlight's tooltip says it ("14 January"), and a span of them ("12 to 14 January",
    -- "30 December to 2 January"; one day alone when both are the same).
    function M.Day(t) return (date("%d %B", t):gsub("^0", "")) end
    function M.Days(from, to)
        local a, b = M.Day(from), M.Day(to)
        if a == b then return a end
        if date("%m %Y", from) == date("%m %Y", to) then return (date("%d", from):gsub("^0", "")) .. " to " .. b end
        return a .. " to " .. b
    end

    -- The day a block's bosses fell, or the days from the first to the last; nil when none has a time.
    function M.BlockDays(bosses)
        local first, last
        for _, b in ipairs(bosses) do
            if b.t then first, last = math.min(first or b.t, b.t), math.max(last or b.t, b.t) end
        end
        return first and M.Days(first, last) or nil
    end

    -- A block with no room under the road (another dungeon's at the same level, or the next level's) goes
    -- over it, as deep as the room under the heading lets it, rather than be left out.
    function M.Overflow(below, above)
        for _, h in ipairs(below) do
            if h.tall and not h.row then
                h.rows = math.floor((M.ROAD_Y - M.STEM_UP - h.lh - M.HEAD_END) / M.ROW_H) + 1
                above[#above + 1] = h
            end
        end
    end

    -- A dungeon's bosses in the block on a highlight's edge: each its face (its portrait cut round, bare; the
    -- dragon's head with none known), FACE_STEP apart, the last row centred. Nil hides them.
    function M.Block(f, bosses)
        f.cells = f.cells or {}
        local list = bosses or {}
        local across = Road.Block(#list)
        local step = Road.FACE_STEP
        for k, b in ipairs(list) do
            local c = f.cells[k]
            if not c then
                c = { icon = f:CreateTexture(nil, "ARTWORK", nil, 2), face = f:CreateTexture(nil, "ARTWORK", nil, 2) }
                c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                for _, t in pairs(c) do t:SetSize(step - 2, step - 2) end
                M.Mask(f, c.face)
                f.cells[k] = c
            end
            local row = math.ceil(k / across)
            local inRow = math.min(across, #list - (row - 1) * across)
            local x = 2 + ((k - 1) % across) * step + math.floor((across - inRow) * step / 2)
            for _, t in pairs(c) do
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", f.edge, "TOPLEFT", x, -(2 + (row - 1) * step))
            end
            local face = Road.Face(b.id)
            local drawn = face ~= nil and SetPortraitTextureFromCreatureDisplayID ~= nil and pcall(SetPortraitTextureFromCreatureDisplayID, c.face, face)
            c.icon:SetTexture(b.icon or (M.ICONS .. "INV_Misc_Head_Dragon_01"))
            c.face:SetShown(drawn)
            c.icon:SetShown(not drawn)
        end
        for k = #list + 1, #f.cells do
            for _, t in pairs(f.cells[k]) do t:Hide() end
        end
    end

    -- A quiet sign on the road ahead, every ten levels.
    function M.Sign(i)
        local g = M.signs[i]
        if g then return g end
        g = CreateFrame("Frame", nil, M.layer)
        g:SetSize(12, 12)
        g.ring = Style.Dot(g, 12, "BACKGROUND")
        g.ring:SetPoint("CENTER")
        g.ring:Paint("lineStrong")
        g.well = Style.Dot(g, 10, "BORDER")
        g.well:SetPoint("CENTER")
        g.well:Paint("window")
        g.num = Style.Text(g, 11, "muted")
        g.num:SetPoint("TOP", g, "BOTTOM", 0, -6)
        M.signs[i] = g
        return g
    end

    -- A stretch's words: its zone, its time, its levels and deaths. A name in letters the game can raise
    -- to capitals is in capitals.
    function M.Upper(text)
        if text:find("[\128-\255]") then return text end
        return text:upper()
    end
    function M.Deaths(n)
        return n == 0 and "" or (SKULL_TEXT .. " " .. Count(n))
    end
    -- A line's pieces joined by a dot, leaving out the empty ones.
    function M.Join(...)
        local parts = {}
        for i = 1, select("#", ...) do
            local piece = select(i, ...)
            if piece and piece ~= "" then parts[#parts + 1] = piece end
        end
        return table.concat(parts, "  ·  ")
    end
    -- A place's nights since 60: how many, their bosses and deaths.
    function M.RunWords(u)
        return M.Join(Counted(#u.stops, "night"), S60 and S60.Bosses(u.kills) or "", M.Deaths(u.deaths))
    end
    -- A unit's name, on its first line: at 60, the place of its nights.
    function M.Title(u)
        if u.kind == "nights" then return u.run and M.Upper(u.run.place or "A dungeon") or "SINCE 60" end
        local s, from, to = u.stretch, u.stops[1], u.stops[#u.stops]
        if s.before then return "BEFORE THE JOURNAL" end
        if s.plain then return M.Upper(from == to and ("level " .. from) or ("levels %d to %d"):format(from, to)) end
        return M.Upper(s.zone)
    end
    -- How wide a unit must be for its name to show whole: as the game measures it, and never less than about
    -- 9.5 a letter (a capital at this size), as the game's letters set a little wider than a measure can say.
    -- A place's nights since 60 are also as wide as their line of nights, bosses and deaths.
    function M.TitleWide(u)
        local text = M.Title(u)
        M.measureTitle:SetText(text)
        local _, letters = text:gsub("[^\128-\191]", "")
        local wide = math.max(Style.Wide(M.measureTitle, 0), letters * 9.5)
        M.measureTitle:SetText("")
        if u.kind == "nights" and u.run then
            local words = M.RunWords(u)
            M.measureSub:SetText(words)
            wide = math.max(wide, Style.Wide(M.measureSub, #(words:gsub("|T.-|t", "ww")) * 6.5) + 8)
            M.measureSub:SetText("")
        end
        return math.ceil(wide) + 28 + M.GAP
    end
    -- The bosses killed on these levels (and a run's, `lights`), by encounter ID (a wing is told by them).
    function M.BossesOf(stops, lights)
        local out = {}
        local function Of(list)
            for _, h in ipairs(list or {}) do
                if h.id then out[#out + 1] = h.id end
                for _, b in ipairs(h.bosses or {}) do if b.id then out[#out + 1] = b.id end end
            end
        end
        Of(lights)
        for _, lv in ipairs(stops) do Of(M.byLevel[lv]) end
        return out
    end
    function M.FillPanel(p, u, mine)
        local w = p:GetWidth() - 28
        p.name:SetWidth(w)
        p.sub:SetWidth(w)
        p.time:SetTextColor(Style.Color("text"))
        if u.kind == "nights" and u.run then
            -- A place's nights since 60, one after another: its name, their time, nights, bosses and deaths, its
            -- picture (else the dungeons' red).
            p.name:SetText(M.Title(u))
            p.time:SetText(Hours(u.seconds))
            p.soFar:SetText("")
            p.sub:SetText(M.RunWords(u))
            local file = Road.NightsPicture({ nights = { { nights = u.run.nights } } })
            local key = "run:" .. (file or "") .. ":" .. p:GetWidth()
            if p.artKey ~= key then
                M.ZoneArt(p, nil, M.DUNGEON, file or false)
                p.artKey = key
            end
            return
        end
        if u.kind == "nights" then
            -- No nights yet: one empty stretch says so.
            local since = u.since
            p.name:SetText("SINCE 60")
            p.time:SetText(Hours(u.newest and since.secs or u.seconds))
            p.soFar:SetText(u.newest and "time in dungeons so far" or "time in dungeons")
            local n = u.newest and #since.nights or #u.stops
            local words = M.Join(Counted(n, "night"), S60 and S60.Bosses(u.newest and since.kills or u.kills) or "",
                M.Deaths(u.newest and since.deaths or u.deaths))
            if u.newest and since.mostly then words = words .. "  ·  mostly " .. since.mostly end
            if n == 0 then words = "no nights in a dungeon yet" end
            p.sub:SetText(words)
            -- The dungeon run most, in its picture; else the dungeons' red.
            local file = Road.NightsPicture(since)
            local key = "nights:" .. (since.mostly or "") .. ":" .. (file or "") .. ":" .. p:GetWidth()
            if p.artKey ~= key then
                M.ZoneArt(p, since.mostly and Road.MapOf(since.mostly, M.book), M.DUNGEON, file or false)
                p.artKey = key
            end
            return
        end
        local s = u.stretch
        local from, to = u.from or u.stops[1], u.to or u.stops[#u.stops]
        local range = from == to and ("level " .. from) or ("levels %d to %d"):format(from, to)
        if s.before then
            p.name:SetText("BEFORE THE JOURNAL")
            p.time:SetText("not on record")
            p.time:SetTextColor(Style.Color("muted"))
            p.soFar:SetText("")
            p.sub:SetText(range)
        else
            p.name:SetText(M.Title(u))
            -- (A run known only by its bosses has no time of its own: it says how many.)
            p.time:SetText((s.run and u.seconds <= 0) and (S60 and S60.Bosses(#s.run.list) or tostring(#s.run.list)) or Hours(u.seconds))
            p.soFar:SetText(mine and "so far" or "")
            local words = M.Join(s.plain and "where isn't known" or range, s.guess and "began here" or "", M.Deaths(u.deaths))
            p.sub:SetText(words)
            -- A narrow stretch drops the word "levels" first.
            if not s.plain and Style.Wide(p.sub, #(words:gsub("|T.-|t", "ww")) * 6.2) > w then
                p.sub:SetText(M.Join(from == to and tostring(from) or ("%d to %d"):format(from, to), s.guess and "began here" or "", M.Deaths(u.deaths)))
            end
        end
        local zone = (not s.plain and not s.before) and s.zone or nil
        -- A zone's picture by its map; a dungeon's by its map or its instance.
        local ids = M.BossesOf(u.stops, u.lights)
        local file = (s.run and Road.InstancePicture(s.run.map, ids)) or (zone and Road.PlacePicture(zone, M.book, ids)) or nil
        local key = "levels:" .. (zone or "") .. ":" .. (file or "") .. ":" .. p:GetWidth()
        if p.artKey ~= key then
            local id = zone and Road.MapOf(zone, M.book) or nil
            M.ZoneArt(p, id, zone and M.Tint(zone, id) or nil, file or false)
            p.artKey = key
        end
    end

    -- The road as it is in view: the stretches, the gold up to you, the dots, you, the road ahead to 60 (or,
    -- at 60, the gold 60 between your levels and your nights), and the highlights under it. Only what's in
    -- view is drawn; the frames are kept and used again.
    function M.PaintRoad()
        local units, below60 = M.units, not M.at60
        local n = #units
        M.last = math.max(1, math.min(M.last or n, n))
        local v = Road.View(units, M.last, width, below60)
        M.view = v
        local y = -M.ROAD_Y
        local x, panelCount, stopCount = v.left, 0, 0
        local candidates, headX, firstX, sixtyX = {}, nil, nil, nil
        -- Each unit's highlights by stop, to spread a crowded one's out (Road.Spread).
        local groups = {}
        local mostNight = 1
        for _, u in ipairs(units) do
            if u.kind == "nights" then for _, d in ipairs(u.stops) do mostNight = math.max(mostNight, d.secs) end end
        end
        for i = v.first, v.last do
            local u, w = units[i], v.widths[i]
            local mine = i == n
            panelCount = panelCount + 1
            local p = M.Panel(panelCount)
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", x, 0)
            p:SetSize(w - ((i < v.last or v.later or (below60 and mine)) and M.GAP or 0), M.PANEL_H)
            p:Show()
            M.FillPanel(p, u, mine and below60)
            groups[i] = { lo = x + 2, hi = x + p:GetWidth() - 2 }
            local nights = u.kind == "nights"
            -- A run's stretch has its bosses' place first, then the levels that ended in it.
            local lead = u.lights and 1 or 0
            local slots = #u.stops + lead + ((nights and u.newest) and 1 or 0)
            local inner = nights and (w - 24) or w
            local spacing = inner / math.max(1, slots)
            local start = x + (nights and 12 or 0)
            if nights and u.first then sixtyX = (i > v.first) and x - M.GAP / 2 or x + 18 end
            if u.lights then
                local ax = math.floor(start + spacing * 0.5 + 0.5)
                firstX = firstX or ax
                for _, h in ipairs(u.lights) do h.x = ax; candidates[#candidates + 1] = h end
                Road.Join(groups[i], ax, u.lights)
            end
            for k, stop in ipairs(u.stops) do
                local sx = math.floor(start + spacing * (k + lead - 0.5) + 0.5)
                firstX = firstX or sx
                local isHead = below60 and mine and k == #u.stops
                if isHead then
                    headX = sx
                else
                    stopCount = stopCount + 1
                    local s = M.Stop(stopCount)
                    s:ClearAllPoints()
                    s:SetPoint("TOP", M.layer, "TOPLEFT", sx, y + 14)
                    s:SetWidth(math.max(12, math.min(30, spacing)))
                    s:Show()
                    local secs, deaths, colour, label, size
                    if nights then
                        secs, deaths = stop.secs, stop.deaths
                        colour = stop.best and "green" or "gold"
                        -- A date under the first, and then as often as there's room for one.
                        local every = math.max(1, math.ceil(46 / spacing))
                        label = ((k - 1) % every == 0) and (date("%d %b", stop.t):gsub("^0", "")) or ""
                        size = 6 + 14 * math.sqrt(secs / mostNight)
                        s.tip = { (date("%A %d %B", stop.t):gsub(" 0", " ")), table.concat(stop.places, ", "),
                                  ("%s  ·  %s  ·  %s"):format(S60.Bosses(stop.kills), Hours(stop.secs), S60.Wipes(stop.wipes)) }
                        if deaths > 0 then table.insert(s.tip, S60.Died(deaths)) end
                        for _, h in ipairs(M.byDay[stop.key] or {}) do h.x = sx; candidates[#candidates + 1] = h end
                        Road.Join(groups[i], sx, M.byDay[stop.key])
                    else
                        local row = M.levels[stop]
                        secs, deaths = type(row) == "table" and row.seconds or 0, type(row) == "table" and row.deaths or 0
                        colour = u.stretch.before and "lineStrong" or (stop == M.records.quick and "green") or "gold"
                        local every = spacing >= 20 and 1 or (spacing >= 8 and 5 or 10)
                        label = (stop % every == 0 or k == 1) and tostring(stop) or ""
                        size = u.stretch.before and 6 or M.LEVEL_DOT
                        if type(row) == "table" then
                            s.tip = { "Level " .. stop, ("%s  ·  %s  ·  %s  ·  %s"):format(Hours(secs), Counted(row.foes, "kill"),
                                Counted(row.quests, "quest"), Counted(deaths, "death")) }
                            local zone, guess = Road.LevelZone(row, M.book, stop)
                            -- (A level placed by its deaths has them said under it.)
                            if type(zone) == "string" and not u.stretch.plain and guess ~= "died" then
                                table.insert(s.tip, (guess and "Began in " or "Mostly in ") .. zone)
                            end
                            for _, z in ipairs(M.diedIn[stop] or {}) do table.insert(s.tip, "Died in " .. z) end
                        else
                            s.tip = { "Level " .. stop, "Before the Journal began" }
                        end
                        for _, h in ipairs(M.byLevel[stop] or {}) do h.x = sx; candidates[#candidates + 1] = h end
                        Road.Join(groups[i], sx, M.byLevel[stop])
                    end
                    size = math.floor(size + 0.5)
                    s.dot:SetSize(size, size)
                    s.dot:Paint(colour)
                    s.num:SetText(label)
                    M.Marks(s, deaths, spacing, size / 2)
                end
            end
            -- You, at the end of your nights.
            if nights and u.newest and mine then headX = math.floor(start + spacing * (#u.stops + 0.5) + 0.5) end
            x = x + w
        end
        for i = panelCount + 1, #M.panels do
            local p = M.panels[i]
            p:Hide()
            if p.pictured then M.ZoneArt(p, nil, nil); p.artKey = nil end
        end
        M.ShowCredit()
        for i = stopCount + 1, #M.stops do M.stops[i]:Hide() end

        -- The gold: from the first stop in view (or the road's start, with more behind) to you, or across
        -- the whole view while you're later on.
        local lineFrom = v.behind and v.left or math.max(v.left, (firstX or v.left) - 10)
        local lineTo = headX or (v.left + v.area)
        M.line:ClearAllPoints()
        M.line:SetPoint("LEFT", M.layer, "TOPLEFT", lineFrom, y)
        M.line:SetSize(math.max(1, lineTo - lineFrom), 4)
        M.head:SetShown(headX ~= nil)
        if headX then
            M.head:ClearAllPoints()
            M.head:SetPoint("CENTER", M.layer, "TOPLEFT", headX, y)
            M.head:SetFrameLevel(M.layer:GetFrameLevel() + 4)
            for _, h in ipairs(M.byLevel[M.level] or {}) do
                if below60 then h.x = headX; candidates[#candidates + 1] = h end
            end
            if below60 then Road.Join(groups[n], headX, M.byLevel[M.level]) end
        end
        M.pal:SetShown(headX ~= nil and M.palTexture ~= nil)
        if M.palTexture then M.pal:SetTexture(M.palTexture) end
        M.sixty:SetShown(sixtyX ~= nil or (below60 and headX ~= nil))
        M.sixty.tip = sixtyX and M.SinceTip() or nil
        -- Below 60, with you in view: the road ahead to a gold 60, how many levels to go, and a quiet sign
        -- every ten levels where there's room.
        local aheadShown = below60 and headX ~= nil and not v.later
        M.ahead:SetShown(aheadShown)
        M.toGo:SetShown(aheadShown)
        local signs = 0
        if aheadShown then
            local endX = width - 18
            M.ahead:ClearAllPoints()
            M.ahead:SetPoint("LEFT", M.layer, "TOPLEFT", headX, y)
            M.ahead:SetSize(math.max(1, endX - headX), 4)
            M.sixty:ClearAllPoints()
            M.sixty:SetPoint("CENTER", M.layer, "TOPLEFT", endX, y)
            local togo = 60 - M.level
            M.toGo:SetText(Counted(togo, "level") .. " to go")
            M.toGo:ClearAllPoints()
            M.toGo:SetPoint("BOTTOM", M.layer, "TOPLEFT", math.floor((headX + 30 + endX) / 2), y + 10)
            if endX - headX >= 300 then
                for lv = (math.floor(M.level / 10) + 1) * 10, 50, 10 do
                    signs = signs + 1
                    local g = M.Sign(signs)
                    g:ClearAllPoints()
                    g:SetPoint("CENTER", M.layer, "TOPLEFT", math.floor(headX + (endX - headX) * (lv - M.level) / togo + 0.5), y)
                    g.num:SetText(tostring(lv))
                    g:Show()
                end
            end
        elseif sixtyX then
            M.sixty:ClearAllPoints()
            M.sixty:SetPoint("CENTER", M.layer, "TOPLEFT", sixtyX, y)
        end
        for i = signs + 1, #M.signs do M.signs[i]:Hide() end

        -- The cards: what's behind you, and what's later.
        M.behind:SetShown(v.behind)
        M.later:SetShown(v.later)
        if v.behind then
            local what, word = M.Span(units, 1, v.first - 1)
            M.behind.what:SetText(what)
            M.behind.word:SetText(word .. "behind you")
        end
        if v.later then
            local what, word = M.Span(units, v.last + 1, n)
            M.later.what:SetText(what)
            M.later.word:SetText(word .. "later")
        end

        -- The highlights: placed in rows above and below the road, one side then the other left to right so
        -- they spread out, the rest left out. A name too long for its room gives up its last words, whole;
        -- its tooltip has it all.
        for _, h in ipairs(candidates) do
            if h.bosses then
                -- A dungeon's bosses on one level: their faces in a block, as big as it is; one two faces
                -- high is tall.
                local _, _, bw, bh = Road.Block(#h.bosses)
                h.bw, h.lh = bw, bh
                h.w = h.bw + M.PIC_W - M.PIC_H
                h.tall, h.rows = Road.Tall(h), nil
            elseif h.pic then
                -- A boss or an item is its picture alone; its words are in the tooltip.
                h.w, h.lh = M.PIC_W, M.PIC_H
                h.face = Road.Face(h.id)
            else
                M.measureLabel:SetText(h.label or "")
                local nameW
                h.shown, nameW = M.Shorten(h.name or "", M.measureName, Road.NAME_W)
                local wide = math.max(24, Style.Wide(M.measureLabel, #(h.label or "") * 6), nameW)
                h.w = math.min(Road.NAME_W, math.ceil(wide)) + 2
                h.lh = M.LIGHT_H
            end
        end
        -- (Nothing left to read in the measures.)
        M.measureLabel:SetText("")
        Road.Spread(groups)
        table.sort(candidates, function(a, b)
            if a.x ~= b.x then return a.x < b.x end
            if (a.tall or false) ~= (b.tall or false) then return a.tall == true end
            return (a.order or 0) < (b.order or 0)
        end)
        -- Under, then over, in turn; a block two faces high always under, where the room is deeper, and the
        -- next one over.
        local below, above = {}, {}
        local down = true
        for _, h in ipairs(candidates) do
            if h.tall then down = true end
            local side = down and below or above
            side[#side + 1] = h
            down = not down
        end
        local placed = {}
        for _, h in ipairs(Road.Place(below, v.left + 2, v.left + v.area - 2, M.ROWS_DOWN)) do
            h.up = false
            placed[#placed + 1] = h
        end
        M.Overflow(below, above)
        for _, h in ipairs(Road.Place(above, v.left + 2, v.left + v.area - 2, M.ROWS_UP)) do
            h.up = true
            placed[#placed + 1] = h
        end
        local roadY = M.ROAD_Y
        for i, h in ipairs(placed) do
            local f = M.Light(i)
            -- Below the road: the picture first, its words under it. Above: the words first and the
            -- picture last, beside the stem.
            local top
            local lh = h.lh
            if h.up then
                top = roadY - M.STEM_UP - lh - (h.row - 1) * M.ROW_H
            else
                top = roadY + M.STEM_DOWN + (h.row - 1) * M.ROW_H
            end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", M.layer, "TOPLEFT", h.left, -top)
            f:SetSize(h.w, lh)
            f.stem:ClearAllPoints()
            f.stem:SetPoint("TOP", M.layer, "TOPLEFT", h.x, h.up and -(top + lh) or y - M.TIE_DOWN)
            f.stem:SetPoint("BOTTOM", M.layer, "TOPLEFT", h.x, h.up and -(roadY - M.TIE_UP) or -top)
            f.icon:ClearAllPoints()
            if h.bosses then
                -- A dungeon's bosses: their faces in a block on the stem, with nothing drawn behind them (the
                -- edge only places the faces, so it's clear). It keeps to the middle of its frame, which stays
                -- inside the road, so near the road's ends the stem meets it off its middle.
                f.edge:ClearAllPoints()
                f.edge:SetPoint("TOPLEFT", M.layer, "TOPLEFT", h.left + (h.w - h.bw) / 2, -top)
                f.edge:SetSize(h.bw, lh)
                f.edge:SetColorTexture(0, 0, 0, 0)
                f.edge:Show()
                f.icon:Hide()
                if f.portrait then f.ring:Hide(); f.portrait:Hide() end
            elseif h.pic then
                -- The picture in a frame: its quality's colour for an item, a quiet line for a boss.
                f.edge:ClearAllPoints()
                f.edge:SetPoint("TOP", M.layer, "TOPLEFT", h.x, -top)
                f.edge:SetSize(M.PIC_H, M.PIC_H)
                if h.quality then
                    local hex = Style.Quality(h.quality)
                    f.edge:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 1)
                else
                    f.edge:SetColorTexture(Style.Color("lineStrong"))
                end
                f.icon:SetSize(M.PIC_H - 4, M.PIC_H - 4)
                f.icon:SetPoint("CENTER", f.edge, "CENTER")
                -- A boss with a known face: its flat portrait, cut round, in a ring in place of the square
                -- line. A picture drawn once, not a model the game keeps drawing.
                local face = h.face ~= nil and SetPortraitTextureFromCreatureDisplayID ~= nil
                if face then
                    if not f.portrait then
                        f.ring = Style.Dot(f, M.PIC_H, "BORDER")
                        f.ring:Paint("lineStrong")
                        f.portrait = f:CreateTexture(nil, "ARTWORK")
                        f.portrait:SetSize(M.PIC_H - 4, M.PIC_H - 4)
                        M.Mask(f, f.portrait)
                    end
                    f.ring:ClearAllPoints()
                    f.ring:SetPoint("CENTER", f.edge, "CENTER")
                    f.portrait:ClearAllPoints()
                    f.portrait:SetPoint("CENTER", f.edge, "CENTER")
                    face = pcall(SetPortraitTextureFromCreatureDisplayID, f.portrait, h.face)
                end
                f.edge:SetShown(not face)
                f.icon:SetShown(not face)
                if f.portrait then
                    f.ring:SetShown(face)
                    f.portrait:SetShown(face)
                end
            else
                f.edge:Hide()
                if f.portrait then f.ring:Hide(); f.portrait:Hide() end
                f.icon:SetSize(24, 24)
                f.icon:SetPoint("TOP", M.layer, "TOPLEFT", h.x, -(h.up and (top + lh - 24) or top))
                f.icon:Show()
            end
            M.Block(f, h.bosses)
            f.label:ClearAllPoints()
            f.name:ClearAllPoints()
            f.label:SetPoint("TOP", f, "TOP", 0, h.up and -15 or -28)
            f.name:SetPoint("TOP", f, "TOP", 0, h.up and 0 or -43)
            f.icon:SetTexture(h.icon or (M.ICONS .. "INV_Misc_QuestionMark"))
            f.label:SetWidth(h.w)
            f.name:SetWidth(h.w)
            f.label:SetText(h.pic and "" or h.label or "")
            f.name:SetText(h.pic and "" or h.shown or h.name or "")
            f.kind, f.words, f.item, f.quality = h.label, h.name, h.item, h.quality
            local names
            if h.bosses then
                names = {}
                for k, b in ipairs(h.bosses) do names[k] = b.name end
            end
            f.bosses = names
            if h.quality then
                local hex = Style.Quality(h.quality)
                f.name:SetTextColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
            else
                f.name:SetTextColor(Style.Color(h.colour or "text"))
            end
            local when = h.bosses and M.BlockDays(h.bosses) or (h.t and M.Day(h.t) or nil)
            f.tip = { (((h.bosses or (h.pic and h.label == "Dungeon boss")) and "" or h.label or "") .. " " .. (h.name or "")):gsub("^%s+", ""), h.where or (h.lv and ("Level " .. h.lv)) or "", when }
            f:Show()
        end
        for i = #placed + 1, #M.lights do M.lights[i]:Hide() end
        -- With nothing to stand on the road yet, it says what will.
        local empty = #candidates == 0 and next(M.byLevel) == nil and (not M.since or next(M.byDay) == nil) and not M.runBosses
        M.hint:SetShown(empty)
        if empty then
            M.hint:ClearAllPoints()
            M.hint:SetPoint("TOPLEFT", M.layer, "TOPLEFT", (aheadShown and headX + 40) or (v.left + 14), -(M.ROAD_Y + M.STEM_DOWN + 8))
            M.hint:SetText(M.at60 and "Each night in a dungeon or raid shows here as a dot." or
                "A first kill, a new blue, a dungeon boss:\neach will stand on the road, under the level it happened on.")
        end
    end

    -- Words that fit `room` on `line`, measured there: whole, or with their last words given up for "…". And
    -- how wide they are.
    function M.Shorten(text, line, room)
        line:SetText(text)
        local cut = false
        while Style.Wide(line, #text * 7) > room and text:find(" ", 1, true) do
            text, cut = text:gsub("%s*%S+$", ""), true
            line:SetText(text .. "…")
        end
        local wide = Style.Wide(line, #text * 7)
        line:SetText("")
        return cut and (text .. "…") or text, wide
    end

    -- What a card stands for: the levels ("1 to 40"), and the nights past them.
    function M.Span(units, from, to)
        local lo, hi, nights = nil, nil, 0
        for i = from, to do
            local u = units[i]
            if u and u.kind == "levels" then
                lo = lo or u.from or u.stops[1]
                hi = u.to or u.stops[#u.stops] or hi
            elseif u then
                nights = nights + #u.stops
            end
        end
        local what = lo and (lo == hi and tostring(lo) or ("%d to %d"):format(lo, hi)) or Counted(nights, "night")
        -- The numbers are levels: the card's small line says so.
        if lo and nights > 0 then return what, "levels and " .. Counted(nights, "night") .. "\n" end
        return what, lo and "levels " or ""
    end

    -- Your most used moves, a chip each: its picture, its name, how many times.
    -- They stand together in one muted card under the road, the road's own fill, as wide as it is.
    M.PAD = 14
    M.card = CreateFrame("Frame", nil, summary)
    M.card:SetPoint("TOPLEFT", 0, -(M.PANEL_Y + M.PANEL_H + M.UNDER))
    M.card:SetSize(width, M.CARD_H)
    Style.Fill(M.card, "well")
    M.movesHead = Style.Text(M.card, 12, "gold", nil, true)
    M.movesHead:SetPoint("TOPLEFT", M.PAD, -14)
    M.movesHead:SetText("MOST USED MOVES")
    M.noMoves = Style.Text(M.card, 12, "muted")
    M.noMoves:SetPoint("TOPLEFT", M.PAD, -40)
    M.noMoves:SetText("Nothing cast yet. Your moves show here as you use them.")
    function M.Chip(i)
        local c = M.chips[i]
        if c then return c end
        c = CreateFrame("Frame", nil, M.card)
        c:SetHeight(30)
        Style.Box(c, 5, "well", "cardLine")
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(18, 18)
        c.icon:SetPoint("LEFT", 8, 0)
        c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        c.name = Style.Text(c, 12, "text")
        c.name:SetPoint("LEFT", 32, 0)
        c.n = Style.Text(c, 12, "secondary")
        c.n:SetPoint("LEFT", c.name, "RIGHT", 10, 0)
        M.chips[i] = c
        return c
    end

    -- Six small counts across the foot: a picture, the number, what it counts, a few words under it.
    M.countW = math.floor((width - 2 * M.PAD) / 6)
    M.rule = M.card:CreateTexture(nil, "ARTWORK")
    M.rule:SetColorTexture(Style.Color("line"))
    M.rule:SetPoint("TOPLEFT", M.PAD, -80)
    M.rule:SetPoint("TOPRIGHT", -M.PAD, -80)
    M.rule:SetHeight(1)
    for i = 1, 6 do
        local t = CreateFrame("Frame", nil, M.card)
        t:SetSize(M.countW - 8, 52)
        t:SetPoint("TOPLEFT", M.PAD + (i - 1) * M.countW, -94)
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(28, 28)
        t.icon:SetPoint("TOPLEFT", 0, -2)
        t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t.icon:SetTexture(M.ICONS .. M.COUNT_ICON[i])
        t.n = Style.Text(t, 15, "gold", nil, true)
        t.n:SetPoint("TOPLEFT", 38, 0)
        t.label = Style.Text(t, 12, "secondary")
        t.label:SetPoint("TOPLEFT", 38, -20)
        t.note = Style.Text(t, 11, "muted")
        t.note:SetPoint("TOPLEFT", 38, -36)
        for _, line in ipairs({ t.n, t.label, t.note }) do
            line:SetWidth(M.countW - 8 - 38)
            line:SetWordWrap(false)
            line:SetJustifyH("LEFT")
        end
        M.counts[i] = t
    end
    -- Where distance and jumps are counted from is said on the two tiles that count them.
    for _, tile in ipairs({ M.nums[2], M.counts[1] }) do
        tile:EnableMouse(true)
        tile:SetScript("OnEnter", Guard(M.Tip))
        tile:SetScript("OnLeave", Guard(M.Untip))
    end

    -- A number and its words; a number that reads as nothing ("0", "0-0", "0 yd", "0g") is muted: gold is
    -- for what's yours.
    -- `...`, shorter notes to fall back on, in order, while the note doesn't fit its line: a note is dropped
    -- to a shorter whole one, never cut ("mostly by Raging Reef Crawler", then "Raging Reef Crawler").
    function M.Say(t, figure, label, note, ...)
        t.n:SetText(figure)
        t.n:SetTextColor(Style.Color(figure:find("[1-9]") and "gold" or "muted"))
        t.label:SetText(label)
        t.note:SetText(note or "")
        for i = 1, select("#", ...) do
            if (t.note:GetStringWidth() or 0) <= (t.note:GetWidth() or 0) + 0.5 then break end
            t.note:SetText((select(i, ...)) or "")
        end
    end

    local function PaintSummary()
        local book = J.Book() or {}
        local levels = type(book.levels) == "table" and book.levels or {}
        local className, classFile = UnitClass("player")
        -- (Pretend.Level is the game's level unless /jsal pretend 60 is on; so are the nights.)
        local level = (ns.Pretend and ns.Pretend.Level()) or UnitLevel("player") or 1
        local life = (ns.Pretend and ns.Pretend.JournalData()) or (type(J.Nights) == "table" and J.Nights.Data()) or {}
        local at60 = level >= 60 and S60 ~= nil and S60.Road ~= nil
        M.book, M.levels, M.level, M.at60 = book, levels, level, at60
        name:SetText(ClassColor(classFile) .. (Compat.MyName() or UnitName("player")) .. "|r")
        local race = UnitRace and UnitRace("player")
        who:SetText(("Level %d %s%s"):format(level, race and (race .. " ") or "", className or ""))
        for _, f in ipairs({ M.face, M.head }) do
            f.ring:Paint(at60 and "gold" or (f == M.head and "gold" or "lineStrong"))
            if SetPortraitTexture then pcall(SetPortraitTexture, f.pic, "player") end
        end
        -- The time on record, and the pal you keep (no words for one you don't).
        local seconds = J.Stat("seconds") or 0
        local pal = ns.Pet and ns.Pet.Portrait and ns.Pet.Portrait() or nil
        M.palTexture = pal and pal.texture or nil
        M.record:SetText(Hours(seconds) .. " on record" .. (pal and ("  ·  with %s the %s"):format(pal.name or "your pal", pal.form or "pal") or ""))

        -- To the next level: how far, and how long at your pace; at 60, when and after how long.
        local xp, max = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
        M.track:SetShown(not at60 and max > 0)
        if at60 then
            M.toNext:SetText(M.Reached(levels, book, life.since60))
            local days = life.since60 and math.floor((Compat.ServerTime() - life.since60) / 86400)
            M.pace:SetText(days and ("  ·  %s at 60"):format(Counted(days, "day")) or "")
        elseif max > 0 then
            local part = math.max(0, math.min(1, xp / max))
            M.fill:SetWidth(math.max(1, 340 * part))
            M.toNext:SetText(("%d%% of the way to %d"):format(math.floor(part * 100), level + 1))
            local rate = M.Pace(levels, level)
            M.pace:SetText(rate and ("  ·  about %s to go at your recent pace"):format(Hours((max - xp) / rate)) or "")
        else
            M.toNext:SetText("")
            M.pace:SetText("")
        end

        -- The four numbers. The game's own totals cover the whole life of the character; a rate beside one
        -- is from the Journal's own counting, over the time it has counted.
        local sum = { seconds = 0, foes = 0, quests = 0, n = 0 }
        for _, row in pairs(levels) do
            if type(row) == "table" then
                sum.seconds, sum.foes, sum.quests, sum.n = sum.seconds + (row.seconds or 0), sum.foes + (row.foes or 0), sum.quests + (row.quests or 0), sum.n + 1
            end
        end
        local hours = seconds / 3600
        local function Rate(n, per, unit)
            if per <= 0 or n <= 0 then return "" end
            return Count(math.floor(n / per + 0.5)) .. unit
        end
        local deaths = J.Total("deaths") or 0
        local killer = (J.Top(book.killers, 1) or {})[1]
        M.Say(M.nums[1], Count(J.Total("foes")), "Kills", sum.seconds >= 3600 and Rate(sum.foes, sum.seconds / 3600, " an hour") or "")
        M.Say(M.nums[2], Miles(J.Stat("yards")), "Travelled", hours >= 1 and ("%.1f mph"):format((J.Stat("yards") or 0) / 1760 / hours) or "")
        M.Say(M.nums[3], Count(J.Total("quests")), "Quests done", sum.n >= 2 and Rate(sum.quests, sum.n, " a level") or "")
        -- What you were fighting when you died, most often; deaths from before that was counted have none.
        M.Say(M.nums[4], Count(deaths), "Deaths", killer and ("mostly by " .. killer.key) or (deaths > 0 and "killer not known yet" or "you haven't died"),
            killer and killer.key or nil)

        -- The road: its stretches in the order you went, the nights since 60, and what stands under them. Worked
        -- out once while the journal stays as it is (and again when the game's names are asked again).
        local events = type(book.events) == "table" and book.events or {}
        local lastEvent, nights = events[#events], type(life.nights) == "table" and life.nights or {}
        local lastNight = nights[#nights]
        local said = { tostring(book), tostring(events), #events, tostring(lastEvent and lastEvent.t), tostring(lastEvent and lastEvent.k),
            level, tostring(at60), UnitLevel("player") or 0, tostring(nights), #nights, tostring(lastNight and lastNight.kills), tostring(life.bosses),
            tostring(life.since60), Road.Asked() }
        -- (Each level's place as it was kept, which a converter can change at login.)
        for lv = 1, 60 do
            local row = levels[lv]
            if type(row) == "table" then
                said[#said + 1] = lv .. "=" .. tostring(row.left) .. "/" .. tostring(row.seen) .. "/" .. tostring(row.deaths) .. "/" .. math.floor(tonumber(row.seconds) or 0)
            end
        end
        local roadKey = table.concat(said, ":")
        if roadKey ~= M.roadKey then
            M.since = at60 and S60.Road(life) or nil
            M.records = Road.Records(levels, level)
            local runs
            M.byLevel, M.diedIn, runs = Road.Highlights(book, level, M.records)
            M.byDay = {}
            M.nightRuns = nil
            if M.since then
                local stops
                M.nightRuns, stops = Road.NightRuns(M.since)
                local worst
                for _, d in ipairs(stops) do
                    if d.deaths >= 2 and (not worst or d.deaths > worst.deaths) then worst = d end
                end
                -- A moment at 60 stands on the night it happened in.
                local function OnNight(t, h)
                    local night = Road.NightOf(stops, t)
                    if not night then return end
                    M.byDay[night.key] = M.byDay[night.key] or {}
                    table.insert(M.byDay[night.key], h)
                end
                for _, f in ipairs(M.since.firsts) do
                    OnNight(f.t, { rank = 1, label = f.raid and "Raid boss" or "First kill", name = f.name, id = f.id, pic = true, icon = M.ICONS .. "INV_Misc_Head_Dragon_01", t = f.t, where = "First kill at 60",
                                   place = f.place })
                end
                for _, e in ipairs(events) do
                    if e.k == "loot" and (tonumber(e.q) or 0) >= 4 and life.since60 and (e.t or 0) >= life.since60 then
                        local h = Road.Moment(e)
                        if h then h.t = e.t; h.where = "At 60"; OnNight(e.t, h) end
                    end
                end
                if worst then
                    M.byDay[worst.key] = M.byDay[worst.key] or {}
                    table.insert(M.byDay[worst.key], { rank = 2, label = "Worst night", name = Counted(worst.deaths, "death"), icon = M.ICONS .. "INV_Misc_Bone_HumanSkull_01",
                                                       t = worst.t, where = table.concat(worst.places, ", ") })
                end
                Road.Group(M.byDay)
            end
            M.runBosses = nil
            for _, r in ipairs(runs or {}) do if #r.list > 0 then M.runBosses = true end end
            M.units = Road.Units(book, level, M.since, UnitLevel("player"), { byLevel = M.byLevel, byDay = M.byDay, name = M.TitleWide, runs = runs,
                nightRuns = M.nightRuns })
            M.roadKey = roadKey
        end
        local units = M.units
        -- It opens at you (at 60, with the gold 60 in view); a scroll back stays while the road is the same length.
        if #units ~= M.unitCount then M.last, M.unitCount = Road.Opening(units, width, not at60), #units end
        M.roadHead:SetText(at60 and "YOUR ROAD" or "YOUR ROAD TO 60")
        M.legend:SetText(at60 and "a dot for each level, then each night since 60; a bigger night took longer"
            or "a dot for each level")
        M.PaintRoad()

        -- Your most used moves, as many as fit the width; the most in gold.
        local spells = J.Top(book.spells, 5) or {}
        local x, shown = 0, 0
        for i, e in ipairs(spells) do
            local c = M.Chip(i)
            c.name:SetText(e.key)
            c.n:SetText(Count(e.n))
            c.n:SetTextColor(Style.Color(i == 1 and "gold" or "secondary"))
            c.icon:SetTexture(J.SpellIcon(e.key) or (M.ICONS .. "INV_Misc_QuestionMark"))
            local w = math.ceil(32 + Style.Wide(c.name, #e.key * 7) + 10 + Style.Wide(c.n, #Count(e.n) * 7) + 12)
            c:SetWidth(w)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", M.card, "TOPLEFT", M.PAD + x, -38)
            c:SetShown(x + w <= width - 2 * M.PAD)
            if x + w <= width - 2 * M.PAD then shown = i end
            x = x + w + 8
        end
        for i = #spells + 1, #M.chips do M.chips[i]:Hide() end
        M.noMoves:SetShown(shown == 0)

        -- The six counts.
        local source = J.MoneySource()
        local bosses = J.Bosses() or 0
        if at60 then bosses = math.max(bosses, S60.Kills(life)) end
        local firsts = at60 and S60.FirstKills(life) or nil
        M.Say(M.counts[1], Count(J.Stat("jumps")), "Jumps", hours >= 1 and Rate(J.Stat("jumps") or 0, hours, " an hour") or "")
        M.Say(M.counts[2], Count(J.Total("flights")), "Flights taken", "")
        M.Say(M.counts[3], Gold(J.Stat("spent")), "Gold spent", "")
        M.Say(M.counts[4], Gold(J.Total("earned")), "Gold earned", source and ("most from " .. source) or "")
        M.Say(M.counts[5], Count(bosses), bosses == 1 and "Dungeon boss" or "Dungeon bosses",
            firsts and ("%d first kill%s at 60"):format(firsts, firsts == 1 and "" or "s") or "")
        -- The wipes on every dungeon boss, as kept boss by boss; the line under says on how many bosses they
        -- happened (only those that cost at least one), and is empty when there are none.
        local wipes, wiped = 0, 0
        for _, b in pairs(type(life.bosses) == "table" and life.bosses or {}) do
            local w = type(b) == "table" and tonumber(b.wipes) or 0
            if w > 0 then wipes, wiped = wipes + w, wiped + 1 end
        end
        M.Say(M.counts[6], Count(wipes), wipes == 1 and "Dungeon wipe" or "Dungeon wipes", wiped > 0 and ("on %d %s"):format(wiped, wiped == 1 and "boss" or "bosses") or "")
        local counted = ("Distance and jumps are counted since %s."):format((date("%d %B %Y", book.since or Compat.ServerTime()):gsub("^0", "")))
        M.nums[2].tip = { "Travelled", counted }
        M.counts[1].tip = { "Jumps", counted }
    end

    -----------------------------------------------------------------
    -- Story: the moments by day, newest first. A day has a heading; a
    -- moment has its time, a square in its kind's colour, its words, and
    -- where it was when the words don't already say. The same thing several
    -- times in a day is one row that says how many. A column at the left
    -- chooses what to show, all of it or one kind, each kind with its square
    -- and how many moments it has; under those are the days, each with its
    -- count, and a click on one brings it to the top.
    -----------------------------------------------------------------
    local story = View("story")
    local S = { filters = {}, days = {}, rows = {}, heads = {}, offset = 0, RAIL_W = 220, KIND_H = 32, DAY_H = 26, DAYS = 12,
                HEAD_H = 40, ROW_H = 32, TALL_H = 48, TEXT_X = 96 }
    -- The moments stand right of the column, with the rest of the width.
    S.X = S.RAIL_W + 26
    S.W = width - S.X
    S.room = height - 52 - 24
    S.TINT, S.OTHER = TINT, OTHER
    -- A night's words, and its line of facts (Journal\Since60.lua).
    if ns.JournalSince60 then S.NightText, S.NightMore = ns.JournalSince60.StoryText, ns.JournalSince60.StoryMore end

    -- A row of the column at the left: a word, and a count at its right.
    -- Its word lights under the pointer, and stays lit while it's chosen.
    function S.RailRow(y, tall, size)
        local b = CreateFrame("Button", nil, story)
        b:SetSize(S.RAIL_W, tall)
        b:SetPoint("TOPLEFT", 0, -y)
        b.label = Style.Text(b, size, "secondary")
        b.label:SetPoint("LEFT", 10, 0)
        b.count = Style.Text(b, 12, "muted")
        b.count:SetPoint("RIGHT", -10, 0)
        b.count:SetJustifyH("RIGHT")
        b:SetScript("OnEnter", Guard(function(self) self.label:SetTextColor(Style.Color("text")) end))
        b:SetScript("OnLeave", Guard(function(self)
            self.label:SetTextColor(Style.Color(self.selected and "text" or (self.empty and "muted" or "secondary")))
        end))
        return b
    end

    -- What to show: all of it, or one kind, each with its square and how
    -- many moments it has.
    local showHead = Style.Text(story, 11, "gold", nil, true)
    showHead:SetPoint("TOPLEFT", 10, -10)
    showHead:SetText("SHOW")
    for i, f in ipairs({ { nil, "All" }, { "nights", "Nights", "night" }, { "levels", "Levels", "level" }, { "kills", "Kills", "kill" }, { "loot", "Loot", "loot" },
                         { "deaths", "Deaths", "death" }, { "pals", "Pals", "pet" }, { "more", "More", "other" } }) do
        local b = S.RailRow(34 + (i - 1) * S.KIND_H, S.KIND_H, 13)
        b.fill = Style.Round(b, 5, "well")
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetSize(8, 8)
        b.mark:SetPoint("LEFT", 10, 0)
        local c = f[3] and (S.TINT[f[3]] or S.OTHER) or { Style.Color("muted") }
        b.mark:SetColorTexture(c[1], c[2], c[3])
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", 28, 0)
        b.label:SetText(f[2])
        b:SetScript("OnClick", Guard(function()
            S.filter, S.offset = f[1], 0
            Paint()
        end))
        S.filters[#S.filters + 1] = { key = f[1], button = b }
    end
    -- The days, newest first, each with how many moments it has: a click
    -- brings that day to the top. The last row stands for all the days
    -- past those listed.
    S.daysY = 34 + 8 * S.KIND_H + 24
    local jumpHead = Style.Text(story, 11, "gold", nil, true)
    jumpHead:SetPoint("TOPLEFT", 10, -S.daysY)
    jumpHead:SetText("JUMP TO")
    for i = 1, S.DAYS + 1 do
        local b = S.RailRow(S.daysY + 22 + (i - 1) * S.DAY_H, S.DAY_H, 12)
        b:SetScript("OnClick", Guard(function(self)
            if not self.at then return end
            S.offset = self.at
            Paint()
        end))
        S.days[i] = b
    end

    local storyFoot = Style.Text(story, 11, "muted")
    storyFoot:SetPoint("BOTTOMLEFT", S.X, 0)
    story:EnableMouseWheel(true)
    story:SetScript("OnMouseWheel", Guard(function(_, delta)
        S.offset = math.max(0, S.offset - delta * 3)
        Paint()
    end))

    -- A day's name: "Today", "Yesterday" or "12 November".
    function S.DayName(t)
        local word = Day(t)
        if word == "today" or word == "yesterday" then return word:sub(1, 1):upper() .. word:sub(2) end
        local form = date("%Y", t) == date("%Y", Compat.ServerTime()) and "%d %B" or "%d %B %Y"
        return (date(form, t):gsub("^0", ""))
    end

    -- A day's heading: its name in capitals.
    function S.DayHead(t)
        return S.DayName(t):upper()
    end

    S.Clock = Clock

    -- What the page lists, from the moments newest first: a heading where a
    -- day starts, then a row a moment. The same words again between two
    -- level rows of a day join the row that already has them. A pal's moment of two sentences has its
    -- second on a line of its own. A heading knows its day's name and how
    -- many moments the day has, for the column's list of days.
    function S.Items(list)
        local items, day, head, byText, top = {}, nil, nil, nil, nil
        local night
        for _, e in ipairs(list) do
            local t = e.till or e.t or 0
            local d = date("%Y%m%d", t)
            -- A level row ends a fold: the same words below it happened at
            -- another level and are a row of their own.
            if d ~= day or e.k == "level" then byText = {} end
            if d ~= day then
                day, head = d, S.DayHead(t)
                top = { head = head, name = S.DayName(t), moments = 0, h = S.HEAD_H }
                items[#items + 1] = top
            end
            top.moments = top.moments + 1
            -- A night holds the moments from when it began to when it ended.
            if e.k == "night" then
                night = e
            elseif night and not ((e.t or 0) >= (night.t or 0) and (e.t or 0) <= (night.till or night.t or 0) + 60) then
                night = nil
            end
            local key = tostring(e.k) .. ":" .. tostring(e.s) .. (e.k == "night" and (":" .. tostring(e.night)) or "")
                .. ((night and e.k ~= "night") and ":night" or "")
            local same = byText[key]
            if same then
                same.n = same.n + 1
                if e.z and not same.seen[e.z] then
                    same.seen[e.z] = true
                    same.places[#same.places + 1] = e.z
                end
            else
                local text, more = e.s or "", nil
                -- Notes saved in older words are read in the newer ones.
                -- A guild's name is shown the game's way, in angle brackets, so it doesn't run into the words.
                if e.k == "guild" then
                    text = text:gsub("^Joined (.+)$", function(g) return "Joined the guild " .. GuildNamed(g) end)
                    text = text:gsub("^Left (.+)$", function(g) return "Left " .. GuildNamed(g) end)
                end
                if e.k == "start" then text = text:gsub("^This journal begins, at level", "This Journal begins at level") end
                if e.k == "pet" then
                    local first, rest = text:match("^(.-[%.!]) (.+)$")
                    if first then text, more = first, rest end
                end
                local inNight = night ~= nil and e.k ~= "night" and night or nil
                if e.k == "night" then more = S.NightMore and S.NightMore(e) or nil end
                local it = { e = e, n = 1, day = head, text = text, more = more, places = { e.z }, seen = {}, inNight = inNight,
                             h = more and S.TALL_H or S.ROW_H }
                if e.z then it.seen[e.z] = true end
                byText[key] = it
                items[#items + 1] = it
            end
        end
        return items
    end

    function S.Head(i)
        local h = S.heads[i]
        if h then return h end
        h = CreateFrame("Frame", nil, story)
        h:SetSize(S.W, S.HEAD_H - 6)
        Style.Rule(h, "BOTTOM", "lineStrong")
        h.text = Style.Text(h, 11, "secondary", nil, true)
        h.text:SetPoint("BOTTOMLEFT", 0, 8)
        S.heads[i] = h
        return h
    end

    function S.Row(i)
        local r = S.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, story)
        r:SetSize(S.W, S.ROW_H)
        Style.Rule(r, "BOTTOM", "line")
        r.time = Style.Text(r, 11, "muted")
        r.time:SetPoint("TOPRIGHT", r, "TOPLEFT", 64, -9)
        r.time:SetJustifyH("RIGHT")
        r.mark = r:CreateTexture(nil, "ARTWORK")
        r.mark:SetSize(8, 8)
        r.mark:SetPoint("TOPLEFT", 76, -12)
        r.text = Style.Text(r, 14, "text")
        r.text:SetPoint("TOPLEFT", S.TEXT_X, -7)
        r.text:SetWordWrap(false)
        r.text:SetJustifyH("LEFT")
        r.more = Style.Text(r, 11, "muted")
        r.more:SetPoint("TOPLEFT", S.TEXT_X, -28)
        r.more:SetWordWrap(false)
        r.more:SetJustifyH("LEFT")
        -- How many times, on a row that stands for several.
        r.times = Style.Tag(r, "")
        r.times:SetPoint("LEFT", r.text, "RIGHT", 10, 0)
        r.where = Style.Text(r, 11, "muted")
        r.where:SetPoint("TOPRIGHT", 0, -9)
        r.where:SetWidth(230)
        r.where:SetJustifyH("RIGHT")
        r.where:SetWordWrap(false)
        -- A night's line, from its square down through the moments it holds.
        r.link = r:CreateTexture(nil, "ARTWORK")
        r.link:SetWidth(1)
        r.link:SetColorTexture(Style.Color("lineStrong"))
        r.setTag = Style.Tag(r, "piece of your set", "gold", true)
        r.setTag:SetPoint("LEFT", r.text, "RIGHT", 10, 0)
        S.rows[i] = r
        return r
    end

    local function PaintStory()
        -- The column: which kind is chosen, and how many moments each has.
        -- The chosen kind's list is asked for last, so it's the one in hand.
        for _, f in ipairs(S.filters) do
            local b, chosen = f.button, f.key == S.filter
            b.selected = chosen
            b.fill:SetShown(chosen)
            if not chosen then
                f.n = #J.Story(f.key)
                b.count:SetText(tostring(f.n))
            end
        end
        local list = J.Story(S.filter)
        for _, f in ipairs(S.filters) do
            local b = f.button
            if f.key == S.filter then
                f.n = #list
                b.count:SetText(tostring(f.n))
            end
            -- A kind with nothing yet is dimmed, not hidden, so the column keeps its shape from one
            -- character to the next.
            b.empty = f.n == 0
            b.label:SetTextColor(Style.Color(b.selected and "text" or (b.empty and "muted" or "secondary")))
            b.mark:SetAlpha(b.empty and 0.35 or 1)
        end
        local items = S.Items(list)
        -- Its days: a row for each of the first few, then one for the rest.
        local listed, rest = 0, nil
        for index, it in ipairs(items) do
            if it.head then
                if listed < S.DAYS then
                    listed = listed + 1
                    local b = S.days[listed]
                    b.at = index - 1
                    b.label:SetText(it.name)
                    b.count:SetText(tostring(it.moments))
                    b:Show()
                elseif rest then
                    rest.moments = rest.moments + it.moments
                else
                    rest = { at = index - 1, moments = it.moments }
                end
            end
        end
        for i = listed + 1, #S.days do S.days[i]:Hide() end
        if rest then
            local b = S.days[S.DAYS + 1]
            b.at = rest.at
            b.label:SetText("Earlier")
            b.count:SetText(tostring(rest.moments))
            b:Show()
        end
        jumpHead:SetShown(listed > 0)

        -- The furthest down the list can start with the page still full,
        -- with room kept for the day's heading at the top.
        local room, last = S.room - S.HEAD_H, #items + 1
        while last > 1 and room >= items[last - 1].h do
            last = last - 1
            room = room - items[last].h
        end
        S.offset = math.max(0, math.min(S.offset, last - 1))
        local y, at, heads, rows = 0, S.offset + 1, 0, 0
        local function Head(text)
            heads = heads + 1
            local h = S.Head(heads)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", S.X, -y)
            h.text:SetText(text)
            h:Show()
            y = y + S.HEAD_H
        end
        -- A page that starts partway through a day still names the day.
        if items[at] and not items[at].head then Head(items[at].day) end
        while items[at] and y + items[at].h <= S.room do
            local it = items[at]
            if it.head then
                Head(it.head)
            else
                rows = rows + 1
                local r, e = S.Row(rows), it.e
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", S.X, -y)
                r:SetHeight(it.h)
                r.time:SetText(S.Clock(e.till or e.t or 0))
                local c = S.TINT[e.k] or S.OTHER
                r.mark:SetColorTexture(c[1], c[2], c[3])
                local text = S.NightText and S.NightText(it) or it.text
                -- The line through a night: down from its square, and through each of its moments.
                local nextIt = items[at + 1]
                local held = nextIt and nextIt.inNight ~= nil and (e.k == "night" or it.inNight ~= nil)
                r.link:ClearAllPoints()
                r.link:SetPoint("TOP", r, "TOPLEFT", 80, (e.k == "night") and -16 or 0)
                r.link:SetPoint("BOTTOM", r, "BOTTOMLEFT", 80, held and 0 or (it.h - 16))
                r.link:SetShown(e.k == "night" and held or it.inNight ~= nil)
                r.setTag:SetShown(it.inNight ~= nil and e.set == true)
                if e.k == "level" then text = "|cffe3b04b" .. text .. "|r" .. (e.photo and "  |cff9a9688photo taken|r" or "") end
                if e.k == "loot" and e.q then
                    text = text:gsub(": ([^|]+)$", ": |cff" .. Style.Quality(e.q) .. "%1|r")
                end
                -- Where it was, unless the words already name the place.
                local place = table.concat(it.places, ", ")
                if #it.places == 1 and it.text:find(it.places[1], 1, true) then place = "" end
                -- A night names its place, and so do the moments it holds.
                if e.k == "night" or it.inNight then place = "" end
                r.where:SetText(place)
                -- Its own width first: a row is used again, and a line cut
                -- to the last one's width would measure no wider than that.
                r.text:SetWidth(0)
                r.text:SetText(text)
                local most = S.W - S.TEXT_X - (place ~= "" and 240 or 8) - (it.n > 1 and 50 or 0)
                local wide = r.text.GetStringWidth and r.text:GetStringWidth()
                r.text:SetWidth((type(wide) == "number" and wide > 0) and math.min(most, wide + 2) or most)
                -- The facts line has the row's room: to its right edge, or to where the place begins.
                r.more:SetWidth(S.W - S.TEXT_X - (place ~= "" and 240 or 8))
                r.more:SetText(it.more or "")
                r.times:SetShown(it.n > 1)
                if it.n > 1 then r.times:Say("×" .. it.n) end
                r:Show()
                y = y + it.h
            end
            at = at + 1
        end
        for i = heads + 1, #S.heads do S.heads[i]:Hide() end
        for i = rows + 1, #S.rows do S.rows[i]:Hide() end
        storyFoot:SetText(#list == 0 and "Nothing here yet. It fills in as you play."
            or (items[at] and S.offset > 0 and "Scroll for older and newer days."
                or items[at] and "Scroll for older days."
                or S.offset > 0 and "Scroll for newer days." or ""))
    end

    -----------------------------------------------------------------
    -- By level: the levels in tens, newest first, each ten a line with its
    -- own sums that opens to a row a level; the ten you're in starts open.
    -- Then the totals. With the tens to break the page up there's room to
    -- breathe: a ten's line is taller with a gap over it, a level has a thin
    -- rule under it where every other one had a band. The level you're on is
    -- marked, XP an hour has a bar beside it, gold and silver each have a
    -- place of their own so a column reads down, the net has its sign and
    -- colour, and a death is red. The time a level took has a grey bar beside
    -- it, against the longest. Over the table, four records: the level with
    -- the best pace (the most XP an hour; the fastest level was always one of
    -- the first few, which take minutes) and the longest, of those seen start
    -- to end, the one with the
    -- most deaths, and the one that earned the most over what it spent.
    -----------------------------------------------------------------
    local levels = View("levels")
    local L = { rows = {}, records = {}, open = {}, offset = 0, ROW_H = 30, GROUP_H = 36, GROUP_GAP = 12, TOP = 104, BAR_W = 66, TIME_W = 66,
                GAP = 4, RECORD_H = 64 }
    -- Where each column ends; the level's, and each bar's, is where it starts.
    L.X = { level = 12, time = 166, timeBar = 176, xp = 338, bar = 348, rate = 500, earned = 604, spent = 708,
            net = 812, foes = 882, quests = 952, deaths = width - 8 }
    -- The room for the lines, over the totals and the words under them.
    L.room = height - 52 - L.TOP - (L.ROW_H + 14) - 44
    L.max = math.max(1, math.floor(L.room / L.ROW_H))

    -- One row's words, on a frame: each a line of text ending at its column.
    function L.Cells(parent, size, bold)
        local cells = {}
        local function Right(x)
            local t = Style.Text(parent, size, "secondary", nil, bold)
            t:SetPoint("RIGHT", parent, "LEFT", x, 0)
            t:SetJustifyH("RIGHT")
            return t
        end
        cells.level = Style.Text(parent, size + 1, "text", nil, true)
        cells.level:SetPoint("LEFT", L.X.level, 0)
        cells.time, cells.xp, cells.rate = Right(L.X.time), Right(L.X.xp), Right(L.X.rate)
        for _, key in ipairs({ "earned", "spent", "net" }) do
            cells[key] = Right(L.X[key])
            -- The gold ends a space's width before the silver's first digit, so "7g 61s" reads as one
            -- amount; the silver is two digits whenever there's gold, so the gold still lines up.
            cells[key .. "Gold"] = Right(L.X[key])
            cells[key .. "Gold"]:ClearAllPoints()
            cells[key .. "Gold"]:SetPoint("RIGHT", cells[key], "LEFT", -L.GAP, 0)
        end
        cells.foes, cells.quests, cells.deaths = Right(L.X.foes), Right(L.X.quests), Right(L.X.deaths)
        return cells
    end

    -- The records, four across: what it's the record for, the level in large
    -- figures, and its figure at the right.
    L.recordW = math.floor((width - 3 * 12) / 4)
    for i, record in ipairs({ { "BEST PACE", "green" }, { "LONGEST", "text" }, { "MOST DEATHS", "red" }, { "BEST FOR GOLD", "green" } }) do
        local c = CreateFrame("Frame", nil, levels)
        c:SetSize(L.recordW, L.RECORD_H)
        c:SetPoint("TOPLEFT", (i - 1) * (L.recordW + 12), 0)
        Style.Box(c, 6, "well", "cardLine")
        c.head = Style.Text(c, 11, "gold", nil, true)
        c.head:SetPoint("TOPLEFT", 16, -14)
        c.head:SetText(record[1])
        local under = Style.Text(c, 12, "muted")
        under:SetPoint("TOPLEFT", 16, -33)
        under:SetText("level")
        c.level = Style.Text(c, 26, "text", nil, true)
        c.level:SetPoint("LEFT", 16 + Style.Wide(c.head, #record[1] * 8) + 14, 0)
        c.value = Style.Text(c, 14, record[2], nil, true)
        c.value:SetPoint("RIGHT", -16, 0)
        c.value:SetJustifyH("RIGHT")
        L.records[i] = c
    end

    local header = CreateFrame("Frame", nil, levels)
    header:SetSize(width, 20)
    header:SetPoint("TOPLEFT", 0, -(L.TOP - 24))
    Style.Rule(header, "BOTTOM", "lineStrong")
    for _, col in ipairs({ { "LEVEL", "level", true }, { "TIME", "time" }, { "XP", "xp" }, { "XP AN HOUR", "rate" }, { "GOLD IN", "earned" },
                           { "GOLD OUT", "spent" }, { "NET", "net" }, { "KILLS", "foes" }, { "QUESTS", "quests" }, { "DEATHS", "deaths" } }) do
        local t = Style.Text(header, 10, "muted", nil, true)
        if col[3] then
            t:SetPoint("LEFT", L.X[col[2]], 0)
        else
            t:SetPoint("RIGHT", header, "LEFT", L.X[col[2]], 0)
            t:SetJustifyH("RIGHT")
        end
        t:SetText(col[1])
    end
    for i = 1, L.max do
        -- A level's row, or the line for a ten of them, which a click opens
        -- and closes.
        local r = CreateFrame("Button", nil, levels)
        r:SetScript("OnClick", Guard(function(self)
            if not self.ten then return end
            L.open[self.ten] = not self.opened
            Paint()
        end))
        r:SetSize(width, L.ROW_H)
        Style.Rule(r, "BOTTOM", "line")
        r.band = Style.Fill(r, "well")
        r.edge = r:CreateTexture(nil, "ARTWORK")
        r.edge:SetColorTexture(Style.Color("gold"))
        r.edge:SetPoint("TOPLEFT")
        r.edge:SetPoint("BOTTOMLEFT")
        r.edge:SetWidth(3)
        r.cells = L.Cells(r, 12)
        -- The level you're on.
        r.now = Style.Tag(r, "now", true)
        r.now:SetPoint("LEFT", r.cells.level, "RIGHT", 10, 0)
        -- How long the level took, beside the longest of them.
        r.timeTrack = CreateFrame("Frame", nil, r)
        r.timeTrack:SetSize(L.TIME_W, 4)
        r.timeTrack:SetPoint("LEFT", L.X.timeBar, 0)
        Style.Fill(r.timeTrack, "line")
        r.timeBar = r.timeTrack:CreateTexture(nil, "ARTWORK")
        r.timeBar:SetPoint("TOPLEFT")
        r.timeBar:SetPoint("BOTTOMLEFT")
        r.timeBar:SetColorTexture(Style.Color("lineStrong"))
        -- How fast the level went, beside the fastest of them.
        r.track = CreateFrame("Frame", nil, r)
        r.track:SetSize(L.BAR_W, 4)
        r.track:SetPoint("LEFT", L.X.bar, 0)
        Style.Fill(r.track, "line")
        r.bar = r.track:CreateTexture(nil, "ARTWORK")
        r.bar:SetPoint("TOPLEFT")
        r.bar:SetPoint("BOTTOMLEFT")
        r.bar:SetColorTexture(Style.Color("gold"))
        L.rows[i] = r
    end
    local totalRow = CreateFrame("Frame", nil, levels)
    totalRow:SetSize(width, L.ROW_H + 6)
    Style.Rule(totalRow, "TOP", "lineStrong")
    L.total = L.Cells(totalRow, 12, true)
    local levelFoot = Style.Text(levels, 11, "muted")
    levelFoot:SetWidth(width)
    levelFoot:SetJustifyH("LEFT")
    levels:EnableMouseWheel(true)
    levels:SetScript("OnMouseWheel", Guard(function(_, delta)
        L.offset = math.max(0, L.offset - delta * 3)
        Paint()
    end))

    -- XP an hour, or nil for a level with none, or under a minute of it.
    function L.Rate(xp, seconds)
        if not xp or xp <= 0 or not seconds or seconds < 60 then return nil end
        return xp / (seconds / 3600)
    end

    -- An amount in a money column: the gold in its place and the silver in
    -- its, so both line up down the page. Under a gold it's silver alone,
    -- and under a silver, copper. Nothing is a grey dash.
    function L.Money(cells, key, copper, sign, color)
        copper = math.floor(math.abs(copper or 0))
        local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
        local gold, small = "", "-"
        if g > 0 then gold, small = ("%s%dg"):format(sign, g), ("%02ds"):format(s)
        elseif s > 0 then small = ("%s%ds"):format(sign, s)
        elseif c > 0 then small = ("%s%dc"):format(sign, c) end
        for _, cell in ipairs({ cells[key .. "Gold"], cells[key] }) do
            cell:SetTextColor(Style.Color(copper > 0 and color or "muted"))
            cell:SetAlpha(copper > 0 and 1 or 0.6)
        end
        cells[key .. "Gold"]:SetText(gold)
        cells[key]:SetText(small)
    end

    -- An amount as L.Money shows it: whole silver from a silver up, else copper.
    function L.Shown(copper)
        copper = math.floor(copper or 0)
        return math.abs(copper) >= 100 and math.floor(copper / 100) * 100 or copper
    end

    function L.Fill(cells, label, row, color)
        cells.level:SetText(label)
        cells.time:SetText(Hours(row.seconds))
        cells.xp:SetText(row.xp and row.xp > 0 and Count(row.xp) or "-")
        local rate = L.Rate(row.xp, row.seconds)
        cells.rate:SetText(rate and Count(rate) or "-")
        for _, key in ipairs({ "time", "xp", "foes", "quests" }) do cells[key]:SetTextColor(Style.Color(color)) end
        cells.rate:SetTextColor(Style.Color("text"))
        L.Money(cells, "earned", row.earned, "", color)
        L.Money(cells, "spent", row.spent, "", color)
        -- The net is worked from the earned and spent as they read, so the row adds up.
        local net = L.Shown(row.earned) - L.Shown(row.spent)
        L.Money(cells, "net", net, net < 0 and "–" or "+", net < 0 and "red" or "green")
        cells.foes:SetText(Count(row.foes))
        cells.quests:SetText(Count(row.quests))
        local deaths = row.deaths or 0
        cells.deaths:SetText(Count(deaths))
        cells.deaths:SetTextColor(Style.Color(deaths > 0 and "red" or "muted"))
        cells.deaths:SetAlpha(deaths > 0 and 1 or 0.6)
        return rate
    end

    -- A pace in a record's few words: "15.4k XP/hr", "22k XP/hr", or the number whole under a
    -- thousand. (In full, "15,367 XP an hour" ran into the level's figure beside it.)
    function L.Pace(rate)
        local words = rate >= 1000 and ("%.1fk"):format(rate / 1000):gsub("%.0k$", "k") or tostring(math.floor(rate + 0.5))
        return words .. " XP/hr"
    end

    local function PaintLevels()
        local all = J.Book().levels or {}
        local now = UnitLevel("player")
        local groups, byTen, total, best, began, count = {}, {}, {}, 0, nil, 0
        -- The records: best pace, longest, most deaths, best for gold; and the
        -- longest any level took, for the time's bar.
        local records, slowest = { {}, {}, {}, {} }, 0
        local function Record(i, level, n, less)
            local held = records[i]
            if not held.level or (less and n < held.n) or (not less and n > held.n) or (n == held.n and level < held.level) then
                records[i] = { level = level, n = n }
            end
        end
        for level, row in pairs(all) do
            count = count + 1
            local took, died, net = row.seconds or 0, row.deaths or 0, (row.earned or 0) - (row.spent or 0)
            slowest = math.max(slowest, took)
            if level ~= now and not row.partial and took >= 60 then
                Record(1, level, L.Rate(row.xp, row.seconds) or 0)
                Record(2, level, took)
            end
            if died > 0 then Record(3, level, died) end
            if net > 0 then Record(4, level, net) end
            local ten = math.floor(level / 10) * 10
            local g = byTen[ten]
            if not g then
                g = { ten = ten, levels = {}, sum = {} }
                byTen[ten] = g
                groups[#groups + 1] = g
            end
            g.levels[#g.levels + 1] = { level = level, row = row }
            for _, k in ipairs({ "seconds", "xp", "earned", "spent", "foes", "quests", "deaths" }) do
                total[k] = (total[k] or 0) + (row[k] or 0)
                g.sum[k] = (g.sum[k] or 0) + (row[k] or 0)
            end
            best = math.max(best, L.Rate(row.xp, row.seconds) or 0)
            if row.partial then began = level end
        end
        table.sort(groups, function(a, b) return a.ten > b.ten end)
        for i, card in ipairs(L.records) do
            local held = records[i]
            local n = held.n or 0
            card.level:SetText(held.level and tostring(held.level) or "–")
            card.level:SetTextColor(Style.Color(held.level and "text" or "muted"))
            card.value:SetText(not held.level and "" or (i == 1 and L.Pace(n)) or (i == 2 and Hours(n)) or (i == 3 and (SKULL_TEXT .. " " .. Count(n)))
                or ("+" .. Compat.Coins(n)))
        end
        -- The page's lines: a line a ten, and under an open one its levels.
        -- With levels in one ten only, there's nothing to fold.
        local items, tens = {}, #groups > 1
        for _, g in ipairs(groups) do
            table.sort(g.levels, function(a, b) return a.level > b.level end)
            local open = true
            if tens then
                open = L.open[g.ten]
                if open == nil then open = g.ten == math.floor(now / 10) * 10 end
                items[#items + 1] = { group = g, open = open }
            end
            if open then
                for k, e in ipairs(g.levels) do items[#items + 1] = { level = e.level, row = e.row, k = k } end
            end
        end
        -- How tall a line is: a ten's is taller, with a gap over it unless
        -- it heads the page.
        local function Tall(it, first)
            return it.group and (L.GROUP_H + (first and 0 or L.GROUP_GAP)) or L.ROW_H
        end
        -- The furthest down the page can start and still be full.
        local room, last = L.room, #items + 1
        while last > 1 and room >= Tall(items[last - 1]) do
            last = last - 1
            room = room - Tall(items[last])
        end
        L.offset = math.max(0, math.min(L.offset, last - 1))
        local y, used = 0, 0
        for i = L.offset + 1, #items do
            local it = items[i]
            local h = Tall(it, y == 0)
            if y + h > L.room or used >= #L.rows then break end
            used = used + 1
            local r = L.rows[used]
            local own = it.group and L.GROUP_H or L.ROW_H
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(L.TOP + y + h - own))
            r:SetHeight(own)
            r:Show()
            r.ten, r.opened = it.group and it.group.ten or nil, it.open
            r:EnableMouse(it.group ~= nil)
            local rate
            if it.group then
                -- A ten: "+" to open or "–" to close, its levels, and the
                -- same sums across as a level has.
                local ten = it.group.ten
                local label = ten == 0 and "1 to 9" or (ten >= 60 and "60" or (ten .. " to " .. (ten + 9)))
                rate = L.Fill(r.cells, Style.Tint("gold") .. (it.open and "–" or "+") .. "|r  " .. label, it.group.sum, "text")
                r.band:Show()
                r.band:SetAlpha(1)
                r.edge:Hide()
                r.now:Hide()
            else
                -- A level: the one you're on has a fill, a gold edge and a tag.
                local mine = it.level == now
                rate = L.Fill(r.cells, tostring(it.level), it.row, "secondary")
                r.band:SetShown(mine)
                r.band:SetAlpha(0.6)
                r.edge:SetShown(mine)
                r.now:SetShown(mine)
            end
            r.track:SetShown(rate ~= nil and best > 0)
            if rate and best > 0 then r.bar:SetWidth(math.max(1, L.BAR_W * rate / best)) end
            r.timeTrack:SetShown(it.group == nil and slowest > 0)
            if not it.group and slowest > 0 then r.timeBar:SetWidth(math.max(1, L.TIME_W * (it.row.seconds or 0) / slowest)) end
            y = y + h
        end
        for i = used + 1, #L.rows do L.rows[i]:Hide() end
        local more = L.offset > 0 or L.offset + used < #items
        totalRow:ClearAllPoints()
        totalRow:SetPoint("TOPLEFT", 0, -(L.TOP + y + 10))
        -- The Total's kills are the Summary's number: the game's own count of every kill, which
        -- includes any before the Journal began or in the last second before a log out, that no
        -- level's row has.
        total.foes = J.Total("foes") or total.foes or 0
        L.Fill(L.total, "Total", total, "text")
        local notes = {}
        if all[now] then notes[#notes + 1] = "The level you're on is still in progress." end
        if began then notes[#notes + 1] = ("Level %d is where the Journal began, partway through."):format(began) end
        notes[#notes + 1] = ("%d level%s recorded%s."):format(count, count == 1 and "" or "s", more and ", scroll for the rest" or "")
        if tens then notes[#notes + 1] = "Click a group of levels to open or close it." end
        levelFoot:ClearAllPoints()
        levelFoot:SetPoint("TOPLEFT", 0, -(L.TOP + y + 10 + L.ROW_H + 6 + 14))
        levelFoot:SetText(table.concat(notes, "  "))
    end

    -- By boss: built the first time it's opened (Journal\ByBoss.lua).
    local bossView, PaintBosses = View("bosses"), nil

    -----------------------------------------------------------------
    -- Characters: every character of yours the Journal has seen.
    -----------------------------------------------------------------
    local chars = View("characters")
    -- A card a character, three across, the highest first: who it is and its
    -- level, then where it is, its gold, its rested XP (at 60, the reputation
    -- it shows as its XP bar) and its professions, each in the same place on
    -- every card. Those still levelling are ON THE ROAD, those at 60 under a
    -- heading of their own, AT 60. A character saved at level 1 is left out
    -- (a test character, or one made and left), unless it's the one you're on.
    -- Its professions are a line each, PROF_LINE apart; with four, TIGHT apart, so the card keeps its
    -- height and the tab its rows. A fifth (two primaries and Cooking, First Aid and Fishing) is a small
    -- "+1 more" after the fourth's name, naming it in a tooltip.
    local C = { cards = {}, GAP = 16, H = 200, HEAD = 30, FOOT = 30, PROFS = 4, PROF_LINE = 20, TIGHT = 15, REP = 56, ACROSS = 3, X_W = 30,
                CLASSES = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES",
                -- What forgetting takes, a short line each: one long line wrapped to the
                -- width of "Forget <name>" stood a word or two a line.
                FORGETS = { "Its card, raids and cooldowns,", "and its recipes in Crafting profit.", "It comes back if you log in on it." } }
    C.W = math.floor((width - 2 * C.GAP) / 3)
    C.ROOM = height - 52
    -- How many there are and their gold between them, at the right of the tab row.
    C.head = CreateFrame("Frame", nil, chars)
    C.head:SetSize(math.floor(width / 2), 30)
    C.head:SetPoint("TOPRIGHT", chars, "TOPRIGHT", 0, 44)
    local charCount = Style.Text(C.head, 14, "text", nil, true)
    local charGold = Style.Text(C.head, 14, "muted")
    charGold:SetPoint("RIGHT")
    charGold:SetJustifyH("RIGHT")
    charCount:SetJustifyH("RIGHT")
    C.road = Style.Section(chars, width)
    C.road.title:SetText("ON THE ROAD")
    C.sixty = Style.Section(chars, width)
    C.sixty.title:SetText("AT 60")
    -- As many rows as fit under one heading; two headings share them.
    C.rows = math.max(1, math.floor((C.ROOM - C.HEAD - C.FOOT + C.GAP) / (C.H + C.GAP)))

    -- The x on a card: muted, red under the pointer, and once clicked it reads
    -- "Sure?" for three seconds on that card alone; a click then forgets.
    function C.PaintX(card)
        local sure = C.armed ~= nil and C.armed.name == card.who
        card.x.mark:SetShown(not sure)
        card.x.sure:SetShown(sure)
        local colour = card.x.over and "red" or "muted"
        card.x.mark:SetTextColor(Style.Color(colour))
        card.x.sure:SetTextColor(Style.Color(colour))
        card.xW = sure and math.max(C.X_W, math.ceil(Style.Wide(card.x.sure, 31)) + 6) or C.X_W
        card.x:SetSize(card.xW, 44)
        C.Fit(card)
    end
    -- The name and the line under it keep clear of the level, and the level
    -- of the x. Their room is the same while the x reads "Sure?", which is a
    -- few points wider: the level moves into the gap left beside them.
    function C.Fit(card)
        local right = card.x:IsShown() and (6 + C.X_W + 4) or 16
        card.level:ClearAllPoints()
        if card.x:IsShown() then
            card.level:SetPoint("TOPRIGHT", card.x, "TOPLEFT", -4, -4)
        else
            card.level:SetPoint("TOPRIGHT", -16, -18)
        end
        local room = C.W - 72 - right - math.ceil(Style.Wide(card.level, 34)) - 10
        card.name:SetWidth(room)
        card.sub:SetWidth(room)
    end
    -- A card's profession lines, `pitch` apart from under the rule: the name, its bar, the skill.
    function C.PlaceProfs(card, pitch)
        for k, p in ipairs(card.profs) do
            local y = -134 - (k - 1) * pitch
            p.name:ClearAllPoints()
            p.name:SetPoint("TOPLEFT", 16, y)
            p.skill:ClearAllPoints()
            p.skill:SetPoint("TOPRIGHT", -16, y)
            p.track:ClearAllPoints()
            p.track:SetPoint("TOPLEFT", 136, y - 5)
        end
    end
    function C.Arm(card)
        local who, mark = card.who, {}
        if not who then return end
        if C.armed and C.armed.name == who then
            C.armed = nil
            GameTooltip:Hide()
            J.Forget(who)
            page.Refresh()
            return
        end
        C.armed = { name = who, mark = mark }
        for _, other in ipairs(C.cards) do C.PaintX(other) end
        Compat.After(3, function()
            if not (C.armed and C.armed.mark == mark) then return end
            C.armed = nil
            for _, other in ipairs(C.cards) do C.PaintX(other) end
        end)
    end

    for i = 1, C.rows * C.ACROSS do
        local c = CreateFrame("Frame", nil, chars)
        c:SetSize(C.W, C.H)
        -- The one you're on has a gold line round it, the rest their card's.
        c.box = Style.Box(c, 6, "well", "cardLine")
        -- Its class's picture, in a line of the class's colour.
        c.face = CreateFrame("Frame", nil, c)
        c.face:SetSize(44, 44)
        c.face:SetPoint("TOPLEFT", 16, -14)
        Style.Fill(c.face, "titleBar")
        c.face.edges = Style.Border(c.face, "lineStrong")
        c.face.icon = c.face:CreateTexture(nil, "ARTWORK")
        c.face.icon:SetPoint("TOPLEFT", 1, -1)
        c.face.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        c.face.icon:SetTexture(C.CLASSES)
        -- The x that forgets it, at the top right, as tall as the name's line.
        c.x = CreateFrame("Button", nil, c)
        c.xW = C.X_W
        c.x:SetSize(C.X_W, 44)
        c.x:SetPoint("TOPRIGHT", -6, -14)
        c.x.mark = Style.Text(c.x, 18, "muted")
        c.x.mark:SetPoint("CENTER")
        c.x.mark:SetText("×")
        c.x.sure = Style.Text(c.x, 12, "muted", nil, true)
        c.x.sure:SetPoint("CENTER")
        c.x.sure:SetText("Sure?")
        c.x.sure:Hide()
        c.x:SetScript("OnEnter", Guard(function(self)
            self.over = true
            C.PaintX(c)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Forget " .. (c.who or ""), Style.Color("text"))
            local r, g, b = Style.Color("muted")
            for _, line in ipairs(C.FORGETS) do GameTooltip:AddLine(line, r, g, b) end
            GameTooltip:Show()
        end))
        c.x:SetScript("OnLeave", Guard(function(self)
            self.over = false
            C.PaintX(c)
            GameTooltip:Hide()
        end))
        c.x:SetScript("OnClick", Guard(function() C.Arm(c) end))
        c.level = Style.Text(c, 27, "text", nil, true)
        c.level:SetJustifyH("RIGHT")
        c.name = Style.Text(c, 17, "text", nil, true)
        c.name:SetPoint("TOPLEFT", 72, -14)
        c.name:SetJustifyH("LEFT")
        c.name:SetWordWrap(false)
        -- Under the name: its class, and when you last played it, or
        -- "playing now" in gold for the one you're on.
        c.sub = Style.Text(c, 12, "muted")
        c.sub:SetPoint("TOPLEFT", 72, -39)
        c.sub:SetJustifyH("LEFT")
        c.sub:SetWordWrap(false)
        c.now = Style.Text(c, 12, "gold")
        c.now:SetText("playing now")
        local function Label(text, y)
            local t = Style.Text(c, 12, "muted")
            t:SetPoint("TOPLEFT", 16, y)
            t:SetText(text)
            return t
        end
        Label("Where", -82)
        c.where = Style.Text(c, 13, "text")
        c.where:SetPoint("TOPLEFT", 80, -81)
        c.where:SetWidth(C.W - 80 - 16 - 96)
        c.where:SetJustifyH("LEFT")
        c.where:SetWordWrap(false)
        c.gold = Style.Text(c, 13, "text", nil, true)
        c.gold:SetPoint("TOPRIGHT", -16, -81)
        c.gold:SetJustifyH("RIGHT")
        c.restLabel = Label("Rested", -106)
        c.track = CreateFrame("Frame", nil, c)
        c.track:SetSize(96, 6)
        c.track:SetPoint("TOPLEFT", 136, -111)
        Style.Fill(c.track, "window")
        c.bar = c.track:CreateTexture(nil, "ARTWORK")
        c.bar:SetPoint("TOPLEFT")
        c.bar:SetPoint("BOTTOMLEFT")
        c.bar:SetColorTexture(Style.Color("blue"))
        c.rest = Style.Text(c, 12, "muted")
        -- At 60, in Rested's place: the reputation that character shows as
        -- its XP bar. Its name where a profession's is, a small bar for how
        -- far through the standing, and the standing at the right in its
        -- colour. Placed and filled when painted.
        c.repName = Style.Text(c, 12, "text")
        c.repName:SetPoint("TOPLEFT", 16, -106)
        c.repName:SetJustifyH("LEFT")
        c.repName:SetWordWrap(false)
        c.repTrack = CreateFrame("Frame", nil, c)
        c.repTrack:SetSize(C.REP, 6)
        Style.Fill(c.repTrack, "window")
        c.repBar = c.repTrack:CreateTexture(nil, "ARTWORK")
        c.repBar:SetPoint("TOPLEFT")
        c.repBar:SetPoint("BOTTOMLEFT")
        c.repWord = Style.Text(c, 12, "text")
        c.repWord:SetPoint("TOPRIGHT", -16, -106)
        c.repWord:SetJustifyH("RIGHT")
        -- A rule, then its professions, a line each: the name, a bar for how
        -- far through the rank it is, and the skill. In the same place at
        -- every level, so a card at 60 is the same shape as any other.
        local rule = c:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(Style.Color("line"))
        rule:SetPoint("TOPLEFT", 16, -124)
        rule:SetPoint("TOPRIGHT", -16, -124)
        rule:SetHeight(1)
        c.profs = {}
        for k = 1, C.PROFS do
            local p = { name = Style.Text(c, 12, "text"), skill = Style.Text(c, 12, "text"), track = CreateFrame("Frame", nil, c) }
            p.name:SetWidth(112)
            p.name:SetJustifyH("LEFT")
            p.name:SetWordWrap(false)
            p.skill:SetJustifyH("RIGHT")
            p.track:SetSize(C.W - 136 - 16 - 70, 6)
            Style.Fill(p.track, "window")
            p.bar = p.track:CreateTexture(nil, "ARTWORK")
            p.bar:SetPoint("TOPLEFT")
            p.bar:SetPoint("BOTTOMLEFT")
            p.bar:SetColorTexture(Style.Color("gold"))
            c.profs[k] = p
        end
        C.PlaceProfs(c, C.PROF_LINE)
        -- A profession past the fourth: "+1 more" after the fourth's name, and under the pointer
        -- its name and skill.
        c.more = Style.Text(c, 11, "muted")
        c.more:SetText("+1 more")
        c.more:Hide()
        c.moreTip = CreateFrame("Frame", nil, c)
        c.moreTip:SetAllPoints(c.more)
        c.moreTip:EnableMouse(true)
        c.moreTip:Hide()
        c.moreTip:SetScript("OnEnter", Guard(function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local tr, tg, tb = Style.Color("text")
            local mr, mg, mb = Style.Color("muted")
            for _, p in ipairs(c.extra or {}) do
                local skill, cap = p.skill or 0, p.cap or 0
                GameTooltip:AddDoubleLine(p.name or "", cap > 0 and ("%d / %d"):format(skill, cap) or tostring(skill), tr, tg, tb, mr, mg, mb)
            end
            GameTooltip:Show()
        end))
        c.moreTip:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        c.none = Style.Text(c, 12, "muted")
        c.none:SetPoint("TOPLEFT", 16, -134)
        c.none:SetText("no professions yet")
        C.cards[i] = c
    end
    local charFoot = Style.Text(chars, 11, "muted")

    -- A standing's colour, as the game's own bar has them: Hated and Hostile
    -- red, Unfriendly amber, Neutral gold, Friendly to Exalted green.
    C.REACTION = { "red", "red", "amber", "gold", "green", "green", "green", "green" }
    -- At 60, Rested's line: the reputation that character showed as its XP
    -- bar when it last saved. A record saved before reputations were kept
    -- says the next login fills it; one saved with none shown says how to
    -- show one.
    function C.PaintRep(card, c, at60)
        local rep = at60 and c.rep
        local filled = type(rep) == "table" and C.REACTION[rep.reaction] ~= nil
        card.repName:SetShown(at60)
        card.repTrack:SetShown(filled)
        card.repWord:SetShown(filled)
        if not at60 then return end
        card.repName:SetTextColor(Style.Color(filled and "text" or "muted"))
        if not filled then
            card.repName:SetWidth(C.W - 32)
            card.repName:SetText(rep == false and "Show a reputation as your XP bar to see it here"
                or ("Shows after your next login on %s"):format(c.name or "it"))
            return
        end
        -- The standing's word is the game's own, in the player's language
        -- and the character's form of it.
        local colour, label, word = C.REACTION[rep.reaction], "FACTION_STANDING_LABEL" .. rep.reaction, nil
        if GetText then
            local ok, said = pcall(GetText, label, rep.sex or 2)
            if ok and type(said) == "string" then word = said end
        end
        card.repWord:SetText(word or _G[label] or "")
        card.repWord:SetTextColor(Style.Color(colour))
        -- The bar ends where the professions' bars do, or sooner where the
        -- word needs the room; the name has what's left, and a name too long
        -- for it is cut at a letter, never run over the bar.
        local right = math.min(C.W - 86, C.W - 16 - 10 - math.ceil(card.repWord:GetStringWidth() or 0))
        local need = rep.need or 0
        card.repTrack:ClearAllPoints()
        card.repTrack:SetPoint("TOPLEFT", right - C.REP, -111)
        card.repBar:SetWidth(math.max(1, C.REP * (need > 0 and math.max(0, math.min(1, (rep.have or 0) / need)) or 1)))
        card.repBar:SetColorTexture(Style.Color(colour))
        card.repName:SetWidth(right - C.REP - 10 - 16)
        card.repName:SetText(rep.name or "")
    end

    -- One card painted with a character: `me` is the one you're on.
    function C.PaintCard(card, c, me)
        card:Show()
        local mine = c.name == me
        card.who = c.name
        card.box:Paint(nil, mine and "gold" or "cardLine")
        -- The one you're on has no x: its next save would bring it back.
        card.x:SetShown(not mine and c.name ~= nil)
        card.name:SetText(ClassColor(c.classFile) .. (c.name or "?") .. "|r")
        local class = c.class or ""
        card.now:SetShown(mine)
        if mine then
            card.sub:SetText(class ~= "" and (class .. "  ·") or "")
            card.now:ClearAllPoints()
            card.now:SetPoint("TOPLEFT", 72 + (class ~= "" and (math.ceil(Style.Wide(card.sub, #class * 6 + 10)) + 5) or 0), -39)
        else
            card.sub:SetText(class .. (c.updated and ((class ~= "" and "  ·  " or "") .. "played " .. Ago(c.updated)) or ""))
        end
        -- The class's picture is a part of one sheet of them all.
        local coords = CLASS_ICON_TCOORDS and c.classFile and CLASS_ICON_TCOORDS[c.classFile]
        local colour = RAID_CLASS_COLORS and c.classFile and RAID_CLASS_COLORS[c.classFile]
        card.face.icon:SetShown(coords ~= nil)
        if coords then card.face.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
        for _, edge in ipairs(card.face.edges) do
            if colour then edge:SetColorTexture(colour.r, colour.g, colour.b) else edge:SetColorTexture(Style.Color("lineStrong")) end
        end
        card.level:SetText(c.level or "?")
        -- A character too low to have done much is quieter.
        card.level:SetTextColor(Style.Color((c.level or 0) >= 10 and "text" or "muted"))
        card.where:SetText(c.zone or "somewhere")
        -- Nothing to show is said in grey, so it steps back.
        local money = c.money or 0
        card.gold:SetText(money > 0 and Compat.Money(money) or "no gold")
        card.gold:SetTextColor(Style.Color(money > 0 and "text" or "muted"))
        -- Rested: a bar, and how much of a level it is at the line's right;
        -- the bar where the professions' bars are, ending sooner where the
        -- words need the room. At 60, where there's no level left to rest
        -- for, the reputation in its place.
        local rested = J.RestedNow(c)
        local at60 = (c.level or 0) >= 60
        card.restLabel:SetShown(not at60)
        card.rest:SetShown(not at60)
        C.PaintRep(card, c, at60)
        card.track:SetShown(rested ~= nil)
        card.rest:ClearAllPoints()
        if rested then
            card.rest:SetPoint("TOPRIGHT", -16, -106)
            card.rest:SetText(rested >= 1.5 and ("|cff" .. Style.Quality(3) .. "fully rested|r") or ("%d%% of a level"):format(math.floor(rested * 100)))
            local room = math.min(C.W - 86, C.W - 16 - 10 - math.ceil(Style.Wide(card.rest, 70))) - 136
            card.track:SetWidth(room)
            card.bar:SetWidth(math.max(1, room * math.min(1, rested / 1.5)))
        else
            card.rest:SetPoint("TOPLEFT", 80, -106)
            card.rest:SetText(at60 and "" or "not known yet")
        end
        local profs = c.professions or {}
        if ns.Professions and ns.Professions.CardOrder then profs = ns.Professions.CardOrder(profs) end
        card.none:SetShown(#profs == 0)
        C.PlaceProfs(card, #profs > 3 and C.TIGHT or C.PROF_LINE)
        for k, p in ipairs(card.profs) do
            local known = profs[k]
            for _, region in ipairs({ p.name, p.skill, p.track }) do region:SetShown(known ~= nil) end
            if known then
                local skill, cap = known.skill or 0, known.cap or 0
                p.name:SetWidth(112)
                p.name:SetText(known.name or "")
                p.skill:SetText(cap > 0 and ("%d |cff9a9688/ %d|r"):format(skill, cap) or tostring(skill))
                p.track:SetShown(cap > 0)
                if cap > 0 then p.bar:SetWidth(math.max(1, (C.W - 136 - 16 - 70) * math.min(1, skill / cap))) end
            end
        end
        -- Past the fourth: "+1 more" after the fourth's name, the name cut short of it if need be.
        card.extra = {}
        for k = C.PROFS + 1, #profs do card.extra[#card.extra + 1] = profs[k] end
        local more = #card.extra > 0
        card.more:SetShown(more)
        card.moreTip:SetShown(more)
        if more then
            local last = card.profs[C.PROFS].name
            card.more:SetText(("+%d more"):format(#card.extra))
            local nameW = math.min(112 - 6 - math.ceil(Style.Wide(card.more, 42)), math.ceil(Style.Wide(last, 60)))
            last:SetWidth(nameW)
            card.more:ClearAllPoints()
            card.more:SetPoint("LEFT", last, "LEFT", nameW + 6, 0)
        end
        C.PaintX(card)
    end

    local function PaintCharacters()
        -- This character saved afresh, then all of them: as Pretend gives them.
        local known
        if ns.Pretend then
            known = ns.Pretend.Characters()
        else
            J.SaveCharacter()
            known = J.Characters()
        end
        local me = Compat.MyName()
        local road, sixty, total = {}, {}, 0
        for _, c in pairs(known) do
            if c.name == me or c.level ~= 1 then
                local group = (c.level or 0) >= 60 and sixty or road
                group[#group + 1] = c
                total = total + (c.money or 0)
            end
        end
        local function Higher(a, b)
            if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
            return (a.name or "") < (b.name or "")
        end
        table.sort(road, Higher)
        table.sort(sixty, Higher)
        local count = #road + #sixty
        charCount:SetText(("%d character%s"):format(count, count == 1 and "" or "s"))
        charGold:SetShown(count > 1)
        charCount:ClearAllPoints()
        if count > 1 then
            charGold:SetText("· " .. Compat.Money(total) .. " between them")
            charCount:SetPoint("RIGHT", charGold, "LEFT", -5, 0)
        else
            charCount:SetPoint("RIGHT")
        end
        -- Each group under its heading, a row at a time while the rows fit
        -- above the foot; a group with no room for a row has no heading. Those
        -- on the road leave room for a row at 60, so neither group is left out.
        local y, used = 0, 0
        for _, group in ipairs({ { road, C.road, #sixty > 0 and (C.GAP + C.HEAD + C.H) or 0 }, { sixty, C.sixty, 0 } }) do
            local list, head, room = group[1], group[2], C.ROOM - group[3]
            local fits = #list > 0 and used < #C.cards and y + C.HEAD + C.H + C.FOOT <= room
            head:SetShown(fits)
            if fits then
                head:ClearAllPoints()
                head:SetPoint("TOPLEFT", 0, -y)
                y = y + C.HEAD
                local first = 1
                while first <= #list and used < #C.cards and y + C.H + C.FOOT <= room do
                    for k = first, math.min(#list, first + C.ACROSS - 1) do
                        if used < #C.cards then
                            used = used + 1
                            local card = C.cards[used]
                            card:ClearAllPoints()
                            card:SetPoint("TOPLEFT", (k - first) * (C.W + C.GAP), -y)
                            C.PaintCard(card, list[k], me)
                        end
                    end
                    y = y + C.H + C.GAP
                    first = first + C.ACROSS
                end
            end
        end
        for k = used + 1, #C.cards do C.cards[k]:Hide() end
        charFoot:ClearAllPoints()
        charFoot:SetPoint("TOPLEFT", 0, -((used > 0 and (y - C.GAP) or 0) + 14))
        charFoot:SetText((count > used and ("And %d more. "):format(count - used) or "")
            .. "Alts show up once you log in on them.")
    end

    Paint = function()
        tabs:Pick(current)
        for key, v in pairs(views) do v:SetShown(key == current) end
        if not J.running then return end
        if current == "summary" then PaintSummary()
        elseif current == "story" then PaintStory()
        elseif current == "levels" then PaintLevels()
        elseif current == "bosses" then
            PaintBosses = PaintBosses or ns.JournalByBoss(bossView, width, height, Paint)
            PaintBosses()
        else PaintCharacters() end
    end
    page.Refresh = function() xpcall(Paint, ns.Report) end

    local off = Style.Text(page, 13, "muted")
    off:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -52)
    off:SetText("The Journal is switched off in Settings.")
    page:HookScript("OnShow", Guard(function() off:SetShown(not J.running) end))
    off:SetShown(not J.running)
end, nil, true)
