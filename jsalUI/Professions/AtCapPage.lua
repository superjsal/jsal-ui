-- The Professions page at a profession's cap, under its header and buttons: three cards, one over the other.
--   RECIPES TO FIND: "You know 142 of 190 · 48 to find" with a thin gold bar of what you know, then the first
--   six groups three across (the rest in a line under them), each "<group> · n" with its first recipe and where
--   it's had ("Qia, Winterspring · no standing needed"); a raid's group dimmed, "opens 9 Dec", until raids open;
--   "Show all 48 ›" opens the side sheet with every one of them. Until the profession's window has been open once,
--   it says so in place of counts.
--   FOR ENDGAME: its crafts on your Gear plan ("your chest" and "you know it" or "at a trainer") and on your
--   raid-night list ("you know it, mats for 4"), three of each, the whole lists in the side sheet. One you don't know
--   says under its name where it's had, in the RECIPES TO FIND card's words ("Rin'wosho the Trader, Stranglethorn
--   Vale · needs Honored with Zandalar Tribe"). Where long names would take the page past its foot, fewer of these
--   rows show.
--   WORTH MAKING: four of the crafts you know that earn most at auction, what's in your bags for them, and "~ +42s"
--   a craft, the heading's note saying once what that number is; "Open Crafting profit ›" for the rest.
-- While the shopping list is on, a row has the page's round "+" at its right where there's something to put on it:
-- a craft worth making (one a click, five with Shift, as Crafting profit's "+"); a Gear plan craft you know (one);
-- a raid-night craft you know (as many crafts as raid night still wants of it); a recipe a vendor of your side sells
-- for gold, in the cards and the sheets (its pattern, as an item). Each turns to a green tick once the list holds
-- it, and back after a Clear (the page is drawn again at each change to the list).
-- The RECIPES TO FIND sheet has a search box at its top: it filters the recipes as you type (see SearchBox).
-- Every part is made the first time a profession at its cap is drawn and used again after; the lists are AtCap's,
-- worked out once for what they're worked out from. Names wrap onto more lines, never cut.
local _, ns = ...
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

local View = {}
ns.AtCapPage = View

-- The line at the page's foot, at its right.
View.SOURCES = "Recipe sources are from Wowhead's Forever lists and may miss a few"
View.FIND_KEY, View.ENDGAME_KEY = "atcap-find", "atcap-endgame"

-- A card's padding, the room between cards, the least room between two things on a line, a line of 13 px words
-- and of 12, an icon, and where words start after it.
local PAD, GAP, SPARE, LINE13, LINE12, ICON, TEXT_X = 16, 14, 12, 17, 15, 16, 22
-- A card's heading line, and where its first line under the heading starts.
local HEAD_Y, BODY_TOP = 44, 44
-- RECIPES TO FIND: the count's line, the rule under it, the room above and under a row of groups, the gold bar.
local COUNT_Y, COUNT_H, GROUPS_RULE, ROW_AIR, BAR_W = 36, 24, 70, 14, 240
-- The groups three across; how many a card shows.
local COLS, MOST_CELLS = 3, 6
-- FOR ENDGAME's and WORTH MAKING's rows: the least a row is, and the most of each a card shows.
local ROW_H, PLAN_ROWS, WORTH_ROWS = 28, 3, 4
-- Where long names take the page past its foot, fewer of those rows, a step at a time ({ FOR ENDGAME's, WORTH
-- MAKING's }); Show all and Crafting profit have the rest.
local FEWER = { { PLAN_ROWS, WORTH_ROWS }, { 2, WORTH_ROWS }, { 2, 3 }, { 1, 3 }, { 1, 2 } }
-- The side sheet's width, its rows' room above and under, and a group's heading.
local SHEET_W, SROW_PAD, SHEAD_H, SHEAD_AIR = 460, 7, 26, 14
-- A row's "+" (the Professions page's own, ns.ProfessionsPlus), and the room it takes at the row's right, the
-- words left of it 12 clear.
local PLUS = 18
local PLUS_ROOM = PLUS + SPARE
-- The RECIPES TO FIND sheet's search box: its height, as the shopping list's box.
local SEARCH_H = 26

local function Plain(words) return ((words or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- Words on a text `room` wide at most: one line where they fit, else as many as they take, each `lineH` tall,
-- never cut; the height said outright so what's under starts below the last line. The game's GetText() gives nil
-- for an empty text, so words may be nil. Returns the height and the width taken.
local function Wrap(text, words, room, lineH)
    words = words or ""
    text:SetWidth(0)
    text:SetHeight(0)
    text:SetWordWrap(false)
    text:SetText(words)
    local wide = Style.Wide(text, #Plain(words) * 7)
    if wide <= room then return lineH, wide end
    -- A quarter of a line more than their width, for where the breaks fall.
    local h = lineH * math.ceil((wide + room / 4) / room)
    text:SetWidth(room)
    text:SetWordWrap(true)
    text:SetHeight(h)
    return h, room
end

-- Words that do something, in gold, lighter under the pointer: "show on map", "Show all ›".
local function Link(parent, size, words)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, size, "gold", nil, size >= 13)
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

local function Rule(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(Style.Color("line"))
    return t
end

local function Card(page, width, heading)
    local card = CreateFrame("Frame", nil, page)
    card:SetWidth(width)
    card.width = width
    Style.Box(card, 6, "well", "cardLine")
    card.head = Style.Text(card, 11, "gold", nil, true)
    card.head:SetPoint("TOPLEFT", PAD, -PAD)
    card.head:SetWordWrap(false)
    card.head:SetText(heading)
    card.all = Link(card, 13, "Show all \226\128\186")
    card.all:SetPoint("TOPRIGHT", -PAD, -(PAD - 3))
    return card
end

-- A recipe's picture: what it makes, else its paper, else its spell's.
local function Icon(recipe)
    local patterns = ns.ProfessionData and ns.ProfessionData.patterns
    local paper = patterns and patterns[recipe.spell]
    return (recipe.item and Compat.ItemIcon(recipe.item)) or (paper and Compat.ItemIcon(paper)) or ns.Road.RecipeIcon(recipe)
end
-- What a recipe's tooltip shows: what it makes, else its paper, else its spell.
local function Tipped(frame, recipe)
    local patterns = ns.ProfessionData and ns.ProfessionData.patterns
    local paper = patterns and patterns[recipe.spell]
    frame.item = recipe.item or paper
    frame.spell = not frame.item and recipe.spell or nil
end

---------------------------------------------------------------------------
-- What a row's "+" puts on the shopping list: { tip, listed, go }, or nil for no "+".
---------------------------------------------------------------------------
-- The shopping list while it's on; nil while it's off.
local function List()
    local S = ns.Shopping
    return (S and S.running == true and S.AddCraft and S.AddItem) and S or nil
end

-- `count` of a craft at a click, listed once the list holds that many crafts of it (or `held`: raid night's own
-- stock on the list has the item).
local function CraftAdd(recipe, count, tip, held)
    local S = List()
    if not (S and recipe.spell and count > 0) then return nil end
    local listed = (S.Listed and S.Listed({ { recipe = recipe, crafts = count } })) or held == true
    return { tip = tip, listed = listed, go = function() S.AddCraft(recipe.spell, count) end }
end

-- A recipe's pattern as an item of its own, one a click, so the list says which vendor sells it; listed once the
-- list holds it. Only for one a vendor of your side sells for gold (`p`, AtCap.Place's) whose pattern is known.
local function PaperAdd(p, line)
    local S = List()
    if not (S and p and p.key == "vendor" and p.vendor and p.price) then return nil end
    local paper = ns.Professions.Paper and ns.Professions.Paper(p.recipe.spell)
    if not paper then return nil end
    return { tip = ("Add the %s to your shopping list"):format(ns.AtCap.Paper(line)), listed = (S.ItemListed(paper) or 0) > 0,
             go = function() S.AddItem(paper, 1) end }
end

-- A Gear plan line's: the craft once, where you know it; its pattern where a vendor sells it.
local function PlanAdd(e, line)
    if e.learn == "know" then return CraftAdd(e.recipe, 1, "Add one to your shopping list") end
    if e.learn == "find" then return PaperAdd(e.place, line) end
end

-- A raid-night line's: where you know it, the crafts for what raid night still wants of it (the Endgame page's own
-- count: what's short, over how many a craft makes); none once you hold enough. Its pattern where a vendor sells it.
local function NightAdd(e, line)
    if e.learn == "know" then
        local count = math.ceil((e.short or 0) / math.max(1, e.recipe.makes or 1))
        local S, RN = List(), ns.RaidNight
        local stock = S and RN and RN.STOCK and S.Stocked and S.Stocked(RN.STOCK)
        return CraftAdd(e.recipe, count, ("Add %d to your shopping list"):format(count), stock ~= nil and stock[e.item] ~= nil)
    end
    if e.learn == "find" then return PaperAdd(e.place, line) end
end

-- A craft worth making: one a click, five with Shift; a tick while the list holds any of it (how many is changed on
-- the list itself).
local function WorthAdd(recipe)
    local S = List()
    if not (S and recipe.spell) then return nil end
    local listed = S.Listed and S.Listed({ { recipe = recipe, crafts = 1 } }) or false
    return { tip = "Add one to your shopping list (Shift: five)", listed = listed == true,
             go = function() S.AddCraft(recipe.spell, IsShiftKeyDown and IsShiftKeyDown() and 5 or 1) end }
end

-- Sets a row's "+" from `add` (nil hides it) at its right, `y` down; returns the room it takes there.
local function SetAdd(b, add, y)
    b:SetShown(add ~= nil)
    if not add then return 0 end
    b.tip = add.tip
    b:SetListed(add.listed)
    b.go = nil
    if not add.listed then
        b.go = function()
            add.go()
            b:SetListed(true)
            b.go = nil
        end
    end
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", 0, -y)
    return PLUS_ROOM
end

local function StandingTone(n)
    if n <= 1 then return "red" end
    if n == 2 then return "amber" end
    if n == 3 then return "gold" end
    return "green"
end

-- What a vendor who doesn't take gold takes instead, in words ("30 Merchant's Favor"); nil where that isn't known.
local function Paid(p)
    local S = ns.RecipeSourceText
    return S and S.Price and p.vendor and S.Price(p.vendor) or nil
end

-- What a vendor asks of you, in a few words, and their colour: "no standing needed", "needs Honored with Timbermaw
-- Hold" (red while you're short, green once you hold it), what they take instead of gold where it's known ("30
-- Merchant's Favor"), else "not bought with gold".
local function Asks(p, short)
    local S = ns.RecipeSourceText
    if p.notGold then return Paid(p) or "not bought with gold", "muted" end
    if not p.asks then return "no standing needed", "muted" end
    local word = S.StandingWord(p.asks) or ""
    local name = p.faction and S.FactionName(p.faction) or nil
    local words = short and ("needs " .. word) or (name and ("needs %s with %s"):format(word, name) or ("needs " .. word))
    return words, p.held and "green" or "red"
end

-- Where an unknown recipe is had, as the card's line under it says: a trainer and their zone, a vendor with their
-- zone and what they ask, who drops it and where, the holiday, the quest. `short`: a vendor's standing without its
-- faction ("needs Revered"), for where the whole of it would take more than a line.
local function Where(p, trainer, line, short)
    if p.key == "trainer" then
        if trainer then
            local zone = ns.Trainers and ns.Trainers.Zone(trainer)
            return zone and (trainer.name .. ", " .. zone) or trainer.name
        end
        return ("any %s trainer"):format(ns.Professions.Name(line) or "")
    end
    if p.key == "vendor" and p.vendor then
        local S = ns.RecipeSourceText
        local zone = S.Area(p.vendor.area)
        local who = zone and (p.vendor.name .. ", " .. zone) or p.vendor.name
        local words, tone = Asks(p, short)
        return who .. " \194\183 " .. (tone == "muted" and words or ("|cff%s%s|r"):format(Style.hex[tone], words))
    end
    return p.where or ""
end

-- Words under a row's name, `s.where`, or its shorter `s.whereShort` where the whole would take more than a line;
-- wrapping onto as many lines as they take, never cut. Returns the height.
local function WrapWhere(text, s, room, lineH)
    local h = Wrap(text, s.where, room, lineH)
    if h > lineH and s.whereShort then h = Wrap(text, s.whereShort, room, lineH) end
    return h
end

-- For a FOR ENDGAME line whose recipe is still to find: where it's had, in the RECIPES TO FIND card's words (a
-- vendor and their zone with what they ask, who drops it and where, "from creatures anywhere", the holiday, the
-- quest), set on `s` as its where and whereShort. False where that isn't known.
local function Had(s, e, line, trainer)
    local p = e.place
    if e.learn ~= "find" or not p then return false end
    local where = Where(p, trainer, line)
    if where == "" then return false end
    s.where = where
    if p.asks then s.whereShort = Where(p, trainer, line, true) end
    return true
end

---------------------------------------------------------------------------
-- RECIPES TO FIND
---------------------------------------------------------------------------
local function BuildFind(page, width, onAll)
    local card = Card(page, width, "RECIPES TO FIND")
    card.all.go = onAll
    card.count = Style.Text(card, 17, "text")
    card.count:SetPoint("TOPLEFT", PAD, -COUNT_Y)
    card.count:SetWordWrap(false)
    card.message = Style.Text(card, 13, "muted")
    card.message:SetPoint("TOPLEFT", PAD, -(COUNT_Y + 2))
    card.track = card:CreateTexture(nil, "ARTWORK")
    card.track:SetColorTexture(Style.Color("line"))
    card.track:SetSize(BAR_W, 4)
    card.track:SetPoint("TOPRIGHT", -PAD, -(COUNT_Y + 10))
    card.fill = card:CreateTexture(nil, "OVERLAY")
    card.fill:SetColorTexture(Style.Color("gold"))
    card.fill:SetHeight(4)
    card.fill:SetPoint("TOPLEFT", card.track, "TOPLEFT")
    card.rule = Rule(card)
    card.rule:SetHeight(1)
    card.rule:SetPoint("TOPLEFT", PAD, -GROUPS_RULE)
    card.rule:SetPoint("TOPRIGHT", -PAD, -GROUPS_RULE)
    -- Three across: a column's pitch, and the room inside it (12 either side of the line between columns).
    local inner = width - PAD * 2
    card.pitch = math.floor((inner + SPARE * 2) / COLS)
    card.room = card.pitch - SPARE * 2
    card.cells, card.dividers, card.between = {}, {}, {}
    for i = 1, MOST_CELLS do
        local c = CreateFrame("Frame", nil, card)
        c:SetWidth(card.room)
        c.title = Style.Text(c, 13, "text", nil, true)
        c.title:SetPoint("TOPLEFT", 0, 0)
        c.title:SetWordWrap(false)
        c.count = Style.Text(c, 13, "muted")
        c.count:SetPoint("LEFT", c.title, "RIGHT", 0, 0)
        c.count:SetWordWrap(false)
        c.note = Style.Text(c, 12, "muted")
        c.note:SetPoint("TOPRIGHT", 0, -1)
        c.note:SetJustifyH("RIGHT")
        c.note:SetWordWrap(false)
        -- The first recipe: its picture and name, with the game's tooltip for it.
        c.hit = CreateFrame("Frame", nil, c)
        c.hit:SetPoint("TOPLEFT", 0, -(LINE13 + 6))
        c.hit:SetWidth(card.room)
        c.icon = c.hit:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(ICON, ICON)
        c.icon:SetPoint("TOPLEFT", 0, 0)
        c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        c.name = Style.Text(c.hit, 13, "text")
        c.name:SetPoint("TOPLEFT", TEXT_X, -1)
        c.note:SetText(ns.AtCap.RAIDS_WORDS)
        Style.ItemTip(c.hit, nil, nil, 4, true)
        c.where = Style.Text(c, 12, "muted")
        -- The "+" sits over the cell's top right, beside the recipe's tooltip frame: that frame stops short of it
        -- (PaintCell) and the "+" is a level above, so a click on it is its own.
        c.add = ns.ProfessionsPlus(c, PLUS)
        c.add:SetFrameLevel(c.hit:GetFrameLevel() + 2)
        card.cells[i] = c
    end
    for i = 1, COLS - 1 do
        local d = card:CreateTexture(nil, "ARTWORK")
        d:SetColorTexture(Style.Color("line"))
        d:SetWidth(1)
        card.dividers[i] = d
    end
    card.between[1] = Rule(card)
    card.between[1]:SetHeight(1)
    -- Under the cells, the groups past six.
    card.more = Style.Text(card, 12, "muted")
    return card
end

-- A cell: its group's name and count, its first recipe and where. Returns its height.
local function PaintCell(c, g, ctx, open)
    local room = c:GetWidth()
    c.title:SetText(g.title)
    c.count:SetText(" \194\183 " .. #g.list)
    local shut = g.key == "raid" and not open
    c.title:SetTextColor(Style.Color(shut and "muted" or "text"))
    local p = g.list[1]
    c.icon:SetTexture(Icon(p.recipe))
    c.icon:SetDesaturated(shut)
    c.icon:SetAlpha(shut and 0.5 or 1)
    Tipped(c.hit, p.recipe)
    c.name:SetTextColor(Style.Color(shut and "muted" or "text"))
    local plusW = SetAdd(c.add, g.key == "vendor" and PaperAdd(p, ctx.line) or nil, LINE13 + 5)
    local nameRoom = room - TEXT_X - SPARE - plusW
    local nameH = Wrap(c.name, ns.Road.RecipeName(p.recipe), nameRoom, LINE13)
    c.hit:SetHeight(nameH)
    c.hit:SetWidth(room - plusW)
    c.where:ClearAllPoints()
    c.where:SetPoint("TOPLEFT", TEXT_X, -(LINE13 + 6 + nameH + 1))
    local where = Where(p, ctx.trainer, ctx.line)
    -- Measured on one line: the last paint may have left it wrapped to its room.
    c.where:SetWidth(0)
    c.where:SetHeight(0)
    c.where:SetWordWrap(false)
    c.where:SetText(where)
    if p.asks and Style.Wide(c.where, #Plain(where) * 6) > nameRoom then where = Where(p, ctx.trainer, ctx.line, true) end
    local whereH = Wrap(c.where, where, nameRoom, LINE12)
    -- A raid's note, until raids open, where it keeps 12 clear of the group's name.
    c.note:SetText(ns.AtCap.RAIDS_WORDS)
    local titleW = Style.Wide(c.title, #g.title * 7) + Style.Wide(c.count, 30)
    c.note:SetShown(shut and titleW + SPARE + Style.Wide(c.note, #ns.AtCap.RAIDS_WORDS * 6) <= room)
    local h = LINE13 + 6 + nameH + 1 + whereH
    c:SetHeight(h)
    return h
end

-- Paints the card for `ctx` ({ line, name, known, trainer }); returns its height.
local function PaintFind(card, ctx)
    local known = ctx.known
    for _, c in ipairs(card.cells) do c:Hide() end
    for _, d in ipairs(card.dividers) do d:Hide() end
    for _, r in ipairs(card.between) do r:Hide() end
    card.more:Hide()
    if not known then
        card.count:Hide()
        card.track:Hide()
        card.fill:Hide()
        card.rule:Hide()
        card.all:Hide()
        card.message:Show()
        local h = Wrap(card.message, ("Open your %s window once, and this counts the recipes you know and lists the rest."):format(ctx.name),
            card.width - PAD * 2, LINE13)
        card.found = nil
        card:SetHeight(COUNT_Y + 2 + h + PAD)
        return card:GetHeight()
    end
    card.message:Hide()
    local f = ns.AtCap.Find(ctx.line, known)
    card.found = f
    card.count:Show()
    card.count:SetText(("You know %d of %d \194\183 |cff%s%d to find|r"):format(f.have, f.total, Style.hex.gold, f.find))
    card.all:SetShown(f.find > 0)
    card.all:Say(("Show all %d \226\128\186"):format(f.find))
    -- The bar, at the count's right, kept 12 clear of it.
    local countW = Style.Wide(card.count, #Plain(card.count:GetText()) * 9)
    local barW = math.min(BAR_W, card.width - PAD * 2 - countW - SPARE)
    card.track:SetShown(barW > 40)
    card.fill:SetShown(barW > 40 and f.have > 0)
    card.track:SetWidth(math.max(1, barW))
    card.fill:SetWidth(math.max(1, barW * f.have / math.max(1, f.total)))
    if #f.groups == 0 then
        card.rule:Hide()
        card:SetHeight(COUNT_Y + COUNT_H + PAD)
        return card:GetHeight()
    end
    card.rule:Show()
    -- The first six groups in the cells; the rest (a quest's, where isn't known) a line under them.
    local shown, more = {}, {}
    for i, g in ipairs(f.groups) do
        if i <= MOST_CELLS then shown[#shown + 1] = g else more[#more + 1] = g end
    end
    local open = ns.AtCap.RaidsOpen()
    local count = #shown
    local y = GROUPS_RULE + ROW_AIR
    local rows = math.ceil(count / COLS)
    for row = 1, rows do
        local tallest = 0
        for col = 1, COLS do
            local i = (row - 1) * COLS + col
            local c = card.cells[i]
            if i <= count then
                local h = PaintCell(c, shown[i], ctx, open)
                tallest = math.max(tallest, h)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", PAD + (col - 1) * card.pitch, -y)
                c:Show()
            end
        end
        -- The lines between columns, as tall as the row.
        for col = 2, COLS do
            if (row - 1) * COLS + col <= count then
                local k = (row - 1) * (COLS - 1) + col - 1
                local d = card.dividers[k]
                if not d then
                    d = card:CreateTexture(nil, "ARTWORK")
                    d:SetColorTexture(Style.Color("line"))
                    d:SetWidth(1)
                    card.dividers[k] = d
                end
                d:ClearAllPoints()
                d:SetPoint("TOPLEFT", PAD + (col - 1) * card.pitch - SPARE, -(y - 2))
                d:SetHeight(tallest + 4)
                d:Show()
            end
        end
        y = y + tallest
        if row < rows then
            local r = card.between[row] or Rule(card)
            card.between[row] = r
            r:SetHeight(1)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD, -(y + ROW_AIR - 4))
            r:SetPoint("TOPRIGHT", -PAD, -(y + ROW_AIR - 4))
            r:Show()
            y = y + ROW_AIR * 2 - 4
        end
    end
    card.more:SetShown(#more > 0)
    if #more > 0 then
        local n, parts = 0, {}
        for _, g in ipairs(more) do
            n = n + #g.list
            parts[#parts + 1] = ("%s %d"):format(g.title:lower(), #g.list)
        end
        card.more:ClearAllPoints()
        card.more:SetPoint("TOPLEFT", PAD, -(y + ROW_AIR - 2))
        local words = ("And %d more: %s, all in Show all"):format(n, table.concat(parts, ", "))
        y = y + ROW_AIR - 2 + Wrap(card.more, words, card.width - PAD * 2 - SPARE, LINE12) - 4
    end
    card:SetHeight(y + PAD)
    return card:GetHeight()
end

---------------------------------------------------------------------------
-- FOR ENDGAME
---------------------------------------------------------------------------
-- A row: its picture, its name (wrapping), and at its right a muted word and a tag, or a coloured status.
local function MakeRow(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetWidth(width)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("TOPLEFT", 0, -5)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Style.Text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", TEXT_X, -6)
    r.where = Style.Text(r, 12, "muted")
    r.side = Style.Text(r, 12, "muted")
    r.side:SetJustifyH("RIGHT")
    r.side:SetWordWrap(false)
    r.tag = Style.Tag(r, "", nil, true)
    r.add = ns.ProfessionsPlus(r, PLUS)
    r.rule = Rule(r)
    r.rule:SetHeight(1)
    r.rule:SetPoint("BOTTOMLEFT")
    r.rule:SetPoint("BOTTOMRIGHT")
    Style.ItemTip(r, nil, nil, 4, true)
    return r
end

-- Lays a row out: `s` { recipe, side (muted words), sideTone, tag, tagTone, where (under the name), whereShort, add
-- (its "+") }. Returns its height.
local function LayRow(r, s, last)
    local width = r:GetWidth()
    r.icon:SetTexture(Icon(s.recipe))
    Tipped(r, s.recipe)
    local right = SetAdd(r.add, s.add, 5)
    local plusW = right
    r.tag:SetShown(s.tag ~= nil)
    if s.tag then
        r.tag:Say(s.tag)
        r.tag:Tone(s.tagTone)
        r.tag:ClearAllPoints()
        r.tag:SetPoint("TOPRIGHT", -right, -6)
        right = right + r.tag.wide + 6
    end
    r.side:SetShown(s.side ~= nil)
    if s.side then
        r.side:SetText(s.side)
        r.side:SetTextColor(Style.Color(s.sideTone or "muted"))
        r.side:ClearAllPoints()
        r.side:SetPoint("TOPRIGHT", -right, -8)
        right = right + Style.Wide(r.side, #s.side * 6)
    end
    local h = Wrap(r.name, ns.Road.RecipeName(s.recipe), width - TEXT_X - right - SPARE, LINE13)
    r.where:SetShown(s.where ~= nil)
    if s.where then
        r.where:ClearAllPoints()
        r.where:SetPoint("TOPLEFT", TEXT_X, -(6 + h + 1))
        h = h + 1 + WrapWhere(r.where, s, width - TEXT_X - plusW - SPARE, LINE12)
    end
    local rowH = math.max(ROW_H, h + 11)
    r:SetHeight(rowH)
    r.rule:SetShown(not last)
    return rowH
end

-- What a Gear plan line's tag says: "you know it", "at a trainer"; one still to find says where it's had under its
-- name ("formula to find" where that isn't known).
local function PlanSpec(e, line, trainer)
    local s = { recipe = e.recipe, side = e.slot, add = PlanAdd(e, line) }
    if not e.learn then
        return s
    elseif e.learn == "know" then
        s.tag, s.tagTone = "you know it", "green"
    elseif e.learn == "trainer" then
        s.tag, s.tagTone = "at a trainer", "plain"
    elseif not Had(s, e, line, trainer) then
        s.tag, s.tagTone = ns.AtCap.Paper(line) .. " to find", "gold"
    end
    return s
end

-- What a raid-night line says at its right: "you know it, mats for 4", "at a trainer"; one still to find says where
-- it's had under its name ("recipe to find" where that isn't known).
local function NightSpec(e, line, trainer)
    local s = { recipe = e.recipe, add = NightAdd(e, line) }
    if not e.learn then
        return s
    elseif e.learn == "know" then
        local n = ns.AtCap.MatsFor(e.recipe)
        s.side, s.sideTone = ("you know it, mats for %d"):format(n), n > 0 and "green" or "secondary"
    elseif e.learn == "trainer" then
        s.side, s.sideTone = "at a trainer", "secondary"
    elseif not Had(s, e, line, trainer) then
        s.side, s.sideTone = ns.AtCap.Paper(line) .. " to find", "gold"
    end
    return s
end

local function BuildEndgame(page, width, onAll)
    local card = Card(page, width, "FOR ENDGAME")
    card.all.go = onAll
    local inner = width - PAD * 2
    card.half = math.floor((inner - PAD * 2) / 2)
    card.rightX = PAD + card.half + PAD * 2
    card.divider = card:CreateTexture(nil, "ARTWORK")
    card.divider:SetColorTexture(Style.Color("line"))
    card.divider:SetWidth(1)
    card.titles, card.empties, card.rows = {}, {}, { {}, {} }
    for i, words in ipairs({ "On your Gear plan", "Raid night" }) do
        local t = Style.Text(card, 13, "text", nil, true)
        t:SetPoint("TOPLEFT", i == 1 and PAD or card.rightX, -HEAD_Y)
        t:SetText(words)
        card.titles[i] = t
        local e = Style.Text(card, 12, "muted")
        e:SetPoint("TOPLEFT", i == 1 and PAD or card.rightX, -(HEAD_Y + LINE13 + 8))
        card.empties[i] = e
        for k = 1, PLAN_ROWS do
            card.rows[i][k] = MakeRow(card, card.half)
        end
    end
    return card
end

local function PaintEndgame(card, ctx, plan, night, most)
    local lists = { plan or {}, night or {} }
    local empty = {
        plan and ("Nothing on your Gear plan is made with %s."):format(ctx.name) or "Your Gear plan has no enchants yet",
        ("Nothing on your raid-night list is made with %s."):format(ctx.name),
    }
    local hidden, deepest = false, HEAD_Y + LINE13
    for i = 1, 2 do
        local list, rows = lists[i], card.rows[i]
        local y = HEAD_Y + LINE13 + 4
        local shown = math.min(#list, most)
        if #list > most then hidden = true end
        for k, r in ipairs(rows) do
            if k <= shown then
                local s = i == 1 and PlanSpec(list[k], ctx.line, ctx.trainer) or NightSpec(list[k], ctx.line, ctx.trainer)
                local h = LayRow(r, s, k == shown)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", i == 1 and PAD or card.rightX, -y)
                r:Show()
                y = y + h
            else
                r:Hide()
            end
        end
        local e = card.empties[i]
        e:SetShown(shown == 0)
        if shown == 0 then
            y = HEAD_Y + LINE13 + 8 + Wrap(e, empty[i], card.half - SPARE, LINE12)
        end
        deepest = math.max(deepest, y)
    end
    card.all:SetShown(hidden)
    card.divider:ClearAllPoints()
    card.divider:SetPoint("TOPLEFT", PAD + card.half + PAD, -(HEAD_Y - 2))
    card.divider:SetHeight(deepest - HEAD_Y + 4)
    card:SetHeight(deepest + PAD - 4)
    return card:GetHeight()
end

---------------------------------------------------------------------------
-- WORTH MAKING
---------------------------------------------------------------------------
local function BuildWorth(page, width)
    local card = Card(page, width, "WORTH MAKING")
    card.all:Say("Open Crafting profit \226\128\186")
    card.all.go = function()
        if ns.Window and ns.Window.Open then ns.Window.Open("craftprofit") end
    end
    card.note = Style.Text(card, 12, "muted")
    card.note:SetWordWrap(false)
    card.empty = Style.Text(card, 12, "muted")
    card.empty:SetPoint("TOPLEFT", PAD, -BODY_TOP)
    local inner = width - PAD * 2
    -- The rows' columns: the name, what your bags hold for it from noteX, and the money at the right.
    card.noteX = math.floor(inner * 0.37)
    card.rows = {}
    for k = 1, WORTH_ROWS do
        local r = CreateFrame("Frame", nil, card)
        r:SetWidth(inner)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ICON, ICON)
        r.icon:SetPoint("TOPLEFT", 0, -5)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = Style.Text(r, 13, "text")
        r.name:SetPoint("TOPLEFT", TEXT_X, -6)
        r.mats = Style.Text(r, 12, "muted")
        r.mats:SetPoint("TOPLEFT", card.noteX, -7)
        r.money = Style.Text(r, 13, "green")
        r.money:SetJustifyH("RIGHT")
        r.money:SetWordWrap(false)
        r.add = ns.ProfessionsPlus(r, PLUS)
        r.rule = Rule(r)
        r.rule:SetHeight(1)
        r.rule:SetPoint("BOTTOMLEFT")
        r.rule:SetPoint("BOTTOMRIGHT")
        Style.ItemTip(r, nil, nil, 4, true)
        card.rows[k] = r
    end
    return card
end

-- Where the prices came from, in a few words.
local function From(rows)
    local auctionator, searched = false, false
    for _, w in ipairs(rows) do
        if w.from == "auctionator" then auctionator = true else searched = true end
    end
    if auctionator and searched then return "Auctionator and your own searches" end
    if auctionator then return "Auctionator" end
    return "your auction searches"
end

local function PaintWorth(card, ctx, most)
    local rows = ctx.known and ns.AtCap.Worth(ctx.line, ctx.known) or nil
    for _, r in ipairs(card.rows) do r:Hide() end
    card.note:Hide()
    local words
    if not ctx.known then
        words = ("Open your %s window once, and the crafts you know that sell best show here."):format(ctx.name)
    elseif rows == nil then
        words = "Crafting profit is off. Turn it on in Settings, under Professions, to see what's worth making."
    elseif #rows == 0 then
        words = "Nothing you make sells for more than it costs yet. Search the auction house, and the best show here."
    end
    card.all:SetShown(rows ~= nil and #rows > 0)
    card.empty:SetShown(words ~= nil)
    if words then
        local h = Wrap(card.empty, words, card.width - PAD * 2 - SPARE, LINE12)
        card:SetHeight(BODY_TOP + h + PAD)
        return card:GetHeight()
    end
    -- The note says once what the number is, and as old as its oldest price.
    local shown = math.min(#rows, most)
    local oldest = 0
    local first = {}
    for k = 1, shown do
        oldest = math.max(oldest, rows[k].age or 0)
        first[k] = rows[k]
    end
    local headW = Style.Wide(card.head, 90)
    local note = ("what one craft earns, from %s, %s"):format(From(first), Compat.DaysAgo(math.floor(oldest / 86400)))
    card.note:SetText(note)
    card.note:ClearAllPoints()
    card.note:SetPoint("TOPLEFT", PAD + headW + 16, -(PAD - 0))
    local noteRoom = card.width - PAD * 2 - headW - 16 - card.all.wide - SPARE
    card.note:SetShown(Style.Wide(card.note, #note * 6) <= noteRoom)
    local y = BODY_TOP - 6
    local inner = card.width - PAD * 2
    for k = 1, shown do
        local w, r = rows[k], card.rows[k]
        local recipe = w.recipe
        r.icon:SetTexture(Icon(recipe))
        Tipped(r, recipe)
        local quality = recipe.item and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(recipe.item)
        local name = ns.Road.RecipeName(recipe)
        r.money:SetText("~ +" .. Compat.Money(w.profit))
        local plusW = SetAdd(r.add, WorthAdd(recipe), 5)
        r.money:ClearAllPoints()
        r.money:SetPoint("TOPRIGHT", -plusW, -6)
        local moneyW = Style.Wide(r.money, 60) + plusW
        local n, short, missing = ns.AtCap.MatsFor(recipe)
        -- What's short, by its name; left out until the game has the name (the page is drawn again as it comes).
        local shortName = short and Compat.ItemName(short)
        local mats = n > 0 and ("mats for %d in your bags"):format(n)
            or (shortName and ("needs %d %s"):format(missing, shortName) or "")
        local nameH = Wrap(r.name, quality and ("|cff%s%s|r"):format(Style.Quality(quality), name) or name,
            card.noteX - TEXT_X - SPARE, LINE13)
        local matsH = Wrap(r.mats, mats, inner - moneyW - SPARE - card.noteX, LINE12)
        local h = math.max(ROW_H + 2, nameH + 13, matsH + 13)
        r:SetHeight(h)
        r.rule:SetShown(k < shown)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", PAD, -y)
        r:Show()
        y = y + h
    end
    card:SetHeight(y + PAD - 6)
    return card:GetHeight()
end

---------------------------------------------------------------------------
-- The side sheet: every recipe to find, or the whole of FOR ENDGAME. Its parts are made at its first opening and
-- reused, a key's own.
---------------------------------------------------------------------------
local function SheetParts(body)
    local parts = { body = body, heads = {}, rows = {}, boxes = {}, lines = {}, links = {} }
    function parts.Head(i)
        local h = parts.heads[i]
        if h then return h end
        h = CreateFrame("Frame", nil, body)
        h:SetHeight(SHEAD_H)
        h.title = Style.Text(h, 12, "gold", nil, true)
        h.title:SetPoint("LEFT", 0, 0)
        h.title:SetWordWrap(false)
        h.pill = Style.Tag(h, "", nil, true)
        h.note = Style.Text(h, 12, "muted")
        h.note:SetPoint("RIGHT", 0, 0)
        h.note:SetJustifyH("RIGHT")
        h.note:SetWordWrap(false)
        parts.heads[i] = h
        return h
    end
    function parts.Row(i)
        local r = parts.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, body)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("TOPLEFT", 0, -SROW_PAD)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = Style.Text(r, 13, "text")
        r.name:SetPoint("TOPLEFT", 30, -(SROW_PAD + 2))
        r.price = Style.Text(r, 13, "text")
        r.price:SetJustifyH("RIGHT")
        r.price:SetWordWrap(false)
        r.need = Style.Text(r, 12, "muted")
        r.need:SetJustifyH("RIGHT")
        r.need:SetWordWrap(false)
        r.tag = Style.Tag(r, "", nil, true)
        r.sub = Style.Text(r, 12, "muted")
        r.where = Style.Text(r, 12, "muted")
        r.add = ns.ProfessionsPlus(r, PLUS)
        Style.ItemTip(r, nil, nil, 0, true)
        parts.rows[i] = r
        return r
    end
    function parts.Box(i)
        local b = parts.boxes[i]
        if b then return b end
        b = CreateFrame("Frame", nil, body)
        Style.Box(b, 5, "titleBar", "line")
        b.name = Style.Text(b, 13, "text", nil, true)
        b.name:SetPoint("TOPLEFT", 10, -8)
        b.line = Style.Text(b, 12, "muted")
        b.pin = Link(b, 12, "show on map")
        parts.boxes[i] = b
        return b
    end
    function parts.Line(i)
        local t = parts.lines[i]
        if t then return t end
        t = Style.Text(body, 12, "muted")
        parts.lines[i] = t
        return t
    end
    function parts.Pin(i)
        local l = parts.links[i]
        if l then return l end
        l = Link(body, 12, "show on map")
        parts.links[i] = l
        return l
    end
    return parts
end

-- Lays the sheet out from the top down, a part at a time, hiding what's left over at the end.
local function Layout(parts, width)
    local lay = { y = 0, heads = 0, rows = 0, boxes = 0, lines = 0, links = 0 }
    function lay.Head(title, count, note)
        lay.heads = lay.heads + 1
        local h = parts.Head(lay.heads)
        h:SetWidth(width)
        h.title:SetText(title)
        h.pill:Say(tostring(count))
        h.pill:ClearAllPoints()
        h.pill:SetPoint("LEFT", h.title, "RIGHT", 8, 0)
        local used = Style.Wide(h.title, #title * 7) + 8 + h.pill.wide
        h.note:SetText(note or "")
        h.note:SetShown(note ~= nil and used + SPARE + Style.Wide(h.note, #(note or "") * 6) <= width)
        h:ClearAllPoints()
        if lay.y > 0 then lay.y = lay.y + SHEAD_AIR end
        h:SetPoint("TOPLEFT", 0, -lay.y)
        h:Show()
        lay.y = lay.y + SHEAD_H
    end
    -- A row: { recipe, name, dim, sub, where (under sub), whereShort, need, needTone, price, tag, tagTone, add (its
    -- "+") }.
    function lay.Row(s)
        lay.rows = lay.rows + 1
        local r = parts.Row(lay.rows)
        r:SetWidth(width)
        r.icon:SetTexture(Icon(s.recipe))
        r.icon:SetDesaturated(s.dim == true)
        r.icon:SetAlpha(s.dim and 0.5 or 1)
        Tipped(r, s.recipe)
        -- The "+" at the right takes its room and the 12 before it: what's left of it starts there.
        local plusW = SetAdd(r.add, s.add, SROW_PAD + 1)
        local right = 0
        r.price:SetText(s.price or "")
        r.price:SetShown(s.price ~= nil)
        r.price:ClearAllPoints()
        r.price:SetPoint("TOPRIGHT", -plusW, -(SROW_PAD + 2))
        if s.price then right = Style.Wide(r.price, #Plain(s.price) * 7) end
        r.tag:SetShown(s.tag ~= nil)
        if s.tag then
            r.tag:Say(s.tag)
            r.tag:Tone(s.tagTone)
            r.tag:ClearAllPoints()
            r.tag:SetPoint("TOPRIGHT", -(plusW + (right > 0 and right + 8 or 0)), -(SROW_PAD + 1))
            right = right + (right > 0 and 8 or 0) + r.tag.wide
        end
        r.need:SetShown(s.need ~= nil)
        local needH = 0
        if s.need then
            r.need:SetTextColor(Style.Color(s.needTone or "muted"))
            r.need:ClearAllPoints()
            r.need:SetPoint("TOPRIGHT", -(plusW + (right > 0 and right + 8 or 0)), -(SROW_PAD + 3))
            -- At most half the row: longer words (a vendor's long currency) wrap under it, never over the name.
            local most = math.max(60, math.floor((width - 30 - plusW) / 2) - right - (right > 0 and 8 or 0))
            local wide
            needH, wide = Wrap(r.need, s.need, most, LINE12 + 1)
            right = right + (right > 0 and 8 or 0) + wide
        end
        right = right + plusW
        r.name:SetTextColor(Style.Color(s.dim and "muted" or "text"))
        local nameH = Wrap(r.name, s.name or ns.Road.RecipeName(s.recipe), width - 30 - (right > 0 and (right + SPARE) or SPARE), LINE13 + 1)
        local h = SROW_PAD + 2 + nameH
        r.sub:SetShown(s.sub ~= nil)
        if s.sub then
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", 30, -(h + 1))
            h = h + 1 + Wrap(r.sub, s.sub, width - 30 - SPARE, LINE12 + 1)
        end
        r.where:SetShown(s.where ~= nil)
        if s.where then
            r.where:ClearAllPoints()
            r.where:SetPoint("TOPLEFT", 30, -(h + 1))
            h = h + 1 + WrapWhere(r.where, s, width - 30 - plusW - SPARE, LINE12 + 1)
        end
        h = math.max(h, SROW_PAD + 3 + needH) + SROW_PAD
        r:SetHeight(h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -lay.y)
        r:Show()
        lay.y = lay.y + h
    end
    -- A vendor's box: their name and zone, "show on map", and what they ask with your standing.
    function lay.Box(name, line, pin)
        lay.boxes = lay.boxes + 1
        local b = parts.Box(lay.boxes)
        b:SetWidth(width)
        b.pin:SetShown(pin ~= nil)
        b.pin.go = pin
        b.pin:ClearAllPoints()
        b.pin:SetPoint("TOPRIGHT", -10, -8)
        local pinW = pin and (b.pin.wide + SPARE) or 0
        local nameH = Wrap(b.name, name, width - 20 - pinW, LINE13 + 1)
        b.line:ClearAllPoints()
        b.line:SetPoint("TOPLEFT", 10, -(8 + nameH))
        local lineH = Wrap(b.line, line, width - 20 - SPARE, LINE12 + 1)
        local h = 8 + nameH + lineH + 8
        b:SetHeight(h)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -(lay.y + 6))
        b:Show()
        lay.y = lay.y + 6 + h + 2
    end
    -- A muted line, with "show on map" after it where `pin` is given.
    function lay.Line(words, pin)
        lay.lines = lay.lines + 1
        local t = parts.Line(lay.lines)
        local pinW = 0
        local l
        if pin then
            lay.links = lay.links + 1
            l = parts.Pin(lay.links)
            l.go = pin
            pinW = l.wide + 4
        end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", 0, -(lay.y + 4))
        local h, w = Wrap(t, words, width - pinW - SPARE, LINE12 + 1)
        t:Show()
        if l then
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", w + 4, -(lay.y + 4 + h - LINE12 - 2))
            l:Show()
        end
        lay.y = lay.y + 4 + h + 2
    end
    function lay.Done()
        for i = lay.heads + 1, #parts.heads do parts.heads[i]:Hide() end
        for i = lay.rows + 1, #parts.rows do parts.rows[i]:Hide() end
        for i = lay.boxes + 1, #parts.boxes do parts.boxes[i]:Hide() end
        for i = lay.lines + 1, #parts.lines do parts.lines[i]:Hide() end
        for i = lay.links + 1, #parts.links do parts.links[i]:Hide() end
        return lay.y + 8
    end
    return lay
end

-- Your standing with a faction in words with its colour: "Timbermaw Hold: you're |cff..Friendly|r".
local function YourStanding(faction)
    local S = ns.RecipeSourceText
    local name = S.FactionName(faction) or "this faction"
    local yours = S.YourStanding(faction)
    if not yours then return name .. ": your standing isn't known yet" end
    local word = S.StandingName(yours) or "?"
    return ("%s: you're |cff%s%s|r"):format(name, Style.hex[StandingTone(yours)], word)
end

-- The pin on a vendor, where their spot is known.
local function VendorPin(v)
    if not (v and v.map and v.map > 0 and v.x) then return nil end
    local S = ns.RecipeSourceText
    return function() if S.PinVendor then S.PinVendor(v) end end
end

-- The words typed in the search, in lower case, split at spaces; nil for none.
local function Words(typed)
    local words = {}
    for w in typed:lower():gmatch("%S+") do words[#words + 1] = w end
    return words[1] and words or nil
end

-- What a recipe to find is searched by, in lower case: its name, its vendor's name and zone, and where it's had (who
-- drops it and where, the holiday, the quest). Kept for each place while its name stays the same, so a key press
-- only reads it.
local hays = setmetatable({}, { __mode = "k" })
local function Hay(p)
    local name = Plain(ns.Road.RecipeName(p.recipe))
    local kept = hays[p]
    if kept and kept.name == name then return kept.hay end
    local bits = { name }
    if p.vendor then
        local S = ns.RecipeSourceText
        bits[#bits + 1] = p.vendor.name or ""
        bits[#bits + 1] = S and S.Area and S.Area(p.vendor.area) or ""
    end
    bits[#bits + 1] = p.where or ""
    local hay = table.concat(bits, "\n"):lower()
    hays[p] = { name = name, hay = hay }
    return hay
end

-- Whether a place has every one of the words somewhere.
local function Matches(p, words)
    local hay = Hay(p)
    for _, w in ipairs(words) do
        if not hay:find(w, 1, true) then return false end
    end
    return true
end

-- The search box at the top of the RECIPES TO FIND sheet's body, in the shopping list's box's look ("Search
-- recipes" while it's empty). Each change draws the sheet again from the lists already made, scrolled to its top.
-- It takes the keyboard only while it has focus: a click anywhere else, Enter or Escape lets go. Escape with words
-- in it empties it; with none, it closes the sheet. Opening the sheet starts it empty, and the sheet's closing
-- empties it.
local function SearchBox(parts)
    local box = Style.Field(parts.body, 200)
    box.well:SetPoint("TOPLEFT", 0, 0)
    box:SetMaxLetters(40)
    box.hint = Style.Text(box.well, 12, "muted")
    box.hint:SetPoint("LEFT", 8, 0)
    box.hint:SetText("Search recipes")
    -- The game's GetText() can give nil for an empty box.
    local function Typed() return box:GetText() or "" end
    -- Draws the sheet again when the words differ from what it shows.
    function parts.Apply()
        if Typed() == (parts.applied or "") then return end
        if not Style.Sheet.IsOpen(View.FIND_KEY) then return end
        Style.Sheet.Refresh()
        local scroll = parts.sheet and parts.sheet.scroll
        if scroll then
            scroll:SetVerticalScroll(0)
            if scroll.Place then
                scroll:Place()
                -- How far a list just made shorter scrolls is settled by the next frame: its bar is placed again
                -- then, so a short list shows none.
                Compat.After(0, function() if scroll:IsVisible() then scroll:Place() end end)
            end
        end
    end
    function parts.Empty()
        box:ClearFocus()
        box:SetText("")
        box.hint:Show()
        parts.applied = ""
    end
    -- While it has focus, a click anywhere but on the box lets go of the keyboard.
    local watch = CreateFrame("Frame", nil, box.well)
    watch:SetScript("OnEvent", Guard(function() if not box.well:IsMouseOver() then box:ClearFocus() end end))
    box:SetScript("OnTextChanged", Guard(function(self)
        self.hint:SetShown(Typed() == "" and not self:HasFocus())
        parts.Apply()
    end))
    box:SetScript("OnEditFocusGained", Guard(function(self)
        self.hint:Hide()
        watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end))
    box:SetScript("OnEditFocusLost", Guard(function(self)
        self.hint:SetShown(Typed() == "")
        watch:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end))
    box:SetScript("OnEnterPressed", Guard(function(self) self:ClearFocus() end))
    box:SetScript("OnEscapePressed", Guard(function(self)
        if Typed() == "" then
            self:ClearFocus()
            Style.Sheet.Close()
            return
        end
        self:ClearFocus()
        self:SetText("")
        self.hint:Show()
        parts.Apply()
    end))
    box:SetScript("OnHide", Guard(function() parts.Empty() end))
    parts.search = box
    return box
end

-- Every recipe to find, by group: a trainer's group under the nearest trainer's line; a vendor's in a box a vendor;
-- the rest a row each with where it's had under its name. Under the search box, only what has every word typed: a
-- group with none hides, its count and the sheet's are what match, and a vendor's box shows only over a match.
local function FillFind(sheet, state)
    local f = state and state.found
    if not f or f.find == 0 then return nil end
    state.findParts = state.findParts or SheetParts(sheet.body)
    local parts = state.findParts
    parts.sheet = sheet
    local box = parts.search or SearchBox(parts)
    box.well:SetWidth(sheet.bodyWidth)
    local typed = box:GetText() or ""
    parts.applied = typed
    local words = Words(typed)
    local lay = Layout(parts, sheet.bodyWidth)
    lay.y = SEARCH_H
    sheet:Note(("You know %d of %d %s recipes"):format(f.have, f.total, state.name))
    local open = ns.AtCap.RaidsOpen()
    local matched = 0
    for _, group in ipairs(f.groups) do
        local g = group
        if words then
            local list = {}
            for _, p in ipairs(group.list) do
                if Matches(p, words) then list[#list + 1] = p end
            end
            g = { key = group.key, title = group.title, note = group.note, list = list }
        end
        matched = matched + #g.list
        if g.list[1] then
            local raidShut = g.key == "raid" and not open
            lay.Head(g.title:upper(), #g.list, raidShut and ns.AtCap.RAIDS_WORDS or g.note)
            if g.key == "trainer" then
                local t = state.trainer
                local zone = t and ns.Trainers and ns.Trainers.Zone(t)
                lay.Line(t and (zone and (t.name .. ", " .. zone) or t.name) or ("Any %s trainer"):format(state.name),
                    t and function() ns.Trainers.Pin(t) end or nil)
                for _, p in ipairs(g.list) do lay.Row({ recipe = p.recipe }) end
            elseif g.key == "vendor" then
                -- A box a vendor, the vendors in the order their best recipe comes.
                local order, by = {}, {}
                for _, p in ipairs(g.list) do
                    local id = p.vendor.id
                    if not by[id] then
                        by[id] = {}
                        order[#order + 1] = id
                    end
                    local list = by[id]
                    list[#list + 1] = p
                end
                for _, id in ipairs(order) do
                    local list = by[id]
                    local v = list[1].vendor
                    local zone = ns.RecipeSourceText.Area(v.area)
                    -- What they ask, the first standing any of their recipes needs, with yours.
                    local standing, notGold
                    for _, p in ipairs(list) do
                        if p.asks and p.faction and not standing then standing = p.faction end
                        if p.notGold then notGold = true end
                    end
                    local line = (standing and YourStanding(standing)) or (notGold and "Not bought with gold") or "No standing needed"
                    lay.Box(zone and (v.name .. ", " .. zone) or v.name, line, VendorPin(v))
                    for _, p in ipairs(list) do
                        local need, tone
                        if p.asks then need, tone = Asks(p, true) end
                        if p.notGold then need, tone = Paid(p) or "not for gold", "muted" end
                        lay.Row({ recipe = p.recipe, need = need, needTone = tone, price = p.price and Compat.Money(p.price) or nil,
                                  add = PaperAdd(p, state.line) })
                    end
                end
            else
                for _, p in ipairs(g.list) do
                    lay.Row({ recipe = p.recipe, sub = p.where, dim = raidShut })
                end
            end
        end
    end
    sheet:Title("Recipes to find", matched)
    if matched == 0 then
        -- The words as typed, a bar doubled so the game shows it as typed.
        local said = (typed:gsub("^%s+", ""):gsub("%s+$", ""):gsub("|", "||"))
        lay.y = lay.y + 8
        lay.Line(('No recipe matches "%s"'):format(said))
    end
    return lay.Done()
end

local function FillEndgame(sheet, state)
    if not (state and state.endgame) then return nil end
    state.endParts = state.endParts or SheetParts(sheet.body)
    local lay = Layout(state.endParts, sheet.bodyWidth)
    local plan, night = state.endgame.plan, state.endgame.night
    sheet:Title("For endgame", nil)
    sheet:Note(("Your %s crafts on your Gear plan and your raid-night list"):format(state.name))
    lay.Head("ON YOUR GEAR PLAN", plan and #plan or 0, nil)
    if not plan then
        lay.Line("Your Gear plan has no enchants yet")
    elseif #plan == 0 then
        lay.Line(("Nothing on your Gear plan is made with %s."):format(state.name))
    end
    for _, e in ipairs(plan or {}) do
        local s = PlanSpec(e, state.line, state.trainer)
        lay.Row({ recipe = e.recipe, sub = e.slot, tag = s.tag, tagTone = s.tagTone, where = s.where, whereShort = s.whereShort,
                  add = s.add })
    end
    lay.Head("RAID NIGHT", #night, nil)
    if #night == 0 then lay.Line(("Nothing on your raid-night list is made with %s."):format(state.name)) end
    for _, e in ipairs(night) do
        local s = NightSpec(e, state.line, state.trainer)
        lay.Row({ recipe = e.recipe, need = s.side, needTone = s.sideTone, where = s.where, whereShort = s.whereShort,
                  add = s.add })
    end
    return lay.Done()
end

---------------------------------------------------------------------------
-- The three cards on the page.
---------------------------------------------------------------------------
-- Builds the cards on `page`, `width` wide; returns the view: Paint(ctx) lays them out from ctx.y down and gives
-- where the last ends; Hide() puts them away.
function View.Build(page, width)
    local v = {}
    -- What the sheets show, set with each drawing; nil while the page shows no profession at its cap.
    local state
    v.state = function() return state end
    local function Toggle(key, fill)
        if Style.Sheet.IsOpen(key) then
            Style.Sheet.Close()
        else
            -- The search starts empty at each opening.
            local parts = key == View.FIND_KEY and state and state.findParts
            if parts and parts.Empty then parts.Empty() end
            Style.Sheet.Open(page, SHEET_W, function(sheet) return fill(sheet, state) end, key)
        end
    end
    local find = BuildFind(page, width, function() Toggle(View.FIND_KEY, FillFind) end)
    local endgame = BuildEndgame(page, width, function() Toggle(View.ENDGAME_KEY, FillEndgame) end)
    local worth = BuildWorth(page, width)
    v.find, v.endgame, v.worth = find, endgame, worth

    -- ctx: { line, name, known (spell -> true, nil before the window's been seen), trainer, y (where the first card
    -- starts), bottom (the furthest down the last may end) }.
    function v.Paint(ctx)
        local plan, night = ns.AtCap.Endgame(ctx.line, ctx.known)
        state = { line = ctx.line, name = ctx.name, trainer = ctx.trainer, endgame = { plan = plan, night = night },
                  findParts = state and state.findParts, endParts = state and state.endParts }
        local y = ctx.y
        local h = PaintFind(find, ctx)
        state.found = find.found
        find:ClearAllPoints()
        find:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
        find:Show()
        y = y + h + GAP
        local below
        for _, most in ipairs(FEWER) do
            local endH = PaintEndgame(endgame, ctx, plan, night, most[1])
            below = endH + GAP + PaintWorth(worth, ctx, most[2])
            if not ctx.bottom or y + below <= ctx.bottom then break end
        end
        endgame:ClearAllPoints()
        endgame:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
        endgame:Show()
        worth:ClearAllPoints()
        worth:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(y + endgame:GetHeight() + GAP))
        worth:Show()
        return y + below
    end
    function v.Hide()
        find:Hide()
        endgame:Hide()
        worth:Hide()
        if state then state.found, state.endgame = nil, nil end
    end
    -- Whether one of its sheets is open.
    function v.SheetOpen() return Style.Sheet.IsOpen(View.FIND_KEY) or Style.Sheet.IsOpen(View.ENDGAME_KEY) end
    return v
end
