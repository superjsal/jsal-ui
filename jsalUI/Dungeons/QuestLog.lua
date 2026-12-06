-- The dungeon quest log: while you're in a dungeon of the guide's and hold at least one of its quests, a card on
-- the screen with them, a quick look between pulls. A heading (the Dungeons tile, the dungeon, "N to do"); TO DO,
-- each quest by name with a line under it for each of its objectives: the thing as the game words it, where it
-- comes from after it, muted (a boss on the dungeon's numbered sign with his name, "from Defias mobs", "click to
-- loot", or "dropper not known"), and the count at the right; a done one stays, muted, with a tick. A quest with
-- nothing to do in here (a talk-to quest) is its one line, "nothing in here". TO HAND IN, each ready quest with a
-- green tick and who gave it ("Given by <giver>, <area>": the data has no hand-in, so never "Hand in to"). A quest
-- that completes moves to TO HAND IN, lit with the gold edge a moment, and the heading counts one fewer. Six
-- quests at most, then "and N more". It's gone the moment you leave the dungeon or the last of its quests is
-- handed in or dropped, and a quest picked up inside brings it up. Its close cross puts it away until you leave the
-- dungeon. It drags anywhere, its place kept for the
-- account, and is one of the pieces of jsal.ui's own Unlock Mode; unplaced, it starts above the quick buttons.
--
-- Light: outside a dungeon it hears only PLAYER_ENTERING_WORLD and ZONE_CHANGED_NEW_AREA, is hidden and holds
-- nothing; inside it hears QUEST_LOG_UPDATE too (which the game also sends for a quest taken or dropped), a run of
-- them drawn once, 0.2 s later. What it shows comes from the one door for a dungeon's quests in your log
-- (Dungeons.Held, which adds where each item comes from), which a pretended dungeon (/jsal pretend dungeon)
-- answers for too. Its quests' blocks and their lines are made once and reused.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

local Log = ns.NewModule("dungeonlog", {
    title = "Dungeon quest log",
    note = "In a dungeon, a card of its quests in your log: a line for each thing to do, with the boss, mobs or object it comes from and the count, and who gave the ones ready to hand in. Drag it anywhere.",
})
ns.DungeonLog = Log

local W, PAD, INDENT = 348, 16, 39
local TOP, HEAD_H, SECTION_H = 56, 24, 26
local SHOWN, LIT = 6, 3
-- A quest's name line, then a line an objective, and a little room under the last.
local NAME_H, LINE_H, FOOT_H, TALK_H = 25, 20, 9, 30
-- An objective line runs from the quest's name to the card's right margin.
local LINE_W = W - 12 - (INDENT - 6) - (PAD - 6)
local TILE = "Interface\\AddOns\\jsalUI\\Media\\Icons\\dungeons"
local MARK = "Interface\\GossipFrame\\ActiveQuestIcon"
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- The card, its parts and what it last showed: `here` the dungeon, `was` each quest's readiness at the last
-- draw, `lit` the quests lit until a time.
local card, events
local blocks, state = {}, { here = nil }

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

-- An objective's thing as the game words it, its count taken off: "Red Wool Bandana: 4/10" is "Red Wool Bandana",
-- and a creature to kill without the "slain" the count says already ("Defias Convict slain: 3/8").
local function Thing(o)
    local text = o.text or ""
    text = text:match("^(.-):%s*%d+%s*/%s*%d+%s*$") or text:match("^%d+%s*/%s*%d+%s+(.+)$") or text
    if o.kind == "monster" then text = text:gsub("%s+slain$", "") end
    return text
end

-- A text's whole width as set, past any width its box has; about a letter's worth a letter where the game can't say.
local function Natural(text)
    local w = text.GetUnboundedStringWidth and text:GetUnboundedStringWidth()
    if type(w) ~= "number" or w <= 0 then w = text.GetStringWidth and text:GetStringWidth() end
    if type(w) ~= "number" or w <= 0 then w = #(text:GetText() or "") * 6.5 end
    return math.ceil(w)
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
    card.count:SetPoint("RIGHT", card, "TOPRIGHT", -(PAD + 24), -23)
    -- Its close cross: put away for this visit to the dungeon (Log.Check lets it show again once you're out).
    card.close = Style.CloseButton(card, 24, function()
        state.closed = state.here
        card:Hide()
    end)
    card.close:SetPoint("RIGHT", card, "TOPRIGHT", -(PAD - 6), -23)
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

-- A quest's block, made once and reused: its line (the quest mark, the name, a tick when it's ready or "nothing in
-- here"), who gave it under a ready one, and its objectives' lines (Line).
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
    b.note = Style.Text(b, 12, "muted")
    b.note:SetPoint("TOPRIGHT", -(PAD - 6), -7)
    b.note:SetJustifyH("RIGHT")
    b.tick = b:CreateTexture(nil, "ARTWORK")
    b.tick:SetSize(14, 14)
    b.tick:SetPoint("TOPRIGHT", -(PAD - 6), -6)
    b.tick:SetTexture(TICK)
    b.thing = Style.Text(b, 12, "muted")
    b.thing:SetPoint("TOPLEFT", INDENT - 6, -28)
    b.thing:SetWordWrap(false)
    b.thing:SetWidth(LINE_W)
    b.lines = {}
    blocks[i] = b
    return b
end

-- An objective's line `j` on block `b`, made once and reused: the thing, a boss's sign, the muted words of where it
-- comes from, and the count or a tick at the right.
local function Line(b, j)
    if b.lines[j] then return b.lines[j] end
    local l = {}
    l.thing = Style.Text(b, 13, "secondary")
    l.thing:SetWordWrap(false)
    l.from = Style.Text(b, 12, "muted")
    l.from:SetWordWrap(false)
    l.sign = CreateFrame("Frame", nil, b)
    l.sign:SetSize(18, 18)
    Style.Circle(l.sign, "titleBar", "lineStrong")
    l.sign.n = Style.Text(l.sign, 11, "secondary", nil, true)
    l.sign.n:SetPoint("CENTER")
    l.count = Style.Text(b, 13, "text")
    l.count:SetJustifyH("RIGHT")
    l.tick = b:CreateTexture(nil, "ARTWORK")
    l.tick:SetSize(13, 13)
    l.tick:SetTexture(TICK)
    b.lines[j] = l
    return l
end

-- An objective on its line, `top` down the block: the thing, then where it comes from, then the count, all on the
-- one line. Where they don't fit, the thing is cut first (to no less than half the line) and then the words.
local function DrawLine(l, o, d, top)
    local x = INDENT - 6
    local thing = Thing(o)
    l.thing:SetText(thing)
    l.thing:SetTextColor(Style.Color(o.done and "muted" or "secondary"))
    l.thing:SetWidth(0)
    local room = LINE_W
    l.count:ClearAllPoints()
    l.count:SetPoint("TOPRIGHT", -(PAD - 6), -(top + 3))
    l.tick:ClearAllPoints()
    l.tick:SetPoint("TOPRIGHT", -(PAD - 6), -(top + 4))
    if o.done then
        l.count:SetText("")
        l.tick:Show()
        room = room - 13 - 8
    else
        l.tick:Hide()
        local count = o.need and o.need > 0 and ("%d|cff%s/%d|r"):format(o.have or 0, Style.hex.muted, o.need) or ""
        l.count:SetText(count)
        if count ~= "" then room = room - Natural(l.count) - 8 end
    end
    -- Where it comes from: a boss on his sign, with his name unless the thing is him; an item's droppers.
    local boss = not o.done and o.boss and d and d.bosses and d.bosses[o.boss]
    local words
    if boss then
        local who = boss[3] or boss[2]
        if who:lower() ~= thing:lower() then words = who end
    elseif not o.done and o.kind == "item" then
        words = o.from or "dropper not known"
    end
    l.from:SetText(words or "")
    l.from:SetWidth(0)
    local thingW = Natural(l.thing)
    local signW = boss and 18 or 0
    local wordsW = words and Natural(l.from) or 0
    local tail = (boss or words) and 8 + signW + (boss and words and 5 or 0) + wordsW or 0
    if thingW + tail > room then
        thingW = math.min(thingW, math.max(room - tail, math.floor(room / 2)))
        wordsW = math.max(0, room - thingW - 8 - signW - (boss and 5 or 0))
    end
    l.thing:ClearAllPoints()
    l.thing:SetPoint("TOPLEFT", x, -(top + 3))
    l.thing:SetWidth(thingW)
    l.thing:Show()
    x = x + thingW + 8
    l.sign:SetShown(boss and true or false)
    if boss then
        l.sign.n:SetText(tostring(o.boss))
        l.sign:ClearAllPoints()
        l.sign:SetPoint("TOPLEFT", x, -(top + 1))
        x = x + 18 + 5
    end
    -- Words with too little room to say anything aren't drawn.
    l.from:SetShown(words ~= nil and wordsW >= 24)
    l.from:ClearAllPoints()
    l.from:SetPoint("TOPLEFT", x, -(top + 4))
    l.from:SetWidth(wordsW)
    l.count:Show()
end

local function HideLine(l)
    l.thing:Hide()
    l.from:Hide()
    l.sign:Hide()
    l.count:Hide()
    l.tick:Hide()
end

-- A quest on its block, from `y` down the card; returns the block's height.
local function DrawQuest(b, q, d, y, lit)
    b.mark:SetDesaturated(not q.ready)
    b.mark:SetAlpha(q.ready and 1 or 0.7)
    b.name:SetText(q.name or "")
    b.wash:SetShown(lit)
    b.edge:SetShown(lit)
    b.note:SetText("")
    b.thing:SetText("")
    local h
    local used = 0
    local rightW = 0
    if q.ready then
        b.tick:Show()
        rightW = 14 + 8
        b.thing:SetText(Given(q.id) or "Ready to hand in")
        h = 52
    else
        b.tick:Hide()
        if #q.objectives == 0 then
            b.note:SetText("nothing in here")
            rightW = Natural(b.note) + 8
            h = TALK_H
        else
            for j, o in ipairs(q.objectives) do
                DrawLine(Line(b, j), o, d, NAME_H + (j - 1) * LINE_H)
            end
            used = #q.objectives
            h = NAME_H + used * LINE_H + FOOT_H
        end
    end
    for j = used + 1, #b.lines do HideLine(b.lines[j]) end
    b.name:SetWidth(LINE_W - rightW)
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
    -- Closed with its cross: hidden until you leave this dungeon.
    if not sample and d and state.closed == d then
        if card and not unlocked then card:Hide() end
        return
    end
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
    card.title:SetWidth(W - PAD * 2 - 28 - 94)
    -- Unlock Mode's sample is placed, not closed.
    card.close:SetShown(not sample)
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
    if d ~= state.here then state.was, state.lit, state.closed = nil, nil, nil end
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
    state.here, state.was, state.lit, state.closed = nil, nil, nil, nil
end
