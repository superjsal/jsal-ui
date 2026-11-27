-- Guild Crafts' shared parts: the module's table, the words and small pieces every tab draws
-- with, the scrolling list of rows, and the rows themselves. The asking card (CraftsAsk.lua),
-- the window (Crafts.lua) and the small window (CraftsSmall.lua) load after this file and read
-- these through C.Parts, by the names they have here.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

local C = { views = {}, ask = { have = true } }
ns.GuildCrafts = C

local ROW, DONE_ROW, HEAD_ROW, FOUND_ROW, CARD_H = 88, 40, 26, 52, 76
-- One guildmate's recipes: a line each, two across.
local RECIPE_ROW, RECIPE_GAP = 44, 28
-- An order is a card this tall, in a row with a gap under it; what's in it
-- starts this far from its sides.
local ORDER_H, ORDER_PAD = 80, 14
-- The room an order's track has (four dots and the name of the step it's
-- at), and the room kept after its materials for "+2 more".
local TRACK_W, MORE_W = 140, 64
-- The least room who makes it has in the asking card's foot.
local MAKERS_W = 250
local TOP, FOOT = 116, 30
-- The asking card's height: with a line for what you're asking for, between the note and the foot.
local ASK_H = 192
local ENCHANTING = 333
-- A state's colour. "todo" is an order you accepted and "got" one of yours
-- that was sent to you: the two things that wait on you. "sent" is one you
-- sent, waiting for whoever asked to mark it received; "unconfirmed" one
-- sent over a week ago that never was.
local STATE = { todo = "gold", got = "gold", waiting = "amber", making = "sky", sent = "sky", done = "green", unconfirmed = "muted" }
local STEP = { waiting = 1, todo = 2, making = 2, sent = 3, got = 3, done = 4 }
local WAITS_ON_YOU = { todo = true, got = true }
local UNDER_WAY = { making = true, sent = true }
local DAY = 86400
local DOT = "   ·   "

local function View()
    local v = type(ns.db.craftsView) == "table" and ns.db.craftsView or {}
    ns.db.craftsView = v
    return v
end

local function OrdersOn() return ns.Orders ~= nil and ns.Orders.running == true end
local function CraftersOn() return ns.Crafters ~= nil and ns.Crafters.running == true end

-- The tab showing: the one last picked; before any pick, For you with orders
-- on, else Crafters (the one that works for everyone who has Guild crafters).
local KNOWN_TABS = { foryou = true, yours = true, crafters = true }
local function CurrentTab()
    local tab = View().tab
    if KNOWN_TABS[tab] then return tab end
    return OrdersOn() and "foryou" or "crafters"
end

---------------------------------------------------------------------------
-- Words.
---------------------------------------------------------------------------
local function Plural(n, one, many)
    return n == 1 and one or many
end

local function Ago(t)
    local s = math.max(0, Compat.ServerTime() - (t or 0))
    if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min ago" end
    if s < DAY then return math.floor(s / 3600) .. " h ago" end
    local days = math.floor(s / DAY)
    return days == 1 and "yesterday" or (days .. " days ago")
end

-- The guild by name: who's online, where, their class, and the whole name a
-- whisper needs.
local function Roster()
    local who = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, _, _, zone, _, _, isOnline, _, class = GetGuildRosterInfo(i)
        if full then
            who[Ambiguate(full, "none")] = {
                full = full, online = isOnline and true or false, class = class,
                zone = type(zone) == "string" and zone ~= "" and zone or nil,
            }
        end
    end
    return who
end

-- A guildmate's name in their class's colour.
local function Who(name, roster)
    local entry = roster and roster[name]
    local colour = entry and entry.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class]
    if not colour then return Style.Tint("text") .. name .. "|r" end
    local function Part(v) return math.floor((v or 1) * 255 + 0.5) end
    return ("|cff%02x%02x%02x%s|r"):format(Part(colour.r), Part(colour.g), Part(colour.b), name)
end

-- A guildmate's profession in words, `gap` between its name and skill: "Enchanting  118". A
-- gathering skill is shared in steps of 25, so it has a "+" ("Herbalism  125+"); one under its
-- first step is its name alone ("Fishing"), as "0+" said nothing.
function C.ProfWords(prof, gap)
    if (tonumber(prof.skill) or 0) <= 0 then return prof.name end
    return ("%s%s%d%s"):format(prof.name, gap, prof.skill, prof.steps and "+" or "")
