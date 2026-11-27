-- Guild Crafts' small window, to leave open while you play: a line an order, one button on it.
-- It draws with the parts in CraftsParts.lua and the full window's tabs and switch (Crafts.lua).
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

local C = ns.GuildCrafts
-- The parts shared by Guild Crafts' files (CraftsParts.lua), by the names they have there.
local P = C.Parts
local STATE, View, OrdersOn, CraftersOn, CurrentTab = P.STATE, P.View, P.OrdersOn, P.CraftersOn, P.CurrentTab
local Roster, Who, Whisper, ItemTint, Icon, TextWidth = P.Roster, P.Who, P.Whisper, P.ItemTint, P.Icon, P.TextWidth
local Mark, Quiet, List, Reset, Take, Close, MakeHead = P.Mark, P.Quiet, P.List, P.Reset, P.Take, P.Close, P.MakeHead
local HeadState, OrderHot, HotTo, Do, Finish, SentWhen = P.HeadState, P.OrderHot, P.HotTo, P.Do, P.Finish, P.SentWhen
local Ago = P.Ago
local TABS, PaintBar, ModeSwitch = P.TABS, P.PaintBar, P.ModeSwitch

---------------------------------------------------------------------------
-- The small window: the same three tabs, a line an order, one button on it.
-- It leaves out the counts, the tracks, the materials and the asking card
-- (a row's tooltip has the materials and the note; asking opens the full
-- window).
---------------------------------------------------------------------------
local SMALL_W, LINE, PERSON_LINE = 430, 46, 31
-- An order's line is a card, LINE tall, with this much under it.
local LINE_GAP = 6

