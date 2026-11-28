-- The Professions page: your professions as a row of tabs along the top, each its name, your skill ("268 / 300")
-- and a thin gold bar of it, the chosen one lit, "Guild crafters · who makes what" at the row's right end; then
-- two cards side by side: DO THIS NOW (the step in hand, how many, what to do
-- first, and its materials with what you have of each) and the money card (YOUR LEVELING PATH TO 300, the Most profit
-- | Cheapest switch, the Cost, the Return and the Loss or Profit, the Sell number, where the prices came from and
-- "Breakdown ›", which opens the receipt taken apart in the side sheet). Under them the road on one row: a round sign
-- a step at the skill it reaches, the one you're on filled gold, the cap ringed gold, the name under it, how many
-- and what to do first, and the "+" that puts the step on the shopping list; where it forks, a gold bracket over the
-- forked stops with the ways as small pills above it. Last, everything the road takes to the cap in columns by
-- where it comes from, with the way to put the road on the shopping list. The road is the one road
-- (Professions.OneRoad): the cheapest way, or the one counting what its crafts sell for, the same as Crafting
-- profit's; a flip of the switch, a way picked and the Sell number are one message (Professions.RoadChanged) the
-- profession panel hears too. The recipes you know are the ones seen the last time its profession window was open.
-- Fishing, which has no crafts, has a button in the row too, and its own cards and road (FishingPage.lua).
-- At a profession's cap, with no rank after it, the cards and the road give way to what's left to do there:
-- recipes to find, its crafts for endgame and what's worth making (AtCapPage.lua).
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window, Professions, Road = ns.Style, ns.Compat, ns.Window, ns.Professions, ns.Road

---------------------------------------------------------------------------
-- The page's parts. Each is made once, as the page first opens, and painted again with each drawing of it.
---------------------------------------------------------------------------
-- A card's inner padding, and the room between the page's blocks.
local PAD, GAP = 16, 14
-- Down the top: the row of your professions (a tab's height, and its skill's bar along its foot), and where the
-- two cards start under it.
local TAB_H, TAB_BAR = 40, 3
local BODY_Y = TAB_H + GAP
-- The two cards: the left one's share of the width (1.15 to 1), and the room between them.
local NOW_SHARE, CARDS_GAP = 0.535, 16
-- Fishing's cards keep their own width.
local FISH_CARD_W = 496
-- A card's heading line, a line of 13 and of 12 px words, a stop's round sign, the "+" that puts a step on the
-- shopping list.
local HEAD_LINE, LINE13, LINE12, DOT, PLUS = 26, 17, 15, 32, 20
-- A small chip's height ("you are here"), where it has a row of its own.
local MARK_H = 16
-- The least a stop's column is, and how far a turn of the wheel moves the road where it runs past the card.
local MIN_COL, WHEEL = 96, 120
-- Over a fork's stops: the ways' pills, then the bracket, then the stops.
local PILLS_H, BRACKET_H = 26, 8
local FORK_H = PILLS_H + 6 + BRACKET_H + 6
-- The materials at the foot: a line with its thin bar under it, the columns (and the room between them), a
-- column's heading.
local SRC_ROW, SRC_COLS, SRC_GAP, SRC_HEAD = 24, 4, 22, 24
-- The fewest rows a column of it lists before "and N more" (all of them where it has no more than that).
local SRC_LEAST = 3
-- The line under the last card: the nearest trainer, and how old the bank's count is.
local FOOT_LINE = 22
-- A material counted from the bank is said to be as old as the bank's count, past a day.
local DAY = 86400

local function Now() return (Compat.ServerTime and Compat.ServerTime()) or (time and time()) or 0 end

-- When the bank was last open, for "bank checked N days ago": what's in it is counted as the game last saw it.
local bankWatch = CreateFrame("Frame")
pcall(bankWatch.RegisterEvent, bankWatch, "BANKFRAME_OPENED")
bankWatch:SetScript("OnEvent", Guard(function()
    if type(ns.char) == "table" then ns.char.bankSeen = Now() end
end))

