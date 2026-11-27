-- The Professions page: where you stand in the chosen profession on one
-- bar, your professions in a row under it, then two cards side by side: the
-- step to do now with what it takes, and everything the road needs with the
-- way to put it on the shopping list. Across the bottom, the road to the
-- rank's cap, drawn as a road: you at its start, a stop for each step after
-- the one in hand with a round sign at the skill it reaches, a gold stop
-- where the next rank is learned, and the cap at its end. Six stops show at
-- a time; the mouse wheel moves along the rest. The road is the one road (Professions.OneRoad): the cheapest
-- way, the same as Crafting profit's. Where it forks (Professions.Fork: a pattern from the auction house or for a
-- standing), each way is a segment of one small pill over the road, after the label "Choose your way:" (the pill
-- the Dungeons page's tabs are), saying the standing it asks; until you pick one the road stops
-- at the fork. The way taken is the raised one, its words gold, and a click on another takes it instead (kept per
-- character and profession up to the cap). The road itself is one road, through the way taken. At the right end of
-- the road's heading a switch, "Cheapest | Most profit", shows the cheapest road or the one counting what its crafts
-- sell for (kept per character and profession, Cheapest to start), and the heading says which ("YOUR CHEAPEST ROAD
-- TO 75"). At the road's foot a receipt, one line, says what it comes to, to the cap or to the fork it waits at: the
-- gold still to spend on its materials and patterns (what you already hold isn't counted), what its crafts return
-- sold, and the profit or the loss, then "Breakdown ›": a click anywhere on the line opens its breakdown in the side
-- sheet, with how many of each craft sell at auction and where the prices came from. A flip of the switch, a way
-- picked and that number are one message (Professions.RoadChanged) the profession panel hears too. The recipes you know are the
-- ones seen the last time its profession window was open. Fishing, which has
-- no crafts, has a tile in the row too, and its own cards and road
-- (FishingPage.lua).
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window, Professions, Road = ns.Style, ns.Compat, ns.Window, ns.Professions, ns.Road

local GAP, TILE_H, NEED_H, RANK_H = 24, 48, 26, Road.RANK_H
local CARD_W = 496                  -- each of the two cards
local TILE_W, TILE_GAP = 242, 16    -- a profession's tile, at its widest
-- Materials listed in the card, two across: room for all of a rank's, so none of a long road's
-- last few is left "not listed".
local MAX_NEEDS = 16
local MIN_NEED_ROWS = 3             -- rows of materials a fork's box always keeps
-- The road: a stop every PITCH, the first FIRST_X along, each STOP_W wide
-- for what's under its sign; the band is the road itself, and you stand
-- YOU_X along it.
local PITCH, STOP_W, FIRST_X, YOU_X, BAND_H = 160, 152, 56, 30, 26
local ACROSS = 6                    -- stops that fit across the page at that pitch
local SIGN, ROAD_H = Road.SIGN, Road.ACROSS_H + 4
-- A fork's ways: the segments of one pill (Style.Tabs, as the Dungeons page's tabs), the first the label "Choose
-- your way", not clickable, then a segment each way. The pill stands FORK_AIR over the road and under the
-- road's heading rule, the 16 the profession tiles are apart; PILL_H is its height: Style.Tabs' 3 each side of
-- segments two lines high (a way's name and about what it costs, and under them the standing it asks). That puts
-- the road FORK_ROW lower than its usual 10 px under the heading.
local FORK_AIR, PILL_H = 16, 46
local FORK_ROW = (FORK_AIR - 10) + PILL_H + FORK_AIR
-- The road's foot, RECEIPT_AIR under its stops: the receipt, one line LINE_H tall; FOOT_H in all, never more,
-- whatever is above it. The rest of what it says is in its breakdown (below). The legend's line at the page's foot
-- is LEGEND_H.
local LINE_H, RECEIPT_AIR, LEGEND_H = 26, 12, 22
local FOOT_H = 2 + LINE_H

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
    Style.ItemTip(r, nil, nil, 0)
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
        r.sub:SetText(s.sub)
        local subWide, tall = Style.Wide(r.sub, #s.sub * 6), r.sub:GetStringHeight()
        local subH = math.max(16, type(tall) == "number" and tall or 0)
        if subWide > subRoom then subH = math.max(subH, 16 * math.ceil((subWide + subRoom / 4) / subRoom)) end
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
    -- out with, typed here. It becomes the number if it's a whole one from 0 to Professions.MOST_COPIES; the road is
    -- worked out again from it on Enter or on leaving the box, not with each key. The sheet is laid out again as the
    -- page is (item names loading), and the box is never hidden for it, so a click into it keeps the cursor.
    local sell = CreateFrame("Frame", nil, body)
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
    bits.sell = sell
    bits.nothing = Style.Text(body, 12, "muted")
    bits.nothing:SetText("Nothing on this road sells.")
    -- The switch, first in the body: the page's own (under the sheet), the same one message.
    bits.switch = Style.Tabs(body, { { "cheapest", "Cheapest" }, { "profit", "Most profit" } }, function(key)
        if shown then Professions.SetWay(shown.line, key) end
    end, nil, true)
    bits.switch:SetPoint("TOPLEFT", 0, 0)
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

-- A material's line: "×374 · 60s", or "×374 · have 120" where you hold some of it, the sum for the rest at the
-- right; one you make says what from, and what of that you hold.
local function MatSpec(m)
    local s = { item = m.item, icon = Compat.ItemIcon(m.item), name = Compat.ItemName(m.item) or "...", tag = m.how == "craft" and "make" or m.how }
    local need = math.ceil(m.need - 1e-6)
    if m.have > 0 then
        s.detail = ("×%d · have %d"):format(need, m.have)
    elseif m.each then
        s.detail = ("×%d · %s"):format(need, Coins(m.each))
    else
        s.detail = ("×%d"):format(need)
    end
    if not m.each then
        s.tag, s.cost, s.costTone, s.sub = nil, "no price", "muted", "No price seen yet, so not counted"
    elseif m.have >= m.need then
        s.cost, s.costTone = "have them all", "muted"
    else
        s.cost = Coins(m.cost)
    end
    if m.made and #m.made > 0 then
        local from = {}
        for _, part in ipairs(m.made) do
            from[#from + 1] = ("%d %s at ~%s"):format(math.ceil(part.need - 1e-6), Compat.ItemName(part.item) or "...", Coins(part.each))
                .. (part.have > 0 and (", have %d"):format(part.have) or "")
        end
        s.sub = "You make them: " .. table.concat(from, "; ")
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
        local box = bits.sell.box
        if not box:HasFocus() then box:SetText(tostring(Professions.Copies())) end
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

Window.Page("professions", function(page)
    local width, height = Window.fullWidth, Window.contentHeight
    local selected
    -- Down the page: the row of professions, the two cards, the road. No bar from the rank's first
    -- point to its cap: the skill is at the top right, and the road's gold and its rank stop say
    -- the rest.
    local TILES_Y = 60
    local bodyY = TILES_Y + TILE_H + 20
    local rightX = width - CARD_W

    -- The top: the chosen profession, your skill in it, and its rank.
    local title = Style.Text(page, 23, "text", nil, true)
    title:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -8)
    local points = Style.Text(page, 23, "text", nil, true)
    points:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width, -8)
    points:SetJustifyH("RIGHT")
    local sub = Style.Text(page, 13, "muted")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(width - 80)
    sub:SetWordWrap(false)

    -- Your professions, in a row: a click chooses one.
    local cards = {}
    local function Card(i)
        if cards[i] then return cards[i] end
        local c = CreateFrame("Button", nil, page)
        c:SetHeight(TILE_H)
        c.edges = { Style.Box(c, 6, "well", "cardLine").line }
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(28, 28)
        c.icon:SetPoint("LEFT", 12, 0)
        c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        c.name = Style.Text(c, 12, "text", nil, true)
        c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 2)
        c.name:SetPoint("RIGHT", -6, 0)
        c.name:SetJustifyH("LEFT")
        c.name:SetWordWrap(false)
        c.sub = Style.Text(c, 11, "muted")
        c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
        cards[i] = c
        return c
    end
    local none = Style.Text(page, 13, "muted")
    none:SetPoint("TOPLEFT", 0, -TILES_Y)
    none:SetWidth(width)

    -- At the left: the step in hand, as a card: what to make, how many, and
    -- each thing it takes with what you have of it.
    local message = Style.Text(page, 13, "muted")
    message:SetWidth(CARD_W)
    message:SetJustifyH("LEFT")
    local nowHead = Style.Section(page, CARD_W)
    local card = Road.NowCard(page, CARD_W)
    -- The next rank, once you're at the skill for it, comes before the card.
    local rankNow = Road.RankRow(page, CARD_W, true)

    -- At the right: everything the road needs, two across in a card, and
    -- along its foot how much is still to get and the way to put the road
    -- on the shopping list. The nearest trainer is under it.
    local needHead = Style.Section(page, CARD_W)
    needHead.note:SetText("have / need")
    local needBox = CreateFrame("Frame", nil, page)
    needBox:SetWidth(CARD_W)
    Style.Box(needBox, 6, "well", "cardLine")
    local needs = {}
    local cellW = (CARD_W - 2) / 2
    local function Need(i)
        if needs[i] then return needs[i] end
        local r = CreateFrame("Frame", nil, needBox)
        r:SetSize(cellW, NEED_H)
        r:SetPoint("TOPLEFT", 1 + ((i - 1) % 2) * cellW, -(7 + math.floor((i - 1) / 2) * NEED_H))
        r.count = Style.Text(r, 12, "muted")
        r.count:SetPoint("RIGHT", -14, 0)
        r.count:SetJustifyH("RIGHT")
        r.name = Style.Text(r, 12, "text")
        r.name:SetPoint("LEFT", 14, 0)
        r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        Style.ItemTip(r, nil, nil, 0)
        needs[i] = r
        return r
    end
    local needStrip = CreateFrame("Frame", nil, needBox)
    needStrip:SetPoint("BOTTOMLEFT", 1, 1)
    needStrip:SetPoint("BOTTOMRIGHT", -1, 1)
    needStrip:SetHeight(34)
    Style.Cap(needStrip, 5, "titleBar", "BOTTOM")
    Style.Rule(needStrip, "TOP", "cardLine")
    -- Under what the road needs, where none of it has an auction price yet: one quiet line saying how to price it.
    local noPrices = Style.Text(page, 11, "muted")
    noPrices:SetWidth(CARD_W)
    noPrices:SetJustifyH("LEFT")
    local needSum = Style.Text(needStrip, 12, "muted")
    needSum:SetPoint("LEFT", 13, 0)
    local addRoad = Road.ShopLink(needStrip, "Add the road to my shopping list", "The road is on your shopping list", 200)
    addRoad:SetPoint("RIGHT", -13, 0)
    local where = Style.Text(page, 12, "muted")
    where:SetWidth(CARD_W - 90)
    where:SetJustifyH("LEFT")
    where:SetWordWrap(false)
    local pin = CreateFrame("Button", nil, page)
    pin.text = Style.Text(pin, 11, "muted")
    pin.text:SetPoint("RIGHT")
    pin.text:SetText("show on map")
    pin:SetSize(Style.Wide(pin.text, 76), 18)
    pin:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    pin:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("muted")) end))

    -- Across the bottom: the road. A band, you at its
    -- start, and the stops along it; longer than the page, the wheel moves
    -- along it and a thin bar under it shows where.
    local roadHead = Style.Section(page, width)
    -- At the right end of the road's heading, the switch between the cheapest road and the one counting what its
    -- crafts sell for, a pill as the Dungeons page's tabs are, with how far the road's sums run left of it. A
    -- flip is the one message (Professions.SetWay) the page and the profession panel both draw again from.
    local wayBar = Style.Tabs(roadHead, { { "cheapest", "Cheapest" }, { "profit", "Most profit" } }, function(key)
        if selected then Professions.SetWay(selected, key) end
    end, nil, true)
    wayBar:SetPoint("RIGHT", roadHead, "RIGHT", 0, 2)
    wayBar:Hide()
    local scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetSize(width, ROAD_H)
    local lane = CreateFrame("Frame", nil, scroll)
    lane:SetSize(width, ROAD_H)
    scroll:SetScrollChild(lane)
    local band = CreateFrame("Frame", nil, lane)
    band:SetPoint("TOPLEFT", 0, -(SIGN - BAND_H) / 2)
    band:SetSize(width, BAND_H)
    Style.Box(band, 13, "titleBar", "lineStrong")
    local done = CreateFrame("Frame", nil, band)
    done:SetPoint("TOPLEFT", 1, -1)
    done:SetSize(FIRST_X - 6, BAND_H - 2)
    Style.Cap(done, 12, "needFill", "LEFT")
    -- The mark has a layer of its own over the gold, so it shows when there's no gold yet.
    local markLayer = CreateFrame("Frame", nil, band)
    markLayer:SetAllPoints()
    markLayer:SetFrameLevel((done:GetFrameLevel() or 0) + 1)
    local you = markLayer:CreateTexture(nil, "ARTWORK")
    you:SetColorTexture(Style.Color("gold"))
    you:SetSize(12, 12)
    you:SetPoint("CENTER", band, "LEFT", YOU_X, 0)
    you:SetRotation(math.rad(45))
    -- The road is one you travel along, its signs a stop apart: it starts at the rank's first
    -- point, the step in hand is its first sign, the
    -- steps you've done stay behind you dimmed, and you move along it, the gold behind you, as
    -- your skill rises. The road was planned afresh from your skill each time, you always at its
    -- start, so the steps you've passed are kept per profession: the one that was next, once
    -- your skill reaches its end. A new rank starts the list again.
    local MIN_FILL, PASSED_MOST = 12, 40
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
        -- A step that ends where it starts (a rod that gives no point) is never behind you: it's
        -- in hand until it's made, and then it's off the road.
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
    -- The gold to `reach` along the band, the mark at its end.
    local function PaintYou(reach)
        done:SetShown(reach >= MIN_FILL)
        done:SetWidth(math.max(MIN_FILL, reach - 1))
        you:ClearAllPoints()
        you:SetPoint("CENTER", band, "LEFT", math.max(10, reach), 0)
    end
    local youText = Style.Text(lane, 10, "gold", nil, true)
    youText:SetPoint("TOP", band, "BOTTOMLEFT", YOU_X, -8)
    youText:SetJustifyH("CENTER")
    -- The rank's first point, under the road's start.
    local floorText = Style.Text(lane, 10, "muted", nil, true)
    floorText:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 2, -8)
    -- No dashed middle, as on the Training Planner's road: they were a piece every 22 pixels.
    local PaintRoadView
    -- A stop for each step after the one in hand; the gold one where the
    -- next rank is learned; and the rank's cap, ringed in gold, at the end.
    local steps = {}
    local function Step(i)
        if not steps[i] then
            steps[i] = Road.Stop(lane, STOP_W, true)
            -- Over the road's band, which is the road's child as they are.
            steps[i]:SetFrameLevel((lane:GetFrameLevel() or 0) + 3)
        end
        return steps[i]
    end
    local rankStop = Road.RankStop(lane, STOP_W, true)
    rankStop:SetFrameLevel((lane:GetFrameLevel() or 0) + 3)
    local endSign = CreateFrame("Frame", nil, lane)
    endSign:SetSize(SIGN, SIGN)
    endSign:SetFrameLevel((lane:GetFrameLevel() or 0) + 3)
    Style.Circle(endSign, "well", "gold")
    endSign.level = Style.Text(endSign, 12, "gold", nil, true)
    endSign.level:SetPoint("CENTER")
    endSign.level:SetJustifyH("CENTER")
    local thumb = page:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(Style.Color("thumb"))
    thumb:SetHeight(3)
    thumb:Hide()
    local most = 0
    -- The pill of a fork's ways (below).
    local forkRow
    local function PlaceRoad()
        local at = math.max(0, math.min(most, scroll:GetHorizontalScroll() or 0))
        scroll:SetHorizontalScroll(at)
        thumb:SetShown(most > 0 and scroll:IsShown())
        if most > 0 then
            local size = math.max(40, width * width / (width + most))
            thumb:SetWidth(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", (width - size) * at / most, -2)
        end
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Guard(function(self, delta)
        self:SetHorizontalScroll((self:GetHorizontalScroll() or 0) - delta * PITCH)
        PlaceRoad()
        PaintRoadView()
    end))
    -- A fork's parts: a pill over the road, its first segment a label, a segment a way after it, and after the road's
    -- heading how many ways there are and over which skills. A way's segment says its name and the standing it asks against yours ("needs Honored (you're Neutral)", "no
    -- standing needed"); who sells its patterns is in its tooltip. None is raised until you pick one: the road
    -- waits at the fork. The way taken is the raised segment, its words gold; a click on another takes that way.
    forkRow = CreateFrame("Frame", nil, page)
    forkRow:SetSize(width, PILL_H)
    forkRow:Hide()
    local forkWords = Style.Text(roadHead, 11, "muted")
    forkWords:SetPoint("LEFT", roadHead.title, "RIGHT", 14, 0)
    forkWords:SetWordWrap(false)
    forkWords:Hide()
    -- The segments' words: the label muted, the way taken gold, the others as a tab's, lighter under the pointer.
    local function WayTone(bar)
        for i, b in ipairs(bar.buttons) do
            local tone = "muted"
            if i > 1 then tone = b.selected and "gold" or (b.hover and "text" or "secondary") end
            b.label:SetTextColor(Style.Color(tone))
        end
    end
    -- Each segment two lines high, as wide as its wider line, after Style.Tabs' own one-line layout: the label's
    -- words in the middle of its segment, a way's name on the first line and the standing on the second.
    local function TwoLines(bar)
        local x, high = 3, PILL_H - 6
        for _, b in ipairs(bar.buttons) do
            local inner = Style.Wide(b.label, #b.words * 8)
            if b.needText then inner = math.max(inner, Style.Wide(b.needText, #(b.needText:GetText() or "") * 7)) end
            local wide = math.floor(inner + 32)
            b:SetSize(wide, high)
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            b.label:ClearAllPoints()
            if b.needText then
                b.label:SetPoint("TOPLEFT", 16, -5)
                b.needText:ClearAllPoints()
                b.needText:SetPoint("TOPLEFT", 16, -22)
            else
                b.label:SetPoint("LEFT", 16, 0)
            end
            x = x + wide + 2
        end
        bar:SetWidth(x + 1)
    end
    -- The pill for n ways, made once.
    local wayBars = {}
    local function WayBar(n)
        if wayBars[n] then return wayBars[n] end
        local items = { { "label", "Choose your way:" } }
        for i = 1, n do items[#items + 1] = { "way" .. i, "" } end
        local bar
        bar = Style.Tabs(forkRow, items, function(key)
            local b = bar.byKey[key]
            if b and b.pick then b.pick() end
        end)
        bar:SetPoint("BOTTOMLEFT", forkRow, "BOTTOMLEFT", 0, 0)
        bar:SetHeight(PILL_H)
        -- The label is only a label: no hover, no click.
        bar.buttons[1]:EnableMouse(false)
        for i = 2, #bar.buttons do
            local b = bar.buttons[i]
            b.needText = Style.Text(b, 12, "muted")
            b:HookScript("OnEnter", Guard(function(self)
                WayTone(bar)
                if not self.tip then return end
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
    local COUNT = Road.COUNT
    -- A name cut to `keep` bytes without leaving half a letter, "..." after it.
    local function Cut(text, keep)
        if keep >= #text then return text end
        while keep > 0 and text:byte(keep + 1) >= 128 and text:byte(keep + 1) < 192 do keep = keep - 1 end
        return text:sub(1, keep) .. "..."
    end
    -- The fork as drawn, from its list of ways (cheapest first) and the place in it of the way taken: the pill,
    -- a segment each, in the list's order, and the words after the heading. The only part of the page that
    -- reads the list.
    local function DrawFork(fork, ways, taken, line)
        local n = #ways
        local bar = WayBar(n)
        for count, other in pairs(wayBars) do other:SetShown(count == n) end
        forkRow:ClearAllPoints()
        forkRow:SetPoint("BOTTOMLEFT", scroll, "TOPLEFT", 0, FORK_AIR)
        forkWords:SetText(("\194\183  %s %s from %d to %d%s"):format(COUNT[n] or tostring(n), n == 1 and "way" or "ways", fork.from, fork.to,
            taken and "" or "  \194\183  the road waits for your pick"))
        local names = {}
        for i, way in ipairs(ways) do
            local b = bar.buttons[i + 1]
            b.way = way.id
            -- Its name and the standing it asks, as the profession panel says them (Road.WayWords): the
            -- standing in red where yours is short of it, so a way that asks too much is seen without pointing.
            local words = Road.WayWords(way)
            names[i] = words.name
            b.wayName = words.name
            b.need = words.need
            b.short = words.short
            b.tip = words.tip
            b.lines = words.lines
            -- The same pick as the panel's: one message, and both draw the road again.
            b.pick = i ~= taken and function() Professions.PickWay(line, fork.key, way.id) end or nil
        end
        -- "Auction house", and under it "no standing needed": names whole; where the pill is wider
        -- than the page, each name is cut a letter more until it fits.
        local cut = 0
        repeat
            for i = 1, n do
                local b = bar.buttons[i + 1]
                local words = Cut(names[i], #names[i] - cut)
                bar:Set(b.key, words)
                b.needText:SetText(b.need)
                b.needText:SetTextColor(Style.Color(b.short and "red" or "muted"))
            end
            TwoLines(bar)
            cut = cut + 1
        until bar:GetWidth() <= width or cut > 40
        bar:Pick(taken and ("way" .. taken) or nil)
        WayTone(bar)
        forkRow:Show()
        forkWords:Show()
    end

    local legend = Style.Text(page, 11, "muted")
    legend:SetPoint("BOTTOMLEFT", 0, 0)
    legend:SetWidth(width)
    legend:SetJustifyH("LEFT")
    legend:SetWordWrap(false)

    -- The receipt, one line at the road's foot, ending at the page's right edge: which way and how far ("Cheapest
    -- way, to 75"; at a fork it waits at, "to 50, the fork"), then the gold still to spend on its materials and
    -- patterns (where one has a price), what you already hold of them where it has the room, what the crafts return
    -- sold (at auction, or from a vendor where nothing sells there), the profit or the loss in its colour, and
    -- "Breakdown ›" in gold. The whole line is one button: lit under the pointer, a click opens the breakdown in the
    -- side sheet, or closes it.
    local receipt = CreateFrame("Button", nil, page)
    receipt:SetSize(width / 2, LINE_H)
    local function Part(tone, bold)
        local part = Style.Text(receipt, 13, tone, nil, bold)
        part:SetWordWrap(false)
        return part
    end
    local function Dot()
        local dot = Part("muted")
        dot:SetText("\194\183")
        return dot
    end
    receipt.top, receipt.dots = Part("muted"), { Dot(), Dot(), Dot(), Dot() }
    receipt.matsLabel, receipt.mats = Part("secondary"), Part("text", true)
    receipt.held = Part("muted")
    receipt.backLabel, receipt.back = Part("secondary"), Part("text", true)
    receipt.endLabel, receipt.ends = Part("secondary"), Part("text", true)
    receipt.link = Part("gold", true)
    receipt.link:SetText("Breakdown \226\128\186")
    receipt:SetScript("OnClick", Guard(function()
        if Style.Sheet.IsOpen(SHEET_KEY) then
            Style.Sheet.Close()
        else
            Style.Sheet.Open(page, SHEET_W, FillBill, SHEET_KEY)
        end
    end))
    receipt:SetScript("OnEnter", Guard(function(self) self.link:SetTextColor(Style.Color("goldHover")) end))
    receipt:SetScript("OnLeave", Guard(function(self) self.link:SetTextColor(Style.Color("gold")) end))
    Style.Hover(receipt, 6)
    receipt:Hide()

    -- The road's places near what's in view, one either side: every step to the rank's cap was
    -- painted, a stop with its recipe's picture each, where six show. The wheel paints the next
    -- ones as they come into view; nothing is painted again while the same ones show, unless
    -- `fresh` (the road was laid out). A short road, spread across the page, is all in view.
    local road, roadDrawn
    -- A step's stop, painted: `quiet` behind you, its sign's line and number quieter, its picture and words
    -- faded, and its pill gone; `cap` ringed in gold.
    local function PaintStep(stop, step, o, quiet, behind, cap)
        Road.PaintStop(stop, step, Road.TrainerFor(o.line, step), o.skill)
        stop.disc:Paint("well", quiet and "line" or (cap and "gold" or "lineStrong"))
        stop.level:SetTextColor(Style.Color(quiet and "muted" or (cap and "gold" or "text")))
        for _, part in ipairs({ stop.icon, stop.name, stop.count }) do part:SetAlpha(quiet and 0.45 or 1) end
        for _, part in ipairs({ stop.tag, stop.where }) do part:SetAlpha(quiet and not behind and 0.45 or 1) end
        if behind then stop.tag:Hide() end
    end
    function PaintRoadView(fresh)
        if not road then return end
        local at = scroll:GetHorizontalScroll() or 0
        local lo, hi = at - PITCH, at + width + PITCH
        local key = road.spread and "all" or (math.floor(lo / PITCH) .. ":" .. math.floor(hi / PITCH))
        if not fresh and key == roadDrawn then return end
        roadDrawn = key
        local o, used = road.o, 0
        rankStop:Hide()
        endSign:Hide()
        for _, item in ipairs(road.items) do
            local mid = road.Middle(item.k)
            if road.spread or (mid >= lo and mid <= hi) then
                local stop
                if item.kind == "step" or item.kind == "passed" then
                    used = used + 1
                    stop = Step(used)
                    -- Behind you, the sign stays solid over the gold (faded, the gold showed through
                    -- it); its line and number are quieter, its picture and words faded.
                    local behind = item.kind == "passed"
                    PaintStep(stop, item.step, o, behind, behind, item.cap)
                elseif item.kind == "rank" then
                    Road.PaintRankStop(rankStop, o.line, o.rank, o.rankIndex, o.rankAt, o.skill)
                    stop = rankStop
                end
                if stop then
                    stop:ClearAllPoints()
                    stop:SetPoint("TOPLEFT", mid - STOP_W / 2, 0)
                    stop:Show()
                else
                    endSign.level:SetText(o.cap)
                    endSign:ClearAllPoints()
                    endSign:SetPoint("TOP", lane, "TOPLEFT", mid, 0)
                    endSign:Show()
                end
            end
        end
        for i = used + 1, #steps do steps[i]:Hide() end
    end

    -- Lays the road out `y` down the page for the plan's steps: a stop for
    -- each step after the one in hand, the next rank's training where it
    -- falls among them (`o.rankAt`, unless `o.ranked` says it's already
    -- shown above), and the cap at its end when the road gets there
    -- (`o.capped`). `note` is said at the right of its heading; `o.trainer`
    -- is who a step learned at a trainer pins. With `o.fork`, `plan` has the way taken (`o.taken`, its place
    -- in the fork's list) in it, and the fork's ways stand in a pill over the road (DrawFork).
    local function LayRoad(y, plan, note, o)
        -- The heading says which way is shown, where there's a choice: "YOUR CHEAPEST ROAD TO 75".
        local wayWords = (o.way == "profit" and "MOST PROFITABLE ") or (o.way == "cheapest" and "CHEAPEST ") or ""
        roadHead.title:SetText(("YOUR %sROAD TO %d"):format(wayWords, o.cap))
        roadHead.note:SetText(note)
        roadHead.note:ClearAllPoints()
        wayBar:SetShown(o.way ~= nil)
        if o.way then
            wayBar:Pick(o.way)
            roadHead.note:SetPoint("RIGHT", wayBar, "LEFT", -12, -2)
        else
            roadHead.note:SetPoint("RIGHT")
        end
        roadHead:ClearAllPoints()
        roadHead:SetPoint("TOPLEFT", 0, -y)
        roadHead:Show()
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", 0, -(y + 30 + (o.fork and FORK_ROW or 0)))
        scroll:Show()
        youText:SetText(tostring(o.skill))
        local ranked = o.ranked
        -- The road's places: a stop for each step after the one in hand, the
        -- next rank's while it's still ahead, and the cap's sign; but a rank
        -- learned at the cap itself is the road's end, with no sign after it
        -- saying the same number, and so is a last step that reaches the cap.
        local ranks = (not ranked and o.ahead) and 1 or 0
        local last = plan[#plan]
        local reached = last ~= nil and (last.to or 0) >= o.cap
        local ends = (o.capped and not (ranks == 1 and o.rankAt >= o.cap) and not reached) and 1 or 0
        local passed = {}
        local kept, nextKept = Passed(o.line, o.floor, o.skill, plan[1])
        for _, kept in ipairs(kept) do
            local recipe = RecipeOf(o.line, kept.spell)
            if recipe then passed[#passed + 1] = { from = kept.from, to = kept.to, crafts = kept.crafts, recipe = recipe } end
        end
        local fork = o.fork
        local places = math.max(1, #passed + #plan + ranks + ends)
        -- Six or more stand a PITCH apart, and the wheel moves along them.
        -- Fewer are spread evenly from you to the page's right edge, so a
        -- short road still runs from here to there. Where place k's middle is:
        local function Middle(k)
            if places >= ACROSS then return FIRST_X + k * PITCH + STOP_W / 2 end
            return YOU_X + (k + 1) * (width - STOP_W / 2 - YOU_X) / places
        end
        -- The road's places in order: a stop for each step after the one in hand, the next
        -- rank's where it falls among them, and the cap's sign. Only those near what's in view
        -- are painted (PaintRoadView), as on the Training Planner's road.
        local items = {}
        local function Add(kind, step) items[#items + 1] = { kind = kind, step = step, k = #items } end
        for _, step in ipairs(passed) do Add("passed", step) end
        for i = 1, #plan do
            local step = plan[i]
            if not ranked and o.rankAt and step.from >= o.rankAt then
                Add("rank")
                ranked = true
            end
            Add("step", step)
        end
        if not ranked and o.ahead then Add("rank") end
        if ends == 1 then Add("cap") end
        -- A last step that reaches the cap is the cap's sign too: ringed in gold, as the cap's own
        -- is, until the next rank (Artisan, at 200) raises the cap past it.
        if reached then
            for i = #items, 1, -1 do
                if items[i].kind == "step" then items[i].cap = true break end
            end
        end
        road = { items = items, Middle = Middle, o = o, spread = places < ACROSS, view = road and road.view }
        -- You: between the sign behind you (or the road's start, the rank's first point) and
        -- the next, by your skill between their numbers; clear of both signs.
        local P = #passed
        local nextItem = items[P + 1]
        local nextAt = nextItem and ((nextItem.kind == "step" and nextItem.step.to) or (nextItem.kind == "rank" and o.rankAt) or o.cap)
        -- The road's start: the rank's first point, or lower where your skill is (a rank can be
        -- learned before its first point), from where the step in hand began.
        local backAt = P > 0 and passed[P].to or math.min(o.floor, nextKept and nextKept.from or o.skill, o.skill)
        local backX = P > 0 and (Middle(P - 1) + SIGN / 2 + 10) or 10
        local aheadX = nextItem and (Middle(P) - SIGN / 2 - 10) or backX
        local along = nextAt and math.max(0, math.min(1, (o.skill - backAt) / math.max(1, nextAt - backAt))) or 1
        local youX = backX + along * math.max(0, aheadX - backX)
        PaintYou(youX)
        youText:ClearAllPoints()
        youText:SetPoint("TOP", band, "BOTTOMLEFT", math.max(YOU_X, youX), -8)
        floorText:SetText(backAt)
        floorText:SetShown(P == 0 and youX > 60)
        -- The road is as long as its stops.
        local long = places >= ACROSS and math.max(width, FIRST_X + (places - 1) * PITCH + STOP_W + 2) or width
        lane:SetWidth(long)
        band:SetWidth(long)
        -- As tall as its stops with the room for the quiet line under one whose pattern is got past a trainer and a
        -- coin vendor, always, so the road (and what's under it) doesn't move when a way without one is picked.
        local tall = Road.ACROSS_H + Road.WHERE_H + 4
        scroll:SetHeight(tall)
        lane:SetHeight(tall)
        -- The fork's pill, over the road.
        if fork then DrawFork(fork, fork.ways, o.taken, o.line) end
        most = long - width
        scroll:UpdateScrollChildRect()
        local view = o.line .. ":" .. P
        if view ~= road.view then
            scroll:SetHorizontalScroll(math.max(0, backX - FIRST_X))
            road.view = view
        end
        PlaceRoad()
        PaintRoadView(true)
        legend:SetText("Point at a step for what it costs and where its pattern is sold."
            .. (most > 0 and "  The mouse wheel moves along the road." or ""))
        legend:Show()
        -- Where the road's stops end, down the page.
        return y + 30 + (o.fork and FORK_ROW or 0) + tall
    end

    -- Money in a receipt's line: the "~" muted, then the sum.
    local function Sum(c)
        local words = Road.About(c)
        return ("|cff%s%s|r%s"):format(Style.hex.muted, words:sub(1, 1), words:sub(2))
    end
    -- The road's foot, `y` down the page, for the road shown: `r` is what the page kept of it (its sums, worked out
    -- once a change with the road, never at a draw: Professions.Bill). The receipt's line: FOOT_H at most, and
    -- drawn higher where the page ends sooner, so all of it is always inside the page. What the breakdown shows is
    -- kept for it (`shown`), with its words.
    local function LayReceipt(y, r)
        local bill, o = r.bill, r.o
        local to = o.waits and ("to %d, the fork"):format(o.at) or ("to %d"):format(o.at)
        local top = (o.way == "profit" and "Most profit, " or "Cheapest way, ") .. to
        receipt.top:SetText(top .. ((o.way == "profit" and o.same) and ", same as Cheapest" or ""))
        receipt.matsLabel:SetText("Cost")
        receipt.mats:SetText(Sum(bill.spent))
        -- What you already hold isn't in the cost: its worth said after it, muted, where the line has the room.
        local heldWords = bill.held > 0 and ("plus %s of mats you already have"):format(Road.About(bill.held):sub(2)) or nil
        receipt.held:SetText(heldWords or "")
        receipt.backLabel:SetText(r.auction and "Return" or "Return from a vendor")
        receipt.back:SetText(Sum(bill.back))
        local net = bill.back - bill.spent
        local tone = net > 0 and "green" or (net < 0 and "red" or "text")
        receipt.endLabel:SetText(net < 0 and "Loss" or "Profit")
        receipt.endLabel:SetTextColor(Style.Color(tone))
        receipt.ends:SetText(("|cff%s%s|r"):format(Style.hex.muted, "~") .. ("|cff%s%s|r"):format(Style.hex[tone] or Style.hex.text, Road.About(net):sub(2)))
        -- From its right end leftwards: each part, and the room before it.
        local d = receipt.dots
        local parts = { { receipt.link, 0 }, { receipt.ends, 16 }, { receipt.endLabel, 5 }, { d[1], 8 }, { receipt.back, 8 },
                        { receipt.backLabel, 5 }, { d[2], 8 }, { receipt.held, 8 }, { d[3], 8 }, { receipt.mats, 8 },
                        { receipt.matsLabel, 5 }, { d[4], 8 }, { receipt.top, 8 } }
        local function Across(skip)
            local sum = 0
            for _, part in ipairs(parts) do
                if not skip[part[1]] then sum = sum + part[2] + Style.Wide(part[1], #(part[1]:GetText() or "") * 6) end
            end
            return sum
        end
        local skip = {}
        if not heldWords or Across(skip) + SPARE > width then skip[receipt.held], skip[d[3]] = true, true end
        local after
        for _, part in ipairs(parts) do
            local text = part[1]
            text:SetShown(not skip[text])
            if not skip[text] then
                text:ClearAllPoints()
                if after then text:SetPoint("RIGHT", after, "LEFT", -part[2], 0) else text:SetPoint("RIGHT", 0, 0) end
                after = text
            end
        end
        receipt:SetWidth(math.ceil(Across(skip)))
        receipt.heldShown = not skip[receipt.held]
        y = math.min(y, height - FOOT_H)
        -- Under it where there's room, the legend's line too.
        legend:SetShown(height - y >= FOOT_H + LEGEND_H)
        receipt:ClearAllPoints()
        receipt:SetPoint("TOPRIGHT", page, "TOPLEFT", width, -(y + 2))
        receipt:Show()
        -- The breakdown's words: how many crafts from where and the way taken at the fork; what the return is
        -- after; where the prices came from.
        local note = ("%d craft%s from %d"):format(bill.crafts, bill.crafts == 1 and "" or "s", o.skill)
        if o.waits then
            note = note .. ", up to the fork"
        elseif o.wayName then
            note = note .. (", the %s way"):format(o.wayName)
        end
        if o.way == "profit" and o.same then note = note .. ", same as Cheapest" end
        local cut = r.auction and ("Return is after the auction house's %d%% cut"):format(math.floor(((ns.ItemPrices and ns.ItemPrices.CUT) or 0) * 100 + 0.5)) or nil
        shown = { bill = bill, line = o.line, way = o.way, sells = r.sells, auction = r.auction, title = top, note = note,
                  cut = cut, prices = r.prices, heldWords = heldWords }
    end

    local function PlaceNow(region, y)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(bodyY + y))
        region:Show()
    end
    local function PlaceRight(region, y)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", page, "TOPLEFT", rightX, -(bodyY + y))
        region:Show()
    end

    ---------------------------------------------------------------------
    -- Guild crafters: a card beside your professions. Who makes what has a
    -- window of its own now, Guild Crafts, with the guild's orders beside it;
    -- the card stays here, where it's been looked for, and opens that window
    -- on its Crafters tab.
    ---------------------------------------------------------------------
    local guildCard = CreateFrame("Button", nil, page)
    guildCard:SetHeight(TILE_H)
    guildCard.edges = { Style.Box(guildCard, 6, "well", "cardLine").line }
    local guildIcon = guildCard:CreateTexture(nil, "ARTWORK")
    guildIcon:SetSize(28, 28)
    guildIcon:SetPoint("LEFT", 12, 0)
    guildIcon:SetTexture("Interface\\AddOns\\jsalUI\\Media\\Icons\\guild")
    local guildName = Style.Text(guildCard, 12, "text", nil, true)
    guildName:SetPoint("TOPLEFT", guildIcon, "TOPRIGHT", 8, 2)
    guildName:SetText("Guild crafters")
    local guildSub = Style.Text(guildCard, 11, "muted")
    guildSub:SetPoint("TOPLEFT", guildName, "BOTTOMLEFT", 0, -2)
    guildSub:SetText("who makes what")

    -- Fishing's own cards and road, made the first time it's chosen.
    local fishView
    -- Everything of the road, out of sight, before each painting of it.
    local function HideRoad(bar)
        if fishView then fishView:Hide() end
        for _, s in ipairs(steps) do s:Hide() end
        for _, r in ipairs(needs) do r:Hide() end
        for _, m in ipairs(card.mats) do m:Hide() end
        for _, region in ipairs({ nowHead, card, rankNow, message, needHead, needBox, where, pin, roadHead, scroll, rankStop, endSign,
                                  thumb, legend, forkRow, forkWords, noPrices, receipt }) do
            region:Hide()
        end
        -- Nothing for the breakdown until a receipt is drawn.
        shown = nil
        if bar then
            points:Hide()
        end
    end

    -- Each profession's road as last worked out, kept while nothing it's worked out from has
    -- changed: your skill and cap, the recipes you know, what's in your bags, and the prices. A
    -- name the game loads redraws the page, and so does every switch between professions,
    -- and neither works the road out again. `bags` moves when the game says your bags changed; the page then asks
    -- Professions.OneRoad again, which keeps one answer for the page and the panel alike and works it out again
    -- only where the change touched an item the road reads.
    local plans, bags = {}, 0
    local Paint
    -- Where the road's auction prices came from and how old the oldest is, in a line, worked out with the road:
    -- each material its steps would buy at auction (a vendor's price is no auction price) and each craft it
    -- counts at an auction price. "Some prices are old" once one is older than ItemPrices.OLD. Nil where it
    -- uses none: a road of vendors' materials and vendors' sales needs no line.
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
    local function TimedPaint()
        local started = debugprofilestop and debugprofilestop()
        xpcall(Paint, ns.Report)
        -- The breakdown, open, follows: another way, the switch flipped, the number sold, a name loaded; it closes
        -- where the road shown has no receipt.
        if Style.Sheet.IsOpen(SHEET_KEY) then Style.Sheet.Refresh() end
        if started and ns.Timed then ns.Timed("Professions page, drawn", started) end
    end

    function Paint()
        local mine = Professions.Mine()
        -- Fishing after the crafts, when you have it: a tile like theirs.
        local fish = ns.Fishing and ns.Fishing.Mine()
        if fish then
            local all = {}
            for i, p in ipairs(mine) do all[i] = p end
            all[#all + 1] = fish
            mine = all
        end
        none:SetShown(#mine == 0)
        none:SetText("No crafting professions yet. Learn one at a trainer, and its road shows here.")
        local guildOn = ns.Crafters ~= nil and ns.Crafters.running == true and ns.GuildCrafts ~= nil
        local listed = false
        for _, p in ipairs(mine) do if p.line == selected then listed = true end end
        if not selected or not listed or not (Professions.Name(selected) or (fish and selected == fish.line)) then
            selected = mine[1] and mine[1].line or nil
        end
        -- The row of professions, with the guild's crafters last in it.
        local tiles = #mine + (guildOn and 1 or 0)
        local tileW = tiles > 0 and math.min(TILE_W, math.floor((width - (tiles - 1) * TILE_GAP) / tiles)) or TILE_W
        local tilesY = #mine > 0 and TILES_Y or (TILES_Y + none:GetStringHeight() + 12)
        guildCard:SetShown(guildOn)
        if guildOn then
            guildCard:ClearAllPoints()
            guildCard:SetSize(tileW, TILE_H)
            guildCard:SetPoint("TOPLEFT", #mine * (tileW + TILE_GAP), -tilesY)
            guildCard:SetScript("OnClick", Guard(function() ns.GuildCrafts.Show("crafters") end))
        end
        local current
        for i, p in ipairs(mine) do
            local c = Card(i)
            c:ClearAllPoints()
            c:SetSize(tileW, TILE_H)
            c:SetPoint("TOPLEFT", (i - 1) * (tileW + TILE_GAP), -TILES_Y)
            c:Show()
            c.icon:SetTexture(p.icon)
            c.name:SetText(p.name)
            c.sub:SetText(("%d of %d"):format(p.skill, p.cap))
            Style.SetBorder(c.edges, p.line == selected and "gold" or "cardLine")
            c:SetScript("OnClick", Guard(function()
                selected = p.line
                TimedPaint()
            end))
            if p.line == selected then current = p end
        end
        for i = #mine + 1, #cards do cards[i]:Hide() end

        HideRoad(true)
        if not current then
            title:SetText("Professions")
            sub:SetText("What to craft, and how many, to reach each profession's next rank")
            return
        end
        if fish and current == fish then
            title:SetText(fish.name)
            sub:SetText(Professions.Rank(fish.cap).name)
            points:SetText(fish.skill)
            points:Show()
            fishView = fishView or ns.FishingPage.Build(page, { width = width, bodyY = bodyY, cardW = CARD_W, rightX = rightX, points = points })
            fishView:Paint(fish)
            return
        end

        -- Where you stand.
        local skill, cap, line = current.skill, current.cap, current.line
        local rank = Professions.Rank(cap)
        -- The skill its next rank is learned at: the usual, or the profession's own.
        local rankAt = Professions.At(line, rank)
        local rankIndex = 1
        for i, r in ipairs(Professions.RANKS) do if r == rank then rankIndex = i end end
        local floor = rankIndex > 1 and Professions.RANKS[rankIndex - 1].cap or 0
        title:SetText(current.name)
        points:SetText(skill)
        points:Show()
        sub:SetText(rank.name)
        local ahead = rankAt ~= nil and skill < rankAt

        -- What you know: as last seen in its window, else (and for a skill a beta pretends) every
        -- trainer recipe up to your skill.
        local seen = not current.pretend and Professions.Remembered(line)
        local set = seen and seen.known
        if not set then
            set = {}
            for _, recipe in ipairs(Professions.Recipes(line)) do
                if recipe.how == 1 and recipe.learn <= skill then set[recipe.spell] = true end
            end
        end
        local function known(spell) return set[spell] end
        -- The road runs to the rank's cap, with a break where the next rank
        -- is learned, as the profession panel's does.
        local prices = ns.ItemPrices
        local knownCount = 0
        for _ in pairs(set) do knownCount = knownCount + 1 end
        -- The way shown: the cheapest, or Most profit where the switch is on it; a gathering profession has no
        -- crafts to sell, so no switch and no receipt.
        local way = not Professions.IsGathering(line) and Professions.Way(line) or nil
        local key = table.concat({ skill, cap, tostring(rankAt), seen and "seen" or "trainer", knownCount, tostring(Professions.Priced and Professions.Priced()),
            prices and prices.seen or 0, prices and prices.scans or 0, tostring(prices and prices.useAuctionator), bags, tostring(Professions.Plan), tostring(Professions.OneRoad),
            tostring(Compat.Faction()), Professions.RoadKey(line) }, ";")
        local kept = plans[line]
        if not (kept and kept.key == key) then
            local road = Professions.OneRoad(line, skill, cap, known, rankAt, { profit = way == "profit", copies = Professions.Copies() })
            -- The receipt's sums, worked out once here, with the road: whether anything sells at auction, whether
            -- anything could, and the prices' line.
            local auction, sells = false, false
            for _, step in ipairs(road.steps) do
                if step.auction then auction = true end
                if step.net then sells = true end
            end
            -- At a fork, the rows the materials' box has room for: the most any way there can need, on this road
            -- and on the other way's (Cheapest | Most profit) where it's worked out, so a click on a way or on
            -- the switch leaves the road and its pills where they were.
            local rows
            if road.fork then
                rows = 0
                local function Room(one)
                    local f = one.fork
                    if not f then
                        local n = 0
                        for _ in pairs(one.totals) do n = n + 1 end
                        rows = math.max(rows, math.ceil(math.min(n, MAX_NEEDS) / 2))
                        return
                    end
                    for i = 1, #f.ways do
                        rows = math.max(rows, math.ceil(math.min(Professions.ForkMaterials(line, f, i), MAX_NEEDS) / 2))
                    end
                end
                Room(road)
                local other = Professions.OneRoad(line, skill, cap, known, rankAt,
                    { profit = way ~= "profit", copies = Professions.Copies(), peek = true })
                if other then Room(other) end
            end
            -- And the receipt taken apart, with what you already hold off its cost (Professions.Bill).
            kept = { key = key, one = road, auction = auction, sells = sells, prices = PricesLine(road.steps), rows = rows,
                     bill = Professions.Bill and Professions.Bill(road) or nil }
            plans[line] = kept
        end
        if way then Warm(line, skill, cap, known, rankAt, way ~= "profit") end
        local one = kept.one
        -- The one road: the cheapest way up to a fork, then the way you picked there; until you pick one, it
        -- stops at the fork, and its crafts and what it needs run to there.
        local road, totals, stuck, fork, taken, waits = one.steps, one.totals, one.stuck, one.fork, one.taken, one.waits
        local crafts = 0
        for _, step in ipairs(road) do
            if not step.bought then crafts = crafts + step.crafts end
        end
        local unit = Professions.IsGathering(line) and "vein" or "craft"

        -- The nearest trainer for your rank, or the next one once you're
        -- ready for it: a step that's learned at a trainer pins them, and so
        -- does the line under the right card.
        local needed = (rankAt and skill >= rankAt) and rankIndex + 1 or rankIndex
        local trainer = ns.Trainers and ns.Trainers.Nearest("skill" .. line, needed, skill)

        -- The left card, down from its top: `at`.
        local at = 0
        if not seen and not Professions.IsGathering(line) then
            message:SetText(("Open your %s window once so this uses the recipes you know."):format(current.name))
            PlaceNow(message, at)
            at = at + message:GetStringHeight() + 12
        end

        -- The step in hand.
        local first = road[1]
        local last
        if stuck then
            last = ("Past %d, only patterns you'd have to find give skill."):format(stuck)
        elseif skill >= cap and not rankAt then
            last = "That's as far as it goes."
        end
        if waits and not first then
            last = ("The road forks at %d: choose your way below."):format(fork.from)
        end
        nowHead.title:SetText(first and "DO THIS NOW" or (waits and "CHOOSE YOUR WAY" or (skill >= cap and "AT THE CAP" or "NOTHING TO MAKE YET")))
        nowHead.note:SetText(first and Road.Span(first, " → ") or (last or ""))
        PlaceNow(nowHead, at)
        at = at + 28
        local ranked = false
        if rankAt and skill >= rankAt then
            Road.PaintRank(rankNow, line, rank, rankIndex, rankAt, skill)
            PlaceNow(rankNow, at)
            at = at + RANK_H + 4
            ranked = true
        end
        if first then
            local recipe = first.recipe
            Road.PaintNow(card, line, first, skill, Road.TrainerFor(line, first))
            PlaceNow(card, at)
            at = at + card.tall
            -- The step's crafts onto the shopping list, from the card's foot.
            local shop = ns.Shopping and ns.Shopping.running and not recipe.vein
            card.add:SetShown(shop and true or false)
            card.add:SetScript("OnClick", Guard(function() ns.Shopping.TopUp({ first }) end))
            if shop then ns.Shopping.Track(card.add, { first }) end
        end

        -- The right card: everything the road needs, the biggest shortfall
        -- first, two across; how much is still to get; the shopping list.
        local all, short = {}, 0
        for item, need in pairs(totals) do
            local have = Compat.ItemCount(item, true)
            all[#all + 1] = { item = item, need = need, have = have }
            if have < need then short = short + 1 end
        end
        table.sort(all, function(a, b)
            local sa, sb = a.need - a.have, b.need - b.have
            if sa ~= sb then return sa > sb end
            return a.item < b.item
        end)
        local crafting = {}
        for _, step in ipairs(road) do
            if not step.recipe.vein then crafting[#crafting + 1] = step end
        end
        local ry = 0
        if #all > 0 then
            needHead.title:SetText(waits and ("EVERYTHING TO THE FORK AT %d"):format(fork.from) or ("EVERYTHING TO %d"):format(cap))
            PlaceRight(needHead, ry)
            ry = ry + 28
            -- At a fork the road lies lower (the ways' pill is over it), so the box keeps to the rows that leave
            -- the receipt's compact form (and the Sell line at its left) inside the page: the materials past
            -- them are counted in "more not listed". The roomiest road has the stops' quiet line.
            local fits = MAX_NEEDS
            local noPricesLine = one.sale and not one.sale.seen and next(one.sale.missing or {}) ~= nil
            if fork then
                local below = bodyY + 28 + 7 + 7 + 34 + (trainer and 28 or 0) + (noPricesLine and 26 or 0) + 22 + 30 + FORK_ROW
                    + Road.ACROSS_H + Road.WHERE_H + 4 + RECEIPT_AIR + FOOT_H
                fits = math.max(MIN_NEED_ROWS * 2, math.floor((height - below) / NEED_H) * 2)
            end
            local shown = math.min(#all, MAX_NEEDS, fits)
            for i = 1, shown do
                local entry, r = all[i], Need(i)
                r:Show()
                r.item = entry.item
                r.name:SetText(Compat.ItemName(entry.item) or "...")
                r.count:SetText(("|cff%s%d|r / %d"):format(entry.have >= entry.need and Style.hex.green or Style.hex.red, entry.have, entry.need))
            end
            needSum:SetText((short == 0 and "Everything's in hand" or ("%d still to get"):format(short))
                .. (#all > shown and (", %d more not listed"):format(#all - shown) or ""))
            local shop = ns.Shopping and ns.Shopping.running and #crafting > 0
            addRoad:SetShown(shop and true or false)
            addRoad:SetScript("OnClick", Guard(function()
                ns.Shopping.TopUp(crafting)
            end))
            if shop then ns.Shopping.Track(addRoad, crafting) end
            local tall = 7 + math.max(math.ceil(shown / 2), math.min(kept.rows or 0, fits / 2)) * NEED_H + 7 + 34
            needBox:SetHeight(tall)
            PlaceRight(needBox, ry)
            ry = ry + tall
            -- With no auction price for any of it (no Auctionator, no searches yet), the road is the cheapest by
            -- what a vendor sells and how many of the rest it takes: say how to price it.
            if noPricesLine then
                noPrices:SetText("No auction prices yet: search the auction house to price this road")
                PlaceRight(noPrices, ry + 6)
                ry = ry + 6 + noPrices:GetStringHeight()
            end
        end
        -- That trainer, with a quiet way to show them on the map.
        if trainer then
            local place = ns.Trainers.Zone(trainer)
            where:SetText(("Nearest trainer: |cffece6d6%s|r%s"):format(trainer.name, place and (", " .. place) or ""))
            PlaceRight(where, ry + 10)
            pin:SetScript("OnClick", Guard(function() ns.Trainers.Pin(trainer) end))
            pin:ClearAllPoints()
            pin:SetPoint("TOPRIGHT", page, "TOPLEFT", width, -(bodyY + ry + 8))
            pin:Show()
            ry = ry + 28
        end

        -- The road, under the taller of the two. The step in hand is its first sign, so a last
        -- step still has a road: the steps you've passed behind you, and that step at its end.
        -- Waiting at a fork, the road ends there, with the ways over it.
        if #road == 0 and not ahead and not fork then return end
        -- The crafts are beside the heading; with the receipt, how far the road's sums run is in it ("to 75", "to 50,
        -- the fork").
        local receipted = way ~= nil and one.sale ~= nil and #road > 0
        local runs = one.stuck or one.at or cap
        local note = last
            or (crafts > 0 and ("about %d %s%s%s"):format(crafts, unit, crafts == 1 and "" or "s", (waits and not receipted) and " to the fork" or "") or "")
        local o = { line = line, rank = rank, rankIndex = rankIndex, rankAt = rankAt, skill = skill, cap = cap, floor = floor,
                    ranked = ranked, ahead = ahead and not waits, capped = not stuck and not waits and skill < cap, trainer = trainer,
                    fork = fork, taken = taken, way = way }
        local bottom = LayRoad(bodyY + math.max(at, ry) + 22, road, note, o)
        if receipted and kept.bill then
            local wayName = fork and taken and fork.ways[taken] and Road.WayWords(fork.ways[taken]).name or nil
            LayReceipt(bottom + RECEIPT_AIR, { bill = kept.bill, auction = kept.auction, sells = kept.sells, prices = kept.prices,
                o = { way = way, waits = waits, at = runs, same = one.same, skill = skill, line = line, wayName = wayName } })
        end
    end

    page.Refresh = TimedPaint
    -- The switch flipped, a way picked or the number sold at auction typed, here or on the profession panel: the
    -- road is drawn again now, if the page is up.
    Professions.OnRoadChange(function()
        if page:IsVisible() then TimedPaint() end
    end)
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
