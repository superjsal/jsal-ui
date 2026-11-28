-- The Endgame page's YOUR GOAL AT 60 card, below level 60, two columns wide with a gold edge: your set's name
-- with how many of its pieces you wear, one sentence on how far the first piece is, FROM HERE TO 60 (the line
-- from your level's gold dot to 60, a gold bar over each level that has pieces, as tall as how many, the count
-- over it), then the next three pieces by level, a line each with where it comes from, and a link to all of them
-- in the Gear plan. Under it, where the goal comes from in three cards across (EndgameSources): DUNGEONS,
-- VENDORS, QUESTS AND CRAFTERS. Each piece's picture and name carry the item's tooltip; a click on one goes where
-- it's got (Go, below). The facts are GoalFacts.lua's.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

local PAD, ROW, NEXT = 16, 28, 3      -- a piece's line is ROW tall; the card names the NEXT pieces by level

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

-- A piece's own lines on its item's tooltip go in jsal.ui's section at the tooltip's foot (Style.ItemLines), last:
-- under the "jsal.ui" heading and the Gear plan's "+N% better than equipped" where there is one, the piece's boss
-- (its craft, its quest) and where a click goes. So every piece's tooltip ends alike, whether or not another part
-- has a line for the item, and the game building the tooltip again keeps them. `tips` holds the frames that show
-- one, each with the piece it shows as `piece`.
local tips, tipsHooked = setmetatable({}, { __mode = "k" }), false
local function PieceLines(lines, id, tooltip)
    local owner = tooltip and tooltip.GetOwner and tooltip:GetOwner()
    local p = owner and tips[owner] and owner.piece
    if not (p and p.id == id) then return end
    if p.how then lines:AddLine(p.how, Style.Color("text")) end
    lines:AddLine(GOES[Target(p)], Style.Color("muted"))
end
local function PieceTip(frame)
    tips[frame] = true
    if not tipsHooked and Style.ItemLines then
        tipsHooked = true
        Style.ItemLines(9, PieceLines)
    end
end
ns.EndgameGoalTip = PieceTip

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
        GameTooltip:Show()
    end))
    f:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    PieceTip(f)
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
ns.EndgameGoalPic = Pic

local function Caps(parent, words)
    local t = Style.Text(parent, 11, "muted", nil, true)
    t:SetText(words)
    return t
end