local function MakeLine(parent, width)
    -- A small card, with its state's colour down its left edge.
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, LINE)
    Style.Box(r, 6, "well", "cardLine")
    r.edge = Style.Edge(r, 6)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(28, 28)
    r.icon:SetPoint("LEFT", 13, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.l1 = Style.Text(r, 13, "text", nil, true)
    r.l1:SetPoint("TOPLEFT", 51, -7)
    r.l1:SetWidth(width - 51 - 106)
    r.l1:SetWordWrap(false)
    r.l2 = Style.Text(r, 11, "muted")
    r.l2:SetPoint("TOPLEFT", 51, -26)
    r.l2:SetWidth(width - 51 - 106)
    r.l2:SetWordWrap(false)
    r.main = Style.Button(r, "", "primary", 80)
    r.main:SetHeight(26)
    r.main:SetPoint("RIGHT", -10, 0)
    r.lesser = Quiet(r)
    r.lesser:SetPoint("RIGHT", -12, 0)
    OrderHot(r):SetPoint("LEFT", 9, 0)
    r.hot:SetHeight(LINE)
    return r
end

-- One order in the small window. `button` = { label, fn, main }. `second` is
-- the line under the name, or a list of ways to say it, longest first: the
-- first that fits whole is shown, the last if none does.
local function Line(list, order, state, second, button)
    local r = Take(list, "line", MakeLine, LINE + LINE_GAP)
    r.order = order
    r.edge:Paint(STATE[state])
    r.icon:SetTexture(Icon(order))
    local recipe = ns.Orders.Recipe(order.spell)
    r.l1:SetText(ItemTint(recipe and recipe.item) .. (ns.Orders.Name(order) or "...") .. "|r"
        .. ((recipe and recipe.item) and ("  " .. Style.Tint("secondary") .. "×" .. (order.n or 1) .. "|r") or ""))
    HotTo(r, 42, r.l1)
    if type(second) == "table" then
        for i, words in ipairs(second) do
            r.l2:SetText(words)
            if i == #second or TextWidth(r.l2, 0) <= r.l2:GetWidth() then break end
        end
    else
        r.l2:SetText(second)
    end
    r.main:SetShown(button ~= nil and button[3] == true)
    r.lesser:SetShown(button ~= nil and button[3] ~= true)
    if button then
        local b = button[3] and r.main or r.lesser
        b:SetLabel(button[1])
        if button[3] then b:SetWidth(TextWidth(b.label, #button[1] * 7) + 28) end
        b:SetScript("OnClick", Guard(button[2]))
    end
    return r
end

local function MakeSmallNote(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 54)
    f.text = Style.Text(f, 12, "muted")
    f.text:SetPoint("TOPLEFT", 0, -8)
    f.text:SetWidth(width)
    return f
end

local function MakeTail(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 68)
    f.mark = Mark(f, 9)
    f.mark:SetPoint("TOPLEFT", 0, -11)
    f.mark:Set("done")
    f.text = Style.Text(f, 10, "muted", nil, true)
    f.text:SetPoint("TOPLEFT", 16, -9)
    f.ask = CreateFrame("Button", nil, f)
    f.ask:SetPoint("TOPLEFT", 0, -34)
    f.ask:SetSize(width, 30)
    f.ask.edges = { Style.Box(f.ask, 5, "well", "cardLine").line }
    f.ask.label = Style.Text(f.ask, 12, "gold", nil, true)
    f.ask.label:SetPoint("CENTER")
    f.ask.label:SetText("+  Ask the guild for something")
    f.ask:SetScript("OnEnter", Guard(function(self) Style.SetBorder(self.edges, "gold") end))
    f.ask:SetScript("OnLeave", Guard(function(self) Style.SetBorder(self.edges, "cardLine") end))
    f.ask:SetScript("OnClick", Guard(function() C.Show("yours", true) end))
    return f
end

-- Under a list of orders: how many were received lately, and the way to ask for one.
local function Tail(list, done, say)
    list.y = list.y + 2
    local f = Take(list, "tail", MakeTail, done > 0 and 68 or 44)
    f.mark:SetShown(done > 0)
    f.text:SetText(done > 0 and (Style.Tint("green") .. "RECEIVED|r   " .. Style.Tint("text") .. done .. "|r     " .. say) or "")
    f.ask:ClearAllPoints()
    f.ask:SetPoint("TOPLEFT", 0, done > 0 and -34 or -10)
end

-- The full window's step names, with no grey line: the small window keeps to a line a thing.
local function SmallHead(list, state, title, n)
    list.y = list.y + (list.y > 0 and 8 or 0)
    local h = Take(list, "head", MakeHead, 22)
    HeadState(h, state, title, n)
    h.text:SetText(Style.Tint(state and STATE[state] or "gold") .. title .. "|r" .. (n and ("   " .. Style.Tint("text") .. n .. "|r") or ""))
end

local function Mats(order, mine)
    if order.have then return Style.Tint("green") .. (mine and "you have the materials" or "has the materials") .. "|r" end
    return Style.Tint("gold") .. (mine and "you need the materials" or "needs the materials") .. "|r"
end

local SMALL_DOT = "  ·  "
-- The line for an order sent over a week ago that nobody marked received: who it went to or came
-- from, then the note, shorter as the room asks ("to" or "from" before the name, `who`).
local function OverAWeek(who)
    return { who .. SMALL_DOT .. "over a week, never marked received", who .. SMALL_DOT .. "over a week, not received",
             who .. SMALL_DOT .. "over a week" }
end

-- The line for an order on its way: who it went to or came from, then how and when it was sent,
-- shorter as the room asks: "handed over in a trade 8 days ago", "traded 8 days ago", "8 days ago".
local function SentLine(who, order)
    local when = Ago(order.e)
    return { who .. SMALL_DOT .. SentWhen(order), who .. SMALL_DOT .. (order.s == "m" and "mailed " or "traded ") .. when,
             who .. SMALL_DOT .. when }
end

local function SmallForYou(list)
    local O = ns.Orders
    local me, roster = O.ForMe(), Roster()
    O.Looked()
    local function Second(o)
        return "for " .. Who(o.by, roster) .. (o.on and (SMALL_DOT .. "on " .. ItemTint(o.on) .. (Compat.ItemName(o.on) or "an item") .. "|r") or "")
            .. SMALL_DOT .. Mats(o)
    end
    if #me.todo > 0 then
        SmallHead(list, "todo", "BEING MADE", #me.todo)
        for _, o in ipairs(me.todo) do
            local id, by = o.id, o.by
            local finish = Finish(o)
            -- An item has no button of its own (a letter or a trade sends it): Whisper, to arrange one.
            Line(list, o, "todo", Second(o), finish and { finish[1], finish[2], true }
                or { "Whisper", function() Whisper(by, Roster()) end })
        end
    end
    if #me.waiting > 0 then
        SmallHead(list, "waiting", "ASKED", #me.waiting)
        for _, o in ipairs(me.waiting) do
            local id = o.id
            -- One that binds to whoever makes it can't be accepted (it would bind to you): it says so, no button.
            if O.Binds(o.spell) then
                Line(list, o, "waiting", Second(o) .. SMALL_DOT .. "binds to whoever makes it")
            else
                Line(list, o, "waiting", Second(o), { "Accept", function() Do(O.Accept, id) end, true })
            end
        end
    end
    -- One sent over a week ago and never marked received is under SENT too, saying so.
    if #me.sent + #me.unconfirmed > 0 then
        SmallHead(list, "sent", "SENT", #me.sent + #me.unconfirmed)
        for _, o in ipairs(me.sent) do Line(list, o, "sent", SentLine("to " .. Who(o.by, roster), o)) end
        for _, o in ipairs(me.unconfirmed) do Line(list, o, "unconfirmed", OverAWeek("to " .. Who(o.by, roster))) end
    end
    if #me.todo + #me.waiting + #me.sent + #me.unconfirmed == 0 then
        Take(list, "note", MakeSmallNote, 54).text:SetText("No orders for you right now. When a guildmate orders something you can make, it shows here.")
    end
    Tail(list, #me.done, "made by you, lately")
end

local function SmallYours(list)
    local O = ns.Orders
    local mine, roster = O.Mine(), Roster()
    if #mine.waiting > 0 then
        SmallHead(list, "waiting", "ASKED", #mine.waiting)
        for _, o in ipairs(mine.waiting) do
            local recipe = O.Recipe(o.spell)
            local people = ns.Crafters and ns.Crafters.ForItem and ns.Crafters.ForItem(recipe.item or -o.spell) or {}
            local maker = people[1] and people[1].online and people[1].name or nil
            local id = o.id
            Line(list, o, "waiting", maker and (Who(maker, roster) .. " makes this, online") or "nobody has accepted it yet",
                { "Cancel", function() Do(O.Cancel, id) end })
        end
    end
    if #mine.making > 0 then
        SmallHead(list, "making", "BEING MADE", #mine.making)
        for _, o in ipairs(mine.making) do
            local id = o.id
            Line(list, o, "making", Who(o.c, roster) .. " is making it", { "Mark received", function() Do(O.GotIt, id) end, true })
        end
    end
    if #mine.sent + #mine.unconfirmed > 0 then
        SmallHead(list, "got", "SENT", #mine.sent + #mine.unconfirmed)
        for _, o in ipairs(mine.sent) do
            local id = o.id
            Line(list, o, "got", SentLine("from " .. Who(o.c, roster), o), { "Mark received", function() Do(O.GotIt, id) end, true })
        end
        for _, o in ipairs(mine.unconfirmed) do
            local id = o.id
            Line(list, o, "unconfirmed", OverAWeek("from " .. Who(o.c or "a guildmate", roster)), { "Mark received", function() Do(O.GotIt, id) end })
        end
    end
    if #mine.waiting + #mine.making + #mine.sent + #mine.unconfirmed == 0 then
        Take(list, "note", MakeSmallNote, 54).text:SetText("You have no open orders.")
    end
    Tail(list, #mine.done, "received lately")
end

local function MakeSmallFound(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, LINE)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(28, 28)
    r.icon:SetPoint("TOPLEFT", 0, -8)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Style.Text(r, 13, "text", nil, true)
    r.name:SetPoint("TOPLEFT", 38, -6)
    r.name:SetWidth(width - 38 - 80)
    r.name:SetWordWrap(false)
    r.who = Style.Text(r, 11, "muted")
    r.who:SetPoint("TOPLEFT", 38, -25)
    r.who:SetWidth(width - 38 - 80)
    r.who:SetWordWrap(false)
    r.order = Style.Button(r, "Order", "gilt", 68)
    r.order:SetHeight(26)
    r.order:SetPoint("RIGHT", 0, 1)
    Style.Rule(r, "BOTTOM", "line")
    return r
end

local function MakePersonLine(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, PERSON_LINE)
    r.dot = Style.Dot(r, 8)
    r.dot:SetPoint("LEFT", 1, 0)
    r.name = Style.Text(r, 12, "text", nil, true)
    r.name:SetPoint("LEFT", 16, 0)
    r.name:SetJustifyV("MIDDLE")
    r.profs = Style.Text(r, 11, "muted")
    r.profs:SetPoint("RIGHT", 0, 0)
    r.profs:SetJustifyH("RIGHT")
    r.profs:SetWidth(width - 140)
    r.profs:SetWordWrap(false)
    Style.Rule(r, "BOTTOM", "line")
    return r
end

local function SmallCrafters(list)
    local Crafters, small = ns.Crafters, C.small
    local text = small.search:GetText()
    local typed = strtrim(text) ~= ""
    small.hint:SetShown(text == "" and not small.search:HasFocus())
    local roster = Roster()
    if Crafters.Count() == 0 then
        Take(list, "note", MakeSmallNote, 54).text:SetText("No recipes heard yet. Guildmates with jsal.ui share theirs once they've opened their profession windows.")
    elseif typed then
        local found = Crafters.Search(text, 30)
        if #found == 0 then Take(list, "note", MakeSmallNote, 54).text:SetText("No guildmate makes anything by that name yet.") end
        for _, entry in ipairs(found) do
            local r = Take(list, "found", MakeSmallFound, LINE)
            r.icon:SetTexture((entry.row.item and Compat.ItemIcon(entry.row.item)) or select(2, Compat.SpellInfo(entry.row.spell)))
            r.name:SetText(ItemTint(entry.row.item) .. entry.name .. "|r")
            local first = entry.people[1]
            r.who:SetText(Who(first.name, roster) .. (#entry.people > 1 and (" and %d more"):format(#entry.people - 1) or "")
                .. SMALL_DOT .. (first.online and "online" or Crafters.Ago(first.seen)))
            local spell = entry.row.spell
            r.order:SetScript("OnClick", Guard(function()
                C.Show("yours", true)
                C.Ask(spell)
            end))
        end
    else
        local people = Crafters.Sharing()
        -- No count on the heading: the tab already says how many share.
        SmallHead(list, nil, "EVERYONE WHO SHARES")
        for _, p in ipairs(people) do
            local r = Take(list, "person", MakePersonLine, PERSON_LINE)
            r.dot:Paint(p.online and "green" or "lineStrong")
            r.name:SetText(p.online and Who(p.name, roster) or (Style.Tint("muted") .. p.name .. "|r"))
            local words = {}
            for _, prof in ipairs(p.profs) do words[#words + 1] = C.ProfWords(prof, " ") end
            r.profs:SetText(table.concat(words, SMALL_DOT))
        end
    end
end

local SMALL = { foryou = SmallForYou, yours = SmallYours, crafters = SmallCrafters }

function C.PaintSmall()
    local small = C.small
    if not small then return end
    local tab = CurrentTab()
    PaintBar(small.tabBar)
    local list = small.list
    Reset(list)
    local searching = tab == "crafters" and CraftersOn()
    small.searchWell:SetShown(searching)
    list.scroll:ClearAllPoints()
    list.scroll:SetPoint("TOPLEFT", 0, searching and -74 or -40)
    if tab == "crafters" then
        if CraftersOn() then
            SmallCrafters(list)
        else
            Take(list, "note", MakeSmallNote, 54).text:SetText("Guild crafters is off. Turn it on in Settings, under Professions.")
        end
    elseif OrdersOn() then
        SMALL[tab](list)
    else
        Take(list, "note", MakeSmallNote, 54).text:SetText("Guild orders are off. Turn them on in Settings, under Professions, to ask the guild for a craft here.")
    end
    Close(list)
    -- As tall as what's in it, within reason.
    local body = math.max(60, math.min(520, list.y + 6))
    list.scroll:SetHeight(body)
    small:SetHeight(32 + 10 + (searching and 74 or 40) + body + 10)
end

local function BuildSmall()
    local f = Style.Panel("jsalUIGuildCraftsSmall", SMALL_W, 400, "Guild Crafts")
    C.small = f
    -- Hung by its top left corner, so it grows and shrinks downwards as its list does, and
    -- the title bar stays where it was put. (A dragged window is left hung by whichever
    -- point the game picks: it's hung again by its corner once the drag ends.)
    local saved = View().at
    local left = type(saved) == "table" and tonumber(saved.left) or (UIParent:GetWidth() / 2 - SMALL_W / 2)
    local top = type(saved) == "table" and tonumber(saved.top) or (UIParent:GetHeight() / 2 + 220)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    f.bar:HookScript("OnDragStop", Guard(function()
        local x, y = f:GetLeft(), f:GetTop()
        if not (x and y) then return end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        View().at = { left = x, top = y }
    end))
    f.toFull = ModeSwitch(f.bar, "Full size", false)
    local inner = CreateFrame("Frame", nil, f)
    inner:SetPoint("TOPLEFT", 14, -42)
    inner:SetPoint("BOTTOMRIGHT", -14, 10)
    local width = SMALL_W - 28
    f.tabBar = Style.Tabs(inner, TABS, function(key)
        View().tab = key
        C.PaintSmall()
    end, nil, true)
    f.tabBar:SetPoint("TOPLEFT", 0, 0)
    -- The Crafters tab's search.
    f.searchWell = CreateFrame("Frame", nil, inner)
    f.searchWell:SetPoint("TOPLEFT", 0, -38)
    f.searchWell:SetSize(width, 30)
    Style.Box(f.searchWell, 5, "well", "lineStrong")
    local search = CreateFrame("EditBox", nil, f.searchWell)
    search:SetAllPoints()
    search:SetTextInsets(10, 10, 0, 0)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    search:SetFont(Style.font, 13, "")
    search:SetTextColor(Style.Color("text"))
    search:SetScript("OnEscapePressed", Guard(function(self) self:ClearFocus() end))
    search:SetScript("OnEnterPressed", Guard(function(self) self:ClearFocus() end))
    f.searchWell:EnableMouse(true)
    f.searchWell:SetScript("OnMouseDown", Guard(function() search:SetFocus() end))
    f.search = search
    f.hint = Style.Text(f.searchWell, 12, "muted")
    f.hint:SetPoint("LEFT", 10, 0)
    f.hint:SetText("Search what you need")
    search:SetScript("OnTextChanged", Guard(function() xpcall(C.PaintSmall, ns.Report) end))
    search:SetScript("OnEditFocusGained", Guard(function() f.hint:Hide() end))
    search:SetScript("OnEditFocusLost", Guard(function() f.hint:SetShown(search:GetText() == "") end))
    f.list = List(inner, width, 300)
    f.list.scroll:SetPoint("TOPLEFT", 0, -40)
end

function C.OpenSmall()
    if not C.small then BuildSmall() end
    C.PaintSmall()
    C.small:Show()
    C.small:Raise()
end

-- An order changed: the small window isn't one of the dashboard's pages, so
-- it's told here.
if ns.Orders then
    ns.Orders.OnChange = function()
        if C.small and C.small:IsShown() then xpcall(C.PaintSmall, ns.Report) end
    end
end
