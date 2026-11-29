-- Stars in the gear plan: the items you want. Starring one (or adding one
-- the plan doesn't list, by its ID, its link or its Wowhead address) means
-- "tell me when I can get it": a gold line on its tooltip anywhere, a gold
-- banner when it drops, a chat line on entering a dungeon that has it, and
-- marks in the dungeon guide. A star clears itself once you wear the item,
-- or something at least as good in its place.
local _, ns = ...
local Gear = ns.Gear

-- The game's own star (the raid marker), small enough to sit in text.
Gear.STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
local GOLD = "|cffe3b04b"

local function Info(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, link, quality, _, req, _, _, _, equipLoc, _, _, classID, subclassID = get(id)
    if not name then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return nil
    end
    return { name = name, link = link, quality = quality, req = req or 0, equipLoc = equipLoc,
             classID = classID, subclassID = subclassID }
end
Gear.Info = Info

-- The item an add box holds: a link (shift-clicked), a Wowhead address
-- ("wowhead.com/forever/item=19121/..."), or a plain item ID.
function Gear.ParseItem(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local id = text:match("|Hitem:(%d+)") or text:match("item[=:/](%d+)") or text:match("^(%d+)$")
    return id and tonumber(id) or nil
end

-- The inventory type an item goes in: what you added it as, GearData's, or
-- the game's.
local function TypeOf(id)
    local added = Gear.Added()[id]
    if added then return added.t end
    local known = Gear.Lookup(id)
    if known then return known.slotType end
    local info = Info(id)
    return info and Gear.INVTYPE[info.equipLoc or ""]
end
Gear.TypeOf = TypeOf

-- What you wear in a slot to compare against: for rings and trinkets the
-- weaker of the two, which an upgrade would replace.
local function Worn(slot, weights)
    local worn
    for _, equip in ipairs(slot.equip) do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", equip)
        local stats = link and Gear.Stats(link) or {}
        local score = link and Gear.Score(stats, weights, slot.dps) or 0
        if not worn or score < worn.score then worn = { link = link, stats = stats, score = score or 0 } end
    end
    return worn
end

-- What a starred item adds over what you wear, for its tooltip and its
-- banner: "+14 AP, +6 Sta", the worn item's name, and whether it's better.
-- One that isn't says what you'd lose too ("+12 AP, -5 Agi, -5 Int"). Nil
-- when nothing changes that your spec values, or its stats aren't loaded.
-- Weighed as the Gear plan's arrow weighs it (Gear.Better): a two-hander
-- against what you wear in both hands, its name "Item and Shield" (the off
-- hand's stats are lost with it, but not its weapon damage, which the
-- line can't set beside a main hand's); a one-hander once you dual wield
-- against the hand it does best in.
function Gear.StarGains(id)
    local t = TypeOf(id) or 0
    local slot = Gear.SlotOf(t)
    local weights = Gear.Weights()
    local stats = Gear.Stats(id)
    if not (slot and weights and stats) then return nil end
    local worn = Worn(slot, weights)
    local dps, against, bar = slot.dps, worn.stats, worn.score
    local over = worn.link and worn.link:match("%[(.-)%]")
    local score = Gear.Score(stats, weights, dps) or 0
    if t == 17 and slot.key == "main" then
        local link = GetInventoryItemLink and GetInventoryItemLink("player", 17)
        local offStats = link and Gear.Stats(link)
        if offStats then
            bar = bar + (Gear.Score(offStats, weights, "oh") or 0)
            against = {}
            for key, value in pairs(worn.stats) do against[key] = value end
            for key, value in pairs(offStats) do
                if key ~= "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then against[key] = (against[key] or 0) + value end
            end
            local name = link:match("%[(.-)%]")
            over = over and name and (over .. " and " .. name) or over or name
        end
    elseif t == 13 and not Gear.TwoHander() then
        local other = Gear.SlotsOf(t)[2]
        if other then
            local there = Worn(other, weights)
            local s = Gear.Score(stats, weights, other.dps) or 0
            local here, away = score > worn.score + 0.01, s > there.score + 0.01
            if (away and not here) or (away == here and s - there.score > score - worn.score) then
                dps, against, bar, score = other.dps, there.stats, there.score, s
                over = there.link and there.link:match("%[(.-)%]")
            end
        end
    end
    local better = score > bar + 0.01
    local parts = {}
    local gains = Gear.Gains(stats, against, weights, dps)
    if gains ~= "" then parts[#parts + 1] = gains end
    if not better then
        local losses = Gear.Losses(stats, against, weights, dps)
        if losses ~= "" then parts[#parts + 1] = losses end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ", "), over, better
end

-- The star's line: "+12 AP over Explorer's League Dustcover", or, for one
-- that isn't better, "Worse than Explorer's League Dustcover: +12 AP, -5 Agi".
function Gear.StarLine(id)
    local changes, over, better = Gear.StarGains(id)
    if not changes then return nil end
    if better or not over then return changes .. (over and (" over " .. over) or "") end
    return "Worse than " .. over .. ": " .. changes
end

---------------------------------------------------------------------------
-- Adding an item the plan doesn't list. Returns what to say, and whether it
-- went in; "waiting" when the game hasn't loaded the item yet (try again
-- when it has).
---------------------------------------------------------------------------
function Gear.Add(text)
    local id = Gear.ParseItem(text)
    if not id then return "Paste an item ID or a Wowhead item link, or shift-click an item.", false end
    local info = Info(id)
    if not info then return "waiting", false end
    local invType = Gear.INVTYPE[info.equipLoc or ""]
    local slot = invType and Gear.SlotOf(invType)
    if not slot then return info.name .. " isn't something you wear in a gear slot.", false end
    local _, classFile = UnitClass("player")
    -- Usable now, or once you reach the item's level (mail for a hunter at 40). Now is the Gear
    -- plan's level (Gear.Level, 60 while pretending), the game's where that isn't loaded.
    local level = Gear.Level and Gear.Level() or UnitLevel("player") or 1
    local function Usable(at)
        return Gear.ForClass(classFile, at, info.classID, info.subclassID, info.equipLoc) ~= false
            or Gear.CanWear(classFile, at, info.classID, info.subclassID)
    end
    if not (Usable(level) or Usable(math.max(level, info.req or 0))) then
        return "Your class can't use " .. info.name .. ".", false
    end
    Gear.Added()[id] = { t = invType, req = info.req }
    Gear.Starred()[id] = true
    Gear.PlansChanged()
    if ns.Window and ns.Window.Refresh then ns.Window.Refresh() end
    return ("%s added under %s, starred."):format(info.name, slot.label), true, slot
end

---------------------------------------------------------------------------
-- A star clears itself once you wear the item, or something at least as
-- good for your spec where it would go.
---------------------------------------------------------------------------
function Gear.Tidy(equipSlot)
    local stars = Gear.Starred()
    if not next(stars) then return end
    local slot
    for _, s in ipairs(Gear.SLOTS) do
        for _, e in ipairs(s.equip) do if e == equipSlot then slot = s end end
    end
    if not slot then return end
    local _, classFile = UnitClass("player")
    -- The game's level, never a pretended one: a star cleared here is gone from what's saved, so
    -- it goes only for what you can really wear.
    local level = UnitLevel("player") or 1
    local weights = Gear.Weights()
    local worn = Worn(slot, weights)
    -- A one-hander once you dual wield goes in either hand: its star stays till what you wear in the
    -- other hand is as good too. Not under a two-hander: nothing goes in the off hand then.
    local otherHand
    if (slot.key == "main" or slot.key == "off") and Gear.DualWields(classFile, level) and not Gear.TwoHander() then
        for _, s in ipairs(Gear.SLOTS) do
            if (s.key == "main" or s.key == "off") and s ~= slot then otherHand = s end
        end
    end
    local otherWorn = otherHand and Worn(otherHand, weights)
    local wearing = {}
    for _, e in ipairs(slot.equip) do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", e)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then wearing[id] = true end
    end
    for id in pairs(stars) do
        local reason
        if wearing[id] then
            reason = "you wear it now"
        else
            local t = TypeOf(id)
            -- A two-hander takes both hands, so it's weighed against what you wear in both, as Gear.Better
            -- weighs it, whichever hand just changed.
            local here, hereWorn = slot, worn
            if t == 17 and slot.key == "off" then
                here = Gear.SlotOf(t)
                hereWorn = here and weights and Worn(here, weights)
            end
            local stats = t and here and Gear.Fits(here, t, classFile, level) and weights and Gear.Stats(id)
            -- One the game lists no stats for (Gear.NoStats) can't be weighed, so its star stays.
            local score = stats and not Gear.NoStats(id) and Gear.Score(stats, weights, here.dps)
            local bar = hereWorn and hereWorn.score
            if score and t == 17 and here.key == "main" then
                local offLink = GetInventoryItemLink and GetInventoryItemLink("player", 17)
                local offStats = offLink and Gear.Stats(offLink)
                if offStats then bar = bar + (Gear.Score(offStats, weights, "oh") or 0) end
            end
            if score and hereWorn.link and bar >= score and t == 13 and otherWorn then
                local there = Gear.Score(stats, weights, otherHand.dps)
                if not (otherWorn.link and otherWorn.score >= there) then score = nil end
            end
            if score and hereWorn.link and bar >= score then reason = "what you wear there is as good for your spec" end
        end
        if reason then
            local info = Info(id)
            Gear.Unstar(id)
            ns.Print(("Star taken off %s: %s."):format(info and info.link or ("item " .. id), reason))
        end
    end
end

---------------------------------------------------------------------------
-- On an item's tooltip, wherever it shows: how much better it is than what
-- you wear where it goes, and the gold line on a starred one.
---------------------------------------------------------------------------
-- What a piece adds over what you wear where it goes, as its Gear plan row
-- says it ("+5%"): the plan's own row for it where it has one, else what the
-- plan would make of it, a ring or trinket against the weaker of yours. Nil
-- when it isn't better, is what you wear, isn't for you, or isn't loaded.
-- From what's already known: nothing is asked of the game for it.
function Gear.TooltipShare(id)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (id and instant) then return nil end
    local _, _, _, equipLoc, _, classID, subclassID = instant(id)
    if not equipLoc or equipLoc == "" then return nil end
    local better, share = Gear.ItemShare(id, equipLoc, classID, subclassID, true)
    return better == true and Gear.ShareText(share) or nil
end

-- The muted line on a piece that's no better for you only because all it gains is stats your
-- spec's weights don't count ("Armor only: your spec's weights don't count it"): it gets no
-- mark and no share, and this says why. Nil for any other piece. From what's already known.
function Gear.TooltipUncounted(id)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (id and instant) then return nil end
    local _, _, _, equipLoc, _, classID, subclassID = instant(id)
    if not equipLoc or equipLoc == "" then return nil end
    return Gear.UncountedText(Gear.Uncounted(id, equipLoc, classID, subclassID, true))
end

-- The Gear plan's lines in jsal.ui's section of an item's tooltip: how much
-- better it is than what you wear (or, muted, that all it gains is stats
-- your spec doesn't count), then where you stand when it asks a standing or a
-- PvP rank you don't have yet, then the gold lines of a starred one. On
-- the quest reward with the crown, the same line in gold with the crown (the
-- arrow until a restart brings the crown's picture), as the best of the
-- rewards: the section says it once, with nothing added below.
function Gear.TooltipLines(lines, id, tooltip)
    if not (id and lines and lines.AddLine) then return end
    local share = Gear.TooltipShare(id)
    if share then
        local R = ns.RewardStar
        if R and R.Best and R.Best(tooltip, id) then
            local r, g, b = ns.Style.Color("gold")
            local mark = R.BestMark and R.BestMark() or R.ARROW
            lines:AddLine(mark .. " Best of these: " .. share .. " better than equipped", r, g, b)
        else
            local r, g, b = ns.Style.Color("green")
            lines:AddLine(share .. " better than equipped", r, g, b)
        end
    else
        local uncounted = Gear.TooltipUncounted(id)
        if uncounted then
            local r, g, b = ns.Style.Color("muted")
            lines:AddLine(uncounted, r, g, b)
        end
    end
    -- The game's own line above already says what it asks ("Requires Stormpike Guard - Honored").
    local stand = Gear.StandText and Gear.StandText(id)
    if stand then
        local r, g, b = ns.Style.Color("secondary")
        lines:AddLine(stand, r, g, b)
    end
    if Gear.Starred()[id] then
        lines:AddLine(Gear.STAR .. " Starred in your gear plan", 0.89, 0.69, 0.29)
        local line = Gear.StarLine(id)
        if line then lines:AddLine(line, 0.89, 0.69, 0.29, true) end
    end
end

local hooked = false
local function HookTooltips()
    if hooked or not (ns.Style and ns.Style.ItemLines) then return end
    hooked = true
    ns.Style.ItemLines(1, function(lines, id, tooltip)
        if Gear.running then Gear.TooltipLines(lines, id, tooltip) end
    end)
end

---------------------------------------------------------------------------
-- Where your stars drop: by dungeon, each starred item with its boss, from
-- Wowhead's loot lists and what you've seen drop.
---------------------------------------------------------------------------
function Gear.StarsIn(dungeon)
    local stars = Gear.Starred()
    local out, seen = {}, {}
    if not (dungeon and next(stars)) then return out end
    local D = ns.Dungeons
    local learned = D and D.Loot and D.Loot() or {}
    for _, b in ipairs(dungeon.bosses or {}) do
        local function Add(id)
            if stars[id] and not seen[id] then
                seen[id] = true
                out[#out + 1] = { id = id, boss = b[3] or b[2] }
            end
        end
        for _, drop in ipairs(ns.DungeonLoot and ns.DungeonLoot[b[1]] or {}) do Add(drop[1]) end
        for id in pairs(learned[b[1]] or {}) do Add(id) end
    end
    -- A piece that drops all over the dungeon is on its Trash card.
    for _, id in ipairs(ns.DungeonTrash and ns.DungeonTrash[dungeon.id] or {}) do
        if stars[id] and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, boss = "Trash" }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- The drop alert: a gold banner when a starred item, or one in your set for 60
-- (the Gear plan's At 60), shows in a loot window or a roll, once a minute at
-- most for the same item.
---------------------------------------------------------------------------
local alerted = {}
function Gear.Dropped(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    local starred = id and Gear.Starred()[id]
    local G = ns.GearGoal
    local wanted = id and not starred and G and G.running and G.Wanted and G.Wanted(id)
    if not (starred or wanted) then return false end
    local now = GetTime and GetTime() or 0
    if alerted[id] and now - alerted[id] < 60 then return false end
    alerted[id] = now
    -- A starred item's line may be nil (stats not loaded, no weights); only an unstarred piece has a slot name.
    local said
    if starred then
        said = Gear.StarLine(id)
    elseif type(wanted) == "string" then
        said = "for your " .. wanted .. ", in your set for 60"
    end
    local line = link .. (said and ("  |cff9a9688· " .. said .. "|r") or "")
    if ns.Style and ns.Style.Banner then
        ns.Style.Banner(Gear.STAR .. (starred and " Starred item dropped" or " Pre-BiS item dropped"), line)
    end
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959) end
    return true
end

-- Entering a dungeon: one chat line naming your starred items there and
-- who drops them, once per visit.
local announced
function Gear.Entered()
    if not GetInstanceInfo then return end
    local _, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    if kind ~= "party" and kind ~= "raid" then
        announced = nil
        return
    end
    if announced == instanceID then return end
    announced = instanceID
    for _, d in ipairs(ns.DungeonData or {}) do
        if d.map == instanceID then
            local list = Gear.StarsIn(d)
            if #list == 0 then return end
            local parts = {}
            for _, s in ipairs(list) do
                local info = Info(s.id)
                parts[#parts + 1] = (info and info.link or ("item " .. s.id)) .. " (" .. s.boss .. ")"
            end
            ns.Print(GOLD .. "Starred here:|r " .. table.concat(parts, ", "))
            return
        end
    end
end

local function OnEvent(_, event, a, b)
    a, b = ns.Compat.Plain(a), ns.Compat.Plain(b)
    if event == "PLAYER_EQUIPMENT_CHANGED" then
        Gear.Tidy(a)
    elseif event == "LOOT_OPENED" then
        for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
            Gear.Dropped(GetLootSlotLink and GetLootSlotLink(slot))
        end
    elseif event == "START_LOOT_ROLL" then
        Gear.Dropped(GetLootRollItemLink and GetLootRollItemLink(a))
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        -- `b`: whether the game has the item (false when it has none such).
        Gear.Arrived(a, b)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        -- A moment later, so the items' names have loaded.
        ns.Compat.After(3, function() xpcall(Gear.Entered, ns.Report) end)
    end
end
Gear.OnStarEvent = OnEvent

local events
function Gear.StartStars(module)
    events = events or CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "LOOT_OPENED", "START_LOOT_ROLL",
                             "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GET_ITEM_INFO_RECEIVED",
                             "ITEM_DATA_LOAD_RESULT" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", ns.Safe(module, OnEvent))
    HookTooltips()
end

function Gear.StopStars()
    if events then events:UnregisterAllEvents() end
end