-- Gold words that light up under the pointer; `side` is the side they're pinned by, `size` theirs (13).
local function Link(parent, side, onClick, size)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, size or 13, "gold", nil, true)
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
-- A text's whole width, as it would be with room enough: the game's own measure, else a guess from its letters;
-- a little over either, as the game's letters run a few percent wider than a guess or the sim's.
local function Whole(t, perLetter)
    local w = t.GetUnboundedStringWidth and t:GetUnboundedStringWidth()
    if not (type(w) == "number" and w > 0) then
        local plain = (t:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        w = Style.Wide(t, #plain * perLetter)
    end
    return w * 1.05 + 2
end
ns.EndgameWhole = Whole

-- The bar chart's levels named under the line: yours, 60, and every sixth from yours that keeps clear of 60
-- (never two labels on one line). `x(l)` is where a level stands.
local function Labelled(from, cap, x)
    local named = { [from] = true, [cap] = true }
    for l = from + 6, cap - 1, 6 do
        if x(cap) - x(l) >= 26 then named[l] = true end
    end
    return named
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
    local track = card:CreateTexture(nil, "ARTWORK")
    track:SetColorTexture(Style.Color("cardLine"))
    track:SetHeight(3)
    local you = Style.Dot(card, 11, "OVERLAY")
    you:Paint("gold")
    local rule = card:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(Style.Color("line"))
    rule:SetHeight(1)
    local nextHead = Caps(card, "")
    local all = Link(card, "RIGHT", OpenPlan, 12)
    local empty = Style.Text(card, 13, "muted")
    empty:SetWidth(inner)
    empty:SetJustifyH("LEFT")

    local bars, labels, counts, rows = {}, {}, {}, {}
    card.bars = bars
    local function Bar(i)
        if not bars[i] then
            local t = card:CreateTexture(nil, "ARTWORK")
            t:SetColorTexture(Style.Color("gold"))
            t:SetWidth(10)
            bars[i] = t
        end
        return bars[i]
    end
    local function Label(i)
        if not labels[i] then
            local t = Style.Text(card, 11, "muted")
            t:SetJustifyH("CENTER")
            labels[i] = t
        end
        return labels[i]
    end
    local function Count(i)
        if not counts[i] then
            local t = Style.Text(card, 11, "gold", nil, true)
            t:SetJustifyH("CENTER")
            counts[i] = t
        end
        return counts[i]
    end
    -- A piece's line: its picture, its name in its quality's colour, "<Slot> · <where>" muted beside it, and the
    -- level it needs at the right. The item's tooltip on hover; a click goes where it's got (Go).
    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Button", nil, card)
        r:SetSize(inner, ROW)
        r.pic = Pic(r, 22)
        r.pic:SetPoint("LEFT", 0, 0)
        r.level = Style.Text(r, 12, "text")
        r.level:SetPoint("RIGHT", 0, 0)
        r.level:SetJustifyH("RIGHT")
        r.name = Style.Text(r, 13, "text")
        r.name:SetPoint("LEFT", 30, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.where = Style.Text(r, 12, "muted")
        r.where:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
        r.where:SetJustifyH("LEFT")
        r.where:SetWordWrap(false)
        r:SetScript("OnEnter", Guard(function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.item)
            GameTooltip:Show()
        end))
        r:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        PieceTip(r)
        r:SetScript("OnClick", Guard(function(self) if self.piece then Go(self.piece) end end))
        -- Lit faintly under the pointer, as the addon's rows are.
        Style.Hover(r)
        rows[i] = r
        return r
    end

    -- FROM HERE TO 60: the line from your level (a gold dot) to 60, over each level that has pieces a gold bar as
    -- tall as how many (the count in gold over it), yours, every sixth from it and 60 named under the line.
    -- A bar is 10 a piece, less where the most at one level would make the chart taller than 50.
    local function PaintStrip(g, level, top)
        local at = F.Counts(g.pieces, level)
        local most = 1
        for _, n in pairs(at) do most = math.max(most, n) end
        local unit = math.max(2, math.min(10, math.floor(50 / most)))
        local trackY = top + 16 + unit * most + 2
        track:ClearAllPoints()
        track:SetPoint("TOPLEFT", PAD, -trackY)
        track:SetPoint("TOPRIGHT", -PAD, -trackY)
        local from = math.min(level, F.CAP - 1)
        local function X(l) return PAD + F.LevelX(l, level, inner) end
        you:ClearAllPoints()
        you:SetPoint("CENTER", card, "TOPLEFT", X(from), -(trackY + 1.5))
        local named = Labelled(from, F.CAP, X)
        local k, c = 0, 0
        for l = from, F.CAP do
            local x = X(l)
            if named[l] then
                k = k + 1
                local t = Label(k)
                t:SetText(l)
                t:ClearAllPoints()
                t:SetPoint("TOP", card, "TOPLEFT", x, -(trackY + 10))
                t:Show()
            end
            if at[l] then
                c = c + 1
                local b, t = Bar(c), Count(c)
                b.level, b.count = l, at[l]
                b:SetHeight(at[l] * unit)
                b:ClearAllPoints()
                b:SetPoint("BOTTOM", card, "TOPLEFT", x, -(trackY - 1))
                b:Show()
                t:SetText(at[l])
                t.level = l
                t:ClearAllPoints()
                t:SetPoint("BOTTOM", card, "TOPLEFT", x, -(trackY - 1 - at[l] * unit - 3))
                t:Show()
            end
        end
        for i = k + 1, #labels do labels[i]:Hide() end
        for i = c + 1, #bars do bars[i]:Hide() counts[i]:Hide() end
        track:Show() you:Show()
        return trackY + 30
    end

    -- A line's name and its where in the room left of its level: the where beside the name while both fit whole,
    -- else left out, and then the name cut by the game where it's longer than the room.
    local function Fit(r, room)
        r.name:SetWidth(room)
        local nameW = math.min(room, Whole(r.name, 7))
        local whereW = Whole(r.where, 6.2)
        if nameW + 8 + whereW <= room then
            r.name:SetWidth(nameW + 2)
            r.where:SetWidth(whereW + 2)
            r.where:Show()
        else
            r.where:Hide()
        end
    end

    -- The next pieces by level under "THE NEXT 3", with "All 17 in the Gear plan ›" at that heading's right.
    -- Returns where it ends.
    local function PaintNext(g, level, top)
        local list, now = F.Next(g, level, NEXT)
        local head
        if now > #list then
            head = ("%d OF THE %d YOU CAN GET NOW"):format(#list, now)
        elseif #list < NEXT then
            head = #list == 1 and "THE LAST ONE" or ("THE LAST %d"):format(#list)
        else
            head = ("THE NEXT %d"):format(#list)
        end
        nextHead:SetText(head)
        nextHead:ClearAllPoints()
        nextHead:SetPoint("TOPLEFT", PAD, -top)
        nextHead:Show()
        all:Say(("All %d in the Gear plan ›"):format(g.chosen or g.of or #g.pieces))
        all:ClearAllPoints()
        all:SetPoint("TOPRIGHT", -PAD, -(top - 4))
        all:Show()
        local y = top + 20
        for i, p in ipairs(list) do
            local r = Row(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
            r.item, r.piece = p.id, p
            r.pic:Item(p.id, p.quality, p)
            r.level:SetText(F.LevelWords(p))
            r.name:SetText(Hex(p.quality) .. (ns.EndgameItemName(p.id) or "...") .. "|r")
            r.where:SetText((p.label and (p.label .. " · ") or "") .. F.Short(p))
            Fit(r, inner - 30 - Style.Wide(r.level, 60) - 12)
            r:Show()
            y = y + ROW
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        return y
    end

    local function HideAll()
        for _, r in ipairs({ track, you, rule, nextHead, all }) do r:Hide() end
        for _, list in ipairs({ bars, labels, counts, rows }) do
            for _, t in ipairs(list) do t:Hide() end
        end
    end

    function card.Paint(level)
        local Goal = ns.GearGoal
        local ok, s = pcall(function() return Goal and Goal.running and Goal.Summary and Goal.Summary() end)
        if not ok then ns.Report(s) end
        card.facts, card.summary = nil, nil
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
        card.facts, card.summary = g, s
        name:SetText(g.own and (g.name or "Your set") or ("WoWSims' " .. (g.name or "") .. " set"))
        if g.open > 0 then
            about:SetText(("before raids · %d piece%s chosen, %d slot%s empty"):format(g.chosen, g.chosen == 1 and "" or "s",
                g.open, g.open == 1 and "" or "s"))
        else
            about:SetText(("before raids · %d of %d worn"):format(g.at, g.of))
        end
        sentence:SetText(F.Sentence(g, level, function(id, words)
            local p
            for _, q in ipairs(g.pieces) do if q.id == id then p = q end end
            return Hex(p and p.quality) .. words .. "|r"
        end))
        sentence:ClearAllPoints()
        sentence:SetPoint("TOPLEFT", PAD, -72)
        local plain = (sentence:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local y = 72 + math.max(1, math.ceil(#plain * 6.6 / inner)) * 18 + 6
        if #g.pieces == 0 then
            HideAll()
            card:SetHeight(y + 10)
            return y + 10
        end
        y = PaintStrip(g, level, y)
        rule:ClearAllPoints()
        rule:SetPoint("TOPLEFT", PAD, -y)
        rule:SetPoint("TOPRIGHT", -PAD, -y)
        rule:Show()
        y = PaintNext(g, level, y + 12) + 10
        card:SetHeight(y)
        return y
    end
    return card
end

---------------------------------------------------------------------------
-- Where the goal comes from: DUNGEONS, VENDORS, QUESTS AND CRAFTERS, a card each across the page.
---------------------------------------------------------------------------
local MOST_RUNS, FLOW_LINES, LINE = 6, 3, 18   -- a card's dungeon lines; a muted line's rows, LINE apart
-- The room after a name in a muted line, after one crafted piece before the next, and after a group of names
-- (Quests, Drops, PvP) before the next group's heading: each piece and each group reads apart from the next.
local NAME_GAP, ITEM_GAP, GROUP_GAP = 6, 10, 16

-- A name in a muted line: the item's tooltip on hover and lit, a click goes where it's got (Go).
local function NameButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, 13, "muted")
    b.text:SetPoint("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnEnter", Guard(function(self)
        -- A muted name lights up; one in its quality's colour keeps it.
        if not self.rgb then self.text:SetTextColor(Style.Color("text")) end
        if not self.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end))
    PieceTip(b)
    b:SetScript("OnLeave", Guard(function(self)
        if not self.rgb then self.text:SetTextColor(Style.Color("muted")) end
        GameTooltip:Hide()
    end))
    b:SetScript("OnClick", Guard(function(self) if self.piece then Go(self.piece) end end))
    return b
end

-- One card, its parts kept and handed out again each paint: Take(kind, make) gives the next of a kind.
local function SourceCard(parent, words, link)
    local card = CreateFrame("Frame", nil, parent)
    Style.Box(card, 6, "well", "cardLine")
    card.title = Style.Text(card, 12, "gold", nil, true)
    card.title:SetPoint("TOPLEFT", PAD, -14)
    card.words = words
    if link then
        card.link = Link(card, "RIGHT", link.go, 12)
        card.link:Say(link.words)
        card.link:SetPoint("TOPRIGHT", -PAD, -10)
    end
    local kept, used = {}, {}
    function card.Take(kind, make)
        kept[kind] = kept[kind] or {}
        used[kind] = (used[kind] or 0) + 1
        local list = kept[kind]
        if not list[used[kind]] then list[used[kind]] = make() end
        local f = list[used[kind]]
        f:ClearAllPoints()
        f:Show()
        return f
    end
    function card.Start(count)
        for _, list in pairs(kept) do
            for _, f in ipairs(list) do f:Hide() end
        end
        for kind in pairs(used) do used[kind] = nil end
        card.title:SetText(("%s · %d PIECE%s"):format(words, count, count == 1 and "" or "S"))
    end
    return card
end

-- The page's three cards under the goal. Paint(s, g, x, y, width) lays out those that have pieces side by side
-- in `width` from (x, y), as tall as the tallest, and returns their height (0 with none).
function ns.EndgameSources(parent, gap)
    local F = ns.EndgameGoalFacts
    local runs = SourceCard(parent, "DUNGEONS", { words = "Open Dungeons", go = function() Window.Open("dungeons") end })
    local vendors = SourceCard(parent, "VENDORS")
    local others = SourceCard(parent, "QUESTS AND CRAFTERS")
    local out = { runs = runs, vendors = vendors, others = others }

    local function Words(card, size, colorKey, bold)
        return card.Take("words" .. size .. colorKey .. tostring(bold), function()
            local t = Style.Text(card, size, colorKey, nil, bold)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            return t
        end)
    end
    local function Name(card)
        return card.Take("name", function() return NameButton(card) end)
    end
    -- A name's button for piece `p`: muted, or with `quality` in its quality's colour (set as the text's own
    -- colour, not in its words, so a button used again for a muted name has no colour left over).
    local function Named(card, p, quality)
        local b = Name(card)
        b.item, b.piece, b.rgb = p.id, p, nil
        if quality then
            local hex = Style.Quality(p.quality or 1)
            b.rgb = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
            b.text:SetTextColor(b.rgb[1], b.rgb[2], b.rgb[3])
        else
            b.text:SetTextColor(Style.Color("muted"))
        end
        return b
    end

    -- Pieces' names as one muted line under a heading, wrapping, at most FLOW_LINES rows: those that don't fit end
    -- it as "and N more". Returns where it ends.
    local function Flow(card, inner, list, top)
        local x, row, shown, placed = 0, 0, 0, {}
        -- Where a word `w` wide goes next: on this row, else the next while there's one; nil with no room.
        local function Spot(w)
            if x > 0 and x + w > inner then
                if row + 1 >= FLOW_LINES then return nil end
                return 0, row + 1
            end
            return x, row
        end
        for i, p in ipairs(list) do
            local b = Named(card, p)
            b.text:SetText((ns.EndgameItemName(p.id) or "...") .. (i < #list and "," or ""))
            local w = math.min(inner, Whole(b.text, 6.6))
            local bx, brow = Spot(w)
            if not bx then
                b:Hide()
                break
            end
            b.text:SetWidth(w + 1)
            b:SetSize(w + 1, LINE)
            b:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + bx, -(top + brow * LINE))
            placed[#placed + 1] = { b = b, x = bx, row = brow }
            x, row, shown = bx + w + 1 + NAME_GAP, brow, i
        end
        if shown < #list then
            local more = Words(card, 13, "muted")
            more:SetText(("and %d more"):format(#list - shown))
            local mx, mrow = Spot(Whole(more, 6.6))
            -- No room for it: the names give their places, the last first, until it fits whole in the card.
            while not mx and #placed > 0 do
                local last = table.remove(placed)
                last.b:Hide()
                shown = shown - 1
                more:SetText(("and %d more"):format(#list - shown))
                if last.x + Whole(more, 6.6) <= inner then mx, mrow = last.x, last.row end
            end
            if mx then
                more:SetPoint("TOPLEFT", PAD + mx, -(top + mrow * LINE))
                row = mrow
            else
                more:Hide()
            end
        end
        return top + (row + 1) * LINE
    end

    local function Head(card, words, top)
        local t = Words(card, 13, "text", true)
        t:SetText(words)
        t:SetPoint("TOPLEFT", PAD, -top)
        return top + LINE + 2
    end

    -- DUNGEONS: a piece a line, its picture and name, "<dungeon> · 16%" muted on the line under the name, every
    -- piece alike. The place's words are always set from the left: a text once set from the right and used
    -- again for another piece could keep its old place and stand in from the name.
    local function PaintRuns(card, inner, list)
        card.Start(#list)
        local y = 42
        for i, line in ipairs(list) do
            if i > MOST_RUNS then
                local more = Words(card, 13, "muted")
                more:SetText(("and %d more"):format(#list - MOST_RUNS))
                more:SetPoint("TOPLEFT", PAD, -(y + 4))
                y = y + LINE + 4
                break
            end
            local p = line.p
            local pic = card.Take("pic", function() return Pic(card, 20) end)
            pic:Item(p.id, p.quality, p)
            pic:SetPoint("TOPLEFT", PAD, -y)
            local b = Named(card, p, true)
            b.text:SetText(ns.EndgameItemName(p.id) or "...")
            -- The name, cut only where it's wider than the whole line, and the place under it.
            local row = inner - 28
            local nameW = math.min(row, Whole(b.text, 7))
            local place = Words(card, 12, "muted")
            local chance = line.chance and line.chance > 0 and (" · %d%%"):format(math.max(1, math.floor(line.chance + 0.5))) or ""
            place:SetJustifyH("LEFT")
            place:SetText((line.dungeon or "A dungeon") .. chance)
            place:SetWidth(math.min(row, Whole(place, 6.2)))
            place:SetPoint("TOPLEFT", PAD + 28, -(y + 20))
            b.text:SetWidth(nameW)
            b:SetSize(nameW, 20)
            b:SetPoint("TOPLEFT", PAD + 28, -y)
            y = y + 42
        end
        return y + 8
    end

    -- VENDORS: a group a vendor, "<vendor>, <zone>" over its pieces' names; "Other vendors" last.
    local function PaintVendors(card, inner, groups, count)
        card.Start(count)
        local y = 42
        for _, group in ipairs(groups) do
            y = Head(card, group.name, y)
            y = Flow(card, inner, group.pieces, y) + 8
        end
        return y + 4
    end

    -- Your skill in each profession you have, by its name.
    local function Skills()
        local mine = {}
        local P = ns.Professions
        local ok, list = false, nil
        if P and P.Mine then ok, list = pcall(P.Mine) end
        for _, p in ipairs(ok and type(list) == "table" and list or {}) do
            if p.name then mine[p.name] = p.skill end
        end
        return mine
    end

    -- QUESTS AND CRAFTERS: "Quests" over their names; "Crafted", a line a piece ("Lionheart Helm (Blacksmithing,
    -- you're at 25) · order from your guild", the order only where Guild crafts runs and it doesn't bind when
    -- made); drops and PvP as quests are; "Where isn't known: N" at the foot.
    local function PaintOthers(card, inner, src, count)
        card.Start(count)
        local y = 42
        for _, group in ipairs({ { "Quests", src.quests }, { "Drops", src.drops }, { "PvP", src.pvp } }) do
            if #group[2] > 0 then
                y = Head(card, group[1], y)
                y = Flow(card, inner, group[2], y) + GROUP_GAP
            end
        end
        if #src.crafted > 0 then
            y = Head(card, "Crafted", y)
            local skills = Skills()
            local orders = ns.Orders and ns.Orders.running
            for i, p in ipairs(src.crafted) do
                if i > 1 then y = y + ITEM_GAP end
                if i > FLOW_LINES then
                    local more = Words(card, 13, "muted")
                    more:SetText(("and %d more"):format(#src.crafted - FLOW_LINES))
                    more:SetPoint("TOPLEFT", PAD, -y)
                    y = y + LINE
                    break
                end
                local from = p.from or {}
                local craft = from.craft ~= "" and from.craft or nil
                local at = craft and skills[craft]
                local paren = craft and ("(%s%s)"):format(craft, at and (", you're at %d"):format(at) or "") or nil
                local order = orders and not from.bound
                local b = Named(card, p, true)
                b.text:SetText(ns.EndgameItemName(p.id) or "...")
                local nameW = Whole(b.text, 7)
                local note = Words(card, 13, "muted")
                note:SetText(paren or "")
                local noteW = paren and Whole(note, 6.6) or 0
                if not paren then note:Hide() end
                local link
                local linkW = 0
                if order then
                    link = card.Take("order", function() return Link(card, "LEFT", function(self) Go(self.piece) end, 12) end)
                    link.piece = p
                    link:Say("order from your guild")
                    linkW = Style.Wide(link.text, 130) + 14
                end
                -- The name (cut by the game where it's wider than the card), then the note and the order, each
                -- beside what's before it where it fits whole, else at the start of the next row.
                nameW = math.min(nameW, inner)
                b.text:SetWidth(nameW)
                b:SetSize(nameW, LINE)
                b:SetPoint("TOPLEFT", PAD, -y)
                local x = nameW
                local function Beside(f, w, dy)
                    if x + 6 + w > inner then
                        y, x = y + LINE, 0
                    else
                        x = x + 6
                    end
                    f:SetPoint("TOPLEFT", PAD + x, -(y + dy))
                    x = x + w
                end
                if noteW > 0 then Beside(note, noteW, 2) end
                if link then Beside(link, linkW - 14, -1) end
                y = y + LINE
            end
            y = y + 8
        end
        if src.unknown > 0 then
            local t = Words(card, 12, "muted")
            t:SetText(("Where isn't known: %d"):format(src.unknown))
            t:SetPoint("TOPLEFT", PAD, -y)
            y = y + LINE
        end
        return y + 4
    end

    function out.Paint(s, g, x, y, width)
        local src = g and F.Sources(s, g) or { runs = {}, vendors = {}, quests = {}, crafted = {}, drops = {}, pvp = {}, unknown = 0 }
        out.sources = src
        local sold = 0
        for _, group in ipairs(src.vendors) do sold = sold + #group.pieces end
        local rest = #src.quests + #src.crafted + #src.drops + #src.pvp + src.unknown
        local shown = {}
        if #src.runs > 0 then shown[#shown + 1] = runs end
        if sold > 0 then shown[#shown + 1] = vendors end
        if rest > 0 then shown[#shown + 1] = others end
        for _, card in ipairs({ runs, vendors, others }) do card:Hide() end
        if #shown == 0 then return 0 end
        local w = math.floor((width - (#shown - 1) * gap) / #shown)
        local tall = 0
        for i, card in ipairs(shown) do
            card:SetWidth(w)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", x + (i - 1) * (w + gap), -y)
            card:Show()
            local inner = w - 2 * PAD
            local h
            if card == runs then h = PaintRuns(card, inner, src.runs)
            elseif card == vendors then h = PaintVendors(card, inner, src.vendors, sold)
            else h = PaintOthers(card, inner, src, rest) end
            tall = math.max(tall, h)
        end
        for _, card in ipairs(shown) do card:SetHeight(tall) end
        return tall
    end
    return out
end
