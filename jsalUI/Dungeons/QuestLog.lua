-- The dungeon quest log: while you're in a dungeon of the guide's and hold at least one of its quests, a card on
-- the screen with them. A heading (the Dungeons tile, the dungeon, "N to do"); TO DO, each quest with what's left
-- of it at the right, under it the boss it needs on the dungeon's numbered sign or the thing to collect with its
-- small gold bar, and under that the quest's own how-to words from the game's quest log; TO HAND IN, each ready
-- quest with a green tick and who gave it ("Given by <giver>, <area>": the data has no hand-in, so never "Hand in
-- to"). A quest that completes moves to TO HAND IN, lit with the gold edge a moment, and the heading counts one
-- fewer. Six quests at most, then "and N more". It's gone the moment you leave the dungeon or the last of its
-- quests is handed in or dropped, and a quest picked up inside brings it up. It drags anywhere, its place kept for
-- the account, and is one of the pieces of jsal.ui's own Unlock Mode; unplaced, it starts above the quick buttons.
--
-- Light: outside a dungeon it hears only PLAYER_ENTERING_WORLD and ZONE_CHANGED_NEW_AREA, is hidden and holds
-- nothing; inside it hears QUEST_LOG_UPDATE too (which the game also sends for a quest taken or dropped), a run of
-- them drawn once, 0.2 s later. What it shows comes from the one door for a dungeon's quests in your log
-- (Dungeons.Held), which a pretended dungeon (/jsal pretend dungeon) answers for too. Its lines are made once and
-- reused.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

local Log = ns.NewModule("dungeonlog", {
    title = "Dungeon quest log",
    note = "In a dungeon, a card of its quests in your log: what's left of each, the boss it needs and the quest's own words, and who gave the ones ready to hand in. Drag it anywhere.",
})
ns.DungeonLog = Log

local W, PAD, INDENT = 348, 16, 39
local TOP, HEAD_H, SECTION_H = 56, 24, 26
local SHOWN, BAR_W, LIT = 6, 92, 3
local TILE = "Interface\\AddOns\\jsalUI\\Media\\Icons\\dungeons"
local MARK = "Interface\\GossipFrame\\ActiveQuestIcon"
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- The card, its parts and what it last showed: `here` the dungeon, `was` each quest's readiness at the last
-- draw, `lit` the quests lit until a time, `how` each quest's how-to words read from the game's log.
local card, events
local blocks, state = {}, { here = nil }

---------------------------------------------------------------------------
-- A quest's how-to words: the game's own, read once.
---------------------------------------------------------------------------

-- The objectives sentence the game's quest log shows for a quest in your log (GetQuestLogQuestText's second
-- answer), or nil. The game answers for its quest log's selected quest, so that's set to this one and put back as
-- it was in the same breath.
function Log.ReadHow(id)
    local log = C_QuestLog
    if not (log and log.GetLogIndexForQuestID and GetQuestLogQuestText) then return nil end
    local index = log.GetLogIndexForQuestID(id)
    if not (index and index > 0) then return nil end
    local was = log.GetSelectedQuest and log.GetSelectedQuest()
    if log.SetSelectedQuest then log.SetSelectedQuest(id) end
    local ok, _, objectives = pcall(GetQuestLogQuestText, index)
    if log.SetSelectedQuest and was ~= nil then log.SetSelectedQuest(was) end
    if ok and type(objectives) == "string" and objectives ~= "" then return objectives end
    return nil
end

-- A quest's how-to words, kept while you're in the dungeon: they don't change. A pretended quest has the game's
-- while it's really in your log, else its made-up words.
local function How(q)
    state.how = state.how or {}
    local kept = state.how[q.id]
    if kept then return kept end
    kept = Log.ReadHow(q.id) or q.how
    state.how[q.id] = kept
    return kept
end

-- Who gave a quest, from ns.DungeonQuestStarts: "Given by Guard Berton, Redridge Mountains"; nil where unknown.
local function Given(id)
    local s = ns.DungeonQuestStarts and ns.DungeonQuestStarts[id]
    if not (s and s[2]) then return nil end
    local area = s[4] and s[4] > 0 and C_Map and C_Map.GetAreaInfo and Compat.Plain(C_Map.GetAreaInfo(s[4]))
    area = type(area) == "string" and area ~= "" and area or nil
    if s[3] == 3 then return "From " .. s[2] end
    if area and s[5] == 0 then return ("Given by %s, inside %s"):format(s[2], area) end
    if area then return ("Given by %s, %s"):format(s[2], area) end
    return "Given by " .. s[2]
end

-- What a quest still to do is after: its first objective not done.
local function Next(q)
    for _, o in ipairs(q.objectives) do
        if not o.done then return o end
    end
    return nil
