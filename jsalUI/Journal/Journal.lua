-- The Journal: each character's story from the day jsal.ui first saw it.
-- It counts as you play (foes, quests, deaths, gold earned and where from,
-- distance, spells cast, time in each zone, duels, jumps) and notes the
-- moments worth keeping: levels, rare first kills, dungeon bosses, blue and
-- purple loot, deaths, profession ranks, guild changes. It also keeps a
-- line on every character of the account for the Characters tab. Forever
-- keeps the combat log from addons, so nothing here reads it. Nothing is
-- shared.
local _, ns = ...
local Compat = ns.Compat

local Journal = ns.NewModule("journal", {
    title = "Journal",
    note = "Your character's story and stats from today on, and all your characters at a glance. /jsal journal",
    options = {
        { key = "photo", title = "A screenshot at each level-up", default = true,
          note = "Saved in the game's Screenshots folder, and noted in the story." },
        { key = "recap", title = "A session recap as you log out", default = true,
          note = "Time, levels, kills, quests and gold since you logged in, and a reminder when you're not resting. /jsal recap shows it any time." },
    },
})
ns.Journal = Journal

local MAX_EVENTS = 400
-- A level keeps its time in each zone, for the Summary's road: at most this many zones a level, the
-- one with least time giving way to a new one. The map of each zone played in, by its name, at most
-- this many.
local LEVEL_ZONES, MAPS_KEPT = 8, 120
-- Repeating attacks aren't "casts" worth counting.
local NOT_CASTS = { [75] = true, [6603] = true, [5019] = true }

-- A move of your own is one your spellbook holds. The game also "casts"
-- spells every character knows that no spellbook shows (one at login,
-- opening a chest or a door), and items' own spells, which you don't know.
local function OwnMove(spell)
    local book = C_SpellBook
    if book and book.IsSpellInSpellBook then return book.IsSpellInSpellBook(spell) == true end
    return not IsPlayerSpell or IsPlayerSpell(spell)
end

---------------------------------------------------------------------------
-- Saved: this character's journal, and a line per character for the
-- account.
---------------------------------------------------------------------------
local function Book()
    local j = ns.char.journal
    if type(j) ~= "table" then
        j = { since = Compat.ServerTime(), startLevel = UnitLevel("player"), events = {} }
        ns.char.journal = j
    end
    j.stats = type(j.stats) == "table" and j.stats or {}
    j.spells = type(j.spells) == "table" and j.spells or {}
    -- Each counted move's spell ID, by the name it's counted under, for its picture.
    j.spellIDs = type(j.spellIDs) == "table" and j.spellIDs or {}
    j.zones = type(j.zones) == "table" and j.zones or {}
    j.killers = type(j.killers) == "table" and j.killers or {}
    j.money = type(j.money) == "table" and j.money or {}
    j.seen = type(j.seen) == "table" and j.seen or {}
    j.events = type(j.events) == "table" and j.events or {}
    return j
end
Journal.Book = Book

-- Each level's own row for the By level tab: time, XP, gold gained and
-- spent, kills, quests, deaths. The level the journal began in is marked
-- as started partway.
local PER_LEVEL = { seconds = true, earned = true, spent = true, foes = true, quests = true, deaths = true }
local function Level(level)
    local j = Book()
    j.levels = type(j.levels) == "table" and j.levels or {}
    level = level or UnitLevel("player")
    local row = j.levels[level]
    if type(row) ~= "table" then
        row = { partial = next(j.levels) == nil or nil }
        j.levels[level] = row
    end
    return row
end
Journal.Level = Level

local function Add(stat, amount)
    local s = Book().stats
    s[stat] = (s[stat] or 0) + (amount or 1)
    if PER_LEVEL[stat] then
        local row = Level()
        row[stat] = (row[stat] or 0) + (amount or 1)
    end
end
Journal.Add = Add

-- XP gained, across a level-up too: what was left of the old level plus
-- what's into the new one.
local xpWas, xpMaxWas, xpLevelWas
local function XPChanged()
    local xp, max, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
    if xpWas then
        local gained = level == xpLevelWas and (xp - xpWas) or ((xpMaxWas - xpWas) + xp)
        if gained > 0 then
            local s = Book().stats
            s.xp = (s.xp or 0) + gained
            -- XP past the old level belongs to the level it was earned in.
            if level ~= xpLevelWas then
                local old = Level(xpLevelWas)
                old.xp = (old.xp or 0) + (xpMaxWas - xpWas)
                local new = Level(level)
                new.xp = (new.xp or 0) + xp
            else
                local row = Level(level)
                row.xp = (row.xp or 0) + gained
            end
        end
    end
    xpWas, xpMaxWas, xpLevelWas = xp, max, level
end
Journal.XPChanged = XPChanged

local function Zone()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    return zone ~= "" and zone or nil
end

