-- Every Blizzard call that has moved or been renamed between game versions
-- goes through here, so a patch that moves one is fixed in one place. Each
-- uses the newer name when the client has it and falls back to the older one.
local _, ns = ...

-- The moment jsal.ui starts loading, for /jsal perf.
ns.loadStarted = debugprofilestop()
-- And how much the game's Lua held then, in KB, for /jsal mem.
ns.memStarted = collectgarbage("count")

local Compat = {}
ns.Compat = Compat

local AddOns = C_AddOns

function Compat.AddOnExists(name)
    if AddOns and AddOns.DoesAddOnExist then
        return AddOns.DoesAddOnExist(name) and true or false
    end
    local getInfo = (AddOns and AddOns.GetAddOnInfo) or GetAddOnInfo
    if not getInfo then return false end
    local ok, _, _, _, _, reason = pcall(getInfo, name)
    return ok and reason ~= "MISSING"
end

function Compat.IsAddOnLoaded(name)
    local isLoaded = (AddOns and AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return isLoaded and isLoaded(name) and true or false
end

function Compat.Metadata(name, field)
    local get = (AddOns and AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(name, field) or nil
end

function Compat.InCombat()
    return InCombatLockdown()
end

-- In a dungeon Forever hands addons another unit's ID, name and family as
-- secret values, which raise an error when read (split, compared, used as
-- a key). Anything read about a unit other than the player comes through
-- here, as nil when it's hidden.
function Compat.Plain(value)
    if value == nil or issecretvalue(value) then return nil end
    return value
end

-- What an event hands its handler can be secret in a dungeon too: a chat
-- line, a name, an ID. A handler that reads them takes them through here
-- first, each one nil when it's hidden.
function Compat.Plains(a, b, c, d, e)
    local Plain = Compat.Plain
    return Plain(a), Plain(b), Plain(c), Plain(d), Plain(e)
end

function Compat.GUID(unit) return Compat.Plain(UnitGUID(unit)) end
function Compat.Name(unit) return Compat.Plain((UnitName(unit))) end
-- Another player's whole name, first name and surname ("Mira Thornwood"), the way Compat.MyName
-- gives yours: UnitName gives only the first. nil when it's hidden.
function Compat.WholeName(unit)
    local whole = GetUnitName and Compat.Plain((GetUnitName(unit, true)))
    if not whole then return Compat.Name(unit) end
    return Ambiguate(whole, "none")
end
-- A creature's family: its name, in the client's own language, and its ID,
-- the same in every language.
function Compat.Family(unit)
    local name, id = UnitCreatureFamily(unit)
    name, id = Compat.Plains(name, id)
    return name, id
end

function Compat.ServerTime()
    return GetServerTime()
end

-- A clock to a fraction of a second, for timing things. It keeps counting
-- through a /reload.
function Compat.Now()
    return GetTime()
end

function Compat.SecondsUntilDailyReset()
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset then
        return C_DateAndTime.GetSecondsUntilDailyReset()
    end
    return GetQuestResetTime and GetQuestResetTime() or 0
end

-- Runs fn once after `seconds`, through the same guard as a frame's scripts (ns.Guard, Core.lua).
function Compat.After(seconds, fn)
    C_Timer.After(seconds, ns.Guard and ns.Guard(fn) or fn)
end

-- One physical screen pixel in a frame's own units, for crisp 1px lines at
-- any UI scale.
function Compat.OnePixel(frame)
    if PixelUtil and PixelUtil.GetPixelToUIUnitFactor then
        return PixelUtil.GetPixelToUIUnitFactor() / frame:GetEffectiveScale()
    end
    return 1
end

-- Stops the game nudging a thin texture onto the pixel grid, which can
-- double or drop a 1px line.
function Compat.Crisp(texture)
    if texture.SetSnapToPixelGrid then
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
    end
end

-- The weather where you are, as the game tells it: "rain", "snow" or "sand"
-- (nil when it's clear, or something this doesn't draw), and how hard, which
-- the game gives as a number from 0. Then the game's own two numbers as they
-- came, for a look at them. Nothing at all where the client doesn't say.
local weatherKinds
function Compat.Weather()
    local W = C_Weather
    if not (W and W.GetCurrentWeather) then return nil end
    local ok, info = pcall(W.GetCurrentWeather)
    if not ok or type(info) ~= "table" then return nil end
    local raw, much = tonumber(Compat.Plain(info.type)), tonumber(Compat.Plain(info.intensity))
    if not weatherKinds then
        local names = Enum and Enum.WeatherType or {}
        weatherKinds = { [names.Rain or 1] = "rain", [names.Snow or 2] = "snow", [names.Sandstorm or 3] = "sand" }
    end
    return raw and weatherKinds[raw] or nil, much, raw, much
end

function Compat.Money(copper)
    if GetMoneyString then return GetMoneyString(copper, true) end
    return GetCoinTextureString(copper)
end

-- How long ago in days, in words: "today", "yesterday", "5 days ago".
function Compat.DaysAgo(days)
    if days <= 0 then return "today" end
    if days == 1 then return "yesterday" end
    return days .. " days ago"
end

-- A length of time in hours and minutes, as the Journal writes it: "1h 05m", or the minutes
-- alone under an hour ("42m"); the seconds are dropped.
function Compat.Hours(seconds)
    seconds = math.floor(seconds or 0)
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return ("%dh %02dm"):format(h, m) end
    return ("%dm"):format(m)
end

-- Coins in short, as the Journal writes them: "2g 5s", "1s 5c", "5c", with a minus when
-- spent; with signed, a plus on zero and above ("+2g 5s").
function Compat.Coins(copper, signed)
    copper = math.floor(copper or 0)
    local sign = copper < 0 and "-" or (signed and "+" or "")
    copper = math.abs(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    if g > 0 then return s > 0 and ("%s%dg %ds"):format(sign, g, s) or ("%s%dg"):format(sign, g) end
    if s > 0 then return c > 0 and ("%s%ds %dc"):format(sign, s, c) or ("%s%ds"):format(sign, s) end
    return ("%s%dc"):format(sign, c)
end

function Compat.SendChat(text, channel)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        C_ChatInfo.SendChatMessage(text, channel)
    else
        SendChatMessage(text, channel)
    end
end

-- A player's name the way the guild channel gives it. Forever names have a
-- first name and a surname ("Mira Thornwood"); UnitName returns only the
-- first, so the whole name comes from GetUnitName, then the realm is dropped
-- for players on this realm, as Ambiguate does for message senders.
function Compat.MyName()
    local whole = GetUnitName and GetUnitName("player", true) or UnitName("player")
    return Ambiguate(whole, "none")
end

-- A realm's name as the key it's kept under: spaces and hyphens taken out, so "Some Realm",
-- "Some-Realm" and "SomeRealm" are one realm, "SomeRealm", the form UnitFullName gives. nil for
-- no name, a blank one or a hidden one.
function Compat.RealmKey(name)
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return nil end
    name = name:gsub("[%s%-]", "")
    if name == "" then return nil end
    return name
end

-- This realm's key (Compat.RealmKey), or nil while the game has no name to give. Forever can
-- give "" from GetRealmName and GetNormalizedRealmName for a whole session, while the player's
-- own full name still carries the realm, so each is asked in turn. Asked again each time until
-- one answers; then kept, as a realm doesn't change without a reload. Every part asks here and
-- nowhere else.
local realmName
function Compat.Realm()
    if realmName then return realmName end
    realmName = Compat.RealmKey(GetRealmName and GetRealmName())
        or Compat.RealmKey(GetNormalizedRealmName and GetNormalizedRealmName())
        or Compat.RealmKey(UnitFullName and select(2, UnitFullName("player")))
        or Compat.RealmKey(UnitName and select(2, UnitName("player")))
    return realmName
end

-- This character's side: the game's own token ("Alliance" or "Horde", never translated), or nil while
-- the game has none to give. Every part asks here and nowhere else. While a beta pretends to be the
-- other side (/jsal pretend horde), the pages are given the pretended one; what is kept or sent to the
-- guild asks with `real` and always gets the game's.
function Compat.Faction(real)
    local pretend = not real and ns.Pretend and ns.Pretend.faction
    if pretend then return pretend end
    if not UnitFactionGroup then return nil end
    local token = UnitFactionGroup("player")
    return token
end

-- The guild by name: true for those online now, and where each of them is.
function Compat.GuildOnline()
    local online, zones = {}, {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, _, _, zone, _, _, isOnline = GetGuildRosterInfo(i)
        if full and isOnline then
            local name = Ambiguate(full, "none")
            online[name] = true
            zones[name] = type(zone) == "string" and zone ~= "" and zone or nil
        end
    end
    return online, zones
end

-- An officer, here, is the guild master or anyone of the rank just under
-- theirs (rank 1 on the roster): those can set the Guild Word.
local OFFICER_RANK = 1

-- Whether the player is the guild master or an officer.
function Compat.IsGuildOfficer()
    if not IsInGuild() then return false end
    if IsGuildLeader and IsGuildLeader() then return true end
    local _, _, rankIndex = GetGuildInfo("player")
    return type(rankIndex) == "number" and rankIndex <= OFFICER_RANK
end

-- Whether a guildmate (by name, as messages give it) is the guild master or
-- an officer, from the roster: true, false, or nil when the roster hasn't
-- loaded yet.
function Compat.IsGuildOfficerName(name)
    local count = GetNumGuildMembers and GetNumGuildMembers() or 0
    if count == 0 then return nil end
    for i = 1, count do
        local full, _, rankIndex = GetGuildRosterInfo(i)
        if full and Ambiguate(full, "none") == name then
            return type(rankIndex) == "number" and rankIndex <= OFFICER_RANK
        end
    end
    return false
end

function Compat.GuildName()
    return IsInGuild() and GetGuildInfo("player") or nil
end

function Compat.OnTaxi()
    return UnitOnTaxi("player") and true or false
end

-- How the player is getting about, for the companion out with you. Speed
-- and being away are things the game can hide (in a dungeon, or while chat
-- is locked): hidden, they read as standing still, and here.
function Compat.Speed()
    local speed = Compat.Plain(GetUnitSpeed("player"))
    return speed or 0
end
function Compat.Away()
    local away = Compat.Plain(UnitIsAFK("player"))
    return away and true or false
end
function Compat.Mounted() return IsMounted() and true or false end
-- Whether the loot window that's opening is a catch from fishing.
function Compat.Fished() return IsFishingLoot() and true or false end
-- The hour by the realm's clock, 0 to 23.
function Compat.Hour()
    local hour = GetGameTime()
    return hour or 12
end
function Compat.Resting() return IsResting() and true or false end
function Compat.Dead() return UnitIsDeadOrGhost("player") and true or false end

-- How far across `frame` the pointer is, from its left edge, in the frame's
-- own units; nil if that can't be told.
function Compat.Cursor(frame)
    local x = GetCursorPosition()
    local scale, left = frame:GetEffectiveScale(), frame:GetLeft()
    if not (x and scale and left) or scale <= 0 then return nil end
    return x / scale - left
end

-- Where the pointer is over a frame: across from its left edge and down
-- from its top, in the frame's own units. Nil when the game won't say.
function Compat.CursorAt(frame)
    local x, y = GetCursorPosition()
    local scale, left, top = frame:GetEffectiveScale(), frame:GetLeft(), frame:GetTop()
    if not (x and y and scale and left and top) or scale <= 0 then return nil end
    return x / scale - left, top - y / scale
end

-- Tells `fn` the emote you just did, by the game's own word for it ("DANCE",
-- "SIT", "WAVE"), whichever way you did it. False when the game can't say.
-- This runs inside the game's own emote, every time: `fn` should be a
-- module's guarded function, and it's called in a pcall besides.
-- This hears only the older door, DoEmote, which macros and other addons
-- may use. The game's own slash commands (/dance) go through a newer one
-- that Forever keeps from addons, and that one is left well alone: those
-- emotes are heard from the line they put in chat instead (the Companion
-- listens for CHAT_MSG_TEXT_EMOTE).
function Compat.OnEmote(fn)
    if not (hooksecurefunc and DoEmote) then return false end
    hooksecurefunc("DoEmote", function(token) pcall(fn, token) end)
    return true
end

-- The names the game gives eating, drinking and being well fed, in the player's language: read once by
-- spell ID (Food 433, Drink 430, Refreshment 167152, Well Fed 19705), with the English ones kept beside them
-- ("Food & Drink" is only English). A name the game doesn't give yet is asked again next time.
local function GameSpellName(id)
    local ok, name = pcall(Compat.SpellInfo, id)
    return ok and type(name) == "string" and name ~= "" and name or nil
end
local eatingNames
function Compat.EatingBuff(name)
    if type(name) ~= "string" then return false end
    if not eatingNames then
        local names, all = { Food = true, Drink = true, Refreshment = true, ["Food & Drink"] = true }, true
        for _, id in ipairs({ 433, 430, 167152 }) do
            local game = GameSpellName(id)
            if game then names[game] = true else all = false end
        end
        if not all then return names[name] == true end
        eatingNames = names
    end
    return eatingNames[name] == true
end
function Compat.WellFedName() return GameSpellName(19705) or "Well Fed" end
function Compat.DrinkName() return GameSpellName(430) or "Drink" end

-- Whether you're sat eating or drinking: one of your buffs is the one food
-- or drink gives while you take it. A buff the game hides is skipped.
function Compat.Eating()
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return false end
    for i = 1, 40 do
        local ok, aura = pcall(get, "player", i, "HELPFUL")
        if not ok or not aura then break end
        if Compat.EatingBuff(Compat.Plain(aura.name)) then return true end
    end
    return false
end

-- Whether a loot line in chat is your own: it starts as one of the game's own lines for loot that comes to
-- you (LOOT_ITEM_SELF and its kin), in the player's language. Read once, the first time it's asked.
local selfLoot
function Compat.MyLoot(text)
    if type(text) ~= "string" then return false end
    if not selfLoot then
        selfLoot = {}
        for _, key in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
                               "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF" }) do
            local line = _G[key]
            local prefix = type(line) == "string" and line:match("^(.-)%%")
            if prefix and prefix ~= "" then selfLoot[#selfLoot + 1] = prefix end
        end
    end
    for _, prefix in ipairs(selfLoot) do
        if text:sub(1, #prefix) == prefix then return true end
    end
    return false
end

-- The name the game gives one of your professions, by its skill line (185 Cooking, 129 First Aid), in the
-- player's language; nil when you don't have it or the game won't say.
function Compat.ProfessionName(line)
    if not (GetProfessions and GetProfessionInfo) then return nil end
    for _, index in pairs({ GetProfessions() }) do
        local name, _, _, _, _, _, skillLine = GetProfessionInfo(index)
        if skillLine == line and type(name) == "string" and name ~= "" then return name end
    end
    return nil
end

-- Whether what you have targeted is a rare.
function Compat.TargetRare()
    if not UnitClassification then return false end
    local ok, kind = pcall(UnitClassification, "target")
    kind = ok and Compat.Plain(kind) or nil
    return kind == "rare" or kind == "rareelite"
end

-- The flight master's map: each slot's node ID (when the client gives one)
-- and name, and which slot is where the player stands.
function Compat.TaxiNodes()
    local mapID = GetTaxiMapID and GetTaxiMapID() or nil
    local nodes, here = {}, nil
    local currentState = Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
    if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and mapID then
        for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do
            if node.slotIndex then
                nodes[node.slotIndex] = { id = node.nodeID, name = node.name }
                if node.state == currentState then here = node.slotIndex end
            end
        end
    end
    if not next(nodes) then
        for slot = 1, NumTaxiNodes() do
            nodes[slot] = { name = TaxiNodeName(slot) }
            if TaxiNodeGetType(slot) == "CURRENT" then here = slot end
        end
    end
    return nodes, here
end

-- A flight's hops, as pairs of flight map slots: where each leg starts and ends.
function Compat.TaxiHops(slot)
    local hops = {}
    for hop = 1, (GetNumRoutes(slot) or 0) do
        hops[hop] = { TaxiGetNodeSlot(slot, hop, true), TaxiGetNodeSlot(slot, hop, false) }
    end
    return hops
end

-- Frequent Flier, in the Adventure Legacy talent tree, makes flights 20%
-- faster. 1 when it isn't learned or the tree can't be read.
local ADVENTURE_LEGACY_TREE, FREQUENT_FLIER_NODE, FREQUENT_FLIER = 1188, 110300, 1.2
function Compat.FlightSpeedBonus()
    if not (C_Traits and C_Traits.GetConfigIDByTreeID) then return 1 end
    local config = C_Traits.GetConfigIDByTreeID(ADVENTURE_LEGACY_TREE)
    local node = config and C_Traits.GetNodeInfo(config, FREQUENT_FLIER_NODE)
    return node and (node.activeRank or 0) > 0 and FREQUENT_FLIER or 1
end

-- Spells: a name and an icon file ID, or nil when the client has no such spell.
function Compat.SpellInfo(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info then return info.name, info.iconID end
        return nil
    end
    local name, _, icon = GetSpellInfo(spellID)
    return name, icon
end

-- Bags: slot counts, free space and what's in a slot, as one table.
local Container = C_Container
Compat.LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4

function Compat.BagSize(bag)
    local get = (Container and Container.GetContainerNumSlots) or GetContainerNumSlots
    return get(bag) or 0
end

function Compat.BagFree(bag)
    local get = (Container and Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    return get(bag)
end

function Compat.BagItem(bag, slot)
    if Container and Container.GetContainerItemInfo then
        return Container.GetContainerItemInfo(bag, slot)
    end
    local icon, count, locked, quality, _, _, link, _, noValue, itemID = GetContainerItemInfo(bag, slot)
    if not icon then return nil end
    return { iconFileID = icon, stackCount = count, isLocked = locked, quality = quality, hyperlink = link, hasNoValue = noValue, itemID = itemID }
end

function Compat.PickupBagItem(bag, slot)
    local pick = (Container and Container.PickupContainerItem) or PickupContainerItem
    pick(bag, slot)
end

function Compat.UseBagItem(bag, slot)
    local use = (Container and Container.UseContainerItem) or UseContainerItem
    use(bag, slot)
end

-- Puts on an item from your bags, by its ID, in `place` (an inventory slot: a ring or trinket's
-- own) where given. True when the game was asked. Not in a fight, where the game refuses most of
-- it: the caller checks Compat.InCombat() first.
function Compat.EquipItem(id, place)
    local equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if not equip then return false end
    equip(id, place)
    return true
end

-- The level an item needs to use, or nil while the game hasn't loaded the item yet (it is asked to, and
-- says so with GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT): never read as 0.
function Compat.ItemMinLevel(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local level = get and select(5, get(item))
    if level == nil and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, item)
    end
    return level
end

function Compat.SellPrice(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return select(11, get(item))
end

-- A trainer row's name and kind ("header", "available", "unavailable" or
-- "used"). Older clients give name, rank, kind; Forever gives name, kind,
-- icon, with the rank only on the spell itself.
local TRAINER_KINDS = { header = true, available = true, unavailable = true, used = true }
function Compat.TrainerService(index)
    local name, second, third = GetTrainerServiceInfo(index)
    if TRAINER_KINDS[second] then return name, second end
    return name, third, second ~= "" and second or nil
end

-- What you know, from your own spellbook: each spell's ID, and for each name
-- the highest rank in the book (0 for a spell without ranks). Forever can
-- give a spell you know a different ID from the one its trainer sells, so
-- name and rank are the surer check.
function Compat.PlayerSpellbook()
    local ids, ranks = {}, {}
    local function Add(id, name, sub)
        if id then ids[id] = true end
        if name then
            local rank = tonumber(sub and sub:match("(%d+)")) or 0
            if rank >= (ranks[name] or -1) then ranks[name] = rank end
        end
    end
    local book = C_SpellBook
    local player = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo and player then
        for line = 1, book.GetNumSpellBookSkillLines() or 0 do
            local info = book.GetSpellBookSkillLineInfo(line)
            if info then
                for i = (info.itemIndexOffset or 0) + 1, (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0) do
                    local item = book.GetSpellBookItemInfo(i, player)
                    if item then Add(item.spellID or item.actionID, item.name, item.subName) end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for i = (offset or 0) + 1, (offset or 0) + (count or 0) do
                local name, sub, id = GetSpellBookItemName(i, BOOKTYPE_SPELL or "spell")
                Add(id, name, sub)
            end
        end
    end
    return { ids = ids, ranks = ranks }
end

-- What the pet out now knows, from its spellbook: each spell by ID and by
-- name and rank ("Bite|Rank 3").
function Compat.PetSpellbook()
    local known = {}
    local function Add(id, name, sub)
        if id then known[id] = true end
        if name then known[name .. "|" .. (sub or "")] = true end
    end
    if C_SpellBook and C_SpellBook.HasPetSpells and C_SpellBook.GetSpellBookItemInfo and Enum and Enum.SpellBookSpellBank then
        for i = 1, C_SpellBook.HasPetSpells() or 0 do
            local info = C_SpellBook.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Pet)
            if info then Add(info.spellID or info.actionID, info.name, info.subName) end
        end
    elseif HasPetSpells and GetSpellBookItemName then
        for i = 1, HasPetSpells() or 0 do
            local name, sub, id = GetSpellBookItemName(i, BOOKTYPE_PET or "pet")
            Add(id, name, sub)
        end
    end
    return known
end

-- Whether the game's gamepad interface style is on. It opens the spellbook
-- and trainers from secure code, so nothing may hook them then.
function Compat.GamepadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end

-- Where the player stands: the map and the spot on it, from 0 to 1 across.
function Compat.PlayerPosition()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    return map, x, y
end

-- Where the player stands in the world: two horizontal coordinates in yards,
-- in the order the game gives them, and the continent; nil where the game
-- won't say (in an instance).
function Compat.WorldPosition()
    if not UnitPosition then return nil end
    local x, y, _, continent = UnitPosition("player")
    return x, y, continent
end

-- Puts the game's own map pin on a spot and tracks it. False when the
-- client has no map pins.
function Compat.SetWaypoint(map, x, y)
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and C_Map.CanSetUserWaypointOnMap) then return false end
    if not C_Map.CanSetUserWaypointOnMap(map) then return false end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    return true
end

-- Items by ID: how many you have (in your bags, or bags and bank), name and
-- icon. A name the game hasn't loaded yet comes back nil and is asked for;
-- ITEM_DATA_LOAD_RESULT says when it's in.
function Compat.ItemCount(item, bank)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    return get(item, bank) or 0
end

function Compat.ItemName(item)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item)
    if not name and GetItemInfo then name = GetItemInfo(item) end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item) end
    return name
