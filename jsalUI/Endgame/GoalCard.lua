-- The Endgame page's YOUR GOAL AT 60 card, below level 60, two columns wide with a gold edge: your set's name,
-- one sentence on how far the first piece is, FROM HERE TO 60 (the line from your level to 60, with how many
-- pieces open at each level that has any), then the next three pieces by level, each with where it comes from,
-- and a link to all of them in the Gear plan. Each piece's picture and name carry the item's tooltip; a click
-- on one goes where it's got (Go, below). The facts are GoalFacts.lua's.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

local PAD, ROW, NEXT = 16, 46, 3      -- a piece's line is ROW tall; the card names the NEXT pieces by level

local function Hex(q)
    return "|cff" .. Style.Quality(q or 1)
end

-- Where a piece goes on a click, worked out only then: a dungeon's piece to the Dungeon guide at its boss; a
-- crafted one to Guild crafts, as the Gear plan's "Order from your guild", but not one that binds when made
-- (Goal.From's `bound`): only you can make yours, and Guild crafts won't take an order for it; a quest's to the
-- guide's Quests tab when the quest's place is a dungeon with quests in the guide; else the Gear plan's At 60
-- on its slot (a vendor's too: where a vendor of gear stands isn't in jsal.ui's data; and that bound craft,
-- whose source there says whose it is). Returns the kind, then the dungeon, the
-- boss's name and its encounter (known when the drop is in the guide's own loot lists).
local function Target(p)
    local from = p.from or {}
    if from.kind == "run" then
        local run = from.runs and from.runs[1]
        if run and run.dungeon then return "guide", run.dungeon, run.boss, run.encounter end
    elseif from.kind == "crafted" then
        if not from.bound then return "crafts" end
    elseif from.kind == "quest" then
        local place = p.e and p.e.place
        for _, d in ipairs(ns.DungeonData or {}) do
            if d.name == place and ns.DungeonQuests and ns.DungeonQuests[d.id] then return "quests", d end
        end
    end
    return "gear"
end
local GOES = { guide = "Click for the Dungeon guide", quests = "Click for its quests in the Dungeon guide",
               crafts = "Click for Guild crafts", gear = "Click for the Gear plan" }