-- A moment for the story: kind is level, kill, boss, loot, death, prof,
-- guild, duel, start, pet (your companion's milestones) or night (a night in a
-- dungeon or raid, Journal\Nights.lua). It keeps the level you were on, so the
-- Summary's road can stand it under that level.
function Journal.Note(kind, text, extra)
    local events = Book().events
    local e = { t = Compat.ServerTime(), k = kind, s = text, z = Zone(), lv = UnitLevel and UnitLevel("player") or nil }
    for k, v in pairs(extra or {}) do e[k] = v end
    events[#events + 1] = e
    while #events > MAX_EVENTS do table.remove(events, 1) end
    if ns.Window then ns.Window.Refresh() end
    return e
end

-- A counted move's picture: by the spell ID kept as it was counted, which
-- the game answers whether or not the character knows the spell now; a move
-- counted before IDs were kept is asked by its name, which the game answers
-- only for a spell the character knows.
function Journal.SpellIcon(name)
    local id = Book().spellIDs[name]
    local icon = id and select(2, Compat.SpellInfo(id))
    if not icon and name then icon = select(2, Compat.SpellInfo(name)) end
    return icon
end

-- Once per key, ever, for this character.
local function First(key)
    local seen = Book().seen
    if seen[key] then return false end
    seen[key] = true
    return true
end
Journal.First = First

---------------------------------------------------------------------------
-- The account's characters.
---------------------------------------------------------------------------
local function Characters()
    ns.db.characters = type(ns.db.characters) == "table" and ns.db.characters or {}
    return ns.db.characters
end
Journal.Characters = Characters

-- Forget a character (its card, its raids and cooldowns, its recipes) by the account's one way
-- (ns.ForgetCharacter, Core.lua). Never the one you're on: its next save would bring it back.
-- While pretending, it goes from the pretended copies only, and nothing saved changes. Gives
-- whether it went.
function Journal.Forget(name)
    if type(name) ~= "string" or name == "" or name == Compat.MyName() then return false end
    if ns.Pretend and ns.Pretend.on then
        local made = ns.Pretend.Characters()
        if made[name] == nil then return false end
        made[name] = nil
        return true
    end
    ns.ForgetCharacter(ns.db, name)
    return true
end

-- The reputation this character shows as its XP bar, for its card at 60:
-- the faction's ID, its name as the game gave it, the standing as a number
-- (1 Hated to 8 Exalted, so the card takes its word from the game, in the
-- player's language), how far through that standing, and the character's
-- sex, for the word's form. False: looked, and none is shown. Nil: the
-- game had no answer, so what was saved stays. Read again only after
-- UPDATE_FACTION says something changed. Saved at every level: the card
-- shows it only at 60, but a character pretending to be 60, or reaching it,
-- has it already.
local repDirty, repNow, repSoon = true, nil, false
local function WatchedRep()
    local get = C_Reputation and C_Reputation.GetWatchedFactionData
    if not get then return nil end
    local ok, d = pcall(get)
    if not ok then return nil end
    if type(d) ~= "table" or not d.factionID or d.factionID == 0 then return false end
    local low, at = d.currentReactionThreshold or 0, d.currentStanding or 0
    local sex = UnitSex and UnitSex("player")
    return { id = d.factionID, name = d.name, reaction = d.reaction, have = at - low,
             need = (d.nextReactionThreshold or low) - low, sex = sex }
end

-- The watched reputation as the game has it now: read again only when
-- UPDATE_FACTION has said something changed, else what was read last. Nil:
-- the game hasn't answered yet. The saved line and the pretended one both
-- take it from here, so neither can fall behind the other.
function Journal.MyRep()
    if repDirty then
        local rep = WatchedRep()
        if rep ~= nil then repNow, repDirty = rep, false end
    end
    return repNow
end

-- Two readings of the watched reputation that would draw the same card.
local function SameRep(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    return a.id == b.id and a.name == b.name and a.reaction == b.reaction and a.have == b.have and a.need == b.need
end

-- A second after a burst of reputation changes, with the Journal open: the
-- watched one read again, and the page drawn again only if it differs, so
-- one picked in the game's Reputation window shows on your card at once.
local function RepSettled()
    repSoon = false
    local was = repNow
    if not SameRep(was, Journal.MyRep()) and ns.Window and ns.Window.IsOpen("journal") then ns.Window.Refresh() end
end

-- `leaving`: you're logging out, or reloading. The game then answers with
-- nothing (no gold, an XP bar of 0, no rested XP, no professions), and
-- saving that wiped the character's line: every character but the one you
-- were on read "none", "none yet" and "not known yet". So as you leave,
-- what was last known is kept, and only when you were last on it is noted;
-- the line is saved once a minute as you play, so it's never far behind.
function Journal.SaveCharacter(leaving)
    local name = Compat.MyName()
    if not name then return end
    if leaving then
        local known = Characters()[name]
        if known then known.updated = Compat.ServerTime() end
        return
    end
    local className, classFile = UnitClass("player")
    local profs = {}
    if ns.Professions then
        for _, p in ipairs(ns.Professions.Cards and ns.Professions.Cards(true) or ns.Professions.Mine(true)) do
            profs[#profs + 1] = { name = p.name, skill = p.skill, cap = p.cap }
        end
    end
    local c = Characters()[name] or {}
    c.name, c.class, c.classFile = name, className, classFile
    c.level = UnitLevel("player")
    c.zone = Zone() or c.zone
    c.money = GetMoney and GetMoney() or c.money
    c.xpMax = UnitXPMax and UnitXPMax("player") or c.xpMax
    c.rested = GetXPExhaustion and (GetXPExhaustion() or 0) or c.rested
    c.resting = IsResting and IsResting() or false
    c.professions = profs
    local rep = Journal.MyRep()
    if rep ~= nil then c.rep = rep end
    c.guild = Compat.GuildName()
    c.updated = Compat.ServerTime()
    Characters()[name] = c
end

-- Rested XP now, as a share of the level bar: what was saved at logout,
-- plus what resting has added since (5% of a level every 8 hours in an inn
-- or city, a quarter of that elsewhere), up to a level and a half.
function Journal.RestedNow(c, now)
    if not c or not c.xpMax or c.xpMax <= 0 or (c.level or 0) >= 60 then return nil end
    local hours = math.max(0, ((now or Compat.ServerTime()) - (c.updated or 0)) / 3600)
    local gained = hours / 8 * 0.05 * c.xpMax * (c.resting and 1 or 0.25)
    return math.min(1.5, ((c.rested or 0) + gained) / c.xpMax)
end

---------------------------------------------------------------------------
-- Counting.
---------------------------------------------------------------------------
local playerGUID
local units = {}        -- creature GUID = its kind, from units seen
local unitCount = 0
local moneyWas
local window            -- which money window is open: vendor, mail...
local questAt = -10

local function NoteUnit(unit)
    if not UnitExists(unit) or UnitIsPlayer(unit) then return end
    local guid = Compat.GUID(unit)
    if not guid or units[guid] then return end
    -- Only rares and world bosses make the story; dungeon bosses come from
    -- the encounter's end instead.
    local kind = UnitClassification and UnitClassification(unit) or "normal"
    if kind ~= "rare" and kind ~= "rareelite" and kind ~= "worldboss" then return end
    if unitCount > 300 then units, unitCount = {}, 0 end
    units[guid] = { kind = kind, name = Compat.Name(unit), level = UnitLevel(unit) }
    unitCount = unitCount + 1
end

local KINDS = { rare = "rare", rareelite = "rare elite", elite = "elite", worldboss = "boss" }

-- Forever keeps the combat log from addons, so kills are counted from the
-- game's own "Total kills" statistic as it rises, and a rare's first kill
-- is noted when a rare you can see dies, unless someone else had tagged it.
local function RareDied(unit)
    if not (UnitExists(unit) and UnitIsDead(unit)) then return end
    local guid = Compat.GUID(unit)
    local seen = guid and units[guid]
    if not seen or seen.dead then return end
    seen.dead = true
    if UnitIsTapDenied and UnitIsTapDenied(unit) then return end
    local npc = select(6, strsplit("-", guid))
    if npc and First("kill:" .. npc) then
        Journal.Note("kill", ("First kill: %s (%s)"):format(seen.name or "?", KINDS[seen.kind] or seen.kind))
    end
end

local killsWas
local function CountKills()
    local total = Journal.GameStat and Journal.GameStat(1197)
    if not total then return end
    if killsWas and total > killsWas then Add("foes", total - killsWas) end
    killsWas = total
end
Journal.CountKills = CountKills

-- The time on this level in each zone: where the level was mostly spent, for
-- the Summary's road. A new zone past the limit takes the place of the one
-- with least time.
local function LevelZone(zone, seconds)
    local row = Level()
    local zones = type(row.zones) == "table" and row.zones or {}
    row.zones = zones
    if not zones[zone] then
        local n, least = 0, nil
        for z, s in pairs(zones) do
            n = n + 1
            if not least or s < zones[least] or (s == zones[least] and z < least) then least = z end
        end
        if n >= LEVEL_ZONES then zones[least] = nil end
    end
    zones[zone] = (zones[zone] or 0) + seconds
end

-- The map you're on, as the zone's own: a cave's or a building's small map
-- gives way to the zone it's in (a dungeon keeps its own).
function Journal.ZoneMap()
    local Map = C_Map
    if not (Map and Map.GetBestMapForUnit and Map.GetMapInfo) then return nil end
    local id = Compat.Plain(Map.GetBestMapForUnit("player"))
    for _ = 1, 4 do
        local info = id and Map.GetMapInfo(id)
        if type(info) ~= "table" then return nil end
        local kind, parent = Compat.Plain(info.mapType), Compat.Plain(info.parentMapID)
        if not (kind and kind > 4 and parent and parent > 0) then return id, Compat.Plain(info.name) end
        id = parent
    end
    return nil
end

-- Inside a dungeon or raid, which has no map of its own in Forever, the
-- instance's map ID instead (GetInstanceInfo's), by the same name, so the road
-- can find the place's picture. Kept again each time you come in.
local function KeepInstance(j, zone)
    if not (IsInInstance and GetInstanceInfo) or (type(j.maps) == "table" and j.maps[zone]) then return end
    local inside, kind = IsInInstance()
    inside, kind = Compat.Plain(inside), Compat.Plain(kind)
    if not (inside and (kind == "party" or kind == "raid")) then return end
    local id = tonumber(Compat.Plain((select(8, GetInstanceInfo()))))
    j.instances = type(j.instances) == "table" and j.instances or {}
    local n = 0
    for _ in pairs(j.instances) do n = n + 1 end
    if id and (j.instances[zone] or n < MAPS_KEPT) then j.instances[zone] = id end
end

-- The map of a zone played in, by the zone's name as the game gave it, so the
-- road can find its picture, and tell a city, by the map's ID in any
-- language. Kept only when the map's own name is the zone's.
local function KeepMap(zone)
    local j = Book()
    KeepInstance(j, zone)
    j.maps = type(j.maps) == "table" and j.maps or {}
    if j.maps[zone] then return end
    local n = 0
    for _ in pairs(j.maps) do n = n + 1 end
    if n >= MAPS_KEPT then return end
    local id, name = Journal.ZoneMap()
    if id and name == zone then j.maps[zone] = id end
end

-- Distance and time: once a second, how far you've moved in the world and
-- where you are. The game hides your position inside instances, so those
-- yards aren't counted; a jump of more than 60 yards is a teleport.
local lastX, lastY, lastMap, lastZone, tick = nil, nil, nil, nil, 0
local function Tick(_, elapsed)
    tick = tick + elapsed
    if tick < 1 then return end
    local seconds = tick
    tick = 0
    -- The Characters line, once a minute: your gold and rested XP as they
    -- are, since nothing can be read as you log out.
    Journal.sinceSave = (Journal.sinceSave or 0) + seconds
    if Journal.sinceSave >= 60 then
        Journal.sinceSave = 0
        Journal.SaveCharacter()
    end
    local j = Book()
    Add("seconds", seconds)
    -- A night in a dungeon: its time.
    if Journal.Nights then Journal.Nights.Tick(seconds) end
    CountKills()
    RareDied("target")
    local zone = Zone()
    if zone then
        j.zones[zone] = (j.zones[zone] or 0) + seconds
        LevelZone(zone, seconds)
        if zone ~= lastZone then
            lastZone = zone
            KeepMap(zone)
        end
    end
    local y, x, map
    if UnitPosition then
        local _
        y, x, _, map = UnitPosition("player")
    end
    if x and y then
        if lastX and map == lastMap then
            local d = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2)
            if d < 60 then Add("yards", d) end
        end
        lastX, lastY, lastMap = x, y, map
    else
        lastX, lastY = nil, nil
    end
end

-- Money earned, and where from, by what was open when it came in.
local function MoneyChanged()
    local now = GetMoney()
    local gained = now - (moneyWas or now)
    moneyWas = now
    if gained < 0 then
        Add("spent", -gained)
        return
    end
    if gained == 0 then return end
    Add("earned", gained)
    local source = window or ((GetTime() - questAt < 2) and "quests") or "loot"
    local m = Book().money
    m[source] = (m[source] or 0) + gained
    if source == "loot" and Journal.Nights then Journal.Nights.Gold(gained) end
end

-- Loot of blue quality or better: the first of each item makes the story.
local function Looted(text)
    if not Compat.MyLoot(text) then return end
    local item = tonumber(text:match("|Hitem:(%d+)"))
    local name = text:match("|h%[(.-)%]|h")
    if not item then return end
    Journal.Won(item, name)
end

-- An item that's yours now, from the chat line or (when that comes hidden in a dungeon) the boss's loot:
-- blue and better, the first of each, makes the story; it and a piece of your set go on the night's list.
function Journal.Won(item, name)
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(item)
    local Nights = Journal.Nights
    local set = Nights and Nights.InSet(item) or nil
    if Nights and ((quality and quality >= 3) or set) then Nights.Won(item) end
    if quality and quality >= 3 and First("item:" .. item) then
        local label = quality >= 5 and "First legendary" or quality == 4 and "First epic" or "New blue"
        name = name or (C_Item and C_Item.GetItemNameByID and Compat.Plain(C_Item.GetItemNameByID(item)))
        Journal.Note("loot", ("%s: %s"):format(label, name or "an item"), { item = item, q = quality, set = set or nil })
    end
end

-- Duels, from the game's own line in chat.
local DUELS = {}
local function DuelPatterns()
    for _, key in ipairs({ "DUEL_WINNER_KNOCKOUT", "DUEL_WINNER_RETREAT" }) do
        local s = _G[key]
        if type(s) == "string" then
            local winnerFirst = (s:find("%1$s", 1, true) or 0) < (s:find("%2$s", 1, true) or 0)
            local p = s:gsub("%%1%$s", "\001"):gsub("%%2%$s", "\002")
            p = p:gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0")
            p = p:gsub("[\001\002]", "(.+)")
            local pattern = "^" .. p .. "$"
            DUELS[#DUELS + 1] = { pattern = pattern, winnerFirst = winnerFirst, retreat = key == "DUEL_WINNER_RETREAT" }
        end
    end
end

local function IsMe(name)
    return name == Compat.MyName() or name == UnitName("player")
end

local function SystemLine(text)
    for _, d in ipairs(DUELS) do
        local a, b = text:match(d.pattern)
        if a then
            local winner, loser = a, b
            if not d.winnerFirst then winner, loser = b, a end
            if IsMe(winner) then
                Add("duelsWon")
                Journal.Note("duel", ("Won a duel against %s"):format(loser))
            elseif IsMe(loser) then
                Add("duelsLost")
                Journal.Note("duel", ("Lost a duel to %s"):format(winner))
            end
            return
        end
    end
end

-- Profession ranks: a new cap is a new rank.
local function CheckRanks()
    if not ns.Professions then return end
    local j = Book()
    j.caps = type(j.caps) == "table" and j.caps or {}
    for _, p in ipairs(ns.Professions.Mine(true)) do
        local was = j.caps[p.name]
        if was and p.cap > was then
            Journal.Note("prof", ("%s %s"):format(ns.Professions.Rank(p.cap).name, p.name))
        end
        j.caps[p.name] = p.cap
    end
end

-- The last enemy that hit you. Forever keeps the combat log from addons, so
-- as you take a blow (the game's UNIT_COMBAT on you) the enemy hitting you is
-- looked for among those you can see whose target is you: your target, your
-- focus, the one under the mouse, the nameplates. At most twice a second, and
-- kept as one name and when, never a list.
local hitBy, hitAt, lookedAt
local FOES = { "target", "focus", "mouseover" }
local function Foe(unit)
    if not (Compat.Plain(UnitExists(unit)) and Compat.Plain(UnitCanAttack("player", unit))) then return nil end
    if Compat.Plain(UnitIsDead(unit)) or not Compat.Plain(UnitIsUnit(unit .. "target", "player")) then return nil end
    return Compat.Name(unit)
end
local function Hit()
    local now = GetTime()
    if lookedAt and now - lookedAt < 0.5 then return end
    lookedAt = now
    local name
    for _, unit in ipairs(FOES) do name = name or Foe(unit) end
    for i = 1, 40 do
        if name then break end
        name = Foe("nameplate" .. i)
    end
    if name then hitBy, hitAt = name, now end
end

-- A death. What dealt the blow isn't known, since that came from the combat
-- log; what you were fighting is: your target as you died, when it's
-- something alive that you can attack, else the last enemy that hit you in
-- the ten seconds before. That's counted by name, for the Summary's nemesis.
local diedAt
local function Dead()
    -- The game can say it twice for one death, in the same moment.
    local now = GetTime()
    if diedAt and now - diedAt < 5 then return end
    diedAt = now
    Add("deaths")
    local Nights = Journal.Nights
    local boss = Nights and Nights.Fighting()
    if Nights then Nights.Died() end
    local name
    if UnitExists and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target")
        and not (UnitIsDead and UnitIsDead("target")) then
        name = Compat.Name("target")
    end
    if not name and hitBy and now - hitAt <= 10 then name = hitBy end
    hitBy = nil
    if name then
        local killers = Book().killers
        killers[name] = (killers[name] or 0) + 1
    end
    Journal.Note("death", "Died", { vs = boss })
end

-- Guild changes. The guild's name loads a little after login, so while
-- you're in a guild whose name isn't in yet nothing changes; the first
-- guild the Journal learns is noted quietly, not as a join.
function Journal.GuildChanged()
    local j = Book()
    local guild = Compat.GuildName()
    if IsInGuild() and not guild then return end
    if not j.guildKnown then
        j.guild, j.guildKnown = guild, true
        return
    end
    if guild == j.guild then return end
    if guild then
        Journal.Note("guild", ("Joined the guild %s"):format(guild))
    else
        Journal.Note("guild", ("Left %s"):format(j.guild))
    end
    j.guild = guild
end

local function LevelUp(level)
    local photo = ns.OptionOn("journal", "photo")
    -- The new level, which the game gives here before UnitLevel has it.
    Journal.Note("level", ("Reached level %d"):format(level), { photo = photo or nil, lv = tonumber(level) })
    if photo and Screenshot then
        -- A moment later, so the level-up glow is in the picture.
        Compat.After(1.5, function() pcall(Screenshot) end)
    end
end

---------------------------------------------------------------------------
-- A journal kept before the road: each moment's level, worked out from the
-- level-ups around it, and each level's zone as it was left (its level-up's
-- place), so the road can still be cut by zone once those moments are
-- trimmed. A moment before every level-up kept has the level the journal
-- began at, when its first moment is still there to say so; otherwise it's
-- left without one. The level you're on has no level-up to say where it was
-- spent, so it takes the place of its newest moment that isn't a level-up
-- (`seen`). Run at every login: it only fills what's missing, so twice is the
-- same as once.
---------------------------------------------------------------------------
function Journal.Convert(j)
    if type(j) ~= "table" or type(j.events) ~= "table" then return end
    local levels = type(j.levels) == "table" and j.levels or {}
    local lv
    local top, newest = 0, {}
    for _, e in ipairs(j.events) do
        if type(e) == "table" then
            if e.k == "start" then lv = tonumber((tostring(e.s or "")):match("level (%d+)")) or tonumber(j.startLevel) end
            local reached = e.k == "level" and tonumber((tostring(e.s or "")):match("^Reached level (%d+)$"))
            if reached then
                lv = reached
                local row = levels[reached - 1]
                if type(row) == "table" and row.zones == nil and row.left == nil and e.z then row.left = e.z end
            end
            if e.lv == nil then e.lv = lv elseif type(e.lv) == "number" then lv = e.lv end
            if e.k ~= "level" and type(e.lv) == "number" and type(e.z) == "string" and e.z ~= "" then newest[e.lv] = e.z end
        end
    end
    for n in pairs(levels) do if type(n) == "number" and n > top then top = n end end
    local row = levels[top]
    if type(row) == "table" and row.zones == nil and row.left == nil and row.seen == nil and newest[top] then row.seen = newest[top] end
end

---------------------------------------------------------------------------
-- What the page shows.
---------------------------------------------------------------------------
local function Top(map, count)
    local list = {}
    for key, n in pairs(map or {}) do list[#list + 1] = { key = key, n = n } end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return tostring(a.key) < tostring(b.key) end)
    for i = count + 1, #list do list[i] = nil end
    return list
end
Journal.Top = Top

function Journal.Stat(name)
    return Book().stats[name] or 0
end

-- The story, newest first, of one kind group or all: rows of events.
local GROUPS = { nights = { night = true }, levels = { level = true }, kills = { kill = true, boss = true }, loot = { loot = true },
                 deaths = { death = true }, pals = { pet = true },
                 more = { prof = true, guild = true, duel = true, start = true } }
function Journal.Story(group)
    local out, events, only = {}, Book().events, GROUPS[group]
    local nights = false
    for i = #events, 1, -1 do
        local e = events[i]
        if not only or only[e.k] then
            out[#out + 1] = e
            if e.k == "night" then nights = true end
        end
    end
    -- A night stands where it ended, over the moments it holds; the rest keep their order.
    if nights then
        local at = {}
        for i, e in ipairs(out) do at[e] = i end
        table.sort(out, function(a, b)
            local ta, tb = a.till or a.t or 0, b.till or b.t or 0
            if ta ~= tb then return ta > tb end
            -- In the same second, the night first: what happened in it goes under it.
            if (a.k == "night") ~= (b.k == "night") then return a.k == "night" end
            return at[a] < at[b]
        end)
    end
    return out
end

function Journal:OnEnable()
    playerGUID = Compat.GUID("player")
    -- A one-off reading of the Statistics window, no longer needed.
    ns.db.statsRead = nil
    Journal.Convert(Book())
    -- Old boss notes given their IDs: a fault there is reported, and the Journal carries on.
    xpcall(function() Journal.Nights.PlaceOld(Book()) end, ns.Report)
    -- A "Joined" noted in the first minutes of a journal came from the
    -- guild's name loading late, not from joining: it's taken out once.
    local j = Book()
    if not j.guildKnown then
        for i = #j.events, 1, -1 do
            local e = j.events[i]
            if e.k == "guild" and (e.t or 0) - (j.since or 0) < 600 and (e.s or ""):find("^Joined ") then
                table.remove(j.events, i)
                -- The newest such line names the guild you're in.
                if not j.guildKnown then j.guild, j.guildKnown = e.s:sub(8), true end
            end
        end
    end
    -- Hidden effects counted before only known spells were: their names are
    -- in capitals with no spaces, like LOGINEFFECT.
    for name in pairs(Book().spells) do
        if name:match("^[%u_%d]+$") then Book().spells[name] = nil end
    end
    j = Book()
    if #j.events == 0 then
        Journal.Note("start", ("This Journal begins at level %d"):format(UnitLevel("player")))
    end
    DuelPatterns()
    moneyWas = GetMoney and GetMoney() or 0
    -- This session starts now: what's counted from here is its recap.
    local stats = {}
    for k, v in pairs(Book().stats) do stats[k] = v end
    Journal.session = { started = Compat.ServerTime(), clock = GetTime(), stats = stats,
                        level = UnitLevel("player"), xp = UnitXP("player"), xpMax = UnitXPMax("player") }
    -- Where the XP bar stands now, so the first gain can be measured.
    xpWas = nil
    XPChanged()
    -- A journal begun before rows were kept by level: while it has only
    -- seen the level it began at, everything it counted belongs there.
    local row, only = Level(), true
    for lv in pairs(Book().levels) do if lv ~= Book().startLevel then only = false end end
    if only and Book().startLevel == UnitLevel("player") then
        for stat in pairs(PER_LEVEL) do row[stat] = math.max(row[stat] or 0, Book().stats[stat] or 0) end
    end
    local f = CreateFrame("Frame")
    self.frame = f
    for _, event in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_DEAD", "QUEST_TURNED_IN",
                             "PLAYER_MONEY", "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM", "ENCOUNTER_END",
                             "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
                             "NAME_PLATE_UNIT_ADDED", "SKILL_LINES_CHANGED", "PLAYER_GUILD_UPDATE",
                             "MERCHANT_SHOW", "MERCHANT_CLOSED", "MAIL_SHOW", "MAIL_CLOSED",
                             "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "TRADE_SHOW", "TRADE_CLOSED",
                             "PLAYER_LOGOUT", "ZONE_CHANGED_NEW_AREA", "PLAYER_UPDATE_RESTING", "PLAYER_XP_UPDATE",
                             "ENCOUNTER_START", "PLAYER_ENTERING_WORLD", "ENCOUNTER_LOOT_RECEIVED", "UPDATE_FACTION" }) do
        pcall(f.RegisterEvent, f, event)
    end
    -- Blows you take, for the last enemy that hit you (only yours, so it's quiet).
    if f.RegisterUnitEvent then pcall(f.RegisterUnitEvent, f, "UNIT_COMBAT", "player") end
    local windows = { MERCHANT_SHOW = "vendor", MAIL_SHOW = "mail", AUCTION_HOUSE_SHOW = "auction", TRADE_SHOW = "trade" }
    local closes = { MERCHANT_CLOSED = true, MAIL_CLOSED = true, AUCTION_HOUSE_CLOSED = true, TRADE_CLOSED = true }
    f:SetScript("OnEvent", ns.Safe(self, function(_, event, a, b, c, _, e)
        -- In a dungeon a chat line, a boss's name or a spell can be hidden.
        a, b, c, e = Compat.Plains(a, b, c, e)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if a == "player" and c and not NOT_CASTS[c] and OwnMove(c) then
                local name = Compat.SpellInfo(c)
                if name then
                    local spells = Book().spells
                    spells[name] = (spells[name] or 0) + 1
                    Book().spellIDs[name] = c
                end
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            NoteUnit("target")
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            NoteUnit("mouseover")
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            NoteUnit(a)
        elseif event == "PLAYER_XP_UPDATE" then
            if a == "player" or a == nil then XPChanged() end
        elseif event == "PLAYER_LEVEL_UP" then
            LevelUp(a)
            Journal.SaveCharacter()
        elseif event == "PLAYER_DEAD" then
            Dead()
        elseif event == "UNIT_COMBAT" then
            -- unit, what happened (WOUND: a blow that hurt), ...
            if a == "player" and b == "WOUND" then Hit() end
        elseif event == "QUEST_TURNED_IN" then
            Add("quests")
            questAt = GetTime()
        elseif event == "PLAYER_MONEY" then
            MoneyChanged()
        elseif event == "CHAT_MSG_LOOT" then
            if type(a) == "string" then Looted(a) end
        elseif event == "CHAT_MSG_SYSTEM" then
            if type(a) == "string" then SystemLine(a) end
        elseif event == "ENCOUNTER_START" then
            -- encounterID, encounterName: a boss fight begins (Journal\Nights.lua).
            Journal.Nights.Start(a, b)
        elseif event == "ENCOUNTER_END" then
            -- encounterID, encounterName, difficultyID, groupSize, success.
            Journal.Nights.End(a, b, e)
        elseif event == "ENCOUNTER_LOOT_RECEIVED" then
            -- encounterID, itemID, itemLink, quantity, playerName: a boss's loot, yours when it's your name.
            if b and e and IsMe(e) then Journal.Won(tonumber(b)) end
        elseif event == "PLAYER_ENTERING_WORLD" then
            Journal.Nights.Where()
        elseif event == "SKILL_LINES_CHANGED" then
            CheckRanks()
        elseif event == "UPDATE_FACTION" then
            -- It comes in bursts (every reputation gained, a dozen at login): the watched one is read
            -- again at the next save, once a minute or when the Characters tab opens. With the Journal
            -- open, once more a second after the burst begins, so the page can show it at once; with it
            -- closed, no timer at all.
            repDirty = true
            if not repSoon and ns.Window and ns.Window.IsOpen and ns.Window.IsOpen("journal") then
                repSoon = true
                Compat.After(1, ns.Safe(self, RepSettled))
            end
        elseif event == "PLAYER_GUILD_UPDATE" then
            Journal.GuildChanged()
        elseif windows[event] then
            window = windows[event]
        elseif closes[event] then
            window = nil
        else
            -- Logging out, a new zone or resting changed: the Characters line; a new zone can be a
            -- dungeon gone into, or left.
            if event == "ZONE_CHANGED_NEW_AREA" then Journal.Nights.Where() end
            Journal.SaveCharacter(event == "PLAYER_LOGOUT")
        end
    end))
    f:SetScript("OnUpdate", ns.Safe(self, Tick))
    -- Already in a dungeon (a reload inside one): its night carries on.
    Journal.Nights.Where()
    if hooksecurefunc and JumpOrAscendStart then
        hooksecurefunc("JumpOrAscendStart", function() if Journal.running then Add("jumps") end end)
    end
    Journal.GuildChanged()
    Compat.After(5, function()
        xpcall(Journal.SaveCharacter, ns.Report)
        xpcall(CheckRanks, ns.Report)
    end)
end

function Journal:OnDisable()
    if self.frame then
        self.frame:UnregisterAllEvents()
        self.frame:SetScript("OnUpdate", nil)
    end
end

ns.Command("journal", function() if ns.Window then ns.Window.Open("journal") end end)

---------------------------------------------------------------------------
-- The game's own Statistics window, kept since the character was made. A
-- number there wins over the Journal's own count when it's bigger, so the
-- Summary shows the whole history; what the game doesn't track (distance,
-- jumps, and on Forever damage and healing) stays the Journal's count.
---------------------------------------------------------------------------
local GAME = { foes = 1197, quests = 98, deaths = 60, earned = 328, duelsWon = 319, duelsLost = 320,
               damage = 197, healing = 198, flights = 349, hearths = 353, camped = 64222 }
local MONEY_FROM = { loot = 333, quests = 326, vendor = 921, auction = 919 }
local BOSS_KILLS = 14821   -- the Statistics window's Boss Kills list

-- The game writes thousands with the player's language's own mark ("1,234" in English, "1.234" in German,
-- "1 234" in Russian, LARGE_NUMBER_SEPERATOR): taken out, with commas and spaces, before a number is read.
local function Ungrouped(v)
    local mark = LARGE_NUMBER_SEPERATOR
    if type(mark) == "string" and mark ~= "" then v = v:gsub(mark:gsub("%p", "%%%0"), "") end
    return (v:gsub(",", ""):gsub("\194\160", ""):gsub(" ", ""))
end

-- A statistic as a number: "--" is none, money is read from its coins.
function Journal.GameStat(id)
    local v = GetStatistic and GetStatistic(id)
    if type(v) ~= "string" or v == "" or v == "--" then return nil end
    v = Ungrouped(v)
    if v:find("GoldIcon") or v:find("SilverIcon") or v:find("CopperIcon") then
        local g = tonumber(v:match("(%d+)|TInterface\\MoneyFrame\\UI%-GoldIcon")) or 0
        local s = tonumber(v:match("(%d+)|TInterface\\MoneyFrame\\UI%-SilverIcon")) or 0
        local c = tonumber(v:match("(%d+)|TInterface\\MoneyFrame\\UI%-CopperIcon")) or 0
        return g * 10000 + s * 100 + c
    end
    local n = v:gsub(",", ""):match("^%s*(%d+)")
    return tonumber(n)
end

-- A Summary number: the game's total or the Journal's count, whichever is
-- bigger, and whether the game's was used.
function Journal.Total(name)
    local own = Journal.Stat(name)
    local game = GAME[name] and Journal.GameStat(GAME[name])
    if game and game >= own then return game, true end
    return own, false
end

-- Where most gold came from: by the game's figures, else the Journal's.
function Journal.MoneySource()
    local best, most = nil, 0
    for source, id in pairs(MONEY_FROM) do
        local n = Journal.GameStat(id) or 0
        if n > most then best, most = source, n end
    end
    if best then return best end
    local top = Top(Book().money, 1)[1]
    return top and top.key or nil
end

-- Dungeon and raid bosses killed, from the game's Boss Kills list.
function Journal.Bosses()
    local total = 0
    if GetCategoryNumAchievements and GetAchievementInfo then
        for i = 1, (GetCategoryNumAchievements(BOSS_KILLS, true) or 0) do
            local id = GetAchievementInfo(BOSS_KILLS, i)
            total = total + (id and Journal.GameStat(id) or 0)
        end
    end
    return math.max(total, Journal.Stat("bosses"))
end