end

-- An objective's thing as the game words it, its count taken off: "Red Wool Bandana: 4/10" is "Red Wool Bandana".
local function Thing(o)
    local text = o.text or ""
    return text:match("^(.-):%s*%d+%s*/%s*%d+%s*$") or text:match("^%d+%s*/%s*%d+%s+(.+)$") or text
end

---------------------------------------------------------------------------
-- The card.
---------------------------------------------------------------------------

-- Its own spot once dragged; until then above the quick buttons, as every piece nobody has placed starts.
local function Place()
    card:ClearAllPoints()
    local at = ns.db and ns.db.dungeonLogAt
    if type(at) == "table" and at[1] then
        card:SetPoint(at[1], UIParent, at[2], at[3], at[4])
        return
    end
    local edge, x, y
    if ns.Launcher and ns.Launcher.Beside then edge, x, y = ns.Launcher.Beside(0, 56) end
    if edge then
        card:SetPoint(edge, UIParent, "BOTTOMLEFT", x, y)
    else
        card:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
    end
end

-- The frame, made the first time it's wanted, then kept.
function Log.Frame()
    if card then return card end
    card = CreateFrame("Frame", "jsalUIDungeonLog", UIParent)
    card:SetSize(W, 120)
    card:SetFrameStrata("MEDIUM")
    card:SetClampedToScreen(true)
    card:SetMovable(true)
    card:EnableMouse(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", Guard(function(self) self:StartMoving() end))
    card:SetScript("OnDragStop", Guard(function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        if ns.db and point then ns.db.dungeonLogAt = { point, relative, x, y } end
    end))
    Style.Box(card, 6, "window", "cardLine")
    card.tile = card:CreateTexture(nil, "ARTWORK")
    card.tile:SetTexture(TILE)
    card.tile:SetSize(20, 20)
    card.tile:SetPoint("TOPLEFT", PAD - 2, -13)
    card.title = Style.Text(card, 15, "text", nil, true)
    card.title:SetPoint("LEFT", card.tile, "RIGHT", 8, 0)
    card.title:SetWordWrap(false)
    card.count = Style.Text(card, 12, "muted")
    card.count:SetPoint("RIGHT", card, "TOPRIGHT", -PAD, -23)
    card.count:SetJustifyH("RIGHT")
    card.rule = card:CreateTexture(nil, "ARTWORK")
    card.rule:SetColorTexture(Style.Color("line"))
    card.rule:SetHeight(1)
    card.rule:SetPoint("TOPLEFT", PAD - 4, -44)
    card.rule:SetPoint("TOPRIGHT", -(PAD - 4), -44)
    card.todo = Style.Text(card, 11, "gold", nil, true)
    card.todo:SetText("TO DO")
    card.ready = Style.Text(card, 11, "gold", nil, true)
    card.ready:SetText("TO HAND IN")
    card.more = Style.Text(card, 12, "muted")
    card.empty = Style.Text(card, 12, "muted")
    card.empty:SetWidth(W - PAD * 2)
    card:Hide()
    Place()
    return card
end

-- A quest's block, made once and reused: its line (the quest mark, the name, the count or a tick), the line under
-- it (a boss on its sign, a thing with its bar, or who gave it), and the how-to words under that.
local function Block(i)
    if blocks[i] then return blocks[i] end
    local b = CreateFrame("Frame", nil, card)
    b:SetWidth(W - 12)
    -- Lit a moment as it completes: a dim gold wash and the gold edge down its left.
    b.wash = b:CreateTexture(nil, "BACKGROUND")
    b.wash:SetAllPoints()
    local r, g, bl = Style.Color("gold")
    b.wash:SetColorTexture(r, g, bl, 0.12)
    b.edge = Style.Edge(b, 4)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetSize(16, 16)
    b.mark:SetPoint("TOPLEFT", PAD - 6, -5)
    b.mark:SetTexture(MARK)
    b.name = Style.Text(b, 13, "text", nil, true)
    b.name:SetPoint("TOPLEFT", INDENT - 6, -6)
    b.name:SetWordWrap(false)
    b.right = Style.Text(b, 13, "text")
    b.right:SetPoint("TOPRIGHT", -(PAD - 6), -6)
    b.right:SetJustifyH("RIGHT")
    b.tick = b:CreateTexture(nil, "ARTWORK")
    b.tick:SetSize(14, 14)
    b.tick:SetPoint("TOPRIGHT", -(PAD - 6), -6)
    b.tick:SetTexture(TICK)
    b.sign = CreateFrame("Frame", nil, b)
    b.sign:SetSize(18, 18)
    b.sign:SetPoint("TOPLEFT", INDENT - 7, -27)
    Style.Circle(b.sign, "titleBar", "lineStrong")
    b.sign.n = Style.Text(b.sign, 11, "secondary", nil, true)
    b.sign.n:SetPoint("CENTER")
    b.boss = Style.Text(b, 13, "secondary")
    b.boss:SetPoint("LEFT", b.sign, "RIGHT", 7, 0)
    b.boss:SetWordWrap(false)
    b.thing = Style.Text(b, 12, "muted")
    b.thing:SetPoint("TOPLEFT", INDENT - 6, -28)
    b.thing:SetWordWrap(false)
    b.track = b:CreateTexture(nil, "ARTWORK")
    b.track:SetColorTexture(Style.Color("line"))
    b.track:SetSize(BAR_W, 5)
    b.track:SetPoint("TOPRIGHT", -(PAD - 6), -33)
    b.fill = b:CreateTexture(nil, "OVERLAY")
    b.fill:SetColorTexture(Style.Color("gold"))
    b.fill:SetHeight(5)
    b.fill:SetPoint("LEFT", b.track, "LEFT", 0, 0)
    b.how = Style.Text(b, 12, "muted")
    b.how:SetWidth(W - 12 - (INDENT - 6) - (PAD - 6))
    b.how:SetWordWrap(true)
    blocks[i] = b
    return b
end

-- A text's height once set; a line's worth where the game can't say yet.
local function High(text)
    local h = text.GetStringHeight and text:GetStringHeight()
    return (type(h) == "number" and h > 0) and math.ceil(h) or 15
end

-- A quest on its block, from `y` down the card; returns the block's height.
local function DrawQuest(b, q, d, y, lit)
    b.mark:SetDesaturated(not q.ready)
    b.mark:SetAlpha(q.ready and 1 or 0.7)
    b.name:SetText(q.name or "")
    b.wash:SetShown(lit)
    b.edge:SetShown(lit)
    b.sign:Hide()
    b.boss:SetText("")
    b.thing:SetText("")
    b.track:Hide()
    b.fill:Hide()
    b.how:SetText("")
    b.how:Hide()
    local h
    local rightW = 16
    if q.ready then
        b.right:SetText("")
        b.tick:Show()
        b.thing:SetWidth(W - 12 - (INDENT - 6) - (PAD - 6))
        b.thing:SetText(Given(q.id) or "Ready to hand in")
        h = 52
    else
        b.tick:Hide()
        local o = Next(q)
        local count = o and o.need and o.need > 0 and ("%d|cff%s/%d|r"):format(o.have or 0, Style.hex.muted, o.need) or ""
        b.right:SetText(count)
        local wide = b.right.GetStringWidth and b.right:GetStringWidth()
        rightW = (type(wide) == "number" and wide or 30) + 8
        local boss = o and o.boss and d.bosses[o.boss]
        if boss then
            b.sign.n:SetText(o.boss)
            b.sign:Show()
            b.boss:SetWidth(W - 12 - (INDENT + 18) - (PAD - 6))
            b.boss:SetText(boss[3] or boss[2])
        elseif o then
            b.thing:SetWidth(W - 12 - (INDENT - 6) - (PAD - 6) - BAR_W - 12)
            b.thing:SetText(Thing(o))
            if o.need and o.need > 0 then
                b.track:Show()
                b.fill:Show()
                b.fill:SetWidth(math.max(1, BAR_W * math.min(1, (o.have or 0) / o.need)))
            end
        end
        local how = How(q)
        h = 50
        if how then
            b.how:SetText(how)
            b.how:ClearAllPoints()
            b.how:SetPoint("TOPLEFT", INDENT - 6, -50)
            b.how:Show()
            h = 50 + High(b.how) + 10
        end
    end
    b.name:SetWidth(W - 12 - (INDENT - 6) - (PAD - 6) - rightW)
    b:SetHeight(h)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 6, -y)
    b:Show()
    return h