-- The boss of the dungeon's guide a piece drops from: by its encounter, else by either of its names (an
-- encounter's and the boss's own can differ), else by a name that begins the other (Wowhead's "Kirtonos the
-- Herald" is the guide's "Kirtonos"). Its place in the dungeon's list, or nil.
local function BossOf(d, boss, encounter)
    local function Named(b, whole)
        for i = 2, 3 do
            local n = b[i]
            if n and (n == boss or (not whole and #n >= 5 and #boss >= 5
                and (boss:sub(1, #n) == n or n:sub(1, #boss) == boss))) then return true end
        end
    end
    local found
    for _, whole in ipairs({ true, false }) do
        for k, b in ipairs((boss or encounter) and d.bosses or {}) do
            if not found and ((encounter and b[1] == encounter) or (boss and Named(b, whole))) then found = k end
        end
    end
    return found
end

-- What the guide is asked to say for a piece dropped by a creature of the dungeon that isn't one of its bosses
-- (`boss` is the creature's name, nil when any creature there drops it): the bosses' tab says so above its
-- cards. Nil for a boss's piece, which the guide shows on the boss's card. `p` has the item's `id` and its
-- quality, as `quality` or in its entry `e`.
local function Why(p, d, boss, encounter)
    if encounter or BossOf(d, boss, encounter) then return nil end
    return { dungeon = d, item = p.id, quality = p.quality or (p.e and tonumber(p.e.quality)), creature = boss }
end
ns.EndgameGoalWhy = Why

local function Go(p)
    local kind, d, boss, encounter = Target(p)
    if (kind == "guide" or kind == "quests") and ns.Dungeons then
        ns.Dungeons.want = d
        if kind == "quests" then ns.Dungeons.wantTab = "quests" end
        -- The boss asked for, and the piece, to be lit on its card.
        local found = BossOf(d, boss, encounter)
        if found then
            ns.Dungeons.wantBoss, ns.Dungeons.wantItem = found, p.id
        elseif kind == "guide" and Why(p, d, boss, encounter) then
            ns.Dungeons.wantTab = "bosses"
            ns.Dungeons.wantFrom = Why(p, d, boss, encounter)
        end
        Window.Open("dungeons")
    elseif kind == "crafts" then
        Window.Open("guildcrafts")
    else
        if ns.Gear then ns.Gear.openAt60 = p.equip or true end
        Window.Open("gear")
    end
end
ns.EndgameGoalGo, ns.EndgameGoalTarget = Go, Target

-- A small item picture in a thin frame of its quality's colour, with the item's tooltip.
local function Pic(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.edges = Style.Lined(f, "lineStrong", "window")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f:EnableMouse(true)
    f:SetScript("OnEnter", Guard(function(self)
        if not self.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        if self.piece then GameTooltip:AddLine(GOES[Target(self.piece)], Style.Color("muted")) end
        GameTooltip:Show()
    end))
    f:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    -- A piece's picture goes where its line does.
    f:SetScript("OnMouseUp", Guard(function(self, button)
        if self.piece and (button == nil or button == "LeftButton") then Go(self.piece) end
    end))
    function f:Item(id, q, piece)
        self.item, self.piece = id, piece
        self.icon:SetTexture(Compat.ItemIcon(id))
        local hex = Style.Quality(q or 1)
        local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
        for _, edge in ipairs(self.edges) do
            if edge.SetColorTexture then edge:SetColorTexture(r, g, b) end
        end
    end
    return f
end

local function Caps(parent, words)
    local t = Style.Text(parent, 11, "muted", nil, true)
    t:SetText(words)
    return t
end

-- Gold words that light up under the pointer; `side` is the side they're pinned by.
local function Link(parent, side, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, 13, "gold", nil, true)
    b.text:SetPoint(side)
    function b:Say(words)
        self.text:SetText(words)
        self:SetSize(Style.Wide(self.text, #words * 7), 20)
    end
    b:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("text")) end))
    b:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    b:SetScript("OnClick", Guard(onClick))
    return b
end

-- The Gear plan, on its At 60 tab.
local function OpenPlan()
    if ns.Gear then ns.Gear.openAt60 = true end
    Window.Open("gear")
end

-- The card, `width` wide. Paint(level) fills it and returns its height.
function ns.EndgameGoal(parent, width)
    local F = ns.EndgameGoalFacts
    local card = CreateFrame("Frame", nil, parent)
    card:SetWidth(width)
    Style.Box(card, 6, "well", "cardLine")
    if Style.Edge then Style.Edge(card, 6, "gold") end
    local inner = width - 2 * PAD

    local title = Style.Text(card, 12, "gold", nil, true)
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetText("YOUR GOAL AT 60")
    local open = Link(card, "RIGHT", OpenPlan)
    open:Say("Open Gear plan")
    open:SetPoint("TOPRIGHT", -PAD, -10)

    local name = Style.Text(card, 18, "text", nil, true)
    name:SetPoint("TOPLEFT", PAD, -42)
    name:SetWordWrap(false)
    local about = Style.Text(card, 12, "muted")
    about:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 10, 2)
    local sentence = Style.Text(card, 13, "text")
    sentence:SetWidth(inner)
    sentence:SetJustifyH("LEFT")
    local stripHead = Caps(card, "FROM HERE TO 60")
    local stripNote = Style.Text(card, 11, "muted")
    stripNote:SetPoint("LEFT", stripHead, "RIGHT", 16, 0)
    stripNote:SetText("how many pieces open at each level")
    local track = card:CreateTexture(nil, "ARTWORK")
    track:SetColorTexture(Style.Color("line"))
    track:SetHeight(4)
    local you = card:CreateTexture(nil, "OVERLAY")
    you:SetColorTexture(Style.Color("gold"))
    you:SetSize(8, 8)
    local rule = card:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(Style.Color("line"))
    rule:SetHeight(1)
    local nextHead = Caps(card, "")
    local all = Link(card, "LEFT", OpenPlan)
    local empty = Style.Text(card, 13, "muted")
    empty:SetWidth(inner)
    empty:SetJustifyH("LEFT")

    local ticks, labels, counts, rows = {}, {}, {}, {}
    local function Tick(i)
        if not ticks[i] then
            local t = card:CreateTexture(nil, "ARTWORK")
            t:SetColorTexture(Style.Color("lineStrong"))
            t:SetSize(1, 8)
            ticks[i] = t
        end
        return ticks[i]
    end
    local function Label(i)
        if not labels[i] then
            local t = Style.Text(card, 12, "muted")
            t:SetJustifyH("CENTER")
            labels[i] = t
        end
        return labels[i]
    end
    local function Count(i)
        if not counts[i] then
            local t = Style.Text(card, 12, "gold", nil, true)
            t:SetJustifyH("CENTER")
            counts[i] = t
        end
        return counts[i]
    end
    -- A piece's line: its picture, its name in its quality's colour with where it comes from under it, and the
    -- level it needs at the right. The item's tooltip on hover; a click goes where it's got (Go).
    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Button", nil, card)
        r:SetSize(inner, ROW)
        r.pic = Pic(r, 26)
        r.pic:SetPoint("TOPLEFT", 0, -4)
        r.level = Style.Text(r, 12, "text")
        r.level:SetPoint("TOPRIGHT", 0, -10)
        r.level:SetJustifyH("RIGHT")
        r.name = Style.Text(r, 13, "text")
        r.name:SetPoint("TOPLEFT", 36, -3)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.where = Style.Text(r, 12, "muted")
        r.where:SetPoint("TOPLEFT", 36, -22)
        r.where:SetJustifyH("LEFT")
        r.where:SetWordWrap(false)
        r.line = r:CreateTexture(nil, "ARTWORK")
        r.line:SetColorTexture(Style.Color("line"))
        r.line:SetPoint("TOPLEFT", 0, 4)
        r.line:SetPoint("TOPRIGHT", 0, 4)
        r.line:SetHeight(1)
        r:SetScript("OnEnter", Guard(function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.item)
            if self.how then GameTooltip:AddLine(self.how, Style.Color("text")) end
            if self.piece then GameTooltip:AddLine(GOES[Target(self.piece)], Style.Color("muted")) end
            GameTooltip:Show()
        end))
        r:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        r:SetScript("OnClick", Guard(function(self) if self.piece then Go(self.piece) end end))
        -- Lit faintly under the pointer, as the addon's rows are.
        Style.Hover(r)
        rows[i] = r
        return r
    end

    -- FROM HERE TO 60: the line from your level to 60, a tick at each level a piece needs, your level, every
    -- fourth and 60 named under it, and over each level that has any, how many pieces open there.
    local function PaintStrip(g, level, top)
        stripHead:ClearAllPoints()
        stripHead:SetPoint("TOPLEFT", PAD, -top)
        local countY, trackY = top + 22, top + 40
        track:ClearAllPoints()
        track:SetPoint("TOPLEFT", PAD, -trackY)
        track:SetPoint("TOPRIGHT", -PAD, -trackY)
        local from = math.min(level, F.CAP - 1)
        you:ClearAllPoints()
        you:SetPoint("CENTER", card, "TOPLEFT", PAD + F.LevelX(from, level, inner), -(trackY + 2))
        local at, named = F.Counts(g.pieces, level), {}
        named[from], named[F.CAP] = true, true
        for l = from + 1, F.CAP - 1 do
            if l % 4 == 0 and l - from >= 2 and F.CAP - l >= 2 then named[l] = true end
        end
        local n, k, c = 0, 0, 0
        for l = from, F.CAP do
            local x = PAD + F.LevelX(l, level, inner)
            if at[l] or named[l] then
                n = n + 1
                local t = Tick(n)
                t:ClearAllPoints()
                t:SetPoint("TOP", card, "TOPLEFT", x, -(trackY - 2))
                t:Show()
            end
            if named[l] then
                k = k + 1
                local t = Label(k)
                t:SetText(l)
                t:SetTextColor(Style.Color(l == from and "gold" or "muted"))
                t:ClearAllPoints()
                t:SetPoint("TOP", card, "TOPLEFT", x, -(trackY + 12))
                t:Show()
            end
            if at[l] then
                c = c + 1
                local t = Count(c)
                t:SetText(at[l])
                t:ClearAllPoints()
                t:SetPoint("TOP", card, "TOPLEFT", x, -countY)
                t:Show()
            end
        end
        for i = n + 1, #ticks do ticks[i]:Hide() end
        for i = k + 1, #labels do labels[i]:Hide() end
        for i = c + 1, #counts do counts[i]:Hide() end
        track:Show() you:Show() stripHead:Show() stripNote:Show()
        return trackY + 32
    end

    -- The next pieces by level, then "All 17 in the Gear plan ›". Returns where it ends.
    local function PaintNext(g, level, top)
        local list, now = F.Next(g, level, NEXT)
        local head
        if now > #list then
            head = ("%d OF THE %d YOU CAN GET NOW"):format(#list, now)
        elseif #list < NEXT then
            head = #list == 1 and "THE LAST ONE" or ("THE LAST %d"):format(#list)
        else
            head = ("THE NEXT %d, BY LEVEL"):format(#list)
        end
        nextHead:SetText(head)
        nextHead:ClearAllPoints()
        nextHead:SetPoint("TOPLEFT", PAD, -top)
        nextHead:Show()
        local y = top + 24
        for i, p in ipairs(list) do
            local r = Row(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
            r.item, r.how, r.piece = p.id, p.how, p
            r.pic:Item(p.id, p.quality, p)
            r.level:SetText(p.unknown and "level not known" or (p.req > 0 and ("level %d"):format(p.req) or "any level"))
            local room = inner - 36 - Style.Wide(r.level, 90) - 12
            r.name:SetWidth(room)
            r.name:SetText(Hex(p.quality) .. (ns.EndgameItemName(p.id) or "...") .. "|r")
            r.where:SetWidth(room)
            r.where:SetText(F.Where(p))
            r.line:SetShown(i > 1)
            r:Show()
            y = y + ROW
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        all:Say(("All %d in the Gear plan ›"):format(g.chosen or g.of or #g.pieces))
        all:ClearAllPoints()
        all:SetPoint("TOPLEFT", PAD, -(y + 4))
        all:Show()
        return y + 24
    end

    local function HideAll()
        for _, r in ipairs({ stripHead, stripNote, track, you, rule, nextHead, all }) do r:Hide() end
        for _, list in ipairs({ ticks, labels, counts, rows }) do
            for _, t in ipairs(list) do t:Hide() end
        end
    end

    function card.Paint(level)
        local Goal = ns.GearGoal
        local ok, s = pcall(function() return Goal and Goal.running and Goal.Summary and Goal.Summary() end)
        if not ok then ns.Report(s) end
        card.facts = nil
        if not (ok and s) then
            HideAll()
            name:SetText("") about:SetText("") sentence:SetText("")
            empty:ClearAllPoints()
            empty:SetPoint("TOPLEFT", PAD, -44)
            empty:SetText(not (Goal and Goal.running) and "The gear goal for 60 is switched off in Settings."
                or "WoWSims has no pre-raid set for your talent tree yet: make one of your own in the Gear plan.")
            empty:Show()
            card:SetHeight(96)
            return 96
        end
        empty:Hide()
        local g = F.Read(s)
        card.facts = g
        name:SetText(g.own and (g.name or "Your set") or ("WoWSims' " .. (g.name or "") .. " set"))
        if g.open > 0 then
            about:SetText(("before raids · %d piece%s chosen, %d slot%s empty"):format(g.chosen, g.chosen == 1 and "" or "s",
                g.open, g.open == 1 and "" or "s"))
        else
            about:SetText(("before raids · %d piece%s"):format(g.of, g.of == 1 and "" or "s"))
        end
        sentence:SetText(F.Sentence(g, level, function(id, words)
            local p
            for _, q in ipairs(g.pieces) do if q.id == id then p = q end end
            return Hex(p and p.quality) .. words .. "|r"
        end))
        sentence:ClearAllPoints()
        sentence:SetPoint("TOPLEFT", PAD, -72)
        local plain = (sentence:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local y = 72 + math.max(1, math.ceil(#plain * 6.6 / inner)) * 18 + 12
        if #g.pieces == 0 then
            HideAll()
            card:SetHeight(y + 4)
            return y + 4
        end
        y = PaintStrip(g, level, y)
        rule:ClearAllPoints()
        rule:SetPoint("TOPLEFT", PAD, -y)
        rule:SetPoint("TOPRIGHT", -PAD, -y)
        rule:Show()
        y = PaintNext(g, level, y + 14) + 12
        card:SetHeight(y)
        return y
    end
    return card
end