-- The road was planned afresh from your skill each time, you always at its start, so the steps you've passed are
-- kept per profession: the one that was next, once your skill reaches its end. A new rank starts the list again.
local PASSED_MOST = 40
local function Passed(line, floor, skill, first)
    -- Kept in memory instead while a beta pretends a side or a skill (Pretend.Kept).
    local all = ns.Pretend and ns.Pretend.Kept and ns.Pretend.Kept("profRoad")
    if not all then
        all = type(ns.char.profRoad) == "table" and ns.char.profRoad or {}
        ns.char.profRoad = all
    end
    local r = all[line]
    if type(r) ~= "table" or r.floor ~= floor or type(r.passed) ~= "table" then
        r = { floor = floor, passed = {} }
        all[line] = r
    end
    local was = r.next
    -- A step that ends where it starts (a rod that gives no point) is never behind you: it's in hand until it's
    -- made, and then it's off the road.
    if type(was) == "table" and type(was.to) == "number" and was.to <= skill and (tonumber(was.from) or 0) < was.to then
        local last = r.passed[#r.passed]
        if not last or last.to < was.to then r.passed[#r.passed + 1] = was end
    end
    -- None ahead of you: a plan changed, or the skill went back.
    while #r.passed > 0 and (r.passed[#r.passed].to or 0) > skill do table.remove(r.passed) end
    while #r.passed > PASSED_MOST do table.remove(r.passed, 1) end
    local spell = first and first.recipe and first.recipe.spell
    if spell then
        -- The same step as before keeps where it started and its most crafts.
        local same = type(was) == "table" and was.spell == spell and was.to == first.to
        r.next = { spell = spell, to = first.to, from = same and math.min(was.from, first.from) or first.from,
                   crafts = same and math.max(was.crafts or 0, first.crafts) or first.crafts }
    else
        r.next = nil
    end
    return r.passed, r.next
end

-- A passed step's recipe, by its spell.
local function RecipeOf(line, spell)
    for _, recipe in ipairs(Professions.Recipes(line) or {}) do
        if recipe.spell == spell then return recipe end
    end
end

-- How wide words are, on a hidden text of their size. The game's GetText() gives nil for an empty text, so
-- words may be nil: that's no width.
local function Measure(ruler, words)
    words = words or ""
    ruler:SetText(words)
    return Style.Wide(ruler, #words * 7)
end

-- How a name breaks onto lines, word by word as the game breaks it: Lines(room) is how many lines it takes `room`
-- wide, `two` the least room that keeps it to two, `total` its width on one line.
local function Breaks(ruler, text)
    local widths = {}
    for word in text:gmatch("%S+") do widths[#widths + 1] = Measure(ruler, word) end
    local space = math.max(1, Measure(ruler, "a b") - Measure(ruler, "ab"))
    local most, total = 0, 0
    for _, w in ipairs(widths) do most, total = math.max(most, w), total + w end
    total = total + space * math.max(0, #widths - 1)
    local b = { total = total }
    function b.Lines(room)
        local n, at = 1, 0
        for _, w in ipairs(widths) do
            if at == 0 then
                at = w
            elseif at + space + w <= room then
                at = at + space + w
            else
                n, at = n + 1, w
            end
        end
        return n
    end
    local room = math.max(most, math.ceil(total / 2))
    while b.Lines(room) > 2 and room < total do room = room + 2 end
    b.two = room
    return b
end

-- How many lines words `wide` take in `room`, as Wrap lays them: a quarter of a line more than their width, for
-- where the breaks fall.
local function WrapLines(wide, room)
    if wide <= room then return 1 end
    return math.ceil((wide + room / 4) / room)
end

-- Words on a text `room` wide at most: on one line where they fit, else on as many as they take, each `lineH`
-- tall, never cut, the height said outright so what's under starts below the last line. Returns the height and
-- the width they take.
local function Wrap(text, words, room, lineH)
    words = words or ""
    text:SetWidth(0)
    text:SetHeight(0)
    text:SetWordWrap(false)
    text:SetText(words)
    local wide = Style.Wide(text, #words * 7)
    if wide <= room then return lineH, wide end
    local h = lineH * WrapLines(wide, room)
    text:SetWidth(room)
    text:SetWordWrap(true)
    text:SetHeight(h)
    return h, room
end

-- Words that do something, in gold, lighter under the pointer: "show on map", "map".
local function Link(parent, size, words)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, size, "gold")
    b.text:SetPoint("LEFT")
    b.text:SetWordWrap(false)
    function b:Say(text)
        self.text:SetText(text)
        self.wide = Style.Wide(self.text, #text * 7)
        self:SetSize(self.wide, size + 4)
    end
    b:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("goldHover")) end))
    b:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    b:SetScript("OnClick", Guard(function(self) if self.go then self.go() end end))
    b:Say(words or "")
    return b
end

-- The number sold at auction, typed: "Sell [10] of each at auction, the rest to a vendor". It becomes the number if
-- it's a whole one from 0 to Professions.MOST_COPIES; the road is worked out again from it on Enter or on leaving
-- the box, not with each key. Drawn again as the page is (item names loading), and never hidden for it, so a click
-- into it keeps the cursor.
local function SellRow(parent)
    local sell = CreateFrame("Frame", nil, parent)
    sell:SetHeight(26)
    sell.before = Style.Text(sell, 13, "secondary")
    sell.before:SetPoint("LEFT", 0, 0)
    sell.before:SetText("Sell")
    sell.box = Style.Field(sell, 42, true)
    sell.box.well:SetPoint("LEFT", sell.before, "RIGHT", 10, 0)
    sell.after = Style.Text(sell, 13, "secondary")
    sell.after:SetPoint("LEFT", sell.box.well, "RIGHT", 10, 0)
    sell.after:SetText("of each at auction, the rest to a vendor")
    local function TakeCopies(text)
        local digits = tostring(text or ""):match("^%s*(%d+)%s*$")
        local n = digits and tonumber(digits)
        if n and n <= Professions.MOST_COPIES then
            Professions.SetCopies(n)
        end
        sell.box:SetText(tostring(Professions.Copies()))
    end
    sell.box:SetScript("OnEnterPressed", Guard(function(self)
        TakeCopies(self:GetText())
        self:ClearFocus()
    end))
    sell.box:SetScript("OnEditFocusLost", Guard(function(self) TakeCopies(self:GetText()) end))
    function sell:Fill()
        if not self.box:HasFocus() then self.box:SetText(tostring(Professions.Copies())) end
    end
    return sell
end

---------------------------------------------------------------------------
-- The receipt's breakdown, in the side sheet (Style.Sheet) its line opens, SHEET_W wide over the page's right side.
-- Its title says the way and how far ("Cheapest way, to 300"); under it how many crafts from where, and the way
-- taken at the fork; then the Cheapest | Most profit switch, MATERIALS, PATTERNS and WHAT YOU GET BACK, each
-- with its total at its heading's right and a line a thing, and pinned at its foot, never scrolling: the Cost, the
-- Return and the Profit or Loss, what the return is after and where the prices came from. A long road's lines
-- scroll above the foot. Its numbers are the page's own, worked out with the road (Professions.Bill); a drawing of
-- the sheet only lays them out. Its parts are made the first time it opens, then reused.
---------------------------------------------------------------------------
local SHEET_W, SHEET_KEY = 460, "professions"
-- A line: its picture, the name (on two lines where it's long, never cut) and its tag, its count and price muted,
-- its sum at the right, and a quiet line under it. SPARE is the least room between two things on a line.
local ROW_PAD, ICON, TEXT_X, SPARE, LINE1, HEAD_H, HEAD_AIR = 7, 20, 28, 12, 18, 30, 12
-- What the sheet shows, set by the page with each drawing of its road: nil where the road has no receipt.
local shown
-- The sheet's parts, made at its first opening.
local bits

-- Copper as the sheet writes it: the game's coins, or a plain 0.
local function Coins(c)
    c = math.floor((c or 0) + 0.5)
    if c <= 0 then return "0" end
    return Compat.Money(c)
end

local function MakeRow(body)
    local r = CreateFrame("Frame", nil, body)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("TOPLEFT", 0, -ROW_PAD)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Style.Text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", TEXT_X, -(ROW_PAD + 2))
    r.name:SetJustifyH("LEFT")
    r.tag = Style.Tag(r, "", nil, true)
    r.cost = Style.Text(r, 13, "text")
    r.cost:SetPoint("TOPRIGHT", 0, -(ROW_PAD + 2))
    r.cost:SetJustifyH("RIGHT")
    r.cost:SetWordWrap(false)
    r.detail = Style.Text(r, 12, "muted")
    r.detail:SetJustifyH("RIGHT")
    r.detail:SetWordWrap(false)
    r.sub = Style.Text(r, 12, "muted")
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(true)
    -- "show on map" at the right of the line under, for a pattern a vendor sells: the map pin on them.
    r.pin = CreateFrame("Button", nil, r)
    r.pin.text = Style.Text(r.pin, 12, "muted")
    r.pin.text:SetPoint("RIGHT")
    r.pin.text:SetText("show on map")
    r.pin:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    r.pin:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("muted")) end))
    r.pin:SetScript("OnClick", Guard(function(self) if self.go then self.go() end end))
    Style.ItemTip(r, nil, nil, 0, true)
    return r
end

-- Lays a line out `width` wide, the sums' column `costCol` wide at its right, from `s`: { item or spell, icon,
-- name, colour (six hex digits, for an item's quality), tag, detail, cost, costTone, sub, pin }. Returns its height.
local function LayRow(r, width, costCol, s)
    r:SetWidth(width)
    r.item, r.spell = s.item, s.spell
    r.icon:SetTexture(s.icon)
    r.cost:SetText(s.cost or "")
    r.cost:SetTextColor(Style.Color(s.costTone or "text"))
    r.detail:SetText(s.detail or "")
    r.detail:ClearAllPoints()
    r.detail:SetPoint("TOPRIGHT", -(costCol + SPARE), -(ROW_PAD + 3))
    local detailW = s.detail and Style.Wide(r.detail, #s.detail * 6) or 0
    r.tag:SetShown(s.tag ~= nil)
    if s.tag then r.tag:Say(s.tag) end
    local tagW = s.tag and (r.tag.wide + 6) or 0
    -- The name's room: what the tag, the count and the sum leave, with SPARE clear of each.
    local room = math.max(60, width - TEXT_X - tagW - (detailW > 0 and (detailW + SPARE) or 0) - costCol - SPARE)
    r.name:SetWidth(0)
    r.name:SetHeight(0)
    r.name:SetWordWrap(false)
    r.name:SetText(s.colour and ("|cff%s%s|r"):format(s.colour, s.name) or s.name)
    local wide = Style.Wide(r.name, #s.name * 7)
    local nameH = LINE1
    if wide > room then
        -- On as many lines as it takes, with a line in hand for where the words break, its height said outright so
        -- the line under it starts below its last line.
        local tall = r.name:GetStringHeight()
        nameH = math.max(LINE1 * math.ceil((wide + room / 4) / room), type(tall) == "number" and tall or 0)
        r.name:SetWidth(room)
        r.name:SetWordWrap(true)
        r.name:SetHeight(nameH)
        wide = room
    end
    r.tag:ClearAllPoints()
    r.tag:SetPoint("TOPLEFT", TEXT_X + wide + 6, -(ROW_PAD + 1))
    local y = ROW_PAD + 2 + nameH
    r.pin:SetShown(s.pin ~= nil)
    r.pin.go = s.pin
    r.sub:SetShown(s.sub ~= nil)
    if s.sub then
        local pinW = 0
        if s.pin then
            pinW = Style.Wide(r.pin.text, 76)
            r.pin:SetSize(pinW, 16)
            r.pin:ClearAllPoints()
            r.pin:SetPoint("TOPRIGHT", 0, -(y + 2))
        end
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", TEXT_X, -(y + 2))
        -- On as many lines as it takes, as the name is.
        local subRoom = width - TEXT_X - (s.pin and (pinW + SPARE) or 0) - SPARE
        r.sub:SetWidth(0)
        r.sub:SetHeight(0)
        -- Each of its own lines (a "\n" in it) measured alone, and as many lines as each takes added up.
        local lines = 0
        for line in (s.sub .. "\n"):gmatch("(.-)\n") do
            r.sub:SetText(line)
            local wide = Style.Wide(r.sub, #line * 6)
            lines = lines + (wide > subRoom and math.ceil((wide + subRoom / 4) / subRoom) or 1)
        end
        r.sub:SetText(s.sub)
        local tall = r.sub:GetStringHeight()
        local subH = math.max(16 * lines, type(tall) == "number" and tall or 0)
        r.sub:SetWidth(subRoom)
        r.sub:SetHeight(subH)
        y = y + 2 + subH
    end
    y = y + ROW_PAD
    r:SetHeight(y)
    return y
end

-- The sheet's parts on its body, line and foot: made once.
local function MakeBits(sheet)
    bits = { heads = {}, rows = {} }
    local body, foot = sheet.body, sheet.foot
    function bits.Head(i)
        local h = bits.heads[i]
        if h then return h end
        h = CreateFrame("Frame", nil, body)
        h:SetHeight(HEAD_H)
        h.title = Style.Text(h, 12, "gold", nil, true)
        h.title:SetPoint("BOTTOMLEFT", 0, 8)
        h.total = Style.Text(h, 13, "text", nil, true)
        h.total:SetPoint("BOTTOMRIGHT", 0, 7)
        h.total:SetJustifyH("RIGHT")
        h.total:SetWordWrap(false)
        Style.Rule(h, "BOTTOM", "line")
        bits.heads[i] = h
        return h
    end
    function bits.Row(i)
        bits.rows[i] = bits.rows[i] or MakeRow(body)
        return bits.rows[i]
    end
    -- How many of each craft count at the auction price, the rest at a vendor's: the number the road is worked
    -- out with, here as on the page's money card, which the sheet covers.
    bits.sell = SellRow(body)
    bits.nothing = Style.Text(body, 12, "muted")
    bits.nothing:SetText("Nothing on this road sells.")
    -- The switch, first in the body: the money card's (under the sheet), the same one message.
    bits.switch = Style.Tabs(body, { { "cheapest", "Cheapest" }, { "profit", "Most profit" } }, function(key)
        if shown then Professions.SetWay(shown.line, key) end
    end, nil, true)
    bits.switch:SetPoint("TOPLEFT", 0, 0)
    -- At the switch's right, "Add all to shopping list" in gold: the crafts of the way shown, as the page's own
    -- button adds them; once the list has them all, "On your shopping list" in green, and a click does nothing more.
    local add = CreateFrame("Button", nil, body)
    add.text = Style.Text(add, 13, "gold", nil, true)
    add.text:SetPoint("RIGHT")
    add.text:SetWordWrap(false)
    function add:SetListed(on)
        self.listed = on and true or false
        self.text:SetText(on and "On your shopping list" or "Add all to shopping list")
        self.text:SetTextColor(Style.Color(on and "green" or "gold"))
        self:SetSize(math.ceil(Style.Wide(self.text, 150)), 18)
    end
    add:SetScript("OnEnter", Guard(function(self) if not self.listed then self.text:SetTextColor(Style.Color("goldHover")) end end))
    add:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color(self.listed and "green" or "gold")) end))
    add:SetScript("OnClick", Guard(function(self)
        if not self.listed and self.steps and ns.Shopping then ns.Shopping.TopUp(self.steps) end
    end))
    add:SetPoint("RIGHT", body, "TOPRIGHT", 0, -(bits.switch:GetHeight() / 2))
    bits.add = add
    -- The foot: Cost and Return, a rule, the Profit or Loss larger in its colour, then the small print.
    local function Pair(size, bold)
        local label = Style.Text(foot, size, "secondary", nil, bold)
        label:SetWordWrap(false)
        local value = Style.Text(foot, size, "text", nil, bold)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        return label, value
    end
    bits.costLabel, bits.cost = Pair(13)
    bits.costLabel:SetText("Cost")
    bits.held = Style.Text(foot, 12, "muted")
    bits.held:SetWordWrap(true)
    bits.backLabel, bits.back = Pair(13)
    bits.rule = foot:CreateTexture(nil, "ARTWORK")
    bits.rule:SetColorTexture(Style.Color("line"))
    bits.rule:SetHeight(1)
    bits.netLabel, bits.net = Pair(17, true)
    bits.cut = Style.Text(foot, 12, "muted")
    bits.cut:SetWordWrap(true)
    bits.prices = Style.Text(foot, 12, "muted")
    bits.prices:SetWordWrap(true)
end

-- What of a material you make you hold and what's still to buy: "you have 107, buy 362 at ~95c each".
local function HaveBuy(have, need, each)
    local buy = need - have
    local words = have > 0 and ("you have %d"):format(have) or nil
    if buy <= 0 then return words or "you have them all" end
    local buying = ("buy %d"):format(buy) .. (each and (" at ~%s each"):format(Coins(each)) or "")
    return words and (words .. ", " .. buying) or buying
end

-- A material's line: "×374", or "×374 · have 120" where you hold some of it, the sum for the rest at the right,
-- and under it the price of one ("~60s each"). One you make says instead what it's made from, what of that you
-- hold and what's still to buy: "Smelt 469 from Copper Ore: you have 107, buy 362 at ~95c each".
local MINING_LINE = 186
local function MatSpec(m)
    local s = { item = m.item, icon = Compat.ItemIcon(m.item), name = Compat.ItemName(m.item) or "...", tag = m.how == "craft" and "make" or m.how }
    local need = math.ceil(m.need - 1e-6)
    s.detail = m.have > 0 and ("×%d · have %d"):format(need, m.have) or ("×%d"):format(need)
    if not m.each then
        s.tag, s.cost, s.costTone, s.sub = nil, "no price", "muted", "No price seen yet, so not counted"
    elseif m.have >= m.need then
        s.cost, s.costTone = "have them all", "muted"
    else
        s.cost = Coins(m.cost)
        s.sub = (m.how == "vendor" and "%s each" or "~%s each"):format(Coins(m.each))
    end
    if m.made and #m.made > 0 then
        local make = math.ceil(m.need - m.have - 1e-6)
        local smelt = Professions.MadeBy and Professions.MadeBy(MINING_LINE, m.item)
        -- Two lines, never one that wraps a word onto its own: what you make and from what, then what you hold
        -- and what's still to buy (a line each where it's made from more than one thing).
        local names, holds = {}, {}
        for _, part in ipairs(m.made) do
            local partNeed = math.ceil(part.need - 1e-6)
            local name = Compat.ItemName(part.item) or "..."
            -- The count only where it isn't one for one ("200 Runecloth" for 40 bolts).
            names[#names + 1] = partNeed ~= make and ("%d %s"):format(partNeed, name) or name
            local hold = HaveBuy(part.have, partNeed, part.each)
            holds[#holds + 1] = #m.made > 1 and ("%s: %s"):format(name, hold) or (hold:sub(1, 1):upper() .. hold:sub(2))
        end
        s.sub = ("%s %d from %s\n%s"):format(smelt and "Smelt" or "Make", make, table.concat(names, " and "), table.concat(holds, "\n"))
    end
    return s
end

-- A pattern's line: the vendor who sells it (and the standing they ask), with "show on map"; one at the auction
-- house; or one with no price seen, not counted.
local function PatternSpec(p)
    local recipe = p.recipe
    local sources = ns.RecipeSourceText
    local faction = Compat.Faction() or nil
    local item = ns.ProfessionData and ns.ProfessionData.patterns and ns.ProfessionData.patterns[recipe.spell]
    local s = { item = item, spell = not item and recipe.spell or nil, name = "Pattern: " .. Road.RecipeName(recipe),
                icon = item and Compat.ItemIcon(item) or Road.RecipeIcon(recipe) }
    local vendor = sources and sources.Vendors and sources.Vendors(recipe.spell, faction)[1]
    if vendor and (vendor.copper or 0) > 0 then
        s.tag = "vendor"
        local least, who
        if sources.Asks and sources.StandingWord then
            local asks = { sources.Asks(recipe.spell, faction) }
            least, who = asks[1], asks[3]
        end
        s.sub = (least and who) and ("Sold by %s · needs %s"):format(who.name, sources.StandingWord(least) or "")
            or ("Sold by " .. vendor.name)
        local seller, side
        if sources.Seller then seller, side = sources.Seller(recipe.spell) end
        if seller then s.pin = function() sources.Pin(recipe.spell, side) end end
    else
        s.tag = "auction"
        s.sub = p.price and "Bought at the auction house" or nil
    end
    if p.price then
        s.cost = Coins(p.price)
    else
        s.cost, s.costTone, s.sub = "no price", "muted", "No price seen yet, so not counted"
    end
    return s
end

-- A craft's line: how many, what they bring back, and under it how many at auction and to a vendor.
local function SoldSpec(sold)
    local recipe = sold.recipe
    local quality = recipe.item and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(recipe.item)
    local s = { item = recipe.item, spell = not recipe.item and recipe.spell or nil, icon = Road.RecipeIcon(recipe),
                name = Road.RecipeName(recipe) .. ("  ×%d"):format(sold.count), colour = quality and Style.Quality(quality) or nil,
                cost = Coins(sold.back) }
    local how = {}
    if sold.auction > 0 and sold.net then how[#how + 1] = ("%d at auction, ~%s"):format(sold.auction, Coins(sold.net)) end
    local toVendor = sold.count - sold.kept - sold.auction
    if toVendor > 0 and sold.vendor > 0 then how[#how + 1] = ("%d to a vendor at %s"):format(toVendor, Coins(sold.vendor)) end
    if sold.kept > 0 then how[#how + 1] = ("%d used on the road"):format(sold.kept) end
    s.sub = #how > 0 and table.concat(how, " · ") or nil
    return s
end

-- The sheet, from what the page last worked out (`shown`): nil, and it closes, where the road has no receipt.
local function FillBill(sheet)
    local s = shown
    local bill = s and s.bill
    if not bill then return nil end
    if not bits then MakeBits(sheet) end
    sheet:Title(s.title)
    sheet:Note(s.note)
    bits.switch:Pick(s.way)
    local listOn = ns.Shopping ~= nil and ns.Shopping.running == true and s.crafting ~= nil and #s.crafting > 0
    bits.add:SetShown(listOn)
    if listOn then
        bits.add.steps = s.crafting
        ns.Shopping.Track(bits.add, s.crafting)
    end
    local width, heads, rows = sheet.bodyWidth, 0, 0
    local y = bits.switch:GetHeight() + 6
    local function Head(title, total)
        heads = heads + 1
        local h = bits.Head(heads)
        h:SetWidth(width)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 0, -(y + (y > 0 and HEAD_AIR or 0)))
        h.title:SetText(title)
        h.total:SetText(total)
        h:Show()
        y = y + (y > 0 and HEAD_AIR or 0) + HEAD_H + 4
    end
    -- A section's lines, their sums in one column as wide as the widest.
    local function Lines(specs)
        local first, costCol = rows, 0
        for i, spec in ipairs(specs) do
            local r = bits.Row(first + i)
            r.cost:SetText(spec.cost or "")
            costCol = math.max(costCol, Style.Wide(r.cost, #(spec.cost or "") * 7))
        end
        for i, spec in ipairs(specs) do
            local r = bits.Row(first + i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:Show()
            y = y + LayRow(r, width, costCol, spec)
        end
        rows = first + #specs
    end
    local specs = {}
    for _, m in ipairs(bill.mats) do specs[#specs + 1] = MatSpec(m) end
    Head("MATERIALS", Coins(bill.matsCost))
    Lines(specs)
    if #bill.patterns > 0 then
        specs = {}
        for _, p in ipairs(bill.patterns) do specs[#specs + 1] = PatternSpec(p) end
        Head("PATTERNS", Coins(bill.patternsCost))
        Lines(specs)
    end
    Head("WHAT YOU GET BACK", Coins(bill.back))
    bits.sell:SetShown(s.sells == true)
    if s.sells then
        bits.sell:Fill()
        bits.sell:SetWidth(width)
        bits.sell:ClearAllPoints()
        bits.sell:SetPoint("TOPLEFT", 0, -(y + 4))
        y = y + 4 + 26 + 4
    end
    specs = {}
    for _, sold in ipairs(bill.sold) do specs[#specs + 1] = SoldSpec(sold) end
    Lines(specs)
    bits.nothing:SetShown(#specs == 0)
    if #specs == 0 then
        bits.nothing:ClearAllPoints()
        bits.nothing:SetPoint("TOPLEFT", 0, -(y + 6))
        y = y + 6 + 18
    end
    for i = heads + 1, #bits.heads do bits.heads[i]:Hide() end
    for i = rows + 1, #bits.rows do bits.rows[i]:Hide() end
    -- The foot, pinned: its lines from its top, `fy` down.
    local pad, fy = 24, 14
    local function Place(label, value, size)
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", pad, -fy)
        value:ClearAllPoints()
        value:SetPoint("TOPRIGHT", -pad, -fy)
        fy = fy + size
    end
    bits.cost:SetText(Road.About(bill.spent))
    Place(bits.costLabel, bits.cost, 22)
    -- What you already hold, said here too, whether or not the page's line had the room for it.
    bits.held:SetShown(bill.held > 0)
    if bill.held > 0 then
        bits.held:ClearAllPoints()
        bits.held:SetPoint("TOPLEFT", pad, -fy + 2)
        bits.held:SetWidth(SHEET_W - pad * 2 - SPARE)
        bits.held:SetText(s.heldWords)
        fy = fy + 18
    end
    bits.backLabel:SetText(s.auction and "Return" or "Return from a vendor")
    bits.back:SetText(Road.About(bill.back))
    Place(bits.backLabel, bits.back, 22)
    bits.rule:ClearAllPoints()
    bits.rule:SetPoint("TOPLEFT", pad, -(fy + 4))
    bits.rule:SetPoint("TOPRIGHT", -pad, -(fy + 4))
    fy = fy + 12
    local net = bill.back - bill.spent
    local tone = net > 0 and "green" or (net < 0 and "red" or "text")
    bits.netLabel:SetText(net < 0 and "Loss" or "Profit")
    bits.netLabel:SetTextColor(Style.Color(tone))
    bits.net:SetText(Road.About(net))
    bits.net:SetTextColor(Style.Color(tone))
    Place(bits.netLabel, bits.net, 30)
    for _, part in ipairs({ { bits.cut, s.cut }, { bits.prices, s.prices } }) do
        local text, words = part[1], part[2]
        text:SetShown(words ~= nil)
        if words then
            text:ClearAllPoints()
            text:SetPoint("TOPLEFT", pad, -fy)
            text:SetWidth(SHEET_W - pad * 2 - SPARE)
            text:SetText(words)
            local tall = text:GetStringHeight()
            fy = fy + math.max(16, type(tall) == "number" and tall or 16) + 2
        end
    end
    sheet:Foot(fy + 12)
    return y + 8
end

---------------------------------------------------------------------------
-- The top is your professions as a row of tabs, the chosen one lit in a gold line: each its name, your skill
-- ("221 / 225") and a thin gold bar of it along its foot, with its rank's name in its tooltip. "Guild crafters ·
-- who makes what" sits at the row's right end, and says "Guild crafters" alone where the tabs need its room. With
-- no profession, the row's place says so and what learning one brings.
---------------------------------------------------------------------------
local GUILD_FULL, GUILD_SHORT = "Guild crafters \194\183 who makes what", "Guild crafters"
local function BuildTop(page, width, onPick)
    local v = {}
    -- Who in the guild makes what has a window of its own, Guild Crafts; this opens it on its Crafters tab.
    local guild = Style.Button(page, GUILD_FULL, "plain")
    guild:SetPoint("TOPRIGHT", page, "TOPLEFT", width, -(TAB_H - 28) / 2)
    guild:SetScript("OnClick", Guard(function() if ns.GuildCrafts then ns.GuildCrafts.Show("crafters") end end))
    -- Cut to its first words, it says them whole when pointed at.
    guild:HookScript("OnEnter", Guard(function(self)
        if not self.short then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(GUILD_FULL, Style.Color("text"))
        GameTooltip:Show()
    end))
    guild:HookScript("OnLeave", Guard(function(self) if self.short then GameTooltip:Hide() end end))
    v.guild = guild
    -- Its words, whole or short, and the width they take.
    local function GuildWords(short)
        guild.short = short
        guild:SetLabel(short and GUILD_SHORT or GUILD_FULL)
        guild:SetSize(math.ceil(Style.Wide(guild.label, short and 100 or 200)) + 28, 28)
        return guild:GetWidth()
    end
    -- With no profession: the row's place says so, and what learning one brings.
    local none = Style.Text(page, 15, "text", nil, true)
    none:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -2)
    none:SetWordWrap(false)
    none:SetText("No crafting professions yet")
    local noneNote = Style.Text(page, 13, "muted")
    noneNote:SetPoint("TOPLEFT", none, "BOTTOMLEFT", 0, -6)
    noneNote:SetText("Learn one at a trainer to see what to craft, and how many, for each next rank.")
    v.none, v.noneNote = none, noneNote
    -- A tab's tooltip: the profession, its rank and your skill; Fishing's adds what your pole and lure give.
    local function Tip(b)
        local p = b.prof
        if not p then return end
        local r, g, bl = Style.Color("text")
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:SetText(p.name, r, g, bl)
        GameTooltip:AddDoubleLine(Professions.Rank(p.cap).name, ("%d / %d"):format(p.skill, p.cap), r, g, bl, r, g, bl)
        if (tonumber(p.bonus) or 0) ~= 0 and ns.Fishing then
            local pole, lureOn = ns.Fishing.Held()
            local gr, gg, gb = Style.Color(p.bonus > 0 and "green" or "red")
            GameTooltip:AddDoubleLine("From " .. ns.Fishing.BonusWords(p.bonus, pole and pole.bonus or 0, lureOn),
                ("%+d"):format(p.bonus), r, g, bl, gr, gg, gb)
        end
        GameTooltip:Show()
    end
    local tabs = {}
    local function Tab(i)
        if tabs[i] then return tabs[i] end
        local b = CreateFrame("Button", nil, page)
        b:SetHeight(TAB_H)
        b.box = Style.Box(b, 5, "well", "cardLine")
        -- Its name, then the skill muted ("Tailoring  268 / 300"), a little over the middle for the bar under them.
        b.label = Style.Text(b, 14, "text")
        b.label:SetWordWrap(false)
        b.nums = Style.Text(b, 14, "muted")
        b.nums:SetPoint("LEFT", b.label, "RIGHT", 6, 0)
        b.nums:SetWordWrap(false)
        -- The skill's share of its cap: a thin gold bar on a dark track along the tab's foot.
        b.track = b:CreateTexture(nil, "ARTWORK")
        b.track:SetColorTexture(Style.Color("line"))
        b.track:SetHeight(TAB_BAR)
        b.fill = b:CreateTexture(nil, "OVERLAY")
        b.fill:SetColorTexture(Style.Color("gold"))
        b.fill:SetPoint("TOPLEFT", b.track, "TOPLEFT")
        b.fill:SetHeight(TAB_BAR)
        b:SetScript("OnClick", Guard(function(self) onPick(self.line) end))
        b:SetScript("OnEnter", Guard(function(self)
            if not self.chosen then self.box:Paint("wellHover", "cardLine") end
            Tip(self)
        end))
        b:SetScript("OnLeave", Guard(function(self)
            if not self.chosen then self.box:Paint("well", "cardLine") end
            GameTooltip:Hide()
        end))
        tabs[i] = b
        return b
    end
    -- `mine` your professions, `current` the chosen one's, or nil.
    function v.Paint(mine, current, guildOn)
        guild:SetShown(guildOn)
        local words, sum = {}, 0
        for i, p in ipairs(mine) do
            local b = Tab(i)
            b.line, b.prof = p.line, p
            b.chosen = p == current
            b.label:SetText(p.name)
            b.nums:SetText(("%d / %d"):format(p.skill, p.cap))
            words[i] = math.ceil(Style.Wide(b.label, 100) + 6 + Style.Wide(b.nums, 60))
            sum = sum + words[i]
        end
        -- The room either side of a tab's words: 18, less where the row would reach the guild's button, down to 8.
        -- Where the tabs can't keep 10 beside the button's whole words, it says "Guild crafters" alone.
        local gaps = math.max(0, #mine - 1) * 8
        local function Side(room) return math.floor((room - sum - gaps) / math.max(1, #mine * 2)) end
        local room = width
        if guildOn then
            room = width - GuildWords(false) - 16
            if #mine > 0 and Side(room) < 10 then room = width - GuildWords(true) - 16 end
        end
        local side = math.max(8, math.min(18, Side(room)))
        local x = 0
        for i, p in ipairs(mine) do
            local b = tabs[i]
            local w = words[i] + side * 2
            b:SetWidth(w)
            b.label:ClearAllPoints()
            b.label:SetPoint("LEFT", side, 2)
            -- The bar runs under the words, a little in from the tab's sides.
            local inset = math.max(6, side - 8)
            b.track:ClearAllPoints()
            b.track:SetPoint("BOTTOMLEFT", inset, 5)
            b.track:SetWidth(w - inset * 2)
            local share = p.cap > 0 and math.max(0, math.min(1, p.skill / p.cap)) or 0
            b.fill:SetWidth(math.max(1, (w - inset * 2) * share))
            b.fill:SetShown(share > 0)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", page, "TOPLEFT", x, 0)
            b.box:Paint(b.chosen and "wellHover" or "well", b.chosen and "gold" or "cardLine")
            b:Show()
            x = x + w + 8
        end
        for i = #mine + 1, #tabs do tabs[i]:Hide() end
        none:SetShown(#mine == 0)
        noneNote:SetShown(#mine == 0)
        none:SetWidth(room)
        noneNote:SetWidth(room)
    end
    return v
end

---------------------------------------------------------------------------
-- A round "+" that puts something on the shopping list, gold under the pointer; once listed, a green tick. A click
-- runs its `go` where it has one (a material's in DO THIS NOW, a row's at the cap), else tops up the road's steps it
-- holds (`steps`).
-- `size` is PLUS unless said; `tip`, where set, is its tooltip's words while it isn't listed.
---------------------------------------------------------------------------
local function Plus(parent, size)
    size = size or PLUS
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.box = Style.PillBox(b, "well", "lineStrong")
    b.plus = Style.Text(b, 13, "muted", nil, true)
    b.plus:SetPoint("CENTER", 0, 1)
    b.plus:SetText("+")
    b.tick = b:CreateTexture(nil, "OVERLAY")
    b.tick:SetSize(size - 4, size - 4)
    b.tick:SetPoint("CENTER")
    b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.tick:SetDesaturated(true)
    b.tick:SetVertexColor(Style.Color("green"))
    function b:SetListed(on)
        self.listed = on and true or false
        self.plus:SetShown(not self.listed)
        self.tick:SetShown(self.listed)
    end
    b:SetScript("OnEnter", Guard(function(self)
        if not self.listed then
            self.box:Paint("gold", "gold")
            self.plus:SetTextColor(Style.Color("onGold"))
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.listed and "On your shopping list" or (self.tip or "Add to shopping list"), Style.Color("text"))
        GameTooltip:Show()
    end))
    b:SetScript("OnLeave", Guard(function(self)
        self.box:Paint("well", "lineStrong")
        self.plus:SetTextColor(Style.Color("muted"))
        GameTooltip:Hide()
    end))
    b:SetScript("OnClick", Guard(function(self)
        if self.go then
            self.go()
        elseif self.steps and ns.Shopping then
            ns.Shopping.TopUp(self.steps)
        end
    end))
    b:SetListed(false)
    return b
end
-- The same "+" on the page at a profession's cap (AtCapPage.lua), made as its cards are.
ns.ProfessionsPlus = Plus

---------------------------------------------------------------------------
-- Where a material comes from, by your professions, the same for DO THIS NOW's tags and the materials card's
-- columns at the foot: gather (what a gathering profession of yours gets: ore and the bars you smelt with Mining,
-- leather with Skinning), make (what a craft of yours makes, with its tools), vendor, or auction (anything else).
---------------------------------------------------------------------------
local MINING, SKINNING, HERBALISM = 186, 393, 182
-- The ores a vein gives, by item: what Mining gets where the game hasn't said what an item is.
local ORES = { [2770] = true, [2771] = true, [2772] = true, [3858] = true, [10620] = true }
-- Which gathering skill gets a Trade Goods item (class 7), by its subclass: herbs, metal and stone, leather and hides.
local SUB = Enum and Enum.ItemTradeGoodsSubclass
local GATHERS = { [(SUB and SUB.Herb) or 9] = HERBALISM, [(SUB and SUB.MetalAndStone) or 7] = MINING, [(SUB and SUB.Leather) or 6] = SKINNING }
local TRADE_GOODS = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
-- The gathering skill that gets an item, by what the game says it is; else by the shipped data.
local function GatheredBy(item, gathered)
    local info = C_Item and C_Item.GetItemInfoInstant
    if info then
        local classID, subID = select(6, info(item))
        if classID == TRADE_GOODS and GATHERS[subID] then return GATHERS[subID] end
        if classID then return nil end
    end
    if ORES[item] then return MINING end
    if gathered[item] then return SKINNING end
end

-- Your professions and gathering skills by their line, and the shipped list of what's gathered: what Source reads.
local function SourceLines()
    local lines = {}
    for _, p in ipairs(Professions.Mine and Professions.Mine() or {}) do lines[p.line] = p end
    for _, p in ipairs(Professions.Gathering and Professions.Gathering() or {}) do lines[p.line] = p end
    return lines, ns.ProfessionData and ns.ProfessionData.gathered or {}
end

-- Where `item` comes from: "gather", "make", "vendor" or "auction", and for the first two the gathering
-- profession (Professions.Mine's row) or the recipe that makes it. A bar Mining smelts is Mining's as its ore is; a
-- cured hide or a bolt is made, not gathered.
local function Source(item, lines, gathered)
    local vendor = Professions.IsVendor and Professions.IsVendor(item)
    local MadeBy = Professions.MadeBy
    local maker
    if not vendor and MadeBy then
        for line in pairs(lines) do
            local recipe = line ~= MINING and MadeBy(line, item)
            if recipe and (not Professions.HasTools or Professions.HasTools(recipe)) and not gathered[item] then maker = recipe break end
        end
    end
    local by = not vendor and not maker and (GatheredBy(item, gathered) or (MadeBy and MadeBy(MINING, item) and MINING))
    if by and lines[by] then return "gather", lines[by] end
    if maker then return "make", maker end
    return vendor and "vendor" or "auction"
end

---------------------------------------------------------------------------
-- DO THIS NOW, the left card, with the gold edge: the step in hand large ("Craft Runecloth Cuffs") with how many
-- in gold at its right, what to do first under it with "show on map", then what it takes as a table with muted
-- column headings, MATERIAL · BAGS · BANK · NEED · SHORT: a row a material, its name with a small tag for where it
-- comes from (Source), what's in your bags and in your bank (bright where not 0), what the step needs, and under
-- SHORT how many it's short in red ("32") with the round "+" that puts them on the shopping list (a green tick once
-- they're there), "enough" in green where your bags hold it, "enough · bank" where your bags and bank do. A long name
-- wraps in its column, its tag after its last line, and its row grows. A step with nothing to take (a tool you buy)
-- says what comes after it: "Then: craft ...". The next rank, ready to train, is a row of its own over the step.
---------------------------------------------------------------------------
-- The table: its heading row, a material's row of one line (taller where its name takes two), the room between
-- its number columns, the least a number column is, its "+", and the card's room under its last row.
local MAT_HEAD, MAT_ROW, MAT_GAP, MAT_NUM, MAT_PLUS, MAT_END = 20, LINE13 + 1, 14, 36, 18, 10
local MAT_HEADS = { "MATERIAL", "BAGS", "BANK", "NEED", "SHORT" }

local function BuildNow(page, width)
    local card = CreateFrame("Button", nil, page)
    card:SetWidth(width)
    card.width = width
    Style.Box(card, 6, "well", "cardLine")
    card.edge = Style.Edge(card, 6)
    local inner = width - PAD * 2
    -- Hidden, for measuring a material's words at their size, the step in hand's or another step's, and the table's
    -- headings.
    card.ruler = Style.Text(card, 13, "text")
    card.ruler:SetWordWrap(false)
    card.ruler:Hide()
    card.headRuler = Style.Text(card, 10, "muted", nil, true)
    card.headRuler:SetWordWrap(false)
    card.headRuler:Hide()
    card.head = Style.Text(card, 11, "gold", nil, true)
    card.head:SetPoint("TOPLEFT", PAD, -PAD)
    card.note = Style.Text(card, 12, "muted")
    card.note:SetPoint("TOPRIGHT", -PAD, -(PAD - 1))
    card.note:SetJustifyH("RIGHT")
    card.note:SetWordWrap(false)
    card.rankRow = Road.RankRow(card, inner, true)
    card.name = Style.Text(card, 17, "text", nil, true)
    card.count = Style.Text(card, 17, "gold", nil, true)
    card.count:SetJustifyH("RIGHT")
    card.count:SetWordWrap(false)
    card.detail = Style.Text(card, 13, "muted")
    -- Under a vein's line, quietly: that its ore still smelts for points.
    card.smelt = Style.Text(card, 13, "muted")
    card.map = Link(card, 13, "show on map")
    card.map.go = function() if card.pin then card.pin() end end
    card.rule = card:CreateTexture(nil, "ARTWORK")
    card.rule:SetColorTexture(Style.Color("line"))
    card.rule:SetHeight(1)
    -- The table's column headings, and the rule under them.
    card.heads = {}
    for i, words in ipairs(MAT_HEADS) do
        local h = Style.Text(card, 10, "muted", nil, true)
        h:SetWordWrap(false)
        h:SetJustifyH(i == 1 and "LEFT" or "RIGHT")
        h:SetText(words)
        card.heads[i] = h
    end
    card.headRule = card:CreateTexture(nil, "ARTWORK")
    card.headRule:SetColorTexture(Style.Color("line"))
    card.headRule:SetHeight(1)
    card.after = Style.Text(card, 13, "text")
    -- Hidden too, for measuring a material's tag.
    card.tagRuler = Style.Tag(card, "", nil, true)
    card.tagRuler:Hide()
    card.mats = {}
    card:SetScript("OnClick", Guard(function(self) if self.pin then self.pin() end end))
    Style.ItemTip(card, Road.Needs, 6, nil, true)
    -- A material's row, made the first time a step has that many and used again after.
    function card.Mat(i)
        local m = card.mats[i]
        if m then return m end
        m = CreateFrame("Frame", nil, card)
        m:SetWidth(inner)
        m.name = Style.Text(m, 13, "text")
        m.name:SetPoint("TOPLEFT", 0, -1)
        m.tag = Style.Tag(m, "", nil, true)
        for _, key in ipairs({ "bags", "bank", "need", "short" }) do
            m[key] = Style.Text(m, 13, "muted")
            m[key]:SetJustifyH("RIGHT")
            m[key]:SetWordWrap(false)
        end
        m.add = Plus(m, MAT_PLUS)
        m.rule = m:CreateTexture(nil, "ARTWORK")
        m.rule:SetColorTexture(Style.Color("line"))
        m.rule:SetHeight(1)
        m.rule:SetPoint("BOTTOMLEFT")
        m.rule:SetPoint("BOTTOMRIGHT")
        Style.ItemTip(m, Road.Needs, nil, 0, true)
        card.mats[i] = m
        return m
    end
    return card
end

-- What a material's row says for `crafts` of a step: what's in your bags and in your bank, what the step needs, how
-- many it's short, and SHORT's words: that number in red ("32", the heading says what it is), "enough" in green
-- where your bags hold it, "enough · bank" where your bags and bank do.
local function MatFacts(reagent, crafts)
    local need = reagent.count * crafts
    local have = Compat.ItemCount(reagent.item, true) or 0
    local bags = math.min(have, Compat.ItemCount(reagent.item, false) or 0)
    local f = { need = need, have = have, bags = bags, bank = have - bags, short = math.max(0, need - have) }
    if f.short > 0 then
        f.words = ("|cff%s%d|r"):format(Style.hex.red, f.short)
    elseif bags >= need then
        f.words = ("|cff%senough|r"):format(Style.hex.green)
    else
        f.words = ("|cff%senough|r |cff%s\194\183 bank|r"):format(Style.hex.green, Style.hex.muted)
    end
    return f
end

-- The table's columns for a step's rows (`facts`, MatFacts'), from the card's right, across its inner width: SHORT
-- as wide as its heading, "enough · bank" or its widest words with the "+" after them (where there's a shopping
-- list), then NEED, BANK and BAGS, each as wide as its heading or its widest number and at least MAT_NUM, MAT_GAP
-- apart. Each is its right edge; `name` is the room MATERIAL has, SPARE clear of BAGS.
local function MatColumns(card, facts, shopOn)
    local ruler, heads = card.ruler, card.headRuler
    local inner = card.width - PAD * 2
    local shortW = math.max(Measure(heads, "SHORT"), Measure(ruler, "enough \194\183 bank"))
    for _, f in ipairs(facts) do
        shortW = math.max(shortW, Measure(ruler, f.words) + ((f.short > 0 and shopOn) and (MAT_PLUS + 6) or 0))
    end
    local cols = { short = inner }
    local at = inner - shortW - MAT_GAP
    for _, key in ipairs({ "need", "bank", "bags" }) do
        local w = math.max(MAT_NUM, Measure(heads, key:upper()))
        for _, f in ipairs(facts) do w = math.max(w, Measure(ruler, tostring(f[key]))) end
        cols[key] = at
        at = at - w - MAT_GAP
    end
    cols.name = at + MAT_GAP - SPARE
    return cols
end

-- A name in `room`, broken word by word as the game breaks it: how many lines it takes, and how wide its last line is
-- (where a material's tag goes after it).
local function NameLayout(ruler, name, room)
    local whole = Measure(ruler, name)
    if whole <= room then return 1, whole end
    local space = math.max(1, Measure(ruler, "a b") - Measure(ruler, "ab"))
    local n, at = 1, 0
    for word in name:gmatch("%S+") do
        local w = Measure(ruler, word)
        if at == 0 then
            at = w
        elseif at + space + w <= room then
            at = at + space + w
        else
            n, at = n + 1, w
        end
    end
    return n, at
end

-- How many lines a material's name takes in MATERIAL's room, its tag after it.
local function NameLines(card, name, source, cols)
    card.tagRuler:Say(source)
    return (NameLayout(card.ruler, name, cols.name - card.tagRuler.wide - 6))
end

-- How tall a step's table is in DO THIS NOW, its headings and its rows, less what the card's foot under it gives up
-- (MAT_END in place of PAD); `guessed` where a name isn't loaded yet (taken as one line). `lines`, `gathered`:
-- SourceLines'.
local function MatsTall(card, reagents, crafts, shopOn, lines, gathered)
    local facts = {}
    for i, reagent in ipairs(reagents) do facts[i] = MatFacts(reagent, crafts) end
    local cols = MatColumns(card, facts, shopOn)
    local total, guessed = MAT_HEAD + MAT_END - PAD, false
    for _, reagent in ipairs(reagents) do
        local name = Compat.ItemName(reagent.item)
        local n = 1
        if name then
            n = NameLines(card, name, (Source(reagent.item, lines, gathered)), cols)
        else
            guessed = true
        end
        total = total + MAT_ROW + LINE13 * (n - 1)
    end
    return total, guessed
end

-- The most room any step on the road takes for its materials: those ahead (`steps`) and those behind you in this
-- rank (Passed's, read and not changed), so the card keeps one height as you go along the road.
local function MatsRoom(card, line, floor, steps, shopOn)
    local most, guessed = 0, false
    local lines, gathered = SourceLines()
    local function Step(recipe, crafts)
        if not recipe or recipe.vein or not recipe.reagents or #recipe.reagents == 0 then return end
        local h, g = MatsTall(card, recipe.reagents, crafts or 1, shopOn, lines, gathered)
        most, guessed = math.max(most, h), guessed or g
    end
    for _, step in ipairs(steps) do Step(step.recipe, step.crafts) end
    local all = (ns.Pretend and ns.Pretend.Kept and ns.Pretend.Kept("profRoad")) or ns.char.profRoad
    local r = type(all) == "table" and all[line] or nil
    if type(r) == "table" and r.floor == floor then
        for _, was in ipairs(type(r.passed) == "table" and r.passed or {}) do Step(RecipeOf(line, was.spell), was.crafts) end
        if type(r.next) == "table" then Step(RecipeOf(line, r.next.spell), r.next.crafts) end
    end
    return most, guessed
end

-- One row of the table, `y` down the card: the material's name and tag, its numbers in their columns (`cols`,
-- MatColumns'), and SHORT, with the "+" where it's short and there's a shopping list; a rule under it unless it's
-- the `last`. Its tooltip says where you have it and what to do. Returns its height.
local function PaintMat(card, i, reagent, f, cols, source, line, shopOn, y, last)
    local m = card.Mat(i)
    m.item, m.spell = reagent.item, nil
    local price = Professions.IsVendor and Professions.IsVendor(reagent.item)
    local maker = not price and Professions.MadeBy and Professions.MadeBy(line, reagent.item)
    if maker and Professions.HasTools and not Professions.HasTools(maker) then maker = nil end
    if f.short == 0 and f.bags < f.need then
        m.note = ("%d to fetch from your bank."):format(f.need - f.bags)
    elseif f.short == 0 then
        m.note = "You have enough."
    elseif price then
        m.note = ("%d more from a vendor, for %s."):format(f.short, Compat.Money(f.short * price))
    elseif maker then
        m.note = ("%d short: you can make it."):format(f.short)
    else
        m.note = ("%d short."):format(f.short)
    end
    if f.bank > 0 then m.note = ("%d in your bags, %d in your bank. "):format(f.bags, f.bank) .. m.note end
    for _, key in ipairs({ "bags", "bank", "need" }) do
        local text = m[key]
        text:SetText(tostring(f[key]))
        text:SetTextColor(Style.Color((key ~= "need" and f[key] > 0) and "text" or "muted"))
        text:ClearAllPoints()
        text:SetPoint("TOPRIGHT", m, "TOPLEFT", cols[key], -1)
    end
    -- What's short onto the shopping list: only what the list doesn't hold of it yet (as an item, or as this
    -- step's crafts); then a tick.
    local plus = f.short > 0 and shopOn
    m.add:SetShown(plus)
    if plus then
        local listed = ns.Shopping.ItemListed and ns.Shopping.ItemListed(reagent.item) or 0
        local onList = listed >= f.short or (ns.Shopping.Listed and card.step and ns.Shopping.Listed({ card.step })) or false
        m.add:SetListed(onList)
        m.add.tip = ("Add %d to your shopping list"):format(math.max(0, f.short - listed))
        m.add.go = nil
        if not onList then
            m.add.go = function()
                ns.Shopping.AddItem(reagent.item, f.short - listed)
                m.add:SetListed(true)
                m.add.go = nil
            end
        end
        m.add:ClearAllPoints()
        m.add:SetPoint("TOPRIGHT", m, "TOPLEFT", cols.short, -math.floor((MAT_ROW - MAT_PLUS) / 2))
    end
    m.short:SetText(f.words)
    m.short:ClearAllPoints()
    m.short:SetPoint("TOPRIGHT", m, "TOPLEFT", cols.short - (plus and (MAT_PLUS + 6) or 0), -1)
    -- The name in MATERIAL's room, on two lines where it's long, never cut, and its tag right after its last line.
    m.tag:Say(source)
    local name, room = Compat.ItemName(reagent.item) or "...", cols.name - m.tag.wide - 6
    local n, lastW = NameLayout(card.ruler, name, room)
    m.name:SetText(name)
    m.name:SetWordWrap(n > 1)
    m.name:SetWidth(n > 1 and room or 0)
    m.name:SetHeight(n > 1 and n * LINE13 or 0)
    m.tag:ClearAllPoints()
    m.tag:SetPoint("TOPLEFT", lastW + 6, -(1 + (n - 1) * LINE13))
    local h = MAT_ROW + (n - 1) * LINE13
    m.rule:SetShown(not last)
    m:SetHeight(h)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
    m:Show()
    if Style.Retip then Style.Retip(m) end
    return h
end

-- `o`: head, note, the next rank to train now (rank, rankIndex, rankAt), the step in hand (first) and the one after
-- it (second), your skill, the profession (line), its trainer, `words` for a card with no step, and `matsRoom`, the
-- most any step on the road takes for its materials (MatsRoom), kept under the rule whatever the step in hand takes.
-- Returns its height.
local function PaintNow(card, o)
    local inner = card.width - PAD * 2
    card.head:SetText(o.head)
    card.note:SetText(o.note or "")
    local y = PAD + 14 + 12
    local bottom
    card.rankRow:SetShown(o.rank ~= nil)
    if o.rank then
        Road.PaintRank(card.rankRow, o.line, o.rank, o.rankIndex, o.rankAt, o.skill)
        card.rankRow:ClearAllPoints()
        card.rankRow:SetPoint("TOPLEFT", PAD, -y)
        y = y + Road.RANK_H + 6
    end
    for _, part in ipairs({ card.name, card.count, card.detail, card.smelt, card.map, card.rule, card.headRule, card.after }) do part:Hide() end
    for _, h in ipairs(card.heads) do h:Hide() end
    for _, m in ipairs(card.mats) do m:Hide() end
    card.pin, card.hint, card.item, card.spell, card.facts, card.needs = nil, nil, nil, nil, nil, nil
    local first = o.first
    if first then
        local recipe = first.recipe
        local words = Road.NowWords(first, o.skill, o.trainer)
        card.pin, card.hint, card.facts = words.pin, words.hint, words.facts
        card.item, card.spell = recipe.item, recipe.spell
        card.needs, card.crafts, card.step = not recipe.vein and recipe.reagents or nil, first.crafts, first
        card.count:SetText(("×%d"):format(first.crafts))
        card.count:ClearAllPoints()
        card.count:SetPoint("TOPRIGHT", -PAD, -y)
        card.count:Show()
        local verb = (first.bought and "Buy ") or (recipe.vein and "Mine ") or (recipe.item and "Craft ") or ""
        local tall = Wrap(card.name, verb .. Road.RecipeName(recipe), inner - Style.Wide(card.count, 40) - SPARE, 22)
        card.name:ClearAllPoints()
        card.name:SetPoint("TOPLEFT", PAD, -y)
        card.name:Show()
        y = y + tall + 2
        -- What to do first, with "show on map" after it where that's known.
        local mapW = words.pin and (card.map.wide + 8) or 0
        local said = words.said .. (words.pin and " \194\183" or "")
        local dh, dw = Wrap(card.detail, said, inner - mapW - SPARE, LINE13 + 1)
        card.detail:ClearAllPoints()
        card.detail:SetPoint("TOPLEFT", PAD, -y)
        card.detail:Show()
        card.map:SetShown(words.pin ~= nil)
        card.map:ClearAllPoints()
        card.map:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + dw + 6, -(y - 1))
        local reagents = not recipe.vein and recipe.reagents or {}
        if words.smelt then
            y = y + dh + 2
            dh = Wrap(card.smelt, words.smelt, inner - SPARE, LINE13 + 1)
            card.smelt:ClearAllPoints()
            card.smelt:SetPoint("TOPLEFT", PAD, -y)
            card.smelt:Show()
        end
        y = y + dh + (#reagents > 0 and 6 or 10)
        local matsTop = y
        if #reagents > 0 or o.second then
            card.rule:ClearAllPoints()
            card.rule:SetPoint("TOPLEFT", PAD, -y)
            card.rule:SetPoint("TOPRIGHT", -PAD, -y)
            card.rule:Show()
        end
        if #reagents > 0 then
            -- The table: its headings over their columns, then a row a material.
            local shopOn = ns.Shopping ~= nil and ns.Shopping.running == true
            local facts = {}
            for i, reagent in ipairs(reagents) do facts[i] = MatFacts(reagent, first.crafts) end
            local cols = MatColumns(card, facts, shopOn)
            for i, key in ipairs({ "name", "bags", "bank", "need", "short" }) do
                local h = card.heads[i]
                h:ClearAllPoints()
                if i == 1 then
                    h:SetPoint("TOPLEFT", PAD, -(y + 4))
                else
                    h:SetPoint("TOPRIGHT", card, "TOPLEFT", PAD + cols[key], -(y + 4))
                end
                h:Show()
            end
            card.headRule:ClearAllPoints()
            card.headRule:SetPoint("TOPLEFT", PAD, -(y + MAT_HEAD - 1))
            card.headRule:SetPoint("TOPRIGHT", -PAD, -(y + MAT_HEAD - 1))
            card.headRule:Show()
            y = y + MAT_HEAD
            local lines, gathered = SourceLines()
            for i, reagent in ipairs(reagents) do
                local source = Source(reagent.item, lines, gathered)
                y = y + PaintMat(card, i, reagent, facts[i], cols, source, o.line, shopOn, y, i == #reagents)
            end
            bottom = y + MAT_END
        elseif o.second then
            y = y + 5
        end
        -- Nothing to take: what comes after it.
        local second = o.second
        if #reagents == 0 and second then
            local then2 = Road.NowWords(second, second.from, Road.TrainerFor(o.line, second))
            local r2 = second.recipe
            local how = (second.bought and "buy ") or (r2.vein and "mine ") or (r2.item and "craft ") or ""
            local todo = then2.todo and (" \226\128\148 " .. then2.said:sub(1, 1):lower() .. then2.said:sub(2)) or ""
            local h = Wrap(card.after, ("|cff%sThen:|r %s%s ×%d%s"):format(Style.hex.muted, how, Road.RecipeName(r2), second.crafts, todo),
                inner, LINE13 + 1)
            card.after:ClearAllPoints()
            card.after:SetPoint("TOPLEFT", PAD, -(y + 6))
            card.after:Show()
            y = y + 6 + h
        end
        bottom = bottom or (y + PAD)
        if (o.matsRoom or 0) > 0 then bottom = math.max(bottom, matsTop + o.matsRoom + PAD) end
    elseif o.words then
        local h = Wrap(card.detail, o.words, inner, LINE13 + 1)
        card.detail:ClearAllPoints()
        card.detail:SetPoint("TOPLEFT", PAD, -y)
        card.detail:Show()
        y = y + h
    end
    if Style.Retip then Style.Retip(card) end
    return bottom or (y + PAD)
end

---------------------------------------------------------------------------
-- The money card, at the right: YOUR LEVELING PATH TO 300 with the Most profit | Cheapest switch, then the Cost,
-- the Return and the Loss or Profit as three big numbers (the Loss red, the Profit green), what you already hold
-- said under the Cost (it isn't in it), the Sell number, one small line (how many crafts, where the prices came
-- from, what the return is after) and "Breakdown ›", which opens the receipt taken apart in the side sheet. Its
-- numbers are Professions.Bill's, worked out with the road.
---------------------------------------------------------------------------
local function BuildMoney(page, width, onWay, onBreakdown)
    local card = CreateFrame("Frame", nil, page)
    card:SetWidth(width)
    card.width = width
    Style.Box(card, 6, "well", "cardLine")
    local inner = width - PAD * 2
    card.head = Style.Text(card, 11, "gold", nil, true)
    card.head:SetPoint("TOPLEFT", PAD, -(PAD + 5))
    card.head:SetWordWrap(false)
    -- Cheapest first: it's where the switch starts (Professions.Way).
    card.switch = Style.Tabs(card, { { "cheapest", "Cheapest" }, { "profit", "Most profit" } }, onWay, nil, true)
    card.switch:SetPoint("TOPRIGHT", -PAD, -(PAD - 2))
    card.labels, card.values = {}, {}
    for i, words in ipairs({ "Cost", "Return", "Loss" }) do
        local label = Style.Text(card, 12, "muted")
        label:SetText(words)
        label:SetWordWrap(false)
        local value = Style.Text(card, 22, "text", nil, true)
        value:SetWordWrap(false)
        local x = PAD + (i - 1) * math.floor(inner / 3)
        label:SetPoint("TOPLEFT", x, -(PAD + HEAD_LINE + 12))
        value:SetPoint("TOPLEFT", x, -(PAD + HEAD_LINE + 12 + 16))
        card.labels[i], card.values[i] = label, value
    end
    card.cost, card.back, card.net = card.values[1], card.values[2], card.values[3]
    card.backLabel, card.netLabel = card.labels[2], card.labels[3]
    card.held = Style.Text(card, 12, "muted")
    card.sell = SellRow(card)
    card.small = Style.Text(card, 12, "muted")
    card.words = Style.Text(card, 13, "muted")
    card.link = CreateFrame("Button", nil, card)
    card.link.text = Style.Text(card.link, 13, "gold", nil, true)
    card.link.text:SetPoint("LEFT")
    card.link.text:SetText("Breakdown \226\128\186")
    card.link:SetSize(math.ceil(Style.Wide(card.link.text, 90)), LINE13 + 2)
    card.link:SetScript("OnClick", Guard(function() onBreakdown() end))
    card.link:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("goldHover")) end))
    card.link:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    Style.Hover(card.link, 6)
    return card
end

-- `m`: the cap, the way shown (nil where there's no choice), the bill (nil where the road has none, with `words`
-- saying why), whether anything sells at auction and could, what's held in words, the small line. Its height.
local function PaintMoney(card, m)
    local inner = card.width - PAD * 2
    -- How far its sums run: to the cap, or to the fork the road waits at; shorter words where the whole would come
    -- within SPARE of the switch.
    local tries = m.fork and { ("YOUR PATH TO THE FORK AT %d"):format(m.fork), ("TO THE FORK AT %d"):format(m.fork) }
        or { ("YOUR LEVELING PATH TO %d"):format(m.cap), ("YOUR PATH TO %d"):format(m.cap) }
    local headRoom = inner - (m.way and (card.switch:GetWidth() + SPARE) or 0)
    for _, words in ipairs(tries) do
        if Measure(card.head, words) <= headRoom then break end
    end
    card.switch:SetShown(m.way ~= nil)
    if m.way then card.switch:Pick(m.way) end
    local y = PAD + HEAD_LINE + 12
    local bill = m.bill
    for i = 1, 3 do
        card.labels[i]:SetShown(bill ~= nil)
        card.values[i]:SetShown(bill ~= nil)
    end
    -- The Sell line is never hidden to be shown again in one drawing: the game takes the cursor from a box hidden.
    for _, part in ipairs({ card.held, card.small, card.link }) do part:Hide() end
    card.sell:SetShown(bill ~= nil and m.sells == true)
    card.words:SetShown(bill == nil)
    if not bill then
        local h = Wrap(card.words, m.words or "", inner, LINE13 + 1)
        card.words:ClearAllPoints()
        card.words:SetPoint("TOPLEFT", PAD, -y)
        return y + h + PAD
    end
    local net = bill.back - bill.spent
    local tone = net > 0 and "green" or (net < 0 and "red" or "text")
    card.cost:SetText(Road.About(bill.spent))
    card.back:SetText(Road.About(bill.back))
    card.backLabel:SetText(m.auction and "Return" or "Return from a vendor")
    card.netLabel:SetText(net < 0 and "Loss" or "Profit")
    card.netLabel:SetTextColor(Style.Color(tone))
    card.net:SetText(Road.About(net))
    card.net:SetTextColor(Style.Color(tone))
    y = y + 16 + 28
    if m.heldWords then
        local h = Wrap(card.held, m.heldWords, inner, LINE12 + 1)
        card.held:ClearAllPoints()
        card.held:SetPoint("TOPLEFT", PAD, -y)
        card.held:Show()
        y = y + h
    end
    y = y + 8
    if m.sells then
        card.sell:Fill()
        card.sell:SetWidth(inner)
        card.sell:ClearAllPoints()
        card.sell:SetPoint("TOPLEFT", PAD, -y)
        y = y + 26 + 8
    end
    if m.small then
        local h = Wrap(card.small, m.small, inner, LINE12 + 1)
        card.small:ClearAllPoints()
        card.small:SetPoint("TOPLEFT", PAD, -y)
        card.small:Show()
        y = y + h + 8
    end
    card.link:ClearAllPoints()
    card.link:SetPoint("TOPLEFT", PAD, -y)
    card.link:Show()
    return y + LINE13 + 2 + PAD - 2
end

---------------------------------------------------------------------------
-- The road, a card of its own on one row: LEVELING PATH · 268 TO 300, and a column a stop, as wide as the card
-- shares out. A stop is a round sign with the skill its step reaches (done: a tick; the one you're on: filled
-- gold; the cap: ringed gold), the recipe's name under it on two lines at most, then how many, a chip for what to
-- do first ("learn", "pattern", "buy") or where you are ("you are here", "done"), and the "+" that puts the step on
-- the shopping list; under those, where a pattern past a trainer is got ("at auction · ~30c"). The next rank to train
-- is a small gold pill on the line after the step that reaches it ("Journeyman"), taking no height. Every column keeps
-- SPARE beside its words; only where a name would still need more than two lines does the row run past the card,
-- and the wheel moves along it. Where the road forks, a gold bracket stands over the forked stops with "From 55,
-- your way:" and the ways as small pills over it (Style.Tabs): the way taken gold in a gold line, a way's standing
-- said after its name where it fits, else in its tooltip; a click takes that way.
---------------------------------------------------------------------------
local function BuildRoad(page, width)
    local v = {}
    local inner = width - PAD * 2
    local card = CreateFrame("Frame", nil, page)
    card:SetWidth(width)
    Style.Box(card, 6, "well", "cardLine")
    v.card = card
    local title = Style.Text(card, 11, "gold", nil, true)
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetWordWrap(false)
    local note = Style.Text(card, 12, "muted")
    note:SetPoint("TOPRIGHT", -PAD, -(PAD - 1))
    note:SetJustifyH("RIGHT")
    note:SetWordWrap(false)
    v.title = title
    local scroll = CreateFrame("ScrollFrame", nil, card)
    local lane = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(lane)
    -- Over the stops at a fork, its pills and bracket, on a lane of their own that moves with the stops'.
    local forkScroll = CreateFrame("ScrollFrame", nil, card)
    forkScroll:SetPoint("TOPLEFT", PAD, -(PAD + 14 + 14))
    local forkLane = CreateFrame("Frame", nil, forkScroll)
    forkScroll:SetScrollChild(forkLane)
    local track = lane:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(Style.Color("cardLine"))
    track:SetHeight(2)
    local gold = lane:CreateTexture(nil, "BORDER")
    gold:SetColorTexture(Style.Color("gold"))
    gold:SetHeight(2)
    local thumb = card:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(Style.Color("thumb"))
    thumb:SetHeight(3)
    thumb:Hide()
    local most = 0
    local function PlaceThumb()
        local at = math.max(0, math.min(most, scroll:GetHorizontalScroll() or 0))
        scroll:SetHorizontalScroll(at)
        forkScroll:SetHorizontalScroll(at)
        thumb:SetShown(most > 0)
        if most > 0 then
            local size = math.max(40, inner * inner / (inner + most))
            thumb:SetWidth(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", (inner - size) * at / most, -4)
        end
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Guard(function(self, delta)
        self:SetHorizontalScroll((self:GetHorizontalScroll() or 0) - delta * WHEEL)
        PlaceThumb()
    end))
    -- The next rank to train, a small gold pill on the road's line between the stop that reaches it and the next
    -- (or before the first stop, where it's due before any): "Journeyman", or its first letter where the gap between
    -- the two signs can't hold the word with SPARE. Pointing at it says what to train, who teaches it and where;
    -- a click pins them on the map.
    local rankSign = CreateFrame("Button", nil, lane)
    rankSign.tag = Style.Tag(rankSign, "", nil, true)
    rankSign.tag:SetPoint("CENTER")
    rankSign.tag.fill:Paint("needFill")
    rankSign.tag.text:SetTextColor(Style.Color("gold"))
    rankSign:Hide()
    rankSign:SetScript("OnClick", Guard(function(self)
        if self.trainer and ns.Trainers then ns.Trainers.Pin(self.trainer) end
    end))
    rankSign:SetScript("OnEnter", Guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.title or "", Style.Color("gold"))
        local tr, tg, tb = Style.Color("text")
        if self.who then GameTooltip:AddLine(self.who, tr, tg, tb, true) end
        if self.place then GameTooltip:AddLine(self.place, tr, tg, tb, true) end
        if self.trainer then GameTooltip:AddLine("Click to show them on your map.", Style.Color("muted")) end
        GameTooltip:Show()
    end))
    rankSign:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    -- `o` as Paint has it, the stop it follows (`after`, 0 for before the first), how many stops (`n`), the columns'
    -- width. Between two stops it has the gap between their signs; before the first or after the last, the half
    -- column from the lane's edge to that sign.
    local function PlaceRank(o, rankWords, after, n, col)
        local rank = o.rank
        local word = rank and rank.next or (rankWords:sub(1, 1):upper() .. rankWords:sub(2))
        local tag = rankSign.tag
        local room, x
        if after <= 0 then
            room = col / 2 - DOT / 2
            x = room / 2
        elseif after >= n then
            room = col / 2 - DOT / 2
            x = (n - 0.5) * col + DOT / 2 + room / 2
        else
            room, x = col - DOT, after * col
        end
        tag:Say(word)
        if tag.wide + SPARE > room then tag:Say(word:sub(1, 1)) end
        rankSign:SetSize(tag.wide, tag:GetHeight())
        -- Over the stops, whose columns take the pointer over their signs, so it has the pointer.
        rankSign:SetFrameLevel((lane:GetFrameLevel() or 0) + 5)
        rankSign.title = rankWords:sub(1, 1):upper() .. rankWords:sub(2)
        rankSign.who, rankSign.trainer = o.rankWho, o.rankTrainer
        local place = o.rankTrainer and ns.Trainers and ns.Trainers.Zone(o.rankTrainer)
        rankSign.place = place and ("In " .. place) or nil
        rankSign:ClearAllPoints()
        rankSign:SetPoint("CENTER", lane, "TOPLEFT", x, -(DOT / 2))
        rankSign:Show()
    end
    -- Hidden texts that measure words at a name's sizes.
    local ruler, rulerBold, ruler12 = Style.Text(card, 13, "text"), Style.Text(card, 13, "text", nil, true), Style.Text(card, 12, "muted")
    for _, r in ipairs({ ruler, rulerBold, ruler12 }) do r:SetWordWrap(false) r:Hide() end

    local stops = {}
    local function Stop(i)
        if stops[i] then return stops[i] end
        local s = CreateFrame("Button", nil, lane)
        s:SetScript("OnClick", Guard(function(self) if self.pin then self.pin() end end))
        s.across = true
        s.sign = CreateFrame("Frame", nil, s)
        s.sign:SetSize(DOT, DOT)
        s.sign:SetPoint("TOP")
        s.disc = Style.Circle(s.sign, "well", "lineStrong")
        s.level = Style.Text(s.sign, 12, "text", nil, true)
        s.level:SetPoint("CENTER")
        s.level:SetJustifyH("CENTER")
        s.tick = s.sign:CreateTexture(nil, "OVERLAY")
        s.tick:SetSize(18, 18)
        s.tick:SetPoint("CENTER")
        s.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        s.tick:SetDesaturated(true)
        s.tick:SetVertexColor(Style.Color("gold"))
        -- The recipe's picture is in its tooltip, not on the road.
        s.icon = s:CreateTexture(nil, "ARTWORK")
        s.icon:Hide()
        s.name = Style.Text(s, 13, "text")
        s.bold = Style.Text(s, 13, "text", nil, true)
        for _, t in ipairs({ s.name, s.bold }) do
            t:SetPoint("TOP", 0, -(DOT + 8))
            t:SetJustifyH("CENTER")
            if t.SetMaxLines then t:SetMaxLines(2) end
        end
        s.count = Style.Text(s, 13, "muted")
        s.count:SetWordWrap(false)
        s.tag = Style.Tag(s, "", nil, true)
        s.mark = Style.Tag(s, "", nil, true)
        s.add = Plus(s)
        s.where = Style.Text(s, 12, "muted")
        s.where:SetJustifyH("CENTER")
        s.where:SetWordWrap(false)
        s.glow = Style.ItemTip(s, Road.Needs, nil, nil, true)
        Road.PillTip(s)
        stops[i] = s
        return s
    end

    -- The bracket over a fork's stops, and the ways' pills over it, after "From 55, your way:".
    local bracket = {}
    for i = 1, 3 do
        bracket[i] = forkLane:CreateTexture(nil, "ARTWORK")
        bracket[i]:SetColorTexture(Style.Color("gold"))
    end
    local fromWords = Style.Text(forkLane, 12, "muted")
    fromWords:SetWordWrap(false)
    -- The words of a way's segment: the way taken gold, the others lighter under the pointer.
    local function WayTone(bar)
        for _, b in ipairs(bar.buttons) do
            b.label:SetTextColor(Style.Color(b.selected and "gold" or (b.hover and "text" or "secondary")))
            b.box.line:Paint(b.selected and "gold" or "lineStrong")
        end
    end
    local wayBars = {}
    local function WayBar(n)
        if wayBars[n] then return wayBars[n] end
        local items = {}
        for i = 1, n do items[i] = { "way" .. i, "" } end
        local bar
        bar = Style.Tabs(forkLane, items, function(key)
            local b = bar.byKey[key]
            if b and b.pick then b.pick() end
        end, nil, true)
        for _, b in ipairs(bar.buttons) do
            b:HookScript("OnEnter", Guard(function(self)
                WayTone(bar)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(self.wayName or "", Style.Color("text"))
                Road.AddWayLines(self.lines)
                GameTooltip:Show()
            end))
            b:HookScript("OnLeave", Guard(function()
                WayTone(bar)
                GameTooltip:Hide()
            end))
            -- Tabs repaints every segment on a click; put the words' tones back, also when the way taken is clicked.
            b:HookScript("OnClick", Guard(function() WayTone(bar) end))
        end
        wayBars[n] = bar
        return bar
    end
    -- A name cut to `keep` bytes without leaving half a letter, "..." after it: only where the ways would pass the
    -- page with every standing in the tooltip.
    local function Cut(text, keep)
        if keep >= #text then return text end
        while keep > 0 and text:byte(keep + 1) >= 128 and text:byte(keep + 1) < 192 do keep = keep - 1 end
        return text:sub(1, keep) .. "..."
    end
    -- The fork's pills over the bracket from `left` to `right` along the lane, `laneW` wide.
    local function DrawFork(o, left, right, laneW)
        local fork, ways = o.fork, o.fork.ways
        local n = #ways
        local bar = WayBar(n)
        for count, other in pairs(wayBars) do other:SetShown(count == n) end
        fromWords:SetText(("From %d, your way:"):format(fork.from))
        local fromW = Measure(fromWords, fromWords:GetText())
        local names, needs = {}, {}
        for i, way in ipairs(ways) do
            local b = bar.buttons[i]
            local words = Road.WayWords(way)
            names[i], needs[i] = words.name, words.need
            b.way, b.wayName, b.lines, b.tip = way.id, words.name, words.lines, words.tip
            b.pick = i ~= o.taken and function() Professions.PickWay(o.line, fork.key, way.id) end or nil
        end
        -- Each way's standing after its name; where the pills would pass the lane, the longest gives its standing
        -- to the tooltip first, then names are cut a letter at a time.
        local said = {}
        for i = 1, n do said[i] = needs[i] ~= "No standing needed" end
        local cut = 0
        local function Words(i)
            local name = Cut(names[i], #names[i] - cut)
            return said[i] and (name .. " \194\183 " .. needs[i]) or name
        end
        local room = laneW
        repeat
            for i = 1, n do bar:Set("way" .. i, Words(i)) end
            local over = fromW + 8 + bar:GetWidth() > room
            if over then
                local widest, at = 0, nil
                for i = 1, n do
                    if said[i] and #Words(i) > widest then widest, at = #Words(i), i end
                end
                if at then said[at] = false else cut = cut + 1 end
            end
        until not over or cut > 40
        bar:Pick(o.taken and ("way" .. o.taken) or nil)
        WayTone(bar)
        local total = fromW + 8 + bar:GetWidth()
        local x = math.max(0, math.min(laneW - total, (left + right) / 2 - total / 2))
        fromWords:ClearAllPoints()
        fromWords:SetPoint("LEFT", forkLane, "TOPLEFT", x, -PILLS_H / 2)
        fromWords:Show()
        bar:ClearAllPoints()
        bar:SetPoint("LEFT", forkLane, "TOPLEFT", x + fromW + 8, -PILLS_H / 2)
        bar:Show()
        local top = PILLS_H + 6
        bracket[1]:ClearAllPoints()
        bracket[1]:SetPoint("TOPLEFT", forkLane, "TOPLEFT", left, -top)
        bracket[1]:SetSize(math.max(1, right - left), 1)
        bracket[2]:ClearAllPoints()
        bracket[2]:SetPoint("TOPLEFT", forkLane, "TOPLEFT", left, -top)
        bracket[2]:SetSize(1, BRACKET_H)
        bracket[3]:ClearAllPoints()
        bracket[3]:SetPoint("TOPRIGHT", forkLane, "TOPLEFT", right, -top)
        bracket[3]:SetSize(1, BRACKET_H)
        for _, t in ipairs(bracket) do t:Show() end
    end
    local function HideFork()
        for _, bar in pairs(wayBars) do bar:Hide() end
        for _, t in ipairs(bracket) do t:Hide() end
        fromWords:Hide()
        forkScroll:Hide()
    end

    -- A stop painted for its place: its sign, name and chips, before it's measured and laid out.
    local function Fill(s, item, o, rankWords)
        local step = item.step
        s.tick:SetShown(item.kind == "passed")
        s.pin, s.hint, s.item, s.spell, s.facts, s.needs = nil, nil, nil, nil, nil, nil
        s.tag:Hide()
        s.mark:Hide()
        s.add:Hide()
        s.count:SetText("")
        s.whereFull, s.whereShort = nil, nil
        s.where:SetText("")
        if step then
            -- Measured whole first: where it's cut is worked out once the column's width is.
            s.width = 10000
            Road.PaintStop(s, step, Road.TrainerFor(o.line, step), o.skill)
            s.icon:Hide()
            s.whereFull, s.whereShort = Road.Where(step)
            if item.kind == "passed" then
                s.tag:Hide()
                s.count:SetText("")
                s.mark:Say("done")
                s.mark:Tone("plain")
                s.mark:Show()
            else
                if item.you then
                    s.mark:Say("you are here")
                    s.mark.fill:Paint("needFill")
                    s.mark.text:SetTextColor(Style.Color("gold"))
                    s.mark:Show()
                end
                local shop = o.shopOn and not step.recipe.vein
                s.add:SetShown(shop and true or false)
                if shop then
                    s.add.steps = { step }
                    ns.Shopping.Track(s.add, s.add.steps)
                end
            end
        else
            local rankName = item.kind == "rank" and (rankWords:sub(1, 1):upper() .. rankWords:sub(2)) or ""
            s.name:SetText(item.kind == "wait" and "Pick a way above" or rankName)
        end
        -- The sign: done a gold ring with a tick; yours filled gold; the cap ringed gold; the rest plain.
        local fillKey, lineKey, tone = "well", "lineStrong", "text"
        if item.kind == "passed" then
            fillKey, lineKey = "well", "gold"
            s.level:SetText("")
        elseif item.you or item.kind == "rank" then
            fillKey, lineKey, tone = "gold", "gold", "onGold"
        elseif item.cap or item.kind == "cap" then
            lineKey, tone = "gold", "gold"
        end
        if item.kind == "cap" then s.level:SetText(o.cap) end
        if item.kind == "rank" then s.level:SetText(o.rankAt) end
        if item.kind == "wait" then
            s.level:SetText("?")
            tone = "muted"
        end
        s.disc:Paint(fillKey, lineKey)
        s.level:SetTextColor(Style.Color(tone))
        local quiet = item.kind == "passed" or item.kind == "wait"
        s.bold:SetText(s.name:GetText() or "")
        s.name:SetTextColor(Style.Color(quiet and "muted" or "text"))
        s.name:SetShown(not item.you)
        s.bold:SetShown(item.you == true)
    end

    -- How wide a stop's column must be for all it says, SPARE beside each line; a name on two lines at most.
    local function Needs(s, item)
        local text = (item.you and s.bold or s.name):GetText() or ""
        local need = MIN_COL
        if text ~= "" then
            s.breaks = Breaks(item.you and rulerBold or ruler, text)
            need = math.max(need, s.breaks.two + SPARE)
        else
            s.breaks = nil
        end
        -- How many, its chip and the +, in a row; "you are here" or "done" after them, or on a row of its own under
        -- them where the column is too narrow for both (s.chips with it, s.short without).
        local chips = ((s.count:GetText() or "") ~= "" and Measure(ruler, s.count:GetText()) or 0)
        if s.tag:IsShown() then chips = chips + (chips > 0 and 6 or 0) + s.tag.wide end
        if s.add:IsShown() then chips = chips + (chips > 0 and 6 or 0) + PLUS end
        s.short = chips
        s.chips = chips + (s.mark:IsShown() and ((chips > 0 and 6 or 0) + s.mark.wide) or 0)
        need = math.max(need, chips + SPARE, (s.mark:IsShown() and s.mark.wide or 0) + SPARE)
        if s.whereShort then need = math.max(need, Measure(ruler12, s.whereShort) + SPARE) end
        return need
    end

    -- Lays a stop out in its column, `col` wide, `top` down the lane.
    local function Lay(s, item, col, x, tall, marks)
        s:SetSize(col, tall)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", x, 0)
        s:Show()
        local room = col - SPARE
        local lines = s.breaks and math.min(2, s.breaks.Lines(room)) or 1
        for _, t in ipairs({ s.name, s.bold }) do
            t:SetWidth(room)
            t:SetWordWrap(lines > 1)
            t:SetHeight(lines * LINE13)
        end
        -- How many and the chips, in a row in the middle, under the name.
        local y = DOT + 8 + lines * LINE13 + 4
        -- The step's tooltip and light are over its sign and name; the pill and the + under them have their own.
        Road.Aim(s, 0, 0, 0, math.max(0, tall - y))
        local apart = s.chips + SPARE > col
        local at = (col - (apart and s.short or s.chips)) / 2
        s.count:ClearAllPoints()
        s.count:SetPoint("TOPLEFT", at, -(y + 3))
        if (s.count:GetText() or "") ~= "" then at = at + Measure(ruler, s.count:GetText()) + 6 end
        if s.tag:IsShown() then
            s.tag:ClearAllPoints()
            s.tag:SetPoint("TOPLEFT", at, -(y + 2))
            at = at + s.tag.wide + 6
        end
        s.add:ClearAllPoints()
        s.add:SetPoint("TOPLEFT", at, -y)
        if s.add:IsShown() then at = at + PLUS + 6 end
        if s.mark:IsShown() then
            s.mark:ClearAllPoints()
            if apart then
                s.mark:SetPoint("TOP", 0, -(y + PLUS + 4))
            else
                s.mark:SetPoint("TOPLEFT", at, -(y + 2))
            end
        end
        y = y + PLUS + 4 + (marks and (MARK_H + 2) or 0)
        -- Where its pattern is got: the whole line where it fits, else its short form and the whole in the tooltip.
        local where = s.whereFull
        if where and Measure(ruler12, where) + SPARE > col then
            where = s.whereShort
            if s.facts then
                s.facts[#s.facts + 1] = { s.whereFull, tone = "muted" }
                if Style.Retip then Style.Retip(s) end
            end
        end
        s.where:SetShown(where ~= nil)
        s.where:SetText(where or "")
        s.where:SetWidth(room)
        s.where:ClearAllPoints()
        s.where:SetPoint("TOP", 0, -y)
    end

    -- `o`: the profession (line), your skill, its cap, the rank's first point (floor), the next rank (rank,
    -- rankIndex, rankAt; `ranked` where it's trained now, in DO THIS NOW; `ahead` while it's still to come), the
    -- steps, whether the road ends at the cap (`capped`), the fork (with the way `taken`, or `waits` until one is),
    -- `shopOn`. Returns the card's height.
    function v.Paint(o)
        title:SetText(("LEVELING PATH \194\183 %d TO %d"):format(o.skill, o.cap))
        -- At its right, how to read it; or, where the road stops short of the cap, why.
        note:SetText(o.why or "Point at a step for its cost and where the pattern is sold")
        local plan = o.steps
        local items = {}
        -- The last step behind you, done.
        local kept = Passed(o.line, o.floor, o.skill, plan[1])
        local last = kept[#kept]
        local recipe = last and RecipeOf(o.line, last.spell)
        if recipe then items[1] = { kind = "passed", step = { from = last.from, to = last.to, crafts = last.crafts, recipe = recipe } } end
        for i, step in ipairs(plan) do items[#items + 1] = { kind = "step", step = step, you = i == 1 } end
        local reached = plan[#plan] ~= nil and plan[#plan].to >= o.cap
        -- The next rank, still to come: said under the step it follows.
        local rankWords
        o.rankTrainer, o.rankWho = nil, nil
        local rankAhead = not o.ranked and o.ahead
        if rankAhead then
            rankWords, o.rankTrainer, o.rankWho = Road.RankWords(o.line, o.rank, o.rankIndex, o.rankAt)
            local host
            for _, item in ipairs(items) do
                if item.kind == "step" and item.step.from >= o.rankAt then break end
                host = item
            end
            if host then
                host.rank = true
            elseif items[1] then
                items[1].rank = "first"
            else
                items[1] = { kind = "rank" }
            end
        end
        -- The cap's own sign, where no step reaches it; a rank learned at the cap is the road's end.
        if o.capped and not reached and not (rankAhead and o.rankAt >= o.cap) then items[#items + 1] = { kind = "cap" } end
        if o.waits then items[#items + 1] = { kind = "wait" } end
        if reached then
            for i = #items, 1, -1 do
                if items[i].kind == "step" then items[i].cap = true break end
            end
        end
        local n = math.max(1, #items)
        local need = 0
        for i, item in ipairs(items) do
            local s = Stop(i)
            Fill(s, item, o, rankWords)
            need = math.max(need, Needs(s, item))
        end
        for i = #items + 1, #stops do stops[i]:Hide() end
        -- The columns share the card; where a stop needs more, the row runs past it at that width.
        local col = math.max(inner / n, need)
        local laneW = need > inner / n and math.ceil(col * n) or inner
        local fork = o.fork
        local top = fork and FORK_H or 0
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", PAD, -(PAD + 14 + 14 + top))
        -- As tall as its longest name needs; at a fork, always room for two lines, so a way picked moves nothing.
        local lines = fork and 2 or 1
        for i in ipairs(items) do
            local b = stops[i].breaks
            if b then lines = math.max(lines, math.min(2, b.Lines(col - SPARE))) end
        end
        -- A row more where a stop's "you are here" or "done" goes under its chips, and one where a stop says where
        -- its pattern is got. The next rank takes none: it's a sign on the road's line (PlaceRank).
        local marks, wheres = false, false
        for i in ipairs(items) do
            if stops[i].mark:IsShown() and stops[i].chips + SPARE > col then marks = true end
            if stops[i].whereFull then wheres = true end
        end
        local tall = DOT + 8 + lines * LINE13 + 4 + PLUS + 4 + (wheres and (LINE12 + 2) or 0) + (marks and (MARK_H + 2) or 0)
        local you
        for i, item in ipairs(items) do
            Lay(stops[i], item, col, (i - 1) * col, tall, marks)
            if item.you then you = i end
        end
        -- The next rank's sign on the line, after the stop that reaches it.
        rankSign:Hide()
        for i, item in ipairs(items) do
            if item.rank then PlaceRank(o, rankWords, item.rank == "first" and 0 or i, n, col) end
        end
        -- The line through the signs, gold up to yours.
        track:SetShown(n > 1)
        track:ClearAllPoints()
        track:SetPoint("TOPLEFT", lane, "TOPLEFT", col / 2, -(DOT / 2 - 1))
        track:SetWidth(math.max(1, laneW - col))
        gold:SetShown(you ~= nil and you > 1)
        gold:ClearAllPoints()
        gold:SetPoint("TOPLEFT", lane, "TOPLEFT", col / 2, -(DOT / 2 - 1))
        gold:SetWidth(math.max(1, ((you or 1) - 1) * col))
        if fork then
            local first, final
            for i, item in ipairs(items) do
                if (item.step and item.kind == "step" and item.step.from >= fork.from) or item.kind == "wait" then
                    first, final = first or i, i
                end
            end
            first, final = first or n, final or n
            forkLane:SetSize(math.max(inner, laneW), FORK_H)
            forkScroll:SetSize(inner, FORK_H)
            forkScroll:UpdateScrollChildRect()
            forkScroll:Show()
            DrawFork(o, (first - 1) * col + 10, final * col - 10, math.max(inner, laneW))
        else
            HideFork()
        end
        lane:SetSize(math.max(inner, laneW), tall)
        scroll:SetSize(inner, tall)
        scroll:UpdateScrollChildRect()
        most = math.max(0, laneW - inner)
        -- Opened where you are, the stop behind you in view.
        local view = o.line .. ":" .. tostring(plan[1] and plan[1].to) .. ":" .. math.floor(col)
        if view ~= v.view then
            scroll:SetHorizontalScroll(math.max(0, ((you or 1) - 2) * col))
            v.view = view
        end
        PlaceThumb()
        return PAD + 14 + 14 + top + tall + (most > 0 and 8 or 0) + PAD - 4
    end
    function v.Hide()
        card:Hide()
        thumb:Hide()
        rankSign:Hide()
    end
    return v
end

---------------------------------------------------------------------------
-- Everything the road takes to the cap, by where it comes from: EVERYTHING TO 300 · BY WHERE IT COMES FROM with the
-- gold "Add the path to my shopping list" at its right, then a column a source: Gather it (what a gathering
-- profession of yours gets: ore and the bars you smelt with Mining, leather with Skinning), Make it yourself (with
-- what it's made from), Vendor (with the nearest vendor and "map") and Auction house. Each material: its name,
-- have / need, and a thin bar of the share you have. A source with more than its column holds takes a free column
-- beside it; past that, how many more, all in the breakdown.
---------------------------------------------------------------------------
local function BuildSources(page, width)
    local v = {}
    local inner = width - PAD * 2
    local colW = math.floor((inner - (SRC_COLS - 1) * SRC_GAP) / SRC_COLS)
    local card = CreateFrame("Frame", nil, page)
    card:SetWidth(width)
    Style.Box(card, 6, "well", "cardLine")
    v.card = card
    local title = Style.Text(card, 11, "gold", nil, true)
    title:SetPoint("TOPLEFT", PAD, -(PAD + 7))
    title:SetWordWrap(false)
    v.title = title
    -- The road's crafts onto the shopping list: the page's one gold action; once there, said plainly.
    local add = Style.Button(card, "Add the path to my shopping list", "primary")
    add:SetSize(math.ceil(Style.Wide(add.label, 220)) + 28, 28)
    add:SetPoint("TOPRIGHT", -PAD, -(PAD - 2))
    function add:SetListed(on)
        self.listed = on and true or false
        self:SetLabel(on and "The path is on your shopping list" or "Add the path to my shopping list")
        self:SetKind(on and "plain" or "primary")
        self:SetSize(math.ceil(Style.Wide(self.label, 220)) + 28, 28)
    end
    add:SetScript("OnClick", Guard(function(self) if self.steps and ns.Shopping then ns.Shopping.TopUp(self.steps) end end))
    v.add = add
    local heads, rows, foots = {}, {}, {}
    local function Head(i)
        if heads[i] then return heads[i] end
        local h = CreateFrame("Frame", nil, card)
        h:SetSize(colW, SRC_HEAD)
        h.title = Style.Text(h, 13, "text", nil, true)
        h.title:SetPoint("TOPLEFT")
        h.title:SetWordWrap(false)
        h.note = Style.Text(h, 12, "muted")
        h.note:SetPoint("BOTTOMLEFT", h.title, "BOTTOMRIGHT", 6, 0)
        h.note:SetWordWrap(false)
        heads[i] = h
        return h
    end
    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, card)
        r:SetWidth(colW)
        r.name = Style.Text(r, 13, "text")
        r.name:SetPoint("TOPLEFT", 0, -2)
        r.count = Style.Text(r, 12, "muted")
        r.count:SetPoint("TOPRIGHT", 0, -3)
        r.count:SetJustifyH("RIGHT")
        r.count:SetWordWrap(false)
        r.track = r:CreateTexture(nil, "ARTWORK")
        r.track:SetColorTexture(Style.Color("line"))
        r.track:SetHeight(3)
        r.fill = r:CreateTexture(nil, "OVERLAY")
        r.fill:SetHeight(3)
        Style.ItemTip(r, Road.Needs, nil, 0, true)
        rows[i] = r
        return r
    end
    local function Foot(i)
        if foots[i] then return foots[i] end
        local f = CreateFrame("Frame", nil, card)
        f:SetSize(colW, LINE12)
        f.text = Style.Text(f, 12, "muted")
        f.text:SetPoint("TOPLEFT")
        f.text:SetWordWrap(false)
        f.map = Link(f, 12, "map")
        foots[i] = f
        return f
    end

    -- Where each material comes from, by your professions: { gather, make, vendor, auction }, and the gathering
    -- skills that apply, in words.
    local function Sort(o)
        local lines, gathered = SourceLines()
        local groups = { gather = {}, make = {}, vendor = {}, auction = {} }
        local skills, from, makers = {}, {}, {}
        for _, e in ipairs(o.all) do
            local key, by = Source(e.item, lines, gathered)
            groups[key][#groups[key] + 1] = e
            if key == "gather" then
                skills[by.line] = ("%s %d"):format(by.name, by.skill)
            elseif key == "make" then
                makers[#makers + 1] = by
            end
        end
        local said = {}
        for _, words in pairs(skills) do said[#said + 1] = words end
        table.sort(said)
        -- What the made ones are made from, each named once.
        local seen = {}
        for _, recipe in ipairs(makers) do
            for _, reagent in ipairs(recipe.reagents or {}) do
                if not seen[reagent.item] then
                    seen[reagent.item] = true
                    from[#from + 1] = Compat.ItemName(reagent.item) or "..."
                end
            end
        end
        return groups, table.concat(said, ", "), from
    end

    -- `o`: the materials ({ item, need, have }, most still to get first), the cap or the fork they run to, the
    -- road's crafting steps and whether the list is on. `room`: the height it may take. Returns its height.
    -- `least`: the rows a column lists before "and N more" whatever the room (SRC_LEAST unless said).
    function v.Paint(o, room, least)
        least = least or SRC_LEAST
        title:SetText((o.waits and ("EVERYTHING TO THE FORK AT %d") or "EVERYTHING TO %d"):format(o.at) .. " \194\183 BY WHERE IT COMES FROM")
        add:SetShown(o.shopOn and #o.crafting > 0)
        if o.shopOn and #o.crafting > 0 then
            add.steps = o.crafting
            ns.Shopping.Track(add, o.crafting)
        end
        local groups, skills, from = Sort(o)
        local order = {}
        for _, key in ipairs({ "gather", "make", "vendor", "auction" }) do
            if #groups[key] > 0 then order[#order + 1] = key end
        end
        local top = PAD + HEAD_LINE + 12
        -- Room for a line at a column's foot only where one has a line to say there.
        local footed = #groups.make > 0 or #groups.vendor > 0
        local rowsBase = room - top - SRC_HEAD - PAD
        local fit = math.max(least, math.floor((rowsBase - (footed and (LINE12 + 4) or 0)) / SRC_ROW))
        -- Columns a source: one each, and a free one to the source that most needs it, while any are free.
        local cols = {}
        for _, key in ipairs(order) do cols[key] = 1 end
        local free = SRC_COLS - #order
        while free > 0 do
            local most, pick = 0, nil
            for _, key in ipairs(order) do
                local over = #groups[key] - cols[key] * fit
                if over > most then most, pick = over, key end
            end
            if not pick then break end
            cols[pick], free = cols[pick] + 1, free - 1
        end
        local TITLES = { gather = "Gather it", make = "Make it yourself", vendor = "Vendor", auction = "Auction house" }
        local slot, used, h, deepest = 0, 0, 0, 0
        for _, key in ipairs(order) do
            local list = groups[key]
            local x0 = PAD + slot * (colW + SRC_GAP)
            h = h + 1
            local head = Head(h)
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", card, "TOPLEFT", x0, -top)
            head.title:SetText(TITLES[key])
            head.note:SetText(key == "gather" and skills ~= "" and ("\194\183 " .. skills) or "")
            head:Show()
            -- At its foot (worked out first, as its rows have the room it leaves): what the made ones are made from; who
            -- sells the vendor's.
            local f = Foot(h)
            local footTall = 0
            f.map:Hide()
            local words
            if key == "make" and #from > 0 then
                words = "From " .. (#from <= 2 and table.concat(from, " and ") or (from[1] .. (" and %d more"):format(#from - 1)))
            elseif key == "vendor" and ns.Shopping and ns.Shopping.Vendor then
                local items = {}
                for _, e in ipairs(list) do items[#items + 1] = e.item end
                local shop = ns.Shopping.Vendor(items)
                if shop then
                    local place = ns.Trainers and ns.Trainers.Zone(shop)
                    words = shop.name .. (place and (", " .. place) or "") .. " \194\183"
                    f.map.go = function() if ns.Trainers then ns.Trainers.Pin(shop) end end
                    f.map:Show()
                end
            end
            f:SetShown(words ~= nil)
            if words then
                local spanW = cols[key] * colW + (cols[key] - 1) * SRC_GAP
                -- Shorter words where the line wouldn't fit with SPARE to its side: the place gives way whole, then
                -- the name alone; what it's made from, the first and how many more; never cut.
                local mapW = f.map:IsShown() and (f.map.wide + 4) or 0
                local lineRoom = spanW - mapW - SPARE
                local tries = { words }
                if key == "vendor" then
                    tries[2] = words:match("^([^,]+)") .. " \194\183"
                elseif #from > 1 then
                    tries[2] = "From " .. from[1] .. (" and %d more"):format(#from - 1)
                end
                for _, try in ipairs(tries) do
                    f.text:SetWidth(0)
                    f.text:SetText(try)
                    if Style.Wide(f.text, #try * 6) <= lineRoom then break end
                end
                footTall = Wrap(f.text, f.text:GetText(), lineRoom, LINE12)
                f:SetHeight(footTall)
                f.map:ClearAllPoints()
                f.map:SetPoint("LEFT", f.text, "RIGHT", 4, 0)
            end
            -- Its rows have the room the foot leaves.
            local rowsRoom = rowsBase - (footTall > 0 and (footTall + 4) or 0)
            -- Its rows, down a column and on into the next it has; where the last can't hold the rest, how many more.
            -- A column lists `least` rows (or all it has) before it moves on or says how many more, room or not.
            local c, y, i, gy, inCol = 0, 0, 1, 0, 0
            while i <= #list do
                local e = list[i]
                local r = Row(used + 1)
                r.count:SetText(("|cff%s%d|r / %d"):format(e.have >= e.need and Style.hex.green or Style.hex.red, e.have, e.need))
                local tall = Wrap(r.name, Compat.ItemName(e.item) or "...", colW - Style.Wide(r.count, 50) - SPARE, LINE13)
                local rowH = SRC_ROW + tall - LINE13
                local lastCol = c + 1 >= cols[key]
                local after = (#list > i and lastCol) and SRC_ROW or 0
                local full = y + rowH + after > rowsRoom and inCol >= least
                if full and not lastCol then
                    c, y, inCol = c + 1, 0, 0
                else
                    used = used + 1
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", card, "TOPLEFT", x0 + c * (colW + SRC_GAP), -(top + SRC_HEAD + y))
                    r:Show()
                    if full then
                        r.item, r.note = nil, nil
                        r.count:SetText("")
                        Wrap(r.name, ("and %d more, all in the breakdown"):format(#list - i + 1), colW, LINE13)
                        r.name:SetTextColor(Style.Color("muted"))
                        r.track:Hide()
                        r.fill:Hide()
                        r:SetHeight(SRC_ROW)
                        y = y + SRC_ROW
                        gy = math.max(gy, y)
                        break
                    end
                    r.item, r.spell = e.item, nil
                    r.note = ("You have %d of %d."):format(e.have, e.need)
                    r.name:SetTextColor(Style.Color("text"))
                    r.track:ClearAllPoints()
                    r.track:SetPoint("TOPLEFT", 0, -(tall + 3))
                    r.track:SetWidth(colW)
                    r.track:Show()
                    local share = math.max(0, math.min(1, e.have / math.max(1, e.need)))
                    r.fill:SetColorTexture(Style.Color(share >= 1 and "green" or "muted"))
                    r.fill:ClearAllPoints()
                    r.fill:SetPoint("TOPLEFT", r.track, "TOPLEFT")
                    r.fill:SetWidth(math.max(1, colW * share))
                    r.fill:SetShown(share > 0)
                    r:SetHeight(rowH)
                    if Style.Retip then Style.Retip(r) end
                    y, inCol = y + rowH, inCol + 1
                    gy = math.max(gy, y)
                    i = i + 1
                end
            end
            if footTall > 0 then
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", card, "TOPLEFT", x0, -(top + SRC_HEAD + gy + 4))
                gy = gy + 4 + footTall
            end
            deepest = math.max(deepest, gy)
            slot = slot + cols[key]
        end
        for i = h + 1, #heads do heads[i]:Hide() end
        for i = h + 1, #foots do foots[i]:Hide() end
        for i = used + 1, #rows do rows[i]:Hide() end
        return top + SRC_HEAD + deepest + PAD
    end
    return v
end

---------------------------------------------------------------------------
-- The line under the last card: the nearest trainer for your rank with "show on map", and at its right "Open your
-- Tailoring window once so this uses the recipes you know." until that window has been seen, then "bank checked N
-- days ago" where what's counted from your bank is more than a day old.
---------------------------------------------------------------------------
local function BuildFoot(page, width)
    local v = {}
    local where = Style.Text(page, 12, "muted")
    where:SetWordWrap(false)
    local pin = Link(page, 12, "show on map")
    local bank = Style.Text(page, 12, "muted")
    bank:SetJustifyH("RIGHT")
    bank:SetWordWrap(false)
    local note = Style.Text(page, 12, "muted")
    note:SetJustifyH("RIGHT")
    note:SetWordWrap(false)
    v.where, v.bank, v.note = where, bank, note
    -- `trainer` to name, whether materials are counted (`counted`), `y` down the page, and `message`, nil or the words
    -- for the right of the line.
    function v.Paint(trainer, counted, y, message)
        local seen = type(ns.char.bankSeen) == "number" and ns.char.bankSeen or nil
        local age = seen and (Now() - seen) or 0
        bank:SetShown(counted and seen ~= nil and age > DAY)
        local bankW = 0
        if bank:IsShown() then
            bank:SetText("bank checked " .. Compat.DaysAgo(math.floor(age / DAY)))
            bank:ClearAllPoints()
            bank:SetPoint("TOPRIGHT", page, "TOPLEFT", width, -y)
            bankW = Style.Wide(bank, 150) + SPARE
        end
        note:SetShown(message ~= nil)
        if message then
            note:SetText(message)
            note:ClearAllPoints()
            note:SetPoint("TOPRIGHT", page, "TOPLEFT", width - bankW, -y)
            bankW = bankW + Style.Wide(note, #message * 6) + SPARE
        end
        where:SetShown(trainer ~= nil)
        pin:SetShown(trainer ~= nil)
        if trainer then
            local place = ns.Trainers.Zone(trainer)
            where:SetText(("Nearest trainer: |cff%s%s|r%s \194\183"):format(Style.hex.text, trainer.name, place and (", " .. place) or ""))
            where:SetWidth(math.min(Style.Wide(where, 300), width - bankW - pin.wide - 4 - SPARE))
            where:ClearAllPoints()
            where:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            pin.go = function() ns.Trainers.Pin(trainer) end
            pin:ClearAllPoints()
            pin:SetPoint("LEFT", where, "RIGHT", 4, 0)
        end
    end
    function v.Hide()
        where:Hide()
        pin:Hide()
        bank:Hide()
        note:Hide()
    end
    return v
end

Window.Page("professions", function(page)
    local width = Window.fullWidth
    local selected
    local leftW = math.floor(width * NOW_SHARE)
    local rightW = width - leftW - CARDS_GAP
    local TimedPaint
    local top = BuildTop(page, width, function(line)
        selected = line
        TimedPaint()
    end)
    local now = BuildNow(page, leftW)
    local money = BuildMoney(page, rightW, function(key)
        if selected then Professions.SetWay(selected, key) end
    end, function()
        if Style.Sheet.IsOpen(SHEET_KEY) then
            Style.Sheet.Close()
        else
            Style.Sheet.Open(page, SHEET_W, FillBill, SHEET_KEY)
        end
    end)
    local road = BuildRoad(page, width)
    local sources = BuildSources(page, width)
    local foot = BuildFoot(page, width)

    -- Fishing's own cards and road, made the first time it's chosen.
    local fishView
    -- A profession at its cap: RECIPES TO FIND, FOR ENDGAME and WORTH MAKING (AtCapPage.lua), made the first time
    -- one is drawn.
    local capView
    -- The recipes counted as known at the cap while a beta pretends a skill: { key, set }, made once a skill.
    local pretendKnown
    -- Everything of the road, out of sight, before each painting of it; the two cards stay up while a crafting
    -- profession is drawn again, so the money card's Sell box keeps the cursor.
    local function HideAll(crafting)
        if fishView then fishView:Hide() end
        if capView then capView.Hide() end
        if not crafting then
            now:Hide()
            money:Hide()
        end
        sources.card:Hide()
        road.Hide()
        foot.Hide()
        -- Nothing for the breakdown until a bill is drawn.
        shown = nil
    end

    -- Each profession's road as last worked out, kept while nothing it's worked out from has changed: your skill
    -- and cap, the recipes you know, what's in your bags, and the prices. A name the game loads redraws the page,
    -- and so does every switch between professions, and neither works the road out again. `bags` moves when the
    -- game says your bags changed; the page then asks Professions.OneRoad again, which keeps one answer for the page
    -- and the panel alike and works it out again only where the change touched an item the road reads.
    local plans, bags = {}, 0
    local Paint
    -- Where the road's auction prices came from and how old the oldest is, in a line, worked out with the road:
    -- each material its steps would buy at auction (a vendor's price is no auction price) and each craft it
    -- counts at an auction price. "some prices are old" once one is older than ItemPrices.OLD. Nil where it uses
    -- none: a road of vendors' materials and vendors' sales needs no line.
    local function PricesLine(steps)
        local prices = ns.ItemPrices
        if not (prices and prices.Auction) then return nil end
        local oldest, from = nil, {}
        local function Saw(item)
            if not item or Professions.IsVendor(item) then return end
            local price, age, where = prices.Auction(item)
            if price then
                oldest = math.max(oldest or 0, age or 0)
                from[where or "searched"] = true
            end
        end
        for _, step in ipairs(steps) do
            if not step.bought then
                for _, reagent in ipairs(step.recipe.reagents or {}) do Saw(reagent.item) end
            end
            if (step.atAuction or 0) > 0 then Saw(step.recipe.item) end
        end
        if not oldest then return nil end
        if oldest > (prices.OLD or 0) then return "Some prices are old. Search the auction house to refresh" end
        local who = (from.auctionator and from.searched and "Auctionator and your own searches")
            or (from.auctionator and "Auctionator") or "your auction searches"
        return ("Prices from %s, %s"):format(who, Compat.DaysAgo(math.floor(oldest / 86400)))
    end
    -- The road the switch isn't on, worked out a piece a frame while the page is up on the same profession
    -- (Professions.Prepare: about half a solve each), so flipping to it costs no solve. A later paint starts again.
    local warming
    local function Warm(line, skill, cap, known, rankAt, profit)
        if not Professions.Prepare then return end
        local job = {}
        warming = job
        local function Step()
            if warming ~= job or not page:IsVisible() or selected ~= line then return end
            if Professions.Prepare(line, skill, cap, known, rankAt, { profit = profit, copies = Professions.Copies() }) then
                warming = nil
                return
            end
            Compat.After(0, Step)
        end
        Compat.After(0, Step)
    end
    function TimedPaint()
        local started = debugprofilestop and debugprofilestop()
        xpcall(Paint, ns.Report)
        -- The breakdown, open, follows: another way, the switch flipped, the number sold, a name loaded; it closes
        -- where the road shown has no bill.
        if Style.Sheet.IsOpen(SHEET_KEY) or (capView and capView.SheetOpen()) then Style.Sheet.Refresh() end
        if started and ns.Timed then ns.Timed("Professions page, drawn", started) end
    end

    -- The road worked out for `current` (or kept from the last paint), with what the page shows of it.
    local function Worked(current)
        local skill, cap, line = current.skill, current.cap, current.line
        local rank = Professions.Rank(cap)
        -- The skill its next rank is learned at: the usual, or the profession's own.
        local rankAt = Professions.At(line, rank)
        local rankIndex = 1
        for i, r in ipairs(Professions.RANKS) do if r == rank then rankIndex = i end end
        -- What you know: as last seen in its window, else (and for a skill a beta pretends) every trainer recipe up
        -- to your skill.
        local seen = not current.pretend and Professions.Remembered(line)
        local set = seen and seen.known
        if not set then
            set = {}
            for _, recipe in ipairs(Professions.Recipes(line)) do
                if recipe.how == 1 and recipe.learn <= skill then set[recipe.spell] = true end
            end
        end
        local function known(spell) return set[spell] end
        local prices = ns.ItemPrices
        local knownCount = 0
        for _ in pairs(set) do knownCount = knownCount + 1 end
        -- The way shown: the cheapest, or Most profit where the switch is on it; a gathering profession has no
        -- crafts to sell, so no switch and no bill.
        local way = not Professions.IsGathering(line) and Professions.Way(line) or nil
        local key = table.concat({ skill, cap, tostring(rankAt), seen and "seen" or "trainer", knownCount, tostring(Professions.Priced and Professions.Priced()),
            prices and prices.seen or 0, prices and prices.scans or 0, tostring(prices and prices.useAuctionator), bags, tostring(Professions.Plan), tostring(Professions.OneRoad),
            tostring(Compat.Faction()), Professions.RoadKey(line) }, ";")
        local kept = plans[line]
        if not (kept and kept.key == key) then
            local one = Professions.OneRoad(line, skill, cap, known, rankAt, { profit = way == "profit", copies = Professions.Copies() })
            -- Whether anything sells at auction, whether anything could, and the prices' line, once here.
            local auction, sells = false, false
            for _, step in ipairs(one.steps) do
                if step.auction then auction = true end
                if step.net then sells = true end
            end
            -- And the receipt taken apart, with what you already hold off its cost (Professions.Bill).
            kept = { key = key, one = one, auction = auction, sells = sells, prices = PricesLine(one.steps),
                     bill = Professions.Bill and Professions.Bill(one) or nil }
            plans[line] = kept
        end
        if way then Warm(line, skill, cap, known, rankAt, way ~= "profit") end
        kept.rank, kept.rankAt, kept.rankIndex, kept.way, kept.seen = rank, rankAt, rankIndex, way, seen
        kept.floor = rankIndex > 1 and Professions.RANKS[rankIndex - 1].cap or 0
        return kept
    end

    -- The money card's words, and what the breakdown shows (`shown`), for the road worked out.
    local function MoneyWords(current, kept, crafts, unit)
        local one, way = kept.one, kept.way
        local skill, cap = current.skill, current.cap
        local m = { cap = cap, way = way, fork = one.waits and one.fork and one.fork.from or nil }
        local receipted = way ~= nil and one.sale ~= nil and #one.steps > 0 and kept.bill ~= nil
        if not receipted then
            if Professions.IsGathering(current.line) then
                m.words = crafts > 0 and ("Nothing to buy: about %d %ss to %d, on the path below."):format(crafts, unit, one.stuck or cap)
                    or "Nothing to buy."
            elseif skill >= cap and not kept.rankAt then
                m.words = ("Nothing left to make: %s is at %d."):format(current.name, cap)
            elseif one.waits and #one.steps == 0 then
                m.words = "Pick your way over the path below to see what it costs."
            else
                m.words = "Nothing on this path has a price to count yet."
            end
            return m
        end
        local bill, o = kept.bill, { at = one.stuck or one.at or cap }
        m.bill, m.auction, m.sells = bill, kept.auction, kept.sells
        m.heldWords = bill.held > 0 and ("plus %s of mats you already have"):format(Road.About(bill.held):sub(2)) or nil
        local cutShare = math.floor(((ns.ItemPrices and ns.ItemPrices.CUT) or 0) * 100 + 0.5)
        local small = { ("About %d craft%s"):format(crafts, crafts == 1 and "" or "s") }
        local prices = kept.prices
        local unseen = one.sale and not one.sale.seen and next(one.sale.missing or {}) ~= nil
        if prices then
            small[#small + 1] = (prices:sub(1, 1):lower() .. prices:sub(2)):gsub("%. Search", ": search")
        elseif unseen then
            small[#small + 1] = "no auction prices yet: search the auction house to price this path"
        end
        if kept.auction then small[#small + 1] = ("return is after the %d%% auction cut"):format(cutShare) end
        m.small = table.concat(small, " \194\183 ")
        -- The breakdown's words: which way and how far, how many crafts from where and the way taken at the fork,
        -- what the return is after, where the prices came from.
        local fork, taken = one.fork, one.taken
        local wayName = fork and taken and fork.ways[taken] and Road.WayWords(fork.ways[taken]).name or nil
        local to = one.waits and ("to %d, the fork"):format(o.at) or ("to %d"):format(o.at)
        local title = (way == "profit" and "Most profit, " or "Cheapest way, ") .. to
        local note = ("%d craft%s from %d"):format(bill.crafts, bill.crafts == 1 and "" or "s", skill)
        if one.waits then
            note = note .. ", up to the fork"
        elseif wayName then
            note = note .. (", the %s way"):format(wayName)
        end
        if way == "profit" and one.same then note = note .. ", same as Cheapest" end
        local cut = kept.auction and ("Return is after the auction house's %d%% cut"):format(cutShare) or nil
        -- The crafts of the way shown, for the sheet's "Add all to shopping list" (a vein mined is no craft to list).
        local crafting = {}
        for _, step in ipairs(one.steps) do
            if not step.recipe.vein then crafting[#crafting + 1] = step end
        end
        shown = { bill = bill, line = current.line, way = way, sells = kept.sells, auction = kept.auction, title = title,
                  note = note, cut = cut, prices = prices, heldWords = m.heldWords, crafting = crafting }
        return m
    end

    function Paint()
        local mine = Professions.Mine()
        -- Fishing after the crafts, when you have it: a button like theirs.
        local fish = ns.Fishing and ns.Fishing.Mine()
        if fish then
            local all = {}
            for i, p in ipairs(mine) do all[i] = p end
            all[#all + 1] = fish
            mine = all
        end
        local guildOn = ns.Crafters ~= nil and ns.Crafters.running == true and ns.GuildCrafts ~= nil
        local current
        for _, p in ipairs(mine) do if p.line == selected then current = p end end
        if not (current and (Professions.Name(selected) or (fish and selected == fish.line))) then
            current = mine[1]
            selected = current and current.line or nil
        end
        top.Paint(mine, current, guildOn)
        HideAll(current ~= nil and not (fish and current == fish))
        if not current then return end
        if fish and current == fish then
            fishView = fishView or ns.FishingPage.Build(page, { width = width, bodyY = BODY_Y, cardW = FISH_CARD_W,
                rightX = width - FISH_CARD_W })
            fishView:Paint(fish)
            return
        end

        local line, skill, cap = current.line, current.skill, current.cap
        -- At the cap, with no rank to learn after it, the page is what's left to do there: the recipes still to
        -- find, its crafts for endgame and what's worth making. The road, DO THIS NOW and the money card are for
        -- getting there.
        if skill >= cap and not Professions.At(line, Professions.Rank(cap)) and not Professions.IsGathering(line) and ns.AtCapPage then
            now:Hide()
            money:Hide()
            capView = capView or ns.AtCapPage.Build(page, width)
            local seen = not current.pretend and Professions.Remembered(line)
            local known = seen and seen.known or nil
            -- A skill a beta pretends has no window to have seen: every trainer recipe up to it counts as known,
            -- as the road below the cap counts them, made once a profession and skill so the cards' keys hold.
            if current.pretend then
                local key = line .. ":" .. skill
                if not (pretendKnown and pretendKnown.key == key) then
                    pretendKnown = { key = key, set = {} }
                    for _, recipe in ipairs(Professions.Recipes(line) or {}) do
                        if recipe.how == 1 and recipe.learn <= skill then pretendKnown.set[recipe.spell] = true end
                    end
                end
                known = pretendKnown.set
            end
            local trainer = ns.Trainers and ns.Trainers.Nearest("skill" .. line, #Professions.RANKS, skill)
            -- The cards end where the foot line under them keeps 12 of the page spare.
            local y = capView.Paint({ line = line, name = current.name, known = known, trainer = trainer, y = BODY_Y,
                bottom = Window.contentHeight - 6 - LINE12 - SPARE })
            foot.Paint(trainer, false, y + 6, ns.AtCapPage.SOURCES)
            page.tall = y + 6 + LINE12
            return
        end
        local kept = Worked(current)
        local one = kept.one
        local steps, fork, waits = one.steps, one.fork, one.waits
        local rank, rankAt, rankIndex = kept.rank, kept.rankAt, kept.rankIndex
        local crafts = 0
        for _, step in ipairs(steps) do
            if not step.bought then crafts = crafts + step.crafts end
        end
        local unit = Professions.IsGathering(line) and "vein" or "craft"
        local ahead = rankAt ~= nil and skill < rankAt
        local ranked = rankAt ~= nil and skill >= rankAt
        -- The nearest trainer for your rank, or the next one once you're ready for it.
        local trainer = ns.Trainers and ns.Trainers.Nearest("skill" .. line, ranked and rankIndex + 1 or rankIndex, skill)

        -- DO THIS NOW.
        local first = steps[1]
        local last
        if one.stuck then
            last = ("Past %d, only patterns you'd have to find give skill."):format(one.stuck)
        elseif skill >= cap and not rankAt then
            last = "That's as far as it goes."
        end
        if waits and not first then last = ("The path forks at %d: pick your way on it below."):format(fork.from) end
        -- The room the road's biggest step takes for its materials, worked out with the road (again only while a
        -- name it measured hadn't loaded, or the shopping list is switched on or off).
        local listOn = ns.Shopping ~= nil and ns.Shopping.running == true
        if kept.matsRoom == nil or kept.matsGuessed or kept.matsList ~= listOn then
            kept.matsRoom, kept.matsGuessed = MatsRoom(now, line, kept.floor, steps, listOn)
            kept.matsList = listOn
        end

        -- The road, where there's one (a last step still has a road, and so does a fork waiting on your pick), and
        -- everything it takes, by where it comes from, most still to get first: worked out before the top row, which
        -- has what the page leaves once they have their least.
        local shopOn = listOn
        local hasRoad = #steps > 0 or ahead or fork
        local roadH, src, least = 0, nil, 0
        if hasRoad then
            roadH = road.Paint({ line = line, skill = skill, cap = cap, floor = kept.floor, rank = rank, rankIndex = rankIndex,
                rankAt = rankAt, ranked = ranked, ahead = ahead and not waits, capped = not one.stuck and not waits and skill < cap,
                fork = fork, taken = one.taken, waits = waits, steps = steps, shopOn = shopOn,
                why = (one.stuck and last) or (Professions.IsGathering(line) and "Point at a step for how surely it gives a point") or nil })
            local all = {}
            for item, need in pairs(one.totals) do
                all[#all + 1] = { item = item, need = need, have = Compat.ItemCount(item, true) }
            end
            table.sort(all, function(a, b)
                local sa, sb = a.need - a.have, b.need - b.have
                if sa ~= sb then return sa > sb end
                return a.item < b.item
            end)
            if #all > 0 then
                local crafting = {}
                for _, step in ipairs(steps) do
                    if not step.recipe.vein then crafting[#crafting + 1] = step end
                end
                src = { all = all, at = waits and fork.from or cap, waits = waits, crafting = crafting, shopOn = shopOn }
                -- Its least: SRC_LEAST rows a column, with no room to spare.
                least = sources.Paint(src, 0)
            end
        end

        -- DO THIS NOW keeps the road's biggest step's room for its materials, as far as the page holds it with the
        -- road and the materials' least under it; past that, only what the step in hand takes.
        local nowWords = {
            head = first and "DO THIS NOW" or (waits and "CHOOSE YOUR WAY" or (skill >= cap and "AT THE CAP" or "NOTHING TO MAKE YET")),
            note = first and Road.Span(first, " \226\134\146 ") or nil,
            rank = ranked and rank or nil, rankIndex = rankIndex, rankAt = rankAt,
            first = first, second = steps[2], skill = skill, line = line, trainer = first and Road.TrainerFor(line, first) or nil,
            words = not first and last or nil, matsRoom = kept.matsRoom,
        }
        local nowH = PaintNow(now, nowWords)
        local topRoom = Window.contentHeight - BODY_Y - GAP - (hasRoad and (roadH + GAP) or 0) - least - FOOT_LINE
        if nowH > topRoom and (kept.matsRoom or 0) > 0 then
            nowWords.matsRoom = math.max(0, kept.matsRoom - (nowH - topRoom))
            nowH = PaintNow(now, nowWords)
        end
        local moneyH = PaintMoney(money, MoneyWords(current, kept, crafts, unit))
        local row = math.max(nowH, moneyH)
        now:SetHeight(row)
        money:SetHeight(row)
        now:ClearAllPoints()
        now:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -BODY_Y)
        now:Show()
        money:ClearAllPoints()
        money:SetPoint("TOPLEFT", page, "TOPLEFT", leftW + CARDS_GAP, -BODY_Y)
        money:Show()
        local y = BODY_Y + row + GAP

        local counted = false
        if hasRoad then
            road.card:SetHeight(roadH)
            road.card:ClearAllPoints()
            road.card:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            road.card:Show()
            y = y + roadH + GAP
            if src then
                local srcH = sources.Paint(src, Window.contentHeight - y - FOOT_LINE)
                -- Where even that runs past the window, fewer rows a column, down to none (a column's heading and "and N
                -- more, all in the breakdown" alone), and "and N more".
                local fewer = SRC_LEAST
                while fewer > 0 and y + srcH + 6 + LINE12 > Window.contentHeight do
                    fewer = fewer - 1
                    srcH = sources.Paint(src, Window.contentHeight - y - FOOT_LINE, fewer)
                end
                sources.card:SetHeight(srcH)
                sources.card:ClearAllPoints()
                sources.card:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
                sources.card:Show()
                y = y + srcH
                counted = true
            end
        end
        -- Until its window has been seen, the road is from every trainer recipe to your skill: the foot line says so.
        local message = (not kept.seen and not Professions.IsGathering(line))
            and ("Open your %s window once so this uses the recipes you know."):format(current.name) or nil
        foot.Paint(trainer, counted, y + 6, message)
        page.tall = y + 6 + LINE12
    end

    page.Refresh = TimedPaint
    -- The switch flipped, a way picked or the number sold at auction typed, here or on the profession panel: the
    -- road is drawn again now, if the page is up.
    Professions.OnRoadChange(function()
        if page:IsVisible() then TimedPaint() end
    end)
    -- The shopping list changed (an add, a Clear): DO THIS NOW's "+" and ticks follow it.
    if ns.Shopping and ns.Shopping.OnChange then
        ns.Shopping.OnChange(function()
            if page:IsVisible() then TimedPaint() end
        end)
    end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED", "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    local queued = false
    events:SetScript("OnEvent", Guard(function(_, event)
        if event == "BAG_UPDATE_DELAYED" then bags = bags + 1 end
        if not page:IsVisible() or queued then return end
        queued = true
        Compat.After(0.3, function()
            queued = false
            if page:IsVisible() then TimedPaint() end
        end)
    end))
end, nil, true)
