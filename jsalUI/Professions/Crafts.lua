-- Guild Crafts: a window of its own for what the guild makes for each other.
-- Three tabs. For you: what guildmates asked for that you know how to make.
-- Your orders: ask the guild for a craft or an enchant, and where each of
-- yours stands. Crafters: who makes what (Guild crafters' own list). An
-- order goes through the same four steps on both order tabs, asked, being
-- made, sent and received, and each state has a colour and a sign that are
-- the same everywhere: in the counts at the top of a tab, in its headings,
-- down a row's left edge and on its track.
--
-- The window comes in two sizes, swapped by a switch in the title bar: the
-- full one, and a small one to leave open while you play, with a line an
-- order and one button on it.
--
-- This file is the full window, with its To make and Crafters tabs. The parts every tab draws
-- with are in CraftsParts.lua, the asking card and Your orders in CraftsAsk.lua, and the small
-- window in CraftsSmall.lua.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

local C = ns.GuildCrafts
-- The parts shared by Guild Crafts' files (CraftsParts.lua) and the asking card's (CraftsAsk.lua),
-- by the names they have there.
local P = C.Parts
local ROW, FOUND_ROW, CARD_H, RECIPE_ROW, RECIPE_GAP = P.ROW, P.FOUND_ROW, P.CARD_H, P.RECIPE_ROW, P.RECIPE_GAP
local TOP, FOOT, ASK_H, DOT, View, OrdersOn = P.TOP, P.FOOT, P.ASK_H, P.DOT, P.View, P.OrdersOn
local CraftersOn, CurrentTab, Plural, Ago, Roster, Who = P.CraftersOn, P.CurrentTab, P.Plural, P.Ago, P.Roster, P.Who
local Whisper, ItemTint, CostNote, TextWidth, BOX_H = P.Whisper, P.ItemTint, P.CostNote, P.TextWidth, P.BOX_H
local List, Reset, Take, Close, Head, MakeOrder, Do = P.List, P.Reset, P.Take, P.Close, P.Head, P.MakeOrder, P.Do
local Finish, HowSent, InBags, SentWhen, FillOrder = P.Finish, P.HowSent, P.InBags, P.SentWhen, P.FillOrder
local Done, Note, Boxes, Off, PaintAsk, BuildCard = P.Done, P.Note, P.Boxes, P.Off, P.PaintAsk, P.BuildCard
local PaintYours = P.PaintYours

---------------------------------------------------------------------------
-- For you.
---------------------------------------------------------------------------
local function PaintForYou()
    local view = C.views.foryou
    local on = OrdersOn()
    view.off:SetShown(not on)
    view.body:SetShown(on)
    if not on then
        C.title:SetText("Guild orders are off")
        C.sub:SetText("What guildmates ask for that you know how to make shows here.")
        C.right:SetText("")
        C.foot:SetText("")
        return
    end
    local O = ns.Orders
    local me, roster, list = O.ForMe(), Roster(), view.list
    local nothing = #me.todo + #me.waiting + #me.sent + #me.unconfirmed + #me.done == 0
    O.Looked()
    if #me.todo > 0 then
        C.title:SetText(("%d %s waiting on you"):format(#me.todo, Plural(#me.todo, "order is", "orders are")))
    elseif O.Acceptable(me.waiting) > 0 then
        local can = O.Acceptable(me.waiting)
        C.title:SetText(("%d %s you can make"):format(can, Plural(can, "order", "orders")))
    else
        C.title:SetText("No orders for you")
    end
    -- With nothing to show, the empty line below says what the subtitle would.
    C.sub:SetText(nothing and "" or "What guildmates asked for that you know how to make.")
    C.right:SetText(("%d open in the guild"):format(me.open))
    -- The counts read as the steps do, left to right.
    view.boxes[1]:Set("waiting", O.Acceptable(me.waiting), "ASKED")
    view.boxes[2]:Set("todo", #me.todo, "BEING MADE")
    view.boxes[3]:Set("done", #me.done, "RECEIVED")
    Reset(list)
    local waiting = false
    -- The list puts what waits on you first: the ones you accepted, then what you could take.
    -- Each heading is a step's name, with a grey line for whose move it is.
    if #me.todo > 0 then
        Head(list, "todo", "BEING MADE", #me.todo, "yours to make")
        for _, o in ipairs(me.todo) do
            local where = roster[o.by] and roster[o.by].online and (roster[o.by].zone or "online") or "offline"
            local second = "for " .. Who(o.by, roster) .. DOT .. where .. DOT .. "you accepted it " .. Ago(o.e) .. CostNote(o)
                .. (InBags(o) and (DOT .. Style.Tint("green") .. "made, in your bags|r") or "")
                .. HowSent(o, roster)
                .. (o.note and ("   “" .. o.note .. "”") or "")
            local id, by = o.id, o.by
            waiting = FillOrder(Take(list, "order", MakeOrder, ROW), o, "todo", second, false, {
                main = Finish(o),
                plain = { "Whisper", function() Whisper(by, Roster()) end },
                lesser = { "Give it up", function() Do(O.Release, id) end },
            }) or waiting
        end
    end
    if #me.waiting > 0 then
        Head(list, "waiting", "ASKED", #me.waiting, "you can make these")
        for _, o in ipairs(me.waiting) do
            local where = roster[o.by] and roster[o.by].online and (roster[o.by].zone or "online") or "offline"
            -- One that binds to whoever makes it (asked for by an older jsal.ui) can't be accepted: it would
            -- bind to you. It stays, saying so, with no Accept.
            local bound = O.Binds(o.spell)
            local second = "ordered by " .. Who(o.by, roster) .. DOT .. where .. DOT .. Ago(o.t) .. CostNote(o)
                .. (bound and (DOT .. "binds to whoever makes it") or "")
                .. (o.note and ("   “" .. o.note .. "”") or "")
            local id, by = o.id, o.by
            waiting = FillOrder(Take(list, "order", MakeOrder, ROW), o, "waiting", second, false, {
                main = not bound and { "Accept", function() Do(O.Accept, id) end } or nil,
                plain = { "Whisper", function() Whisper(by, Roster()) end },
            }) or waiting
        end
    end
    -- One sent over a week ago and never marked received stays under SENT, as a grey line that says so.
    if #me.sent + #me.unconfirmed > 0 then
        Head(list, "sent", "SENT", #me.sent + #me.unconfirmed, "waiting for them to mark it received")
        for _, o in ipairs(me.sent) do
            local by = o.by
            waiting = FillOrder(Take(list, "order", MakeOrder, ROW), o, "sent", "to " .. Who(o.by, roster) .. DOT .. SentWhen(o), false, {
                plain = { "Whisper", function() Whisper(by, Roster()) end },
            }) or waiting
        end
        for _, o in ipairs(me.unconfirmed) do Done(list, o, "sent to", o.by .. DOT .. "over a week, never marked received", "unconfirmed") end
    end
    if #me.done > 0 then
        Head(list, "done", "RECEIVED", #me.done, "shown for 3 days")
        for _, o in ipairs(me.done) do Done(list, o, "made for", o.by) end
    end
    if nothing then
        Note(list, "When a guildmate orders something you can make, it shows here and in chat.")
    end
    Close(list)
    C.foot:SetText((me.other > 0 and ("%d more open %s for a profession you don't have. "):format(me.other, Plural(me.other, "order is", "orders are")) or "")
        .. "Mail or trade an order and it's marked sent. Enchants need a trade: whisper to meet up.")
    C.Later(waiting)
end

---------------------------------------------------------------------------
-- Crafters: who makes what.
---------------------------------------------------------------------------
-- Starts an order for a recipe: over to Your orders, with it picked.
function C.Ask(spell)
    C.Show("yours", true)
    if not OrdersOn() or not C.card then return end
    C.Pick(spell)
    PaintAsk()
end

local function MakeFound(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, FOUND_ROW)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(32, 32)
    r.icon:SetPoint("LEFT", 0, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Style.Text(r, 14, "text", nil, true)
    r.name:SetPoint("TOPLEFT", 46, -8)
    r.name:SetWidth(width - 46 - 280)
    r.name:SetWordWrap(false)
    r.who = Style.Text(r, 12, "muted")
    r.who:SetPoint("TOPLEFT", 46, -28)
    r.who:SetWidth(width - 46 - 280)
    r.who:SetWordWrap(false)
    r.order = Style.Button(r, "Order", "gilt", 80)
    r.order:SetPoint("RIGHT", 0, 0)
    r.whisper = Style.Button(r, "Whisper", "plain", 140)
    r.whisper:SetPoint("RIGHT", r.order, "LEFT", -8, 0)
    Style.Rule(r, "BOTTOM", "line")
    -- The tooltip belongs to the picture and the name, as wide as the name
    -- is written: over the rest of the row it would cover the rows under
    -- the pointer on its way to a button.
    r.nameRoom = width - 46 - 280
    r.hot = CreateFrame("Frame", nil, r)
    r.hot:SetPoint("LEFT")
    r.hot:SetSize(46, FOUND_ROW)
    r.hot:EnableMouse(true)
    r.hot:SetScript("OnEnter", Guard(function(self)
        if not (r.item or r.spell) then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        if r.item then GameTooltip:SetItemByID(r.item) else GameTooltip:SetSpellByID(r.spell) end
        GameTooltip:Show()
    end))
    r.hot:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    return r
end

local function Found(list, entry, roster)
    local r = Take(list, "found", MakeFound, FOUND_ROW)
    local Crafters = ns.Crafters
    r.item, r.spell = entry.row.item, entry.row.spell
    r.icon:SetTexture((entry.row.item and Compat.ItemIcon(entry.row.item)) or select(2, Compat.SpellInfo(entry.row.spell)))
    r.name:SetText(ItemTint(entry.row.item) .. entry.name .. "|r")
    r.hot:SetWidth(46 + math.min(r.name:GetStringWidth() or 0, r.nameRoom))
    local on, off = {}, {}
    for _, p in ipairs(entry.people) do
        if p.online then
            on[#on + 1] = Who(p.name, roster) .. ((roster[p.name] and roster[p.name].zone) and (Style.Tint("muted") .. " in " .. roster[p.name].zone .. "|r") or "")
        elseif #off < 3 then
            off[#off + 1] = #off == 0 and (p.name .. " (" .. Crafters.Ago(p.seen) .. ")") or p.name
        end
    end
    local who = table.concat(on, ", ")
    if #off > 0 then who = who .. (who ~= "" and DOT or "") .. table.concat(off, ", ") end
    r.who:SetText(who)
    local first, spell, name = entry.people[1], entry.row.spell, entry.name
    r.whisper:SetShown(first ~= nil and first.online == true)
    if first and first.online then
        r.whisper:SetLabel("Whisper " .. (first.name:match("^%S+") or first.name))
        r.whisper:SetScript("OnClick", Guard(function() Crafters.Whisper(first, name) end))
    end
    r.order:SetScript("OnClick", Guard(function() C.Ask(spell) end))
end

-- One of a guildmate's recipes, in the list of what they make: a line, two
-- across. Who makes it is in the heading, so a row is the recipe alone.
local function MakeRecipe(parent, width)
    local wide = math.floor((width - RECIPE_GAP) / 2)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(wide, RECIPE_ROW)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(32, 32)
    r.icon:SetPoint("LEFT", 0, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.nameRoom = wide - 46 - 80 - 12
    r.name = Style.Text(r, 14, "text", nil, true)
    r.name:SetPoint("LEFT", 46, 0)
    r.name:SetWidth(r.nameRoom)
    r.name:SetWordWrap(false)
    r.name:SetJustifyV("MIDDLE")
    r.order = Style.Button(r, "Order", "gilt", 80)
    r.order:SetPoint("RIGHT", 0, 0)
    Style.Rule(r, "BOTTOM", "line")
    -- The tooltip belongs to the picture and the name, as on a found row.
    r.hot = CreateFrame("Frame", nil, r)
    r.hot:SetPoint("LEFT")
    r.hot:SetSize(46, RECIPE_ROW)
    r.hot:EnableMouse(true)
    r.hot:SetScript("OnEnter", Guard(function(self)
        if not (r.item or r.spell) then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        if r.item then GameTooltip:SetItemByID(r.item) else GameTooltip:SetSpellByID(r.spell) end
        GameTooltip:Show()
    end))
    r.hot:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    return r
end

local function Recipe(list, entry, column)
    local r
    if column == 0 then
        r = Take(list, "recipe", MakeRecipe, RECIPE_ROW)
    else
        -- The second of a pair sits beside the first, on its line.
        local y = list.y
        r = Take(list, "recipe", MakeRecipe, 0)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", r:GetWidth() + RECIPE_GAP, -(y - RECIPE_ROW))
    end
    local spell = entry.row.spell
    r.item, r.spell = entry.row.item, spell
    r.icon:SetTexture((entry.row.item and Compat.ItemIcon(entry.row.item)) or select(2, Compat.SpellInfo(spell)))
    r.name:SetText(ItemTint(entry.row.item) .. entry.name .. "|r")
    r.hot:SetWidth(46 + math.min(r.name:GetStringWidth() or 0, r.nameRoom))
    r.order:SetScript("OnClick", Guard(function() C.Ask(spell) end))
end

local function MakePerson(parent, width)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(math.floor((width - 14) / 2), CARD_H)
    Style.Box(card, 6, "well", "cardLine")
    card.dot = Style.Dot(card, 9)
    card.dot:SetPoint("TOPLEFT", 13, -16)
    card.name = Style.Text(card, 14, "text", nil, true)
    card.name:SetPoint("TOPLEFT", 28, -11)
    card.name:SetWordWrap(false)
    card.where = Style.Text(card, 12, "muted")
    card.where:SetPoint("BOTTOMLEFT", card.name, "BOTTOMRIGHT", 0, 1)
    card.where:SetWordWrap(false)
    card.chips = {}
    card.more = Style.Text(card, 11, "muted")
    card.whisper = Style.Button(card, "Whisper", "plain", 84)
    card.whisper:SetHeight(24)
    card.whisper:SetPoint("TOPRIGHT", -12, -10)
    return card
end

-- A profession on a guildmate's card: its name and skill, to click.
local function ProfChip(card, k)
    local c = card.chips[k]
    if c then return c end
    c = CreateFrame("Button", nil, card)
    c:SetHeight(22)
    Style.Pill(c, nil, "line")
    c.text = Style.Text(c, 11, "text")
    c.text:SetPoint("CENTER")
    Style.Hover(c, 0, "pill")
    c:SetScript("OnClick", Guard(function(self)
        if not self.prof or self.prof.recipes == 0 then return end
        C.pick = { name = self.person.name, line = self.prof.line, label = self.prof.name }
        C.views.crafters.search:SetText("")
        C.views.crafters.search:ClearFocus()
        C.Paint()
    end))
    card.chips[k] = c
    return c
end

local function Person(list, p, roster, column)
    local card
    if column == 0 then
        card = Take(list, "person", MakePerson, CARD_H + 12)
    else
        -- The second of a pair sits beside the first, on its line.
        local y = list.y
        card = Take(list, "person", MakePerson, 0)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", card:GetWidth() + 14, -(y - CARD_H - 12))
    end
    card.dot:Paint(p.online and "green" or "lineStrong")
    card.name:SetText(Who(p.name, roster))
    card.where:SetText(DOT .. (p.online and (p.zone or "online") or ns.Crafters.Ago(p.seen)))
    local x, limit, left = 14, card:GetWidth() - 14, 0
    for k, prof in ipairs(p.profs) do
        local c = ProfChip(card, k)
        -- A gathering skill is shared in steps of 25: "125+". One not yet at 25 is its name alone.
        local words = C.ProfWords(prof, "  ")
        c.text:SetText(words)
        -- One with recipes to list is brighter: it opens them.
        c.text:SetTextColor(Style.Color(prof.recipes > 0 and "text" or "muted"))
        local w = TextWidth(c.text, #words * 6) + 16
        c.person, c.prof = p, prof
        if x + w > limit then
            c:Hide()
            left = left + 1
        else
            c:SetWidth(w)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", x, -42)
            c:Show()
            x = x + w + 6
        end
    end
    for k = #p.profs + 1, #card.chips do card.chips[k]:Hide() end
    card.more:SetText(left > 0 and ("+" .. left) or "")
    card.more:ClearAllPoints()
    card.more:SetPoint("TOPLEFT", x, -46)
    card.whisper:SetShown(p.online)
    card.whisper:SetScript("OnClick", Guard(function() ns.Crafters.Whisper(p) end))
end

local BACK_W = 84   -- the crafters' Back, at the end of the search row
local function PaintCrafters()
    local view = C.views.crafters
    local list = view.list
    local Crafters = ns.Crafters
    local on = CraftersOn()
    view.searchWell:SetShown(on)
    view.back:Hide()
    view.searchWell:SetWidth(view.fullW)
    Reset(list)
    C.right:SetText("")
    if not on then
        C.title:SetText("Guild crafters is off")
        C.sub:SetText("Who in the guild makes what shows here.")
        Note(list, "Guild crafters is off. Turn it on in Settings, under Professions: it shares your recipes with guildmates who have jsal.ui, and shows theirs here.")
        Close(list)
        C.foot:SetText("")
        return
    end
    local text = view.search:GetText()
    local typed = strtrim(text) ~= ""
    view.hint:SetShown(text == "" and not view.search:HasFocus())
    -- Typing goes back to the search of everyone's crafts.
    if typed then C.pick = nil end
    local sharing = Crafters.Count()
    local roster = Roster()
    C.title:SetText(("%d %s"):format(sharing, Plural(sharing, "guildmate shares their recipes", "guildmates share their recipes")))
    C.sub:SetText("Search what you need, then order it or whisper its maker.")
    C.foot:SetText("Click a profession to see what they make. Order adds it to Your orders, ready to post.")
    if not IsInGuild() then
        Note(list, "Guild crafters shows what your guildmates can make. Join a guild to use it.")
    elseif sharing == 0 then
        Note(list, "No recipes heard yet. Guildmates with jsal.ui share theirs once they've opened their profession windows, and their crafts show here as they come in.")
    elseif typed or C.pick then
        local found
        if C.pick then
            found = Crafters.Makes(C.pick.name, C.pick.line)
            local head = Head(list, nil, ("%s'S %s"):format(C.pick.name:upper(), C.pick.label:upper()), #found)
            for _, p in ipairs(Crafters.Sharing()) do
                if p.name == C.pick.name then
                    head.dot:Paint(p.online and "green" or "lineStrong")
                    head.dot:Show()
                    head.note:SetText(p.online and (p.zone and ("online" .. DOT .. p.zone) or "online") or Crafters.Ago(p.seen))
                    break
                end
            end
            view.back:Show()
            view.searchWell:SetWidth(view.fullW - BACK_W - 10)
            if #found == 0 then Note(list, "Nothing to list yet: the game is still loading their names.") end
        else
            found = Crafters.Search(text, 60)
            if #found == 0 then Note(list, "No guildmate makes anything by that name yet.") end
        end
        for i, entry in ipairs(found) do
            if C.pick then Recipe(list, entry, (i - 1) % 2) else Found(list, entry, roster) end
        end
    else
        local people = Crafters.Sharing()
        local online = 0
        for _, p in ipairs(people) do if p.online then online = online + 1 end end
        C.right:SetText(online .. " online")
        -- No count on the heading: the title and the tab already say how many share.
        Head(list, nil, "EVERYONE WHO SHARES")
        for i, p in ipairs(people) do Person(list, p, roster, (i - 1) % 2) end
    end
    Close(list)
end

---------------------------------------------------------------------------
-- The window.
---------------------------------------------------------------------------
-- The first tab is "To make": what you can make for others, not what's coming to you. Its key
-- stays "foryou", from its old name, so a saved tab still opens.
local TABS = { { "foryou", "To make" }, { "yours", "Your orders" }, { "crafters", "Crafters" } }
local PAINT = { foryou = PaintForYou, yours = PaintYours, crafters = PaintCrafters }

-- Marks the open tab on a bar of them, and puts their numbers on: what
-- you're making for someone (in gold), your own orders that aren't done yet
-- (in gold while one was sent to you and waits for Mark received), and the
-- guild's crafters. A number only when there's something to count. An order
-- sent to you counted on For you, whose page then said nothing waited on you.
local function PaintBar(bar)
    local O = OrdersOn() and ns.Orders or nil
    local making, sent = 0, 0
    if O then making, sent = O.WaitingOnMe() end
    local mine = O and O.Mine() or nil
    local function Some(n) return n and n > 0 and n or nil end
    bar:Set("foryou", nil, Some(O and making), making > 0)
    bar:Set("yours", nil, Some(mine and (#mine.waiting + #mine.making + #mine.sent)), sent > 0)
    bar:Set("crafters", nil, Some(CraftersOn() and ns.Crafters.Count()))
    bar:Pick(CurrentTab())
end

function C.PaintTabs()
    PaintBar(C.tabBar)
end

-- A name the game hadn't loaded leaves "..." where it's drawn: the game says when it has it, by either
-- of its two item events, and what is on screen is drawn again once for a burst of them. Heard only
-- until the next one comes (the paint that follows listens again if a name is still missing).
local ITEM_EVENTS = { "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }
local itemEars, itemQueued
function C.Listen()
    if not itemEars then
        itemEars = CreateFrame("Frame")
        itemEars:SetScript("OnEvent", Guard(function()
            if itemQueued then return end
            itemQueued = true
            Compat.After(0.5, function()
                itemQueued = false
                itemEars:UnregisterAllEvents()
                xpcall(C.Repaint, ns.Report)
            end)
        end))
    end
    for _, event in ipairs(ITEM_EVENTS) do pcall(itemEars.RegisterEvent, itemEars, event) end
end

-- A name the game hadn't loaded leaves "..." on a row: look again in a
-- moment, a few times at most (the item events above are what mostly brings it).
function C.Later(waiting)
    if not waiting then
        C.tries = 0
        return
    end
    C.Listen()
    C.tries = (C.tries or 0) + 1
    if C.tries > 5 or C.queued then return end
    C.queued = true
    Compat.After(1, function()
        C.queued = false
        xpcall(C.Repaint, ns.Report)
    end)
end

function C.Paint()
    if not C.page then return end
    local tab = CurrentTab()
    for key, view in pairs(C.views) do view:SetShown(key == tab) end
    PAINT[tab]()
    C.PaintTabs()
end

-- Repaints whichever size is on screen.
function C.Repaint()
    if Window.IsOpen("guildcrafts") then C.Paint() end
    if C.small and C.small:IsShown() then C.PaintSmall() end
end

-- Opens the window on a tab, in the size it was last left in. `full` asks
-- for the full one whatever it was (asking for something needs its card).
function C.Show(tab, full)
    if tab and PAINT[tab] then View().tab = tab end
    if full then View().compact = nil end
    if View().compact then
        Window.Close("guildcrafts")
        C.OpenSmall()
    else
        if C.small then C.small:Hide() end
        if C.page and Window.IsOpen("guildcrafts") then
            C.Paint()
        else
            Window.Open("guildcrafts", true)
        end
    end
end

-- The switch in a title bar: a small box and a word, left of the close cross.
local function ModeSwitch(bar, label, compact)
    local b = CreateFrame("Button", nil, bar)
    b:SetHeight(20)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetSize(12, 12)
    b.box:SetPoint("LEFT", 0, 0)
    Style.Border(b.box, "secondary")
    b.inner = b.box:CreateTexture(nil, "ARTWORK")
    b.inner:SetColorTexture(Style.Color("secondary"))
    -- The full window's switch shows a small window in a big one's corner; the
    -- small window's, a box filled out.
    if compact then
        b.inner:SetSize(6, 6)
        b.inner:SetPoint("TOPRIGHT", -1, -1)
    else
        b.inner:SetSize(8, 8)
        b.inner:SetPoint("CENTER")
    end
    b.label = Style.Text(b, 11, "secondary", nil, true)
    b.label:SetPoint("LEFT", b.box, "RIGHT", 6, 0)
    b.label:SetText(label)
    b:SetWidth(18 + TextWidth(b.label, #label * 6))
    b:SetPoint("RIGHT", bar, "RIGHT", -44, 0)
    b:SetScript("OnEnter", Guard(function(self) self.label:SetTextColor(Style.Color("text")) end))
    b:SetScript("OnLeave", Guard(function(self) self.label:SetTextColor(Style.Color("secondary")) end))
    b:SetScript("OnClick", Guard(function()
        View().compact = compact and true or nil
        C.Show()
    end))
    return b
end

local function BuildView(page, key, width, height)
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -TOP)
    view:SetSize(width, height)
    C.views[key] = view
    return view
end

Window.Page("guildcrafts", function(page)
    local width, height = page.contentWidth or Window.contentWidth, page.contentHeight or Window.contentHeight
    C.page, C.width = page, width
    C.title, C.sub = Window.Header(page, width - 200)
    C.right = Style.Text(page, 12, "muted")
    C.right:SetPoint("TOPRIGHT", page, "TOPLEFT", width, -6)
    C.right:SetJustifyH("RIGHT")
    C.tabBar = Style.Tabs(page, TABS, function(key) C.Show(key) end)
    C.tabBar:SetPoint("TOPLEFT", 0, -66)
    C.foot = Style.Text(page, 12, "muted")
    C.foot:SetPoint("BOTTOMLEFT", 0, 0)
    C.foot:SetWidth(width)
    C.foot:SetWordWrap(false)
    local bodyH = height - TOP - FOOT

    -- For you: the counts, then the list, a heading a state.
    local foryou = BuildView(page, "foryou", width, bodyH)
    Off(foryou, width)
    foryou.body = CreateFrame("Frame", nil, foryou)
    foryou.body:SetAllPoints()
    Boxes(foryou.body, width)
    foryou.boxes = foryou.body.boxes
    foryou.list = List(foryou.body, width, bodyH - BOX_H - 14)
    foryou.list.scroll:SetPoint("TOPLEFT", 0, -(BOX_H + 14))

    -- Your orders: the asking card, then the list. No counts here: the
    -- card has their place, and the headings count.
    local yours = BuildView(page, "yours", width, bodyH)
    Off(yours, width)
    yours.body = CreateFrame("Frame", nil, yours)
    yours.body:SetAllPoints()
    yours.list = List(yours.body, width, bodyH - ASK_H - 14)
    yours.list.scroll:SetPoint("TOPLEFT", 0, -(ASK_H + 14))
    BuildCard(yours, width)

    -- Crafters: the search, then what it finds or everyone who shares.
    local crafters = BuildView(page, "crafters", width, bodyH)
    crafters.searchWell = CreateFrame("Frame", nil, crafters)
    crafters.searchWell:SetPoint("TOPLEFT")
    crafters.searchWell:SetSize(width, 36)
    Style.Box(crafters.searchWell, 5, "well", "lineStrong")
    local search = CreateFrame("EditBox", nil, crafters.searchWell)
    search:SetAllPoints()
    search:SetTextInsets(12, 12, 0, 0)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    search:SetFont(Style.font, 14, "")
    search:SetTextColor(Style.Color("text"))
    search:SetScript("OnEscapePressed", Guard(function(self) self:ClearFocus() end))
    search:SetScript("OnEnterPressed", Guard(function(self) self:ClearFocus() end))
    crafters.searchWell:EnableMouse(true)
    crafters.searchWell:SetScript("OnMouseDown", Guard(function() search:SetFocus() end))
    crafters.search = search
    crafters.hint = Style.Text(crafters.searchWell, 13, "muted")
    crafters.hint:SetPoint("LEFT", 12, 0)
    crafters.hint:SetText("Search what you need: a bag, a potion, bracers")
    -- Back to everyone who shares, at the end of the search row, the search a little shorter for
    -- it while it shows: over the list's top right it was in the way of the first row and the
    -- scrolling.
    crafters.fullW = width
    crafters.back = Style.Button(crafters, "Back", "plain", BACK_W)
    crafters.back:SetHeight(36)
    crafters.back:SetPoint("TOPRIGHT", crafters, "TOPLEFT", width, 0)
    crafters.back:SetScript("OnClick", Guard(function()
        C.pick = nil
        C.Paint()
    end))
    crafters.list = List(crafters, width, bodyH - 46)
    crafters.list.scroll:SetPoint("TOPLEFT", 0, -46)
    search:SetScript("OnTextChanged", Guard(function() if C.views.crafters:IsShown() then xpcall(C.Paint, ns.Report) end end))
    search:SetScript("OnEditFocusGained", Guard(function() crafters.hint:Hide() end))
    search:SetScript("OnEditFocusLost", Guard(function() crafters.hint:SetShown(search:GetText() == "") end))

    local panel = page:GetParent()
    if panel and panel.bar then C.toCompact = ModeSwitch(panel.bar, "Compact", true) end
    page.Refresh = function() C.Paint() end
end, { width = 1000, height = 920 })

-- What the small window (CraftsSmall.lua) reads from here.
P.TABS, P.PaintBar, P.ModeSwitch = TABS, PaintBar, ModeSwitch

local function Slash()
    local on = OrdersOn() or CraftersOn()
    if not on then
        return ns.Print("Guild Crafts is off. Turn on Guild crafters or Guild orders in Settings, under Professions, then reload.")
    end
    C.Toggle()
end

-- Opens it, in the size it was left in; open already, closes it.
function C.Toggle()
    if C.small and C.small:IsShown() then return C.small:Hide() end
    if Window.IsOpen("guildcrafts") then return Window.Close("guildcrafts") end
    C.Show()
end
ns.Command("crafts", Slash)
ns.Command("orders", Slash)