end

-- A currency's name by its ID (Merchant's Favor), the game's; nil where the game gives none.
function Compat.CurrencyName(id)
    local get = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
    if not get then return nil end
    local ok, info = pcall(get, id)
    local name = ok and type(info) == "table" and Compat.Plain(info.name) or nil
    return type(name) == "string" and name ~= "" and name or nil
end

function Compat.ItemIcon(item)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(item) end
    return GetItemIcon and GetItemIcon(item)
end

---------------------------------------------------------------------------
-- Many items asked for at once: the one door for a page whose list wants a few dozen or a few
-- hundred items the game hasn't sent. Compat.ItemsReady(ids, done) asks for each item of `ids`
-- that isn't in, once however many lists want it and ITEMS_A_FRAME a frame at most, and calls
-- `done` once: when the last of them has come (the game says so of each, GET_ITEM_INFO_RECEIVED
-- or ITEM_DATA_LOAD_RESULT; "no such item" is an answer too), or after `limit` seconds
-- (ITEMS_WAIT with none given) whatever is still out. So a page draws once for the lot, where
-- each page had its own ear on both events and drew again for every few that came. It gives
-- true, and never calls `done`, when every item is in already. One frame hears the two events,
-- and only while something is waited for.
---------------------------------------------------------------------------
local ITEMS_WAIT, ITEMS_A_FRAME = 3, 40
-- waits.by[id]: the lists waiting on an item; waits.count: how many items are waited on;
-- waits.ask: the items still to ask the game for, and waits.asking while a timer is set for them;
-- waits.frame: the ear, and waits.listening while it's on.
local waits = { by = {}, count = 0, ask = {} }
local ITEM_EVENTS = { "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }

-- jsal.ui's guard on a script (ns.Guard, Core.lua), looked up as the script is set: this file is
-- read before the guard is made.
local function GuardNow(fn) return ns.Guard and ns.Guard(fn) or fn end

local function ItemIsIn(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return get ~= nil and get(id) ~= nil
end
-- An item is waited on no more: the ear comes off with the last of them.
local function ItemLetGo(id)
    waits.by[id] = nil
    waits.count = waits.count - 1
    if waits.count == 0 and waits.listening then
        waits.listening = nil
        for _, event in ipairs(ITEM_EVENTS) do pcall(waits.frame.UnregisterEvent, waits.frame, event) end
    end
end
local function ItemsDone(batch)
    if batch.done then
        local done = batch.done
        batch.done = nil
        done()
    end
end
-- The game has answered for an item: each list waiting on it has one fewer to come.
local function ItemHeard(id)
    local lists = id and waits.by[id]
    if not lists then return end
    ItemLetGo(id)
    for _, batch in ipairs(lists) do
        batch.left = batch.left - 1
        if batch.left == 0 then ItemsDone(batch) end
    end
end
-- The items still to ask for, ITEMS_A_FRAME of them now and the rest a frame on.
local function ItemsAsk()
    waits.asking = nil
    local request = C_Item and C_Item.RequestLoadItemDataByID
    local later = C_Timer and C_Timer.After and Compat.After
    local asked = 0
    while waits.ask[1] and (asked < ITEMS_A_FRAME or not later) do
        local id = table.remove(waits.ask)
        -- (Not one that came, or was let go, while it waited its turn.)
        if request and waits.by[id] then
            request(id)
            asked = asked + 1
        end
    end
    if waits.ask[1] then
        waits.asking = true
        later(0, ItemsAsk)
    end
end

function Compat.ItemsReady(ids, done, limit)
    local batch = { left = 0, done = done }
    local mine = {}
    for _, id in ipairs(ids) do
        if not mine[id] and not ItemIsIn(id) then
            mine[id] = true
            batch.left = batch.left + 1
            local lists = waits.by[id]
            if not lists then
                lists = {}
                waits.by[id] = lists
                waits.count = waits.count + 1
                waits.ask[#waits.ask + 1] = id
            end
            lists[#lists + 1] = batch
        end
    end
    if batch.left == 0 then return true end
    if not waits.frame then
        waits.frame = CreateFrame("Frame")
        waits.frame:SetScript("OnEvent", GuardNow(function(_, _, id) ItemHeard(Compat.Plain(id)) end))
    end
    if not waits.listening then
        waits.listening = true
        for _, event in ipairs(ITEM_EVENTS) do pcall(waits.frame.RegisterEvent, waits.frame, event) end
    end
    if not waits.asking then ItemsAsk() end
    -- The wait's end: the list is told whatever is still out, and an item only it was waiting on
    -- is let go.
    if C_Timer and C_Timer.After then
        Compat.After(limit or ITEMS_WAIT, function()
            if not batch.done then return end
            for id in pairs(mine) do
                local lists = waits.by[id]
                local others = false
                for _, other in ipairs(lists or {}) do
                    if other ~= batch and other.done then others = true end
                end
                if lists and not others then ItemLetGo(id) end
            end
            ItemsDone(batch)
        end)
    end
    return false
end

-- A profession window's skill line (197 for Tailoring). The window shows the
-- profession's tier (Forever's Tailoring tier is skill line 2948), whose
-- parent is the profession's own line; with no parent, the line is its own.
local function SkillLineOf(info)
    local parent = tonumber(info.parentProfessionID)
    if parent and parent > 0 then return parent end
    local own = tonumber(info.professionID)
    return own and own > 0 and own or nil
end

-- The profession window open now: its name, your skill, its cap and its
-- skill line, nil where the game gives none. The name is in the client's own
-- language; the skill line is the same in every one. Nil when the window
-- shows someone else's linked profession.
function Compat.OpenProfession()
    local ui = C_TradeSkillUI
    if ui and ui.IsTradeSkillLinked and ui.IsTradeSkillLinked() then return nil end
    if ui and ui.GetChildProfessionInfo then
        local info = ui.GetChildProfessionInfo()
        if info and info.professionName and (info.maxSkillLevel or 0) > 0 then
            return info.parentProfessionName or info.professionName, info.skillLevel, info.maxSkillLevel, SkillLineOf(info)
        end
    end
    if ui and ui.GetBaseProfessionInfo then
        local info = ui.GetBaseProfessionInfo()
        if info and info.professionName and (info.maxSkillLevel or 0) > 0 then
            return info.professionName, info.skillLevel, info.maxSkillLevel, SkillLineOf(info)
        end
    end
    if GetTradeSkillLine then
        local name, rank, max = GetTradeSkillLine()
        if name and max and max > 0 then return name, rank, max end
    end
end

-- Whether you know a recipe, by its spell.
function Compat.KnowsRecipe(spell)
    local ui = C_TradeSkillUI
    if ui and ui.GetRecipeInfo then
        local info = ui.GetRecipeInfo(spell)
        if info then return info.learned and true or false end
    end
    return IsPlayerSpell(spell)
end

-- What a vendor sells: how many items, and each one's name and price.
function Compat.MerchantCount()
    return GetMerchantNumItems and GetMerchantNumItems() or 0
end

function Compat.MerchantItem(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if info then return info.name, info.price end
        return nil
    end
    local name, _, price = GetMerchantItemInfo(index)
    return name, price
end

-- Talent points not spent yet, from the talent tree's own currency.
function Compat.UnspentTalentPoints()
    if C_ClassTalents and C_Traits then
        local configID = C_ClassTalents.GetActiveConfigID()
        local config = configID and C_Traits.GetConfigInfo(configID)
        local treeID = config and config.treeIDs and config.treeIDs[1]
        if not treeID then return 0 end
        local total = 0
        for _, currency in ipairs(C_Traits.GetTreeCurrencyInfo(configID, treeID, false) or {}) do
            total = total + (currency.quantity or 0)
        end
        return total
    end
    return UnitCharacterPoints and UnitCharacterPoints("player") or 0
end

-- Addon messages: the hidden channel jsal.ui players use to talk.
function Compat.RegisterPrefix(prefix)
    C_ChatInfo.RegisterAddonMessagePrefix(prefix)
end

function Compat.SendAddon(prefix, text, channel, target)
    return C_ChatInfo.SendAddonMessage(prefix, text, channel, target)
end

function Compat.ChatLockdown()
    return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() or false
end