end

-- Draws the card for dungeon `d` with its quests in your log; hides it when there are none. `sample`: drawn for
-- Unlock Mode with no dungeon, to be placed.
function Log.Draw(d, sample)
    local unlocked = ns.Unlock and ns.Unlock.IsOpen and ns.Unlock.IsOpen()
    local quests = d and ns.Dungeons.Held(d) or {}
    if #quests == 0 and not sample then
        if card and not unlocked then card:Hide() end
        state.was = nil
        return
    end
    Log.Frame()
    local now = GetTime and GetTime() or 0
    state.lit = state.lit or {}
    local was = state.was or {}
    local todo, ready = {}, {}
    for _, q in ipairs(quests) do
        -- Seen still to do at the last draw and ready now: lit a moment, then drawn again plain.
        if q.ready and was[q.id] == false then
            state.lit[q.id] = now + LIT
            if Compat.After then Compat.After(LIT + 0.05, ns.Safe(Log, function() Log.Check() end)) end
        end
        if q.ready then ready[#ready + 1] = q else todo[#todo + 1] = q end
    end
    state.was = {}
    for _, q in ipairs(quests) do state.was[q.id] = q.ready end
    card.title:SetText(d and d.name or "Dungeon quests")
    card.title:SetWidth(W - PAD * 2 - 28 - 70)
    card.count:SetText(("%d to do"):format(#todo))
    card.empty:SetShown(sample and #quests == 0 or false)
    local y = TOP
    local used = 0
    if sample and #quests == 0 then
        card.todo:Hide()
        card.ready:Hide()
        card.empty:ClearAllPoints()
        card.empty:SetPoint("TOPLEFT", PAD, -TOP)
        card.empty:SetText("Shows in a dungeon while you hold its quests.")
        y = TOP + 26
    end
    for _, part in ipairs({ { card.todo, todo }, { card.ready, ready } }) do
        local head, list = part[1], part[2]
        local room = math.max(0, SHOWN - used)
        head:SetShown(#list > 0 and room > 0)
        if #list > 0 and room > 0 then
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", PAD, -y)
            y = y + HEAD_H
            for i = 1, math.min(#list, room) do
                used = used + 1
                local q = list[i]
                y = y + DrawQuest(Block(used), q, d, y, (state.lit[q.id] or 0) > now)
            end
            y = y + 2
        end
    end
    for i = used + 1, #blocks do blocks[i]:Hide() end
    local more = #quests - used
    card.more:SetShown(more > 0)
    if more > 0 then
        card.more:ClearAllPoints()
        card.more:SetPoint("TOPLEFT", PAD, -y)
        card.more:SetText(("and %d more"):format(more))
        y = y + SECTION_H - 6
    end
    card:SetHeight(y + 6)
    card:Show()
end

---------------------------------------------------------------------------
-- When it's drawn.
---------------------------------------------------------------------------

-- Where you are, looked at again: in a dungeon of the guide's (or one pretended), the quest log is heard and the
-- card drawn; anywhere else nothing is heard but the way in, the card is hidden and what it kept let go.
function Log.Check()
    if not (events and Log.running ~= false) then return end
    local d = ns.Dungeons and ns.Dungeons.Here and ns.Dungeons.Here()
    if d ~= state.here then state.how, state.was, state.lit = nil, nil, nil end
    state.here = d
    if d then
        events:RegisterEvent("QUEST_LOG_UPDATE")
        Log.Draw(d)
    else
        events:UnregisterEvent("QUEST_LOG_UPDATE")
        state.soon = nil
        if card and not (ns.Unlock and ns.Unlock.IsOpen and ns.Unlock.IsOpen()) then card:Hide() end
    end
end

function Log:OnEnable()
    events = events or CreateFrame("Frame")
    -- On the module too, so what it hears can be looked at.
    Log.events = events
    Log.running = true
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:SetScript("OnEvent", ns.Safe(self, function(_, event)
        if event ~= "QUEST_LOG_UPDATE" then return Log.Check() end
        -- A run of them, drawn once.
        if state.soon then return end
        state.soon = true
        Compat.After(0.2, ns.Safe(Log, function()
            state.soon = nil
            if state.here then Log.Draw(state.here) end
        end))
    end))
    if ns.Unlock then
        ns.Unlock.Add({
            key = "DungeonLog", label = "jsal.ui dungeon quest log",
            frame = Log.Frame,
            -- Out of a dungeon it has nothing to show: a sample, to be placed.
            sample = function(on)
                if on then
                    Log.Draw(state.here, true)
                else
                    Log.Check()
                end
            end,
            refresh = Log.Check,
            load = function() return ns.db and ns.db.dungeonLogAt end,
            save = function(point, relative, x, y)
                if not ns.db then return end
                ns.db.dungeonLogAt = point and { point, relative, x, y } or nil
                if card and not point then Place() end
            end,
        })
    end
    Log.Check()
    -- The quick buttons may not have their place yet as the game loads: look again a moment later.
    Compat.After(1, ns.Safe(Log, function()
        if card and not (ns.db and ns.db.dungeonLogAt) then Place() end
    end))
end

function Log:OnDisable()
    Log.running = false
    if events then events:UnregisterAllEvents() end
    if card then card:Hide() end
    state.here, state.how, state.was, state.lit = nil, nil, nil, nil
end