end

-- A guildmate's name in their class's colour, for the card at the mailbox.
function C.Who(name)
    return Who(name, Roster())
end

local function Whisper(name, roster)
    local entry = roster and roster[name]
    local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    if tell then tell(entry and entry.full or name) end
end

local function ItemTint(item)
    local quality = item and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(item)
    if not quality or quality == 1 then return Style.Tint("text") end
    return "|cff" .. Style.Quality(quality)
end

-- What an order is for, as its row's first line.
local function Title(order)
    local recipe = ns.Orders.Recipe(order.spell)
    local text = ItemTint(recipe and recipe.item) .. (ns.Orders.Name(order) or "...") .. "|r"
    if recipe and recipe.item then
        text = text .. "   " .. Style.Tint("secondary") .. "×" .. (order.n or 1) .. "|r"
    end
    if order.on then
        text = text .. "   " .. Style.Tint("muted") .. "on|r " .. ItemTint(order.on) .. (Compat.ItemName(order.on) or "an item") .. "|r"
    end
    return text
end
C.Title = Title

-- What an order's materials would cost, to go on the line under its name; nothing when the
-- asker has them, or when one has no price.
local function CostNote(order)
    local cost = not order.have and ns.Orders.Cost(order)
    return cost and (DOT .. "materials ~" .. Compat.Money(cost)) or ""
end

local function Icon(order)
    local recipe = ns.Orders.Recipe(order.spell)
    if recipe and recipe.item then return Compat.ItemIcon(recipe.item) end
    return (select(2, Compat.SpellInfo(order.spell)))
end

local function TextWidth(text, fallback)
    local w = text.GetStringWidth and text:GetStringWidth()
    return (type(w) == "number" and w > 0) and w or fallback
end

