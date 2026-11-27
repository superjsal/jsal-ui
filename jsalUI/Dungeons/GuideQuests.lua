-- The Dungeon guide's quests, in the side sheet over the guide (Style.Sheet): the dungeon's quests by where they
-- start, a quest a two-line row, a chain as a card of its steps. The line under the dungeon's name says how many
-- there are, and a click on it opens the sheet.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style = ns.Style

local function QuestDone(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(id) and true or false end
    return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(id) and true or false
end

-- Words that start a line in a capital, past a colour code at their start ("You can pick up all 3 now").
local function Capital(words)
    local lead, rest = words:match("^(|c%x%x%x%x%x%x%x%x)(.*)$")
    if not lead then lead, rest = "", words end
    return lead .. rest:sub(1, 1):upper() .. rest:sub(2)
end

ns.DungeonGuide = ns.DungeonGuide or {}

-- Made once, as the guide is built: returns the quests' table (Q). The heading's line goes on `guide.right`; the
-- rows go on the sheet's body the first time it's filled, and are reused.
function ns.DungeonGuide.Quests(guide, Kit)
    local Starts, QuestHeld, QuestMark, GREEN, RED = Kit.Starts, Kit.QuestHeld, Kit.QuestMark, Kit.GREEN, Kit.RED
    local rightW = guide.rightW

    -- The quests, made to be read at a glance by anyone: a bar for each place quests start in, a row of two lines
    -- for a quest that stands alone, and a card of numbered steps for a chain, with the step to start at marked.
    -- What there is in all is said in the page's heading, on every tab (Q.Heading), and on the sheet's line.
    local Q = { lines = {}, heads = {}, priors = {}, cards = {}, steps = {} }
    -- The sheet's body the rows are on, and its width: set as it's filled (Q.Fill).
    local body, bodyW
    -- A quest's row: its name and level, then who gives it and where; a row whose giver the row above has
    -- said is one line. A chain's step likewise.
    local LINE_H, LINE_ONE, STEP_H, STEP_ONE = 44, 30, 40, 24
    local FOOT_H = 40
    local SPARE = 12

    -- Where the quests come from and that they're incomplete: said when the link at the sheet's foot is pointed at.
    local NOTE = "Quests and where they start come from Wowhead Forever. Some may be missing, and they'll change as more people play."

    -- How wide a line of text is drawn, or a guess where that isn't known.
    function Q.Wide(text, guess)
        local w = text.GetStringWidth and text:GetStringWidth()
        return (type(w) == "number" and w > 0) and w or guess
    end
    -- A line of words no wider than `room`: as wide as it is, where that fits. Measured with no width set, so a
    -- width an earlier paint gave it doesn't cut what it measures.
    local function Fit(text, room)
        text:SetWidth(0)
        text:SetWidth(math.max(1, math.min(Q.Wide(text, room) + 2, room)))
    end

    local function QuestTip(frame)
        frame:EnableMouse(true)
        frame:SetScript("OnEnter", Guard(function(self)
            if not self.quest then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(("quest:%d"):format(self.quest))
            if self.ownQuest then GameTooltip:AddLine("This dungeon's quest.", 0.77, 0.75, 0.69) end
            if self.spot then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(("Click to pin %s on your map"):format(self.spot[2]), 0.89, 0.69, 0.29)
            end
            GameTooltip:Show()
        end))
        frame:SetScript("OnMouseUp", Guard(function(self, button)
            if button == "LeftButton" and self.spot then Starts.Pin(self.spot) end
        end))
        frame:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        Style.Hover(frame)
    end

    -- The mark of a quest that's this dungeon's own: jsal.ui's Dungeons
    -- picture, small, where the words "this dungeon's quest" stood on
    -- every such step.
    local function OwnMark(parent)
        local m = CreateFrame("Frame", nil, parent)
        m:SetSize(18, 18)
        m.wide = 18
        m.icon = m:CreateTexture(nil, "ARTWORK")
        m.icon:SetAllPoints()
        m.icon:SetTexture("Interface\\AddOns\\jsalUI\\Media\\Icons\\dungeons")
        return m
    end

    -- A quest that stands alone: the game's mark, its name and level; under them who gives it, and where.
    function Q.Line(i)
        if Q.lines[i] then return Q.lines[i] end
        local q = CreateFrame("Frame", nil, body)
        q:SetSize(bodyW, LINE_H)
        q.level = Style.Text(q, 12, "muted")
        q.level:SetPoint("TOPRIGHT", -10, -9)
        q.level:SetJustifyH("RIGHT")
        q.mark = q:CreateTexture(nil, "ARTWORK")
        q.mark:SetSize(16, 16)
        q.mark:SetPoint("TOPLEFT", 8, -7)
        q.name = Style.Text(q, 13, "text")
        q.name:SetPoint("TOPRIGHT", q.level, "TOPLEFT", -12, 1)
        q.name:SetPoint("TOPLEFT", 30, -8)
        q.name:SetJustifyH("LEFT")
        q.name:SetWordWrap(false)
        q.who = Style.Text(q, 12, "muted")
        q.who:SetPoint("TOPRIGHT", -10, -26)
        q.who:SetPoint("TOPLEFT", 30, -26)
        q.who:SetJustifyH("LEFT")
        q.who:SetWordWrap(false)
        Style.Rule(q, "BOTTOM", "line")
        QuestTip(q)
        Q.lines[i] = q
        return q
    end

    -- A place quests start in: its name, how many, and its stops on the map.
    function Q.Head(i)
        if Q.heads[i] then return Q.heads[i] end
        local h = CreateFrame("Button", nil, body)
        h:SetSize(bodyW, 30)
        Style.Fill(h, "well")
        -- The place is what the list is sorted by, so it's the largest
        -- thing in it.
        h.name = Style.Text(h, 14, "text", nil, true)
        h.name:SetPoint("LEFT", 10, 0)
        h.name:SetWordWrap(false)
        h.count = Style.Text(h, 12, "muted")
        h.count:SetPoint("LEFT", h.name, "RIGHT", 8, 0)
        h.count:SetWordWrap(false)
        h.link = Style.Text(h, 11, "gold")
        h.link:SetPoint("RIGHT", -10, 0)
        h.link:SetText("show on map")
        -- Each click pins the next stop, round again after the last.
        h:SetScript("OnClick", Guard(function(self)
            local stops = self.stops
            if not (stops and stops[1]) then return end
            self.at = (self.at or 0) % #stops + 1
            Starts.Pin(stops[self.at].spot, #stops > 1 and (" (stop %d of %d: click again for the next)"):format(self.at, #stops) or nil)
        end))
        Q.heads[i] = h
        return h
    end
    -- A bar's words in the sheet's width: the place whole where it can be, its count only where that fits whole
    -- beside it and "show on map".
    function Q.HeadFit(h)
        local room = bodyW - 20 - (h.link:IsShown() and Q.Wide(h.link, 80) + SPARE or 0)
        Fit(h.name, room)
        local left = room - math.min(Q.Wide(h.name, room), room) - 8
        h.count:SetShown(Q.Wide(h.count, 0) <= left)
    end

    -- A finished quest, at the foot of the list: ticked, greyed, "done".
    function Q.Prior(i)
        if Q.priors[i] then return Q.priors[i] end
        local l = CreateFrame("Frame", nil, body)
        l:SetSize(bodyW, 21)
        l.box = CreateFrame("Frame", nil, l)
        l.box:SetSize(12, 12)
        l.box:SetPoint("LEFT", 10, 0)
        l.fill = Style.Circle(l.box, "wordGreen", "wordGreen").fill
        l.tick = l.box:CreateTexture(nil, "OVERLAY")
        l.tick:SetSize(14, 14)
        l.tick:SetPoint("CENTER", 1, 0)
        l.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        l.tick:SetDesaturated(true)
        l.tick:SetVertexColor(1, 1, 1)
        l.name = Style.Text(l, 12, "muted")
        l.name:SetPoint("LEFT", l.box, "RIGHT", 8, 0)
        l.name:SetWordWrap(false)
        l.done = Style.Text(l, 11, "muted")
        l.done:SetPoint("LEFT", l.name, "RIGHT", 8, 0)
        l.done:SetText(GREEN .. "done|r")
        l:SetAlpha(0.75)
        Q.priors[i] = l
        return l
    end

    -- A chain: a card headed by the dungeon's quest, with how many steps.
    function Q.Card(i)
        if Q.cards[i] then return Q.cards[i] end
        local c = CreateFrame("Frame", nil, body)
        c:SetWidth(bodyW - 8)
        Style.Fill(c, "well"):SetAlpha(0.5)
        c.edge = c:CreateTexture(nil, "ARTWORK")
        c.edge:SetColorTexture(Style.Color("gold"))
        c.edge:SetPoint("TOPLEFT")
        c.edge:SetPoint("BOTTOMLEFT")
        c.edge:SetWidth(3)
        c.title = Style.Text(c, 13, "text", nil, true)
        c.title:SetPoint("TOPLEFT", 14, -9)
        c.title:SetWordWrap(false)
        c.count = Style.Tag(c, "", nil, true)
        c.count:SetPoint("LEFT", c.title, "RIGHT", 8, 0)
        -- Where every step is this dungeon's own, the mark is here once,
        -- and not on each step. Pointing at it says what it means.
        c.own = OwnMark(c)
        c.own:SetPoint("LEFT", c.count, "RIGHT", 10, 0)
        c.own:EnableMouse(true)
        c.own:SetScript("OnEnter", Guard(function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Every step is this dungeon's quest")
            GameTooltip:Show()
        end))
        c.own:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        c.every = Style.Text(c, 11, "muted")
        c.every:SetPoint("LEFT", c.own, "RIGHT", 6, 0)
        c.every:SetText("every step")
        -- A card that ends in more than one of the dungeon's quests says so.
        c.opens = Style.Tag(c, "", nil, true)
        c.opens:SetPoint("LEFT", c.count, "RIGHT", 6, 0)
        c.level = Style.Text(c, 12, "muted")
        c.level:SetPoint("TOPRIGHT", -6, -10)
        c.level:SetJustifyH("RIGHT")
        Q.cards[i] = c
        return c
    end

    -- A step of a chain: its number on the line that joins them, its name and what it is; under them who gives
    -- it, where that's said.
    function Q.Step(i)
        if Q.steps[i] then return Q.steps[i] end
        local st = CreateFrame("Frame", nil, body)
        st:SetSize(bodyW - 8, STEP_ONE)
        -- Above its card: both are the body's children, and at one level the
        -- game may draw the card's fill over the step.
        st:SetFrameLevel(body:GetFrameLevel() + 3)
        -- The line that joins a chain's steps, plain enough to read as one: down the whole step, so a step of
        -- two lines joins the next as one of one line does.
        st.rail = st:CreateTexture(nil, "BACKGROUND")
        do
            local r, g, b = Style.Color("muted")
            st.rail:SetColorTexture(r, g, b, 0.6)
        end
        st.rail:SetPoint("BOTTOMLEFT", 25, 0)
        st.rail:SetPoint("TOPLEFT", 25, 0)
        st.rail:SetWidth(2)
        st.badge = CreateFrame("Frame", nil, st)
        st.badge:SetHeight(18)
        st.badge:SetPoint("CENTER", st, "TOPLEFT", 26, -STEP_ONE / 2)
        -- A circle, the picture a stop's sign on a road is drawn with. A
        -- run of numbers ("2-8") is wider than it's tall, and a circle
        -- pulled wide is an egg: that one is a box with round corners.
        st.disc = Style.Circle(st.badge, "line", "lineStrong")
        st.pill = Style.PillBox(st.badge, "line", "lineStrong")
        st.number = Style.Text(st.badge, 10, "muted", nil, true)
        st.number:SetPoint("CENTER")
        st.tick = st.badge:CreateTexture(nil, "OVERLAY")
        st.tick:SetSize(16, 16)
        st.tick:SetPoint("CENTER", 1, 0)
        st.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        st.tick:SetDesaturated(true)
        st.tick:SetVertexColor(1, 1, 1)
        st.name = Style.Text(st, 13, "muted")
        st.name:SetPoint("LEFT", st, "TOPLEFT", 48, -STEP_ONE / 2)
        st.name:SetWordWrap(false)
        -- The step to do now has the quest's mark after its name.
        st.mark = st:CreateTexture(nil, "ARTWORK")
        st.mark:SetSize(16, 16)
        st.mark:SetPoint("LEFT", st.name, "RIGHT", 6, 0)
        st.start = Style.Tag(st, "start here", true, true)
        st.start:SetPoint("LEFT", st.mark, "RIGHT", 4, 0)
        st.own = OwnMark(st)
        st.who = Style.Text(st, 12, "muted")
        st.who:SetPoint("TOPRIGHT", -8, -STEP_ONE + 2)
        st.who:SetPoint("TOPLEFT", 48, -STEP_ONE + 2)
        st.who:SetJustifyH("LEFT")
        st.who:SetWordWrap(false)
        -- Its own level, where a card ends in quests of different levels.
        st.level = Style.Text(st, 12, "muted")
        st.level:SetPoint("RIGHT", st, "TOPRIGHT", -6, -STEP_ONE / 2)
        st.level:SetJustifyH("RIGHT")
        QuestTip(st)
        Q.steps[i] = st
        return st
    end

    -- Who gives a quest: on a quest's own line the place is its heading, so
    -- it's the giver and the spot; on a step, the place is said too.
    function Q.Giver(s, place, here)
        if not (s and s[2]) then return "" end
        if s[3] == 3 then return Starts.Where(s) or "" end
        local zone, kind = Starts.Place(s)
        local spot = (s[5] ~= 0 and s[6] and s[6] > 0) and ("%.0f, %.0f"):format(s[6], s[7] or 0) or nil
        if not place then return spot and (s[2] .. "  ·  " .. spot) or s[2] end
        -- Under a heading that already names the place, a step says only who and where in it.
        if here and Starts.Place(s) == here then return spot and (s[2] .. "  ·  " .. spot) or s[2] end
        if kind == 2 then return s[2] .. "  ·  " .. (zone:gsub("^Inside ", "inside ")) end
        if kind ~= 1 then return s[2] end
        return s[2] .. "  ·  " .. zone .. (spot and (" " .. spot) or "")
    end

    -- The level column: the quest's own level. The level you can take it at
    -- is said only while you're under it, in red; once you can take it, it
    -- has nothing more to tell you. A holiday's quest names its holiday
    -- first ("Lunar Festival · level 60"): it is listed only while that's on.
    local function Level(q, mine)
        local take = q[4] or q[3]
        if take > mine then
            if take >= q[3] then return ("%sneeds level %d|r"):format(RED, take) end
            return ("level %d · %sneeds level %d|r"):format(q[3], RED, take)
        end
        return ("level %d"):format(q[3])
    end
    function Q.Level(q, mine)
        local holiday = Starts.Holiday and Starts.Holiday(q[1])
        return holiday and (holiday .. " · " .. Level(q, mine)) or Level(q, mine)
    end

    local WORDS = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten" }

    -- Hides what the sheet has made past what a paint used: `lines` of its lines, `heads` of its places, and so on.
    function Q.HideFrom(lines, heads, priors, cards, steps)
        for k = lines + 1, #Q.lines do Q.lines[k]:Hide() end
        for k = heads + 1, #Q.heads do Q.heads[k]:Hide() end
        for k = priors + 1, #Q.priors do Q.priors[k]:Hide() end
        for k = cards + 1, #Q.cards do Q.cards[k]:Hide() end
        for k = steps + 1, #Q.steps do Q.steps[k]:Hide() end
    end

    -- A dungeon's quests for you, sorted and counted once: the heading on every tab and the sheet read this one
    -- count. Kept until your level changes, the page is drawn afresh, the quest log changes or the guide closes
    -- (Q.Forget), so a repaint for items arriving doesn't ask the game again. `todo` and `finished` split the
    -- quests. A later part (its first part is on the list and still to do) goes `under` that one; the rest are
    -- `tops`, what there is to pick up, of which `tooLow` need more than your level, the lowest of those `least`.
    function Q.Count(d, quests)
        local mine = UnitLevel("player") or 1
        local c = Q.counted
        if c and c.d == d and c.mine == mine and c.n == #quests then return c end
        c = { d = d, mine = mine, n = #quests, byId = {}, todo = {}, finished = {}, entries = {}, opens = {},
              under = {}, tops = {}, later = 0, tooLow = 0 }
        for _, q in ipairs(quests) do c.byId[q[1]] = q end
        for _, q in ipairs(quests) do
            local to = QuestDone(q[1]) and c.finished or c.todo
            to[#to + 1] = q
        end
        -- Each quest still to do, with its place and the one before it.
        for _, q in ipairs(c.todo) do
            local s = Starts.Get(q[1])
            local e = { q = q, s = s, before = s and s[8] or nil }
            e.place, e.kind = Starts.Place(s)
            if e.before and QuestDone(e.before) then c.opens[e.before] = true end
            c.entries[q[1]] = e
        end
        -- A later part goes with its first part; the rest are placed further
        -- down, once their chains are known.
        local under = c.under
        for _, q in ipairs(c.todo) do
            local e = c.entries[q[1]]
            if e.before and c.entries[e.before] and e.before ~= q[1] then
                under[e.before] = under[e.before] or {}
                table.insert(under[e.before], e)
                c.later = c.later + 1
            else
                c.tops[#c.tops + 1] = e
                local needs = q[4] or q[3]
                if needs > mine then
                    c.tooLow = c.tooLow + 1
                    c.least = c.least and math.min(c.least, needs) or needs
                end
            end
        end
        local function ByLevel(x, y)
            if x.q[3] ~= y.q[3] then return x.q[3] < y.q[3] end
            return x.q[1] < y.q[1]
        end
        for _, list in pairs(under) do table.sort(list, ByLevel) end
        table.sort(c.tops, ByLevel)
        Q.counted = c
        return c
    end
    function Q.Forget() Q.counted = nil end

    -- The quests in plain words, as two returns: how many there are ("3 quests"), then the rest. What's later in
    -- a chain and what's done come first; then what you can pick up now, and in red how many need a higher level
    -- and the lowest they need. `drop` leaves parts out for room: 1 how many are done, 2 that and how many later
    -- parts follow.
    function Q.Words(c, drop)
        drop = drop or 0
        local count = ("%d quest%s"):format(c.n, c.n == 1 and "" or "s")
        if #c.todo == 0 then return count, #c.finished == 1 and "done" or ("all %d done"):format(#c.finished) end
        local now, low = #c.tops, c.tooLow
        local parts = {}
        if c.later > 0 and drop < 2 then parts[#parts + 1] = ("%d more come%s after %s"):format(c.later, c.later == 1 and "s" or "", c.later == 1 and "this" or "these") end
        if #c.finished > 0 and drop < 1 then parts[#parts + 1] = ("%d done"):format(#c.finished) end
        if low == 0 then
            parts[#parts + 1] = now == 1 and "you can pick it up now" or ("you can pick up all %d now"):format(now)
        elseif low == now then
            parts[#parts + 1] = RED .. (now == 1 and "it needs level %d or more" or "all need level %d or more"):format(c.least) .. "|r"
        else
            parts[#parts + 1] = ("%d you can pick up now"):format(now - low)
            parts[#parts + 1] = RED .. ("%d need%s level %d or more"):format(low, low == 1 and "s" or "", c.least) .. "|r"
        end
        return count, table.concat(parts, " \194\183 ")
    end

    -- The heading's second line, at its right under the tabs, on every tab: how many quests in gold, the rest in
    -- plain words, and a gold ›; the whole line opens the quests' sheet, and lights under the pointer. With no
    -- quests it says so and opens nothing. Kept beside the facts at its left (`meta`), with room to spare: too
    -- long for the room, the parts Q.Words can leave out go.
    local ARROW = "\226\128\186"
    function Q.Heading(d, quests, meta)
        local line = Q.line
        if not line then
            line = CreateFrame("Button", nil, guide.right)
            line:SetHeight(20)
            line:SetPoint("TOPRIGHT", 0, -1)
            line.arrow = Style.Text(line, 13, "gold", nil, true)
            line.arrow:SetPoint("RIGHT", 0, 0)
            line.rest = Style.Text(line, 13, "muted")
            line.count = Style.Text(line, 13, "gold", nil, true)
            line.count:SetPoint("RIGHT", line.rest, "LEFT", 0, 0)
            line:SetScript("OnClick", Guard(function(self) if self.opens then guide.OpenQuests() end end))
            Style.Hover(line, 6)
            -- Under the pointer its gold words light, as gold words that do something do.
            line:HookScript("OnEnter", Guard(function(self)
                self.count:SetTextColor(Style.Color("goldHover"))
                self.arrow:SetTextColor(Style.Color("goldHover"))
            end))
            line:HookScript("OnLeave", Guard(function(self)
                self.count:SetTextColor(Style.Color("gold"))
                self.arrow:SetTextColor(Style.Color("gold"))
            end))
            Q.line = line
        end
        local opens = #quests > 0
        line.opens = opens
        line:EnableMouse(opens)
        line.arrow:SetText(opens and ARROW or "")
        line.rest:SetPoint("RIGHT", line.arrow, "LEFT", opens and -6 or 0, 0)
        local wide
        if not opens then
            line.count:SetText("")
            line.rest:SetText(d.raid and "No quests for this raid" or "No quests for this dungeon")
            wide = Q.Wide(line.rest, 0)
        else
            local c = Q.Count(d, quests)
            -- Beside the facts, and no wider than the open sheet covers, so none of it shows past the sheet's edge.
            local room = math.min(rightW - Q.Wide(meta, 0) - 24, guide.lineMax or rightW) - SPARE
            for drop = 0, 2 do
                local count, rest = Q.Words(c, drop)
                line.count:SetText(count)
                line.rest:SetText(" \194\183 " .. rest)
                wide = Q.Wide(line.count, 0) + Q.Wide(line.rest, 0) + 6 + Q.Wide(line.arrow, 0)
                if wide <= room then break end
            end
        end
        line:SetWidth(math.max(1, wide))
        line:Show()
    end

    -- The sheet's foot: the map-pin hint at its left, and where the quests come from at its right.
    function Q.Foot(sheet)
        if not Q.about then
            Q.hint = Style.Text(sheet.foot, 12, "muted")
            Q.hint:SetPoint("LEFT", 24, 0)
            Q.about = Style.About(sheet.foot, NOTE)
            Q.about:SetPoint("RIGHT", -24, 0)
            Q.about:Say("About these quests")
        end
        Q.hint:SetText(ns.DungeonQuestStarts and "Click a quest or a place for a map pin" or "")
        sheet:Foot(FOOT_H)
    end

    -- Fills the sheet with a dungeon's quests for you: "Quests · N" and the cross, the quests in plain words on
    -- the line under it, then the list. Returns the list's height, or nil with no quests (the sheet then closes).
    function Q.Fill(sheet, d, quests)
        if #quests == 0 then return nil end
        body, bodyW = sheet.body, sheet.bodyWidth
        sheet:Title("Quests", #quests)
        local _, words = Q.Words(Q.Count(d, quests), 0)
        sheet:Note(Capital(words))
        Q.Foot(sheet)
        return Q.Paint(quests, 0, d)
    end

    -- Paints the quests from `by` down the sheet's body, and returns where it ended.
    function Q.Paint(quests, by, d)
        local mine = UnitLevel("player") or 1
        local c = Q.Count(d, quests)
        local byId, finished, entries, opens, under, tops = c.byId, c.finished, c.entries, c.opens, c.under, c.tops

        local lines, heads, priors, cards, steps = 0, 0, 0, 0, 0
        local function Named(quest)
            local s = Starts.Get(quest)
            return (byId[quest] and byId[quest][2]) or (s and s[1] ~= "" and s[1]) or nil
        end
        -- What follows a quest and isn't one of this dungeon's, if anything.
        local function After(e)
            local after = Starts.Next(e.q[1])
            if after and not byId[after] and not under[e.q[1]] and not QuestDone(after) and Named(after) then return after end
        end
        -- A chain, in order: what leads up to the quest (back to the last
        -- one finished), the quest, what's under it, and what follows. Each
        -- is { id, name, s, own (one of this dungeon's), done }.
        local function Chain(e)
            local chain, lead, id = {}, {}, e.before
            while id and #lead < 12 and not entries[id] do
                lead[#lead + 1] = id
                if QuestDone(id) then break end
                local s = Starts.Get(id)
                id = s and s[8] or nil
            end
            for i = #lead, 1, -1 do
                if Named(lead[i]) then
                    chain[#chain + 1] = { id = lead[i], name = Named(lead[i]), s = Starts.Get(lead[i]), done = QuestDone(lead[i]) }
                end
            end
            local seen = {}
            local function Own(entry)
                if seen[entry] then return end
                seen[entry] = true
                chain[#chain + 1] = { id = entry.q[1], name = entry.q[2], s = entry.s, own = true, q = entry.q }
                for _, child in ipairs(under[entry.q[1]] or {}) do Own(child) end
                local after = After(entry)
                if after then chain[#chain + 1] = { id = after, name = Named(after), s = Starts.Get(after) } end
            end
            Own(e)
            -- A step in your quest log: what's before it is behind you,
            -- finished or never needed, so it's where the chain stands.
            local held
            for i, step in ipairs(chain) do
                if not step.done and QuestHeld(step.id) then held = i end
            end
            for i = 1, (held or 1) - 1 do chain[i].done = true end
            return chain
        end
        -- A run of three or more steps of one name, none of them the
        -- dungeon's own, is one line: "2-7  The True Masters, six parts",
        -- with the places it takes you through.
        local function Folded(chain, offset, here)
            offset = offset or 0
            local shown, i = {}, 1
            while i <= #chain do
                local j = i
                while not chain[i].own and chain[j + 1] and not chain[j + 1].own and chain[j + 1].name == chain[i].name do j = j + 1 end
                if j - i >= 2 then
                    local route, done = {}, 0
                    for k = i, j do
                        local zone, kind = Starts.Place(chain[k].s)
                        if kind == 1 and route[#route] ~= zone then route[#route + 1] = zone end
                        if chain[k].done then done = done + 1 end
                    end
                    if #route > 4 then route = { route[1], route[2], route[3], "…", route[#route] } end
                    local count = j - i + 1
                    shown[#shown + 1] = { number = ("%d–%d"):format(i + offset, j + offset), name = ("%s, %s parts"):format(chain[i].name, WORDS[count] or count),
                        who = table.concat(route, " → ") .. (done > 0 and done < count and ("  ·  %d done"):format(done) or ""),
                        done = done == count, first = chain[i + done] or chain[i] }
                else
                    j = i
                    shown[#shown + 1] = { number = tostring(i + offset), name = chain[i].name, who = Q.Giver(chain[i].s, true, here), done = chain[i].done,
                        own = chain[i].own, first = chain[i] }
                end
                i = j + 1
            end
            return shown
        end
        -- A block is what a card or a line shows: one of the dungeon's quests,
        -- or several whose chains share the steps that lead up to them
        -- (`lead`, with each one's own steps after it in `tails`).
        local function PaintCard(block, here)
            cards = cards + 1
            local c = Q.Card(cards)
            local e, count = block.list[1], 0
            local shown
            if block.tails then
                shown = Folded(block.lead, nil, here)
                for _, tail in ipairs(block.tails) do
                    for _, step in ipairs(Folded(tail, #block.lead, here)) do shown[#shown + 1] = step end
                    count = math.max(count, #block.lead + #tail)
                end
            else
                shown, count = Folded(block.chain, nil, here), #block.chain
            end
            local names = {}
            for i, entry in ipairs(block.list) do names[i] = entry.q[2] end
            c.title:SetText(#names <= 2 and table.concat(names, Style.Tint("muted") .. " and |r")
                or (names[1] .. Style.Tint("muted") .. (" and %d more"):format(#names - 1) .. "|r"))
            c.count:Say(count == 1 and "1 step" or ("%d-step chain"):format(count))
            c.opens:SetShown(#block.list > 1)
            if #block.list > 1 then c.opens:Say(("opens %d quests"):format(#block.list)) end
            -- Every step this dungeon's own: said once, in the heading.
            local every = true
            for _, step in ipairs(block.chain) do
                if not step.own then every = false end
            end

            -- The level, once for the card when its quests share one; else
            -- each quest's on its own step.
            local level, same = Q.Level(e.q, mine), true
            for _, entry in ipairs(block.list) do
                if Q.Level(entry.q, mine) ~= level then same = false end
            end
            c.level:SetText(same and level or "")
            -- The title is said whole: what's after it on its line (the count, what it opens or the mark, the
            -- level) gives way first, "every step" before the mark (whose tooltip says it).
            c.title:SetWidth(0)
            local room = bodyW - 8 - 14 - 6 - (c.count.wide or 0) - 8 - (#block.list > 1 and (c.opens.wide or 0) + 6 or 0)
                - (every and 18 + 10 or 0) - (same and Q.Wide(c.level, 60) + SPARE or 0)
            local words = every and Q.Wide(c.title, 0) + Q.Wide(c.every, 60) + 6 <= room
            c.own:SetShown(every)
            c.every:SetShown(words == true)
            Fit(c.title, math.max(40, room))
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 4, -by)
            c:Show()
            -- Who gives a step is said on the first of a run that share it.
            local lastWho
            local y, begun = by + 34, false
            for _, step in ipairs(shown) do
                steps = steps + 1
                local st = Q.Step(steps)
                local start = not step.done and not begun
                begun = begun or start
                st.quest = step.first.id
                st.spot = Starts.Spot(step.first.id, QuestDone)
                st.number:SetText(step.done and "" or step.number)
                st.tick:SetShown(step.done == true)
                local run = not step.done and step.number:find("–", 1, true) ~= nil
                st.badge:SetWidth(run and (Q.Wide(st.number, #step.number * 5) + 10) or 18)
                local shape, other = run and st.pill or st.disc, run and st.disc or st.pill
                for _, part in ipairs({ shape.line, shape.fill }) do part:Show() end
                for _, part in ipairs({ other.line, other.fill }) do part:Hide() end
                if step.done then shape:Paint("wordGreen", "wordGreen") elseif start then shape:Paint("gold", "gold") else shape:Paint("line", "lineStrong") end
                st.number:SetTextColor(Style.Color(start and "onGold" or "muted"))
                st.name:SetText(step.name)
                st.name:SetTextColor(Style.Color(start and "text" or "muted"))
                -- The step to do now: its mark, and "start here" until
                -- it's in your log.
                local held = false
                if start then
                    local q = step.first.q
                    held = QuestMark(st.mark, step.first.id, q and (q[4] or q[3]), mine)
                else
                    st.mark:Hide()
                end
                local tagged = start and not held
                st.start:SetShown(tagged)
                st.ownQuest = step.own == true
                st.own:SetShown(step.own == true and not every)
                st.own:ClearAllPoints()
                st.own:SetPoint("LEFT", tagged and st.start or (start and st.mark or st.name), "RIGHT", start and 6 or 8, 0)
                local own = not same and step.own and step.first.q or nil
                st.level:SetText(own and Q.Level(own, mine) or "")
                -- The name gives way to its marks and its level, on its line.
                local marks = (start and 22 or 0) + (tagged and (st.start.wide or 0) + 4 or 0)
                    + ((step.own and not every) and st.own.wide + 8 or 0) + (own and Q.Wide(st.level, 60) + SPARE or 0)
                Fit(st.name, math.max(40, bodyW - 8 - 48 - 8 - marks))
                local who = step.who
                if step.done then
                    who = ""
                elseif who == lastWho then
                    who = ""
                else
                    lastWho = who
                end
                st.who:SetText(who)
                local tall = who ~= "" and STEP_H or STEP_ONE
                st:SetHeight(tall)
                st:SetAlpha(step.done and 0.6 or 1)
                st:ClearAllPoints()
                st:SetPoint("TOPLEFT", 4, -y)
                st:Show()
                y = y + tall
            end
            c:SetHeight(y - by + 8)
            by = y + 8 + 8
        end
        -- A quest alone, on a row. Who gives it is said on the first of a
        -- run of rows that share them.
        local lineWho
        local function PaintLine(e)
            lines = lines + 1
            local row = Q.Line(lines)
            row.quest = e.q[1]
            row.spot = Starts.Spot(e.q[1], QuestDone)
            row.name:SetText(e.q[2])
            QuestMark(row.mark, e.q[1], e.q[4] or e.q[3], mine)
            local who = Q.Giver(e.s, false)
            local said = who == lineWho and "" or who
            row.who:SetText(said)
            lineWho = who
            row.level:SetText(Q.Level(e.q, mine))
            local tall = said ~= "" and LINE_H or LINE_ONE
            row:SetHeight(tall)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -by)
            row:Show()
            by = by + tall
        end

        -- What there is to pick up, as blocks. A chain's lead is its steps
        -- before the dungeon's own quest. Quests whose leads are the same
        -- steps, with one of them still to do, are one block: the lead
        -- once, then each quest's own steps.
        -- Returns the places they're filed under, in the order they're shown.
        local function Places()
            local blocks, shared = {}, {}
            for _, e in ipairs(tops) do
                local chain = Chain(e)
                local lead, tail, key, open = {}, {}, {}, false
                for _, step in ipairs(chain) do
                    if #tail == 0 and not step.own then
                        lead[#lead + 1] = step
                        key[#key + 1] = step.id
                        if not step.done then open = true end
                    else
                        tail[#tail + 1] = step
                    end
                end
                local id = open and table.concat(key, ",") or nil
                local block = id and shared[id]
                if block then
                    if not block.tails then block.lead, block.tails = lead, { block.tail } end
                    block.list[#block.list + 1] = e
                    block.tails[#block.tails + 1] = tail
                    for _, step in ipairs(tail) do block.chain[#block.chain + 1] = step end
                else
                    block = { list = { e }, chain = #chain > 1 and chain or nil, tail = tail }
                    if id then shared[id] = block end
                    blocks[#blocks + 1] = block
                end
            end
            -- A block is filed where its next step is: for a quest alone, where
            -- it starts; for a chain, where the first step still to do does.
            local places, order = {}, {}
            for _, block in ipairs(blocks) do
                local e = block.list[1]
                local name, kind = e.place, e.kind
                for _, step in ipairs(block.chain or {}) do
                    if not step.done then
                        if step.s then name, kind = Starts.Place(step.s) end
                        break
                    end
                end
                local place = places[name]
                if not place then
                    place = { name = name, kind = kind, blocks = {}, quests = 0 }
                    places[name] = place
                    order[#order + 1] = place
                end
                place.blocks[#place.blocks + 1] = block
                place.quests = place.quests + #block.list
            end
            -- Places, the ones with most to pick up first; inside the dungeon
            -- and the unknown last.
            table.sort(order, function(x, y)
                if x.kind ~= y.kind then return x.kind < y.kind end
                if x.quests ~= y.quests then return x.quests > y.quests end
                return x.name < y.name
            end)
            return order
        end
        for _, place in ipairs(Places()) do
            heads = heads + 1
            local h = Q.Head(heads)
            h.name:SetText(place.name)
            -- What's here: a quest alone is a line, a chain a card.
            local chains, spots = 0, {}
            for _, block in ipairs(place.blocks) do
                if block.chain then chains = chains + 1 end
                for _, e in ipairs(block.list) do
                    local spot = Starts.Spot(e.q[1], QuestDone)
                    if spot then spots[#spots + 1] = spot end
                end
            end
            -- A chain is counted as a chain, with its steps, not as a quest beside it.
            local alone, steps = place.quests, 0
            for _, block in ipairs(place.blocks) do
                if block.chain then
                    alone = alone - #block.list
                    steps = steps + #block.chain
                end
            end
            local count = alone > 0 and ("%d quest%s"):format(alone, alone == 1 and "" or "s") or ""
            if chains > 0 then
                count = count .. (count ~= "" and "  ·  " or "") .. ("%d chain%s, %d step%s"):format(chains, chains == 1 and "" or "s", steps, steps == 1 and "" or "s")
            end
            h.count:SetText(count)
            h.stops = Starts.Stops(spots)
            -- A different place under this bar starts again at its first stop.
            if h.place ~= place.name then h.place, h.at = place.name, nil end
            h.link:SetShown(#h.stops > 0)
            h.link:SetText(#h.stops > 1 and ("show on map · %d stops"):format(#h.stops) or "show on map")
            Q.HeadFit(h)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -by)
            h:Show()
            by = by + 36
            lineWho = nil
            for _, block in ipairs(place.blocks) do
                if block.chain then
                    PaintCard(block, place.name)
                    lineWho = nil
                else
                    PaintLine(block.list[1])
                end
            end
            by = by + 8
        end
        -- Finished, and opening nothing still to do: last.
        local closed = {}
        for _, q in ipairs(finished) do
            if not opens[q[1]] then closed[#closed + 1] = q end
        end
        if #closed > 0 then
            heads = heads + 1
            local h = Q.Head(heads)
            h.name:SetText("Done")
            h.count:SetText(("%d quest%s, with nothing after %s"):format(#closed, #closed == 1 and "" or "s", #closed == 1 and "it" or "them"))
            h.stops, h.place, h.at = nil, nil, nil
            h.link:Hide()
            Q.HeadFit(h)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -by)
            h:Show()
            by = by + 36
            for _, q in ipairs(closed) do
                priors = priors + 1
                local l = Q.Prior(priors)
                l.name:SetText(q[2])
                l:ClearAllPoints()
                l:SetPoint("TOPLEFT", 0, -by)
                l:Show()
                by = by + 21
            end
            by = by + 8
        end
        Q.HideFrom(lines, heads, priors, cards, steps)
        return math.max(1, by - 8)
    end
    return Q
end