---------------------------------------------------------------------------
-- Small parts.
---------------------------------------------------------------------------
-- A state's sign: a full square for what waits on you, an outline for
-- waiting, a half for being made or sent, a tick for done, a dash in an
-- outline for not confirmed.
local function Mark(parent, size)
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(size, size)
    m.full = m:CreateTexture(nil, "ARTWORK")
    m.full:SetAllPoints()
    m.half = m:CreateTexture(nil, "ARTWORK")
    m.half:SetPoint("BOTTOMLEFT")
    m.half:SetPoint("BOTTOMRIGHT")
    m.half:SetHeight(size / 2)
    m.edges = {}
    for i, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                            { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local t = m:CreateTexture(nil, "ARTWORK")
        t:SetPoint(edge[1])
        t:SetPoint(edge[2])
        if edge[3] then t:SetHeight(2) else t:SetWidth(2) end
        m.edges[i] = t
    end
    m.short = m:CreateTexture(nil, "ARTWORK")
    m.short:SetSize(size * 0.5, 2)
    m.short:SetPoint("CENTER", -size * 0.27, -size * 0.18)
    m.short:SetRotation(math.rad(-45))
    m.long = m:CreateTexture(nil, "ARTWORK")
    m.long:SetSize(size * 0.9, 2)
    m.long:SetPoint("CENTER", size * 0.16, 0)
    m.long:SetRotation(math.rad(50))
    m.dash = m:CreateTexture(nil, "ARTWORK")
    m.dash:SetSize(size * 0.5, 2)
    m.dash:SetPoint("CENTER")
    function m:Set(state)
        local r, g, b = Style.Color(STATE[state])
        self.full:SetShown(WAITS_ON_YOU[state] == true)
        self.half:SetShown(UNDER_WAY[state] == true)
        for _, t in ipairs(self.edges) do t:SetShown(state == "waiting" or state == "unconfirmed" or UNDER_WAY[state] == true) end
        self.short:SetShown(state == "done")
        self.long:SetShown(state == "done")
        self.dash:SetShown(state == "unconfirmed")
        for _, t in ipairs({ self.full, self.half, self.short, self.long, self.dash }) do t:SetColorTexture(r, g, b) end
        for _, t in ipairs(self.edges) do t:SetColorTexture(r, g, b) end
    end
    return m
end

-- A lesser action: words only, with a line under them.
local function Quiet(parent, label)
    local b = CreateFrame("Button", nil, parent)
    b.label = Style.Text(b, 11, "muted", nil, true)
    b.label:SetPoint("CENTER")
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetColorTexture(Style.Color("lineStrong"))
    b.line:SetPoint("BOTTOMLEFT")
    b.line:SetPoint("BOTTOMRIGHT")
    b.line:SetHeight(1)
    function b:SetLabel(text)
        self.label:SetText(text)
        self:SetSize(TextWidth(self.label, #text * 6) + 2, 18)
    end
    b:SetScript("OnEnter", Guard(function(self) self.label:SetTextColor(Style.Color("text")) end))
    b:SetScript("OnLeave", Guard(function(self) self.label:SetTextColor(Style.Color("muted")) end))
    b:SetLabel(label or "")
    return b
end

-- "HAS THE MATERIALS" in green, "NEEDS THE MATERIALS" in gold.
local function Pill(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetHeight(20)
    p.fill = Style.Pill(p, nil, "goodFill")
    p.text = Style.Text(p, 10, "green", nil, true)
    p.text:SetPoint("CENTER")
    function p:Set(label, kind)
        self.fill:Paint(kind == "good" and "goodFill" or (kind == "need" and "needFill" or "line"))
        self.text:SetTextColor(Style.Color(kind == "good" and "green" or (kind == "need" and "gold" or "secondary")))
        self.text:SetText(label)
        self:SetWidth(TextWidth(self.text, #label * 7) + 16)
    end
    return p
end

-- A material: a thin pill with "16 Medium Leather" in it, round all the way as the tags beside
-- it are. Pointed at, it shows the game's own tooltip for the item, with whatever the game and
-- other addons add to one: its vendor and auction prices among them.
local function Chip(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(20)
    c.box = Style.PillBox(c, "well", "cardLine")
    c.text = Style.Text(c, 11, "secondary")
    c.text:SetPoint("CENTER")
    function c:Set(label, item)
        self.item = item
        self.text:SetText(label)
        self:SetWidth(TextWidth(self.text, #label * 6) + 18)
    end
    c:EnableMouse(true)
    c:SetScript("OnEnter", Guard(function(self)
        if not self.item then return end
        self.box:Paint(nil, "lineStrong")
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end))
    c:SetScript("OnLeave", Guard(function(self)
        self.box:Paint(nil, "cardLine")
        GameTooltip:Hide()
    end))
    return c
end

-- Where an order stands: asked, being made, sent, received. The same on every row.
local STEPS = { "Asked", "Being made", "Sent", "Received" }
local function Track(parent)
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(TRACK_W, 16)
    -- The step it's at, named at the right; the four dots before it.
    t.label = Style.Text(t, 12, "muted", nil, true)
    t.label:SetPoint("RIGHT")
    t.label:SetJustifyH("RIGHT")
    t.nodes = {}
    for i = 4, 1, -1 do
        local node = Style.Pill(t, 4, "lineStrong", "ARTWORK")
        node:ClearAllPoints()
        node:SetSize(8, 8)
        if i == 4 then node:SetPoint("RIGHT", t.label, "LEFT", -8, 0) else node:SetPoint("RIGHT", t.nodes[i + 1], "LEFT", -5, 0) end
        t.nodes[i] = node
    end
    function t:Set(state)
        local at = STEP[state]
        for i = 1, 4 do self.nodes[i]:Paint(i <= at and STATE[state] or "lineStrong") end
        self.label:SetText(STEPS[at])
        self.label:SetTextColor(Style.Color(STATE[state]))
    end
    return t
end

-- How things stand, at a glance: a number for a state, and the state's
-- name beside it. Three of them sit over For you's list.
local BOX_H = 38
local function CountBox(parent, width)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(width, BOX_H)
    Style.Box(box, 6, "well", "cardLine")
    box.edge = Style.Edge(box, 6)
    box.number = Style.Text(box, 19, "text", nil, true)
    box.number:SetPoint("LEFT", 20, 0)
    box.number:SetJustifyV("MIDDLE")
    box.label = Style.Text(box, 11, "text", nil, true)
    box.label:SetPoint("LEFT", 52, 0)
    function box:Set(state, n, label)
        local r, g, b = Style.Color(STATE[state])
        self.edge:Paint(STATE[state])
        self.number:SetText(n)
        if n > 0 then self.number:SetTextColor(r, g, b) else self.number:SetTextColor(Style.Color("muted")) end
        self.label:SetText(label)
        self.label:SetTextColor(r, g, b)
    end
    return box
end

---------------------------------------------------------------------------
-- A scrolling list of rows of several kinds, each kind kept and reused.
---------------------------------------------------------------------------
local function List(parent, width, height)
    local list = { width = width, pools = {}, y = 0 }
    list.scroll, list.child = Style.Scroller(parent, width, height, width - 10, 0, ROW)
    return list
end

local function Reset(list)
    for _, pool in pairs(list.pools) do
        for i = 1, #pool do pool[i]:Hide() end
        pool.used = 0
    end
    list.y = 0
end

local function Take(list, kind, make, height)
    local pool = list.pools[kind]
    if not pool then
        pool = { used = 0 }
        list.pools[kind] = pool
    end
    pool.used = pool.used + 1
    local f = pool[pool.used]
    if not f then
        f = make(list.child, list.width - 10)
        pool[pool.used] = f
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", 0, -list.y)
    f:Show()
    list.y = list.y + height
    return f
end

local function Close(list)
    list.child:SetHeight(math.max(1, list.y))
    if list.scroll.Place then list.scroll:Place() end
end

---------------------------------------------------------------------------
-- Rows.
---------------------------------------------------------------------------
local function MakeHead(parent, width)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(width, HEAD_ROW)
    -- Behind a state's sign, name and number: a pill tinted with its colour.
    h.pill = Style.Pill(h, 10)
    h.pill:ClearAllPoints()
    h.pill:SetPoint("LEFT", 0, 0)
    h.mark = Mark(h, 10)
    h.mark:SetPoint("LEFT", 8, 0)
    h.text = Style.Text(h, 11, "text", nil, true)
    h.text:SetPoint("LEFT", 26, 0)
    h.text:SetJustifyV("MIDDLE")
    -- The same words as far as the number, to find where the pill ends.
    h.twin = Style.Text(h, 11, "text", nil, true)
    h.twin:Hide()
    -- A quiet note at the line's right edge, with a mark before it: whether
    -- the guildmate a heading names is on.
    h.note = Style.Text(h, 12, "muted")
    h.note:SetPoint("RIGHT")
    h.note:SetJustifyH("RIGHT")
    h.dot = Style.Dot(h, 9)
    h.dot:SetPoint("RIGHT", h.note, "LEFT", -6, 0)
    h.dot:Hide()
    return h
end

-- Puts a heading's state on: its sign, and the pill behind the sign, the
-- title and the number. A heading with no state is its words alone.
local function HeadState(h, state, title, n)
    h.mark:SetShown(state ~= nil)
    h.pill:SetShown(state ~= nil)
    h.text:ClearAllPoints()
    h.text:SetPoint("LEFT", state and 26 or 0, 0)
    if not state then return end
    h.mark:Set(state)
    h.twin:SetText(title .. "   " .. n)
    h.pill:SetSize(26 + TextWidth(h.twin, (#title + 3 + #tostring(n)) * 6.5) + 9, 20)
    h.pill:Paint(STATE[state], 0.16)
end

-- `n` is the count after the title; a heading whose count is said elsewhere on the page has none.
-- `say` is the grey line after it: whose move it is.
local function Head(list, state, title, n, say)
    list.y = list.y + (list.y > 0 and 12 or 0)
    local h = Take(list, "head", MakeHead, HEAD_ROW)
    HeadState(h, state, title, n)
    h.text:SetText(Style.Tint(state and STATE[state] or "gold") .. title .. "|r"
        .. (n and ("   " .. Style.Tint("text") .. n .. "|r") or "")
        .. (say and ("     " .. Style.Tint("muted") .. say .. "|r") or ""))
    h.note:SetText("")
    h.dot:Hide()
    return h
end

-- An order's tooltip, for the row `self`, shown from `owner`: the part of
-- the row that's pointed at.
local function ShowTip(self, owner)
    local order = self.order
    local recipe = order and ns.Orders.Recipe(order.spell)
    if not recipe then return end
    GameTooltip:SetOwner(owner or self, "ANCHOR_CURSOR")
    if recipe.item then GameTooltip:SetItemByID(recipe.item) else GameTooltip:SetSpellByID(order.spell) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(order.have and (order.by .. " has the materials:") or (order.by .. " needs the materials too:"), 0.89, 0.69, 0.29)
    -- Each material with what that many cost, where a price is known, and the lot under them.
    local prices = ns.ItemPrices and ns.ItemPrices.Of
    local total, priced, materials = 0, 0, ns.Orders.Materials(order)
    for _, m in ipairs(materials) do
        local each = prices and prices(m.item)
        if each then total, priced = total + each * m.count, priced + 1 end
        GameTooltip:AddDoubleLine(m.count .. " " .. (Compat.ItemName(m.item) or "..."), each and Compat.Money(each * m.count) or "no price yet",
            0.93, 0.9, 0.84, each and 0.93 or 0.6, each and 0.9 or 0.59, each and 0.84 or 0.53)
    end
    if priced > 0 then
        GameTooltip:AddDoubleLine(priced == #materials and "All of it" or ("The %d with a price"):format(priced), "~" .. Compat.Money(total),
            0.89, 0.69, 0.29, 0.89, 0.69, 0.29)
    end
    if order.note then GameTooltip:AddLine("“" .. order.note .. "”", 0.77, 0.75, 0.69, true) end
    GameTooltip:Show()
end

-- The part of a row its tooltip belongs to: its picture and its name. Over
-- the whole row a tooltip covers what the pointer is on its way to. The
-- row sets its width once it knows how long the name is written.
local function Hot(r, enter)
    local hot = CreateFrame("Frame", nil, r)
    hot:EnableMouse(true)
    hot:SetScript("OnEnter", Guard(enter))
    hot:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    r.hot = hot
    return hot
end
local function OrderHot(r)
    return Hot(r, function(self) ShowTip(r, self) end)
end
-- As wide as from the row's left to the end of `text` as it's written.
local function HotTo(r, from, text)
    r.hot:SetWidth(from + math.min(text:GetStringWidth() or 0, text:GetWidth()))
end

local function MakeOrder(parent, width)
    -- A card, with its state's colour down its left edge.
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, ORDER_H)
    Style.Box(r, 6, "well", "cardLine")
    r.edge = Style.Edge(r, 6)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(40, 40)
    r.icon:SetPoint("TOPLEFT", ORDER_PAD + 2, -12)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.l1 = Style.Text(r, 14, "text", nil, true)
    r.l1:SetPoint("TOPLEFT", 70, -10)
    r.l1:SetWidth(width - 70 - 300)
    r.l1:SetWordWrap(false)
    r.l2 = Style.Text(r, 12, "muted")
    r.l2:SetPoint("TOPLEFT", 70, -31)
    r.l2:SetWidth(width - 70 - 300)
    r.l2:SetWordWrap(false)
    r.pill = Pill(r)
    r.pill:SetPoint("TOPLEFT", 70, -52)
    r.chips = {}
    r.more = Style.Text(r, 11, "muted")
    r.main = Style.Button(r, "", "primary", 90)
    r.plain = Style.Button(r, "Whisper", "plain", 84)
    r.lesser = Quiet(r)
    r.track = Track(r)
    r.track:SetPoint("BOTTOMRIGHT", -ORDER_PAD, 11)
    OrderHot(r):SetPoint("TOPLEFT", ORDER_PAD, -8)
    r.hot:SetHeight(46)
    return r
end

-- Runs one of the orders' actions, says why if it couldn't, and repaints.
local function Do(action, id)
    local ok, why = action(id)
    if not ok and why then ns.Print(why) end
    C.Repaint()
end

-- The crafter's button on an order they accepted: Mark received for an
-- enchant, named for the step it moves the order to (an enchant is put on in
-- a trade, so whoever asked has it then). None for an item: a letter or a
-- trade with whoever asked marks it sent by itself (OrderMail.lua), and the
-- row says so.
local function Finish(order)
    local id, O = order.id, ns.Orders
    if O.MakesItem(order) then return nil end
    return { "Mark received", function() Do(O.Done, id) end }
end

-- What a row you accepted says about sending it, for an item.
local function HowSent(order, roster)
    if not ns.Orders.MakesItem(order) then return "" end
    return DOT .. Style.Tint("gold") .. "mail it, or trade it to " .. Who(order.by, roster) .. Style.Tint("gold")
        .. ": it's marked sent then|r"
end

-- Whether what an order makes is in your bags (some of it, at least).
local function InBags(order)
    local recipe = ns.Orders.Recipe(order.spell)
    return recipe and recipe.item and Compat.ItemCount(recipe.item) > 0 or false
end
C.InBags = InBags

-- "mailed 2 min ago", or "handed over in a trade 2 min ago".
local function SentWhen(order)
    return (order.s == "m" and "mailed " or "handed over in a trade ") .. Ago(order.e)
end

-- Fills a row: `state` is its colour, `second` its line under the name,
-- `buttons` = { main = { label, fn }, plain = { label, fn }, lesser = { label, fn } }.
local function FillOrder(r, order, state, second, mine, buttons)
    r.order = order
    r.edge:Paint(STATE[state])
    r.icon:SetTexture(Icon(order))
    r.l1:SetText(Title(order))
    HotTo(r, 70 - ORDER_PAD, r.l1)
    r.l2:SetText(second)
    if order.have then
        r.pill:Set(mine and "YOU HAVE THE MATERIALS" or "HAS THE MATERIALS", "good")
    else
        r.pill:Set(mine and "YOU NEED THE MATERIALS" or "NEEDS THE MATERIALS", "need")
    end
    -- The materials, as many as fit before the track; the rest are counted ("+2 more") and
    -- named in the row's tooltip.
    local after, waiting, shown = r.pill, false, 0
    local materials = ns.Orders.Materials(order)
    local room = r:GetWidth() - 70 - TRACK_W - ORDER_PAD - 24 - r.pill:GetWidth()
    for i, m in ipairs(materials) do
        local chip = r.chips[i]
        if not chip then
            chip = Chip(r)
            r.chips[i] = chip
        end
        local name = Compat.ItemName(m.item)
        if not name then waiting = true end
        chip:Set(m.count .. " " .. (name or "..."), m.item)
        -- The last one needs only its own room; any other, room for the count after it too.
        local need = chip:GetWidth() + (after == r.pill and 8 or 5) + (i < #materials and MORE_W or 0)
        if shown == i - 1 and need <= room then
            chip:ClearAllPoints()
            chip:SetPoint("LEFT", after, "RIGHT", after == r.pill and 8 or 5, 0)
            chip:Show()
            room = room - chip:GetWidth() - (after == r.pill and 8 or 5)
            after, shown = chip, i
        else
            chip:Hide()
        end
    end
    for i = #materials + 1, #r.chips do r.chips[i]:Hide() end
    r.more:SetText(shown < #materials and ("+%d more"):format(#materials - shown) or "")
    r.more:ClearAllPoints()
    r.more:SetPoint("LEFT", after, "RIGHT", 8, 0)
    r.track:Set(state)
    -- The buttons, from the right: the main one, the plain one, the lesser.
    local right = 0
    for _, key in ipairs({ "main", "plain", "lesser" }) do
        local b, spec = r[key], buttons[key]
        b:SetShown(spec ~= nil)
        if spec then
            b:SetLabel(spec[1])
            if key ~= "lesser" then
                b:SetSize(TextWidth(b.label, #spec[1] * 7) + (key == "main" and 36 or 28), 28)
            end
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", -(ORDER_PAD + right), key == "lesser" and -16 or -11)
            b:SetScript("OnClick", Guard(spec[2]))
            right = right + b:GetWidth() + (key == "lesser" and 0 or 8) + (key == "plain" and 6 or 0)
        end
    end
    -- The two lines of words have the row up to its buttons, however many there are.
    local words = r:GetWidth() - 70 - ORDER_PAD - right - 16
    r.l1:SetWidth(words)
    r.l2:SetWidth(words)
    return waiting
end

local function MakeDone(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, DONE_ROW)
    r.mark = Mark(r, 10)
    r.mark:SetPoint("LEFT", 4, 0)
    r.mark:Set("done")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(24, 24)
    r.icon:SetPoint("LEFT", 28, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon:SetDesaturated(true)
    r.icon:SetAlpha(0.7)
    r.text = Style.Text(r, 13, "muted")
    r.text:SetPoint("LEFT", 64, 0)
    r.text:SetJustifyV("MIDDLE")
    r.text:SetWidth(width - 64 - 110)
    r.text:SetWordWrap(false)
    r.when = Style.Text(r, 11, "muted")
    r.when:SetPoint("RIGHT", 0, 0)
    r.when:SetJustifyH("RIGHT")
    r.action = Quiet(r)
    r.action:SetPoint("RIGHT", -84, 0)
    Style.Rule(r, "BOTTOM", "line")
    OrderHot(r):SetPoint("LEFT", 24, 0)
    r.hot:SetHeight(DONE_ROW)
    return r
end

-- A received order: one grey line with a tick. Or, with `state`
-- "unconfirmed", one sent over a week ago and never marked received, under
-- SENT, with a dash and maybe `action` = { label, fn }.
local doneAsked = {}   -- done orders whose item name was asked for again
local function Done(list, order, words, name, state, action)
    local r = Take(list, "done", MakeDone, DONE_ROW)
    r.order = order
    r.mark:Set(state or "done")
    r.action:SetShown(action ~= nil)
    if action then
        r.action:SetLabel(action[1])
        r.action:SetScript("OnClick", Guard(action[2]))
    end
    -- The words stop short of the action's words, where there are some, as they do of the time.
    r.text:SetWidth(r:GetWidth() - 64 - (action and (84 + r.action:GetWidth() + 14) or 110))
    r.icon:SetTexture(Icon(order))
    local recipe = ns.Orders.Recipe(order.spell)
    -- An item's name the game hasn't loaded yet: the recipe's own name meanwhile, and the
    -- list drawn again once a second later, when it may have it, so it never stays "...".
    local called = ns.Orders.Name(order)
    if not called then
        called = (Compat.SpellInfo(order.spell))
        C.Listen()
        local key = order.id or order.spell
        if key and not doneAsked[key] then
            doneAsked[key] = true
            Compat.After(1, function() if r:IsVisible() then C.Repaint() end end)
        end
    end
    r.text:SetText((called or "...") .. ((recipe and recipe.item) and ("   ×" .. (order.n or 1)) or "")
        .. (name and ("     " .. words .. " " .. name) or ""))
    HotTo(r, 40, r.text)
    r.when:SetText(Ago(order.e))
end

local function MakeNote(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 44)
    f.text = Style.Text(f, 13, "muted")
    f.text:SetPoint("TOPLEFT", 0, -10)
    f.text:SetWidth(width)
    return f
end

local function Note(list, text)
    Take(list, "note", MakeNote, 44).text:SetText(text)
end

-- A row of three count boxes across a view.
local function Boxes(view, width)
    view.boxes = {}
    local w = math.floor((width - 20) / 3)
    for i = 1, 3 do
        local box = CountBox(view, w)
        box:SetPoint("TOPLEFT", (i - 1) * (w + 10), 0)
        view.boxes[i] = box
    end
end

-- With orders off, an order tab says where to turn them on.
local function Off(view, width)
    view.off = CreateFrame("Frame", nil, view)
    view.off:SetAllPoints()
    local text = Style.Text(view.off, 13, "muted")
    text:SetPoint("TOPLEFT", 0, -4)
    text:SetWidth(width)
    text:SetText("Guild orders are off. With them on, you can ask the guild for a craft or an enchant here, and accept what guildmates ask for. They reach guildmates who have jsal.ui with Guild orders on too.")
    local open = Style.Button(view.off, "Turn them on in Settings", "primary", 220)
    open:SetPoint("TOPLEFT", 0, -62)
    open:SetScript("OnClick", Guard(function() Window.Open("settings") end))
    view.off.text, view.off.open = text, open
end

-- What the other files of Guild Crafts read from here (CraftsAsk.lua and Crafts.lua add
-- what they share in turn).
C.Parts = {
    ROW = ROW, FOUND_ROW = FOUND_ROW, CARD_H = CARD_H, RECIPE_ROW = RECIPE_ROW, RECIPE_GAP = RECIPE_GAP,
    MORE_W = MORE_W, MAKERS_W = MAKERS_W, TOP = TOP, FOOT = FOOT, ASK_H = ASK_H, ENCHANTING = ENCHANTING,
    STATE = STATE, DOT = DOT, View = View, OrdersOn = OrdersOn, CraftersOn = CraftersOn, CurrentTab = CurrentTab,
    Plural = Plural, Ago = Ago, Roster = Roster, Who = Who, Whisper = Whisper, ItemTint = ItemTint,
    CostNote = CostNote, Icon = Icon, TextWidth = TextWidth, Mark = Mark, Quiet = Quiet, Chip = Chip, BOX_H = BOX_H,
    List = List, Reset = Reset, Take = Take, Close = Close, MakeHead = MakeHead, HeadState = HeadState, Head = Head,
    Hot = Hot, OrderHot = OrderHot, HotTo = HotTo, MakeOrder = MakeOrder, Do = Do, Finish = Finish, HowSent = HowSent,
    InBags = InBags, SentWhen = SentWhen, FillOrder = FillOrder, Done = Done, Note = Note, Boxes = Boxes, Off = Off,
}
